"""
Transcription router — POST /transcribe/audio

Primary:  Google Gemini 1.5 Flash STT (when quota allows)
Fallback: faster-Whisper (local, always available)

Quota routing logic is in services/quota_service.py.
"""
from __future__ import annotations

import re

from fastapi import APIRouter, Depends, UploadFile, File

from core.dependencies import get_current_uid
from services.whisper_service import transcribe as whisper_transcribe
from services.quota_service import should_use_cloud_stt, decrement, status as quota_status

router = APIRouter(prefix="/transcribe", tags=["transcribe"])

# Backstop noise filter — catches pure filler strings that Whisper sometimes
# returns for mumbles (e.g. "um", "uh uh", "mmm").  Allows repetition so
# "um uh um" is caught as well as a single "uh".
# Word-count judgment is owned by the Flutter client (voice_service.dart
# _isMeaningfulTranscript); this layer only catches the trivially obvious.
_FILLER_RE = re.compile(
    r'^[\s\W]*((um+|uh+|hmm+|mm+|ah+|oh+|er+)[\s.,!?]*)+$',
    re.IGNORECASE,
)


def _is_noise(text: str) -> bool:
    stripped = text.strip()
    if not stripped:
        return True
    if _FILLER_RE.match(stripped):
        return True
    return False


@router.post("/audio")
async def transcribe_audio(
    audio: UploadFile = File(...),
    uid: str = Depends(get_current_uid),
) -> dict:
    """Transcribe WAV audio — Gemini STT when quota allows, Whisper otherwise."""
    audio_bytes = await audio.read()

    # Estimate duration: 16-bit mono 16 kHz ≈ 32 KB/s (minus 44-byte WAV header)
    duration_sec = max(0.0, (len(audio_bytes) - 44) / 32_000)
    q = quota_status()
    print(
        f"  🎙️ [transcribe] /audio | uid={uid[:8]}… | "
        f"{len(audio_bytes)//1024}KB ({duration_sec:.1f}s) | "
        f"quota={q['remaining']} [{q['level']}]"
    )

    if should_use_cloud_stt(duration_sec):
        try:
            from services.google_ai_service import google_transcribe
            text = await google_transcribe(audio_bytes)
            remaining = decrement(1)
            if _is_noise(text):
                print(f"  🔇 [transcribe] Noise transcript filtered (Google STT): '{text[:40]}'")
                return {"text": "", "engine": "google_gemini"}
            print(f"  ✅ [transcribe] Google STT ✓ | quota now {remaining}")
            return {"text": text, "engine": "google_gemini"}
        except Exception as e:
            err = str(e)
            if "429" in err and ("PerDay" in err or "depleted" in err.lower() or "prepayment" in err.lower()):
                from services.quota_service import mark_gemini_stt_daily_exhausted
                mark_gemini_stt_daily_exhausted()
            print(f"  ⚠️  [transcribe] Google STT failed ({e}) — falling back to Whisper")

    # Local fallback
    text = await whisper_transcribe(audio_bytes)
    if _is_noise(text):
        print(f"  🔇 [transcribe] Noise transcript filtered: '{text[:40]}'")
        return {"text": "", "engine": "whisper"}
    return {"text": text, "engine": "whisper"}


@router.get("/quota")
async def get_quota(uid: str = Depends(get_current_uid)) -> dict:
    """Return current quota status (remaining, level, monthly budget)."""
    return quota_status()
