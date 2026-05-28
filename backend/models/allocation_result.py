from pydantic import BaseModel
from datetime import datetime
from typing import Literal, Optional


class AllocationResult(BaseModel):
    """The output of AllocationEngine.allocate()."""
    total_income: float
    bills_allocated: float
    savings_allocated: float
    investments_allocated: float
    unallocated: float
    investment_breakdown: dict[str, float]
    bills_covered: list[str]
    bills_partial: list[str]
    bills_partial_amounts: dict[str, float]
    savings_goals_funded: list[str]
    savings_goals_amounts: dict[str, float]
    warnings: list[str]
    status: Literal["ok", "underfunded", "emergency_mode", "surplus"]
    engine_version: str = "1.0"


class AllocationRecord(BaseModel):
    """What gets persisted to Firestore /allocations/{id}."""
    id: str
    income_id: str
    total_amount: float
    currency: str = "UGX"
    bills_amount: float
    savings_amount: float
    investments_amount: float
    unallocated_amount: float
    breakdown: dict
    engine_version: str = "1.0"
    created_at: Optional[datetime] = None

    @classmethod
    def from_result(
        cls,
        record_id: str,
        income_id: str,
        result: AllocationResult,
        currency: str = "UGX",
    ) -> "AllocationRecord":
        return cls(
            id=record_id,
            income_id=income_id,
            total_amount=result.total_income,
            currency=currency,
            bills_amount=result.bills_allocated,
            savings_amount=result.savings_allocated,
            investments_amount=result.investments_allocated,
            unallocated_amount=result.unallocated,
            breakdown={
                "billsCovered": result.bills_covered,
                "billsPartial": result.bills_partial,
                "savingsGoalsFunded": result.savings_goals_funded,
                "investmentSplit": result.investment_breakdown,
                "warnings": result.warnings,
                "status": result.status,
            },
            engine_version=result.engine_version,
        )

    def to_firestore(self) -> dict:
        from google.cloud.firestore_v1 import SERVER_TIMESTAMP
        return {
            "id": self.id,
            "incomeId": self.income_id,
            "totalAmount": self.total_amount,
            "currency": self.currency,
            "billsAmount": self.bills_amount,
            "savingsAmount": self.savings_amount,
            "investmentsAmount": self.investments_amount,
            "unallocatedAmount": self.unallocated_amount,
            "breakdown": self.breakdown,
            "engineVersion": self.engine_version,
            "createdAt": SERVER_TIMESTAMP,
        }
