"""
OpenDur AI Allocation Engine — v2.0
=====================================
Smart priority-based allocation that thinks like a financial advisor.

KEY CONCEPTS:
  - Bills get PARTIAL allocation (progress bar moves with every income event)
  - Urgency score = due-date urgency + amount weight — not flat percentages
  - Reserve buffer: secretly holds money for future bills even when all current bills are cleared
  - Savings always has two fixed sub-containers: Emergency and General
  - Investments split into: lock-until-maturity (buffer) vs toppable (direct suggestion)
"""

from __future__ import annotations

from dataclasses import dataclass, field
from datetime import datetime, timezone
from typing import Literal


# ── Data classes ──────────────────────────────────────────────────────────────

@dataclass
class Bill:
    id: str
    name: str
    amount: float           # full amount due
    allocated_amount: float # how much has been put in the pot so far
    next_due_date: datetime
    is_paid: bool = False
    frequency: str = "monthly"

    @property
    def remaining(self) -> float:
        return max(0.0, self.amount - self.allocated_amount)

    @property
    def days_until_due(self) -> int:
        now = datetime.now(timezone.utc)
        due = self.next_due_date
        if due.tzinfo is None:
            due = due.replace(tzinfo=timezone.utc)
        diff = (due - now).days
        return max(0, diff)

    @property
    def allocation_pct(self) -> float:
        if self.amount <= 0:
            return 0.0
        return min(100.0, (self.allocated_amount / self.amount) * 100)

    @property
    def is_fully_allocated(self) -> bool:
        return self.allocated_amount >= self.amount


@dataclass
class SavingsSubContainer:
    id: str
    name: str                   # "emergency" or "general" or user goal name
    current_amount: float
    target_amount: float        # 0 = no target (general savings)
    priority: int = 1
    is_system: bool = False     # True = Emergency and General (always present)

    @property
    def remaining_to_target(self) -> float:
        if self.target_amount <= 0:
            return float('inf')
        return max(0.0, self.target_amount - self.current_amount)

    @property
    def progress_pct(self) -> float:
        if self.target_amount <= 0:
            return 0.0
        return min(100.0, (self.current_amount / self.target_amount) * 100)


@dataclass
class InvestmentAsset:
    id: str
    name: str
    asset_type: str
    capital_invested: float
    current_value: float
    allocation_buffer: float = 0.0  # money queued for next purchase (lock-until-maturity)
    target_allocation_pct: float = 0.0

    LOCK_UNTIL_MATURITY = {"treasuryBonds", "treasuryBills"}
    TOPPABLE = {"fixedDeposit", "unitTrust", "mtnShares", "airtelShares",
                "realEstate", "agribusiness", "moneyMarketFund"}

    @property
    def is_lock_type(self) -> bool:
        return self.asset_type in self.LOCK_UNTIL_MATURITY

    @property
    def is_toppable(self) -> bool:
        return self.asset_type in self.TOPPABLE


@dataclass
class AllocationRules:
    # Bill settings
    bill_window_days: int = 30          # how many days ahead to consider bills
    reserve_buffer_pct: float = 10.0    # % of income to secretly reserve for future bills

    # Savings settings
    savings_pct: float = 20.0           # % of post-bills remainder to savings
    emergency_target_months: float = 3.0  # target emergency fund = N × monthly expenses
    monthly_expenses_estimate: float = 0.0

    # Investment settings
    investment_pct: float = 15.0        # % of post-bills-savings remainder to investments
    investment_weights: dict = field(default_factory=dict)  # asset_id → weight %

    # Urgency weights
    due_date_weight: float = 0.6       # how much due-date urgency matters
    amount_weight: float = 0.4         # how much bill amount matters


@dataclass
class BillAllocation:
    bill_id: str
    bill_name: str
    amount_added: float
    new_total: float
    bill_amount: float
    progress_pct: float
    is_fully_funded: bool


