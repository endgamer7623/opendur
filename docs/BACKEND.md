# OpenDur — Backend Reference

## Stack

| Component | Version |
|-----------|---------|
| Python | 3.12 |
| FastAPI | 0.111 |
| Uvicorn | 0.29 (ASGI server) |
| Pydantic | v2.7 |
| firebase-admin | 6.5 (Firestore + FCM + Auth) |
| anthropic | 0.27 (Claude — primary LLM) |
| openai | 1.30 (GPT-4o — fallback LLM) |
| APScheduler | 3.10 (background jobs) |
| httpx | 0.27 (async HTTP) |
| python-dotenv | 1.0 |

---

## Entry Point — `main.py`

```
startup:
  init_firebase()          → loads service account credentials
  start_scheduler()        → registers all APScheduler jobs

routers registered at /api/v1:
  /auth           auth.py
  /bills          bills.py
  /savings        savings.py
  /investments    investments.py
  /income         income.py
  /allocation     allocation.py
  /assistant      assistant.py
  /settings       settings_router.py

health endpoints (no auth):
  GET /           → {"app": "OpenDur API", "status": "running"}
  GET /health     → {"status": "healthy"}
  GET /docs       → Swagger UI (FastAPI auto-generated)
```

---

## Core

### `core/config.py`

All configuration is loaded from environment variables via Pydantic `Settings`:

```python
class Settings(BaseSettings):
    firebase_project_id: str
    firebase_service_account_path: str = "./firebase-service-account.json"
    anthropic_api_key: str = ""
    openai_api_key: str = ""
    ai_model: str = "claude-sonnet-4-6"
    secret_key: str = ""
    environment: str = "development"
    allowed_origins: str = "http://localhost:3000"
```

Use `get_settings()` (cached with `@lru_cache`) wherever settings are needed.

### `core/dependencies.py`

FastAPI dependency injection:

```python
async def get_current_uid(authorization: str = Header(...)) -> str:
    """Verifies Firebase ID token. Raises 401 if invalid."""
    token = authorization.removeprefix("Bearer ")
    decoded = firebase_admin.auth.verify_id_token(token)
    return decoded["uid"]

def get_firestore() -> Client:
    """Returns the Firestore client singleton."""
    return firestore.client()
```

Every protected endpoint declares both as `Depends()`:

```python
@router.post("/example")
async def my_endpoint(
    uid: str = Depends(get_current_uid),
    db: Client = Depends(get_firestore),
):
    ...
```

---

## API Endpoints

All endpoints (except `/health` and `/`) require:
```
Authorization: Bearer <Firebase ID token>
Content-Type: application/json
```

---

### Auth — `/api/v1/auth`

| Method | Path | Description |
|--------|------|-------------|
| POST | `/auth/register` | Create user profile doc in Firestore after first sign-in. Creates system savings goals (Emergency Fund, General Savings). |
| POST | `/auth/login` | Validate token, return user profile. Upserts profile if missing. |
| GET | `/auth/me` | Return current user profile from `users/{uid}/profile`. |
| PUT | `/auth/me` | Update profile fields (name, currency, monthlyExpenses). |
| POST | `/auth/fcm-token` | Save the device FCM token to `profile.fcmToken`. Called on app launch. |

**Register request:**
```json
{ "name": "Calvin", "currency": "UGX" }
```

**Profile response:**
```json
{
  "uid": "abc123",
  "name": "Calvin",
  "email": "calvin@example.com",
  "currency": "UGX",
  "monthlyExpenses": 0,
  "allocationRules": {
    "savingsPct": 20,
    "investmentPct": 15,
    "reserveBufferPct": 10,
    "billWindowDays": 30,
    "autoAllocate": false
  },
  "createdAt": "2025-01-15T09:00:00Z"
}
```

---

### Bills — `/api/v1/bills`

| Method | Path | Description |
|--------|------|-------------|
| GET | `/bills` | All bills, ordered by `nextDueDate` ascending |
| GET | `/bills/upcoming?days=30` | Unpaid bills due within N days |
| POST | `/bills` | Create a new bill |
| PATCH | `/bills/{id}` | Update bill fields (partial update) |
| DELETE | `/bills/{id}` | Permanently delete a bill |
| POST | `/bills/{id}/pay` | Mark paid. If recurring, advances `nextDueDate` by frequency. Resets `allocatedAmount` to 0. |
| POST | `/bills/{id}/unpay` | Undo payment. Sets `isPaid = false`. |
| POST | `/bills/auto-pay` | Batch mark bills as paid (called by scheduler). |
| GET | `/bills/underfunded-check` | Bills where `allocatedAmount < amount` and due within 7 days. |

