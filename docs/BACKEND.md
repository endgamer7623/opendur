# OpenDur — Backend Reference

## Stack

| Component | Version |
|-----------|---------|
| Python | 3.12 |
| FastAPI | 0.111 |
| Uvicorn | 0.29 (ASGI server) |
| Pydantic | v2.7 |
| firebase-admin | 6.5 (Firestore + FCM + Auth) |
| anthropic | ≥0.49 (Claude — primary LLM) |
| openai | ≥1.55 (GPT-4o fallback LLM; also used as the OpenAI-compatible client for Mistral and Ollama) |
| elevenlabs | ≥1.0 (primary TTS) |
| APScheduler | 3.10 (background jobs) |
| httpx | 0.27 (async HTTP — AssemblyAI, sports feeds, rates, news) |
| rapidfuzz | ≥3.0 (evidence-to-bill fuzzy matching) |
| google-auth-oauthlib / google-api-python-client | Gmail OAuth + read-only inbox sync |
| playwright | ≥1.40 (browser automation for computer control) |
| python-dotenv | 1.0 |

---

## Entry Point — `main.py`

```
startup (lifespan):
  init_firebase()          → loads service account credentials
  scheduler.start()        → APScheduler background jobs

routers registered at /api/v1  (21 total):
  /auth           auth.py
  /income         income.py
  /bills          bills.py
  /savings        savings.py
  /investments    investments.py
  /allocation     allocation.py         (LLM-powered v3 — see ALLOCATION_ENGINE.md)
  /assistant      assistant.py          (chat, proactive insight, Tier-2 opinion)
  /settings       settings_router.py
  /trades         trading.py            (trading intelligence + trade log)
  /rates          rates.py
  /computer       computer.py           (Mode 0 computer control)
  /transcribe     transcribe.py         (AssemblyAI STT)
  /tts            tts.py                (ElevenLabs TTS)
  /news           news.py
  /insight        insight.py            (villain quote)
  /spotify        spotify_auth.py
  /health         health.py             (API status dots)
  /evidence       evidence.py           (Evidence & Reconciliation)
  /gmail          gmail_auth.py
  /sports         sports.py             (F1 / NBA)

health endpoints (no auth):
  GET /           → {"app": "OpenDur API", "version": "1.0.0", "status": "running", "docs": "/docs"}
  GET /health     → {"status": "healthy"}
  GET /docs       → Swagger UI (FastAPI auto-generated)
```

---

## Core

### `core/config.py`

Configuration is loaded from `backend/.env` via a Pydantic `Settings` model (all fields have safe defaults so the server boots with zero configuration — features that need a missing key degrade gracefully instead of crashing):

