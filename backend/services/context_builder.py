"""
OpenDur — Financial Context Builder.
Reads all relevant Firestore data for a user and assembles the FinancialContext
that gets sent to the LLM, plus builds the formatted user prompt.
"""
from __future__ import annotations

from dataclasses import dataclass, field
from datetime import datetime, timezone, timedelta


# ── Dataclasses ───────────────────────────────────────────────────────────────

@dataclass
class BillContext:
    id: str
    name: str
    amount: float
    allocated_amount: float
    remaining: float
    next_due_date: str          # "YYYY-MM-DD"
    days_until_due: int
    frequency: str
    category: str
    times_late_last_year: int
    is_critical: bool


@dataclass
class SavingsContext:
    id: str
    name: str
    current_amount: float
    target_amount: float        # 0 = no target
    priority: int
    is_system: bool
    deadline: str | None        # "YYYY-MM-DD" or None
    days_to_deadline: int | None


@dataclass
class InvestmentContext:
    id: str
    name: str
    asset_type: str
    asset_group: str            # "lock_until_maturity" | "toppable" | "ongoing_cashflow"
    capital_invested: float
    current_value: float
    roi_pct: float
    allocation_buffer: float
    target_allocation_pct: float
    maturity_date: str | None
    days_until_maturity: int | None
    last_top_up_date: str | None
    notes: str


@dataclass
class AllocationRulesContext:
    savings_pct_preference: float
    investment_pct_preference: float
    reserve_buffer_enabled: bool
    risk_tolerance: str         # "conservative" | "moderate" | "aggressive"


@dataclass
class FinancialContext:
    # Income event
    income_amount: float
    income_source: str
    income_currency: str
    income_date: str

    # Bills (unpaid, due within 60 days)
    bills: list[BillContext]

    # Savings
    savings_containers: list[SavingsContext]
    emergency_fund_balance: float
    emergency_fund_target: float
    monthly_expenses_estimate: float

    # Investments
    investments: list[InvestmentContext]
    total_portfolio_value: float

    # Reserve buffer
    reserve_balance: float

    # History
    avg_monthly_income: float
    avg_monthly_bills: float
    missed_bill_count: int
    last_3_allocations: list[str]

    # Preferences
    allocation_rules: AllocationRulesContext

    # Long-term conversation decisions (read from chat_messages where decisionMade=True)
    past_decisions: list[str] = field(default_factory=list)


# ── Firestore helpers ─────────────────────────────────────────────────────────

def _ts_to_dt(ts) -> datetime:
    """Convert Firestore Timestamp or datetime to timezone-aware UTC datetime."""
    if ts is None:
        return datetime.now(timezone.utc)
    if hasattr(ts, "datetime"):
        dt = ts.datetime
    elif isinstance(ts, datetime):
        dt = ts
    else:
        return datetime.now(timezone.utc)
    return dt.replace(tzinfo=timezone.utc) if dt.tzinfo is None else dt


def _ensure_system_savings_containers(uid: str, db) -> None:
    """Creates Emergency Fund and General Savings in savings_goals if they don't exist."""
    from google.cloud.firestore import SERVER_TIMESTAMP

    ref = db.collection("users").document(uid).collection("savings_goals")
    for cid, cname, cpriority in [
        ("emergency", "Emergency Fund", 1),
        ("general", "General Savings", 2),
    ]:
        if not ref.document(cid).get().exists:
            ref.document(cid).set({
                "id": cid,
                "name": cname,
                "currentAmount": 0.0,
                "targetAmount": 0.0,
                "priority": cpriority,
                "isSystem": True,
                "createdAt": SERVER_TIMESTAMP,
            })


# ── Context builder ───────────────────────────────────────────────────────────