**Create bill request:**
```json
{
  "name": "UMEME Electricity",
  "amount": 85000,
  "currency": "UGX",
  "frequency": "monthly",
  "nextDueDate": "2025-02-01T00:00:00Z",
  "autoPay": false,
  "reminderDaysBefore": 3,
  "category": "utilities",
  "notes": ""
}
```

**Bill frequencies:**
`daily` | `weekly` | `biweekly` | `monthly` | `quarterly` | `annual` | `once`

**Bill categories:**
`housing` | `utilities` | `transport` | `food` | `health` | `education` | `insurance` | `entertainment` | `subscriptions` | `other`

**Firestore field mapping:**

| Firestore (camelCase) | Python model (snake_case) | Type |
|-----------------------|--------------------------|------|
| `isPaid` | `is_paid` | bool |
| `nextDueDate` | `next_due_date` | datetime |
| `allocatedAmount` | `allocated_amount` | float |
| `autoPay` | `auto_pay` | bool |
| `reminderDaysBefore` | `reminder_days_before` | int |
| `createdAt` | `created_at` | datetime |
| `updatedAt` | `updated_at` | datetime |

**Computed properties on the Python `Bill` model:**
```python
@property
def remaining(self) -> float:
    return max(0, self.amount - self.allocated_amount)

@property
def days_until_due(self) -> int:
    return (self.next_due_date - datetime.utcnow()).days

@property
def is_fully_allocated(self) -> bool:
    return self.allocated_amount >= self.amount

@property
def is_overdue(self) -> bool:
    return not self.is_paid and self.next_due_date < datetime.utcnow()
```

---

### Income — `/api/v1/income`

| Method | Path | Description |
|--------|------|-------------|
| GET | `/income` | List all income entries, newest first |
| GET | `/income/summary` | Total income grouped by month |
| POST | `/income` | Log a new income event |
| PATCH | `/income/{id}` | Update income record (amount, source, date) |
| DELETE | `/income/{id}` | Delete income record |

**Create income request:**
```json
{
  "source": "salary",
  "amount": 2500000,
  "currency": "UGX",
  "date": "2025-01-31T09:00:00Z",
  "isRecurring": true,
  "frequency": "monthly"
}
```

**Income sources:** `salary` | `freelance` | `business` | `rental` | `dividends` | `other`

---

### Savings — `/api/v1/savings`

| Method | Path | Description |
|--------|------|-------------|
| GET | `/savings` | All savings goals, ordered by priority |
| POST | `/savings` | Create a new user-defined goal |
| PATCH | `/savings/{id}` | Update goal name, target, deadline, priority |
| DELETE | `/savings/{id}` | Delete a user goal. System goals (`isSystem=true`) cannot be deleted. |
| POST | `/savings/{id}/deposit` | Manually add funds to a goal (`currentAmount += amount`) |
| POST | `/savings/{id}/withdraw` | Withdraw from goal (`currentAmount -= amount`, floor 0) |

**Create savings goal request:**
```json
{
  "name": "New Laptop",
  "emoji": "💻",
  "targetAmount": 2500000,
  "currency": "UGX",
  "deadline": "2025-06-30T00:00:00Z",
  "priority": 3
}
```

**System goals** (created on registration, cannot be deleted):
- 🛡️ **Emergency Fund** — `isSystem: true`, `priority: 1`. Target = `monthlyExpenses × 3`.
- 💼 **General Savings** — `isSystem: true`, `priority: 2`, `targetAmount: 0` (no cap).

**Firestore field mapping:**

| Firestore | Python | Type |
|-----------|--------|------|
| `targetAmount` | `target_amount` | float |
| `currentAmount` | `current_amount` | float |
| `isSystem` | `is_system` | bool |

---

### Investments — `/api/v1/investments`

| Method | Path | Description |
|--------|------|-------------|
| GET | `/investments` | All investment assets |
| GET | `/investments/summary` | Portfolio summary (total value, total capital, ROI%, by asset type) |
| POST | `/investments` | Add a new investment asset |
| PATCH | `/investments/{id}` | Update investment details |
| DELETE | `/investments/{id}` | Remove investment (sets `isActive: false`) |
| POST | `/investments/{id}/top-up` | Add capital to a toppable asset |