```python
class Settings(BaseSettings):
    firebase_project_id: str = "opendur-app"
    firebase_service_account_key: str = "./serviceAccountKey.json"

    openai_api_key: str = ""
    anthropic_api_key: str = ""
    elevenlabs_api_key: str = ""       # primary TTS
    assemblyai_api_key: str = ""       # primary (and only) STT
    ollama_base_url: str = "http://localhost:11434"
    ollama_model: str = "qwen2.5:7b"
    ollama_api_key: str = ""
    ollama_vision_model: str = "meta-llama/llama-4-scout-17b-16e-instruct"
    ai_model: str = "gpt-4o"

    mistral_api_key: str = ""          # Tier-2 opinion layer
    mistral_model: str = "mistral-medium-latest"
    enable_opinion_layer: bool = True

    spotify_client_id: str = ""
    spotify_client_secret: str = ""
    gmail_client_id: str = ""
    gmail_client_secret: str = ""

    secret_key: str = "dev-secret-key"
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

Every protected endpoint declares both as `Depends()`.

---

## API Endpoints

All endpoints require `Authorization: Bearer <Firebase ID token>` **except**: `/health`, `/health/apis`, `/news/*`, `/sports/*`, `/rates`, `/spotify/auth`, `/spotify/callback`, `/gmail/auth`, `/gmail/callback`, and `/gmail/status`.

---

### Auth — `/api/v1/auth`

| Method | Path | Description |
|--------|------|-------------|
| POST | `/auth/register` | Create user profile doc after first sign-in. Seeds system savings goals (Emergency Fund, General Savings). |
| POST | `/auth/login` | Validate token, return user profile. Upserts profile if missing. |
| GET | `/auth/me` | Return current user profile from `users/{uid}`. |
| PUT | `/auth/me` | Update profile fields (name, currency, monthlyExpenses). |
| POST | `/auth/fcm-token` | Save the device FCM token to `profile.fcmToken`. |

---

### Bills — `/api/v1/bills`

| Method | Path | Description |
|--------|------|-------------|
| GET | `/bills` | All bills, ordered by `nextDueDate` ascending |
| GET | `/bills/upcoming?days=30` | Unpaid bills due within N days |
| POST | `/bills` | Create a bill — also infers an initial `verificationState` and a `paymentMethodHint` |
| PATCH | `/bills/{id}` | Partial update |
| DELETE | `/bills/{id}` | Permanently delete |
| POST | `/bills/{id}/pay` | Mark paid. Recurring bills advance `nextDueDate` by frequency. Recomputes `verificationState`. |
| POST | `/bills/{id}/unpay` | Undo payment. Resets `verificationState` to `attested`. |
| POST | `/bills/auto-pay` | Batch mark bills as paid (called by scheduler). |
| GET | `/bills/underfunded-check` | Bills where `allocatedAmount < amount` and due within 7 days. |

**Firestore field mapping:**

| Firestore (camelCase) | Python model (snake_case) | Type |
|-----------------------|--------------------------|------|
| `isPaid` | `is_paid` | bool |
| `nextDueDate` | `next_due_date` | datetime |
| `allocatedAmount` | `allocated_amount` | float |
| `autoPay` | `auto_pay` | bool |
| `verificationState` | `verification_state` | `VerificationState` enum (default `attested`) |
| `expectedCounterparties` | `expected_counterparties` | `list[str]` — SMS/email sender strings that count as evidence for this bill; grown automatically when a user confirms an ambiguous [Evidence](#evidence--reconciliation--apiv1evidence) match |
| `createdAt` / `updatedAt` | `created_at` / `updated_at` | datetime |

See [Evidence & Reconciliation](#evidence--reconciliation--apiv1evidence) below for how `verificationState` gets set to `verified` automatically.

---

### Income — `/api/v1/income`

| Method | Path | Description |
|--------|------|-------------|
| GET | `/income` | List all income entries, newest first |
| GET | `/income/summary` | Total income grouped by month |
| POST | `/income` | Log a new income event |
| PATCH | `/income/{id}` | Update income record |
| DELETE | `/income/{id}` | Delete income record |

---

### Savings — `/api/v1/savings`

| Method | Path | Description |
|--------|------|-------------|
| GET | `/savings` | All savings goals, ordered by priority |
| POST | `/savings` | Create a new user-defined goal |
| PATCH | `/savings/{id}` | Update goal name, target, deadline, priority |
| DELETE | `/savings/{id}` | Delete a user goal. System goals (`isSystem=true`) cannot be deleted. |
| POST | `/savings/{id}/deposit` | Manually add funds (`currentAmount += amount`) |
| POST | `/savings/{id}/withdraw` | Withdraw (`currentAmount -= amount`, floor 0) |

**System containers** (auto-created by `context_builder._ensure_system_savings_containers`, doc IDs are fixed): `emergency` (Emergency Fund, priority 1), `general` (General Savings, priority 2, no target — also the discrepancy-absorption container for the allocation engine).

---

### Investments — `/api/v1/investments`

| Method | Path | Description |
|--------|------|-------------|
| GET | `/investments` | All investment assets |
| GET | `/investments/summary` | Portfolio summary (total value, capital, ROI%, by asset type) |
| POST | `/investments` | Add a new investment asset |
| PATCH | `/investments/{id}` | Update investment details |
| DELETE | `/investments/{id}` | Remove investment (sets `isActive: false`) |
| POST | `/investments/{id}/top-up` | Add capital to a toppable asset |

**Asset groups** (`services/context_builder.py`): `lock_until_maturity` (`treasuryBonds`, `treasuryBills`), `toppable` (`fixedDeposit`, `unitTrust`, `mtnShares`, `airtelShares`, `moneyMarketFund`), `ongoing_cashflow` (`realEstate`, `agribusiness`).

---

### Allocation — `/api/v1/allocation`

LLM-powered — Claude/GPT-4o decides the entire income split itself rather than executing a rules engine. Full detail (system prompt, decision schema, arithmetic auto-correction, Firestore write shape, self-imposed spending locks) is in **[ALLOCATION_ENGINE.md](ALLOCATION_ENGINE.md)**.

| Method | Path | Description |
|--------|------|-------------|
| POST | `/allocation/run` | Run the LLM allocation decision for an income event |
| GET | `/allocation/reserve` | Current `wallet/reserve` balance |
| DELETE | `/allocation/reserve` | Manually zero the reserve buffer |
| GET | `/allocation/history?limit=20` | Past allocation decisions, newest first |
| POST | `/allocation/{id}/lock` | Self-imposed 7/14/30-day spending lock (`{"days": 7}`) |
| POST | `/allocation/{id}/unlock-request` | Attempt to override a lock — escalating friction, only attempt 1 is `allowed` |

---

### Assistant — `/api/v1/assistant`

| Method | Path | Description |
|--------|------|-------------|
| POST | `/assistant/chat` | Send a message, get Dur's reply — can execute Firestore actions (see below) |
| GET | `/assistant/proactive?screen=` | 1–2 sentence numbers-based insight for one screen |
| POST | `/assistant/opinion` | Tier-2 Mistral Medium opinion, ≤41 words, TTS-ready |
| DELETE | `/assistant/history` | Clear all `chat_messages` for this user |

**Chat request:**
```json
{
  "message": "How much can I safely save this month?",
  "history": [{ "role": "user", "content": "Hi Dur" }],
  "financial_context": null
}
```
`financial_context` is an optional rich snapshot built client-side by Flutter; when present the backend skips its own Firestore reads and builds the system prompt straight from it (injecting live exchange rates from the backend cache if the client omitted them). When absent, the backend loads bills/goals/investments/last income from Firestore itself.

**Chat response:**
```json
{ "reply": "Based on your last income of UGX 2,500,000...", "actions": [] }
```

**Executable chat actions.** DUR's reply can embed a fenced JSON action block, which `_parse_actions()` extracts and the router executes synchronously against Firestore *before* responding:

| `type` | Effect |
|--------|--------|
| `create_bill` | Creates a bill (`isPaid: false`, `allocatedAmount: 0`) |
| `update_bill` | Updates fields on a bill found by name (exact, then substring match) |
| `delete_bill` | Deletes a bill found by name |
| `fund_bill` | Increments `allocatedAmount`; sets `isPaid: true` once fully funded |
| `create_income` | Logs an income entry |
| `create_savings_goal` | Creates a new goal |
| `deposit_to_savings` | Increments `currentAmount` on a goal found by name |
| `create_investment` | Adds a new investment asset |
| `allocate` | Runs the full LLM allocation pipeline (same as `POST /allocation/run`) and writes the batch — see [ALLOCATION_ENGINE.md](ALLOCATION_ENGINE.md#chat-triggered-allocation) |

Each executed action gets `payload["executed"] = True/False` (+ `error` on failure) so Flutter can render success/failure per action.

**Decision detection.** After responding, a background task (`_persist_with_detection`) calls Claude Haiku (`claude-haiku-4-5-20251001`, 200 max tokens, 4 s timeout, keyword-heuristic fallback if no Anthropic key) to classify whether the reply represents a committed financial decision (`decision_made`, `decision_type`, `decision_summary`, `context_tags`). Both the user and assistant messages are then persisted to `chat_messages/` with this metadata attached — later fed back into every allocation prompt as `past_decisions` so DUR stays consistent across sessions.

**Proactive insight** (`GET /assistant/proactive?screen=`): valid `screen` values are `dashboard`, `bills`, `savings`, `investments`, `income`, `chat`. Each loads a light, screen-specific Firestore snapshot (e.g. `bills` pulls the next 10 unpaid bills and overdue count) and asks Claude Haiku (120 max tokens, 5 s timeout) or `gpt-4o-mini` as fallback for a short insight. Returns a generic loading message on any failure — never a 500.

**Tier-2 opinion** (`POST /assistant/opinion`) — see [root README § Tier-2 Personality](../README.md#tier-2-personality--opinion-engine) for the full design. Reads `assets/persona_beliefs.json` and `assets/response_styles.json` (cached with `@lru_cache`, restart to reload), builds a mood-conditioned system prompt, and calls Mistral Medium via an OpenAI-compatible client pointed at `https://api.mistral.ai/v1`. Always returns a valid `{"opinion": "..."}` — empty string on timeout, disabled toggle, or missing key, never an exception.

---

### Settings — `/api/v1/settings`

| Method | Path | Description |
|--------|------|-------------|
| GET | `/settings` | `{currency, allocationRules, totalNetWorth}` from `users/{uid}` |
| PATCH | `/settings` | Update `currency` and/or `allocationRules` (only these two keys are writable) |

---

### Trading — `/api/v1/trades`

| Method | Path | Description |
|--------|------|-------------|
| GET | `/trades/stats` | Win/loss/streak summary |
| POST | `/trades/intel` | DUR Trading Intelligence signal (Claude + `web_search_20250305`) — **registered before `/{trade_id}`** to avoid FastAPI matching `"intel"` as a trade ID |
| GET | `/trades` | List trades |
| POST | `/trades` | Log a trade |
| POST | `/trades/analyze-csv` | Bulk import/analyse trades from a CSV upload |
| PATCH | `/trades/{trade_id}` | Update a trade (e.g. record exit/outcome) |
| DELETE | `/trades/{trade_id}` | Delete a trade |

`call_trading_llm()` — see [root README § DUR Trading Intelligence](../README.md#dur-trading-intelligence-post-tradesintel).

---

### Rates — `/api/v1/rates`

`GET /rates` — live USD/EUR/JPY → UGX rates. Primary source DFCU bank rates (`services/dfcu_rates_service.py`), falls back to `open.er-api.com`. No auth required.

---

### News — `/api/v1/news`

`GET /news/headlines?limit=12` — 12 headlines across 7 categories, 15-minute in-process cache. See [root README § News Backend](../README.md) and [ARCHITECTURE.md](ARCHITECTURE.md#news-image-pipeline) for the image-resolution pipeline. No auth required.

---

### Insight — `/api/v1/insight`

`GET /insight/villain-quote` — daily villain/antihero quote. Ollama-generated once per day and cached in-process; falls back to a hardcoded 30-quote rotation keyed to day-of-year if Ollama is unavailable. No auth required.

---

### Spotify — `/api/v1/spotify`

| Method | Path | Description |
|--------|------|-------------|
| GET | `/spotify/auth` | Dual-role: starts the OAuth flow, or (with `?code=`) completes it and saves `backend/.spotify_token.json` |
| GET | `/spotify/status` | `{"authorized": true/false}` |

See [root README § Spotify Integration](../README.md#spotify-integration).

---

### Computer — `/api/v1/computer`

| Method | Path | Description |
|--------|------|-------------|
| POST | `/computer/chat` | Mode 0 computer-control chat — see [root README § DUR AI Assistant (Computer Control)](../README.md#dur-ai-assistant-computer-control) |
| GET | `/computer/info` | CPU / RAM / disk / uptime |

`call_mode0_llm()` in `services/mode0_assistant.py` races Claude (30 tools, 12 iterations) against Ollama (16 slim tools, 4 iterations), each under a 25 s `asyncio.wait_for` — first complete loop wins.

---

### Transcribe — `/api/v1/transcribe` (AssemblyAI STT)

| Method | Path | Description |
|--------|------|-------------|
| POST | `/transcribe/audio` | WAV upload → transcript via AssemblyAI. Returns `{"text": "", "engine": "assemblyai"}` (not an error) when the key is missing, blocked, or the transcript is filler noise. |
| GET | `/transcribe/quota` | Shared monthly STT/TTS quota status |

**AssemblyAI is the app's sole STT provider** — there is no local Whisper/Gemini fallback (both `services/whisper_service.py` and `services/google_ai_service.py` have been removed from the codebase). `services/assemblyai_service.py` uploads raw bytes (`POST /v2/upload`), requests a transcript (`POST /v2/transcript`), and polls `GET /v2/transcript/{id}` every 0.4 s up to a 30 s timeout. A backstop regex (`_FILLER_RE`) filters pure filler transcripts (`um`, `uh`, `hmm`, `ah`, `oh`, `er`, with repetition) server-side so they don't consume a quota unit — the Flutter client owns the primary word-count judgment via `voice_service.dart::_isMeaningfulTranscript`. A 401/quota/insufficient error calls `quota_service.mark_assemblyai_exhausted()`, which blocks further attempts (and turns the `/health/apis` dot yellow) until the backend restarts.

---

### TTS — `/api/v1/tts` (ElevenLabs)

| Method | Path | Description |
|--------|------|-------------|
| POST | `/tts/speak` | `{text, mood_band}` → cloud audio or a local-fallback signal |
| GET | `/tts/quota` | Shared monthly STT/TTS quota status |

**Priority chain:** ElevenLabs ("jessica" voice, MP3) → local `flutter_tts` on the client. Response shape:

```json
{ "use_local": false, "audio_base64": "...", "audio_format": "mp3", "engine": "elevenlabs", "mood_band": "neutral" }
```
or, on ElevenLabs failure/quota:
```json
{ "use_local": true, "engine": "local", "mood_band": "neutral" }
```
A quota/limit error calls `quota_service.mark_elevenlabs_exhausted()`, same runtime-block pattern as STT.

**Shared quota tracker** (`services/quota_service.py`): 300 units/month (1 unit = 1 STT call), persisted to `backend/quota_state.json`, auto-resets on the 1st of each month. `level()` reports `generous` (>200 remaining) → `moderate` (>100) → `strict` (>20) → `critical`.

---

### Gmail — `/api/v1/gmail`

| Method | Path | Description |
|--------|------|-------------|
| GET | `/gmail/auth` | Redirect to Google's OAuth consent screen (`gmail.readonly` scope only) |
| GET | `/gmail/callback` | Handle the redirect, save tokens to `backend/.gmail_token.json` |
| GET | `/gmail/status` | `{"authorized": true/false}` |

Mirrors `spotify_auth.py`'s pattern exactly. See [root README § Gmail Integration](../README.md#gmail-integration). Feeds the [Evidence & Reconciliation](#evidence--reconciliation--apiv1evidence) layer's `sync_gmail()` call.

---

### Evidence & Reconciliation — `/api/v1/evidence`

DUR verifies bill payments against real transaction evidence instead of trusting a "mark as paid" checkbox. Full design in [root README § Evidence & Reconciliation Layer](../README.md#evidence--reconciliation-layer).

| Method | Path | Description |
|--------|------|-------------|
| POST | `/evidence/ingest` | `{body, account_hint?}` — parse a forwarded SMS transaction, normalise, and attempt to match it to an open bill |
| POST | `/evidence/sync/email` | Incremental Gmail sync for Netflix/Spotify receipts |
| GET | `/evidence/events?event_status=&bill_id=` | List evidence events (single-field Firestore query on `status`; `bill_id` filtered in Python) |
| POST | `/evidence/events/{id}/resolve` | `{action: "confirm_match"\|"reject"\|"ignore", bill_id?}` — manual resolution for ambiguous matches |
| GET | `/evidence/balances` | Latest known balance per `accountHint`, derived from the 200 most recent events |
| GET | `/evidence/reconciliation` | Verification-state counts across bills + ambiguous/unmatched event counts + balances |

**Pipeline** (`services/evidence/`):

```
sms_parser.py / email_channel.py   → raw parsed transaction(s)
normaliser.py                       → EvidenceEvent, upserted by dedupe_hash (idempotent)
matcher.py                          → rapidfuzz score against the user's open bills
  score ≥ AUTO_MATCH_THRESHOLD  → matching_actions.apply_match()   → bill verificationState = "verified"
  score ≥ AMBIGUOUS_THRESHOLD   → matching_actions.mark_ambiguous() → surfaced for manual resolution
  below both                     → status stays "unmatched"
```

`EvidenceEvent.make_dedupe_hash()` (`models/evidence_event.py`) hashes `uid | amount_cents | occurred_at⌊minute⌋ | reference | counterparty` with SHA-256 — the **document ID is this hash**, so the same transaction arriving via both SMS and Gmail within the same minute collapses into one Firestore document without a read-before-write.

**`confirm_match` on `/resolve`** also appends the event's counterparty string to the bill's `expectedCounterparties` array — a training signal that improves future auto-matching for that bill.

**`EvidenceStatus`**: `unmatched | matched | ambiguous | ignored`.
**`VerificationState`** (on the bill): `attested | evidence_pending | verified | drift_flagged | not_applicable`.

---

### Sports — `/api/v1/sports`

Public data, no auth, same caching pattern as `/news`.

| Method | Path | Description |
|--------|------|-------------|
| GET | `/sports/f1/standings?limit=6` | Driver standings via the Jolpi.ca Ergast mirror (tries current season, then 2025, then 2024). 1 h cache; serves stale cache rather than empty on a network failure. |
| GET | `/sports/nba/playoffs` | Current playoff series records, derived from the ESPN scoreboard API (`seasontype=3`, walked back up to 7 days to bridge off-days). 15 min cache. |
| GET | `/sports/nba/standings?limit=3` | Regular-season conference standings via the ESPN standings API. 30 min cache. |
| GET | `/sports/nba/data` | Auto-detects: returns playoffs if any series is active, otherwise regular-season standings. `{"mode": "playoffs"\|"standings", ...}` |

NBA.com's own CDN returns 403 to non-browser requests, hence the ESPN scoreboard workaround for playoff series (documented in-line in `sports.py` from the original debugging session).

---

### API Health — `/api/v1/health`

`GET /health/apis` — no auth, returns green/yellow/red for 8 services in a fixed display order (`claude, assemblyai, mistral, openai, elevenlabs, ollama, firebase, spotify`):

- **red** — key/credential missing entirely
- **yellow** — key present but currently blocked (a runtime credit/quota error was observed, or for Spotify: client ID configured but OAuth not completed)
- **green** — key present, no known issue

Backed by two in-memory (never persisted) trackers:
- `services/api_credit_tracker.py` — `mark_no_credits(api)` / `mark_success(api)` / `get_override(api)`, driven by `_is_credit_error()` heuristics on Claude/OpenAI exception messages (checks for phrases like `"credit balance"`, `"insufficient_quota"`)
- `services/quota_service.py` — the same block-flag pattern for AssemblyAI and ElevenLabs (`_assemblyai_blocked`, `_elevenlabs_blocked`)

Both reset automatically on backend restart — intentional, since credits may be topped up between restarts and a stale red/yellow dot would be worse than a brief re-check.

Ollama is checked differently depending on `OLLAMA_BASE_URL`: a `localhost`/`127.0.0.1` URL gets pinged directly (2 s timeout); a remote URL (e.g. Groq) is judged purely on whether `OLLAMA_API_KEY` is set. Firebase is checked via `firebase_admin.get_app()` succeeding without raising.

See [root README § API Health Monitor](../README.md#api-health-monitor) for the Flutter-side `ApiStatusWidget`.

---

## Services

### `services/context_builder.py`

Builds the `FinancialContext` sent to the LLM allocation service. See [ALLOCATION_ENGINE.md](ALLOCATION_ENGINE.md#step-1--build-the-financial-context) for the full field list.

### `services/llm_allocation_service.py`

Calls Claude (primary) or GPT-4o (fallback) to produce the full `AllocationDecision` JSON. See [ALLOCATION_ENGINE.md](ALLOCATION_ENGINE.md).

### `services/dur_assistant.py`

Orchestrates chat, computer-control, and trading LLM calls:

- `build_system_prompt(...)` — computes financial metrics and injects them into `DUR_SYSTEM_PROMPT`
- `call_llm(system_prompt, messages)` — parallel Claude/OpenAI/Ollama race with an optional judge pass (`ENABLE_JUDGE`, `JUDGE_MIN_CANDIDATES`) — see [root README § LLM Provider System](../README.md#llm-provider-system)
- `call_trading_llm(system, messages)` — Claude-only, `web_search_20250305` tool, max 6 iterations
- `_parse_actions(text)` — regex-extracts fenced JSON action blocks from a reply

### `services/mode0_assistant.py`

`call_mode0_llm()` — Claude (30 tools, 12 iterations) vs. Ollama (16 slim tools via `_OLLAMA_CORE_TOOLS`, 4 iterations), each under a 25 s `asyncio.wait_for`, first to finish wins.

### `services/allocation_engine.py`

The original deterministic 8-step rules engine. **No longer called by any router** — superseded by the LLM-powered `llm_allocation_service.py`. See [ALLOCATION_ENGINE.md § Why the Deterministic Engine Was Replaced](ALLOCATION_ENGINE.md#why-the-deterministic-engine-was-replaced).

### `services/notification_service.py`

```python
async def send_bill_reminder(uid, db, bill_name, amount, days_until_due): ...
async def send_underfunded_alert(uid, db, bill_name, amount, days_until_due): ...
async def send_allocation_summary(uid, db, total_income, bills_allocated, ...): ...
```
Reads `fcmToken` from `users/{uid}`, sends via `firebase_admin.messaging`.

### `services/scheduler.py`

```python
scheduler.add_job(daily_bill_reminders,  "cron", hour=8)
scheduler.add_job(auto_pay_bills,        "cron", hour=6)
scheduler.add_job(underfunded_check,     "cron", hour=9)
scheduler.add_job(sync_use_prices,       "cron", day_of_week="sun", hour=2)
```

### `services/evidence/`

`sms_parser.py`, `email_channel.py`, `normaliser.py`, `matcher.py`, `matching_actions.py` — see [Evidence & Reconciliation](#evidence--reconciliation--apiv1evidence) above.

### Other services

| File | Purpose |
|------|---------|
| `services/assemblyai_service.py` | STT (upload → transcript → poll) |
| `services/elevenlabs_service.py` | TTS synthesis |
| `services/quota_service.py` | Monthly STT/TTS budget + runtime block flags |
| `services/api_credit_tracker.py` | Runtime billing/quota override tracking for `/health/apis` |
| `services/ollama_service.py` | Ollama/OpenAI-compatible chat client + availability check |
| `services/spotify_api_service.py` | Spotify Web API search/playback + OAuth token refresh |
| `services/computer_service.py` | `launch_app`, `get_system_info`, screen capture, mouse/keyboard, window management |
| `services/browser_service.py` | Playwright browser automation tools |
| `services/bank_sync.py` | Bank statement / CSV ingestion helpers |
| `services/dfcu_rates_service.py` | DFCU bank exchange-rate scraping |
| `services/use_price_service.py` | Uganda Securities Exchange share-price sync |
| `services/fast_path_service.py` | No-LLM command shortcuts (Spotify, volume, brightness, reminders) |

---

## Models

### `models/bill.py`

```python
class Bill:
    id, name, amount, currency, frequency, next_due_date, is_paid, auto_pay,
    allocated_amount, reminder_days_before, category, notes,
    verification_state: VerificationState = VerificationState.attested,
    expected_counterparties: list[str],
    created_at, updated_at

    # Computed
    remaining, days_until_due, is_fully_allocated, is_overdue

    @classmethod
    def from_firestore(cls, doc_id, data) -> "Bill": ...
```

### `models/savings.py` / `models/investment.py`

Unchanged shape from the original design — see field tables in the Savings/Investments endpoint sections above.

### `models/evidence_event.py`

`EvidenceChannel` (`email | sms_auto | sms_forward | statement`), `EvidenceDirection` (`debit | credit`), `EvidenceStatus`, `VerificationState`, and the `EvidenceEvent` Pydantic model with `make_dedupe_hash()` / `from_firestore()` / `to_firestore()`. See [Evidence & Reconciliation](#evidence--reconciliation--apiv1evidence).

### `models/allocation_decision.py`

`AllocationDecision`, `BillAllocationDecision`, `SavingsAllocationDecision`, `InvestmentSuggestionDecision`, and `ALLOCATION_SYSTEM_PROMPT`. Full detail in [ALLOCATION_ENGINE.md](ALLOCATION_ENGINE.md).

---

## Error Responses

All errors follow FastAPI's default JSON format:

```json
{ "detail": "Human-readable error message" }
```

| HTTP Code | When |
|-----------|------|
| 400 | Bad request — missing fields, invalid values, income already allocated |
| 401 | Missing or invalid Firebase ID token |
| 403 | Resource belongs to a different user |
| 404 | Document not found in Firestore |
| 422 | Unparseable request body (e.g. SMS text with no transaction, unknown resolve action) |
| 500 | Unhandled server error — check console logs (heavily emoji-tagged, see [DEPLOYMENT.md](DEPLOYMENT.md#monitoring--logs)) |

---

## Environment Variables

See the [root README § Environment Variables](../README.md#environment-variables) for the full `.env` template. Summary of what gates which feature:

| Variable | Required for | Behaviour when absent |
|----------|---------------|------------------------|
| `FIREBASE_SERVICE_ACCOUNT_KEY` | Everything | Backend fails to start |
| `ANTHROPIC_API_KEY` / `OPENAI_API_KEY` | Assistant, allocation, trading intel | At least one required; features 500 if both missing |
| `ASSEMBLYAI_API_KEY` | Voice input | `/transcribe/audio` returns empty text, no error |
| `ELEVENLABS_API_KEY` | Cloud TTS voice | Falls back to local `flutter_tts` |
| `MISTRAL_API_KEY` | Tier-2 opinion layer | `/assistant/opinion` returns `{"opinion": ""}` |
| `SPOTIFY_CLIENT_ID/SECRET` | Spotify Web API playback | Falls back to GUI automation via `vision_click` |
| `GMAIL_CLIENT_ID/SECRET` | Evidence email sync | `/gmail/auth` returns a 503 explainer page |
| `OLLAMA_BASE_URL` / `OLLAMA_API_KEY` | Third LLM race candidate, computer-control fallback | That race candidate is simply absent — Claude/OpenAI still race |

---

## Running Locally

```bash
cd backend
python -m venv .venv
.venv\Scripts\Activate.ps1        # Windows PowerShell
# source .venv/bin/activate       # macOS / Linux

pip install -r requirements.txt
playwright install chromium
uvicorn main:app --reload --host 0.0.0.0 --port 8000
```

Swagger UI: [http://localhost:8000/docs](http://localhost:8000/docs)
ReDoc: [http://localhost:8000/redoc](http://localhost:8000/redoc)
