from fastapi import APIRouter, Depends, HTTPException
from google.cloud.firestore_v1 import Client, SERVER_TIMESTAMP
from uuid import uuid4
from core.dependencies import get_current_uid, get_db
from models.income import CreateIncomeRequest, IncomeEntry, IncomeListResponse

router = APIRouter(prefix="/income", tags=["income"])


@router.post("", response_model=IncomeEntry)
async def record_income(
    req: CreateIncomeRequest,
    uid: str = Depends(get_current_uid),
    db: Client = Depends(get_db),
):
    doc_id = str(uuid4())
    data = {
        "id": doc_id,
        "amount": req.amount,
        "currency": req.currency,
        "source": req.source.value,
        "description": req.description,
        "date": req.date,
        "isAllocated": False,
        "allocationId": None,
        "createdAt": SERVER_TIMESTAMP,
    }
    db.collection("users").document(uid).collection("income").document(doc_id).set(data)
    return IncomeEntry(
        id=doc_id,
        amount=req.amount,
        currency=req.currency,
        source=req.source,
        description=req.description,
        date=req.date,
    )


@router.get("", response_model=IncomeListResponse)
async def list_income(
    uid: str = Depends(get_current_uid),
    db: Client = Depends(get_db),
    limit: int = 50,
):
    docs = (
        db.collection("users")
        .document(uid)
        .collection("income")
        .order_by("date", direction="DESCENDING")
        .limit(limit)
        .stream()
    )
    entries = [IncomeEntry.from_firestore(d.id, d.to_dict()) for d in docs]
    return IncomeListResponse(entries=entries, total=len(entries))


@router.delete("/{income_id}")
async def delete_income(
    income_id: str,
    uid: str = Depends(get_current_uid),
    db: Client = Depends(get_db),
):
    ref = db.collection("users").document(uid).collection("income").document(income_id)
    if not ref.get().exists:
        raise HTTPException(status_code=404, detail="Income entry not found")
    ref.delete()
    return {"deleted": income_id}