**Create investment request:**
```json
{
  "name": "Stanbic 91-Day T-Bill",
  "assetType": "treasuryBills",
  "institution": "Stanbic Bank",
  "capitalInvested": 1000000,
  "currentValue": 1000000,
  "currency": "UGX",
  "purchaseDate": "2025-01-15T00:00:00Z",
  "maturityDate": "2025-04-15T00:00:00Z",
  "targetAllocationPct": 30,
  "notes": "91-day rollover"
}
```

**Computed properties on `Investment` model:**
```python
@property
def roi_pct(self) -> float:
    if self.capital_invested == 0:
        return 0.0
    return ((self.current_value - self.capital_invested) / self.capital_invested) * 100

@property
def days_to_maturity(self) -> int | None:
    if self.maturity_date is None:
        return None
    return (self.maturity_date - datetime.utcnow()).days
```

**Portfolio summary response:**
```json
{
  "totalValue": 8400000,
  "totalCapital": 7800000,
  "totalRoiPct": 7.69,
  "byAssetType": {
    "treasuryBills": { "value": 4000000, "capital": 3800000, "roiPct": 5.26 },
    "moneyMarketFund": { "value": 2800000, "capital": 2600000, "roiPct": 7.69 }
  },
  "assets": [...]
}
```

---

### Allocation — `/api/v1/allocation`

| Method | Path | Description |
|--------|------|-------------|
| POST | `/allocation/run` | Run allocation for a specific income event |
| GET | `/allocation/history` | Past allocation results, newest first |
| GET | `/allocation/{id}` | Single allocation result by ID |

**Run allocation request:**
```json
{
  "income_id": "inc_abc123",
  "amount": 2500000,
  "currency": "UGX",
  "rules": {
    "savings_pct": 20,
    "investment_pct": 15,
    "reserve_buffer_pct": 10,
    "bill_window_days": 30
  }
}
```

**Internal flow:**
```
1. Validate income_id belongs to this uid and is not already allocated
2. Load from Firestore:
   - All unpaid bills (isPaid=false), Python-filtered by nextDueDate ≤ now+60d
   - All savings goals (ordered by priority)
   - All active investments (isActive=true)
   - reserve_buffer document
3. Build FinancialContext (context_builder.py)
4. Call LLM for allocation decision (llm_allocation_service.py)
5. Run AllocationEngine.allocate() (pure function)
6. Write results back to Firestore:
   - bills/{id}          allocatedAmount += allocation
   - savings_goals/{id}  currentAmount += allocation
   - investments/{id}    allocationBuffer = new_buffer
   - reserve_buffer      amount = new_total
   - income/{id}         isAllocated = true, allocationId = new_id
   - allocations/{id}    full AllocationResult snapshot
7. Return AllocationResult
```

**Allocation result response:**
```json
{
  "id": "alloc_xyz",
  "totalIncome": 2500000,
  "currency": "UGX",
  "billsAllocated": 850000,
  "savingsAllocated": 330000,
  "investmentsAllocated": 247500,
  "reserveAdded": 107250,
  "newReserveTotal": 357250,
  "unallocated": 965250,
  "status": "ok",
  "warnings": [],
  "aiMessage": "UGX 2,500,000 received. All current bills are funded. I've quietly set aside UGX 107,250 as your reserve buffer (total: UGX 357,250). UGX 330,000 → Savings, UGX 247,500 → Investments.",
  "billsBreakdown": [
    { "billId": "bill_1", "name": "Rent", "amountAdded": 700000, "newAllocated": 700000, "isFullyFunded": true }
  ],
  "savingsBreakdown": [
    { "goalId": "goal_emergency", "name": "Emergency Fund", "amountAdded": 200000 }
  ],
  "investmentSuggestions": [
    { "investmentId": "inv_1", "name": "T-Bill", "action": "add_to_buffer", "amount": 150000 }
  ],
  "engineVersion": "2.0",
  "createdAt": "2025-01-31T09:15:00Z"
}
```

**Allocation status codes:**

| Status | Condition |
|--------|-----------|
| `underfunded` | Income couldn't cover all active bills |
| `emergency_mode` | Emergency fund below 1-month expense threshold |
| `all_bills_clear` | All bills fully funded, normal distribution applied |
| `surplus` | All bills funded + unallocated > 30% of income |
| `ok` | Normal split, no special conditions |

---

### AI Assistant — `/api/v1/assistant`

