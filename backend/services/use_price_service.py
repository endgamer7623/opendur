"""
OpenDur — USE Price Service
============================
Uganda Securities Exchange price fetcher.

CURRENT STATUS: Stub with hardcoded prices.
UPGRADE PATH: Replace fetch_prices() body with real USE API call
when the exchange provides a data endpoint.

Uganda Securities Exchange: https://www.use.or.ug
Listed equities as of May 2026 (prices in UGX):
"""

import httpx
from datetime import datetime


# ── Manual price table (updated weekly until USE API is available) ────────────
# Source: USE daily price list — last updated May 2026
_MANUAL_PRICES: dict[str, float] = {
    "MTNUG": 275.0,     # MTN Uganda Ltd
    "AIRTU": 108.0,     # Airtel Africa plc
    "UMEME": 330.0,     # Umeme Ltd (electricity distributor)
    "DFCU": 980.0,      # dfcu Ltd (development finance)
    "SBU": 26.0,        # Stanbic Bank Uganda
    "BATU": 6000.0,     # British American Tobacco Uganda
    "NIC": 14.0,        # NIC Holdings
    "UCL": 60.0,        # Uganda Clays Ltd
    "CKEQ": 95.0,       # Centenary Bank (OTC)
    "KA": 8.0,          # Kakira Sugar Works
}

_LAST_UPDATED = datetime(2026, 5, 8)  # Update this date when you refresh prices


class USEPriceService:

    async def fetch_prices(self) -> dict[str, float]:
        """
        Fetch current USE equity prices.

        Currently returns hardcoded prices. To upgrade to live data:

        Option A — USE website scraper (unofficial):
        ```python
        async with httpx.AsyncClient() as client:
            r = await client.get("https://www.use.or.ug/content/listed-securities")
            # parse HTML table
            return parse_use_table(r.text)
        ```

        Option B — NSE data proxy (USE uses same data feed as NSE for cross-listed):
        Some USE stocks are also listed on Nairobi, which has better data availability.

        Option C — Financial data broker (paid):
        - Africa Financial Data: africanfinancials.com
        - Refinitiv/LSEG Eikon (enterprise)
        - Bloomberg Terminal feed

        For now, update _MANUAL_PRICES weekly from:
        https://www.use.or.ug/content/market-statistics
        """

        # Try live fetch first (for future use) — falls back to manual prices
        try:
            prices = await self._try_live_fetch()
            if prices:
                return prices
        except Exception:
            pass

        return _MANUAL_PRICES.copy()

    async def _try_live_fetch(self) -> dict[str, float]:
        """
        Placeholder for real USE API integration.
        Returns empty dict until a real endpoint is wired in.
        """
        # ── FUTURE REAL IMPLEMENTATION ──
        # async with httpx.AsyncClient(timeout=10) as client:
        #     response = await client.get(
        #         "https://api.use.or.ug/v1/prices",  # hypothetical
        #         headers={"Authorization": f"Bearer {USE_API_KEY}"},
        #     )
        #     response.raise_for_status()
        #     data = response.json()
        #     return {item["ticker"]: float(item["close"]) for item in data["prices"]}
        return {}

    def get_price(self, ticker: str) -> float | None:
        """Get a single stock price by ticker."""
        return _MANUAL_PRICES.get(ticker.upper())

    def get_all_tickers(self) -> list[str]:
        return list(_MANUAL_PRICES.keys())

    def price_age_days(self) -> int:
        """How many days since prices were last updated."""
        return (datetime.now() - _LAST_UPDATED).days

    def is_stale(self, max_days: int = 7) -> bool:
        """Returns True if manual prices haven't been updated in max_days."""
        return self.price_age_days() > max_days