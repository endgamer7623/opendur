"""
OpenDur — Allocation Router v3 (LLM-powered)
=============================================
Replaces the rules-based AllocationEngine with a real LLM call.
The LLM reads the user's full financial context and returns a structured
JSON decision with per-item reasoning.

Routes:
  POST /allocation/run     — main allocation endpoint (LLM-powered)
  GET  /allocation/reserve — get current reserve buffer balance
  DELETE /allocation/reserve — clear reserve buffer
  GET  /allocation/history — last N allocation records
"""
from __future__ import annotations

import uuid
import logging
from datetime import datetime

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel

from core.dependencies import get_current_uid, get_firestore
from services.context_builder import build_financial_context
from services.llm_allocation_service import LLMAllocationService
from services.notification_service import NotificationService

logger = logging.getLogger(__name__)
router = APIRouter(prefix="/allocation", tags=["allocation"])
_llm_service = LLMAllocationService()


# ── Request model ─────────────────────────────────────────────────────────────

class RunAllocationRequest(BaseModel):
    income_id: str
    income_amount: float
    income_source: str = "other"
    currency: str = "UGX"


# ── Reserve loader (shared by /run and /reserve routes) ───────────────────────

def _load_reserve(uid: str, db) -> float:
    doc = db.collection("users").document(uid).collection("wallet").document("reserve").get()
    return float(doc.to_dict().get("balance", 0.0)) if doc.exists else 0.0


# ── Main allocation endpoint ──────────────────────────────────────────────────

