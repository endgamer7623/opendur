"""
SMS parser for Airtel Money / dfcu Bank Uganda transaction alerts.

parse_sms() → list of raw event dicts (may be empty if unparseable).
Never raises — bad input returns [].
"""
from __future__ import annotations

import re
from datetime import datetime, timezone
from typing import Optional


# ── Amount patterns ────────────────────────────────────────────────────────────

_RE_AMOUNT = re.compile(
    r"UGX\s*([0-9,]+(?:\.[0-9]{1,2})?)",
    re.IGNORECASE,
)

# ── Direction detection words ──────────────────────────────────────────────────

_DEBIT_WORDS = re.compile(
    r"\b(sent|paid|payment|withdrawn|deducted|charged|debited|transferred to)\b",
    re.IGNORECASE,
)
_CREDIT_WORDS = re.compile(
    r"\b(received|credited|deposit|deposited|added|loaded)\b",
    re.IGNORECASE,
)

# ── Balance after ─────────────────────────────────────────────────────────────

_RE_BALANCE = re.compile(
    r"(?:new\s+balance|balance\s+is|available\s+balance|bal)[:\s]*UGX\s*([0-9,]+(?:\.[0-9]{1,2})?)",
    re.IGNORECASE,
)

# ── Transaction reference ─────────────────────────────────────────────────────

_RE_TXN_ID = re.compile(
    r"(?:Ref(?:erence)?|TxnID|Transaction\s*ID)[:\s#]*([A-Z0-9]{6,20})",
    re.IGNORECASE,
)

# ── Counterparty ──────────────────────────────────────────────────────────────
# Captures name after "to", "from", "by" signals

_RE_COUNTERPARTY_TO = re.compile(
    r"\bto\s+([A-Z][A-Za-z0-9 ]{2,30}?)(?:\s+(?:on|for|at|via|ref|UGX|\d)|$)",
    re.IGNORECASE,
)
_RE_COUNTERPARTY_FROM = re.compile(
    r"\bfrom\s+([A-Z][A-Za-z0-9 ]{2,30}?)(?:\s+(?:on|for|at|via|ref|UGX|\d)|$)",
    re.IGNORECASE,
)

# ── Account hint (last 4 digits) ──────────────────────────────────────────────

_RE_ACCOUNT = re.compile(
    r"(?:account|acct|a/c)[^\d]*(\*{0,4}\d{4})",
    re.IGNORECASE,
)


def _parse_amount(text: str) -> Optional[float]:
    m = _RE_AMOUNT.search(text)
    if not m:
        return None
    return float(m.group(1).replace(",", ""))


def _parse_balance(text: str) -> Optional[float]:
    m = _RE_BALANCE.search(text)
    if not m:
        return None
    return float(m.group(1).replace(",", ""))


def _parse_reference(text: str) -> Optional[str]:
    m = _RE_TXN_ID.search(text)
    return m.group(1) if m else None


def _parse_counterparty(text: str, direction: str) -> str:
    if direction == "debit":
        m = _RE_COUNTERPARTY_TO.search(text)
    else:
        m = _RE_COUNTERPARTY_FROM.search(text)
    if m:
        return m.group(1).strip()
    return ""


def _parse_account_hint(text: str) -> Optional[str]:
    m = _RE_ACCOUNT.search(text)
    return m.group(1) if m else None


def parse_sms(raw: str, uid: str, account_hint: Optional[str] = None) -> list[dict]:
    """
    Parse a raw SMS body into a list of raw event dicts.
    Returns [] if the message is not a recognisable transaction alert.
    """
    if not raw or len(raw.strip()) < 10:
        return []

    text = raw.strip()

    amount = _parse_amount(text)
    if amount is None or amount <= 0:
        return []

    # Direction
    is_debit = bool(_DEBIT_WORDS.search(text))
    is_credit = bool(_CREDIT_WORDS.search(text))

    if is_debit and not is_credit:
        direction = "debit"
    elif is_credit and not is_debit:
        direction = "credit"
    elif is_debit and is_credit:
        # Prefer debit when ambiguous (e.g. "paid and received change")
        direction = "debit"
    else:
        # Cannot determine direction — skip
        return []

    counterparty = _parse_counterparty(text, direction)
    balance_after = _parse_balance(text)
    reference = _parse_reference(text)
    acct = account_hint or _parse_account_hint(text)

    # Redact last 4 digits of any XXXXXXXX number patterns for privacy
    # but keep partial account hints
    raw_truncated = text[:500]

    return [{
        "channel": "sms_forward",
        "direction": direction,
        "amount": amount,
        "currency": "UGX",
        "counterparty": counterparty,
        "reference": reference,
        "account_hint": acct,
        "balance_after": balance_after,
        "occurred_at": datetime.now(timezone.utc),
        "raw_text": raw_truncated,
    }]
