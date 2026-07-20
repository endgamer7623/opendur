"""
Gmail evidence channel — syncs financial emails incrementally: known
subscription receipts (Netflix, Spotify, ...), bank / mobile-money transaction
alerts, and general purchase receipts from any sender — including receipts
whose amount only appears in a PDF attachment.

sync_gmail(uid, db) → {"ingested": int, "matched": int, "ambiguous": int}

Flow per message:
  1. Decode body (+ any PDF attachment text)
  2. Charge-success gate — skip failure notices
  3. Classify: known biller (subscription) vs general finance email
  4. Parse direction (debit/credit) + amount + counterparty
  5. normalise_and_store → EvidenceEvent
  6. match_event → apply_match or mark_ambiguous (debit events only)
"""
from __future__ import annotations

import base64
import io
import json
import os
import re
from datetime import datetime, timezone
from email import message_from_bytes
from email.utils import parseaddr
from html import unescape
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
]

# ── Amount extraction ──────────────────────────────────────────────────────────
_RE_AMOUNT_UGX = re.compile(r"UGX\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)", re.IGNORECASE)
_RE_AMOUNT_USD_SYM = re.compile(r"\$\s*([0-9][0-9,]*(?:\.[0-9]{2})?)")
_RE_AMOUNT_EUR_SYM = re.compile(r"€\s*([0-9][0-9,]*(?:\.[0-9]{2})?)")
_RE_AMOUNT_GBP_SYM = re.compile(r"£\s*([0-9][0-9,]*(?:\.[0-9]{2})?)")
# Currency code before or after the number — common in forex/trading platform
# receipts (Trading212, Exness, etc.) that don't use a $/€/£ symbol.
_RE_AMOUNT_CODE_PREFIX = re.compile(
    r"\b(USD|EUR|GBP)\s*([0-9][0-9,]*(?:\.[0-9]{2})?)\b", re.IGNORECASE
)
_RE_AMOUNT_CODE_SUFFIX = re.compile(
    r"\b([0-9][0-9,]*(?:\.[0-9]{2})?)\s*(USD|EUR|GBP)\b", re.IGNORECASE
)
# Approximate UGX conversion — the matcher uses % tolerance so exact rate
# doesn't matter, this just gets the amount into a comparable ballpark.
_APPROX_UGX_RATE = {"USD": 3700.0, "EUR": 4000.0, "GBP": 4650.0}

# ── Biller config — known subscriptions, always billed as a debit ──────────────
_BILLERS = [
    {"domain": "netflix.com", "name": "Netflix"},
    {"domain": "spotify.com", "name": "Spotify"},
    {"domain": "youtube.com", "name": "YouTube Premium"},
    {"domain": "apple.com", "name": "Apple"},
    {"domain": "amazon.com", "name": "Amazon Prime"},
    {"domain": "showmax.com", "name": "Showmax"},
    {"domain": "dstv.com", "name": "DStv"},
    {"domain": "microsoft.com", "name": "Microsoft 365"},
    {"domain": "canva.com", "name": "Canva"},
]

# ── General finance-email search terms (bank / mobile-money / purchase) ────────
# Gmail search matches ANY of these in the subject line — casts a wide net,
# the after_clause + per-message keyword gate below keep it precise.
_GENERAL_SUBJECT_TERMS = (
    'receipt OR invoice OR statement OR "payment confirmation" OR '
    '"order confirmation" OR "your order" OR "transaction alert" OR '
    'debited OR credited OR withdrawal OR deposit OR "you sent" OR '
    '"you have received" OR purchase OR "debit alert" OR "credit alert"'
)

# ── Direction detection (bank/mobile-money/purchase emails) ────────────────────
_DEBIT_WORDS = re.compile(
    r"\b(debited|withdrawal|withdrawn|paid|payment confirmation|purchase|"
    r"charged|deducted|you sent|debit alert|order confirmed|order placed|"
    r"receipt|invoice)\b",
    re.IGNORECASE,
)
_CREDIT_WORDS = re.compile(
    r"\b(credited|deposit(?:ed)?|payment received|you have received|"
    r"you've received|refund(?:ed)?|credit alert|salary|payout)\b",
    re.IGNORECASE,
)

# ── Account hint (last 4 digits) ────────────────────────────────────────────────
_RE_ACCOUNT = re.compile(r"(?:account|acct|a/c)[^\d]*(\*{0,4}\d{4})", re.IGNORECASE)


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


