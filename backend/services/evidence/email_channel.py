"""
Gmail evidence channel — syncs Spotify and Netflix receipts incrementally.

sync_gmail(uid, db) → {"ingested": int, "matched": int, "ambiguous": int}

Flow per message:
  1. Charge-success gate — skip failure notices
  2. Parse amount from body
  3. normalise_and_store → EvidenceEvent
  4. match_event → apply_match or mark_ambiguous
"""
from __future__ import annotations

import base64
import json
import os
import re
from datetime import datetime, timezone
from email import message_from_bytes
from pathlib import Path
from typing import Optional

from google.oauth2.credentials import Credentials
from google_auth_oauthlib.flow import InstalledAppFlow
from googleapiclient.discovery import build
from googleapiclient.errors import HttpError

from models.evidence_event import EvidenceDirection
from services.evidence.matching_actions import apply_match, mark_ambiguous
from services.evidence.matcher import (
    AUTO_MATCH_THRESHOLD,
    AMBIGUOUS_THRESHOLD,
    match_event,
)
from services.evidence.normaliser import normalise_and_store

_TOKEN_PATH = Path(__file__).resolve().parent.parent.parent / ".gmail_token.json"
_SCOPES = ["https://www.googleapis.com/auth/gmail.readonly"]

# ── Failure phrases — if any appear in the email body, skip the message ────────
_FAILURE_PHRASES = [
    "declined",
    "failed",
    "couldn't process",
    "could not process",
    "payment problem",
    "update your payment",
    "payment unsuccessful",
    "unable to charge",
    "card was declined",
    "payment method",  # "update your payment method" is a failure notice
]

# ── Amount extraction ──────────────────────────────────────────────────────────
_RE_AMOUNT_USD = re.compile(r"\$\s*([0-9]+(?:\.[0-9]{2})?)")
_RE_AMOUNT_UGX = re.compile(r"UGX\s*([0-9,]+(?:\.[0-9]{2})?)", re.IGNORECASE)

# ── Biller config ──────────────────────────────────────────────────────────────
_BILLERS = [
    {"domain": "netflix.com", "name": "Netflix"},
    {"domain": "spotify.com", "name": "Spotify"},
]


def _load_credentials() -> Optional[Credentials]:
    if not _TOKEN_PATH.exists():
        return None
    try:
        data = json.loads(_TOKEN_PATH.read_text())
        creds = Credentials(
            token=data.get("token"),
            refresh_token=data.get("refresh_token"),
            token_uri=data.get("token_uri", "https://oauth2.googleapis.com/token"),
            client_id=data.get("client_id"),
            client_secret=data.get("client_secret"),
            scopes=data.get("scopes", _SCOPES),
        )
        return creds
    except Exception:
        return None


def _save_credentials(creds: Credentials) -> None:
    _TOKEN_PATH.write_text(json.dumps({
        "token": creds.token,
        "refresh_token": creds.refresh_token,
        "token_uri": creds.token_uri,
        "client_id": creds.client_id,
        "client_secret": creds.client_secret,
        "scopes": list(creds.scopes or []),
    }))


def _biller_for(sender: str) -> Optional[dict]:
    sender_lower = sender.lower()
    for b in _BILLERS:
        if b["domain"] in sender_lower:
            return b
    return None


def _decode_body(msg) -> str:
    """Extract plaintext body from a Gmail message resource."""
    payload = msg.get("payload", {})
    parts = payload.get("parts", [])
    body_data = ""

    def _extract(parts_list):
        nonlocal body_data
        for part in parts_list:
            mime = part.get("mimeType", "")
            if mime == "text/plain":
                data = part.get("body", {}).get("data", "")
                if data:
                    body_data = base64.urlsafe_b64decode(data + "==").decode("utf-8", errors="replace")
                    return
            sub = part.get("parts", [])
            if sub:
                _extract(sub)

    if parts:
        _extract(parts)
    else:
        data = payload.get("body", {}).get("data", "")
        if data:
            body_data = base64.urlsafe_b64decode(data + "==").decode("utf-8", errors="replace")

    return body_data


def _is_charge_failure(body: str) -> bool:
    bl = body.lower()
    return any(phrase in bl for phrase in _FAILURE_PHRASES)


def _extract_amount(body: str, biller_name: str) -> Optional[float]:
    # Try UGX first (if billed locally)
    m = _RE_AMOUNT_UGX.search(body)
    if m:
        return float(m.group(1).replace(",", ""))
    # Fall back to USD (Spotify/Netflix bill in USD)
    m = _RE_AMOUNT_USD.search(body)
    if m:
        usd = float(m.group(1))
        # Approximate UGX (rough rate) — the matcher uses % tolerance so exact rate doesn't matter
        return round(usd * 3700, 0)
    return None


