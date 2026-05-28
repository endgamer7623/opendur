from pydantic import BaseModel, Field
from datetime import datetime
from typing import Optional
from enum import Enum


class IncomeSource(str, Enum):
    salary = "salary"
    freelance = "freelance"
    trading = "trading"
    dividends = "dividends"
    rent = "rent"
    other = "other"


class IncomeEntry(BaseModel):
    id: str
    amount: float
    currency: str = "UGX"
    source: IncomeSource = IncomeSource.other
    description: str = ""
    date: datetime
    allocation_id: Optional[str] = None
    is_allocated: bool = False
    created_at: Optional[datetime] = None

    @classmethod
    def from_firestore(cls, doc_id: str, data: dict) -> "IncomeEntry":
        data = dict(data)
        data["id"] = doc_id
        for ts_field, mapped in [
            ("date", "date"),
            ("createdAt", "created_at"),
            ("allocationId", "allocation_id"),
            ("isAllocated", "is_allocated"),
        ]:
            if ts_field in data:
                val = data.pop(ts_field)
                if hasattr(val, "to_datetime"):
                    val = val.to_datetime()
                data[mapped] = val
        return cls(**data)


class CreateIncomeRequest(BaseModel):
    amount: float = Field(gt=0)
    currency: str = "UGX"
    source: IncomeSource = IncomeSource.other
    description: str = ""
    date: datetime


class IncomeListResponse(BaseModel):
    entries: list[IncomeEntry]
    total: int