@dataclass
class SavingsAllocation:
    container_id: str
    container_name: str
    amount_added: float
    new_total: float
    target: float
    progress_pct: float


@dataclass
class InvestmentSuggestion:
    asset_id: str
    asset_name: str
    asset_type: str
    amount_suggested: float
    action: str          # "add_to_buffer" | "top_up" | "cashflow"
    new_buffer: float    # for lock-until-maturity: updated buffer total
    message: str


@dataclass
class AllocationResult:
    # Input
    total_income: float
    currency: str

    # Box 1 — Bills
    bills_allocated: float
    bills_allocations: list[BillAllocation]
    reserve_added: float        # how much went to secret reserve buffer
    new_reserve_total: float    # updated reserve balance

    # Box 2 — Savings
    savings_allocated: float
    savings_allocations: list[SavingsAllocation]

    # Box 3 — Investments
    investments_allocated: float
    investment_suggestions: list[InvestmentSuggestion]

    # Leftover
    unallocated: float

    # Status
    status: Literal["ok", "underfunded", "emergency_mode", "all_bills_clear", "surplus"]
    warnings: list[str]
    ai_message: str             # human-readable summary for the UI

    engine_version: str = "2.0"


# ── Engine ────────────────────────────────────────────────────────────────────

class AllocationEngine:
    ENGINE_VERSION = "2.0"

    def allocate(
        self,
        income: float,
        bills: list[Bill],
        savings_containers: list[SavingsSubContainer],
        investment_assets: list[InvestmentAsset],
        reserve_current: float,     # current reserve buffer balance
        rules: AllocationRules,
    ) -> AllocationResult:

        remaining = income
        warnings: list[str] = []
        bills_allocations: list[BillAllocation] = []
        savings_allocations: list[SavingsAllocation] = []
        investment_suggestions: list[InvestmentSuggestion] = []

        # ── STEP 1: Score and rank bills by urgency ───────────────────────────
        # Only consider unpaid, unfunded bills due within the window
        active_bills = [
            b for b in bills
            if not b.is_paid
            and not b.is_fully_allocated
            and b.days_until_due <= rules.bill_window_days
        ]

        scored = _score_bills(active_bills, rules)
        total_bills_remaining = sum(b.remaining for b in active_bills)

        # ── STEP 2: Check reserve buffer ─────────────────────────────────────
        # Use reserve buffer first if it can cover any shortfall before income
        reserve_balance = reserve_current

        if reserve_balance > 0 and total_bills_remaining > 0:
            # Drain reserve into bills first (in urgency order)
            reserve_used = 0.0
            for bill, _ in scored:
                if reserve_balance <= 0:
                    break
                contribution = min(reserve_balance, bill.remaining)
                if contribution > 0:
                    reserve_balance -= contribution
                    reserve_used += contribution
                    bills_allocations.append(BillAllocation(
                        bill_id=bill.id,
                        bill_name=bill.name,
                        amount_added=contribution,
                        new_total=bill.allocated_amount + contribution,
                        bill_amount=bill.amount,
                        progress_pct=min(100, ((bill.allocated_amount + contribution) / bill.amount) * 100),
                        is_fully_funded=(bill.allocated_amount + contribution) >= bill.amount,
                    ))
                    # Update the bill's allocated amount for subsequent scoring
                    bill.allocated_amount += contribution

            if reserve_used > 0:
                warnings.append(
                    f"UGX {reserve_used:,.0f} pulled from reserve buffer to cover bills."
                )

        # ── STEP 3: Allocate income to bills (urgency-weighted) ───────────────
        # Re-score after reserve was applied
        active_bills_still = [b for b in active_bills if not b.is_fully_allocated]
        scored = _score_bills(active_bills_still, rules)
        total_still_remaining = sum(b.remaining for b in active_bills_still)

        bills_income_total = 0.0

        if total_still_remaining > 0 and remaining > 0:
            # Budget for bills = min(remaining, total_still_remaining)
            # Never over-allocate to bills
            bills_budget = min(remaining, total_still_remaining)

            if bills_budget < total_still_remaining:
                warnings.append(
                    f"Income covers only {(bills_budget/total_still_remaining*100):.0f}% "
                    f"of outstanding bills. Bills allocated in urgency order."
                )

            # Distribute bills_budget proportionally to urgency scores
            total_score = sum(score for _, score in scored)

            for bill, score in scored:
                if bills_budget <= 0:
                    break
                if total_score > 0:
                    proportional = bills_budget * (score / total_score)
                else:
                    proportional = bills_budget / len(scored)

                contribution = min(proportional, bill.remaining)
                contribution = min(contribution, remaining)

                if contribution > 0:
                    remaining -= contribution
                    bills_income_total += contribution

                    # Merge with any reserve allocation already recorded
                    existing = next(
                        (a for a in bills_allocations if a.bill_id == bill.id), None
                    )
                    if existing:
                        # Add to the existing reserve allocation
                        new_total = existing.new_total + contribution
                        bills_allocations[bills_allocations.index(existing)] = BillAllocation(
                            bill_id=bill.id,
                            bill_name=bill.name,
                            amount_added=existing.amount_added + contribution,
                            new_total=new_total,
                            bill_amount=bill.amount,
                            progress_pct=min(100, (new_total / bill.amount) * 100),
                            is_fully_funded=new_total >= bill.amount,
                        )
                    else:
                        new_total = bill.allocated_amount + contribution
                        bills_allocations.append(BillAllocation(
                            bill_id=bill.id,
                            bill_name=bill.name,
                            amount_added=contribution,
                            new_total=new_total,
                            bill_amount=bill.amount,
                            progress_pct=min(100, (new_total / bill.amount) * 100),
                            is_fully_funded=new_total >= bill.amount,
                        ))

        bills_allocated_total = bills_income_total

        # ── STEP 4: Reserve buffer ────────────────────────────────────────────
        # If all current bills are fully allocated, secretly reserve some
        # income for future bills
        all_current_bills_funded = all(
            b.is_fully_allocated or b.is_paid for b in bills
        )
        reserve_added = 0.0

        if all_current_bills_funded and remaining > 0:
            # All current bills are clear — build a reserve for next cycle
            reserve_contribution = remaining * (rules.reserve_buffer_pct / 100)
            reserve_added = reserve_contribution
            reserve_balance += reserve_contribution
            remaining -= reserve_contribution

        # ── STEP 5: Emergency mode check ────────────────────────────────────
        emergency_threshold = (
            rules.monthly_expenses_estimate * 1.0  # 1 month minimum
        )
        emergency_container = next(
            (c for c in savings_containers if c.id == "emergency"), None
        )
        in_emergency_mode = (
            emergency_container is not None
            and emergency_threshold > 0
            and emergency_container.current_amount < emergency_threshold
        )

        # ── STEP 6: Savings allocation ────────────────────────────────────────
        savings_budget = 0.0

        if remaining > 0:
            if in_emergency_mode:
                # Emergency: route everything remaining to savings
                savings_budget = remaining
                remaining = 0.0
                warnings.append(
                    "Emergency mode: all remaining income routed to savings "
                    "until emergency fund reaches 1-month minimum."
                )
            else:
                savings_budget = remaining * (rules.savings_pct / 100)
                remaining -= savings_budget

        savings_allocated_total = 0.0

        if savings_budget > 0:
            # Sort savings containers: emergency first (system), then by priority
            sorted_containers = sorted(
                savings_containers,
                key=lambda c: (0 if c.id == "emergency" else 1 if c.id == "general" else 2, c.priority),
            )

            budget_left = savings_budget
            for container in sorted_containers:
                if budget_left <= 0:
                    break

                if container.target_amount > 0:
                    # Has a target — only fill to target
                    contribution = min(budget_left, container.remaining_to_target)
                else:
                    # General savings — split remaining budget
                    other_targeted = [
                        c for c in sorted_containers
                        if c.target_amount > 0 and c.id != container.id
                    ]
                    reserved_for_others = sum(
                        min(budget_left, c.remaining_to_target) for c in other_targeted
                    )
                    contribution = max(0, budget_left - reserved_for_others) * 0.5
                    contribution = min(contribution, budget_left)

                if contribution > 0:
                    budget_left -= contribution
                    savings_allocated_total += contribution
                    new_total = container.current_amount + contribution
                    savings_allocations.append(SavingsAllocation(
                        container_id=container.id,
                        container_name=container.name,
                        amount_added=contribution,
                        new_total=new_total,
                        target=container.target_amount,
                        progress_pct=min(100, (new_total / container.target_amount * 100))
                        if container.target_amount > 0 else 0.0,
                    ))

        # ── STEP 7: Investment allocation (AI suggestion) ─────────────────────
        investments_budget = 0.0

        if remaining > 0 and not in_emergency_mode:
            investments_budget = remaining * (rules.investment_pct / 100)
            remaining -= investments_budget

        investments_allocated_total = 0.0

        if investments_budget > 0 and investment_assets:
            # Distribute by target_allocation_pct weights
            total_weight = sum(
                a.target_allocation_pct for a in investment_assets if a.target_allocation_pct > 0
            )

            for asset in investment_assets:
                weight = asset.target_allocation_pct
                if weight <= 0 or total_weight <= 0:
                    continue

                amount = investments_budget * (weight / total_weight)
                investments_allocated_total += amount

                if asset.is_lock_type:
                    # Add to purchase buffer
                    new_buffer = asset.allocation_buffer + amount
                    investment_suggestions.append(InvestmentSuggestion(
                        asset_id=asset.id,
                        asset_name=asset.name,
                        asset_type=asset.asset_type,
                        amount_suggested=amount,
                        action="add_to_buffer",
                        new_buffer=new_buffer,
                        message=f"UGX {amount:,.0f} added to {asset.name} purchase buffer. "
                                f"Total ready to invest: UGX {new_buffer:,.0f}",
                    ))
                elif asset.is_toppable:
                    investment_suggestions.append(InvestmentSuggestion(
                        asset_id=asset.id,
                        asset_name=asset.name,
                        asset_type=asset.asset_type,
                        amount_suggested=amount,
                        action="top_up",
                        new_buffer=0.0,
                        message=f"Suggested top-up: UGX {amount:,.0f} → {asset.name}",
                    ))
                else:
                    investment_suggestions.append(InvestmentSuggestion(
                        asset_id=asset.id,
                        asset_name=asset.name,
                        asset_type=asset.asset_type,
                        amount_suggested=amount,
                        action="cashflow",
                        new_buffer=0.0,
                        message=f"Suggested cashflow injection: UGX {amount:,.0f} → {asset.name}",
                    ))

        # ── STEP 8: Determine status and AI message ───────────────────────────
        status = _determine_status(
            income=income,
            bills=bills,
            bills_allocated=bills_allocated_total,
            total_bills_remaining=total_bills_remaining,
            all_funded=all_current_bills_funded,
            in_emergency=in_emergency_mode,
            unallocated=remaining,
        )

        ai_message = _generate_ai_message(
            income=income,
            bills_allocated=bills_allocated_total,
            savings_allocated=savings_allocated_total,
            investments_allocated=investments_allocated_total,
            reserve_added=reserve_added,
            new_reserve=reserve_balance,
            status=status,
            bills_allocations=bills_allocations,
            warnings=warnings,
        )

        return AllocationResult(
            total_income=income,
            currency="UGX",
            bills_allocated=bills_allocated_total,
            bills_allocations=bills_allocations,
            reserve_added=reserve_added,
            new_reserve_total=reserve_balance,
            savings_allocated=savings_allocated_total,
            savings_allocations=savings_allocations,
            investments_allocated=investments_allocated_total,
            investment_suggestions=investment_suggestions,
            unallocated=max(0.0, remaining),
            status=status,
            warnings=warnings,
            ai_message=ai_message,
            engine_version=self.ENGINE_VERSION,
        )