def _sender_name(sender: str) -> str:
    """Display name from a 'From' header, falling back to the domain."""
    name, addr = parseaddr(sender)
    if name:
        return name.strip()
    return addr.split("@")[-1] if "@" in addr else addr


def _direction(text: str) -> Optional[str]:
    """Debit/credit from subject+body keywords. None if undeterminable."""
    is_debit = bool(_DEBIT_WORDS.search(text))
    is_credit = bool(_CREDIT_WORDS.search(text))
    if is_credit and not is_debit:
        return "credit"
    if is_debit:
        # Prefer debit when both fire (e.g. "payment received" receipt copy)
        return "debit"
    return None


def _account_hint(text: str) -> Optional[str]:
    m = _RE_ACCOUNT.search(text)
    return m.group(1) if m else None


_RE_HTML_SCRIPT_STYLE = re.compile(r"<(script|style)\b[^>]*>.*?</\1>", re.IGNORECASE | re.DOTALL)
_RE_HTML_TAG = re.compile(r"<[^>]+>")
_RE_WHITESPACE = re.compile(r"[ \t]+")


def _html_to_text(raw_html: str) -> str:
    no_script = _RE_HTML_SCRIPT_STYLE.sub(" ", raw_html)
    no_tags = _RE_HTML_TAG.sub(" ", no_script)
    return _RE_WHITESPACE.sub(" ", unescape(no_tags))


def _decode_body(msg) -> str:
    """Extract a plaintext-ish body from a Gmail message resource.

    Prefers text/plain, falls back to stripping tags from text/html — most
    modern receipt emails (banks, stores, exchanges) are HTML-only with no
    text/plain alternative part at all.
    """
    payload = msg.get("payload", {})
    parts = payload.get("parts", [])
    plain_data = ""
    html_data = ""

    def _decode(data: str) -> str:
        return base64.urlsafe_b64decode(data + "==").decode("utf-8", errors="replace")

    def _extract(parts_list):
        nonlocal plain_data, html_data
        for part in parts_list:
            mime = part.get("mimeType", "")
            data = part.get("body", {}).get("data", "")
            if mime == "text/plain" and data and not plain_data:
                plain_data = _decode(data)
            elif mime == "text/html" and data and not html_data:
                html_data = _decode(data)
            sub = part.get("parts", [])
            if sub:
                _extract(sub)

    if parts:
        _extract(parts)
    else:
        data = payload.get("body", {}).get("data", "")
        if data:
            decoded = _decode(data)
            if payload.get("mimeType") == "text/html":
                html_data = decoded
            else:
                plain_data = decoded

    if plain_data:
        return plain_data
    return _html_to_text(html_data) if html_data else ""


def _is_charge_failure(body: str) -> bool:
    bl = body.lower()
    return any(phrase in bl for phrase in _FAILURE_PHRASES)


def _extract_amount(body: str) -> Optional[float]:
    # Try UGX first (if billed locally)
    m = _RE_AMOUNT_UGX.search(body)
    if m:
        return float(m.group(1).replace(",", ""))
    m = _RE_AMOUNT_USD_SYM.search(body)
    if m:
        return round(float(m.group(1).replace(",", "")) * _APPROX_UGX_RATE["USD"], 0)
    m = _RE_AMOUNT_EUR_SYM.search(body)
    if m:
        return round(float(m.group(1).replace(",", "")) * _APPROX_UGX_RATE["EUR"], 0)
    m = _RE_AMOUNT_GBP_SYM.search(body)
    if m:
        return round(float(m.group(1).replace(",", "")) * _APPROX_UGX_RATE["GBP"], 0)
    m = _RE_AMOUNT_CODE_PREFIX.search(body)
    if m:
        code = m.group(1).upper()
        return round(float(m.group(2).replace(",", "")) * _APPROX_UGX_RATE[code], 0)
    m = _RE_AMOUNT_CODE_SUFFIX.search(body)
    if m:
        code = m.group(2).upper()
        return round(float(m.group(1).replace(",", "")) * _APPROX_UGX_RATE[code], 0)
    return None


