"""
Transcription router — POST /transcribe/audio

Engine: AssemblyAI (the app's only STT provider). No local fallback.
"""
from __future__ import annotations

import re

from fastapi import APIRouter, Depends, UploadFile, File

from core.dependencies import get_current_uid
from services.quota_service import (
    should_use_assemblyai_stt,
    mark_assemblyai_exhausted,
    decrement,
    status as quota_status,
)

router = APIRouter(prefix="/transcribe", tags=["transcribe"])

# Backstop noise filter — catches pure filler strings sometimes returned for
# mumbles (e.g. "um", "uh uh", "mmm").  Allows repetition so "um uh um" is
# caught as well as a single "uh".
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
    """Transcribe WAV audio via AssemblyAI."""
    audio_bytes = await audio.read()

    # Estimate duration: 16-bit mono 16 kHz ≈ 32 KB/s (minus 44-byte WAV header)
    duration_sec = max(0.0, (len(audio_bytes) - 44) / 32_000)
    print(
        f"  🎙️ [transcribe] /audio | uid={uid[:8]}… | "
        f"{len(audio_bytes)//1024}KB ({duration_sec:.1f}s)"
    )

    if not should_use_assemblyai_stt():
        print("  ⚠️  [transcribe] AssemblyAI unavailable (no key or blocked)")
        return {"text": "", "engine": "assemblyai"}

    try:
        from services.assemblyai_service import assemblyai_transcribe
        text = await assemblyai_transcribe(audio_bytes)
        if _is_noise(text):
            # Silence / filler → don't charge a quota unit.
            print(f"  🔇 [transcribe] Noise transcript filtered: '{text[:40]}'")
            return {"text": "", "engine": "assemblyai"}
        decrement(1)
        return {"text": text, "engine": "assemblyai"}
    except Exception as e:
        err = str(e).lower()
        if "401" in err or "unauthorized" in err or "insufficient" in err or "quota" in err:
            mark_assemblyai_exhausted()
        print(f"  ⚠️  [transcribe] AssemblyAI failed ({e})")
        return {"text": "", "engine": "assemblyai"}


@router.get("/quota")
async def get_quota(uid: str = Depends(get_current_uid)) -> dict:
    """Return current quota status (remaining, level, monthly budget)."""
    return quota_status()
