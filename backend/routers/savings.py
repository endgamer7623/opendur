from fastapi import APIRouter, Depends, HTTPException
from google.cloud.firestore_v1 import Client, SERVER_TIMESTAMP
from uuid import uuid4
from core.dependencies import get_current_uid, get_db
from models.savings import SavingsGoal, CreateGoalRequest, DepositRequest

router = APIRouter(prefix="/savings", tags=["savings"])


@router.get("/goals", response_model=list[SavingsGoal])
async def list_goals(
    uid: str = Depends(get_current_uid),
    db: Client = Depends(get_db),
):
    docs = (
        db.collection("users").document(uid).collection("savings_goals")
        .order_by("priority")
        .stream()
    )
    return [SavingsGoal.from_firestore(d.id, d.to_dict()) for d in docs]


@router.post("/goals", response_model=SavingsGoal)
async def create_goal(
    req: CreateGoalRequest,
    uid: str = Depends(get_current_uid),
    db: Client = Depends(get_db),
):
    doc_id = str(uuid4())
    data = {
        "id": doc_id,
        "name": req.name,
        "targetAmount": req.target_amount,
        "currentAmount": req.current_amount,
        "currency": req.currency,
        "deadline": req.deadline,
        "priority": req.priority,
        "emoji": req.emoji,
        "isCompleted": False,
        "createdAt": SERVER_TIMESTAMP,
    }
    db.collection("users").document(uid).collection("savings_goals").document(doc_id).set(data)
    return SavingsGoal(
        id=doc_id,
        name=req.name,
        target_amount=req.target_amount,
        current_amount=req.current_amount,
        currency=req.currency,
        deadline=req.deadline,
        priority=req.priority,
        emoji=req.emoji,
    )


@router.patch("/goals/{goal_id}", response_model=SavingsGoal)
async def update_goal(
    goal_id: str,
    req: CreateGoalRequest,
    uid: str = Depends(get_current_uid),
    db: Client = Depends(get_db),
):
    ref = (
        db.collection("users").document(uid).collection("savings_goals").document(goal_id)
    )
    if not ref.get().exists:
        raise HTTPException(status_code=404, detail="Goal not found")
    ref.update({
        "name": req.name,
        "targetAmount": req.target_amount,
        "currentAmount": req.current_amount,
        "currency": req.currency,
        "deadline": req.deadline,
        "priority": req.priority,
        "emoji": req.emoji,
    })
    return SavingsGoal.from_firestore(goal_id, ref.get().to_dict())


@router.delete("/goals/{goal_id}")
async def delete_goal(
    goal_id: str,
    uid: str = Depends(get_current_uid),
    db: Client = Depends(get_db),
):
    ref = (
        db.collection("users").document(uid).collection("savings_goals").document(goal_id)
    )
    if not ref.get().exists:
        raise HTTPException(status_code=404, detail="Goal not found")
    ref.delete()
    return {"deleted": goal_id}


@router.post("/deposit")
async def deposit_to_goal(
    req: DepositRequest,
    uid: str = Depends(get_current_uid),
    db: Client = Depends(get_db),
):
    ref = (
        db.collection("users")
        .document(uid)
        .collection("savings_goals")
        .document(req.goal_id)
    )
    snap = ref.get()
    if not snap.exists:
        raise HTTPException(status_code=404, detail="Goal not found")

    data = snap.to_dict()
    current = data.get("currentAmount", 0)
    target = data.get("targetAmount", 0)
    new_amount = current + req.amount
    ref.update({
        "currentAmount": new_amount,
        "isCompleted": new_amount >= target,
    })
    return {"goal_id": req.goal_id, "new_amount": new_amount}
