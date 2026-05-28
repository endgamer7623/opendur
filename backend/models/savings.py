from pydantic import BaseModel, Field
from datetime import datetime
from typing import Optional


class SavingsGoal(BaseModel):
    id: str
    name: str
    target_amount: float
    current_amount: float = 0.0
    currency: str = "UGX"
    deadline: Optional[datetime] = None
    priority: int = 1
    emoji: str = "🎯"
    is_completed: bool = False
    created_at: Optional[datetime] = None

    @property
    def progress_pct(self) -> float:
        if self.target_amount <= 0:
            return 0.0
        return min(self.current_amount / self.target_amount, 1.0)

    @property
    def remaining(self) -> float:
        return max(0.0, self.target_amount - self.current_amount)

    @classmethod
    def from_firestore(cls, doc_id: str, data: dict) -> "SavingsGoal":
        data = dict(data)
        data["id"] = doc_id
        for camel, snake in [
            ("targetAmount", "target_amount"),
            ("currentAmount", "current_amount"),
            ("isCompleted", "is_completed"),
            ("createdAt", "created_at"),
        ]:
            if camel in data:
                val = data.pop(camel)
                if hasattr(val, "to_datetime"):
                    val = val.to_datetime()
                data[snake] = val
        if "deadline" in data and hasattr(data["deadline"], "to_datetime"):
            data["deadline"] = data["deadline"].to_datetime()
        return cls(**data)


class CreateGoalRequest(BaseModel):
    name: str
    target_amount: float = Field(gt=0)
    current_amount: float = 0.0
    currency: str = "UGX"
    deadline: Optional[datetime] = None
    priority: int = 1
    emoji: str = "🎯"


class DepositRequest(BaseModel):
    goal_id: str
    amount: float = Field(gt=0)
