"""
Evidence & Reconciliation Router — /api/v1/evidence
"""
from __future__ import annotations

from datetime import datetime, timezone
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel

from core.dependencies import get_current_uid, get_firestore
from models.evidence_event import EvidenceEvent, EvidenceStatus, VerificationState
from services.evidence.matcher import (
    AUTO_MATCH_THRESHOLD,
    AMBIGUOUS_THRESHOLD,
    match_event,
)
from services.evidence.matching_actions import apply_match, mark_ambiguous
from services.evidence.normaliser import normalise_and_store
from services.evidence.sms_parser import parse_sms
from services.evidence.email_channel import sync_gmail

router = APIRouter(prefix="/evidence", tags=["evidence"])


# ── Request / Response schemas ────────────────────────────────────────────────

class SmsIngestRequest(BaseModel):
    body: str
    account_hint: Optional[str] = None


class EvidenceEventResponse(BaseModel):
    dedupe_hash: str
    channel: str
    direction: str
    amount: float
    currency: str
    counterparty: str
    reference: Optional[str]
    account_hint: Optional[str]
    balance_after: Optional[float]
    occurred_at: datetime
    status: str
    matched_bill_id: Optional[str]
    match_score: Optional[float]
    created_at: Optional[datetime]


class ResolveRequest(BaseModel):
    action: str  # "confirm_match" | "reject" | "ignore"
    bill_id: Optional[str] = None  # required for confirm_match


class ReconciliationResponse(BaseModel):
    verified_count: int
    attested_count: int
    evidence_pending_count: int
    drift_flagged_count: int
    ambiguous_events: int
    unmatched_events: int
    balances: dict[str, float]


# ── Helpers ───────────────────────────────────────────────────────────────────

def _ts(val) -> Optional[datetime]:
    if val is None:
        return None
    if hasattr(val, "datetime"):
        return val.datetime
    if hasattr(val, "to_datetime"):
        return val.to_datetime()
    return val


def _event_to_response(event: EvidenceEvent) -> EvidenceEventResponse:
    return EvidenceEventResponse(
        dedupe_hash=event.dedupe_hash,
        channel=event.channel.value,
        direction=event.direction.value,
        amount=event.amount,
        currency=event.currency,
        counterparty=event.counterparty,
        reference=event.reference,
        account_hint=event.account_hint,
        balance_after=event.balance_after,
        occurred_at=event.occurred_at,
        status=event.status.value,
        matched_bill_id=event.matched_bill_id,
        match_score=event.match_score,
        created_at=event.created_at,
    )


# ── Routes ────────────────────────────────────────────────────────────────────

@router.post("/ingest", response_model=list[EvidenceEventResponse])
async def ingest_sms(
    payload: SmsIngestRequest,
    uid: str = Depends(get_current_uid),
    db=Depends(get_firestore),
):
    """Forward an SMS body for parsing and matching."""
    parsed = parse_sms(payload.body, uid, account_hint=payload.account_hint)
    if not parsed:
        raise HTTPException(status_code=422, detail="SMS body not parseable as a transaction")

    results = []
    for raw in parsed:
        event, created = normalise_and_store(raw, db, uid)

        if created:
            bill_id, score = match_event(event, db, uid)
            if score >= AUTO_MATCH_THRESHOLD and bill_id:
                apply_match(db, uid, event, bill_id, score)
                event.status = EvidenceStatus.matched
                event.matched_bill_id = bill_id
                event.match_score = score
            elif score >= AMBIGUOUS_THRESHOLD and bill_id:
                mark_ambiguous(db, uid, event)
                event.status = EvidenceStatus.ambiguous
                event.matched_bill_id = bill_id
                event.match_score = score

        results.append(_event_to_response(event))

    return results


@router.post("/sync/email", response_model=dict)
async def sync_email(
    uid: str = Depends(get_current_uid),
    db=Depends(get_firestore),
):
    """Trigger incremental Gmail sync for Spotify + Netflix receipts."""
    result = await sync_gmail(uid, db)
    return result


@router.get("/events", response_model=list[EvidenceEventResponse])
async def list_events(
    event_status: Optional[str] = None,
    bill_id: Optional[str] = None,
    uid: str = Depends(get_current_uid),
    db=Depends(get_firestore),
):
    """List evidence events with optional status and bill_id filters."""
    # Single-field query; filter in Python (CLAUDE.md rule)
    q = db.collection("users").document(uid).collection("evidence")

    if event_status:
        q = q.where("status", "==", event_status)

    docs = q.stream()
    events = []
    for doc in docs:
        data = doc.to_dict() or {}
        event = EvidenceEvent.from_firestore(doc.id, data)
        if bill_id and event.matched_bill_id != bill_id:
            continue
        events.append(_event_to_response(event))

    events.sort(key=lambda e: e.occurred_at, reverse=True)
    return events


