# OpenDur — Allocation Engine (LLM-Powered v3)

**Router:** `backend/routers/allocation.py` ("Allocation Router v3 (LLM-powered)")
**Decision service:** `backend/services/llm_allocation_service.py`
**Prompt + schema:** `backend/models/allocation_decision.py`
**Context builder:** `backend/services/context_builder.py`

> **This replaced the deterministic 8-step engine.** `backend/services/allocation_engine.py` (a pure, rule-based `AllocationEngine.allocate()` function with urgency scoring, proportional splits, and a hand-written state machine) still exists in the codebase but **no router calls it anymore**. It's dead code kept for reference/testing. The live path described below has Claude or GPT-4o make the *entire* allocation decision itself — amounts, reasoning, and status — rather than executing a formula.

---

## The Big Picture

```
Income received: UGX 2,500,000
        │
        ▼
┌──────────────────────────────────────────────────────────────┐
│ 1. Verify income record exists and isn't already allocated   │
│ 2. build_financial_context() — full Firestore snapshot        │
│ 3. LLMAllocationService.decide(ctx)                            │
│      → Claude claude-sonnet-4-6 (primary)                     │
│      → GPT-4o (fallback if Claude fails)                      │
│      → returns a complete AllocationDecision JSON              │
│ 4. Validate: bills + savings + investments + reserve           │
│    should equal declared income. If off by > UGX 100           │
│    (LLM arithmetic slip), auto-correct through the              │
│    "General Savings" container and append a warning            │
│ 5. One Firestore batch write: bills, savings_goals,             │
│    investments, wallet/reserve, allocations/{id}, income        │
│ 6. FCM push notification with the summary                       │
│ 7. Return the Flutter-ready result payload                       │
└──────────────────────────────────────────────────────────────┘
```

There is no separate "execution engine" step. The LLM's JSON response *is* the final allocation — the router's only job is to validate arithmetic, write it to Firestore, and shape the response for Flutter.

---

## Step 1 — Build the Financial Context

`context_builder.build_financial_context(uid, db, income_amount, income_source, income_currency)` assembles a `FinancialContext` dataclass by reading Firestore directly (no caching):

| Section | Source | Notes |
|---------|--------|-------|
| `bills` | `bills` where `isPaid == False` | Filtered in Python to `days_until_due ≤ 60` and not already fully allocated; sorted by `(days_until_due, -remaining)` |
| `savings_containers` | `savings_goals` ordered by `priority` | `_ensure_system_savings_containers()` seeds `emergency` and `general` documents if missing |
| `investments` | `investments` where `is_active == True` | Grouped into `lock_until_maturity` (`treasuryBonds`, `treasuryBills`), `toppable` (`fixedDeposit`, `unitTrust`, `mtnShares`, `airtelShares`, `moneyMarketFund`), or `ongoing_cashflow` (everything else — `realEstate`, `agribusiness`) |
| `reserve_balance` | `wallet/reserve` document | `{balance, last_updated}` — **not** the older `reserve_buffer` document |
| `avg_monthly_income` / `avg_monthly_bills` | `allocations` from the last 90 days | Simple average across all records in the window |
| `missed_bill_count` | `bills` where `timesLateLastYear > 0` | Firestore `.count()` aggregation query |
| `allocation_rules` | `users/{uid}.allocationRules` map | `savingsPct`, `investmentPct`, `reserveBufferEnabled`, `riskTolerance` |
| `past_decisions` | `chat_messages` where `decisionMade == True`, last 50 | Committed financial decisions the user made in chat — fed back into every future prompt so DUR stays consistent |

`build_allocation_prompt(ctx)` renders all of this into a single formatted user-message string, tagging each bill/goal/asset with an explicit `BILL_ID` / `CONTAINER_ID` / `ASSET_ID` the LLM is instructed to echo back verbatim (never invent an ID).

---

## Step 2 — The LLM Decides Everything

`LLMAllocationService.decide(ctx)`:

