"""
AssemblyAI transcription service — primary (and only) STT engine.

Flow (async REST API):
  1. Upload raw audio bytes  → POST /v2/upload      → {upload_url}
  2. Request a transcript    → POST /v2/transcript  → {id, status: "queued"}
  3. Poll for completion     → GET  /v2/transcript/{id} until "completed"/"error"

Set ASSEMBLYAI_API_KEY in .env to enable.
"""
from __future__ import annotations

import asyncio

import httpx

_BASE_URL = "https://api.assemblyai.com/v2"
_POLL_INTERVAL_SEC = 0.4
_POLL_TIMEOUT_SEC = 30.0


async def assemblyai_transcribe(audio_bytes: bytes) -> str:
    """Transcribe WAV/PCM audio bytes via AssemblyAI. Returns the transcript.

    Raises RuntimeError on any failure (caller returns an empty transcript).
    """
    if not audio_bytes:
        return ""

    from core.config import get_settings
    key = get_settings().assemblyai_api_key
    if not key:
        raise RuntimeError("ASSEMBLYAI_API_KEY is not set.")

    headers = {"authorization": key}
    print(f"  🎙️ [AssemblyAI] STT — {len(audio_bytes)//1024}KB")

    async with httpx.AsyncClient(timeout=httpx.Timeout(30.0)) as client:
        # 1. Upload the audio.
        up = await client.post(
            f"{_BASE_URL}/upload",
            content=audio_bytes,
            headers={**headers, "content-type": "application/octet-stream"},
        )
        up.raise_for_status()
        upload_url = up.json()["upload_url"]

        # 2. Kick off transcription.
        req = await client.post(
            f"{_BASE_URL}/transcript",
            json={"audio_url": upload_url, "language_code": "en"},
            headers=headers,
        )
        req.raise_for_status()
        transcript_id = req.json()["id"]

        # 3. Poll until complete.
        waited = 0.0
        while waited < _POLL_TIMEOUT_SEC:
            poll = await client.get(
                f"{_BASE_URL}/transcript/{transcript_id}", headers=headers
            )
            poll.raise_for_status()
            data = poll.json()
            status = data.get("status")
            if status == "completed":
                text = (data.get("text") or "").strip()
                print(f"  🎙️ [AssemblyAI] Transcript: '{text[:80]}'")
                return text
            if status == "error":
                raise RuntimeError(data.get("error", "AssemblyAI transcription error"))
            await asyncio.sleep(_POLL_INTERVAL_SEC)
            waited += _POLL_INTERVAL_SEC

    raise RuntimeError("AssemblyAI transcription timed out")
