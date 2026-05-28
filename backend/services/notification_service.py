"""FCM push notification sender."""
from __future__ import annotations

from firebase_admin import messaging


def send_push(
    token: str,
    title: str,
    body: str,
    data: dict[str, str] | None = None,
) -> str | None:
    """Send a single FCM push notification. Returns message ID or None on error."""
    try:
        message = messaging.Message(
            notification=messaging.Notification(title=title, body=body),
            data=data or {},
            token=token,
        )
        return messaging.send(message)
    except Exception as e:
        print(f"🔔❌ [FCM] Failed to send: {e}")
        return None


def send_multicast(
    tokens: list[str],
    title: str,
    body: str,
    data: dict[str, str] | None = None,
) -> None:
    """Send to multiple tokens at once."""
    if not tokens:
        return
    message = messaging.MulticastMessage(
        notification=messaging.Notification(title=title, body=body),
        data=data or {},
        tokens=tokens,
    )
    try:
        response = messaging.send_each_for_multicast(message)
        print(f"🔔✅ [FCM] {response.success_count} sent, {response.failure_count} failed")
    except Exception as e:
        print(f"🔔❌ [FCM] Multicast error: {e}")


def _get_fcm_tokens(uid: str, db) -> list[str]:
    """Load all registered FCM tokens for a user."""
    doc = db.collection("users").document(uid).get()
    if not doc.exists:
        return []
    tokens = doc.to_dict().get("fcmTokens", [])
    return [t for t in tokens if t]


class NotificationService:
    async def send_allocation_summary(
        self,
        uid: str,
        db,
        total_income: float,
        bills_allocated: float,
        savings_allocated: float,
        investments_allocated: float,
        bills_count: int,
        ai_message: str,
    ) -> None:
        tokens = _get_fcm_tokens(uid, db)
        if not tokens:
            return
        title = "Income allocated"
        body = ai_message or (
            f"UGX {total_income:,.0f} split — "
            f"{bills_count} bill(s) funded, "
            f"UGX {savings_allocated:,.0f} to savings, "
            f"UGX {investments_allocated:,.0f} to investments."
        )
        send_multicast(tokens, title, body, data={"type": "allocation_summary"})

    async def send_underfunded_alert(
        self,
        uid: str,
        db,
        bill_name: str,
        amount: float,
        days_until_due: int,
    ) -> None:
        tokens = _get_fcm_tokens(uid, db)
        if not tokens:
            return
        title = f"Bill underfunded — {bill_name}"
        body = (
            f"UGX {amount:,.0f} needed in {days_until_due} day(s). "
            "Add income to cover it."
        )
        send_multicast(tokens, title, body, data={"type": "underfunded_alert"})