# ── Scoring helpers ────────────────────────────────────────────────────────────

def _score_bills(bills: list[Bill], rules: AllocationRules) -> list[tuple[Bill, float]]:
    """
    Score each bill by urgency. Higher score = more money allocated first.

    Formula:
        urgency = (due_date_weight / max(days_until_due, 1)) +
                  (amount_weight × amount_share)

    A bill due in 2 days gets ~30× the date urgency of a bill due in 60 days.
    A bill that is 60% of total outstanding gets 60% of the amount contribution.
    """
    if not bills:
        return []

    total_remaining = sum(b.remaining for b in bills)
    if total_remaining <= 0:
        return []

    scored = []
    for bill in bills:
        days = max(bill.days_until_due, 1)
        date_urgency = rules.due_date_weight / days
        amount_share = (bill.remaining / total_remaining) * rules.amount_weight
        score = date_urgency + amount_share
        scored.append((bill, score))

    # Sort by score descending (highest urgency first)
    scored.sort(key=lambda x: x[1], reverse=True)
    return scored


def _determine_status(
    income: float,
    bills: list[Bill],
    bills_allocated: float,
    total_bills_remaining: float,
    all_funded: bool,
    in_emergency: bool,
    unallocated: float,
) -> Literal["ok", "underfunded", "emergency_mode", "all_bills_clear", "surplus"]:
    if in_emergency:
        return "emergency_mode"
    if total_bills_remaining > 0 and bills_allocated < total_bills_remaining:
        return "underfunded"
    if all_funded:
        if unallocated > income * 0.3:
            return "surplus"
        return "all_bills_clear"
    return "ok"


