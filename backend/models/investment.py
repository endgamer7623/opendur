from pydantic import BaseModel, Field
from datetime import datetime
from typing import Optional
from enum import Enum


class AssetType(str, Enum):
    TREASURY_BONDS = "TREASURY_BONDS"
    TREASURY_BILLS = "TREASURY_BILLS"
    FIXED_DEPOSIT = "FIXED_DEPOSIT"
    UNIT_TRUST = "UNIT_TRUST"
    MTN_SHARES = "MTN_SHARES"
    AIRTEL_SHARES = "AIRTEL_SHARES"
    REAL_ESTATE = "REAL_ESTATE"
    AGRIBUSINESS = "AGRIBUSINESS"
    MONEY_MARKET_FUND = "MONEY_MARKET_FUND"
    FOREX = "forex"


class InterestRateType(str, Enum):
    annual = "annual"
    fixed = "fixed"
    variable = "variable"


class Investment(BaseModel):
    id: str
    asset_type: AssetType
    name: str
    institution: str = ""
    capital_invested: float
    current_value: float
    currency: str = "UGX"
    interest_rate: float = 0.0
    interest_rate_type: InterestRateType = InterestRateType.annual
    maturity_date: Optional[datetime] = None
    purchase_date: datetime
    units: float = 0.0
    price_per_unit: float = 0.0
    dividends_received: float = 0.0
    notes: str = ""
    is_active: bool = True
    target_allocation_pct: float = 0.0
    created_at: Optional[datetime] = None
    updated_at: Optional[datetime] = None

    @property
    def roi_pct(self) -> float:
        if self.capital_invested <= 0:
            return 0.0
        return ((self.current_value - self.capital_invested) / self.capital_invested) * 100

    @property
    def days_to_maturity(self) -> Optional[int]:
        if self.maturity_date is None:
            return None
        delta = (self.maturity_date - datetime.utcnow()).days
        return max(0, delta)

    @property
    def is_maturing_soon(self) -> bool:
        d = self.days_to_maturity
        return d is not None and 0 < d <= 30

    @classmethod
    def from_firestore(cls, doc_id: str, data: dict) -> "Investment":
        data = dict(data)
        data["id"] = doc_id
        mapping = {
            "assetType": "asset_type",
            "capitalInvested": "capital_invested",
            "currentValue": "current_value",
            "interestRate": "interest_rate",
            "interestRateType": "interest_rate_type",
            "maturityDate": "maturity_date",
            "purchaseDate": "purchase_date",
            "pricePerUnit": "price_per_unit",
            "dividendsReceived": "dividends_received",
            "isActive": "is_active",
            "targetAllocationPct": "target_allocation_pct",
            "createdAt": "created_at",
            "updatedAt": "updated_at",
        }
        for camel, snake in mapping.items():
            if camel in data:
                val = data.pop(camel)
                if hasattr(val, "to_datetime"):
                    val = val.to_datetime()
                data[snake] = val
        return cls(**data)


class CreateInvestmentRequest(BaseModel):
    asset_type: AssetType
    name: str
    institution: str = ""
    capital_invested: float = Field(gt=0)
    current_value: Optional[float] = None
    currency: str = "UGX"
    interest_rate: float = 0.0
    interest_rate_type: InterestRateType = InterestRateType.annual
    maturity_date: Optional[datetime] = None
    purchase_date: datetime
    units: float = 0.0
    price_per_unit: float = 0.0
    notes: str = ""
    target_allocation_pct: float = 0.0


class PortfolioSummary(BaseModel):
    total_value: float
    total_capital: float
    total_roi_pct: float
    investments_count: int
    maturing_soon: list[dict]
    by_asset_type: dict[str, float]
