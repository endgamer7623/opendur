"""
TTS router — POST /tts/speak

Priority chain:
  1. Google Gemini TTS  (Achernar WAV, best quality, 10 RPD free)
  2. ElevenLabs TTS     (George MP3, great quality, 10k chars/month free)
  3. local flutter_tts  (always available)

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
    should_use_cloud_tts,
    should_use_elevenlabs_tts,
    mark_gemini_tts_daily_exhausted,
    mark_elevenlabs_exhausted,
    decrement,
    status as quota_status,
)

router = APIRouter(prefix="/tts", tags=["tts"])


class TTSRequest(BaseModel):
    text: str


class TTSResponse(BaseModel):
    use_local: bool
    audio_base64: str = ""
    audio_format: str = "wav"   # "wav" or "mp3"
    engine: str = "local"


@router.post("/speak", response_model=TTSResponse)
async def speak(
    req: TTSRequest,
    uid: str = Depends(get_current_uid),
) -> TTSResponse:
    text = req.text.strip()
    if not text:
        return TTSResponse(use_local=True, engine="local")

    q = quota_status()
    print(
        f"  🔊 [tts] /speak | uid={uid[:8]}… | "
        f"{len(text)} chars | quota={q['remaining']} [{q['level']}]"
    )

    # ── 1. Google Gemini TTS (Achernar) ───────────────────────────────────────
    if should_use_cloud_tts(text):
        try:
            from services.google_ai_service import google_speak
            wav_bytes = await google_speak(text)
            remaining = decrement(1)
            print(f"  ✅ [tts] Achernar ✓ | quota now {remaining}")
            return TTSResponse(
                use_local=False,
                audio_base64=base64.b64encode(wav_bytes).decode(),
                audio_format="wav",
                engine="google_achernar",
            )
        except Exception as e:
            err = str(e)
            if "429" in err and ("PerDay" in err or "depleted" in err.lower() or "prepayment" in err.lower()):
                mark_gemini_tts_daily_exhausted()
            print(f"  ⚠️  [tts] Google TTS failed ({e}) — trying ElevenLabs")

    # ── 2. ElevenLabs TTS (George) ────────────────────────────────────────────
    if should_use_elevenlabs_tts():
        try:
            from services.elevenlabs_service import elevenlabs_speak
            mp3_bytes = await elevenlabs_speak(text)
            print(f"  ✅ [tts] ElevenLabs ✓")
            return TTSResponse(
                use_local=False,
                audio_base64=base64.b64encode(mp3_bytes).decode(),
                audio_format="mp3",
                engine="elevenlabs",
            )
        except Exception as e:
            if "quota" in str(e).lower() or "limit" in str(e).lower():
                mark_elevenlabs_exhausted()
            print(f"  ⚠️  [tts] ElevenLabs failed ({e}) — falling back to local")

    # ── 3. Local flutter_tts ──────────────────────────────────────────────────
    return TTSResponse(use_local=True, engine="local")


@router.get("/quota")
async def tts_quota(uid: str = Depends(get_current_uid)) -> dict:
    return quota_status()
