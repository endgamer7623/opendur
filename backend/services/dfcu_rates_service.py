"""
DFCU Bank Uganda forex rate scraper.
Fetches published buy/sell rates from DFCU's public website.
Falls back to open.er-api.com if DFCU is unavailable or unparseable.
Results are cached in-memory for 1 hour.
"""
from __future__ import annotations

import re
import time
from typing import Optional

import httpx

# ── Cache ──────────────────────────────────────────────────────────────────────
_cache: dict = {}
_CACHE_TTL = 3600  # 1 hour

# ── URLs to try in order ───────────────────────────────────────────────────────
_DFCU_URLS = [
    "https://dfcubank.co.ug/personal/everyday-banking/forex-rates/",
    "https://dfcubank.co.ug/resources/forex/",
    "https://dfcubank.co.ug/rates/",
]
_FALLBACK_URL = "https://open.er-api.com/v6/latest/USD"

_HEADERS = {
    "User-Agent": (
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
        "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"
    ),
    "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
}

_CURRENCY_TARGETS = ("USD", "EUR", "GBP", "JPY", "KES")


# ── Cache helpers ──────────────────────────────────────────────────────────────

def _cached() -> Optional[dict]:
    entry = _cache.get("rates")
    if entry and (time.time() - entry["ts"]) < _CACHE_TTL:
        return entry["data"]
    return None


def _set_cache(data: dict) -> None:
    _cache["rates"] = {"data": data, "ts": time.time()}


# ── DFCU scraping ──────────────────────────────────────────────────────────────

async def _fetch_dfcu() -> Optional[dict]:
    """Try each DFCU URL until one returns parseable forex rates."""
    async with httpx.AsyncClient(timeout=12.0, follow_redirects=True) as client:
        for url in _DFCU_URLS:
            try:
                resp = await client.get(url, headers=_HEADERS)
                if resp.status_code != 200:
                    continue
                rates = _parse_html(resp.text)
                if rates:
                    print(f"  ✅ [dfcu] rates from {url} — USD={rates.get('usd_to_ugx', '?')}")
                    return rates
            except Exception as e:
                print(f"  ⚠️  [dfcu] {url} → {e}")
    return None


def _parse_html(html: str) -> Optional[dict]:
    """Parse forex rates from DFCU page HTML. Tries BS4 then regex."""
    raw: dict[str, float] = {}

    # ── BeautifulSoup path ─────────────────────────────────────────────────────
    try:
        from bs4 import BeautifulSoup
        soup = BeautifulSoup(html, "html.parser")
        for row in soup.find_all("tr"):
            cells = row.find_all(["td", "th"])
            if len(cells) < 3:
                continue
            texts = [c.get_text(strip=True).replace(",", "").upper() for c in cells]
            currency = texts[0]
            if currency in _CURRENCY_TARGETS:
                try:
                    buy = float(texts[1])
                    sell = float(texts[2])
                    raw[currency] = (buy + sell) / 2.0
                except (ValueError, IndexError):
                    continue
    except ImportError:
        pass

    # ── Regex fallback ─────────────────────────────────────────────────────────
    if not raw:
        for currency in _CURRENCY_TARGETS:
            pattern = (
                rf"(?<![A-Z]){currency}(?![A-Z])"
                rf"[^0-9]{{0,30}}?([\d,]+\.?\d*)"
                rf"[^0-9]{{0,30}}?([\d,]+\.?\d*)"
            )
            m = re.search(pattern, html, re.IGNORECASE)
            if m:
                try:
                    buy = float(m.group(1).replace(",", ""))
                    sell = float(m.group(2).replace(",", ""))
                    # Sanity check: UGX rates should be > 100 for major currencies
                    if buy > 100 and sell > 100:
                        raw[currency] = (buy + sell) / 2.0
                except ValueError:
                    continue

    return _to_result(raw) if raw.get("USD") else None


def _to_result(raw: dict[str, float]) -> dict:
    """Convert {CURRENCY: ugx_mid_rate} to the app's standard rate dict."""
    ugx_per_usd = raw["USD"]
    ugx_per_eur = raw.get("EUR")
    ugx_per_jpy = raw.get("JPY")

    return {
        "usd_to_ugx": ugx_per_usd,
        "eur_to_ugx": ugx_per_eur if ugx_per_eur else round(ugx_per_usd * 1.09, 2),
        "jpy_to_ugx": ugx_per_jpy if ugx_per_jpy else round(ugx_per_usd / 150.0, 4),
        "eur_to_usd": (ugx_per_eur / ugx_per_usd) if ugx_per_eur else 1.09,
        "jpy_to_usd": (ugx_per_jpy / ugx_per_usd) if ugx_per_jpy else 1 / 150.0,
        "ugx_to_usd": 1.0 / ugx_per_usd,
        "source": "DFCU Bank Uganda",
        "updated_utc": "",
    }


# ── Fallback: open.er-api.com ──────────────────────────────────────────────────

async def _fetch_fallback() -> dict:
    async with httpx.AsyncClient(timeout=10.0) as client:
        resp = await client.get(_FALLBACK_URL)
    data = resp.json()
    r = data["rates"]
    ugx = float(r["UGX"])
    eur = float(r["EUR"])
    jpy = float(r["JPY"])
    return {
        "usd_to_ugx": ugx,
        "eur_to_ugx": ugx / eur,
        "jpy_to_ugx": ugx / jpy,
        "eur_to_usd": 1.0 / eur,
        "jpy_to_usd": 1.0 / jpy,
        "ugx_to_usd": 1.0 / ugx,
        "source": "open.er-api.com",
        "updated_utc": data.get("time_last_update_utc", ""),
    }


# ── Public API ─────────────────────────────────────────────────────────────────

async def get_rates() -> dict:
    """Return forex rates. Serves from cache; tries DFCU then open.er-api.com."""
    cached = _cached()
    if cached:
        return cached

    rates = await _fetch_dfcu()
    if not rates:
        print("  ⚠️  [rates] DFCU unavailable — falling back to open.er-api.com")
        rates = await _fetch_fallback()

    _set_cache(rates)
    return rates
