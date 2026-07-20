"""
Spotify Web API service — instant, reliable playback via API instead of GUI automation.

OAuth setup (one-time):
  1. Visit http://localhost:8000/api/v1/spotify/auth in a browser
  2. Approve the Spotify permission dialog
  3. Tokens are saved to .spotify_token.json (backend directory)
  4. All future play_spotify_api() calls refresh automatically

Requires SPOTIFY_CLIENT_ID and SPOTIFY_CLIENT_SECRET in .env.
Redirect URI must be registered in your Spotify developer app:
  http://localhost:8000/api/v1/spotify/callback
"""
from __future__ import annotations

import base64
import hashlib
import json
import os
import re
import secrets
import time
from pathlib import Path

import httpx

from core.config import get_settings

_TOKEN_FILE = Path(__file__).parent.parent / ".spotify_token.json"
_PKCE_STATE_FILE = Path(__file__).parent.parent / ".spotify_pkce_state.json"
_SCOPE = "user-read-playback-state user-modify-playback-state streaming"
_REDIRECT_URI = "http://127.0.0.1:8000/api/v1/spotify/auth"


# ── PKCE helpers ───────────────────────────────────────────────────────────────

def _generate_pkce() -> tuple[str, str, str]:
    """Return (code_verifier, code_challenge, state)."""
    verifier = secrets.token_urlsafe(64)
    digest = hashlib.sha256(verifier.encode()).digest()
    challenge = base64.urlsafe_b64encode(digest).rstrip(b"=").decode()
    state = secrets.token_hex(16)
    return verifier, challenge, state


def build_auth_url() -> str:
    """Generate the Spotify OAuth URL and save PKCE state for the callback."""
    settings = get_settings()
    verifier, challenge, state = _generate_pkce()
    _PKCE_STATE_FILE.write_text(json.dumps({"verifier": verifier, "state": state}))

    params = "&".join([
        f"client_id={settings.spotify_client_id}",
        "response_type=code",
        f"redirect_uri={_REDIRECT_URI}",
        f"scope={_SCOPE.replace(' ', '%20')}",
        f"state={state}",
        "code_challenge_method=S256",
        f"code_challenge={challenge}",
    ])
    return f"https://accounts.spotify.com/authorize?{params}"


async def exchange_code(code: str, state: str) -> dict:
    """Exchange the authorization code for tokens and persist them."""
    settings = get_settings()

    pkce_state = json.loads(_PKCE_STATE_FILE.read_text())
    if pkce_state["state"] != state:
        raise ValueError("State mismatch — possible CSRF")

    async with httpx.AsyncClient() as client:
        r = await client.post(
            "https://accounts.spotify.com/api/token",
            data={
                "grant_type": "authorization_code",
                "code": code,
                "redirect_uri": _REDIRECT_URI,
                "client_id": settings.spotify_client_id,
                "code_verifier": pkce_state["verifier"],
            },
        )
        r.raise_for_status()
        data = r.json()

    data["expires_at"] = time.time() + data.get("expires_in", 3600)
    _TOKEN_FILE.write_text(json.dumps(data))
    return data


# ── Token management ───────────────────────────────────────────────────────────

def is_authorized() -> bool:
    return _TOKEN_FILE.exists()


async def _get_token() -> str:
    """Return a valid access token, refreshing if expired."""
    if not _TOKEN_FILE.exists():
        raise PermissionError(
            "Spotify not authorized. Visit /api/v1/spotify/auth to authorize."
        )
    tokens = json.loads(_TOKEN_FILE.read_text())

    if tokens.get("expires_at", 0) < time.time() + 60:
        tokens = await _refresh(tokens["refresh_token"])

    return tokens["access_token"]