def _extract_pdf_text(service, msg_id: str, payload: dict) -> str:
    """Fetch and extract text from any PDF attachments on this message —
    plenty of receipts (banks, exchanges) put the actual amount only in an
    attached PDF, never in the email body itself."""
    texts: list[str] = []

    def _walk(parts_list):
        for part in parts_list:
            filename = part.get("filename", "") or ""
            mime = part.get("mimeType", "") or ""
            attachment_id = part.get("body", {}).get("attachmentId")
            if attachment_id and (filename.lower().endswith(".pdf") or mime == "application/pdf"):
                try:
                    att = service.users().messages().attachments().get(
                        userId="me", messageId=msg_id, id=attachment_id
                    ).execute()
                    data = att.get("data", "")
                    if data:
                        pdf_bytes = base64.urlsafe_b64decode(data + "==")
                        texts.append(_pdf_bytes_to_text(pdf_bytes))
                except Exception as e:
                    print(f"📧 [gmail] PDF attachment fetch failed: {e}")
            sub = part.get("parts", [])
            if sub:
                _walk(sub)

    _walk(payload.get("parts", []))
    return "\n".join(t for t in texts if t)


def _pdf_bytes_to_text(data: bytes) -> str:
    try:
        from pypdf import PdfReader
        reader = PdfReader(io.BytesIO(data))
        return "\n".join((page.extract_text() or "") for page in reader.pages)
    except Exception as e:
        print(f"📧 [gmail] PDF parse error: {e}")
        return ""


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
    Incremental Gmail sync for financial emails: known subscription receipts,
    bank / mobile-money transaction alerts, and general purchase receipts.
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

    q = f"subject:({_GENERAL_SUBJECT_TERMS}) {after_clause}"

    ingested = 0
    matched = 0
    ambiguous = 0

    try:
        result = service.users().messages().list(userId="me", q=q, maxResults=100).execute()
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
        subject = headers.get("subject", "")
        date_str = headers.get("date", "")

        body = _decode_body(msg)
        pdf_text = _extract_pdf_text(service, msg_ref["id"], msg.get("payload", {}))
        content = f"{body}\n{pdf_text}".strip()

        if _is_charge_failure(content):
            print(f"📧 [gmail] skipping failure notice from {sender}")
            continue

        biller = _biller_for(sender)
        if biller:
            # Known subscription — always a debit against that biller's bill.
            counterparty = biller["name"]
            direction = "debit"
            label = counterparty
        else:
            # General bank / mobile-money / purchase email — classify by keyword.
            direction = _direction(f"{subject}\n{content}")
            if direction is None:
                continue
            counterparty = _sender_name(sender)
            label = f"{counterparty} ({direction})"

        amount = _extract_amount(content)
        if not amount:
            print(f"📧 [gmail] no amount found in {label} email, skipping")
            continue

        occurred_at = _gmail_date_to_datetime(date_str) if date_str else datetime.now(timezone.utc)

        raw = {
            "channel": "email",
            "direction": direction,
            "amount": amount,
            "currency": "UGX",
            "counterparty": counterparty,
            "reference": msg_ref["id"],
            "account_hint": _account_hint(content),
            "balance_after": None,
            "occurred_at": occurred_at,
            "raw_text": content[:500],
        }

        event, created = normalise_and_store(raw, db, uid)
        if not created:
            continue  # already processed

        ingested += 1

        # Only debits are matched against bills — credits (income/refunds) are
        # just recorded for visibility.
        if direction != "debit":
            print(f"📧 [gmail] recorded credit from {label}")
            continue

        bill_id, score = match_event(event, db, uid)
        if score >= AUTO_MATCH_THRESHOLD and bill_id:
            apply_match(db, uid, event, bill_id, score)
            matched += 1
            print(f"📧 [gmail] matched {label} receipt → bill {bill_id} (score={score:.2f})")
        elif score >= AMBIGUOUS_THRESHOLD and bill_id:
            mark_ambiguous(db, uid, event)
            ambiguous += 1
            print(f"📧 [gmail] ambiguous {label} receipt, score={score:.2f}")
        else:
            print(f"📧 [gmail] no match for {label} receipt, score={score:.2f}")

    # Write sync timestamp back
    from google.cloud.firestore import SERVER_TIMESTAMP
    db.collection("users").document(uid).update({"lastGmailSyncTs": SERVER_TIMESTAMP})

    print(f"📧 [gmail] sync done: ingested={ingested} matched={matched} ambiguous={ambiguous}")
    return {"ingested": ingested, "matched": matched, "ambiguous": ambiguous}
