"""
Quota service — tracks monthly cloud AI usage and provider availability.

Budget: 300 units/month (1 unit = 1 STT call). Surfaced via /transcribe/quota
and /tts/quota for the client's usage meter. State persisted to
quota_state.json; auto-resets on the 1st of each month.

STT (AssemblyAI) and TTS (ElevenLabs) are each the app's sole cloud provider,
so there is no cloud-vs-local routing tier any more — a call goes to the
provider unless its runtime block flag is set (bad key / quota / hard failure).
"""
from __future__ import annotations

import json
from datetime import datetime
from pathlib import Path
from threading import Lock
from typing import Literal

_STATE_FILE = Path(__file__).parent.parent / "quota_state.json"
_MONTHLY_BUDGET = 300
_lock = Lock()

# Runtime block flags — set when a provider hard-fails (bad key / quota).
# Reset automatically on server restart.
_assemblyai_blocked = False
_elevenlabs_blocked = False


def mark_assemblyai_exhausted() -> None:
    global _assemblyai_blocked
    _assemblyai_blocked = True
    print("  🚫 [Quota] AssemblyAI STT failed — STT disabled until restart")


def should_use_assemblyai_stt() -> bool:
    """True if the AssemblyAI key is configured and not blocked."""
    if _assemblyai_blocked:
        return False
    from core.config import get_settings
    return bool(get_settings().assemblyai_api_key)


def mark_elevenlabs_exhausted() -> None:
    global _elevenlabs_blocked
    _elevenlabs_blocked = True
    print("  🚫 [Quota] ElevenLabs TTS failed — local TTS only until restart")


def should_use_elevenlabs_tts() -> bool:
    """True if ElevenLabs key is configured and not blocked."""
    if _elevenlabs_blocked:
        return False
    from core.config import get_settings
    return bool(get_settings().elevenlabs_api_key)

QuotaLevel = Literal["generous", "moderate", "strict", "critical"]


# ── Persistence ───────────────────────────────────────────────────────────────

def _today() -> tuple[int, int]:
    now = datetime.now()
    return now.year, now.month


def _load() -> dict:
    if _STATE_FILE.exists():
        try:
            return json.loads(_STATE_FILE.read_text(encoding="utf-8"))
        except Exception:
            pass
    y, m = _today()
    return {"remaining": _MONTHLY_BUDGET, "year": y, "month": m}


def _save(state: dict) -> None:
    try:
        _STATE_FILE.write_text(json.dumps(state, indent=2), encoding="utf-8")
    except Exception as e:
        print(f"  ⚠️ [Quota] Could not persist state: {e}")


def _maybe_reset(state: dict) -> dict:
    y, m = _today()
    if state.get("year") != y or state.get("month") != m:
        print(f"  📅 [Quota] New month — resetting budget to {_MONTHLY_BUDGET}")
        state = {"remaining": _MONTHLY_BUDGET, "year": y, "month": m}
        _save(state)
    return state


# ── Public API ────────────────────────────────────────────────────────────────

def get_remaining() -> int:
    with _lock:
        return int(_maybe_reset(_load()).get("remaining", 0))


def decrement(n: int = 1) -> int:
    """Decrement quota by n units. Returns new remaining."""
    with _lock:
        state = _maybe_reset(_load())
        state["remaining"] = max(0, int(state.get("remaining", 0)) - n)
        _save(state)
        remaining = state["remaining"]
    print(f"  📊 [Quota] Used {n} unit(s) — {remaining} remaining")
    return remaining


def level() -> QuotaLevel:
    r = get_remaining()
    if r > 200: return "generous"
    if r > 100: return "moderate"
    if r > 20:  return "strict"
    return "critical"


def _day_bonus() -> float:
    day = datetime.now().day
    if day <= 7:  return 1.2
    if day <= 21: return 1.0
    return 0.8


def status() -> dict:
    r = get_remaining()
    return {
        "remaining": r,
        "monthly_budget": _MONTHLY_BUDGET,
        "level": level(),
        "day_of_month": datetime.now().day,
        "day_bonus": _day_bonus(),
    }
