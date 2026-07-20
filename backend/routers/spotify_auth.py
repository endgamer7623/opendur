"""
Spotify OAuth endpoints.

The Spotify developer dashboard requires a registered redirect URI.
Because Spotify does not always accept `localhost`, we register:
  http://127.0.0.1:8000/api/v1/spotify/auth

The same /auth endpoint therefore serves BOTH roles:
  • Fresh visit (no ?code param)  → starts the OAuth flow (redirects to Spotify)
  • Spotify callback (?code=…)   → exchanges the code for tokens and saves them

One-time setup:
  1. Visit http://127.0.0.1:8000/api/v1/spotify/auth in a browser
  2. Approve the Spotify permission dialog
  3. Spotify redirects back here; tokens saved to .spotify_token.json
  4. All future play_spotify_api() calls work automatically
"""
import webbrowser

from fastapi import APIRouter
from fastapi.responses import RedirectResponse, HTMLResponse

from services.spotify_api_service import (
    build_auth_url,
    exchange_code,
    is_authorized,
    get_now_playing,
    pause_playback,
    resume_playback,
    next_track,
    previous_track,
)

router = APIRouter(prefix="/spotify", tags=["spotify"])


@router.get("/auth")
async def spotify_auth(code: str = "", state: str = "", error: str = ""):
    """Start OAuth flow OR handle Spotify's redirect callback.

    When the user visits this URL directly (no query params) → redirect to Spotify.
    When Spotify redirects back with ?code=... → exchange the code for tokens.
    """
    # ── Spotify's callback with an error ──────────────────────────────────────
    if error:
        return HTMLResponse(
            f"<h2>Spotify authorization failed</h2><p>{error}</p>",
            status_code=400,
        )

    # ── Spotify's callback with a code → complete the token exchange ──────────
    if code:
        try:
            await exchange_code(code, state)
            return HTMLResponse(
                "<h2>Spotify authorized!</h2>"
                "<p>You can close this tab. "
                "DUR will now use the Spotify Web API for instant music playback.</p>"
            )
        except Exception as e:
            return HTMLResponse(
                f"<h2>Token exchange failed</h2><p>{e}</p>",
                status_code=500,
            )

    # ── Fresh visit → kick off the authorization flow ─────────────────────────
    url = build_auth_url()
    return RedirectResponse(url)


@router.get("/status")
async def spotify_status():
    return {"authorized": is_authorized()}


@router.post("/connect")
async def spotify_connect():
    """Open the system browser to the OAuth flow — called from the Flutter
    mini-player's "Connect Spotify" tap, avoids needing a url_launcher-style
    plugin (and the Windows rebuild that would require) on the Flutter side.
    """
    webbrowser.open("http://127.0.0.1:8000/api/v1/spotify/auth")
    return {"opened": True}


@router.get("/now-playing")
async def spotify_now_playing():
    """Mini-player polling endpoint — current track + play state, or None."""
    if not is_authorized():
        return {"authorized": False, "playing": None}
    try:
        playing = await get_now_playing()
        return {"authorized": True, "playing": playing}
    except Exception as e:
        return {"authorized": True, "playing": None, "error": str(e)}


@router.post("/pause")
async def spotify_pause():
    return await pause_playback()


@router.post("/resume")
async def spotify_resume():
    return await resume_playback()


@router.post("/next")
async def spotify_next():
    return await next_track()


@router.post("/previous")
async def spotify_previous():
    return await previous_track()
