from fastapi import APIRouter
from services.dfcu_rates_service import get_rates

router = APIRouter(tags=["rates"])


@router.get("/rates")
async def fetch_rates():
    """Forex rates — DFCU Bank Uganda with open.er-api.com fallback. Cached 1 hour."""
    return await get_rates()
