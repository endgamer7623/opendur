"""
OpenDur — Bills Router
=======================
Full CRUD + auto-pay + underfunded check endpoints.
All writes go to Firestore via firebase-admin.
Firestore docs use camelCase (written by Flutter freezed toJson).
"""

from datetime import datetime, timedelta, timezone
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel

from core.dependencies import get_current_uid, get_firestore
from models.bill import Bill, CreateBillRequest as BillCreate, UpdateBillRequest as BillUpdate
from services.notification_service import NotificationService

router = APIRouter(prefix="/bills", tags=["bills"])


# ── Request / Response schemas ────────────────────────────────────────────────

class BillResponse(BaseModel):
    id: str
    name: str
    amount: float
    currency: str
    frequency: str
    next_due_date: datetime
    category: str
    is_paid: bool
    auto_pay: bool
    reminder_days_before: int
    allocated_amount: float = 0.0
    notes: Optional[str] = None
    created_at: Optional[datetime] = None
    updated_at: Optional[datetime] = None
    # Verification layer
    verification_state: str = "attested"
    verified_evidence_id: Optional[str] = None
    verified_at: Optional[datetime] = None
    expected_counterparties: list[str] = []
    payment_method_hint: Optional[str] = None

    class Config:
        from_attributes = True


class UnderfundedCheckResponse(BaseModel):
    has_underfunded: bool
    underfunded_bills: list[BillResponse]
    total_shortfall: float
    message: str


class AutoPayRequest(BaseModel):
    bill_ids: list[str]


# ── Helpers ───────────────────────────────────────────────────────────────────

def _ts(val) -> Optional[datetime]:
    """Convert Firestore Timestamp or datetime to datetime, or None."""
    if val is None:
        return None
    if hasattr(val, "datetime"):
        return val.datetime
    if isinstance(val, datetime):
        return val
    return None


def _doc_to_bill(doc) -> BillResponse:
    """
    Map a Firestore bill document (camelCase keys written by Flutter) to BillResponse.
    Flutter's freezed toJson() writes: isPaid, nextDueDate, allocatedAmount, autoPay, etc.
    """
    data = doc.to_dict()
    next_due = _ts(data.get("nextDueDate")) or datetime.now(timezone.utc)
    return BillResponse(
        id=doc.id,
        name=data.get("name", ""),
        amount=float(data.get("amount", 0)),
        currency=data.get("currency", "UGX"),
        frequency=data.get("frequency", "monthly"),
        next_due_date=next_due,
        category=data.get("category", "other"),
        is_paid=data.get("isPaid", False),
        auto_pay=data.get("autoPay", False),
        reminder_days_before=int(data.get("reminderDaysBefore", 3)),
        allocated_amount=float(data.get("allocatedAmount", 0.0)),
        notes=data.get("notes"),
        created_at=_ts(data.get("createdAt")),
        updated_at=_ts(data.get("updatedAt")),
        verification_state=data.get("verificationState", "attested"),
        verified_evidence_id=data.get("verifiedEvidenceId"),
        verified_at=_ts(data.get("verifiedAt")),
        expected_counterparties=data.get("expectedCounterparties") or [],
        payment_method_hint=data.get("paymentMethodHint"),
    )


def _next_due_date(current: datetime, frequency: str) -> datetime:
    freq = frequency.lower()
    if freq == "daily":
        return current + timedelta(days=1)
    elif freq == "weekly":
        return current + timedelta(weeks=1)
    elif freq == "biweekly":
        return current + timedelta(weeks=2)
    elif freq == "monthly":
        # Preserve day-of-month, advance one month
        month = current.month + 1
        year = current.year
        if month > 12:
            month = 1
            year += 1
        day = min(current.day, [31,29 if year%4==0 else 28,31,30,31,30,31,31,30,31,30,31][month-1])
        return current.replace(year=year, month=month, day=day)
    elif freq == "quarterly":
        month = current.month + 3
        year = current.year + (month - 1) // 12
        month = ((month - 1) % 12) + 1
        return current.replace(year=year, month=month)
    elif freq == "annual":
        return current.replace(year=current.year + 1)
    else:
        return current  # "once" — no advance


# snake_case model fields → camelCase Firestore keys for update_bill
_CAMEL_MAP = {
    "next_due_date": "nextDueDate",
    "is_paid": "isPaid",
    "auto_pay": "autoPay",
    "reminder_days_before": "reminderDaysBefore",
    "allocated_amount": "allocatedAmount",
    "paid_at": "paidAt",
    "created_at": "createdAt",
    "updated_at": "updatedAt",
    "verification_state": "verificationState",
    "verified_evidence_id": "verifiedEvidenceId",
    "verified_at": "verifiedAt",
    "expected_counterparties": "expectedCounterparties",
    "payment_method_hint": "paymentMethodHint",
}