@router.post("/events/{event_id}/resolve", response_model=EvidenceEventResponse)
async def resolve_event(
    event_id: str,
    payload: ResolveRequest,
    uid: str = Depends(get_current_uid),
    db=Depends(get_firestore),
):
    """
    Manually resolve an ambiguous event.
    confirm_match: apply_match + append counterparty to expectedCounterparties
    reject: re-run matcher excluding the previously suggested bill
    ignore: status=ignored
    """
    ref = db.collection("users").document(uid).collection("evidence").document(event_id)
    doc = ref.get()
    if not doc.exists:
        raise HTTPException(status_code=404, detail="Evidence event not found")

    event = EvidenceEvent.from_firestore(event_id, doc.to_dict() or {})

    if payload.action == "confirm_match":
        if not payload.bill_id:
            raise HTTPException(status_code=422, detail="bill_id required for confirm_match")
        apply_match(db, uid, event, payload.bill_id, event.match_score or 1.0)
        event.status = EvidenceStatus.matched
        event.matched_bill_id = payload.bill_id

        # Training signal: add counterparty to bill's expectedCounterparties
        if event.counterparty:
            bill_ref = db.collection("users").document(uid).collection("bills").document(payload.bill_id)
            bill_doc = bill_ref.get()
            if bill_doc.exists:
                existing = bill_doc.to_dict().get("expectedCounterparties", [])
                if event.counterparty not in existing:
                    bill_ref.update({"expectedCounterparties": existing + [event.counterparty]})

    elif payload.action == "reject":
        prev_bill = event.matched_bill_id
        # Re-run matcher excluding the rejected bill
        new_bill_id, score = match_event(event, db, uid, exclude_bill_id=prev_bill)
        if score >= AUTO_MATCH_THRESHOLD and new_bill_id:
            apply_match(db, uid, event, new_bill_id, score)
            event.status = EvidenceStatus.matched
            event.matched_bill_id = new_bill_id
        else:
            # Reset to unmatched
            ref.update({"status": EvidenceStatus.unmatched.value, "matchedBillId": None, "matchScore": None})
            event.status = EvidenceStatus.unmatched
            event.matched_bill_id = None

    elif payload.action == "ignore":
        ref.update({"status": EvidenceStatus.ignored.value})
        event.status = EvidenceStatus.ignored

    else:
        raise HTTPException(status_code=422, detail=f"Unknown action: {payload.action}")

    return _event_to_response(event)


@router.get("/balances", response_model=dict)
async def get_balances(
    uid: str = Depends(get_current_uid),
    db=Depends(get_firestore),
):
    """Latest balanceAfter per accountHint from matched/unmatched events."""
    docs = (
        db.collection("users")
        .document(uid)
        .collection("evidence")
        .order_by("occurredAt", direction="DESCENDING")
        .limit(200)
        .stream()
    )

    balances: dict[str, float] = {}
    for doc in docs:
        data = doc.to_dict() or {}
        account = data.get("accountHint")
        balance = data.get("balanceAfter")
        if account and balance is not None and account not in balances:
            balances[account] = float(balance)

    return balances


@router.get("/reconciliation", response_model=ReconciliationResponse)
async def get_reconciliation(
    uid: str = Depends(get_current_uid),
    db=Depends(get_firestore),
):
    """Summary of verification states across all bills and evidence events."""
    # Bills — single-field query
    bills_docs = (
        db.collection("users")
        .document(uid)
        .collection("bills")
        .where("isPaid", "==", False)
        .stream()
    )

    verified = attested = evidence_pending = drift_flagged = 0
    for doc in bills_docs:
        vs = (doc.to_dict() or {}).get("verificationState", "attested")
        if vs == VerificationState.verified:
            verified += 1
        elif vs == VerificationState.attested:
            attested += 1
        elif vs == VerificationState.evidence_pending:
            evidence_pending += 1
        elif vs == VerificationState.drift_flagged:
            drift_flagged += 1

    # Evidence events — single-field queries
    ambiguous_docs = list(
        db.collection("users").document(uid).collection("evidence")
        .where("status", "==", EvidenceStatus.ambiguous.value)
        .stream()
    )
    unmatched_docs = list(
        db.collection("users").document(uid).collection("evidence")
        .where("status", "==", EvidenceStatus.unmatched.value)
        .stream()
    )

    # Balances from latest events
    balance_docs = (
        db.collection("users").document(uid).collection("evidence")
        .order_by("occurredAt", direction="DESCENDING")
        .limit(200)
        .stream()
    )
    balances: dict[str, float] = {}
    for doc in balance_docs:
        data = doc.to_dict() or {}
        account = data.get("accountHint")
        balance = data.get("balanceAfter")
        if account and balance is not None and account not in balances:
            balances[account] = float(balance)

    return ReconciliationResponse(
        verified_count=verified,
        attested_count=attested,
        evidence_pending_count=evidence_pending,
        drift_flagged_count=drift_flagged,
        ambiguous_events=len(ambiguous_docs),
        unmatched_events=len(unmatched_docs),
        balances=balances,
    )
