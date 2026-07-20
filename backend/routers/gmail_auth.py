"""
Gmail OAuth endpoints — mirrors spotify_auth.py pattern.

One-time setup:
  1. Visit http://127.0.0.1:8000/api/v1/gmail/auth in a browser
  2. Approve Gmail readonly permission
  3. Google redirects to /api/v1/gmail/callback; tokens saved to .gmail_token.json
  4. All future sync_gmail() calls work automatically

Scope: gmail.readonly only — DUR never modifies messages.
"""
from __future__ import annotations

import json
import os
import webbrowser
from pathlib import Path

from fastapi import APIRouter
from fastapi.responses import HTMLResponse, RedirectResponse

from core.config import get_settings

# Google silently appends openid/userinfo.profile/userinfo.email to whatever
# scope we request (standard behaviour, not something we asked for) —
# oauthlib rejects any scope mismatch by default unless relaxed.
os.environ.setdefault("OAUTHLIB_RELAX_TOKEN_SCOPE", "1")

router = APIRouter(prefix="/gmail", tags=["gmail"])

_TOKEN_PATH = Path(__file__).resolve().parent.parent / ".gmail_token.json"
_REDIRECT_URI = "http://127.0.0.1:8000/api/v1/gmail/callback"
_SCOPES = ["https://www.googleapis.com/auth/gmail.readonly"]


def _is_authorized() -> bool:
    if not _TOKEN_PATH.exists():
        return False
    try:
        data = json.loads(_TOKEN_PATH.read_text())
        return bool(data.get("refresh_token"))
    except Exception:
        return False


@router.get("/auth")
async def gmail_auth():
    """Redirect to Google's OAuth consent screen."""
    settings = get_settings()
    if not settings.gmail_client_id:
        return HTMLResponse(
            "<h2>Gmail not configured</h2>"
            "<p>Set GMAIL_CLIENT_ID and GMAIL_CLIENT_SECRET in backend/.env</p>",
            status_code=503,
        )

    from google_auth_oauthlib.flow import Flow
    # PKCE off: /auth and /callback are separate HTTP requests, each building
    # its own Flow instance, so a code_verifier auto-generated here can never
    # reach the /callback instance that needs it for the token exchange
    # (Google then rejects with "invalid_grant: Missing code verifier").
    # Not needed anyway — this is a confidential "web" client with a secret.
    flow = Flow.from_client_config(
        {
            "web": {
                "client_id": settings.gmail_client_id,
                "client_secret": settings.gmail_client_secret,
                "auth_uri": "https://accounts.google.com/o/oauth2/auth",
                "token_uri": "https://oauth2.googleapis.com/token",
            }
        },
        scopes=_SCOPES,
        redirect_uri=_REDIRECT_URI,
        autogenerate_code_verifier=False,
    )
    auth_url, _ = flow.authorization_url(
        access_type="offline",
        include_granted_scopes="true",
        prompt="consent",
    )
    return RedirectResponse(auth_url)


@router.get("/callback")
async def gmail_callback(code: str = "", error: str = ""):
    """Handle Google's OAuth redirect and save tokens."""
    if error:
        return HTMLResponse(f"<h2>Gmail authorization failed</h2><p>{error}</p>", status_code=400)

    if not code:
        return HTMLResponse("<h2>No code received</h2>", status_code=400)

    settings = get_settings()
    try:
        from google_auth_oauthlib.flow import Flow
        flow = Flow.from_client_config(
            {
                "web": {
                    "client_id": settings.gmail_client_id,
                    "client_secret": settings.gmail_client_secret,
                    "auth_uri": "https://accounts.google.com/o/oauth2/auth",
                    "token_uri": "https://oauth2.googleapis.com/token",
                }
            },
            scopes=_SCOPES,
            redirect_uri=_REDIRECT_URI,
            autogenerate_code_verifier=False,
        )
        flow.fetch_token(code=code)
        creds = flow.credentials
        _TOKEN_PATH.write_text(json.dumps({
            "token": creds.token,
            "refresh_token": creds.refresh_token,
            "token_uri": creds.token_uri,
            "client_id": creds.client_id,
            "client_secret": creds.client_secret,
            "scopes": list(creds.scopes or []),
        }))
        return HTMLResponse(
            "<h2>Gmail authorized!</h2>"
            "<p>DUR can now sync bank/mobile-money alerts, purchase receipts, "
            "and subscription receipts from your inbox. You can close this tab.</p>"
        )
    except Exception as e:
        return HTMLResponse(f"<h2>Token exchange failed</h2><p>{e}</p>", status_code=500)


@router.get("/status")
async def gmail_status():
    return {"authorized": _is_authorized()}


@router.post("/connect")
async def gmail_connect():
    """Open the system browser to the OAuth flow — called from the Flutter
    evidence panel's "Connect Google Account" tap, avoids needing an
    in-app OAuth webview on the Flutter side.
    """
    webbrowser.open("http://127.0.0.1:8000/api/v1/gmail/auth")
    return {"opened": True}