| Method | Path | Description |
|--------|------|-------------|
| POST | `/assistant/chat` | Send a message, get Dur's reply |
| DELETE | `/assistant/history` | Clear all chat messages for this user |

**Chat request:**
```json
{
  "message": "How much can I safely save this month?",
  "history": [
    { "role": "user", "content": "Hi Dur" },
    { "role": "assistant", "content": "Hi! How can I help you today?" }
  ]
}
```

**Chat response:**
```json
{
  "reply": "Based on your last income of UGX 2,500,000 and your 3 upcoming bills totalling UGX 850,000...",
  "actions": []
}
```

**Actions** are returned when Dur detects a request to create a reminder or calendar event. The reply will contain an embedded JSON block:
````
```json
{"action": "create_reminder", "title": "Pay UMEME", "date": "2025-02-01"}
```
````
The backend parses this and returns:
```json
{
  "actions": [
    { "type": "create_reminder", "payload": { "title": "Pay UMEME", "date": "2025-02-01" } }
  ]
}
```

**Internal processing (see `services/dur_assistant.py`):**
1. Load bills, savings goals, investments, latest income from Firestore
2. `build_system_prompt()` — compute all financial metrics and inject into `DUR_SYSTEM_PROMPT` template
3. `call_llm()` — send system prompt + message history to Claude (`claude-sonnet-4-6`), max 800 tokens
4. `_parse_actions()` — regex scan for embedded JSON action blocks
5. Persist user + assistant messages to `chat_messages/`
6. Return `ChatResponse`

**Context window:** Last 10 messages from `history` are sent to the LLM.

---

### Settings — `/api/v1/settings`

| Method | Path | Description |
|--------|------|-------------|
| GET | `/settings` | Get user preferences |
| PUT | `/settings` | Update preferences |

**Settings request:**
```json
{
  "currency": "UGX",
  "monthlyExpenses": 800000,
  "allocationRules": {
    "savingsPct": 25,
    "investmentPct": 20,
    "reserveBufferPct": 10,
    "billWindowDays": 30,
    "autoAllocate": true
  },
  "notifications": {
    "billReminders": true,
    "reminderDaysBefore": 3,
    "allocationSummary": true
  }
}
```

---

## Services

### `services/context_builder.py`

Builds a `FinancialContext` object by reading all Firestore collections for a given `uid`. Used by the allocation service and (separately) the assistant service.

```python
FinancialContext(
    uid: str,
    bills: list[Bill],              # unpaid, due within bill_window_days
    savings_goals: list[SavingsGoal],
    investments: list[Investment],   # isActive=true only
    reserve_current: float,
    last_income_amount: float,
    last_income_date: str,
    monthly_expenses: float,
    allocation_rules: AllocationRules,
)
```

### `services/llm_allocation_service.py`

Calls the configured LLM to generate a structured `AllocationDecision`.

```python
async def get_allocation_decision(
    context: FinancialContext,
) -> AllocationDecision:
    # 1. Build a detailed financial snapshot prompt
    # 2. Call Claude claude-sonnet-4-6 (primary)
    # 3. Parse the JSON decision from the response
    # 4. Fall back to GPT-4o if Claude fails
    # 5. Fall back to rule-based defaults if both fail
```

### `services/dur_assistant.py`

Orchestrates the AI chat pipeline.

```python
def build_system_prompt(bills, savings_goals, investments, ...) -> str:
    # Computes: bills_balance, savings_pct, investment_total, net_worth
    # Formats: upcoming bills list, overdue bills, maturing investments
    # Injects all values into DUR_SYSTEM_PROMPT template
    # Prints detailed emoji debug logs at each step

async def call_llm(system_prompt, messages) -> tuple[str, list[dict]]:
    # Tries Anthropic → OpenAI → offline fallback
    # Logs: model used, latency (ms), token counts, reply preview

def _parse_actions(text) -> list[dict]:
    # Regex: r"```(?:json)?\s*(\{.*?\})\s*```"
    # Extracts dicts with "action" key
    # Logs: match count, parse result per match
```

### `services/allocation_engine.py`

Pure 8-step allocation function. See [ALLOCATION_ENGINE.md](ALLOCATION_ENGINE.md) for the full algorithm.

### `services/notification_service.py`

```python
async def send_bill_reminder(uid, db, bill_name, amount, days_until_due):
    # Fetch fcmToken from users/{uid}/profile
    # Build FCM message: "Your bill '{bill_name}' of UGX {amount} is due in {days} days"
    # firebase_admin.messaging.send()

async def send_underfunded_alert(uid, db, bill_name, amount, days_until_due):
    # Same pattern, different message body
```

