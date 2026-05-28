"""
Google AI services — Speech-to-Text and Text-to-Speech via Gemini API.

Single GEMINI_API_KEY covers both:
  STT — Gemini 1.5 Flash (audio understanding / transcription)
  TTS — Gemini 2.5 Flash Preview TTS, Achernar voice

Both are available on the Gemini free tier.
"""
from __future__ import annotations

import io
import wave


def _get_client():
    from google import genai
    from core.config import get_settings
    key = get_settings().gemini_api_key
    if not key:
        raise RuntimeError(
            "GEMINI_API_KEY is not set. "
            "Add it to your .env file: GEMINI_API_KEY=your_key_here"
        )
    return genai.Client(api_key=key)


# ── Speech-to-Text ────────────────────────────────────────────────────────────

async def google_transcribe(audio_bytes: bytes) -> str:
    """Transcribe WAV audio using Gemini 1.5 Flash audio understanding.

    Returns the transcript string.
    Raises RuntimeError on any failure (caller falls back to Whisper).
    """
    print(f"  🎙️ [GoogleAI] STT — {len(audio_bytes)//1024}KB via Gemini 1.5 Flash")
    from google.genai import types

    client = _get_client()
    audio_part = types.Part.from_bytes(data=audio_bytes, mime_type="audio/wav")

    response = await client.aio.models.generate_content(
        model="gemini-2.0-flash",
        contents=[
            (
                "Transcribe the speech in this audio clip exactly as spoken. "
                "Return ONLY the spoken words — no labels, no punctuation corrections, "
                "no commentary. If the audio is silent or unintelligible, return an empty string."
            ),
            audio_part,
        ],
    )

    text = (response.text or "").strip()
    print(f"  🎙️ [GoogleAI] STT transcript: '{text[:80]}'")
    return text


# ── Text-to-Speech ────────────────────────────────────────────────────────────

_VOICE_NAME = "Achernar"
_TTS_MODEL  = "gemini-2.5-flash-preview-tts"
_PCM_RATE   = 24_000   # Gemini TTS output: 16-bit signed PCM at 24 kHz


def _pcm_to_wav(pcm: bytes, rate: int = _PCM_RATE) -> bytes:
    """Wrap raw 16-bit mono PCM bytes in a standard WAV container."""
    buf = io.BytesIO()
    with wave.open(buf, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(pcm)
    return buf.getvalue()


async def google_speak(text: str) -> bytes:
    """Synthesise speech using Gemini TTS with the Achernar voice.

    Returns WAV bytes.
    Raises RuntimeError on any failure (caller falls back to flutter_tts).
    """
    print(f"  🔊 [GoogleAI] TTS [{_VOICE_NAME}] '{text[:60]}{'…' if len(text) > 60 else ''}'")
    from google.genai import types

    client = _get_client()
    response = await client.aio.models.generate_content(
        model=_TTS_MODEL,
        contents=text,
        config=types.GenerateContentConfig(
            response_modalities=["AUDIO"],
            speech_config=types.SpeechConfig(
                voice_config=types.VoiceConfig(
                    prebuilt_voice_config=types.PrebuiltVoiceConfig(
                        voice_name=_VOICE_NAME,
                    )
                )
            ),
        ),
    )

    part = response.candidates[0].content.parts[0]
    pcm: bytes = part.inline_data.data
    wav = _pcm_to_wav(pcm)
    print(f"  🔊 [GoogleAI] TTS done — {len(wav)//1024}KB WAV")
    return wav