async def build_financial_context(
    uid: str,
    db,
    income_amount: float,
    income_source: str,
    income_currency: str,
) -> FinancialContext:
    """
    Reads all relevant Firestore data for the user and assembles
    the complete FinancialContext that gets sent to the LLM.

    Field-name conventions:
    - Bills / savings_goals: camelCase (Flutter-created documents)
    - Investments: snake_case (backend-created documents)
    - User allocationRules map: camelCase
    """
    now = datetime.now(timezone.utc)

    print(f"\n{'='*60}")
    print(f"[CONTEXT BUILDER] Building financial context for uid={uid}")
    print(f"[CONTEXT BUILDER] Income: {income_currency} {income_amount:,.0f} from '{income_source}'")
    print(f"{'='*60}")

    # ── Bills ────────────────────────────────────────────────────────────────
    print(f"\n[CONTEXT BUILDER] --- STEP 1: Loading bills from Firestore ---")
    bill_docs = (
        db.collection("users").document(uid)
        .collection("bills")
        .where("isPaid", "==", False)
        .stream()
    )

    _critical_categories = {"rent", "mortgage", "loan", "insurance"}
    bills: list[BillContext] = []
    skipped_bills = 0
    for doc in bill_docs:
        d = doc.to_dict()
        due = _ts_to_dt(d.get("nextDueDate"))
        days_until = max(0, (due - now).days)
        amount = float(d.get("amount", 0))
        allocated = float(d.get("allocatedAmount", 0))
        name = d.get("name", doc.id)

        if days_until > 60:
            print(f"  [BILLS] SKIP '{name}' — due in {days_until} days (>60 day window)")
            skipped_bills += 1
            continue
        if allocated >= amount:
            print(f"  [BILLS] SKIP '{name}' — already fully funded ({allocated:,.0f}/{amount:,.0f})")
            skipped_bills += 1
            continue

        category = d.get("category", "other")
        bills.append(BillContext(
            id=doc.id,
            name=name,
            amount=amount,
            allocated_amount=allocated,
            remaining=amount - allocated,
            next_due_date=due.strftime("%Y-%m-%d"),
            days_until_due=days_until,
            frequency=d.get("frequency", "monthly"),
            category=category,
            times_late_last_year=int(d.get("timesLateLastYear", 0)),
            is_critical=category in _critical_categories,
        ))
        print(
            f"  [BILLS] LOADED '{name}' (id={doc.id}) | due={due.strftime('%Y-%m-%d')} ({days_until}d) "
            f"| amount={amount:,.0f} | allocated={allocated:,.0f} | remaining={amount - allocated:,.0f} "
            f"| category={category} | critical={category in _critical_categories}"
        )

    # Sort bills by urgency: days_until ascending, then remaining descending
    bills.sort(key=lambda b: (b.days_until_due, -b.remaining))
    print(f"  [BILLS] Total loaded: {len(bills)} | Skipped: {skipped_bills}")

    # ── Savings containers (stored in savings_goals collection) ───────────────
    print(f"\n[CONTEXT BUILDER] --- STEP 2: Loading savings containers ---")
    _ensure_system_savings_containers(uid, db)

    savings_docs = (
        db.collection("users").document(uid)
        .collection("savings_goals")
        .order_by("priority")
        .stream()
    )

    savings_containers: list[SavingsContext] = []
    emergency_balance = 0.0
    for doc in savings_docs:
        d = doc.to_dict()
        deadline_ts = d.get("deadline")
        days_to_deadline = None
        deadline_str = None
        if deadline_ts:
            dl_dt = _ts_to_dt(deadline_ts)
            days_to_deadline = max(0, (dl_dt - now).days)
            deadline_str = dl_dt.strftime("%Y-%m-%d")

        sc = SavingsContext(
            id=doc.id,
            name=d.get("name", ""),
            current_amount=float(d.get("currentAmount", 0)),
            target_amount=float(d.get("targetAmount", 0)),
            priority=int(d.get("priority", 99)),
            is_system=d.get("isSystem", False),
            deadline=deadline_str,
            days_to_deadline=days_to_deadline,
        )
        savings_containers.append(sc)
        if doc.id == "emergency":
            emergency_balance = sc.current_amount
        print(
            f"  [SAVINGS] '{sc.name}' (id={doc.id}) | balance={sc.current_amount:,.0f} "
            f"| target={sc.target_amount:,.0f} | priority={sc.priority} "
            f"| system={sc.is_system} | deadline={deadline_str or 'none'}"
        )

    print(f"  [SAVINGS] Total containers: {len(savings_containers)} | Emergency balance: {emergency_balance:,.0f}")

    # ── Investments ───────────────────────────────────────────────────────────
    print(f"\n[CONTEXT BUILDER] --- STEP 3: Loading investments ---")
    inv_docs = (
        db.collection("users").document(uid)
        .collection("investments")
        .where("is_active", "==", True)
        .stream()
    )

    _lock_types = {"treasuryBonds", "treasuryBills"}
    _toppable_types = {"fixedDeposit", "unitTrust", "mtnShares", "airtelShares", "moneyMarketFund"}
    _cashflow_types = {"realEstate", "agribusiness"}

    investments: list[InvestmentContext] = []
    total_portfolio = 0.0
    for doc in inv_docs:
        d = doc.to_dict()
        asset_type = d.get("asset_type", "")

        maturity_ts = d.get("maturity_date")
        days_maturity = None
        maturity_str = None
        if maturity_ts:
            mat_dt = _ts_to_dt(maturity_ts)
            days_maturity = max(0, (mat_dt - now).days)
            maturity_str = mat_dt.strftime("%Y-%m-%d")

        if asset_type in _lock_types:
            group = "lock_until_maturity"
        elif asset_type in _toppable_types:
            group = "toppable"
        else:
            group = "ongoing_cashflow"

        capital = float(d.get("capital_invested", 0))
        value = float(d.get("current_value", capital))
        roi = ((value - capital) / capital * 100) if capital > 0 else 0.0
        total_portfolio += value

        investments.append(InvestmentContext(
            id=doc.id,
            name=d.get("name", ""),
            asset_type=asset_type,
            asset_group=group,
            capital_invested=capital,
            current_value=value,
            roi_pct=roi,
            allocation_buffer=float(d.get("allocation_buffer", 0)),
            target_allocation_pct=float(d.get("target_allocation_pct", 0)),
            maturity_date=maturity_str,
            days_until_maturity=days_maturity,
            last_top_up_date=None,
            notes=d.get("notes", ""),
        ))
        print(
            f"  [INVEST] '{d.get('name', doc.id)}' (id={doc.id}) | type={asset_type} | group={group} "
            f"| capital={capital:,.0f} | value={value:,.0f} | ROI={roi:.1f}% "
            f"| buffer={d.get('allocation_buffer', 0):,.0f} | target_pct={d.get('target_allocation_pct', 0):.0f}%"
        )

    print(f"  [INVEST] Total investments: {len(investments)} | Portfolio value: {total_portfolio:,.0f}")

    # ── Allocation history ────────────────────────────────────────────────────
    print(f"\n[CONTEXT BUILDER] --- STEP 4: Loading allocation history ---")
    history_docs = list(
        db.collection("users").document(uid)
        .collection("allocations")
        .order_by("created_at", direction="DESCENDING")
        .limit(3)
        .stream()
    )
    last_3 = [d.to_dict().get("ai_message", "") for d in history_docs]
    print(f"  [HISTORY] Last {len(last_3)} allocation(s) found")
    for i, msg in enumerate(last_3, 1):
        print(f"  [HISTORY] #{i}: {msg[:80]}{'...' if len(msg) > 80 else ''}")

    ninety_days_ago = now - timedelta(days=90)
    history_all = list(
        db.collection("users").document(uid)
        .collection("allocations")
        .where("created_at", ">=", ninety_days_ago)
        .stream()
    )
    avg_income = (
        sum(d.to_dict().get("total_income", 0) for d in history_all) / len(history_all)
        if history_all else 0.0
    )
    avg_bills = (
        sum(d.to_dict().get("bills_allocated", 0) for d in history_all) / len(history_all)
        if history_all else 0.0
    )
    print(f"  [HISTORY] 90-day records: {len(history_all)} | Avg income: {avg_income:,.0f} | Avg bills: {avg_bills:,.0f}")

    # ── Late bill count ───────────────────────────────────────────────────────
    print(f"\n[CONTEXT BUILDER] --- STEP 5: Loading late bill count ---")
    try:
        missed_result = (
            db.collection("users").document(uid)
            .collection("bills")
            .where("timesLateLastYear", ">", 0)
            .count()
            .get()
        )
        missed = int(missed_result[0][0].value)
    except Exception as e:
        print(f"  [LATE BILLS] Count query failed: {e} — defaulting to 0")
        missed = 0
    print(f"  [LATE BILLS] Bills with late payment history: {missed}")

    # ── User settings / allocationRules ──────────────────────────────────────
    print(f"\n[CONTEXT BUILDER] --- STEP 6: Loading user settings ---")
    user_doc = db.collection("users").document(uid).get()
    rules_data = user_doc.to_dict().get("allocationRules", {}) if user_doc.exists else {}
    print(f"  [SETTINGS] User doc exists: {user_doc.exists}")
    print(f"  [SETTINGS] Raw allocationRules from Firestore: {rules_data}")

    monthly_expenses = float(rules_data.get("monthlyExpensesEstimate", 0))
    if monthly_expenses <= 0:
        monthly_expenses = sum(b.amount for b in bills if b.frequency == "monthly")
        print(f"  [SETTINGS] monthlyExpensesEstimate not set — computed from monthly bills: {monthly_expenses:,.0f}")
    else:
        print(f"  [SETTINGS] monthlyExpensesEstimate from Firestore: {monthly_expenses:,.0f}")

    emergency_target = monthly_expenses * float(rules_data.get("emergencyTargetMonths", 3))
    print(f"  [SETTINGS] Emergency target: {monthly_expenses:,.0f} × {rules_data.get('emergencyTargetMonths', 3)} = {emergency_target:,.0f}")

    # ── Reserve balance ───────────────────────────────────────────────────────
    print(f"\n[CONTEXT BUILDER] --- STEP 7: Loading reserve buffer ---")
    reserve_doc = (
        db.collection("users").document(uid)
        .collection("wallet").document("reserve")
        .get()
    )
    reserve_balance = float(reserve_doc.to_dict().get("balance", 0)) if reserve_doc.exists else 0.0
    print(f"  [RESERVE] Reserve doc exists: {reserve_doc.exists} | Balance: {reserve_balance:,.0f}")

    rules = AllocationRulesContext(
        savings_pct_preference=float(rules_data.get("savingsPct", 20)),
        investment_pct_preference=float(rules_data.get("investmentPct", 15)),
        reserve_buffer_enabled=bool(rules_data.get("reserveBufferEnabled", True)),
        risk_tolerance=rules_data.get("riskTolerance", "moderate"),
    )
    print(f"  [SETTINGS] Rules → savings_pct={rules.savings_pct_preference}% "
          f"| invest_pct={rules.investment_pct_preference}% "
          f"| reserve_enabled={rules.reserve_buffer_enabled} "
          f"| risk={rules.risk_tolerance}")

    # ── Past conversation decisions ───────────────────────────────────────────
    print(f"\n[CONTEXT BUILDER] --- STEP 8: Loading past conversation decisions ---")
    past_decisions: list[str] = []
    try:
        decision_docs = (
            db.collection("users").document(uid)
            .collection("chat_messages")
            .where("decisionMade", "==", True)
            .order_by("timestamp", direction="DESCENDING")
            .limit(50)
            .stream()
        )
        for doc in decision_docs:
            d = doc.to_dict()
            summary = d.get("decisionSummary", "")
            dtype = d.get("decisionType", "")
            if summary:
                past_decisions.append(f"[{dtype}] {summary}")
    except Exception as e:
        print(f"  [PAST DECISIONS] Query failed (index may need creating): {e}")
    print(f"  [PAST DECISIONS] Loaded {len(past_decisions)} decision(s)")
    for d in past_decisions:
        print(f"    • {d[:80]}")

    print(f"\n[CONTEXT BUILDER] Context assembled successfully.")
    print(f"  Bills: {len(bills)} | Savings: {len(savings_containers)} | Investments: {len(investments)}")
    print(f"  Emergency: {emergency_balance:,.0f}/{emergency_target:,.0f} | Reserve: {reserve_balance:,.0f}")
    print(f"{'='*60}\n")

    return FinancialContext(
        income_amount=income_amount,
        income_source=income_source,
        income_currency=income_currency,
        income_date=now.strftime("%Y-%m-%d"),
        bills=bills,
        savings_containers=savings_containers,
        emergency_fund_balance=emergency_balance,
        emergency_fund_target=emergency_target,
        monthly_expenses_estimate=monthly_expenses,
        investments=investments,
        total_portfolio_value=total_portfolio,
        reserve_balance=reserve_balance,
        avg_monthly_income=avg_income,
        avg_monthly_bills=avg_bills,
        missed_bill_count=missed,
        last_3_allocations=last_3,
        allocation_rules=rules,
        past_decisions=past_decisions,
    )