@router.post("/run")
async def run_allocation(
    payload: RunAllocationRequest,
    uid: str = Depends(get_current_uid),
    db=Depends(get_firestore),
):
    """
    LLM-powered allocation endpoint. Called immediately after income is recorded.

    Flow:
    1. Verify income record exists and hasn't been allocated yet
    2. Build complete FinancialContext from Firestore
    3. Call LLM (Claude or GPT-4o fallback) with full context
    4. Validate and auto-correct the JSON decision returned by LLM
    5. Execute decision — write all Firestore updates atomically
    6. Fire push notification
    7. Return decision to Flutter for the animated result screen
    """
    from google.cloud.firestore import SERVER_TIMESTAMP

    print(f"\n{'#'*60}", flush=True)
    print(f"[ALLOCATION ROUTER] POST /allocation/run")
    print(f"[ALLOCATION ROUTER] uid={uid} | income_id={payload.income_id} | amount={payload.currency} {payload.income_amount:,.0f} | source={payload.income_source}")
    print(f"{'#'*60}")

    logger.info(
        "run_allocation: uid=%s income_id=%s amount=%.0f %s",
        uid, payload.income_id, payload.income_amount, payload.currency,
    )

    # ── Step 1: verify income ─────────────────────────────────────────────────
    print(f"\n[ROUTER STEP 1] Verifying income record in Firestore...")
    income_ref = (
        db.collection("users").document(uid)
        .collection("income").document(payload.income_id)
    )
    income_doc = income_ref.get()
    print(f"  income doc exists: {income_doc.exists}")
    if not income_doc.exists:
        print(f"  ERROR: Income record {payload.income_id} not found")
        raise HTTPException(status_code=404, detail="Income record not found")
    income_data = income_doc.to_dict()
    print(f"  income record: {income_data}")
    if income_data.get("isAllocated", False):
        print(f"  ERROR: Income already allocated (isAllocated=True)")
        raise HTTPException(status_code=400, detail="This income has already been allocated")
    print(f"  Income verified OK — not yet allocated")

    # ── Step 2: build context ─────────────────────────────────────────────────
    print(f"\n[ROUTER STEP 2] Building financial context...")
    try:
        ctx = await build_financial_context(
            uid=uid,
            db=db,
            income_amount=payload.income_amount,
            income_source=payload.income_source,
            income_currency=payload.currency,
        )
    except Exception as e:
        print(f"  ERROR building context: {e}")
        logger.error("context build failed: %s", e)
        raise HTTPException(status_code=500, detail=f"Failed to load financial data: {e}")

    print(f"  Context built: {len(ctx.bills)} bills | {len(ctx.savings_containers)} savings | {len(ctx.investments)} investments | reserve={ctx.reserve_balance:,.0f}")
    logger.info(
        "context built: %d bills, %d savings containers, %d investments, reserve=%.0f",
        len(ctx.bills), len(ctx.savings_containers), len(ctx.investments), ctx.reserve_balance,
    )

    # ── Step 3: call LLM ──────────────────────────────────────────────────────
    print(f"\n[ROUTER STEP 3] Calling LLM allocation service...")
    try:
        decision = await _llm_service.decide(ctx)
    except Exception as e:
        print(f"  ERROR from LLM: {e}")
        logger.error("LLM allocation failed: %s", e)
        raise HTTPException(status_code=500, detail=f"AI allocation failed: {e}")

    print(f"\n[ROUTER STEP 3] LLM decision received:")
    print(f"  status={decision.status} | model={decision.model_used}")
    print(f"  total_income={decision.total_income:,.0f} | total_allocated={decision.total_allocated:,.0f} | unallocated={decision.unallocated:,.0f}")
    print(f"  reserve_amount={decision.reserve_amount:,.0f} | new_reserve_total={decision.new_reserve_total:,.0f}")
    print(f"  Bills ({len(decision.bills)}):")
    for b in decision.bills:
        print(f"    - {b.bill_name} | amount={b.amount:,.0f} | new_total={b.new_allocated_total:,.0f} | funded={b.is_fully_funded} | {b.reason[:60]}")
    print(f"  Savings ({len(decision.savings)}):")
    for s in decision.savings:
        print(f"    - {s.container_name} | amount={s.amount:,.0f} | new_total={s.new_total:,.0f}")
    print(f"  Investments ({len(decision.investments)}):")
    for i in decision.investments:
        print(f"    - {i.asset_name} | amount={i.amount:,.0f} | action={i.action} | buffer={i.new_buffer_total:,.0f}")
    if decision.warnings:
        print(f"  Warnings: {decision.warnings}")
    print(f"  AI message: {decision.ai_message}")

    logger.info(
        "LLM decision: status=%s model=%s bills=%d savings=%d investments=%d unallocated=%.0f",
        decision.status, decision.model_used,
        len(decision.bills), len(decision.savings), len(decision.investments),
        decision.unallocated,
    )

    # ── Step 3b: validate and auto-correct allocation totals ──────────────────
    # Claude occasionally makes arithmetic errors. We catch and fix them here
    # by adjusting the General Savings container to absorb any discrepancy.
    bills_sum = sum(b.amount for b in decision.bills)
    savings_sum = sum(s.amount for s in decision.savings)
    investments_sum = sum(i.amount for i in decision.investments)
    actual_total = bills_sum + savings_sum + investments_sum + decision.reserve_amount
    declared_income = payload.income_amount  # use the real income, not what LLM declared
    discrepancy = declared_income - actual_total

    print(f"\n[ROUTER STEP 3b] Validating allocation totals...")
    print(f"  Declared income:  UGX {declared_income:,.0f}")
    print(f"  Bills sum:        UGX {bills_sum:,.0f}")
    print(f"  Savings sum:      UGX {savings_sum:,.0f}")
    print(f"  Investments sum:  UGX {investments_sum:,.0f}")
    print(f"  Reserve:          UGX {decision.reserve_amount:,.0f}")
    print(f"  Actual total:     UGX {actual_total:,.0f}")
    print(f"  Discrepancy:      UGX {discrepancy:,.0f}")

    if abs(discrepancy) > 100:
        print(f"  WARNING: Discrepancy of UGX {discrepancy:,.0f} detected — auto-correcting via General Savings...")

        # Find the general savings container
        general_savings = next(
            (s for s in decision.savings if s.container_id == "general"),
            None
        )

        if general_savings is not None:
            old_amount = general_savings.amount
            new_amount = max(0.0, general_savings.amount + discrepancy)
            new_total = max(0.0, general_savings.new_total + discrepancy)

            general_savings.amount = new_amount
            general_savings.new_total = new_total

            print(f"  General Savings adjusted: UGX {old_amount:,.0f} → UGX {new_amount:,.0f}")
            corrected_total = bills_sum + sum(s.amount for s in decision.savings) + investments_sum + decision.reserve_amount
            print(f"  New actual total: UGX {corrected_total:,.0f}")

            decision.warnings.append(
                f"Allocation auto-corrected: UGX {abs(discrepancy):,.0f} "
                f"{'added to' if discrepancy > 0 else 'removed from'} General Savings "
                f"to ensure full income is allocated."
            )
        else:
            print(f"  WARNING: No general savings container found to absorb discrepancy.")

    # Recalculate final totals after correction
    bills_allocated = sum(b.amount for b in decision.bills)
    savings_allocated = sum(s.amount for s in decision.savings)
    investments_allocated = sum(i.amount for i in decision.investments)
    final_total = bills_allocated + savings_allocated + investments_allocated + decision.reserve_amount
    print(f"  Final verified total: UGX {final_total:,.0f} (income: UGX {declared_income:,.0f})")

    # ── Step 4: write to Firestore atomically ─────────────────────────────────
    print(f"\n[ROUTER STEP 4] Building Firestore batch write...")
    alloc_id = str(uuid.uuid4())
    batch = db.batch()

    # Update bill allocatedAmount and isPaid
    for b in decision.bills:
        ref = (
            db.collection("users").document(uid)
            .collection("bills").document(b.bill_id)
        )
        print(f"  [BATCH] bills/{b.bill_id} → allocatedAmount={b.new_allocated_total:,.0f} isPaid={b.is_fully_funded}")
        batch.update(ref, {
            "allocatedAmount": b.new_allocated_total,
            "isPaid": b.is_fully_funded,
            "updatedAt": SERVER_TIMESTAMP,
        })

    # Update savings_goals balances (camelCase — Flutter-created documents)
    for s in decision.savings:
        ref = (
            db.collection("users").document(uid)
            .collection("savings_goals").document(s.container_id)
        )
        print(f"  [BATCH] savings_goals/{s.container_id} → currentAmount={s.new_total:,.0f}")
        batch.update(ref, {
            "currentAmount": s.new_total,
            "updatedAt": SERVER_TIMESTAMP,
        })

    # Update investment allocation buffers
    # Only update documents that actually exist in Firestore.
    # If the LLM suggests a new investment that doesn't exist yet, skip the write.
    for inv in decision.investments:
        if inv.action == "add_to_buffer":
            ref = (
                db.collection("users").document(uid)
                .collection("investments").document(inv.asset_id)
            )
            inv_doc = ref.get()
            if inv_doc.exists:
                print(f"  [BATCH] investments/{inv.asset_id} → allocationBuffer={inv.new_buffer_total:,.0f}")
                batch.update(ref, {
                    "allocationBuffer": inv.new_buffer_total,
                    "updatedAt": SERVER_TIMESTAMP,
                })
            else:
                print(f"  [BATCH] investments/{inv.asset_id} — SKIP (document does not exist, suggested by LLM)")
        else:
            print(f"  [BATCH] investments/{inv.asset_id} — action={inv.action} (no buffer write)")

    # Update reserve buffer
    reserve_ref = (
        db.collection("users").document(uid)
        .collection("wallet").document("reserve")
    )
    print(f"  [BATCH] wallet/reserve → balance={decision.new_reserve_total:,.0f}")
    batch.set(
        reserve_ref,
        {"balance": decision.new_reserve_total, "last_updated": SERVER_TIMESTAMP},
        merge=True,
    )

    # Save allocation record
    alloc_ref = (
        db.collection("users").document(uid)
        .collection("allocations").document(alloc_id)
    )

    print(f"  [BATCH] allocations/{alloc_id} → totals: bills={bills_allocated:,.0f} savings={savings_allocated:,.0f} investments={investments_allocated:,.0f}")
    batch.set(alloc_ref, {
        "id": alloc_id,
        "income_id": payload.income_id,
        "total_income": declared_income,
        "bills_allocated": bills_allocated,
        "savings_allocated": savings_allocated,
        "investments_allocated": investments_allocated,
        "reserve_added": decision.reserve_amount,
        "unallocated": max(0.0, declared_income - final_total),
        "status": decision.status,
        "warnings": decision.warnings,
        "reasoning": decision.reasoning,
        "ai_message": decision.ai_message,
        "model_used": decision.model_used,
        "engine": decision.engine,
        "bills_detail": [b.model_dump() for b in decision.bills],
        "savings_detail": [s.model_dump() for s in decision.savings],
        "investment_detail": [i.model_dump() for i in decision.investments],
        "created_at": SERVER_TIMESTAMP,
    })

    # Mark income as allocated (camelCase — Flutter-created documents)
    batch.update(income_ref, {
        "isAllocated": True,
        "allocationId": alloc_id,
        "updatedAt": SERVER_TIMESTAMP,
    })

    print(f"\n[ROUTER STEP 4] Committing Firestore batch ({len(decision.bills)} bill writes, {len(decision.savings)} savings writes, reserve + allocation record)...")
    try:
        batch.commit()
        print(f"  Batch committed OK — alloc_id={alloc_id}")
        logger.info("batch committed: alloc_id=%s", alloc_id)
    except Exception as e:
        print(f"  ERROR: Batch commit failed: {e}")
        logger.error("Firestore batch commit failed: %s", e)
        raise HTTPException(status_code=500, detail=f"Failed to save allocation: {e}")

    # ── Step 5: push notification ─────────────────────────────────────────────
    print(f"\n[ROUTER STEP 5] Sending push notification...")
    try:
        notif = NotificationService()
        await notif.send_allocation_summary(
            uid=uid,
            db=db,
            total_income=declared_income,
            bills_allocated=bills_allocated,
            savings_allocated=savings_allocated,
            investments_allocated=investments_allocated,
            bills_count=len([b for b in decision.bills if b.is_fully_funded]),
            ai_message=decision.ai_message,
        )
    except Exception as e:
        print(f"  Notification failed (non-fatal): {e}")
        logger.warning("notification failed (non-fatal): %s", e)

    # ── Step 6: return Flutter-compatible response ────────────────────────────
    print(f"\n[ROUTER STEP 6] Building Flutter response...")
    print(f"{'#'*60}")
    print(f"[ALLOCATION ROUTER] COMPLETE — alloc_id={alloc_id} | status={decision.status}")
    print(f"{'#'*60}\n")

    return {
        "alloc_id": alloc_id,
        "total_income": declared_income,
        "currency": payload.currency,
        "bills_allocated": bills_allocated,
        "bills_allocations": [
            {
                "bill_id": b.bill_id,
                "bill_name": b.bill_name,
                "amount_added": b.amount,
                "new_total": b.new_allocated_total,
                "bill_amount": b.bill_amount,
                "progress_pct": round(b.progress_pct, 1),
                "is_fully_funded": b.is_fully_funded,
                "reason": b.reason,
            }
            for b in decision.bills
        ],
        "reserve_added": decision.reserve_amount,
        "new_reserve_total": decision.new_reserve_total,
        "savings_allocated": savings_allocated,
        "savings_allocations": [
            {
                "container_id": s.container_id,
                "container_name": s.container_name,
                "amount_added": s.amount,
                "new_total": s.new_total,
                "target": s.target,
                "progress_pct": round(s.progress_pct, 1),
                "reason": s.reason,
            }
            for s in decision.savings
        ],
        "investments_allocated": investments_allocated,
        "investment_suggestions": [
            {
                "asset_id": i.asset_id,
                "asset_name": i.asset_name,
                "asset_type": i.asset_type,
                "amount_suggested": i.amount,
                "action": i.action,
                "new_buffer": i.new_buffer_total,
                "message": i.user_action_required,
                "reason": i.reason,
            }
            for i in decision.investments
        ],
        "unallocated": max(0.0, declared_income - final_total),
        "status": decision.status,
        "warnings": decision.warnings,
        "ai_message": decision.ai_message,
        "reasoning": decision.reasoning,
        "model_used": decision.model_used,
        "engine_version": f"llm-{decision.model_used}",
    }


