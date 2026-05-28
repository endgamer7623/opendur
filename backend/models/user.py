from pydantic import BaseModel
from datetime import datetime
from typing import Optional


class AllocationRules(BaseModel):
    bills_minimum: float = 100.0
    savings_target_months: int = 3
    savings_pct: int = 20
    investment_pct: int = 30
    auto_allocate: bool = True
    block_investments_if_savings_below_target: bool = True
    bills_due_days_window: int = 30
    investment_weights: dict[str, float] = {
        "TREASURY_BONDS": 20.0,
        "TREASURY_BILLS": 15.0,
        "FIXED_DEPOSIT": 10.0,
        "UNIT_TRUST": 10.0,
        "MTN_SHARES": 10.0,
        "AIRTEL_SHARES": 5.0,
        "REAL_ESTATE": 15.0,
        "AGRIBUSINESS": 10.0,
        "MONEY_MARKET_FUND": 5.0,
    }

    @classmethod
    def from_firestore(cls, data: dict) -> "AllocationRules":
        if not data:
            return cls()
        mapped = {}
        field_map = {
            "billsMinimum": "bills_minimum",
            "savingsTargetMonths": "savings_target_months",
            "savingsPct": "savings_pct",
            "investmentPct": "investment_pct",
            "autoAllocate": "auto_allocate",
            "blockInvestmentsIfSavingsBelowTarget": "block_investments_if_savings_below_target",
            "billsDueDaysWindow": "bills_due_days_window",
            "investmentWeights": "investment_weights",
        }
        for camel, snake in field_map.items():
            if camel in data:
                mapped[snake] = data[camel]
        return cls(**mapped)


class UserProfile(BaseModel):
    uid: str
    display_name: str
    email: str
    photo_url: Optional[str] = None
    currency: str = "UGX"
    allocation_rules: AllocationRules = AllocationRules()
    total_net_worth: float = 0.0
    created_at: Optional[datetime] = None

    @classmethod
    def from_firestore(cls, doc_id: str, data: dict) -> "UserProfile":
        data = dict(data)
        data["uid"] = doc_id
        if "displayName" in data:
            data["display_name"] = data.pop("displayName")
        if "photoUrl" in data:
            data["photo_url"] = data.pop("photoUrl")
        if "totalNetWorth" in data:
            data["total_net_worth"] = data.pop("totalNetWorth")
        if "allocationRules" in data:
            data["allocation_rules"] = AllocationRules.from_firestore(
                data.pop("allocationRules")
            )
        if "createdAt" in data:
            ts = data.pop("createdAt")
            data["created_at"] = ts.to_datetime() if hasattr(ts, "to_datetime") else ts
        return cls(**data)