# ── Prompt builder ────────────────────────────────────────────────────────────

def build_allocation_prompt(ctx: FinancialContext) -> str:
    """Build the per-allocation user prompt from the assembled FinancialContext."""

    bills_text = ""
    for b in ctx.bills:
        if b.days_until_due <= 3:
            urgency = "🔴 CRITICAL"
        elif b.days_until_due <= 7:
            urgency = "🟡 URGENT"
        else:
            urgency = "🟢 OK"
        bills_text += (
            f"\n  - BILL_ID: {b.id} | {b.name} ({b.category}) {urgency}"
            f"\n    Amount due: UGX {b.amount:,.0f}"
            f"\n    Already allocated: UGX {b.allocated_amount:,.0f} "
            f"({(b.allocated_amount / b.amount * 100):.0f}%)"
            f"\n    Still needed: UGX {b.remaining:,.0f}"
            f"\n    Due in: {b.days_until_due} days ({b.next_due_date})"
            f"\n    Times paid late last year: {b.times_late_last_year}"
            f"\n    Critical bill: {'Yes' if b.is_critical else 'No'}"
            "\n"
        )

    savings_text = ""
    for s in ctx.savings_containers:
        target_str = f"UGX {s.target_amount:,.0f}" if s.target_amount > 0 else "no target"
        deadline_str = f", deadline in {s.days_to_deadline} days" if s.days_to_deadline else ""
        savings_text += (
            f"\n  - CONTAINER_ID: {s.id} | {s.name} {'[SYSTEM]' if s.is_system else '[GOAL]'}"
            f"\n    Balance: UGX {s.current_amount:,.0f} / {target_str}{deadline_str}"
            f"\n    Priority: {s.priority}"
            "\n"
        )

    investments_text = ""
    for inv in ctx.investments:
        maturity_str = f", matures in {inv.days_until_maturity} days" if inv.days_until_maturity else ""
        buffer_str = f", buffer: UGX {inv.allocation_buffer:,.0f}" if inv.allocation_buffer > 0 else ""
        investments_text += (
            f"\n  - ASSET_ID: {inv.id} | {inv.name} ({inv.asset_type}) [{inv.asset_group}]"
            f"\n    Capital: UGX {inv.capital_invested:,.0f} | "
            f"Value: UGX {inv.current_value:,.0f} | ROI: {inv.roi_pct:.1f}%"
            f"\n    Target allocation: {inv.target_allocation_pct:.0f}%"
            f"{maturity_str}{buffer_str}"
            f"\n    Notes: {inv.notes or 'none'}"
            "\n"
        )

    history_text = ""
    for i, msg in enumerate(ctx.last_3_allocations, 1):
        if msg:
            history_text += f"  {i}. {msg}\n"

    emergency_status = (
        "⚠️ BELOW MINIMUM (less than 1 month covered)"
        if ctx.emergency_fund_balance < ctx.monthly_expenses_estimate
        else "✅ OK"
    )

    past_decisions_block = ""
    if ctx.past_decisions:
        lines = "\n".join(f"  - {d}" for d in ctx.past_decisions)
        past_decisions_block = f"""
═══════════════════════════════════════════
PAST USER DECISIONS (honour these consistently)
═══════════════════════════════════════════
{lines}
"""

    return f"""{past_decisions_block}
A new income event has occurred. Decide how to allocate this income.

IMPORTANT: Each bill, savings container, and investment below has an ID prefix (BILL_ID, CONTAINER_ID, ASSET_ID).
You MUST use these exact IDs in your JSON response. Do NOT invent or guess IDs.

## Income
Amount: UGX {ctx.income_amount:,.0f}
Source: {ctx.income_source}
Date: {ctx.income_date}

## Current Bills (due within 60 days, unpaid or underfunded)
{bills_text.strip() if ctx.bills else "  No upcoming bills."}

## Savings State
Emergency Fund: UGX {ctx.emergency_fund_balance:,.0f} / UGX {ctx.emergency_fund_target:,.0f} target
Monthly expenses estimate: UGX {ctx.monthly_expenses_estimate:,.0f}
Emergency status: {emergency_status}

Savings containers:
{savings_text.strip() if ctx.savings_containers else "  None."}

## Investment Portfolio
Total value: UGX {ctx.total_portfolio_value:,.0f}

Investments:
{investments_text.strip() if ctx.investments else "  No active investments."}

## Reserve Buffer
Current reserve balance: UGX {ctx.reserve_balance:,.0f}

## Financial History
Average monthly income (last 3 months): UGX {ctx.avg_monthly_income:,.0f}
Average monthly bills (last 3 months): UGX {ctx.avg_monthly_bills:,.0f}
Bills paid late in last 90 days: {ctx.missed_bill_count}

Recent allocation decisions:
{history_text.strip() if ctx.last_3_allocations else "  No history yet."}

## User Preferences
Risk tolerance: {ctx.allocation_rules.risk_tolerance}
Preferred savings %: {ctx.allocation_rules.savings_pct_preference:.0f}%
Preferred investment %: {ctx.allocation_rules.investment_pct_preference:.0f}%
Reserve buffer enabled: {ctx.allocation_rules.reserve_buffer_enabled}

## Your Task
Allocate UGX {ctx.income_amount:,.0f} across bills, savings, and investments.
Use the exact BILL_ID, CONTAINER_ID, and ASSET_ID values shown above.
For savings containers with no target, set target to 0 and progress_pct to 0.
Return ONLY the JSON decision. No other text.
""".strip()