# OpenDur — Allocation Engine

**File:** `backend/services/allocation_engine.py`  
**Version:** 2.0  
**Entry point:** `AllocationEngine.allocate(income, bills, savings_goals, investments, reserve_current, rules)`

The engine is a **pure function** — it takes all data as parameters and returns `AllocationResult`. It never reads from or writes to Firestore. The router (`routers/allocation.py`) handles all database reads before calling the engine and all Firestore writes after it returns.

---

## The Big Picture

```
Income received: UGX 2,500,000
        │
        ▼
┌───────────────────────────────────────────────┐
│            remaining = 2,500,000              │
│                                               │
│  Step 1 → Score + rank bills by urgency       │
│  Step 2 → Drain reserve buffer into bills     │
│  Step 3 → Allocate income to bills            │
│           remaining -= bills_contribution     │
│  Step 4 → Refill reserve (if all bills clear) │
│           remaining -= reserve_contribution   │
│  Step 5 → Emergency mode check                │
│  Step 6 → Savings allocation                  │
│           remaining -= savings_contribution   │
│  Step 7 → Investment allocation               │
│           remaining -= investments_contribution│
│  Step 8 → Status + AI message                 │
│                                               │
│  unallocated = remaining  (spending money)    │
└───────────────────────────────────────────────┘
```

---

## Input Data Classes

### `AllocationRules`

```python
@dataclass
class AllocationRules:
    bill_window_days: int = 30
    # How many days ahead to consider bills "active" for this allocation.
    # Bills due beyond this window are ignored in the current run.

    reserve_buffer_pct: float = 10.0
    # Percentage of income set aside as a hidden reserve buffer.
    # Only applied when ALL bills in the current window are fully funded.

    savings_pct: float = 20.0
    # Percentage of post-bills income sent to savings goals.
    # In emergency mode this becomes 100%.

    investment_pct: float = 15.0
    # Percentage of post-savings income sent to investments.
    # Skipped entirely in emergency mode.

    due_date_weight: float = 0.6
    # Weight of the due-date component in the urgency score.
    # Higher = bills due sooner get proportionally more money.

    amount_weight: float = 0.4
    # Weight of the outstanding-amount component in the urgency score.
    # Higher = larger bills get proportionally more money.

    monthly_expenses_estimate: float = 0.0
    # Used to determine the emergency fund threshold (1× monthly expenses).
```

### `Bill`

```python
@dataclass
class Bill:
    id: str
    name: str
    amount: float           # total amount due this cycle
    allocated_amount: float # already saved toward this bill before this run
    next_due_date: datetime
    is_paid: bool
    frequency: str

    # Computed at creation:
    @property
    def remaining(self) -> float:
        return max(0.0, self.amount - self.allocated_amount)

    @property
    def days_until_due(self) -> int:
        return max(0, (self.next_due_date - datetime.utcnow()).days)

    @property
    def is_fully_allocated(self) -> bool:
        return self.allocated_amount >= self.amount
```

**Active bill criteria (included in this run):**
- `is_paid == False`
- `allocated_amount < amount` (not yet fully funded)
- `days_until_due <= bill_window_days` (due within the window)

### `SavingsGoal`

```python
@dataclass
class SavingsGoal:
    id: str
    name: str
    current_amount: float
    target_amount: float    # 0 = no target (General Savings accepts any amount)
    priority: int           # lower = higher priority
    is_system: bool         # True = Emergency Fund or General Savings

    @property
    def remaining_to_target(self) -> float:
        if self.target_amount == 0:
            return float("inf")
        return max(0.0, self.target_amount - self.current_amount)

    @property
    def progress_pct(self) -> float:
        if self.target_amount == 0:
            return 0.0
        return (self.current_amount / self.target_amount) * 100

    @property
    def is_completed(self) -> bool:
        return self.target_amount > 0 and self.current_amount >= self.target_amount
```

### `Investment`

```python
@dataclass
class Investment:
    id: str
    name: str
    asset_type: str
    capital_invested: float
    current_value: float
    allocation_buffer: float    # queued cash for lock-type assets
    target_allocation_pct: float  # weight in income split (0–100)

    @property
    def is_lock_type(self) -> bool:
        return self.asset_type in ("treasuryBills", "treasuryBonds")
```

---

## The 8-Step Algorithm

### Step 1 — Score and Rank Bills by Urgency

Only **active bills** (unpaid, underfunded, due within the window) are scored.

