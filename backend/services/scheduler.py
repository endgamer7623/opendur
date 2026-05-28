"""
APScheduler jobs for OpenDur.

Jobs:
  - daily_bill_reminder_job   : 08:00 Africa/Kampala — remind users of upcoming bills
  - monthly_summary_job        : 1st of month, 07:00 — monthly digest
  - weekly_portfolio_update_job: Sundays 09:00 — portfolio update
"""
from __future__ import annotations

from datetime import datetime, timedelta

from apscheduler.schedulers.asyncio import AsyncIOScheduler
from apscheduler.triggers.cron import CronTrigger

from core.firebase_admin import get_firestore
from services.notification_service import send_push


def create_scheduler() -> AsyncIOScheduler:
    scheduler = AsyncIOScheduler(timezone="Africa/Kampala")

    scheduler.add_job(
        daily_bill_reminder_job,
        CronTrigger(hour=8, timezone="Africa/Kampala"),
        id="daily_bill_reminder",
        replace_existing=True,
    )

    scheduler.add_job(
        monthly_summary_job,
        CronTrigger(day=1, hour=7, timezone="Africa/Kampala"),
        id="monthly_summary",
        replace_existing=True,
    )

    scheduler.add_job(
        weekly_portfolio_update_job,
        CronTrigger(day_of_week="sun", hour=9, timezone="Africa/Kampala"),
        id="weekly_portfolio",
        replace_existing=True,
    )

    return scheduler


# ── Job implementations ───────────────────────────────────────────────────────

async def daily_bill_reminder_job() -> None:
    """
    Scan all users. For each user, find bills due within their reminder window.
    Send FCM push notification: "BillName — UGX amount due in N days."
    """
    db = get_firestore()
    users = db.collection("users").stream()

    for user_doc in users:
        user_data = user_doc.to_dict()
        if not user_data:
            continue

        uid = user_doc.id
        fcm_token = user_data.get("fcmToken")
        rules = user_data.get("allocationRules", {})
        window = rules.get("billsDueDaysWindow", 3)  # use reminder_days_before

        cutoff = datetime.utcnow() + timedelta(days=window)

        bills = (
            db.collection("users")
            .document(uid)
            .collection("bills")
            .where("isPaid", "==", False)
            .where("nextDueDate", "<=", cutoff)
            .stream()
        )

        for bill_doc in bills:
            bill = bill_doc.to_dict()
            due_date = bill.get("nextDueDate")
            if due_date and hasattr(due_date, "to_datetime"):
                due_date = due_date.to_datetime()

            if due_date:
                days_left = (due_date - datetime.utcnow()).days
                name = bill.get("name", "Bill")
                amount = bill.get("amount", 0)

                if fcm_token and days_left >= 0:
                    send_push(
                        token=fcm_token,
                        title=f"Bill due in {days_left} day{'s' if days_left != 1 else ''}",
                        body=f"{name} — UGX {amount:,.0f}",
                        data={"type": "bill_reminder", "billId": bill_doc.id},
                    )


async def monthly_summary_job() -> None:
    """Send monthly financial digest to all users."""
    db = get_firestore()
    now = datetime.utcnow()
    start_of_month = now.replace(day=1, hour=0, minute=0, second=0, microsecond=0)

    users = db.collection("users").stream()

    for user_doc in users:
        user_data = user_doc.to_dict()
        if not user_data:
            continue

        uid = user_doc.id
        fcm_token = user_data.get("fcmToken")
        if not fcm_token:
            continue

        name = user_data.get("displayName", "").split()[0] or "there"

        # Count income this month
        income_this_month = list(
            db.collection("users")
            .document(uid)
            .collection("income")
            .where("date", ">=", start_of_month)
            .stream()
        )
        total_income = sum(
            (d.to_dict() or {}).get("amount", 0) for d in income_this_month
        )

        send_push(
            token=fcm_token,
            title=f"Monthly summary, {name} 📊",
            body=f"You recorded UGX {total_income:,.0f} this month. Tap for your full breakdown.",
            data={"type": "monthly_summary"},
        )


async def weekly_portfolio_update_job() -> None:
    """Send weekly portfolio snapshot to all users."""
    db = get_firestore()
    users = db.collection("users").stream()

    for user_doc in users:
        user_data = user_doc.to_dict()
        if not user_data:
            continue

        uid = user_doc.id
        fcm_token = user_data.get("fcmToken")
        if not fcm_token:
            continue

        investments = list(
            db.collection("users")
            .document(uid)
            .collection("investments")
            .where("isActive", "==", True)
            .stream()
        )

        if not investments:
            continue

        total_value = sum(
            (d.to_dict() or {}).get("currentValue", 0) for d in investments
        )
        maturing = [
            d for d in investments
            if _days_to_maturity(d.to_dict()) is not None
            and 0 < _days_to_maturity(d.to_dict()) <= 30
        ]

        body = f"Total value: UGX {total_value:,.0f}"
        if maturing:
            body += f" | {len(maturing)} investment(s) maturing soon"

        send_push(
            token=fcm_token,
            title="Weekly Portfolio Update 📈",
            body=body,
            data={"type": "weekly_portfolio"},
        )


def _days_to_maturity(data: dict | None) -> int | None:
    if not data:
        return None
    maturity = data.get("maturityDate")
    if maturity is None:
        return None
    if hasattr(maturity, "to_datetime"):
        maturity = maturity.to_datetime()
    return (maturity - datetime.utcnow()).days