# ── Routes ────────────────────────────────────────────────────────────────────

@router.get("", response_model=list[BillResponse])
async def list_bills(
    uid: str = Depends(get_current_uid),
    db=Depends(get_firestore),
):
    """List all bills for the authenticated user, ordered by due date."""
    print(f"📋 [bills] list_bills: uid={uid}")
    docs = (
        db.collection("users")
        .document(uid)
        .collection("bills")
        .order_by("nextDueDate")
        .stream()
    )
    bills = [_doc_to_bill(d) for d in docs]
    print(f"📋 [bills] list_bills: found {len(bills)} bills")
    return bills


@router.get("/upcoming", response_model=list[BillResponse])
async def list_upcoming_bills(
    days: int = 30,
    uid: str = Depends(get_current_uid),
    db=Depends(get_firestore),
):
    """Bills due within the next N days that are still unpaid."""
    cutoff = datetime.now(timezone.utc) + timedelta(days=days)
    print(f"📋 [bills] list_upcoming_bills: uid={uid}, days={days}, cutoff={cutoff.date()}")
    # Single-field query; filter by nextDueDate in Python to avoid composite index
    docs = (
        db.collection("users")
        .document(uid)
        .collection("bills")
        .where("isPaid", "==", False)
        .stream()
    )
    bills = []
    for d in docs:
        bill = _doc_to_bill(d)
        due = bill.next_due_date
        if due.tzinfo is None:
            due = due.replace(tzinfo=timezone.utc)
        if due <= cutoff:
            bills.append(bill)
    bills.sort(key=lambda b: b.next_due_date)
    print(f"📋 [bills] list_upcoming_bills: found {len(bills)} unpaid bills within {days}d")
    return bills


@router.post("", response_model=BillResponse, status_code=status.HTTP_201_CREATED)
async def create_bill(
    payload: BillCreate,
    uid: str = Depends(get_current_uid),
    db=Depends(get_firestore),
):
    """Create a new bill. Stores camelCase keys to match Flutter's Firestore format."""
    import uuid
    from google.cloud.firestore import SERVER_TIMESTAMP

    bill_id = str(uuid.uuid4())
    print(f"📋 [bills] create_bill: uid={uid}, name='{payload.name}', amount={payload.amount:,.0f}")

    # Infer paymentMethodHint and initial verificationState
    payment_hint = payload.payment_method_hint
    category_str = payload.category if isinstance(payload.category, str) else payload.category.value
    if not payment_hint and category_str == "subscription":
        payment_hint = "subscription"

    if payment_hint == "cash":
        initial_vs = "not_applicable"
    elif payment_hint == "subscription" or category_str == "subscription":
        initial_vs = "evidence_pending"
    else:
        initial_vs = "attested"

    # Write camelCase keys — Flutter reads these directly via freezed fromJson
    data = {
        "id": bill_id,
        "name": payload.name,
        "amount": payload.amount,
        "currency": payload.currency,
        "frequency": payload.frequency,
        "nextDueDate": payload.next_due_date,
        "category": payload.category,
        "autoPay": payload.auto_pay,
        "reminderDaysBefore": payload.reminder_days_before,
        "notes": payload.notes,
        "isPaid": False,
        "allocatedAmount": 0.0,
        "verificationState": initial_vs,
        "verifiedEvidenceId": None,
        "verifiedAt": None,
        "expectedCounterparties": [],
        "paymentMethodHint": payment_hint,
        "createdAt": SERVER_TIMESTAMP,
        "updatedAt": SERVER_TIMESTAMP,
    }

    db.collection("users").document(uid).collection("bills").document(bill_id).set(data)
    print(f"✅ [bills] create_bill: created bill_id={bill_id}")

    # Re-fetch to return the saved document
    doc = db.collection("users").document(uid).collection("bills").document(bill_id).get()
    return _doc_to_bill(doc)


