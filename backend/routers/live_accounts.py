"""
OpenDur — Live Trading Accounts Router
========================================
Read-only bridges into external brokerage accounts (Trading212, Exness via
MetaApi.cloud) so the Investments tab can show a live reference alongside
manually tracked assets. Every call downstream is a GET — nothing here can
place, modify, or cancel a trade.
"""
from fastapi import APIRouter, Depends, HTTPException

from core.dependencies import get_current_uid
from services import trading212_service, exness_mt5_service

router = APIRouter(prefix="/investments/live", tags=["live-accounts"])


@router.get("/status")
async def get_live_accounts_status(uid: str = Depends(get_current_uid)):
    """Which live accounts are configured, so the UI knows what to render."""
    return {
        "trading212": trading212_service.is_configured(),
        "exness": exness_mt5_service.is_configured(),
    }


@router.get("/trading212")
async def get_trading212_account(uid: str = Depends(get_current_uid)):
    if not trading212_service.is_configured():
        raise HTTPException(status_code=404, detail="Trading212 not configured")
    try:
        return await trading212_service.get_account()
    except Exception as e:
        raise HTTPException(status_code=502, detail=f"Trading212 fetch failed: {e}")


@router.get("/exness")
async def get_exness_account(uid: str = Depends(get_current_uid)):
    if not exness_mt5_service.is_configured():
        raise HTTPException(status_code=404, detail="Exness MT5 not configured")
    try:
        return await exness_mt5_service.get_account_info()
    except Exception as e:
        raise HTTPException(status_code=502, detail=f"Exness fetch failed: {e}")
