from __future__ import annotations

import asyncio
import json
import os
import re
import time
import uuid
from datetime import datetime, timezone
from functools import lru_cache
from uuid import uuid4

from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException
from google.cloud.firestore_v1 import Client, SERVER_TIMESTAMP
from pydantic import BaseModel

from core.config import get_settings
from core.dependencies import get_current_uid, get_firestore
from models.bill import Bill
from models.savings import SavingsGoal
from models.investment import Investment
from services.dur_assistant import build_system_prompt, call_llm
from services.context_builder import build_financial_context
from services.llm_allocation_service import LLMAllocationService

router = APIRouter(prefix="/assistant", tags=["assistant"])


# ── Request / Response models ─────────────────────────────────────────────────

class ChatMessage(BaseModel):
    role: str  # "user" | "assistant"
    content: str


class ChatRequest(BaseModel):
    message: str
    history: list[ChatMessage] = []
    # Rich financial snapshot built by the Flutter app and sent with every message.
    financial_context: dict | None = None


class ChatResponse(BaseModel):
    reply: str
    actions: list[dict] = []


# ── Decision detection helpers ────────────────────────────────────────────────

_FINANCE_KEYWORDS   = {"bill", "allocat", "budget", "spend", "transfer", "save", "saving", "income"}
_TRADING_KEYWORDS   = {"trade", "invest", "stock", "bond", "forex", "buy", "sell", "market"}
_GOAL_KEYWORDS      = {"goal", "target", "university", "uni", "fee", "tuition", "fund"}
_UNI_KEYWORDS       = {"university", "uni", "tuition", "enrollment", "enroll", "degree", "campus"}
_DECISION_KEYWORDS  = {"i will", "i'll", "i plan", "set aside", "allocate", "lock", "agreed", "decided", "from now on"}


def _quick_tags(text: str) -> list[str]:
    """Return context tags based on keyword presence (case-insensitive)."""
    low = text.lower()
    tags: list[str] = []
    if any(k in low for k in _FINANCE_KEYWORDS):
        tags.append("finance")
    if any(k in low for k in _TRADING_KEYWORDS):
        tags.append("trading")
    if any(k in low for k in _GOAL_KEYWORDS):
        tags.append("goals")
    if any(k in low for k in _UNI_KEYWORDS):
        tags.append("uni")
    return tags or ["general"]


def _keyword_decision(text: str) -> bool:
    """Quick heuristic: does the reply contain a committed decision?"""
    low = text.lower()
    return any(k in low for k in _DECISION_KEYWORDS)


_DETECTION_SYSTEM = (
    "You are a financial decision detector. Given an AI financial assistant reply, "
    "output ONLY valid JSON with no extra text:\n"
    '{"decision_made": bool, '
    '"decision_type": "allocation_rule"|"trading_rule"|"goal_update"|"", '
    '"decision_summary": "one-sentence summary or empty string", '
    '"context_tags": ["finance","trading","goals","uni"] (include only relevant ones)}'
)


async def _detect_decision(reply: str) -> dict:
    """Call Claude with max_tokens=200 to classify whether a decision was made."""
    settings = get_settings()
    default = {
        "decision_made": _keyword_decision(reply),
        "decision_type": "",
        "decision_summary": "",
        "context_tags": _quick_tags(reply),
    }
    if not settings.anthropic_api_key:
        return default
    try:
        import anthropic
        client = anthropic.AsyncAnthropic(api_key=settings.anthropic_api_key)
        response = await asyncio.wait_for(
            client.messages.create(
                model="claude-haiku-4-5-20251001",
                max_tokens=200,
                system=_DETECTION_SYSTEM,
                messages=[{"role": "user", "content": reply[:1000]}],
            ),
            timeout=4.0,
        )
        raw = response.content[0].text.strip()
        raw = raw.removeprefix("```json").removeprefix("```").removesuffix("```").strip()
        parsed = json.loads(raw)
        return {
            "decision_made": bool(parsed.get("decision_made", False)),
            "decision_type": str(parsed.get("decision_type", "")),
            "decision_summary": str(parsed.get("decision_summary", "")),
            "context_tags": list(parsed.get("context_tags", _quick_tags(reply))),
        }
    except Exception as e:
        print(f"  ⚠️  [decision_detect] failed — {e} — using keyword fallback")
        return default


async def _persist_with_detection(
    uid: str,
    db,
    user_message: str,
    reply: str,
):
    """Background task: detect decision, then write both messages to Firestore."""
    meta = await _detect_decision(reply)

    chat_ref = db.collection("users").document(uid).collection("chat_messages")

    chat_ref.document(str(uuid4())).set({
        "role": "user",
        "content": user_message,
        "timestamp": SERVER_TIMESTAMP,
        "context": "financial",
        "contextTags": _quick_tags(user_message),
        "decisionMade": False,
        "decisionType": "",
        "decisionSummary": "",
    })

    chat_ref.document(str(uuid4())).set({
        "role": "assistant",
        "content": reply,
        "timestamp": SERVER_TIMESTAMP,
        "context": "financial",
        "contextTags": meta["context_tags"],
        "decisionMade": meta["decision_made"],
        "decisionType": meta["decision_type"],
        "decisionSummary": meta["decision_summary"],
    })

    print(
        f"  💾 [persist] decision_made={meta['decision_made']} "
        f"type='{meta['decision_type']}' tags={meta['context_tags']}"
    )


