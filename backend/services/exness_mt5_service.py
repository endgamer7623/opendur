"""
Exness live account service — reads balance/equity directly from a local
MetaTrader 5 terminal via the official `MetaTrader5` Python package.

Free, no third-party bridge, no rate limits — it's a direct IPC connection
to a terminal running on this machine. Uses the investor (read-only)
password: the broker server itself rejects any trade request placed under
that login, so this process can only ever read account state.

Requires the Exness MT5 terminal installed locally and the `MetaTrader5`
pip package (Windows only).
Docs: https://www.mql5.com/en/docs/python_metatrader5
"""
from __future__ import annotations

import asyncio
import time
from datetime import datetime, timezone

from core.config import get_settings

_cache: dict = {}
_CACHE_TTL = 20  # seconds

_initialized = False


def is_configured() -> bool:
    settings = get_settings()
    return bool(
        settings.exness_mt5_login
        and settings.exness_mt5_password
        and settings.exness_mt5_server
    )


def _ensure_connected() -> None:
    """Blocking — only call via asyncio.to_thread."""
    global _initialized
    try:
        import MetaTrader5 as mt5
    except ImportError as e:
        raise RuntimeError(
            "MetaTrader5 package not installed (Windows only). "
            "Run: pip install MetaTrader5"
        ) from e

    if _initialized and mt5.terminal_info() is not None:
        return

    settings = get_settings()
    kwargs = dict(
        login=int(settings.exness_mt5_login),
        password=settings.exness_mt5_password,
        server=settings.exness_mt5_server,
        timeout=60000,
    )
    ok = (
        mt5.initialize(settings.exness_mt5_terminal_path, **kwargs)
        if settings.exness_mt5_terminal_path
        else mt5.initialize(**kwargs)
    )
    if not ok:
        raise RuntimeError(f"MT5 initialize failed: {mt5.last_error()}")
    _initialized = True


def _fetch_sync() -> dict:
    import MetaTrader5 as mt5

    _ensure_connected()
    info = mt5.account_info()
    if info is None:
        raise RuntimeError(f"MT5 account_info() returned nothing: {mt5.last_error()}")
    return info._asdict()


async def get_account_info() -> dict:
    """Return cached (≤20s old) Exness balance/equity from the local terminal."""
    cached = _cache.get("account")
    if cached and (time.time() - cached["ts"]) < _CACHE_TTL:
        return cached["data"]

    if not is_configured():
        raise RuntimeError("EXNESS_MT5_LOGIN/PASSWORD/SERVER not set in .env")

    raw = await asyncio.to_thread(_fetch_sync)
    data = _normalize(raw)
    _cache["account"] = {"data": data, "ts": time.time()}
    return data


def _normalize(info: dict) -> dict:
    return {
        "broker": "exness",
        "broker_name": info.get("company", "Exness"),
        "currency": info.get("currency", "USD"),
        "balance": info.get("balance", 0.0),
        "equity": info.get("equity", 0.0),
        "margin": info.get("margin", 0.0),
        "free_margin": info.get("margin_free", 0.0),
        "margin_level": info.get("margin_level", 0.0),
        "leverage": info.get("leverage", 0),
        "login": info.get("login"),
        "server": info.get("server"),
        "credit": info.get("credit", 0.0),
        "profit": info.get("profit", 0.0),
        "trade_allowed": info.get("trade_allowed", False),
        "updated_at": datetime.now(timezone.utc).isoformat(),
    }
