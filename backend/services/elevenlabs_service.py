"""
ElevenLabs TTS service — fallback when Google Gemini TTS quota is exhausted.

Free tier: 10,000 characters/month (~3,000 voice responses).
Model: eleven_flash_v2_5 — lowest latency, good quality.
Voice: George (JBFqnCBsd6RMkjVDRZzb) — warm, natural British voice.

Set ELEVENLABS_API_KEY in .env to enable.
"""
from __future__ import annotations

import asyncio

from elevenlabs import VoiceSettings

_VOICE_ID = "cgSgspJ2msm6clMCkdW9"   # Jessica — Playful, Bright, Warm
_MODEL_ID = "eleven_turbo_v2_5"         # supports style exaggeration; flash does not

# stability: low = expressive/variable, high = flat/monotone
# style: exaggeration 0–1 (only works on turbo/multilingual models)
# use_speaker_boost: helps expressiveness on the warm/energetic bands
_ELEVEN_BAND_SETTINGS: dict[str, dict] = {
    "happy":   {"stability": 0.28, "similarity_boost": 0.75, "style": 0.55, "use_speaker_boost": True},
    "funny":   {"stability": 0.18, "similarity_boost": 0.70, "style": 0.72, "use_speaker_boost": True},
    "neutral": {"stability": 0.55, "similarity_boost": 0.75, "style": 0.15},
    "annoyed": {"stability": 0.82, "similarity_boost": 0.80, "style": 0.05},
    "lazy":    {"stability": 0.97, "similarity_boost": 0.82, "style": 0.00},
}


async def elevenlabs_speak(text: str, mood_band: str = "neutral") -> bytes:
    """Synthesise speech via ElevenLabs. Returns MP3 bytes.

    Raises RuntimeError on any failure (caller falls back to local TTS).
    """
    from core.config import get_settings
    key = get_settings().elevenlabs_api_key
    if not key:
        raise RuntimeError("ELEVENLABS_API_KEY is not set.")

    settings = _ELEVEN_BAND_SETTINGS.get(mood_band, _ELEVEN_BAND_SETTINGS["neutral"])
    print(f"  🔊 [ElevenLabs] TTS '{text[:60]}{'…' if len(text) > 60 else ''}' [{mood_band}]")

    def _sync_convert() -> bytes:
        from elevenlabs.client import ElevenLabs
        client = ElevenLabs(api_key=key)
        chunks: list[bytes] = []
        for chunk in client.text_to_speech.convert(
            voice_id=_VOICE_ID,
            text=text,
            model_id=_MODEL_ID,
            output_format="mp3_44100_128",
            voice_settings=VoiceSettings(**settings),
        ):
            if isinstance(chunk, bytes):
                chunks.append(chunk)
        return b"".join(chunks)

    loop = asyncio.get_event_loop()
    audio = await loop.run_in_executor(None, _sync_convert)
    print(f"  🔊 [ElevenLabs] TTS done — {len(audio) // 1024}KB MP3")
    return audio
