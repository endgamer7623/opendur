from fastapi import APIRouter, Depends
from google.cloud.firestore_v1 import Client, SERVER_TIMESTAMP
from core.dependencies import get_current_uid, get_db
from models.user import UserProfile, AllocationRules

router = APIRouter(prefix="/auth", tags=["auth"])


@router.post("/verify")
async def verify_token(
    uid: str = Depends(get_current_uid),
    db: Client = Depends(get_db),
):
    """
    Verify a Firebase token and create a user doc if it doesn't exist.
    Called on first app launch.
    """
    user_ref = db.collection("users").document(uid)
    snap = user_ref.get()

    if not snap.exists:
        user_ref.set(
            {
                "uid": uid,
                "displayName": "",
                "email": "",
                "photoUrl": None,
                "currency": "UGX",
                "allocationRules": AllocationRules().model_dump(),
                "totalNetWorth": 0.0,
                "createdAt": SERVER_TIMESTAMP,
            }
        )
        return {"status": "created", "uid": uid}

    return {"status": "exists", "uid": uid}