@router.patch("/{bill_id}", response_model=BillResponse)
async def update_bill(
    bill_id: str,
    payload: BillUpdate,
    uid: str = Depends(get_current_uid),
    db=Depends(get_firestore),
):
    """Update a bill (any fields). Remaps snake_case model keys to camelCase Firestore keys."""
    from google.cloud.firestore import SERVER_TIMESTAMP

    ref = db.collection("users").document(uid).collection("bills").document(bill_id)
    doc = ref.get()
    if not doc.exists:
        raise HTTPException(status_code=404, detail="Bill not found")

    print(f"📋 [bills] update_bill: bill_id={bill_id}")
    raw = {k: v for k, v in payload.model_dump(exclude_unset=True).items() if v is not None}
    updates = {_CAMEL_MAP.get(k, k): v for k, v in raw.items()}
    updates["updatedAt"] = SERVER_TIMESTAMP
    ref.update(updates)
    print(f"✅ [bills] update_bill: updated bill_id={bill_id} fields={list(updates.keys())}")

    doc = ref.get()
    return _doc_to_bill(doc)


@router.delete("/{bill_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_bill(
    bill_id: str,
    uid: str = Depends(get_current_uid),
    db=Depends(get_firestore),
):
    """Delete a bill permanently."""
    print(f"📋 [bills] delete_bill: bill_id={bill_id}")
    ref = db.collection("users").document(uid).collection("bills").document(bill_id)
    if not ref.get().exists:
        raise HTTPException(status_code=404, detail="Bill not found")
    ref.delete()
    print(f"✅ [bills] delete_bill: deleted bill_id={bill_id}")


@router.post("/{bill_id}/pay", response_model=BillResponse)
async def mark_bill_paid(
    bill_id: str,
    uid: str = Depends(get_current_uid),
    db=Depends(get_firestore),
):
    """
    Mark a bill as paid.
    For recurring bills, automatically advances nextDueDate to the next cycle
    and resets allocatedAmount to 0 for the new cycle.
    """
    from google.cloud.firestore import SERVER_TIMESTAMP

    print(f"📋 [bills] mark_bill_paid: bill_id={bill_id}")
    ref = db.collection("users").document(uid).collection("bills").document(bill_id)
    doc = ref.get()
    if not doc.exists:
        raise HTTPException(status_code=404, detail="Bill not found")

    data = doc.to_dict()
    frequency = data.get("frequency", "once")
    current_due = data.get("nextDueDate")
    payment_hint = data.get("paymentMethodHint")
    category_str = data.get("category", "other")

    if hasattr(current_due, "datetime"):
        current_due = current_due.datetime

    # Determine new verification state based on how user pays
    # verified is NEVER set here — that's the matcher's job exclusively
    if payment_hint == "cash":
        new_vs = "not_applicable"
    elif payment_hint == "subscription" or category_str == "subscription":
        new_vs = "evidence_pending"
    else:
        new_vs = "attested"

    if frequency != "once" and current_due:
        next_due = _next_due_date(current_due, frequency)
        print(f"📋 [bills] mark_bill_paid: recurring bill, next_due={next_due.date()}, vs={new_vs}")
        # New cycle — clear old evidence pointers; set fresh verification state
        updates = {
            "isPaid": False,
            "allocatedAmount": 0.0,
            "nextDueDate": next_due,
            "paidAt": SERVER_TIMESTAMP,
            "updatedAt": SERVER_TIMESTAMP,
            "verificationState": new_vs,
            "verifiedEvidenceId": None,
            "verifiedAt": None,
        }
    else:
        print(f"📋 [bills] mark_bill_paid: one-time bill, isPaid=True, vs={new_vs}")
        updates = {
            "isPaid": True,
            "paidAt": SERVER_TIMESTAMP,
            "updatedAt": SERVER_TIMESTAMP,
            "verificationState": new_vs,
            "verifiedEvidenceId": None,
            "verifiedAt": None,
        }

    ref.update(updates)
    print(f"✅ [bills] mark_bill_paid: done bill_id={bill_id}")
    doc = ref.get()
    return _doc_to_bill(doc)


@router.post("/{bill_id}/unpay", response_model=BillResponse)
async def mark_bill_unpaid(
    bill_id: str,
    uid: str = Depends(get_current_uid),
    db=Depends(get_firestore),
):
    """Undo a payment — mark bill as unpaid again."""
    from google.cloud.firestore import SERVER_TIMESTAMP

    print(f"📋 [bills] mark_bill_unpaid: bill_id={bill_id}")
    ref = db.collection("users").document(uid).collection("bills").document(bill_id)
    if not ref.get().exists:
        raise HTTPException(status_code=404, detail="Bill not found")

    ref.update({
        "isPaid": False,
        "paidAt": None,
        "updatedAt": SERVER_TIMESTAMP,
        "verificationState": "attested",
        "verifiedEvidenceId": None,
        "verifiedAt": None,
    })
    print(f"✅ [bills] mark_bill_unpaid: done bill_id={bill_id}")
    return _doc_to_bill(ref.get())


