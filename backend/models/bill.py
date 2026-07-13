from pydantic import BaseModel, Field
from datetime import datetime
from typing import Optional
from enum import Enum

from models.evidence_event import VerificationState


class BillFrequency(str, Enum):
    monthly = "monthly"
    weekly = "weekly"
    quarterly = "quarterly"
    annual = "annual"
    once = "once"


class BillCategory(str, Enum):
    rent = "rent"
    utility = "utility"
    subscription = "subscription"
    loan = "loan"
    insurance = "insurance"
    other = "other"


class Bill(BaseModel):
    id: str
    name: str
    amount: float
    currency: str = "UGX"
    frequency: BillFrequency = BillFrequency.monthly
    next_due_date: datetime
    category: BillCategory = BillCategory.other
    is_paid: bool = False
    auto_pay: bool = False
    allocated_amount: float = 0.0
    reminder_days_before: int = 3
    notes: str = ""
    created_at: Optional[datetime] = None
    updated_at: Optional[datetime] = None
    # Verification layer
    verification_state: VerificationState = VerificationState.attested
    verified_evidence_id: Optional[str] = None
    verified_at: Optional[datetime] = None
    expected_counterparties: list[str] = Field(default_factory=list)
    payment_method_hint: Optional[str] = None  # "card"|"wallet"|"cash"|"subscription"

    @classmethod
    def from_firestore(cls, doc_id: str, data: dict) -> "Bill":
        data = dict(data)
        data["id"] = doc_id
        # Convert Firestore timestamps
        for field in ["next_due_date", "created_at", "updated_at"]:
            if field in data and hasattr(data[field], "timestamp"):
                data[field] = data[field].to_datetime()
        # Map camelCase keys from Flutter
        if "nextDueDate" in data:
            data["next_due_date"] = data.pop("nextDueDate")
            if hasattr(data["next_due_date"], "to_datetime"):
                data["next_due_date"] = data["next_due_date"].to_datetime()
        if "isPaid" in data:
            data["is_paid"] = data.pop("isPaid")
        if "autoPay" in data:
            data["auto_pay"] = data.pop("autoPay")
        if "allocatedAmount" in data:
            data["allocated_amount"] = float(data.pop("allocatedAmount") or 0)
        if "reminderDaysBefore" in data:
            data["reminder_days_before"] = data.pop("reminderDaysBefore")
        if "createdAt" in data:
            ts = data.pop("createdAt")
            data["created_at"] = ts.to_datetime() if hasattr(ts, "to_datetime") else ts
        if "updatedAt" in data:
            ts = data.pop("updatedAt")
            data["updated_at"] = ts.to_datetime() if hasattr(ts, "to_datetime") else ts
        # Verification fields (camelCase from Firestore)
        if "verificationState" in data:
            data["verification_state"] = data.pop("verificationState")
        if "verifiedEvidenceId" in data:
            data["verified_evidence_id"] = data.pop("verifiedEvidenceId")
        if "verifiedAt" in data:
            ts = data.pop("verifiedAt")
            data["verified_at"] = ts.to_datetime() if hasattr(ts, "to_datetime") else ts
        if "expectedCounterparties" in data:
            data["expected_counterparties"] = data.pop("expectedCounterparties") or []
        if "paymentMethodHint" in data:
            data["payment_method_hint"] = data.pop("paymentMethodHint")
        return cls(**data)


class CreateBillRequest(BaseModel):
    name: str
    amount: float = Field(gt=0)
    currency: str = "UGX"
    frequency: BillFrequency = BillFrequency.monthly
    next_due_date: datetime
    category: BillCategory = BillCategory.other
    auto_pay: bool = False
    reminder_days_before: int = 3
    notes: str = ""
    payment_method_hint: Optional[str] = None  # "card"|"wallet"|"cash"|"subscription"


class UpdateBillRequest(BaseModel):
    name: Optional[str] = None
    amount: Optional[float] = None
    is_paid: Optional[bool] = None
    next_due_date: Optional[datetime] = None
    notes: Optional[str] = None