1. Picks the primary provider from `AI_MODEL` (defaults to `claude-sonnet-4-6` if `"claude"` appears in the setting, else OpenAI).
2. Calls the primary with `ALLOCATION_SYSTEM_PROMPT` (below) as the system message and the rendered context as the user message.
3. Strips any ```` ```json ```` code fences, parses the JSON, tags `model_used` and `engine: "llm"`, and constructs an `AllocationDecision` Pydantic model.
4. On any exception (network, JSON parse, validation), retries once against the other provider. If both fail, raises — the router returns HTTP 500.

### System prompt principles (`ALLOCATION_SYSTEM_PROMPT`)

The prompt explicitly tells the model **not** to act like a calculator:

- **Bills first, always** — but "bills first" isn't "bills only"; balance urgency against long-term health.
- **Urgency ≠ just due date** — a bill due in 8 days with a history of late payment should be weighted higher than its due date alone suggests.
- **Consequences matter** — missing rent outweighs missing a streaming subscription regardless of amount.
- **Emergency fund is sacred** — if it's below one month of expenses, *all* post-bills surplus goes there and investments are skipped this cycle.
- **Reserve buffer is a judgement call** — when all bills are fully funded, the model decides how much to quietly set aside based on income regularity and how far away the next bills are, not a fixed percentage.
- **Investments are suggestions, never transfers** — the app can't move money into a brokerage. For lock-until-maturity assets it adds to a buffer; for toppable assets it suggests a top-up; for ongoing-cashflow assets (real estate, agribusiness) it suggests an injection.
- **Every line item needs a `reason`** — shown to the user, builds trust.
- **UGX formatting** — commas, no decimals.

### Required JSON shape

```
{
  total_income, total_allocated, unallocated,
  bills: [{ bill_id, bill_name, amount, bill_amount, new_allocated_total,
            progress_pct, is_fully_funded, reason }],
  savings: [{ container_id, container_name, amount, new_total,
              target, progress_pct, reason }],
  investments: [{ asset_id, asset_name, asset_type, asset_group, amount,
                  action, new_buffer_total, user_action_required, reason }],
  reserve_amount, new_reserve_total,
  reasoning, ai_message, warnings: [...],
  status, engine: "llm", model_used
}
```

`status` ∈ `ok | underfunded | emergency_mode | all_bills_clear | surplus | success | error`.
`investments[].action` ∈ `add_to_buffer | top_up | cashflow_injection | buy | cashflow`.

Pydantic validators in `models/allocation_decision.py` coerce common LLM mistakes: `null` → `0.0` for `target`/`progress_pct`/`new_buffer_total`, and a stray `true`/`false` for `user_action_required` gets turned into a sentence.

---

## Step 3 — Arithmetic Validation & Auto-Correction

Claude/GPT-4o occasionally produce totals that don't sum to the declared income. The router (`routers/allocation.py`) recomputes:

```python
actual_total = bills_sum + savings_sum + investments_sum + decision.reserve_amount
discrepancy = declared_income - actual_total
```

If `abs(discrepancy) > 100` (UGX), the router finds the `general` savings container in the decision and absorbs the difference there (adding or subtracting), then appends a warning:

> "Allocation auto-corrected: UGX 45,230 added to General Savings to ensure full income is allocated."

This is a pure post-processing safety net — it never touches bills or the emergency fund, only the catch-all container.

---

## Step 4 — Firestore Batch Write

One atomic `db.batch()` covers:

| Write | Effect |
|-------|--------|
| `bills/{bill_id}` × N | `allocatedAmount = new_allocated_total`, `isPaid = is_fully_funded` |
| `savings_goals/{container_id}` × N | `currentAmount = new_total` |
| `investments/{asset_id}` (only `action == "add_to_buffer"`, only if the doc already exists) | `allocationBuffer = new_buffer_total` |
| `wallet/reserve` (merge) | `balance = new_reserve_total` |
| `allocations/{alloc_id}` | Full decision snapshot — `bills_detail`, `savings_detail`, `investment_detail`, `reasoning`, `model_used`, etc. |
| `income/{income_id}` | `isAllocated = true`, `allocationId = alloc_id` |

If the LLM suggests an investment top-up for an asset ID that doesn't exist yet in Firestore, that write is skipped (logged, not an error) — the suggestion still appears in the response for the user to act on manually.

---

## Allocation Locks — Self-Imposed Financial Discipline

A completed allocation can be locked so the user can't second-guess their own budget under momentary temptation.

```
POST /allocation/{alloc_id}/lock            body: { "days": 7 | 14 | 30 }
  → allocations/{alloc_id}.lockUntil = now + days
  → overrideAttempts reset to 0