**Urgency score formula:**
```
urgency_i = (due_date_weight / max(days_until_due_i, 1))
          + (amount_weight × (bill_i.remaining / total_remaining_all_active))
```

**What this means:**
- A bill due in **1 day** gets `due_date_weight / 1 = 0.6` from the date component
- A bill due in **30 days** gets `0.6 / 30 = 0.02` from the date component
- A bill that is 70% of total outstanding gets `0.4 × 0.7 = 0.28` from the amount component
- Bills are sorted by `urgency` descending — most urgent gets funded first

```python
active_bills = [
    b for b in bills
    if not b.is_paid
    and not b.is_fully_allocated
    and b.days_until_due <= rules.bill_window_days
]
total_remaining = sum(b.remaining for b in active_bills)

for bill in active_bills:
    bill.urgency_score = (
        rules.due_date_weight / max(bill.days_until_due, 1)
        + rules.amount_weight * (bill.remaining / total_remaining)
    )

active_bills.sort(key=lambda b: -b.urgency_score)
```

---

### Step 2 — Drain Reserve Buffer into Bills

Before spending any new income, the engine checks if there is an existing reserve balance. If so, it pours it into the most urgent bills first.

```python
reserve_balance = reserve_current  # loaded from Firestore before calling engine

for bill in active_bills:
    if reserve_balance <= 0:
        break
    contribution = min(reserve_balance, bill.remaining)
    reserve_balance -= contribution
    bill.allocated_amount += contribution
    bill_allocations[bill.id].reserve_contribution += contribution

if reserve_used > 0:
    warnings.append(f"UGX {reserve_used:,.0f} pulled from reserve buffer to cover bills.")
```

This means a user who saved a reserve last month can have their bills funded even if this month's income arrives late.

---

### Step 3 — Allocate Fresh Income to Bills

After reserve is applied, some bills may still need funding. Fresh income is split **proportionally** to urgency scores.

```python
still_needing = [b for b in active_bills if not b.is_fully_allocated]
total_score = sum(b.urgency_score for b in still_needing)
total_still_remaining = sum(b.remaining for b in still_needing)

bills_budget = min(remaining, total_still_remaining)

for bill in still_needing:
    proportional = bills_budget * (bill.urgency_score / total_score)
    contribution = min(proportional, bill.remaining, remaining)
    remaining -= contribution
    bill.allocated_amount += contribution
    bill_allocations[bill.id].income_contribution += contribution
```