@router.post("/auto-pay", response_model=dict)
async def auto_pay_bills(
    payload: AutoPayRequest,
    uid: str = Depends(get_current_uid),
    db=Depends(get_firestore),
):
    """
    Called by the allocation engine after income is split.
    Marks all bills in the list as paid and advances their due dates.
    """
    from google.cloud.firestore import SERVER_TIMESTAMP

    print(f"📋 [bills] auto_pay_bills: uid={uid}, bill_ids={payload.bill_ids}")
    batch = db.batch()
    advanced_count = 0

    for bill_id in payload.bill_ids:
        ref = db.collection("users").document(uid).collection("bills").document(bill_id)
        doc = ref.get()
        if not doc.exists:
            print(f"❌ [bills] auto_pay_bills: bill_id={bill_id} not found, skipping")
            continue

        data = doc.to_dict()
        frequency = data.get("frequency", "once")
        current_due = data.get("nextDueDate")
        if hasattr(current_due, "datetime"):
            current_due = current_due.datetime

        if frequency != "once" and current_due:
            next_due = _next_due_date(current_due, frequency)
            print(f"📋 [bills] auto_pay_bills: bill_id={bill_id} recurring, next_due={next_due.date()}")
            updates = {
                "isPaid": False,
                "allocatedAmount": 0.0,
                "nextDueDate": next_due,
                "paidAt": SERVER_TIMESTAMP,
                "updatedAt": SERVER_TIMESTAMP,
            }
            advanced_count += 1
        else:
            print(f"📋 [bills] auto_pay_bills: bill_id={bill_id} one-time, isPaid=True")
            updates = {
                "isPaid": True,
                "paidAt": SERVER_TIMESTAMP,
                "updatedAt": SERVER_TIMESTAMP,
            }

        batch.update(ref, updates)

    batch.commit()
    print(f"✅ [bills] auto_pay_bills: {len(payload.bill_ids)} paid, {advanced_count} auto-advanced")

    return {
        "paid_count": len(payload.bill_ids),
        "auto_advanced_count": advanced_count,
        "message": f"{len(payload.bill_ids)} bill(s) marked as paid. "
                   f"{advanced_count} recurring bill(s) auto-advanced to next cycle.",
    }


@router.get("/underfunded-check", response_model=UnderfundedCheckResponse)
async def check_underfunded_bills(
    available_balance: float = 0.0,
    days: int = 7,
    uid: str = Depends(get_current_uid),
    db=Depends(get_firestore),
):
    """
    Checks which bills due within [days] days cannot be covered by [available_balance].
    Triggers push notifications for underfunded bills.
    """
    cutoff = datetime.now(timezone.utc) + timedelta(days=days)
    print(f"📋 [bills] underfunded_check: uid={uid}, balance={available_balance:,.0f}, days={days}")

    # Single-field query; filter by nextDueDate in Python to avoid composite index
    docs = (
        db.collection("users")
        .document(uid)
        .collection("bills")
        .where("isPaid", "==", False)
        .stream()
    )
    all_bills = [_doc_to_bill(d) for d in docs]
    bills = []
    for bill in all_bills:
        due = bill.next_due_date
        if due.tzinfo is None:
            due = due.replace(tzinfo=timezone.utc)
        if due <= cutoff:
            bills.append(bill)
    bills.sort(key=lambda b: b.next_due_date)
    underfunded = []
    remaining = available_balance

    for bill in bills:
        if remaining >= bill.amount:
            remaining -= bill.amount
        else:
            underfunded.append(bill)

    total_shortfall = sum(b.amount for b in underfunded) - max(0, remaining)
    print(f"📋 [bills] underfunded_check: {len(bills)} bills checked, {len(underfunded)} underfunded, shortfall={total_shortfall:,.0f}")

    # Send push notifications for underfunded bills
    notif = NotificationService()
    for bill in underfunded:
        days_left = (bill.next_due_date - datetime.now(bill.next_due_date.tzinfo)).days
        await notif.send_underfunded_alert(
            uid=uid,
            db=db,
            bill_name=bill.name,
            amount=bill.amount,
            days_until_due=max(0, days_left),
        )

    message = (
        f"All {len(bills)} upcoming bills can be covered."
        if not underfunded
        else f"{len(underfunded)} bill(s) cannot be covered — UGX {total_shortfall:,.0f} shortfall."
    )

    return UnderfundedCheckResponse(
        has_underfunded=len(underfunded) > 0,
        underfunded_bills=underfunded,
        total_shortfall=max(0.0, total_shortfall),
        message=message,
    )