POST /allocation/{alloc_id}/unlock-request  (no body)
  → overrideAttempts += 1
  → returns { allowed: bool, override_attempts: int, friction_message: str }
```

Friction escalates with each attempt — this is intentional design, not a bug:

| Attempt | `allowed` | Message |
|---------|-----------|---------|
| 1 | `true` | "Are you sure? You set this lock yourself to stay disciplined." |
| 2 | `false` | "Second attempt. Your past self set this lock for a reason. No." |
| 3 | `false` | "Third attempt. Dur is not helping you undo your own financial discipline." |
| 4 | `false` | "Fourth attempt. Wait until the lock expires — you chose this." |
| 5+ | `false` | "Access refused. You have attempted to override your financial lock 5 or more times. Dur will not assist. Wait until the lock expires." |

Only attempt 1 ever returns `allowed: true`, and even then the caller (Flutter) is expected to show it as a confirmation prompt, not an automatic unlock — the endpoint itself never mutates `lockUntil` on an "allowed" response.

---

## Chat-Triggered Allocation

`POST /assistant/chat` can also trigger a full allocation mid-conversation. When DUR's reply includes an `allocate` action (e.g. the user says "put my 500k salary through the usual split"), `routers/assistant.py::_execute_allocate_action()` runs the identical `build_financial_context` → `LLMAllocationService.decide()` → discrepancy-correction → batch-write pipeline described above, writing to `allocations/{new_id}` with `source: "chat"` and a `chat_reason` field instead of an `income_id`. This is the same engine, just a second entry point.

---

## Auxiliary Routes

| Route | Behaviour |
|-------|-----------|
| `GET /allocation/reserve` | `{"balance": <wallet/reserve.balance>}` |
| `DELETE /allocation/reserve` | Manual override — zeroes the reserve buffer |
| `GET /allocation/history?limit=20` | Last N `allocations` records, newest first, including `lockUntil`/`overrideAttempts` |

---

## Example `ai_message` Output

`underfunded`:
> "UGX 1,200,000 received. Your bills total more than this — I've prioritised NWSC (due in 2 days) and UMEME (due in 5 days). Rent is only 60% funded. Add more income soon."

`emergency_mode`:
> "UGX 2,500,000 received. Your Emergency Fund is below one month's expenses. All available funds after bills have been directed there. Investment allocation paused."

`all_bills_clear`:
> "UGX 2,500,000 received. All current bills are fully funded. I've set aside UGX 250,000 as your reserve buffer (total: UGX 650,000). UGX 330,000 → Savings, UGX 247,500 → Investments."

`surplus`:
> "UGX 4,000,000 received — a strong month. All bills covered, savings and investments funded. UGX 1,850,000 remains unallocated as spending money."

---

## Why the Deterministic Engine Was Replaced

The original `AllocationEngine.allocate()` (still in `services/allocation_engine.py`) scored bills by a fixed urgency formula (`due_date_weight / days_until_due + amount_weight × remaining_share`) and split budgets proportionally — fast, testable, and fully deterministic, but blind to context a human advisor would weigh instinctively: a bill's *late-payment history*, whether a due date sits right before payday, or that a small subscription matters less than a large loan even at equal urgency scores. The v3 design moves that judgement into the LLM prompt itself and accepts the tradeoff — slower, non-deterministic, but closer to "what would a good financial advisor actually do." The old engine remains in the repo in case a deterministic fallback (no LLM available) is ever reintroduced, but as of this writing nothing calls it.

---

## Edge Cases

| Situation | Behaviour |
|-----------|-----------|
| Both Claude and GPT-4o fail | `POST /allocation/run` returns HTTP 500 with the combined error message |
| LLM totals don't sum to income | Auto-corrected via General Savings container (see Step 3) |
| LLM suggests an investment `asset_id` that doesn't exist | Firestore write for that investment is skipped; suggestion still returned to Flutter |
| Income already allocated (`isAllocated == true`) | HTTP 400, no LLM call made |
| Allocation is locked and user tries `/allocation/run` again | Not currently blocked at the router level — locking only gates the `/unlock-request` friction flow, it does not prevent a *new* allocation from being run |
| `general` container missing from the LLM's `savings` array | Discrepancy correction is skipped and a stale/incorrect total may persist — logged as a warning in the router console |
