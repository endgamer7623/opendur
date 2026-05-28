from fastapi import Depends, HTTPException, status
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from firebase_admin import auth
from .firebase_admin import get_firestore, get_auth
from google.cloud.firestore_v1 import Client

bearer = HTTPBearer()


async def get_current_uid(
    credentials: HTTPAuthorizationCredentials = Depends(bearer),
) -> str:
    """Verify Firebase ID token and return the UID."""
    token = credentials.credentials
    try:
        decoded = auth.verify_id_token(token)
        return decoded["uid"]
    except Exception as e:
        print(f"❌ TOKEN VERIFICATION FAILED: {e}", flush=True)
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail=f"Invalid or expired token: {e}",
        )


async def get_db() -> Client:
    """Provide a Firestore client."""
    return get_firestore()