# ── Reserve routes (unchanged) ────────────────────────────────────────────────

@router.get("/reserve")
async def get_reserve_balance(
    uid: str = Depends(get_current_uid),
    db=Depends(get_firestore),
):
    """Returns the current reserve buffer balance."""
    return {"balance": _load_reserve(uid, db)}


@router.delete("/reserve")
async def clear_reserve(
    uid: str = Depends(get_current_uid),
    db=Depends(get_firestore),
):
    """Clears the reserve buffer (manual override)."""
    from google.cloud.firestore import SERVER_TIMESTAMP
    db.collection("users").document(uid).collection("wallet").document("reserve").set(
        {"balance": 0.0, "cleared_at": SERVER_TIMESTAMP}
    )
    return {"balance": 0.0, "message": "Reserve buffer cleared."}


@router.get("/history")
async def get_allocation_history(
    limit: int = 20,
    uid: str = Depends(get_current_uid),
    db=Depends(get_firestore),
):
    """Returns the last N allocation records."""
    docs = (
        db.collection("users").document(uid)
        .collection("allocations")
        .order_by("created_at", direction="DESCENDING")
        .limit(limit)
        .stream()
    )
    return [
        {
            "id": d.id,
            "total_income": d.to_dict().get("total_income"),
            "bills_allocated": d.to_dict().get("bills_allocated"),
            "savings_allocated": d.to_dict().get("savings_allocated"),
            "investments_allocated": d.to_dict().get("investments_allocated"),
            "status": d.to_dict().get("status"),
            "ai_message": d.to_dict().get("ai_message"),
            "reasoning": d.to_dict().get("reasoning", ""),
            "model_used": d.to_dict().get("model_used", ""),
            "created_at": d.to_dict().get("created_at"),
            "lock_until": d.to_dict().get("lockUntil"),
            "override_attempts": d.to_dict().get("overrideAttempts", 0),
        }
        for d in docs
    ]