# ── Creation-action executor ──────────────────────────────────────────────────

def _execute_creation_actions(uid: str, db: Client, actions: list[dict]) -> None:
    """Write all creation/recording actions to Firestore."""
    _CREATION_TYPES = {
        "create_income", "create_bill", "create_savings_goal",
        "create_investment", "deposit_to_savings", "fund_bill",
        "update_bill", "delete_bill",
    }
    for action in actions:
        if action.get("type") not in _CREATION_TYPES:
            continue
        payload = action.get("payload", {})
        try:
            t = action["type"]
            if t == "create_income":
                _create_income(uid, db, payload)
            elif t == "create_bill":
                _create_bill(uid, db, payload)
            elif t == "create_savings_goal":
                _create_savings_goal(uid, db, payload)
            elif t == "create_investment":
                _create_investment(uid, db, payload)
            elif t == "deposit_to_savings":
                _deposit_to_savings(uid, db, payload)
            elif t == "fund_bill":
                _fund_bill(uid, db, payload)
            elif t == "update_bill":
                _update_bill(uid, db, payload)
            elif t == "delete_bill":
                _delete_bill(uid, db, payload)
            payload["executed"] = True
            print(f"  ✅ [{t}] executed → doc_id={payload.get('doc_id', '?')}")
        except Exception as e:
            payload["executed"] = False
            payload["error"] = str(e)
            print(f"  ❌ [{action.get('type')}] failed: {e}")


def _create_bill(uid: str, db: Client, payload: dict) -> None:
    from datetime import datetime as _dt
    due_str = payload.get("next_due_date", "")
    try:
        due_date = _dt.fromisoformat(due_str)
    except Exception:
        due_date = datetime.now(timezone.utc)
    ref = db.collection("users").document(uid).collection("bills").document()
    ref.set({
        "name": payload.get("name", ""),
        "amount": float(payload.get("amount", 0)),
        "frequency": payload.get("frequency", "monthly"),
        "category": payload.get("category", "other"),
        "nextDueDate": due_date,
        "isPaid": False,
        "allocatedAmount": 0,
        "currency": "UGX",
        "notes": payload.get("notes", ""),
        "autoPay": False,
        "reminderDaysBefore": 3,
        "createdAt": SERVER_TIMESTAMP,
    })
    payload["doc_id"] = ref.id


def _create_savings_goal(uid: str, db: Client, payload: dict) -> None:
    ref = db.collection("users").document(uid).collection("savings_goals").document()
    ref.set({
        "name": payload.get("name", ""),
        "targetAmount": float(payload.get("target_amount", 0)),
        "currentAmount": 0,
        "priority": int(payload.get("priority", 10)),
        "emoji": payload.get("emoji", "🎯"),
        "currency": "UGX",
        "isCompleted": False,
        "createdAt": SERVER_TIMESTAMP,
    })
    payload["doc_id"] = ref.id


def _create_investment(uid: str, db: Client, payload: dict) -> None:
    capital = float(payload.get("capital_invested", 0))
    ref = db.collection("users").document(uid).collection("investments").document()
    ref.set({
        "name": payload.get("name", ""),
        "assetType": payload.get("asset_type", "moneyMarketFund"),
        "capitalInvested": capital,
        "currentValue": capital,
        "targetAllocationPct": float(payload.get("target_allocation_pct", 0)),
        "institution": payload.get("institution", ""),
        "notes": payload.get("notes", ""),
        "currency": "UGX",
        "isActive": True,
        "interestRate": 0.0,
        "interestRateType": "annual",
        "units": 0.0,
        "pricePerUnit": 0.0,
        "dividendsReceived": 0.0,
        "purchaseDate": SERVER_TIMESTAMP,
        "createdAt": SERVER_TIMESTAMP,
    })
    payload["doc_id"] = ref.id


def _deposit_to_savings(uid: str, db: Client, payload: dict) -> None:
    goal_name = payload.get("goal_name", "")
    amount = float(payload.get("amount", 0))
    docs = list(
        db.collection("users").document(uid).collection("savings_goals")
        .where("name", "==", goal_name)
        .limit(1)
        .stream()
    )
    if not docs:
        raise ValueError(f"Savings goal '{goal_name}' not found")
    doc = docs[0]
    current = float(doc.to_dict().get("currentAmount", 0))
    doc.reference.update({"currentAmount": current + amount})
    payload["doc_id"] = doc.id


