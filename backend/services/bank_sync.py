"""
Bank sync service stub.
Future integration: MTN Mobile Money, Airtel Money, and bank APIs.
"""
from __future__ import annotations


class BankSyncService:
    """
    Placeholder for bank/mobile-money integration.

    Planned integrations:
    - MTN Mobile Money (Uganda) — via MTN MoMo API
    - Airtel Money (Uganda)    — via Airtel Africa API
    - Stanbic / Centenary Bank — Open Banking / screen-scrape
    """

    async def sync_mtn_momo(self, uid: str, phone: str, api_key: str) -> list[dict]:
        raise NotImplementedError("MTN Mobile Money integration coming soon.")

    async def sync_airtel_money(self, uid: str, phone: str, api_key: str) -> list[dict]:
        raise NotImplementedError("Airtel Money integration coming soon.")

    async def get_balance(self, uid: str, provider: str) -> float:
        raise NotImplementedError(f"{provider} balance sync coming soon.")
