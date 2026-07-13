"""
API credit/quota status tracker.

Modules call mark_no_credits() when an API returns a billing/quota error,
and mark_success() after a successful call. The health endpoint reads this
to show yellow (key present but no credits) instead of green.

State is in-memory only — resets on backend restart, which is intentional:
credits may be topped up between restarts.
"""
from __future__ import annotations

# api_name → "yellow" override (absent = no override, use key-presence check)
_STATUS: dict[str, str] = {}


def mark_no_credits(api: str) -> None:
    """Mark an API as having no credits / quota exceeded → yellow dot."""
    _STATUS[api] = "yellow"
    print(f"  💳 [ApiTracker] {api} → yellow (credit/quota error)")


def mark_success(api: str) -> None:
    """A successful call — clear any previous yellow override."""
    if api in _STATUS:
        _STATUS.pop(api)
        print(f"  💳 [ApiTracker] {api} → cleared (successful call)")


def get_override(api: str) -> str | None:
    """Return override status or None if no override is set."""
    return _STATUS.get(api)


def _is_credit_error(api: str, err: Exception) -> bool:
    """Heuristic: does this exception indicate a billing/quota issue?"""
    msg = str(err).lower()
    if api == "claude":
        return "credit balance" in msg or "insufficient_credits" in msg or "too low to access" in msg
    if api == "openai":
        return "insufficient_quota" in msg or "exceeded your current quota" in msg
    return False