# ── Allocation lock & friction routes ─────────────────────────────────────────

from datetime import timedelta, timezone as _tz
from pydantic import BaseModel as _BaseModel


class LockRequest(_BaseModel):
    days: int  # must be 7, 14, or 30


_FRICTION: dict[int, tuple[bool, str]] = {
    1: (True,  "Are you sure? You set this lock yourself to stay disciplined."),
    2: (False, "Second attempt. Your past self set this lock for a reason. No."),
    3: (False, "Third attempt. Dur is not helping you undo your own financial discipline."),
    4: (False, "Fourth attempt. Wait until the lock expires — you chose this."),
}
_REFUSED_MSG = (
    "Access refused. You have attempted to override your financial lock 5 or more times. "
    "Dur will not assist. Wait until the lock expires."
)


@router.post("/{alloc_id}/lock")
async def lock_allocation(
    alloc_id: str,
    payload: LockRequest,
    uid: str = Depends(get_current_uid),
    db=Depends(get_firestore),
):
    """Set a self-imposed lock on an allocation for 7, 14, or 30 days."""
    from google.cloud.firestore import SERVER_TIMESTAMP

    if payload.days not in (7, 14, 30):
        raise HTTPException(status_code=400, detail="days must be 7, 14, or 30")

    ref = (
        db.collection("users").document(uid)
        .collection("allocations").document(alloc_id)
    )
    if not ref.get().exists:
        raise HTTPException(status_code=404, detail="Allocation not found")

    lock_until = datetime.now(_tz.utc) + timedelta(days=payload.days)
    ref.update({
        "lockUntil": lock_until,
        "overrideAttempts": 0,
        "updatedAt": SERVER_TIMESTAMP,
    })
    print(f"  🔒 [lock] alloc_id={alloc_id} locked until {lock_until.strftime('%d %b %Y')}")
    return {
        "alloc_id": alloc_id,
        "lock_until": lock_until.isoformat(),
        "message": f"Allocation locked for {payload.days} days until {lock_until.strftime('%d %b %Y')}. You set this yourself.",
    }


@router.post("/{alloc_id}/unlock-request")
async def unlock_request(
    alloc_id: str,
    uid: str = Depends(get_current_uid),
    db=Depends(get_firestore),
):
    """Attempt to override an allocation lock. Returns friction message and allowed status."""
    from google.cloud.firestore import SERVER_TIMESTAMP

    ref = (
        db.collection("users").document(uid)
        .collection("allocations").document(alloc_id)
    )
    doc = ref.get()
    if not doc.exists:
        raise HTTPException(status_code=404, detail="Allocation not found")

    data = doc.to_dict()
    attempts = int(data.get("overrideAttempts", 0)) + 1
    ref.update({"overrideAttempts": attempts, "updatedAt": SERVER_TIMESTAMP})
    print(f"  🔓 [unlock-request] alloc_id={alloc_id} attempt #{attempts}")

    if attempts >= 5:
        return {"allowed": False, "override_attempts": attempts, "friction_message": _REFUSED_MSG}

    allowed, msg = _FRICTION.get(attempts, (False, "Override refused."))
    return {"allowed": allowed, "override_attempts": attempts, "friction_message": msg}