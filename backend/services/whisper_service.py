"""
Whisper transcription service — faster-whisper (local CPU inference).
Model: base.en (~145 MB, auto-downloaded to ~/.cache/huggingface/hub/ on first use).
No API key required.
"""
from __future__ import annotations

import logging
import os
import tempfile

logger = logging.getLogger(__name__)

_model = None


def _get_model():
    global _model
    if _model is None:
        logger.info("🎙️ [Whisper] Loading base.en model (first call — may download ~145 MB)…")
        from faster_whisper import WhisperModel
        _model = WhisperModel("base.en", device="cpu", compute_type="int8")
        logger.info("🎙️ [Whisper] Model ready.")
    return _model


async def transcribe(audio_bytes: bytes, language: str = "en") -> str:
    """Transcribe WAV bytes → text using local Whisper. Returns '' on failure."""
    if not audio_bytes:
        return ""

    model = _get_model()

    tmp_path = None
    try:
        with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tmp:
            tmp.write(audio_bytes)
            tmp_path = tmp.name

        segments, _ = model.transcribe(
            tmp_path,
            language=language,
            vad_filter=True,
            vad_parameters={"min_silence_duration_ms": 300},
        )
        text = " ".join(s.text.strip() for s in segments).strip()
        logger.info(f"🎙️ [Whisper] Transcript: '{text[:80]}'")
        return text
    except Exception as e:
        logger.error(f"🎙️ [Whisper] Transcription error: {e}")
        return ""
    finally:
        if tmp_path:
            try:
                os.unlink(tmp_path)
            except OSError:
                pass