### `services/scheduler.py`

```python
scheduler = BackgroundScheduler()

# Registered jobs:
scheduler.add_job(daily_bill_reminders,  "cron", hour=8)
scheduler.add_job(auto_pay_bills,        "cron", hour=6)
scheduler.add_job(underfunded_check,     "cron", hour=9)
scheduler.add_job(sync_use_prices,       "cron", day_of_week="sun", hour=2)
```

---

## Models

### `models/bill.py`

```python
class Bill:
    id: str
    name: str
    amount: float
    currency: str
    frequency: str
    next_due_date: datetime
    is_paid: bool
    auto_pay: bool
    allocated_amount: float
    reminder_days_before: int
    category: str
    notes: str
    created_at: datetime
    updated_at: datetime

    # Computed
    remaining: float
    days_until_due: int
    is_fully_allocated: bool
    is_overdue: bool

    @classmethod
    def from_firestore(cls, doc_id, data) -> "Bill": ...
```

### `models/savings.py`

```python
class SavingsGoal:
    id: str
    name: str
    emoji: str
    target_amount: float      # 0 = no cap (General Savings)
    current_amount: float
    deadline: datetime | None
    is_system: bool
    priority: int
    created_at: datetime

    # Computed
    remaining_to_target: float
    progress_pct: float
    is_completed: bool

    @classmethod
    def from_firestore(cls, doc_id, data) -> "SavingsGoal": ...
```

### `models/investment.py`

```python
class Investment:
    id: str
    name: str
    asset_type: AssetType     # Enum
    institution: str
    capital_invested: float
    current_value: float
    allocation_buffer: float
    target_allocation_pct: float
    currency: str
    purchase_date: datetime
    maturity_date: datetime | None
    notes: str
    is_active: bool

    # Computed
    roi_pct: float
    days_to_maturity: int | None
    is_lock_type: bool        # True for treasuryBills, treasuryBonds

    @classmethod
    def from_firestore(cls, doc_id, data) -> "Investment": ...
```

### `models/allocation_decision.py`

The structured output schema that the LLM must produce:

```python
class BillAllocationDecision(BaseModel):
    bill_id: str
    amount: float
    reasoning: str

class SavingsAllocationDecision(BaseModel):
    goal_id: str
    amount: float

class InvestmentSuggestionDecision(BaseModel):
    investment_id: str
    action: Literal["top_up", "add_to_buffer"]
    amount: float

class AllocationDecision(BaseModel):
    bills: list[BillAllocationDecision]
    savings: list[SavingsAllocationDecision]
    investments: list[InvestmentSuggestionDecision]
    reserve_addition: float
    status: str
    ai_message: str
    warnings: list[str]
```

---

## Error Responses

All errors follow FastAPI's default JSON format:

```json
{ "detail": "Human-readable error message" }
```

| HTTP Code | When |
|-----------|------|
| 400 | Bad request — missing fields, invalid values |
| 401 | Missing or invalid Firebase ID token |
| 403 | Resource belongs to a different user |
| 404 | Document not found in Firestore |
| 409 | Conflict — e.g. income already allocated |
| 500 | Unhandled server error (check logs) |

---

## Environment Variables

| Variable | Required | Default | Description |
|----------|----------|---------|-------------|
| `FIREBASE_SERVICE_ACCOUNT_PATH` | Yes | — | Path to service account JSON |
| `ANTHROPIC_API_KEY` | Yes* | `""` | Claude API key (primary LLM) |
| `OPENAI_API_KEY` | Yes* | `""` | OpenAI key (fallback LLM) |
| `ALLOWED_ORIGINS` | Yes | — | Comma-separated CORS origins |
| `ENVIRONMENT` | No | `development` | `development` or `production` |
| `SECRET_KEY` | No | — | App secret (JWT signing if needed) |

*At least one LLM key is required for allocation and assistant features.

---

## Running Locally

```bash
cd backend
python -m venv .venv
.venv\Scripts\Activate.ps1        # Windows PowerShell
# source .venv/bin/activate       # macOS / Linux

pip install -r requirements.txt
uvicorn main:app --reload --host 0.0.0.0 --port 8000
```

Swagger UI: [http://localhost:8000/docs](http://localhost:8000/docs)  
ReDoc: [http://localhost:8000/redoc](http://localhost:8000/redoc)
