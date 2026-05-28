import firebase_admin
from firebase_admin import credentials, firestore, auth
from .config import get_settings
import os

_app: firebase_admin.App | None = None


def init_firebase() -> firebase_admin.App:
    """Initialize Firebase Admin SDK. Idempotent."""
    global _app
    if _app is not None:
        return _app

    settings = get_settings()
    key_path = settings.firebase_service_account_key

    if os.path.exists(key_path):
        cred = credentials.Certificate(key_path)
    else:
        # Fallback for CI / environments without a key file
        cred = credentials.ApplicationDefault()

    _app = firebase_admin.initialize_app(
        cred,
        {"projectId": settings.firebase_project_id},
    )
    return _app


def get_firestore() -> firestore.client:
    """Return a Firestore client (assumes init_firebase() has been called)."""
    return firestore.client()


def get_auth() -> auth:
    """Return the Firebase Auth module."""
    return auth