def _gmail_date_to_datetime(date_str: str) -> datetime:
    from email.utils import parsedate_to_datetime
    try:
        dt = parsedate_to_datetime(date_str)
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        return dt
    except Exception:
        return datetime.now(timezone.utc)


async def sync_gmail(uid: str, db) -> dict:
    """
    Incremental Gmail sync for Spotify + Netflix receipts.
    Returns {"ingested": int, "matched": int, "ambiguous": int}.
    """
    creds = _load_credentials()
    if creds is None:
        return {"error": "Gmail not authorized", "ingested": 0, "matched": 0, "ambiguous": 0}

    # Refresh expired token
    if creds.expired and creds.refresh_token:
        import google.auth.transport.requests as req_module
        creds.refresh(req_module.Request())
        _save_credentials(creds)

    try:
        service = build("gmail", "v1", credentials=creds, cache_discovery=False)
    except Exception as e:
        return {"error": str(e), "ingested": 0, "matched": 0, "ambiguous": 0}

    # Determine sync window
    user_doc = db.collection("users").document(uid).get()
    user_data = user_doc.to_dict() or {} if user_doc.exists else {}
    last_sync = user_data.get("lastGmailSyncTs")

    if last_sync:
        if hasattr(last_sync, "timestamp"):
            epoch_sec = int(last_sync.timestamp())
        else:
            epoch_sec = int(last_sync.timestamp()) if hasattr(last_sync, "timestamp") else None
        after_clause = f"after:{epoch_sec}" if epoch_sec else "newer_than:30d"
    else:
        after_clause = "newer_than:30d"

    from_clause = " OR ".join(f"from:{b['domain']}" for b in _BILLERS)
    q = (
        f"({from_clause})"
        f" subject:(receipt OR payment OR invoice OR \"payment confirmation\")"
        f" {after_clause}"
    )

    ingested = 0
    matched = 0
    ambiguous = 0

    try:
        result = service.users().messages().list(userId="me", q=q, maxResults=50).execute()
        messages = result.get("messages", [])
    except HttpError as e:
        return {"error": str(e), "ingested": 0, "matched": 0, "ambiguous": 0}

    for msg_ref in messages:
        try:
            msg = service.users().messages().get(
                userId="me",
                id=msg_ref["id"],
                format="full",
            ).execute()
        except HttpError:
            continue

        headers = {h["name"].lower(): h["value"] for h in msg.get("payload", {}).get("headers", [])}
        sender = headers.get("from", "")
        date_str = headers.get("date", "")

        biller = _biller_for(sender)
        if not biller:
            continue

        body = _decode_body(msg)
        if _is_charge_failure(body):
            print(f"📧 [gmail] skipping failure notice from {sender}")
            continue

        amount = _extract_amount(body, biller["name"])
        if not amount:
            print(f"📧 [gmail] no amount found in {biller['name']} email, skipping")
            continue

        occurred_at = _gmail_date_to_datetime(date_str) if date_str else datetime.now(timezone.utc)

        raw = {
            "channel": "email",
            "direction": "debit",
            "amount": amount,
            "currency": "UGX",
            "counterparty": biller["name"],
            "reference": msg_ref["id"],
            "account_hint": None,
            "balance_after": None,
            "occurred_at": occurred_at,
            "raw_text": body[:500],
        }

        event, created = normalise_and_store(raw, db, uid)
        if not created:
            continue  # already processed

        ingested += 1

        # Run matcher
        bill_id, score = match_event(event, db, uid)
        if score >= AUTO_MATCH_THRESHOLD and bill_id:
            apply_match(db, uid, event, bill_id, score)
            matched += 1
            print(f"📧 [gmail] matched {biller['name']} receipt → bill {bill_id} (score={score:.2f})")
        elif score >= AMBIGUOUS_THRESHOLD and bill_id:
            mark_ambiguous(db, uid, event)
            ambiguous += 1
            print(f"📧 [gmail] ambiguous {biller['name']} receipt, score={score:.2f}")
        else:
            print(f"📧 [gmail] no match for {biller['name']} receipt, score={score:.2f}")

    # Write sync timestamp back
    from google.cloud.firestore import SERVER_TIMESTAMP
    db.collection("users").document(uid).update({"lastGmailSyncTs": SERVER_TIMESTAMP})

    print(f"📧 [gmail] sync done: ingested={ingested} matched={matched} ambiguous={ambiguous}")
    return {"ingested": ingested, "matched": matched, "ambiguous": ambiguous}