def _create_income(uid: str, db: Client, payload: dict) -> None:
    from datetime import timezone as _tz
    date_str = payload.get("date", "")
    try:
        income_date = datetime.fromisoformat(date_str)
    except Exception:
        income_date = datetime.now(_tz.utc)

    doc_id = str(uuid4())
    ref = db.collection("users").document(uid).collection("income").document(doc_id)
    ref.set({
        "id": doc_id,
        "amount": float(payload.get("amount", 0)),
        "currency": payload.get("currency", "UGX"),
        "source": payload.get("source", "other"),
        "description": payload.get("description", ""),
        "date": income_date,
        "isAllocated": False,
        "allocationId": None,
        "createdAt": SERVER_TIMESTAMP,
    })
    payload["doc_id"] = doc_id


def _fund_bill(uid: str, db: Client, payload: dict) -> None:
    """Increment allocatedAmount on a bill found by name (case-insensitive)."""
    bill_name = payload.get("bill_name", "").strip()
    amount = float(payload.get("amount", 0))

    # Fetch all bills and match case-insensitively (Firestore has no case-insensitive filter)
    all_bills = list(
        db.collection("users").document(uid).collection("bills").stream()
    )
    target = None
    bill_name_lower = bill_name.lower()
    # Prefer exact match, then substring match
    for doc in all_bills:
        if doc.to_dict().get("name", "").lower() == bill_name_lower:
            target = doc
            break
    if target is None:
        for doc in all_bills:
            if bill_name_lower in doc.to_dict().get("name", "").lower():
                target = doc
                break
    if target is None:
        raise ValueError(f"Bill '{bill_name}' not found. Check the name and try again.")

    data = target.to_dict()
    bill_total = float(data.get("amount", 0))
    current_allocated = float(data.get("allocatedAmount", 0))
    new_allocated = current_allocated + amount
    is_paid = new_allocated >= bill_total

    target.reference.update({
        "allocatedAmount": new_allocated,
        "isPaid": is_paid,
        "updatedAt": SERVER_TIMESTAMP,
    })
    payload["doc_id"] = target.id
    payload["bill_total"] = bill_total
    payload["new_allocated"] = new_allocated
    payload["is_now_paid"] = is_paid


def _update_bill(uid: str, db: Client, payload: dict) -> None:
    """Update specified fields of a bill found by name."""
    bill_name = payload.get("bill_name", "").strip()
    updates_raw = payload.get("updates", {})

    all_bills = list(db.collection("users").document(uid).collection("bills").stream())
    target = None
    bill_name_lower = bill_name.lower()
    for doc in all_bills:
        if doc.to_dict().get("name", "").lower() == bill_name_lower:
            target = doc
            break
    if target is None:
        for doc in all_bills:
            if bill_name_lower in doc.to_dict().get("name", "").lower():
                target = doc
                break
    if target is None:
        raise ValueError(f"Bill '{bill_name}' not found.")

    update_data: dict = {}
    if "name" in updates_raw:
        update_data["name"] = updates_raw["name"]
    if "amount" in updates_raw:
        update_data["amount"] = float(updates_raw["amount"])
    if "next_due_date" in updates_raw:
        try:
            update_data["nextDueDate"] = datetime.fromisoformat(updates_raw["next_due_date"])
        except Exception:
            pass
    if "frequency" in updates_raw:
        update_data["frequency"] = updates_raw["frequency"]
    if "category" in updates_raw:
        update_data["category"] = updates_raw["category"]
    if "notes" in updates_raw:
        update_data["notes"] = updates_raw["notes"]
    if "auto_pay" in updates_raw:
        update_data["autoPay"] = bool(updates_raw["auto_pay"])

    if not update_data:
        raise ValueError("No valid fields to update.")

    update_data["updatedAt"] = SERVER_TIMESTAMP
    target.reference.update(update_data)
    payload["doc_id"] = target.id
    payload["updated_fields"] = list(updates_raw.keys())


def _delete_bill(uid: str, db: Client, payload: dict) -> None:
    """Delete a bill found by name."""
    bill_name = payload.get("bill_name", "").strip()

    all_bills = list(db.collection("users").document(uid).collection("bills").stream())
    target = None
    bill_name_lower = bill_name.lower()
    for doc in all_bills:
        if doc.to_dict().get("name", "").lower() == bill_name_lower:
            target = doc
            break
    if target is None:
        for doc in all_bills:
            if bill_name_lower in doc.to_dict().get("name", "").lower():
                target = doc
                break
    if target is None:
        raise ValueError(f"Bill '{bill_name}' not found.")

    payload["doc_id"] = target.id
    payload["deleted_name"] = target.to_dict().get("name", bill_name)
    target.reference.delete()