async def _refresh(refresh_token: str) -> dict:
    settings = get_settings()
    async with httpx.AsyncClient() as client:
        r = await client.post(
            "https://accounts.spotify.com/api/token",
            data={
                "grant_type": "refresh_token",
                "refresh_token": refresh_token,
                "client_id": settings.spotify_client_id,
            },
        )
        r.raise_for_status()
        data = r.json()

    data["expires_at"] = time.time() + data.get("expires_in", 3600)
    if "refresh_token" not in data:
        data["refresh_token"] = refresh_token
    _TOKEN_FILE.write_text(json.dumps(data))
    return data


# ── Playback ───────────────────────────────────────────────────────────────────

def _build_spotify_query(raw: str) -> tuple[str, str]:
    """Parse 'Song Title by Artist Name' → (spotify_q, type).

    Returns a (q, type) pair.  If 'by' is detected the query uses
    Spotify field filters (track:"…" artist:"…") which are far more
    precise.  Falls back to the raw string with type=track,album,playlist.
    """
    m = re.search(r"^(.+?)\s+by\s+(.+)$", raw.strip(), re.IGNORECASE)
    if m:
        title = m.group(1).strip()
        artist = m.group(2).strip()
        q = f'track:"{title}" artist:"{artist}"'
        return q, "track"
    return raw, "track,album,playlist"


async def search_track_uri(query: str) -> str | None:
    """Search Spotify and return the URI of the best matching track."""
    token = await _get_token()
    q, search_type = _build_spotify_query(query)
    print(f"  🎵 [Spotify API] search q={q!r} type={search_type}")
    async with httpx.AsyncClient() as client:
        r = await client.get(
            "https://api.spotify.com/v1/search",
            params={"q": q, "type": search_type, "limit": 3},
            headers={"Authorization": f"Bearer {token}"},
            timeout=8.0,
        )
        r.raise_for_status()
        data = r.json()

    # Prefer tracks; fall back through album → playlist
    for kind in ("track", "album", "playlist"):
        items = data.get(f"{kind}s", {}).get("items", [])
        if items:
            item = items[0]
            # Log what Spotify actually matched so mismatches are visible
            name = item.get("name", "?")
            artist = ""
            if kind == "track":
                artists = item.get("artists", [])
                artist = f" — {artists[0]['name']}" if artists else ""
            print(f"  🎵 [Spotify API] Matched {kind}: '{name}'{artist}")
            return item["uri"]
    return None


async def get_active_device_id() -> str | None:
    token = await _get_token()
    async with httpx.AsyncClient() as client:
        r = await client.get(
            "https://api.spotify.com/v1/me/player/devices",
            headers={"Authorization": f"Bearer {token}"},
            timeout=8.0,
        )
        if r.status_code == 204:
            return None
        r.raise_for_status()
        devices = r.json().get("devices", [])

    if not devices:
        return None
    active = next((d for d in devices if d["is_active"]), None)
    return (active or devices[0])["id"]


