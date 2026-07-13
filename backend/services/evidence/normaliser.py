"""
Normaliser — upserts a raw event dict into Firestore as an EvidenceEvent.

Returns (event, created: bool).
If an existing doc has status != unmatched the user has already resolved it,
so we leave it untouched and return created=False.
"""
from __future__ import annotations

from datetime import datetime, timezone
from typing import Optional

from google.cloud.firestore import SERVER_TIMESTAMP

from models.evidence_event import (
    EvidenceChannel,
    EvidenceDirection,
    EvidenceEvent,
    EvidenceStatus,
)


def normalise_and_store(
    raw: dict,
    db,
    uid: str,
) -> tuple[EvidenceEvent, bool]:
    """
    raw keys (snake_case):
      channel, direction, amount, currency, counterparty,
      reference, account_hint, balance_after, occurred_at, raw_text
    """
    occurred_at: datetime = raw["occurred_at"]
    if occurred_at.tzinfo is None:
        occurred_at = occurred_at.replace(tzinfo=timezone.utc)

    dedupe_hash = EvidenceEvent.make_dedupe_hash(
        uid=uid,
        amount=raw["amount"],
        occurred_at=occurred_at,
        reference=raw.get("reference"),
        counterparty=raw.get("counterparty", ""),
    )

    ref = (
        db.collection("users")
        .document(uid)
        .collection("evidence")
        .document(dedupe_hash)
    )
    existing = ref.get()

    if existing.exists:
        existing_data = existing.to_dict() or {}
        existing_status = existing_data.get("status", EvidenceStatus.unmatched.value)
        if existing_status != EvidenceStatus.unmatched.value:
            # User already resolved — don't overwrite
            return EvidenceEvent.from_firestore(dedupe_hash, existing_data), False

    # Build the event object
    raw_text = raw.get("raw_text") or ""
    event = EvidenceEvent(
        dedupe_hash=dedupe_hash,
        uid=uid,
        channel=EvidenceChannel(raw["channel"]),
        direction=EvidenceDirection(raw["direction"]),
        amount=float(raw["amount"]),
        currency=raw.get("currency", "UGX"),
        counterparty=raw.get("counterparty", ""),
        reference=raw.get("reference"),
        account_hint=raw.get("account_hint"),
        balance_after=raw.get("balance_after"),
        occurred_at=occurred_at,
        raw_text=raw_text[:500] if raw_text else None,
        status=EvidenceStatus.unmatched,
    )

    doc = event.to_firestore()
    doc["createdAt"] = SERVER_TIMESTAMP

    ref.set(doc, merge=True)
    return event, True