**If `bills_budget < total_still_remaining`** (income can't cover all bills):
- Higher-urgency bills get funded first (list is already sorted)
- Lower-urgency bills may get zero or partial funding
- Warning added: `"Income insufficient to fully fund all bills. Prioritised by urgency."`
- Status set to `underfunded`

---

### Step 4 — Build Reserve Buffer

**Only triggered when all active bills are fully funded after Steps 2+3.**

```python
all_funded = all(b.is_fully_allocated for b in active_bills)

if all_funded and remaining > 0:
    reserve_contribution = remaining * (rules.reserve_buffer_pct / 100)
    reserve_balance += reserve_contribution
    remaining -= reserve_contribution
    reserve_added = reserve_contribution
```

The reserve is not shown to the user as a deduction — it is framed as a bonus: "I've quietly set aside UGX X as your reserve buffer."

---

### Step 5 — Emergency Mode Check

```python
emergency_threshold = rules.monthly_expenses_estimate * 1.0
emergency_goal = next((g for g in savings_goals if g.id == "emergency"), None)
in_emergency_mode = (
    emergency_goal is not None
    and emergency_goal.current_amount < emergency_threshold
)
```

When `in_emergency_mode = True`:
- **Step 6 takes 100%** of remaining income (instead of `savings_pct`)
- **Step 7 is skipped entirely** — no investment allocation
- Warning added: `"Emergency mode active: all remaining income directed to Emergency Fund."`
- Status set to `emergency_mode`

---

### Step 6 — Savings Allocation

```python
if in_emergency_mode:
    savings_budget = remaining
    remaining = 0
else:
    savings_budget = remaining * (rules.savings_pct / 100)
    remaining -= savings_budget
```

Goals are processed in order: **Emergency Fund → user goals by priority → General Savings last.**

```python
goals_ordered = sorted(savings_goals, key=lambda g: (not g.is_system, g.priority))

budget_left = savings_budget
for goal in goals_ordered:
    if budget_left <= 0:
        break

    if goal.target_amount > 0:
        # Capped: won't overfill past target
        contribution = min(budget_left, goal.remaining_to_target)
    else:
        # General Savings: takes 50% of what's left after other goals' needs
        reserved_for_others = sum(
            min(budget_left, g.remaining_to_target)
            for g in goals_ordered
            if g.id != goal.id and g.target_amount > 0
        )
        available = max(0, budget_left - reserved_for_others)
        contribution = available * 0.5

    goal.current_amount += contribution
    budget_left -= contribution
    savings_allocations.append(SavingsAllocation(goal_id=goal.id, amount_added=contribution))
```

---

### Step 7 — Investment Allocation

Skipped in emergency mode.

```python
if not in_emergency_mode:
    investments_budget = remaining * (rules.investment_pct / 100)
    remaining -= investments_budget
else:
    investments_budget = 0
```

Budget is split proportionally to each asset's `target_allocation_pct`:

```python
total_weight = sum(i.target_allocation_pct for i in investments)

for inv in investments:
    if total_weight == 0:
        break
    amount = investments_budget * (inv.target_allocation_pct / total_weight)

    if inv.is_lock_type:
        # Buffer accumulation — can't top-up directly until maturity
        inv.allocation_buffer += amount
        suggestions.append(InvestmentSuggestion(
            investment_id=inv.id,
            action="add_to_buffer",
            amount=amount,
            new_buffer=inv.allocation_buffer,
        ))
    else:
        # Direct top-up
        suggestions.append(InvestmentSuggestion(
            investment_id=inv.id,
            action="top_up",
            amount=amount,
        ))
```

**Lock-type assets (Treasury Bills, Treasury Bonds):**  
Cannot be topped up mid-term. Money accumulates in `allocationBuffer`. When the buffer reaches a purchase minimum, the user is notified to roll it into a new instrument.

**Toppable assets (Unit Trust, MMF, Fixed Deposit, Shares):**  
Top-up directly. The router updates `currentValue` and `capitalInvested` in Firestore.

---

### Step 8 — Determine Status and Write AI Message

```python
# Status
if status == "underfunded":
    pass  # already set in step 3
elif status == "emergency_mode":
    pass  # already set in step 5
elif remaining > income * 0.30:
    status = "surplus"
elif all_funded:
    status = "all_bills_clear"
else:
    status = "ok"

# AI message
ai_message = _build_ai_message(
    income=income,
    bills_allocated=bills_allocated,
    savings_allocated=savings_allocated,
    investments_allocated=investments_allocated,
    reserve_added=reserve_added,
    new_reserve_total=reserve_balance,
    unallocated=remaining,
    status=status,
    warnings=warnings,
    active_bills=active_bills,
    in_emergency_mode=in_emergency_mode,
)
```

**Example AI messages:**

`underfunded`:
> "UGX 1,200,000 received. Your bills total more than this — I've prioritised NWSC (due in 2 days) and UMEME (due in 5 days). Rent is only 60% funded. Add more income soon."

`emergency_mode`:
> "UGX 2,500,000 received. Your Emergency Fund is below one month's expenses. All available funds after bills have been directed there. Investment allocation paused."

`all_bills_clear`:
> "UGX 2,500,000 received. All current bills are fully funded. I've set aside UGX 250,000 as your reserve buffer (total: UGX 650,000). UGX 330,000 → Savings, UGX 247,500 → Investments."

`surplus`:
> "UGX 4,000,000 received — a strong month. All bills covered, savings and investments funded. UGX 1,850,000 remains unallocated as spending money."

---

## Output: `AllocationResult`

```python
@dataclass
class AllocationResult:
    # Income
    total_income: float
    currency: str

    # Box 1 — Bills
    bills_allocated: float
    bills_allocations: list[BillAllocation]
    reserve_added: float
    new_reserve_total: float

    # Box 2 — Savings
    savings_allocated: float
    savings_allocations: list[SavingsAllocation]

    # Box 3 — Investments
    investments_allocated: float
    investment_suggestions: list[InvestmentSuggestion]

    # Leftover (spending money)
    unallocated: float

    # Status
    status: str         # "ok" | "underfunded" | "emergency_mode" | "all_bills_clear" | "surplus"
    warnings: list[str]
    ai_message: str
    engine_version: str = "2.0"
```

### `BillAllocation`

```python
@dataclass
class BillAllocation:
    bill_id: str
    name: str
    amount_added: float         # total added in this run (reserve + income)
    reserve_contribution: float # portion from reserve buffer
    income_contribution: float  # portion from fresh income
    new_allocated: float        # bill.allocated_amount after this run
    is_fully_funded: bool
```

### `SavingsAllocation`

```python
@dataclass
class SavingsAllocation:
    goal_id: str
    name: str
    amount_added: float
    new_total: float
```

### `InvestmentSuggestion`

```python
@dataclass
class InvestmentSuggestion:
    investment_id: str
    name: str
    action: str           # "top_up" | "add_to_buffer"
    amount: float
    new_buffer: float     # only meaningful for add_to_buffer
```

---

## Firestore Writes (done by the router after engine returns)

`routers/allocation.py` receives the `AllocationResult` and writes to Firestore atomically where possible:

```python
# 1. Per-bill: increment allocatedAmount
for alloc in result.bills_allocations:
    db.collection("users").document(uid).collection("bills") \
      .document(alloc.bill_id) \
      .update({"allocatedAmount": firestore.Increment(alloc.amount_added), "updatedAt": SERVER_TIMESTAMP})

# 2. Per-goal: increment currentAmount
for alloc in result.savings_allocations:
    db.collection("users").document(uid).collection("savings_goals") \
      .document(alloc.goal_id) \
      .update({"currentAmount": firestore.Increment(alloc.amount_added), "updatedAt": SERVER_TIMESTAMP})

# 3. Per-investment: set new buffer value
for suggestion in result.investment_suggestions:
    if suggestion.action == "add_to_buffer":
        db.collection("users").document(uid).collection("investments") \
          .document(suggestion.investment_id) \
          .update({"allocationBuffer": suggestion.new_buffer})

# 4. Reserve buffer
db.collection("users").document(uid).document("reserve_buffer") \
  .set({"amount": result.new_reserve_total, "updatedAt": SERVER_TIMESTAMP})

# 5. Mark income as allocated
db.collection("users").document(uid).collection("income") \
  .document(income_id) \
  .update({"isAllocated": True, "allocationId": new_alloc_id})

# 6. Save full allocation snapshot
db.collection("users").document(uid).collection("allocations") \
  .document(new_alloc_id) \
  .set(result.to_firestore_dict())
```

All Firestore keys are **camelCase** to match Flutter's `freezed` `toJson()` convention.

---

## Edge Cases

| Situation | Behaviour |
|-----------|-----------|
| Income = 0 | All steps produce 0 allocations. Status = `underfunded` if bills exist. |
| No active bills | Steps 1–4 skip entirely. Full income available for savings + investments. |
| No savings goals | Step 6 adds nothing; `savings_allocated = 0`. |
| No investments | Step 7 adds nothing; `investments_allocated = 0`. |
| All bills already paid | No active bills, Step 4 fires immediately (reserve built from full income). |
| Reserve > total bill remaining | Reserve covers all bills; income untouched by Step 3. |
| Emergency fund already full | `in_emergency_mode = False`; normal split applies. |
| `target_allocation_pct` sum = 0 | Investment budget kept as unallocated (no divide-by-zero). |
| Single bill exceeds entire income | Bill gets 100% of income; `underfunded` status; partial progress shown. |

---

## Testing the Engine

Because the engine is a pure function with no I/O, tests are straightforward:

```python
def test_all_bills_clear_triggers_reserve():
    bills = [Bill(id="b1", amount=500_000, allocated_amount=500_000, ...)]  # already funded
    rules = AllocationRules(reserve_buffer_pct=10)
    result = AllocationEngine.allocate(
        income=2_000_000,
        bills=bills,
        savings_goals=[],
        investments=[],
        reserve_current=0,
        rules=rules,
    )
    assert result.reserve_added == 200_000   # 10% of 2,000,000
    assert result.status == "all_bills_clear"

def test_underfunded_prioritises_by_urgency():
    urgent = Bill(id="b1", amount=800_000, allocated_amount=0, days_until_due=1, ...)
    less_urgent = Bill(id="b2", amount=800_000, allocated_amount=0, days_until_due=25, ...)
    result = AllocationEngine.allocate(income=800_000, bills=[urgent, less_urgent], ...)
    # Urgent bill should get more (or all) of the income
    assert result.bills_allocations[0].bill_id == "b1"
    assert result.status == "underfunded"
```
