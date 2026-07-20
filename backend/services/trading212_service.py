"""
Trading212 live account service.

Polls the official Trading212 public API (Beta) for account cash/summary
and open positions. Read-only — only GET requests are ever made, so this
can never place, modify, or cancel an order.

Docs: https://docs.trading212.com/api
Auth: HTTP Basic (API key as username, API secret as password).
Rate limits: /equity/account/summary 1 req/5s, /equity/positions 1 req/1s —
the in-process cache below stays well above both.
"""
from __future__ import annotations

import time
from datetime import datetime, timezone

import httpx

from core.config import get_settings

_cache: dict = {}
_CACHE_TTL = 20  # seconds


def _base_url() -> str:
    settings = get_settings()
    return (
        "https://live.trading212.com"
        if settings.trading212_env.lower() == "live"
        else "https://demo.trading212.com"
    )


def is_configured() -> bool:
    settings = get_settings()
    return bool(settings.trading212_api_key and settings.trading212_api_secret)


async def get_account() -> dict:
    """Return cached (≤20s old) Trading212 summary + open positions."""
    cached = _cache.get("account")
    if cached and (time.time() - cached["ts"]) < _CACHE_TTL:
        return cached["data"]

    settings = get_settings()
    if not is_configured():
        raise RuntimeError("Trading212 API key/secret not set in .env")

    auth = (settings.trading212_api_key, settings.trading212_api_secret)
    base = _base_url()

    async with httpx.AsyncClient(auth=auth, timeout=12.0) as client:
        summary_resp = await client.get(f"{base}/api/v0/equity/account/summary")
        summary_resp.raise_for_status()
        summary = summary_resp.json()

        positions_resp = await client.get(f"{base}/api/v0/equity/positions")
        positions_resp.raise_for_status()
        positions = positions_resp.json()

    data = _normalize(summary, positions)
    _cache["account"] = {"data": data, "ts": time.time()}
    return data


def _normalize(summary: dict, positions: list) -> dict:
    cash = summary.get("cash") or {}
    investments = summary.get("investments") or {}

    return {
        "broker": "trading212",
        "currency": summary.get("currency", "USD"),
        "total_value": summary.get("totalValue", 0.0),
        "cash_available": cash.get("availableToTrade", 0.0),
        "cash_reserved": cash.get("reservedForOrders", 0.0),
        "cash_in_pies": cash.get("inPies", 0.0),
        "invested_current_value": investments.get("currentValue", 0.0),
        "invested_total_cost": investments.get("totalCost", 0.0),
        "unrealized_pl": investments.get("unrealizedProfitLoss", 0.0),
        "realized_pl": investments.get("realizedProfitLoss", 0.0),
        "positions": [
            {
                "ticker": (p.get("instrument") or {}).get("ticker", "?"),
                "name": (p.get("instrument") or {}).get("name", "?"),
                "quantity": p.get("quantity", 0.0),
                "avg_price": p.get("averagePricePaid", 0.0),
                "current_price": p.get("currentPrice", 0.0),
                "current_value": (p.get("walletImpact") or {}).get("currentValue", 0.0),
                "unrealized_pl": (p.get("walletImpact") or {}).get("unrealizedProfitLoss", 0.0),
                "currency": (p.get("walletImpact") or {}).get(
                    "currency", summary.get("currency", "USD")
                ),
            }
            for p in positions
        ],
        "updated_at": datetime.now(timezone.utc).isoformat(),
    }
