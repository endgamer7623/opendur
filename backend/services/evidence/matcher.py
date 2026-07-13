"""
Deterministic bill matcher for EvidenceEvents.

match_event() → (bill_id | None, score: float)

Scoring weights (sum = 1.0):
  Amount      0.50 — within 1% or 500 UGX → 1.0; linear decay to 0 at ±15%
  Counterparty 0.30 — rapidfuzz token_set_ratio vs bill name + expectedCounterparties
  Timing      0.15 — 1.0 on/just-after due date, decays to 0 at window edges
  Method      0.05 — accountHint consistent with paymentMethodHint

Thresholds:
  >= 0.85  → auto-match
  0.60–0.85 → ambiguous
  < 0.60   → no match
"""
from __future__ import annotations

from datetime import datetime, timedelta, timezone
from typing import Optional

from rapidfuzz import fuzz

from models.evidence_event import EvidenceDirection, EvidenceEvent


# Grace window by bill category (days after due date still valid)
_GRACE: dict[str, int] = {
    "rent": 3,
    "loan": 3,
    "utility": 5,
    "subscription": 7,
    "insurance": 5,
    "other": 5,
}

# Noise tokens to strip before counterparty comparison
_NOISE = {
    "ltd", "limited", "ug", "uganda", "africa", "paybill",
    "pay", "mtn", "airtel", "money", "mobile", "telecom",
}

# Thresholds
AUTO_MATCH_THRESHOLD = 0.85
AMBIGUOUS_THRESHOLD = 0.60


def _strip_noise(name: str) -> str:
    tokens = name.lower().split()
    return " ".join(t for t in tokens if t not in _NOISE).strip()


def _amount_score(event_amount: float, bill_amount: float) -> float:
    if bill_amount <= 0:
        return 0.0
    diff_pct = abs(event_amount - bill_amount) / bill_amount
    diff_abs = abs(event_amount - bill_amount)
    if diff_pct <= 0.01 or diff_abs <= 500:
        return 1.0
    if diff_pct >= 0.15:
        return 0.0
    # Linear decay from 1.0 at 1% to 0.0 at 15%
    return 1.0 - (diff_pct - 0.01) / 0.14


def _counterparty_score(event_cp: str, bill_name: str, expected: list[str]) -> float:
    candidates = [bill_name] + expected
    event_clean = _strip_noise(event_cp)
    best = 0.0
    for candidate in candidates:
        candidate_clean = _strip_noise(candidate)
        ratio = fuzz.token_set_ratio(event_clean, candidate_clean) / 100.0
        if ratio > best:
            best = ratio
    return best


def _timing_score(occurred_at: datetime, next_due: datetime, category: str) -> float:
    grace = _GRACE.get(category, 5)
    if occurred_at.tzinfo is None:
        occurred_at = occurred_at.replace(tzinfo=timezone.utc)
    if next_due.tzinfo is None:
        next_due = next_due.replace(tzinfo=timezone.utc)

    # Window: 10 days before due → grace days after due
    window_start = next_due - timedelta(days=10)
    window_end = next_due + timedelta(days=grace)
    total_window = (window_end - window_start).total_seconds()

    if occurred_at < window_start or occurred_at > window_end:
        return 0.0

    # Peak score at next_due + 0..1 days; decay toward edges
    dist_from_due = abs((occurred_at - next_due).total_seconds())
    # Perfect: within 1 day of due date
    if dist_from_due <= 86400:
        return 1.0
    # Decay: max dist is 10 days (before) or grace days (after)
    max_dist = max(timedelta(days=10).total_seconds(), timedelta(days=grace).total_seconds())
    return max(0.0, 1.0 - (dist_from_due - 86400) / max_dist)


def _method_score(account_hint: Optional[str], payment_hint: Optional[str]) -> float:
    if not account_hint or not payment_hint:
        return 0.5  # neutral when unknown
    # Subscription cards often tagged as card/subscription
    ah = account_hint.lower()
    ph = payment_hint.lower()
    if ph == "subscription" and ("*" in ah or ah.isdigit()):
        return 1.0
    if ph == "wallet" and any(w in ah for w in ["airtel", "mtn", "mobile"]):
        return 1.0
    if ph == "card" and any(c in ah for c in ["visa", "mc", "mastercard", "*"]):
        return 1.0
    return 0.3


def match_event(
    event: EvidenceEvent,
    db,
    uid: str,
    exclude_bill_id: Optional[str] = None,
) -> tuple[Optional[str], float]:
    """
    Returns (best_bill_id, score) or (None, score).
    Only debit events are matched — credit events don't verify bills.
    """
    if event.direction != EvidenceDirection.debit:
        return None, 0.0

    # Single-field query; additional filtering in Python (CLAUDE.md rule)
    docs = (
        db.collection("users")
        .document(uid)
        .collection("bills")
        .where("isPaid", "==", False)
        .stream()
    )

    best_id: Optional[str] = None
    best_score: float = 0.0

    for doc in docs:
        bill_id = doc.id
        if bill_id == exclude_bill_id:
            continue

        data = doc.to_dict() or {}

        # Only consider bills in attested / evidence_pending state
        vs = data.get("verificationState", "attested")
        if vs not in ("attested", "evidence_pending"):
            continue

        bill_amount = float(data.get("amount", 0))
        bill_name = data.get("name", "")
        category = data.get("category", "other")
        expected_cp: list[str] = data.get("expectedCounterparties", [])
        payment_hint: Optional[str] = data.get("paymentMethodHint")

        raw_due = data.get("nextDueDate")
        if raw_due is None:
            continue
        if hasattr(raw_due, "datetime"):
            next_due = raw_due.datetime
        elif hasattr(raw_due, "to_datetime"):
            next_due = raw_due.to_datetime()
        else:
            next_due = raw_due

        a_score = _amount_score(event.amount, bill_amount)
        c_score = _counterparty_score(event.counterparty, bill_name, expected_cp)
        t_score = _timing_score(event.occurred_at, next_due, category)
        m_score = _method_score(event.account_hint, payment_hint)

        score = 0.50 * a_score + 0.30 * c_score + 0.15 * t_score + 0.05 * m_score

        if score > best_score:
            best_score = score
            best_id = bill_id

    if best_score >= AUTO_MATCH_THRESHOLD:
        return best_id, best_score
    if best_score >= AMBIGUOUS_THRESHOLD:
        return best_id, best_score  # caller must distinguish using threshold constants
    return None, best_score
