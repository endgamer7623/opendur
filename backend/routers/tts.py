"""
TTS router — POST /tts/speak

Priority chain:
  1. ElevenLabs TTS   (jessica MP3 — the app's primary voice)
  2. local flutter_tts (always available fallback)

Returns:
  • use_local=false + audio_base64 + audio_format → Flutter plays the cloud audio
  • use_local=true                                 → Flutter speaks locally
"""
from __future__ import annotations

import base64

from fastapi import APIRouter, Depends
from pydantic import BaseModel

from core.dependencies import get_current_uid
from services.quota_service import (
    should_use_elevenlabs_tts,
    mark_elevenlabs_exhausted,
    status as quota_status,
)

router = APIRouter(prefix="/tts", tags=["tts"])


class TTSRequest(BaseModel):
    text: str
    mood_band: str = "neutral"


class TTSResponse(BaseModel):
    use_local: bool
    audio_base64: str = ""
    audio_format: str = "wav"   # "wav" or "mp3"
    engine: str = "local"
    mood_band: str = "neutral"


@router.post("/speak", response_model=TTSResponse)
async def speak(
    req: TTSRequest,
    uid: str = Depends(get_current_uid),
) -> TTSResponse:
    text = req.text.strip()
    if not text:
        return TTSResponse(use_local=True, engine="local", mood_band=req.mood_band)

    print(f"  🔊 [tts] /speak | uid={uid[:8]}… | {len(text)} chars")

    # ── 1. ElevenLabs TTS (jessica) ───────────────────────────────────────────
    if should_use_elevenlabs_tts():
        try:
            from services.elevenlabs_service import elevenlabs_speak
            mp3_bytes = await elevenlabs_speak(text, req.mood_band)
            print(f"  ✅ [tts] ElevenLabs ✓")
            return TTSResponse(
                use_local=False,
                audio_base64=base64.b64encode(mp3_bytes).decode(),
                audio_format="mp3",
                engine="elevenlabs",
                mood_band=req.mood_band,
            )
        except Exception as e:
            if "quota" in str(e).lower() or "limit" in str(e).lower():
                mark_elevenlabs_exhausted()
            print(f"  ⚠️  [tts] ElevenLabs failed ({e}) — falling back to local")

    # ── 2. Local flutter_tts ──────────────────────────────────────────────────
    return TTSResponse(use_local=True, engine="local", mood_band=req.mood_band)


@router.get("/quota")
async def tts_quota(uid: str = Depends(get_current_uid)) -> dict:
    return quota_status()