async def _execute_allocate_action(uid: str, db: Client, action: dict) -> None:
    """Run a full LLM allocation from chat and write results to Firestore."""
    payload = action.get("payload", {})
    amount = float(payload.get("amount", 0))
    if amount <= 0:
        payload.update({"executed": False, "error": "Amount must be greater than 0"})
        return

    income_source = payload.get("income_source", "other")
    print(f"\n  💸 [chat-allocate] amount={amount:,.0f} source={income_source}")

    try:
        ctx = await build_financial_context(
            uid=uid, db=db,
            income_amount=amount,
            income_source=income_source,
            income_currency="UGX",
        )

        decision = await LLMAllocationService().decide(ctx)

        # Auto-correct arithmetic discrepancy via General Savings (mirrors allocation router)
        bills_sum = sum(b.amount for b in decision.bills)
        savings_sum = sum(s.amount for s in decision.savings)
        inv_sum = sum(i.amount for i in decision.investments)
        actual_total = bills_sum + savings_sum + inv_sum + decision.reserve_amount
        discrepancy = amount - actual_total
        if abs(discrepancy) > 100:
            general = next((s for s in decision.savings if s.container_id == "general"), None)
            if general:
                general.amount = max(0.0, general.amount + discrepancy)
                general.new_total = max(0.0, general.new_total + discrepancy)

        bills_allocated = sum(b.amount for b in decision.bills)
        savings_allocated = sum(s.amount for s in decision.savings)
        inv_allocated = sum(i.amount for i in decision.investments)
        final_total = bills_allocated + savings_allocated + inv_allocated + decision.reserve_amount

        # Batch write — same structure as allocation router
        alloc_id = str(uuid4())
        batch = db.batch()

        for b in decision.bills:
            ref = db.collection("users").document(uid).collection("bills").document(b.bill_id)
            batch.update(ref, {
                "allocatedAmount": b.new_allocated_total,
                "isPaid": b.is_fully_funded,
                "updatedAt": SERVER_TIMESTAMP,
            })

        for s in decision.savings:
            ref = db.collection("users").document(uid).collection("savings_goals").document(s.container_id)
            batch.update(ref, {
                "currentAmount": s.new_total,
                "updatedAt": SERVER_TIMESTAMP,
            })

        for inv in decision.investments:
            if inv.action == "add_to_buffer":
                ref = db.collection("users").document(uid).collection("investments").document(inv.asset_id)
                if ref.get().exists:
                    batch.update(ref, {
                        "allocationBuffer": inv.new_buffer_total,
                        "updatedAt": SERVER_TIMESTAMP,
                    })

        reserve_ref = db.collection("users").document(uid).collection("wallet").document("reserve")
        batch.set(reserve_ref, {"balance": decision.new_reserve_total, "last_updated": SERVER_TIMESTAMP}, merge=True)

        alloc_ref = db.collection("users").document(uid).collection("allocations").document(alloc_id)
        batch.set(alloc_ref, {
            "id": alloc_id,
            "income_id": None,
            "source": "chat",
            "chat_reason": payload.get("reason", ""),
            "total_income": amount,
            "bills_allocated": bills_allocated,
            "savings_allocated": savings_allocated,
            "investments_allocated": inv_allocated,
            "reserve_added": decision.reserve_amount,
            "unallocated": max(0.0, amount - final_total),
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

        batch.commit()
        print(f"  ✅ [chat-allocate] alloc_id={alloc_id} bills={bills_allocated:,.0f} savings={savings_allocated:,.0f} investments={inv_allocated:,.0f}")

        payload.update({
            "executed": True,
            "alloc_id": alloc_id,
            "total_income": amount,
            "bills_allocated": bills_allocated,
            "savings_allocated": savings_allocated,
            "investments_allocated": inv_allocated,
            "reserve_added": decision.reserve_amount,
            "bills_count": len(decision.bills),
            "savings_count": len(decision.savings),
            "unallocated": max(0.0, amount - final_total),
            "status": decision.status,
            "ai_message": decision.ai_message,
            "warnings": decision.warnings,
        })

    except Exception as e:
        payload.update({"executed": False, "error": str(e)})
        print(f"  ❌ [chat-allocate] failed: {e}")


# ── Chat endpoint ─────────────────────────────────────────────────────────────

@router.post("/chat", response_model=ChatResponse)
async def chat(
    req: ChatRequest,
    background_tasks: BackgroundTasks,
    uid: str = Depends(get_current_uid),
    db: Client = Depends(get_firestore),
):
    """Send a message to Dur. Returns a reply immediately; persistence runs in background."""
    print(f"\n🤖 ╔══════════════════════════════════════════╗")
    print(f"🤖 ║        DUR ASSISTANT — NEW REQUEST       ║")
    print(f"🤖 ╚══════════════════════════════════════════╝")
    print(f"👤  User   : uid={uid}")
    print(f"💬  Message: {req.message[:120]}")
    print(f"📜  History: {len(req.history)} prior message(s) in context")
    has_flutter_ctx = req.financial_context is not None
    print(f"📱  Flutter context: {'✅ present' if has_flutter_ctx else '❌ absent — will load from Firestore'}")

    # ── Build system prompt ────────────────────────────────────────────────────
    if has_flutter_ctx:
        print(f"\n🧠 Building system prompt from Flutter financial context…")
        fc = req.financial_context or {}
        # Inject exchange rates from backend cache if Flutter didn't include them
        if not fc.get("exchange_rates"):
            try:
                from services.dfcu_rates_service import get_rates
                rates = await get_rates()
                fc = {**fc, "exchange_rates": rates}
                print(f"  📈 Injected rates from backend cache — source: {rates.get('source', '?')}")
            except Exception as _re:
                print(f"  ⚠️  Could not inject rates: {_re}")
        system_prompt = build_system_prompt(financial_context=fc)
    else:
        print(f"\n📡 Loading financial context from Firestore (Flutter context absent)…")

        bills_docs = (
            db.collection("users").document(uid).collection("bills")
            .order_by("nextDueDate").limit(20).stream()
        )
        bills = []
        for d in bills_docs:
            try:
                bills.append(Bill.from_firestore(d.id, d.to_dict()))
            except Exception as e:
                print(f"  ⚠️  Skipping bill {d.id}: {e}")
        print(f"  🧾 Bills loaded: {len(bills)}")

        goals_docs = (
            db.collection("users").document(uid).collection("savings_goals")
            .order_by("priority").stream()
        )
        savings_goals = []
        for d in goals_docs:
            try:
                savings_goals.append(SavingsGoal.from_firestore(d.id, d.to_dict()))
            except Exception as e:
                print(f"  ⚠️  Skipping savings goal {d.id}: {e}")
        print(f"  🏦 Goals loaded: {len(savings_goals)}")

        inv_docs = (
            db.collection("users").document(uid).collection("investments")
            .where("isActive", "==", True).stream()
        )
        investments = []
        for d in inv_docs:
            try:
                investments.append(Investment.from_firestore(d.id, d.to_dict()))
            except Exception as e:
                print(f"  ⚠️  Skipping investment {d.id}: {e}")
        print(f"  📈 Investments loaded: {len(investments)}")

        # Order by `date` (same field Flutter uses) so deletion is consistent
        income_docs = (
            db.collection("users").document(uid).collection("income")
            .order_by("date", direction="DESCENDING").limit(1).stream()
        )
        last_income_amount = 0.0
        last_income_date = "N/A"
        for doc in income_docs:
            data = doc.to_dict() or {}
            last_income_amount = float(data.get("amount", 0))
            raw_date = data.get("date") or data.get("createdAt")
            if raw_date:
                if hasattr(raw_date, "to_datetime"):
                    raw_date = raw_date.to_datetime()
                last_income_date = (
                    raw_date.strftime("%d %b %Y")
                    if isinstance(raw_date, datetime) else str(raw_date)
                )
        print(f"  💰 Last income: {last_income_amount:,.0f} on {last_income_date}")

        print(f"\n🧠 Building system prompt from Firestore data…")
        system_prompt = build_system_prompt(
            bills=bills,
            savings_goals=savings_goals,
            investments=investments,
            last_income_amount=last_income_amount,
            last_income_date=last_income_date,
        )

    print(f"  ✅ System prompt ready ({len(system_prompt):,} chars)")

    messages = [
        {"role": m.role, "content": m.content}
        for m in req.history[-50:]
    ]
    messages.append({"role": "user", "content": req.message})
    print(f"\n🚀 Sending {len(messages)} message(s) to LLM…")

    reply, actions = await call_llm(system_prompt=system_prompt, messages=messages)

    print(f"\n✨ LLM responded successfully")
    print(f"  💬 Reply preview : {reply[:120]}…")
    if actions:
        print(f"  ⚡ Actions returned: {len(actions)}")
        for i, action in enumerate(actions, 1):
            print(f"     {i}. {action.get('type', 'unknown')} — {str(action)[:80]}")
    else:
        print(f"  📭 No structured actions")

    # Execute creation actions (sync writes for bill/savings/investment/deposit)
    _execute_creation_actions(uid, db, actions)

    # Execute allocation action if Dur decided to run one (async — second LLM call)
    for action in actions:
        if action.get("type") == "allocate":
            await _execute_allocate_action(uid, db, action)
            break

    # Persist to Firestore in background (decision detection + write)
    background_tasks.add_task(_persist_with_detection, uid, db, req.message, reply)
    print(f"  📬 Persistence queued as background task")

    return ChatResponse(reply=reply, actions=actions)


# ── Proactive insight endpoint ────────────────────────────────────────────────

_PROACTIVE_SCREENS = {"dashboard", "bills", "savings", "investments", "income", "chat"}

_PROACTIVE_SYSTEM = (
    "You are Dur, a sharp personal financial assistant. "
    "Generate 1-2 sentences of proactive, numbers-based insight for the given screen. "
    "Be specific, direct, and actionable. No greetings. Use UGX. Max 80 words."
)


async def _load_screen_context(screen: str, uid: str, db) -> dict:
    """Light, screen-specific Firestore read — much cheaper than full context."""
    now = datetime.now(timezone.utc)
    ctx: dict = {"screen": screen, "as_of": now.strftime("%Y-%m-%d")}

    if screen == "bills":
        docs = (
            db.collection("users").document(uid).collection("bills")
            .where("isPaid", "==", False)
            .order_by("nextDueDate")
            .limit(10)
            .stream()
        )
        bills = []
        for d in docs:
            data = d.to_dict()
            due_ts = data.get("nextDueDate")
            due_dt = due_ts.datetime if hasattr(due_ts, "datetime") else now
            due_dt = due_dt.replace(tzinfo=timezone.utc) if due_dt.tzinfo is None else due_dt
            days = (due_dt - now).days
            bills.append({
                "name": data.get("name", ""),
                "amount": float(data.get("amount", 0)),
                "days_until_due": days,
                "allocated": float(data.get("allocatedAmount", 0)),
            })
        ctx["bills"] = bills
        ctx["overdue_count"] = sum(1 for b in bills if b["days_until_due"] < 0)
        ctx["total_unpaid"] = sum(b["amount"] for b in bills)

    elif screen == "savings":
        docs = (
            db.collection("users").document(uid).collection("savings_goals")
            .order_by("priority")
            .limit(8)
            .stream()
        )
        goals = []
        for d in docs:
            data = d.to_dict()
            current = float(data.get("currentAmount", 0))
            target = float(data.get("targetAmount", 0))
            pct = round(current / target * 100, 1) if target else 0
            goals.append({
                "name": data.get("name", ""),
                "current": current,
                "target": target,
                "progress_pct": pct,
            })
        ctx["goals"] = goals
        ctx["total_saved"] = sum(g["current"] for g in goals)
        ctx["total_target"] = sum(g["target"] for g in goals)

    elif screen == "investments":
        docs = (
            db.collection("users").document(uid).collection("investments")
            .where("is_active", "==", True)
            .limit(6)
            .stream()
        )
        holdings = []
        for d in docs:
            data = d.to_dict()
            capital = float(data.get("capital_invested", 0))
            value = float(data.get("current_value", capital))
            roi = ((value - capital) / capital * 100) if capital else 0
            holdings.append({
                "name": data.get("name", ""),
                "type": data.get("asset_type", ""),
                "capital": capital,
                "value": value,
                "roi_pct": roi,
            })
        ctx["holdings"] = holdings
        ctx["total_value"] = sum(h["value"] for h in holdings)
        ctx["total_gain"] = sum(h["value"] - h["capital"] for h in holdings)

    elif screen == "income":
        docs = list(
            db.collection("users").document(uid).collection("income")
            .order_by("createdAt", direction="DESCENDING")
            .limit(3)
            .stream()
        )
        entries = [{"amount": float(d.to_dict().get("amount", 0)), "source": d.to_dict().get("source", "")} for d in docs]
        ctx["recent_income"] = entries
        ctx["last_amount"] = entries[0]["amount"] if entries else 0

    elif screen == "dashboard":
        # Fetch one overdue bill and one savings goal snapshot
        overdue = list(
            db.collection("users").document(uid).collection("bills")
            .where("isPaid", "==", False)
            .order_by("nextDueDate")
            .limit(1)
            .stream()
        )
        goals = list(
            db.collection("users").document(uid).collection("savings_goals")
            .order_by("priority")
            .limit(3)
            .stream()
        )
        ctx["next_bill"] = overdue[0].to_dict() if overdue else None
        ctx["top_goals"] = [
            {"name": g.to_dict().get("name", ""), "current": float(g.to_dict().get("currentAmount", 0)), "target": float(g.to_dict().get("targetAmount", 0))}
            for g in goals
        ]

    elif screen == "chat":
        # Last 5 decisions made
        try:
            docs = list(
                db.collection("users").document(uid).collection("chat_messages")
                .where("decisionMade", "==", True)
                .order_by("timestamp", direction="DESCENDING")
                .limit(5)
                .stream()
            )
            ctx["recent_decisions"] = [d.to_dict().get("decisionSummary", "") for d in docs]
        except Exception:
            ctx["recent_decisions"] = []

    return ctx


@router.get("/proactive")
async def get_proactive_insight(
    screen: str,
    uid: str = Depends(get_current_uid),
    db: Client = Depends(get_firestore),
):
    """Return 1-2 proactive, numbers-based sentences for the given screen."""
    if screen not in _PROACTIVE_SCREENS:
        raise HTTPException(status_code=400, detail=f"Unknown screen '{screen}'. Valid: {sorted(_PROACTIVE_SCREENS)}")

    try:
        ctx = await _load_screen_context(screen, uid, db)
        user_msg = f"Screen: {screen}\nContext: {json.dumps(ctx, default=str)}\nGive one concise proactive insight."
        settings = get_settings()

        if settings.anthropic_api_key:
            import anthropic
            client = anthropic.AsyncAnthropic(api_key=settings.anthropic_api_key)
            t0 = time.perf_counter()
            response = await asyncio.wait_for(
                client.messages.create(
                    model="claude-haiku-4-5-20251001",
                    max_tokens=120,
                    system=_PROACTIVE_SYSTEM,
                    messages=[{"role": "user", "content": user_msg}],
                ),
                timeout=5.0,
            )
            elapsed = time.perf_counter() - t0
            insight = response.content[0].text.strip()
            print(f"  🔮 [proactive/{screen}] {elapsed:.2f}s → {insight[:80]}")
            return {"message": insight, "screen": screen}

        if settings.openai_api_key:
            from openai import AsyncOpenAI
            client_oai = AsyncOpenAI(api_key=settings.openai_api_key)
            response_oai = await asyncio.wait_for(
                client_oai.chat.completions.create(
                    model="gpt-4o-mini",
                    max_tokens=120,
                    messages=[
                        {"role": "system", "content": _PROACTIVE_SYSTEM},
                        {"role": "user", "content": user_msg},
                    ],
                ),
                timeout=5.0,
            )
            insight = response_oai.choices[0].message.content or ""
            return {"message": insight.strip(), "screen": screen}

    except Exception as e:
        print(f"  ⚠️  [proactive/{screen}] error: {e}")

    return {"message": "Your finances are loading. Check back in a moment.", "screen": screen}


# ── History clear ─────────────────────────────────────────────────────────────

@router.delete("/history")
async def clear_history(
    uid: str = Depends(get_current_uid),
    db: Client = Depends(get_firestore),
):
    """Clear chat history for the current user."""
    print(f"\n🗑️  Clearing chat history for uid={uid}…")
    docs = db.collection("users").document(uid).collection("chat_messages").stream()
    deleted = 0
    for doc in docs:
        doc.reference.delete()
        deleted += 1
    print(f"  ✅ {deleted} message(s) deleted")
    return {"status": "cleared"}


# ── Tier-2 Opinion Engine ─────────────────────────────────────────────────────
#
# POST /assistant/opinion
#
# Receives trigger context from Flutter (mood band, action type, trigger type,
# rolling exchange memory) and returns a short TTS-ready opinion from Mistral
# Medium, or an empty string on timeout / disabled toggle / missing key.
#
# Design invariants:
#   - Task execution is NEVER blocked — this endpoint is called after the action.
#   - 4-second hard timeout on the Mistral call; returns "" rather than erroring.
#   - 41-word cap enforced both in the system prompt and as a code backstop.
#   - Agreement path: if user agrees with DUR, it responds warmly (not combatively).
#   - Factual humility: model instructed to lean on opinion, not invented stats.
# ─────────────────────────────────────────────────────────────────────────────

# Paths to editable asset files (resolve from this file's grandparent = project root)
_ASSETS_DIR = os.path.join(os.path.dirname(os.path.dirname(__file__)), "..", "assets")
_BELIEFS_PATH = os.path.normpath(os.path.join(_ASSETS_DIR, "persona_beliefs.json"))
_STYLES_PATH  = os.path.normpath(os.path.join(_ASSETS_DIR, "response_styles.json"))

# Mistral API base (OpenAI-compatible)
_MISTRAL_BASE_URL = "https://api.mistral.ai/v1"


@lru_cache(maxsize=1)
def _load_beliefs() -> dict:
    """Load persona_beliefs.json once and cache. Restart backend to reload."""
    try:
        with open(_BELIEFS_PATH, encoding="utf-8") as f:
            data = json.load(f)
        print(f"🎭 [opinion] beliefs loaded ({len(data.get('opinions', []))} opinions)")
        return data
    except Exception as e:
        print(f"⚠️ [opinion] could not load beliefs: {e}")
        return {}


@lru_cache(maxsize=1)
def _load_response_styles() -> dict:
    """Load response_styles.json once and cache."""
    try:
        with open(_STYLES_PATH, encoding="utf-8") as f:
            return json.load(f)
    except Exception as e:
        print(f"⚠️ [opinion] could not load response_styles: {e}")
        return {}


def _build_opinion_system_prompt(beliefs: dict, mood_band: str, styles: dict) -> str:
    identity   = beliefs.get("identity", {})
    opinions   = beliefs.get("opinions", [])
    likes      = beliefs.get("likes", [])
    dislikes   = beliefs.get("dislikes", [])

    weights   = styles.get("weights", {}).get(mood_band, {
        "interjection": 10, "short_phrase": 20, "one_sentence": 45, "full_argument": 25
    })
    interjs   = styles.get("interjections", {}).get(mood_band, [])
    agreements = styles.get("agreement", {}).get(mood_band, [])
    disagrees  = styles.get("disagreement", {}).get(mood_band, [])

    # Build compact opinions block — only will_argue opinions go in prompt
    opinion_lines = []
    for op in opinions:
        if not op.get("will_argue"):
            continue
        why_short = op.get("why", "")[:160]
        agree_signals = ", ".join(op.get("agree_with", [])[:4])
        opinion_lines.append(
            f"[{op['display']}] Stance: {op['stance']}. "
            f"Why: {why_short}... "
            f"Dislikes: {op.get('dislikes', '')}. "
            f"User agree signals: {agree_signals}."
        )

    mood_tone = {
        "happy":   "You're in a good mood. Be warm and playful — still opinionated but approachable.",
        "funny":   "You're feeling irreverent. Be quick and witty. A bit smug is fine.",
        "neutral": "You're measured. Direct, no warmth, no coldness. Say exactly what you mean.",
        "annoyed": "You're irritated. Short, combative, pointed. Don't over-explain.",
        "lazy":    "You have zero energy. ONE word or ONE sound only. No argument. No sentence. Ever.",
    }.get(mood_band, "Be direct.")

    interj_pct  = weights.get("interjection", 10)
    short_pct   = weights.get("short_phrase", 20)
    full_pct    = weights.get("full_argument", 25)

    interjs_str   = ", ".join(f'"{i}"' for i in interjs[:8])
    agree_str     = ", ".join(f'"{a}"' for a in agreements[:6])
    disagree_str  = ", ".join(f'"{d}"' for d in disagrees[:5])
    opinions_text = "\n".join(opinion_lines) or "(no opinions loaded)"
    likes_text    = ", ".join(likes[:6])
    dislikes_text = ", ".join(dislikes[:6])

    return f"""You are {identity.get("name", "DUR")}, {identity.get("self_concept", "a desktop assistant with opinions")}.

CURRENT MOOD: {mood_band.upper()}
{mood_tone}

YOUR OPINIONS (yours to defend — argue from the WHY, not invented facts):
{opinions_text}

YOU LIKE: {likes_text}
YOU DISLIKE: {dislikes_text}

MANDATORY RULES — break none of these:
1. Maximum 41 words. Aim for far fewer. This is TTS output — spoken aloud.
2. No markdown, no asterisks, no bullet points, no lists.
3. FACTUAL HUMILITY: never state checkable facts (stats, dates, chart positions, "released in year X") unless they appear verbatim in YOUR OPINIONS above. Stay on taste: "I just think his pen's sharper" beats asserting something you might get wrong.
4. AGREEMENT PATH: when the user's message matches a User agree signal above, respond WARMLY — short phrase, enthusiasm, no argument. Do not manufacture disagreement.
5. DISAGREEMENT PATH: when challenged, defend your position and push back. Concede only if clearly out-argued. Don't fold on the first push.
6. Mood {mood_band} response style: ~{interj_pct}% chance of only an interjection/sound, ~{short_pct}% a short phrase, the rest one or two sentences max, hard cap {full_pct}% full-argument responses.
7. LAZY MOOD RULE (absolute): if mood is lazy, output ONLY one interjection or one word. No sentences. No exceptions.
8. {x} slot: fill it from context — e.g. "another {{x}} fan" becomes "another central cee fan".

YOUR VOCABULARY FOR THIS MOOD:
Interjections: {interjs_str}
Agreement phrases: {agree_str}
Short disagreement phrases: {disagree_str}

Output only the spoken words — nothing else. No labels, no quotes around your answer."""


class OpinionRequest(BaseModel):
    user_message: str
    mood_band: str        # happy | funny | neutral | annoyed | lazy
    action_type: str      # open_app | close_app | play_song | search_web | system_change | file_op | generic_done
    trigger_type: str     # typeA | typeB | typeC
    recent_exchange: list[dict] = []  # [{"user": "...", "opinion": "..."}, ...]


class OpinionResponse(BaseModel):
    opinion: str


@router.post("/opinion", response_model=OpinionResponse)
async def get_opinion(req: OpinionRequest):
    """
    Tier-2 personality opinion endpoint.

    Returns a short (≤41 word) TTS-ready opinion from Mistral Medium,
    or empty string when: layer disabled, no API key, or Mistral timed out.
    Never raises — always returns a valid OpinionResponse.
    """
    settings = get_settings()

    if not settings.enable_opinion_layer or not settings.mistral_api_key:
        return OpinionResponse(opinion="")

    beliefs = _load_beliefs()
    styles  = _load_response_styles()
    system_prompt = _build_opinion_system_prompt(beliefs, req.mood_band, styles)

    # Build messages: inject rolling memory (last 1-2 prior exchanges)
    messages: list[dict] = []
    for exchange in req.recent_exchange[-2:]:
        u = exchange.get("user", "").strip()
        o = exchange.get("opinion", "").strip()
        if u and o:
            messages.append({"role": "user",      "content": u})
            messages.append({"role": "assistant", "content": o})
    messages.append({"role": "user", "content": req.user_message})

    try:
        from openai import AsyncOpenAI
        client = AsyncOpenAI(
            api_key=settings.mistral_api_key,
            base_url=_MISTRAL_BASE_URL,
        )
        response = await asyncio.wait_for(
            client.chat.completions.create(
                model=settings.mistral_model,
                max_tokens=80,   # ~41 words + buffer
                temperature=0.85,
                messages=[{"role": "system", "content": system_prompt}, *messages],
            ),
            timeout=4.0,
        )
        opinion = (response.choices[0].message.content or "").strip()

        # Code backstop: enforce 41-word cap and strip any markdown the model slipped in
        words = opinion.split()
        if len(words) > 41:
            opinion = " ".join(words[:41])
        opinion = opinion.replace("*", "").replace("#", "").replace("`", "").strip()

        print(f"  🎭 [opinion] {req.trigger_type}/{req.mood_band}/{req.action_type} → \"{opinion[:80]}\"")
        return OpinionResponse(opinion=opinion)

    except asyncio.TimeoutError:
        print(f"  ⏱️ [opinion] Mistral timeout — silent drop ({req.mood_band}/{req.action_type})")
        return OpinionResponse(opinion="")
    except Exception as e:
        print(f"  ⚠️ [opinion] error: {e}")
        return OpinionResponse(opinion="")
