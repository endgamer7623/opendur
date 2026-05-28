from fastapi import APIRouter, Depends
from google.cloud.firestore_v1 import Client
from core.dependencies import get_current_uid, get_db
from models.user import AllocationRules

router = APIRouter(prefix="/settings", tags=["settings"])


@router.get("")
async def get_settings(
    uid: str = Depends(get_current_uid),
    db: Client = Depends(get_db),
):
    snap = db.collection("users").document(uid).get()
    data = snap.to_dict() or {}
    return {
        "currency": data.get("currency", "UGX"),
        "allocationRules": data.get("allocationRules", AllocationRules().model_dump()),
        "totalNetWorth": data.get("totalNetWorth", 0.0),
    }


@router.patch("")
async def update_settings(
    body: dict,
    uid: str = Depends(get_current_uid),
    db: Client = Depends(get_db),
):
    allowed = {"currency", "allocationRules"}
    updates = {k: v for k, v in body.items() if k in allowed}
    if updates:
        db.collection("users").document(uid).update(updates)
    return {"updated": list(updates.keys())}
