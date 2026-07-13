"""
Health router — GET /health/apis

Returns green / yellow / red status for each configured API.
  green  — key configured and service reachable / not blocked
  yellow — key configured but service has quota issues or degraded
  red    — key missing or service completely unreachable
"""
from __future__ import annotations

import httpx
from fastapi import APIRouter

from core.config import get_settings

router = APIRouter(prefix="/health", tags=["health"])

# Ordered list preserved for the Flutter widget (dots left→right).
_API_ORDER = ["claude", "assemblyai", "mistral", "openai", "elevenlabs", "ollama", "firebase", "spotify"]


@router.get("/apis")
async def api_status() -> dict:
    """Return colour status for all 7 configured APIs. No auth required."""
    settings = get_settings()

    # Pull runtime block flags from quota_service without importing private names.
    from services.quota_service import (
        _assemblyai_blocked as aai_blocked,
        _elevenlabs_blocked as el_blocked,
    )

    from services.api_credit_tracker import get_override

    result: dict[str, str] = {}

    # ── Key-based checks (credit tracker overrides to yellow when out of funds) ─
    def _key_status(api: str, key: str) -> str:
        if not key:
            return "red"
        return get_override(api) or "green"

    result["claude"]  = _key_status("claude",  settings.anthropic_api_key)

    # AssemblyAI (primary STT): yellow if key exists but blocked at runtime
    if not settings.assemblyai_api_key:
        result["assemblyai"] = "red"
    elif aai_blocked:
        result["assemblyai"] = "yellow"
    else:
        result["assemblyai"] = "green"

    result["mistral"] = _key_status("mistral", settings.mistral_api_key)
    result["openai"]  = _key_status("openai",  settings.openai_api_key)

    # ElevenLabs: yellow if key exists but has been blocked at runtime
    if not settings.elevenlabs_api_key:
        result["elevenlabs"] = "red"
    elif el_blocked:
        result["elevenlabs"] = "yellow"
    else:
        result["elevenlabs"] = "green"

    # ── Ollama: local vs remote strategy ─────────────────────────────────────
    _ollama_url = settings.ollama_base_url
    _is_local = "localhost" in _ollama_url or "127.0.0.1" in _ollama_url
    if _is_local:
        # Ping the local server directly
        try:
            async with httpx.AsyncClient(timeout=2.0) as client:
                r = await client.get(_ollama_url)
            result["ollama"] = "green" if r.status_code == 200 else "yellow"
        except Exception:
            result["ollama"] = "red"
    else:
        # Remote/online Ollama — key-based check (no ping needed)
        result["ollama"] = "green" if settings.ollama_api_key else "yellow"

    # ── Firebase: check admin SDK initialised ──────────────────────────────────
    try:
        import firebase_admin
        firebase_admin.get_app()  # raises ValueError if not initialised
        result["firebase"] = "green"
    except Exception:
        result["firebase"] = "red"

    # ── Spotify: OAuth token file + client_id from settings ──────────────────
    from services.spotify_api_service import is_authorized as spotify_authorized
    if spotify_authorized() and settings.spotify_client_id:
        result["spotify"] = "green"
    elif settings.spotify_client_id:
        # Credentials configured but OAuth not completed (visit /spotify/auth)
        result["spotify"] = "yellow"
    else:
        result["spotify"] = "red"

    # Return in display order so the client can render left→right.
    ordered = {k: result.get(k, "red") for k in _API_ORDER}
    return {"apis": ordered}
