"""
Shared mutation helpers called by both the channel sync and the resolve router.
Keeps the state-machine writes in one place.
"""
from __future__ import annotations

from datetime import datetime, timezone

from google.cloud.firestore import SERVER_TIMESTAMP

from models.evidence_event import EvidenceEvent, EvidenceStatus


def apply_match(db, uid: str, event: EvidenceEvent, bill_id: str, score: float) -> None:
    """
    Sets event status=matched and bill verificationState=verified.
    Called by the matcher on auto-match (score >= 0.85) and by the
    resolve router on user confirm.
    """
    now = datetime.now(timezone.utc)

    # Update the evidence event
    event_ref = (
        db.collection("users")
        .document(uid)
        .collection("evidence")
        .document(event.dedupe_hash)
    )
    event_ref.update({
        "status": EvidenceStatus.matched.value,
        "matchedBillId": bill_id,
        "matchScore": round(score, 4),
    })

    # Update the bill
    bill_ref = (
        db.collection("users")
        .document(uid)
        .collection("bills")
        .document(bill_id)
    )
    bill_ref.update({
        "verificationState": "verified",
        "verifiedEvidenceId": event.dedupe_hash,
        "verifiedAt": now,
        "updatedAt": SERVER_TIMESTAMP,
    })


def mark_ambiguous(db, uid: str, event: EvidenceEvent) -> None:
    """
    Sets event status=ambiguous. Does NOT touch the bill —
    the user must resolve manually via POST /events/{id}/resolve.
    """
    event_ref = (
        db.collection("users")
        .document(uid)
        .collection("evidence")
        .document(event.dedupe_hash)
    )
    event_ref.update({"status": EvidenceStatus.ambiguous.value})
