"""
ElevenLabs TTS service — fallback when Google Gemini TTS quota is exhausted.

Free tier: 10,000 characters/month (~3,000 voice responses).
Model: eleven_flash_v2_5 — lowest latency, good quality.
Voice: George (JBFqnCBsd6RMkjVDRZzb) — warm, natural British voice.

Set ELEVENLABS_API_KEY in .env to enable.
"""
from __future__ import annotations

import asyncio

_VOICE_ID = "cgSgspJ2msm6clMCkdW9"   # Jessica — Playful, Bright, Warm
_MODEL_ID = "eleven_flash_v2_5"         # fastest model, lowest latency


async def elevenlabs_speak(text: str) -> bytes:
    """Synthesise speech via ElevenLabs. Returns MP3 bytes.

    Raises RuntimeError on any failure (caller falls back to local TTS).
    """
    from core.config import get_settings
    key = get_settings().elevenlabs_api_key
    if not key:
        raise RuntimeError("ELEVENLABS_API_KEY is not set.")

    print(f"  🔊 [ElevenLabs] TTS '{text[:60]}{'…' if len(text) > 60 else ''}'")

    def _sync_convert() -> bytes:
        from elevenlabs.client import ElevenLabs
        client = ElevenLabs(api_key=key)
        chunks: list[bytes] = []
        for chunk in client.text_to_speech.convert(
            voice_id=_VOICE_ID,
            text=text,
            model_id=_MODEL_ID,
            output_format="mp3_44100_128",
        ):
            if isinstance(chunk, bytes):
                chunks.append(chunk)
        return b"".join(chunks)

    loop = asyncio.get_event_loop()
    audio = await loop.run_in_executor(None, _sync_convert)
    print(f"  🔊 [ElevenLabs] TTS done — {len(audio) // 1024}KB MP3")
    return audio
