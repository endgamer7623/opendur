"""
Evidence Event model — canonical unit for DUR Reconciliation Layer.
Every channel (Gmail, SMS) normalises its raw data into this shape.

Firestore path: users/{uid}/evidence/{dedupe_hash}
The document ID IS the dedupe hash — upserts are idempotent by construction.
"""
from __future__ import annotations

import hashlib
from datetime import datetime, timezone
from enum import Enum
from typing import Optional

from pydantic import BaseModel, Field


class EvidenceChannel(str, Enum):
    email = "email"
    sms_auto = "sms_auto"
    sms_forward = "sms_forward"
    statement = "statement"


class EvidenceDirection(str, Enum):
    debit = "debit"
    credit = "credit"


class EvidenceStatus(str, Enum):
    unmatched = "unmatched"
    matched = "matched"
    ambiguous = "ambiguous"
    ignored = "ignored"


class VerificationState(str, Enum):
    attested = "attested"           # user claimed paid, no proof yet
    evidence_pending = "evidence_pending"  # subscription — waiting for receipt
    verified = "verified"           # matcher confirmed with evidence
    drift_flagged = "drift_flagged" # grace expired, no proof
    not_applicable = "not_applicable"  # cash — unverifiable


class EvidenceEvent(BaseModel):
    dedupe_hash: str
    uid: str
    channel: EvidenceChannel
    direction: EvidenceDirection
    amount: float
    currency: str = "UGX"
    counterparty: str = ""
    reference: Optional[str] = None
    account_hint: Optional[str] = None  # last 4 digits or wallet name
    balance_after: Optional[float] = None
    occurred_at: datetime
    raw_text: Optional[str] = None      # truncated to 500 chars max
    status: EvidenceStatus = EvidenceStatus.unmatched
    matched_bill_id: Optional[str] = None
    match_score: Optional[float] = None
    created_at: Optional[datetime] = None

    @staticmethod
    def make_dedupe_hash(
        uid: str,
        amount: float,
        occurred_at: datetime,
        reference: Optional[str],
        counterparty: str,
    ) -> str:
        """
        SHA-256 of uid|amount_cents|occurred_at_minute|reference|counterparty.
        occurred_at is floored to the minute so that the same transaction
        arriving via SMS and Gmail within the same minute collapses to one doc.
        """
        # Floor to minute
        oa = occurred_at.replace(second=0, microsecond=0, tzinfo=None)
        amount_cents = round(amount * 100)
        ref = (reference or "").strip().lower()
        cp = counterparty.strip().lower()
        raw = f"{uid}|{amount_cents}|{oa.isoformat()}|{ref}|{cp}"
        return hashlib.sha256(raw.encode()).hexdigest()

    @classmethod
    def from_firestore(cls, doc_id: str, data: dict) -> "EvidenceEvent":
        def _ts(val):
            if val is None:
                return None
            if hasattr(val, "datetime"):
                return val.datetime
            if hasattr(val, "to_datetime"):
                return val.to_datetime()
            return val

        return cls(
            dedupe_hash=doc_id,
            uid=data.get("uid", ""),
            channel=data.get("channel", EvidenceChannel.sms_forward),
            direction=data.get("direction", EvidenceDirection.debit),
            amount=float(data.get("amount", 0)),
            currency=data.get("currency", "UGX"),
            counterparty=data.get("counterparty", ""),
            reference=data.get("reference"),
            account_hint=data.get("accountHint"),
            balance_after=data.get("balanceAfter"),
            occurred_at=_ts(data.get("occurredAt")) or datetime.now(timezone.utc),
            raw_text=data.get("rawText"),
            status=data.get("status", EvidenceStatus.unmatched),
            matched_bill_id=data.get("matchedBillId"),
            match_score=data.get("matchScore"),
            created_at=_ts(data.get("createdAt")),
        )

    def to_firestore(self) -> dict:
        return {
            "uid": self.uid,
            "channel": self.channel.value,
            "direction": self.direction.value,
            "amount": self.amount,
            "currency": self.currency,
            "counterparty": self.counterparty,
            "reference": self.reference,
            "accountHint": self.account_hint,
            "balanceAfter": self.balance_after,
            "occurredAt": self.occurred_at,
            "rawText": self.raw_text,
            "status": self.status.value,
            "matchedBillId": self.matched_bill_id,
            "matchScore": self.match_score,
            "dedupeHash": self.dedupe_hash,
        }