async def play_spotify_api(query: str) -> dict:
    """
    Search for `query` and start playback on the active Spotify device.
    Returns a result dict suitable for tool responses.
    """
    print(f"  🎵 [Spotify API] play_spotify_api called: '{query}'")

    if not is_authorized():
        print("  🎵 [Spotify API] ❌ Not authorized — token file missing")
        return {
            "error": "Spotify API not authorized",
            "fix": "Visit http://localhost:8000/api/v1/spotify/auth once to authorize",
        }

    settings = get_settings()
    if not settings.spotify_client_id:
        print("  🎵 [Spotify API] ❌ SPOTIFY_CLIENT_ID not set")
        return {"error": "SPOTIFY_CLIENT_ID not set in .env — falling back to GUI"}

    try:
        uri = await search_track_uri(query)
        if not uri:
            print(f"  🎵 [Spotify API] ❌ Nothing found for: '{query}'")
            return {"error": f"Nothing found for: {query}"}

        print(f"  🎵 [Spotify API] Found URI: {uri}")

        device_id = await get_active_device_id()
        if not device_id:
            print("  🎵 [Spotify API] No active device — launching Spotify and retrying…")
            import subprocess, asyncio as _aio
            subprocess.Popen("spotify.exe", shell=True,
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            await _aio.sleep(4.0)
            device_id = await get_active_device_id()

        if not device_id:
            print("  🎵 [Spotify API] ❌ No active Spotify device after launch attempt")
            return {
                "error": "No active Spotify device",
                "fix": "Spotify did not start in time. Try again in a moment.",
            }

        print(f"  🎵 [Spotify API] Device: {device_id}")

        token = await _get_token()
        payload: dict = {}
        if uri.startswith("spotify:track:"):
            payload["uris"] = [uri]
        else:
            payload["context_uri"] = uri

        async with httpx.AsyncClient() as client:
            r = await client.put(
                "https://api.spotify.com/v1/me/player/play",
                params={"device_id": device_id},
                json=payload,
                headers={"Authorization": f"Bearer {token}"},
                timeout=8.0,
            )

        if r.status_code in (200, 204):
            kind = uri.split(":")[1]
            print(f"  🎵 [Spotify API] ✅ Playing {kind}: {query}")
            return {"status": "playing", "query": query, "uri": uri}
        else:
            print(f"  🎵 [Spotify API] ❌ Playback PUT failed {r.status_code}: {r.text[:200]}")
            return {"error": f"Spotify API returned {r.status_code}: {r.text}"}

    except PermissionError as e:
        print(f"  🎵 [Spotify API] ❌ PermissionError: {e}")
        return {"error": str(e)}
    except Exception as e:
        print(f"  🎵 [Spotify API] ❌ Unexpected error: {e}")
        return {"error": str(e)}


async def _player_command(method: str, path: str, json: dict | None = None) -> dict:
    """Send a command to the Spotify player API (pause / next / previous)."""
    token = await _get_token()
    async with httpx.AsyncClient() as client:
        r = await getattr(client, method)(
            f"https://api.spotify.com/v1/me/player/{path}",
            headers={"Authorization": f"Bearer {token}"},
            json=json or {},
            timeout=8.0,
        )
    if r.status_code in (200, 204):
        return {"status": "ok"}
    return {"error": f"{r.status_code}: {r.text[:120]}"}


async def get_now_playing() -> dict | None:
    """Return the currently playing/paused track, or None if nothing is active."""
    token = await _get_token()
    async with httpx.AsyncClient() as client:
        r = await client.get(
            "https://api.spotify.com/v1/me/player/currently-playing",
            headers={"Authorization": f"Bearer {token}"},
            timeout=8.0,
        )

    if r.status_code == 204 or not r.content:
        return None
    r.raise_for_status()
    data = r.json()

    item = data.get("item")
    if not item:
        return None

    images = (item.get("album") or {}).get("images", [])
    return {
        "is_playing": data.get("is_playing", False),
        "track": item.get("name", ""),
        "artist": ", ".join(a["name"] for a in item.get("artists", [])),
        "album_art_url": images[0]["url"] if images else None,
        "progress_ms": data.get("progress_ms", 0),
        "duration_ms": item.get("duration_ms", 0),
        "uri": item.get("uri"),
    }


async def pause_playback() -> dict:
    if not is_authorized():
        return {"error": "Spotify not authorized"}
    print("  🎵 [Spotify API] pause")
    return await _player_command("put", "pause")


async def resume_playback() -> dict:
    if not is_authorized():
        return {"error": "Spotify not authorized"}
    print("  🎵 [Spotify API] resume")
    return await _player_command("put", "play")


async def next_track() -> dict:
    if not is_authorized():
        return {"error": "Spotify not authorized"}
    print("  🎵 [Spotify API] next track")
    return await _player_command("post", "next")


async def previous_track() -> dict:
    if not is_authorized():
        return {"error": "Spotify not authorized"}
    print("  🎵 [Spotify API] previous track")
    return await _player_command("post", "previous")
