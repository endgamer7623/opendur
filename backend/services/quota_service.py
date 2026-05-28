"""
Quota service — tracks monthly cloud AI usage and routes STT/TTS calls.

Budget: 300 units/month (1 unit = 1 STT call or 1 TTS call).
State persisted to quota_state.json; auto-resets on the 1st of each month.

Routing tiers
─────────────
  GENEROUS  (>200 remaining) — cloud-first, no restrictions
  MODERATE  (100–200)        — cloud for longer audio/text
  STRICT    (20–100)         — cloud only for complex/long content
  CRITICAL  (<20)            — local only; complex TTS queued

Day-of-month adjustment
───────────────────────
  Days  1–7  : ×1.2 (20% more generous — plenty of month left)
  Days  8–21 : ×1.0 (standard)
  Days 22–31 : ×0.8 (20% stricter — month is nearly over)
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

# Runtime daily-exhaustion flags — set when a 429 "PerDay" limit is received.
# Resets automatically on server restart (which happens across days in practice).
_stt_daily_blocked = False
_tts_daily_blocked = False


def mark_gemini_stt_daily_exhausted() -> None:
    global _stt_daily_blocked
    _stt_daily_blocked = True
    print("  🚫 [Quota] Gemini STT daily quota exhausted — Whisper only until restart")


def mark_gemini_tts_daily_exhausted() -> None:
    global _tts_daily_blocked
    _tts_daily_blocked = True
    print("  🚫 [Quota] Gemini TTS daily quota exhausted — trying ElevenLabs next")


_elevenlabs_blocked = False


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


# ── Routing decisions ─────────────────────────────────────────────────────────

def should_use_cloud_stt(audio_duration_sec: float = 0) -> bool:
    """True → route to Google Gemini STT; False → use local Whisper."""
    if _stt_daily_blocked:  return False
    lv = level()
    if lv == "critical":  return False
    if lv == "generous":  return True
    bonus = _day_bonus()
    if lv == "moderate":
        return audio_duration_sec == 0 or audio_duration_sec >= (2.5 / bonus)
    # strict
    return audio_duration_sec >= (5.0 / bonus)


def should_use_cloud_tts(text: str) -> bool:
    """True → route to Google Gemini TTS (Achernar); False → use local flutter_tts.

    gemini-2.5-flash-preview-tts has only 10 RPD on the free tier.
    Reserve Achernar for responses long enough that voice quality matters.
    """
    if _tts_daily_blocked:  return False
    lv = level()
    if lv == "critical":  return False
    bonus = _day_bonus()
    # generous: only use Achernar for replies longer than 80 chars
    if lv == "generous":  return len(text) > int(80 / bonus)
    if lv == "moderate":  return len(text) > int(120 / bonus)
    # strict
    return len(text) > int(200 / bonus)


def status() -> dict:
    r = get_remaining()
    return {
        "remaining": r,
        "monthly_budget": _MONTHLY_BUDGET,
        "level": level(),
        "day_of_month": datetime.now().day,
        "day_bonus": _day_bonus(),
    }