def _generate_ai_message(
    income: float,
    bills_allocated: float,
    savings_allocated: float,
    investments_allocated: float,
    reserve_added: float,
    new_reserve: float,
    status: str,
    bills_allocations: list[BillAllocation],
    warnings: list[str],
) -> str:
    """Generate a short, friendly AI summary message shown in the app."""

    fully_funded = [a for a in bills_allocations if a.is_fully_funded]
    partially_funded = [a for a in bills_allocations if not a.is_fully_funded]

    if status == "underfunded":
        msg = (
            f"UGX {income:,.0f} received. Your bills need more than this — "
            f"I've prioritised the most urgent ones first. "
        )
        if partially_funded:
            names = ", ".join(a.bill_name for a in partially_funded[:2])
            msg += f"{names} are partially funded — add more income soon."
        return msg

    if status == "emergency_mode":
        return (
            f"UGX {income:,.0f} received. Emergency mode active — your emergency "
            f"fund is below safe level. I've routed extra funds to savings to rebuild it."
        )

    if status == "all_bills_clear" or status == "surplus":
        msg = f"UGX {income:,.0f} received. All current bills are funded. "
        if reserve_added > 0:
            msg += (
                f"I've quietly set aside UGX {reserve_added:,.0f} as a reserve "
                f"for your next billing cycle (total reserve: UGX {new_reserve:,.0f}). "
            )
        msg += (
            f"UGX {savings_allocated:,.0f} → Savings, "
            f"UGX {investments_allocated:,.0f} → Investments."
        )
        return msg

    msg = f"UGX {income:,.0f} split: "
    parts = []
    if bills_allocated > 0:
        parts.append(f"UGX {bills_allocated:,.0f} toward bills")
    if savings_allocated > 0:
        parts.append(f"UGX {savings_allocated:,.0f} to savings")
    if investments_allocated > 0:
        parts.append(f"UGX {investments_allocated:,.0f} to investments")
    if reserve_added > 0:
        parts.append(f"UGX {reserve_added:,.0f} reserved for next cycle")
    return msg + ", ".join(parts) + "."