# OpenDur

> **Your money. Your future. On autopilot.**

OpenDur is a Windows-first personal finance OS with an always-on-top sidebar, a voice-controlled AI computer assistant (DUR), financial tracking across bills, savings, and investments, an evidence-based bill reconciliation layer, live trading intelligence, and a live-sports/news slideshow. It runs as a 280×520 frameless overlay anchored to the left edge of the screen.

---

## Table of Contents

- [Architecture Overview](#architecture-overview)
- [Runtime Layers](#runtime-layers)
- [Flutter App Setup](#flutter-app-setup)
- [Backend Setup](#backend-setup)
- [Environment Variables](#environment-variables)
- [Spotify Integration](#spotify-integration)
- [Gmail Integration](#gmail-integration)
- [Features](#features)
  - [Sidebar (Unified Screen)](#sidebar-unified-screen)
  - [Finance Panel](#finance-panel)
  - [Voice Pipeline](#voice-pipeline)
  - [DUR AI Assistant (Computer Control)](#dur-ai-assistant-computer-control)
  - [DUR Financial Assistant](#dur-financial-assistant)
  - [Allocation Engine (LLM-Powered v3)](#allocation-engine-llm-powered-v3)
  - [Evidence & Reconciliation Layer](#evidence--reconciliation-layer)
  - [Tier-2 Personality — Opinion Engine](#tier-2-personality--opinion-engine)
  - [Trading Intelligence](#trading-intelligence)
  - [API Health Monitor](#api-health-monitor)
- [LLM Provider System](#llm-provider-system)
- [Speech & Voice Providers](#speech--voice-providers)
- [API Reference](#api-reference)
- [Firestore Data Model](#firestore-data-model)
- [Window Lifecycle](#window-lifecycle)
- [Code Generation](#code-generation)
- [Key Conventions](#key-conventions)

---

## Architecture Overview

```
┌─────────────────────────────────────────────────────────┐
│  Flutter App  (Windows, Android, iOS)                   │
│  ┌────────────────────┐  ┌──────────────────────────┐  │
│  │  UnifiedScreen     │  │  FinancePanelOverlay      │  │
│  │  280×520 sidebar   │  │  390×844, 6-tab shell     │  │
│  └────────────────────┘  └──────────────────────────┘  │
│         │  Firebase SDK (real-time Firestore)            │
│         │  Dio HTTP → Bearer JWT                         │
└─────────┼───────────────────────────────────────────────┘
          │
┌─────────▼───────────────────────────────────────────────┐
│  FastAPI Backend  (Python 3.12, port 8000)               │
│  /api/v1/{auth, bills, savings, investments, income,     │
│           allocation, assistant, trading, computer,      │
│           transcribe, tts, news, rates, insight,         │
│           spotify, gmail, evidence, sports, health}       │
│                                                          │
│  LLM race: Claude ──┬── OpenAI ──┬── Ollama              │
│  Judge synthesises  └────────────┘  (parallel start)    │
│  Tier-2 opinions: Mistral Medium (OpenAI-compatible)     │
│                                                          │
│  firebase-admin SDK → Firestore writes                   │
└─────────────────────────────────────────────────────────┘
          │
┌─────────▼───────────────────────────────────────────────┐
│  Google Firebase                                         │
│  Firestore (real-time DB)  ·  Auth  ·  FCM (push)       │
└─────────────────────────────────────────────────────────┘
```

---

## Runtime Layers

| Layer | Stack |
|-------|-------|
| Flutter app | Dart 3 / Flutter 3.11+ / Riverpod 2 |
| FastAPI backend | Python 3.12 / FastAPI 0.111 / Pydantic v2 |
| Google Firebase | Firestore + Auth + FCM |

---

## Flutter App Setup

### Prerequisites

- Flutter SDK ≥ 3.11.5 / Dart SDK ≥ 3.11.5
- **Windows:** Visual Studio Build Tools with C++ workload (`webview_windows`, `window_manager`, `record` are C++ plugins)
- Firebase project with `google-services.json` (Android) and `GoogleService-Info.plist` (iOS)

### Install and run

```bash
# Install dependencies
flutter pub get

# Generate Freezed models, Riverpod providers, JSON serializers
flutter pub run build_runner build --delete-conflicting-outputs

# Windows — COLD BUILD required on first run or after any C++ plugin change
flutter clean && flutter run -d windows

# Windows — hot restart after first successful cold build (no native changes)
flutter run -d windows

# Android emulator
flutter run -d emulator-5554

# Physical device with a custom backend URL
flutter run --dart-define=API_BASE_URL=http://192.168.x.x:8000/api/v1
```

> **Cold build requirement:** `webview_windows`, `window_manager`, `record`, and the custom `opendur/window_layer` MethodChannel are all C++ plugins. Any change to `.cpp`/`.h` files in `windows/runner/` requires `flutter clean && flutter run`. Hot restart is safe after the first build.

### Key dependencies

| Package | Purpose |
|---------|---------|
| `flutter_riverpod` + `riverpod_annotation` | State management |
| `dio` | HTTP client with Bearer JWT auth |
| `firebase_core/auth/firestore/messaging` | Firebase SDK |
| `go_router` | Shell route navigation (finance panel tabs) |
| `freezed` + `json_serializable` | Immutable models + JSON serialization |
| `flutter_screenutil` | Responsive sizing (design size 280×520) |
| `window_manager` | Frameless, always-on-top, resizable window |
| `webview_windows` / `webview_flutter` | TradingView candlestick chart embed |
| `record` | WASAPI mic capture, streamed to AssemblyAI |
| `flutter_tts` | Local TTS fallback when ElevenLabs is unavailable |
| `lottie` | Google Pixel Weather Lottie animations |
| `fl_chart` | Finance charts |
| `syncfusion_flutter_pdf` | Bank statement PDF text extraction |
| `audioplayers` | MP3/WAV playback for TTS responses |
| `screen_retriever` | Screen resolution / DPI detection |
| `win32` + `ffi` | Win32 FFI bindings for native helpers |

---

## Backend Setup

### Prerequisites

- Python 3.12
- Firebase service account key → place at `backend/serviceAccountKey.json`
- Playwright browser: `playwright install chromium` (for web automation tools)

### Install and run

```bash
cd backend
python -m venv .venv

# Windows
.venv\Scripts\Activate.ps1
# macOS / Linux
source .venv/bin/activate

pip install -r requirements.txt
playwright install chromium

# Start with hot reload
uvicorn main:app --reload --host 0.0.0.0 --port 8000

# Swagger UI
http://localhost:8000/docs
```

### Key dependencies

| Package | Purpose |
|---------|---------|
| `fastapi` + `uvicorn` | ASGI HTTP server |
| `firebase-admin` | Firestore writes + FCM push |
| `anthropic` | Claude Sonnet 4.6 — primary LLM |
| `openai` | GPT-4o fallback LLM + OpenAI-compatible client for Mistral/Ollama |
| `elevenlabs` | TTS voice synthesis (primary) |
| `httpx` | Async HTTP — AssemblyAI STT, sports feeds, rates, news |
| `playwright` | Browser automation for computer control |
| `mss` + `Pillow` | Screen capture |
| `pyautogui` | Mouse / keyboard automation |
| `pycaw` + `comtypes` | Windows system audio volume |
| `screen-brightness-control` | Display brightness |
| `PyGetWindow` | Window focus/minimize/maximize |
| `pywin32` | Windows native APIs |
| `apscheduler` | Background scheduled jobs |
| `rapidfuzz` | Evidence-matcher fuzzy string scoring |
| `google-auth-oauthlib` + `google-api-python-client` | Gmail OAuth + read-only inbox sync |
| `beautifulsoup4` | News RSS/HTML parsing |

---

## Environment Variables

Create `backend/.env`:

```env
# Firebase
FIREBASE_PROJECT_ID=your-project-id
FIREBASE_SERVICE_ACCOUNT_KEY=./serviceAccountKey.json

# LLM providers — all three race in parallel; judge synthesises best answer
ANTHROPIC_API_KEY=sk-ant-...          # Claude Sonnet 4.6 (primary)
OPENAI_API_KEY=sk-proj-...            # GPT-4o (secondary)
AI_MODEL=gpt-4o

# Ollama — local qwen2.5:7b, or point at any OpenAI-compatible endpoint (e.g. Groq)
OLLAMA_BASE_URL=http://localhost:11434
OLLAMA_MODEL=qwen2.5:7b
OLLAMA_API_KEY=
# Vision model for vision_click when Claude has no credits
OLLAMA_VISION_MODEL=meta-llama/llama-4-scout-17b-16e-instruct

# Tier-2 personality — opinionated argument layer (Mistral Medium)
MISTRAL_API_KEY=...
MISTRAL_MODEL=mistral-medium-latest
ENABLE_OPINION_LAYER=true

# Speech
ASSEMBLYAI_API_KEY=...                # Primary (and only) STT engine
ELEVENLABS_API_KEY=sk_...             # Primary TTS (local flutter_tts is the fallback)

# Spotify Web API (one-time OAuth setup, then auto-refresh)
SPOTIFY_CLIENT_ID=...
SPOTIFY_CLIENT_SECRET=...

# Gmail (read-only, receipt sync for Evidence & Reconciliation)
GMAIL_CLIENT_ID=...
GMAIL_CLIENT_SECRET=...

# App
SECRET_KEY=replace-with-secure-random-string
ENVIRONMENT=development
ALLOWED_ORIGINS=http://localhost:3000,http://localhost:8080
```

> **Local Ollama** (optional): Leave `OLLAMA_BASE_URL=http://localhost:11434` for a local model, or point it at any OpenAI-compatible cloud endpoint (e.g. `https://api.groq.com/openai/v1` with `OLLAMA_MODEL=llama-3.3-70b-versatile` and a `gsk_...` key). `call_llm`'s third race candidate is always whichever backend `OLLAMA_BASE_URL` resolves to.
>
> At least one LLM key (`ANTHROPIC_API_KEY` or `OPENAI_API_KEY`) is required for the assistant, allocation, and trading-intel features. `MISTRAL_API_KEY` and `ASSEMBLYAI_API_KEY` are optional — their features degrade gracefully (opinion layer returns silently, voice input is disabled) when absent.

---

## Spotify Integration

DUR uses the **Spotify Web API** for instant, reliable music playback.

### One-time OAuth setup

1. In the [Spotify Developer Dashboard](https://developer.spotify.com/dashboard), register this Redirect URI:
   ```
   http://127.0.0.1:8000/api/v1/spotify/auth
   ```
2. With the backend running, open in a browser:
   ```
   http://localhost:8000/api/v1/spotify/auth
   ```
3. Approve the Spotify permission dialog. Tokens save to `backend/.spotify_token.json` and auto-refresh on every subsequent call.

### Music command flow

```
Voice: "Play Day in the Life by Central Cee"
    ↓
fast_path_service — detects "play X" pattern, applies STT corrections
    ↓
spotify_api_service.play_spotify_api("Day in the Life by Central Cee")
    ↓
Spotify search with field filters:
  track:"Day in the Life" artist:"Central Cee"
    ↓
PUT /me/player/play → instant playback on active device
    ↓  (if no active device found)
Auto-launch spotify.exe, wait 4 s, retry device check
    ↓  (if Spotify API fails entirely)
LLM falls back to play_on_spotify() + vision_click GUI automation
```

### Supported Spotify fast-path commands (no LLM required)

| Command | Action |
|---------|--------|
| `play [song / artist / album]` | Search and play via API |
| `pause` / `stop music` | `PUT /me/player/pause` |
| `resume` / `unpause` | `PUT /me/player/play` |
| `next` / `skip` | `POST /me/player/next` |
| `previous` / `go back` | `POST /me/player/previous` |

---

## Gmail Integration

Read-only Gmail access powers the [Evidence & Reconciliation Layer](#evidence--reconciliation-layer) — DUR scans for Netflix and Spotify receipt emails to auto-verify subscription bills.

### One-time OAuth setup

1. Set `GMAIL_CLIENT_ID` / `GMAIL_CLIENT_SECRET` in `backend/.env` (Google Cloud Console → OAuth client, redirect URI below).
2. With the backend running, visit:
   ```
   http://127.0.0.1:8000/api/v1/gmail/auth
   ```
3. Approve the `gmail.readonly` consent screen. Tokens save to `backend/.gmail_token.json` and auto-refresh.
4. `POST /api/v1/evidence/sync/email` triggers an incremental sync at any time; `GET /api/v1/gmail/status` reports `{"authorized": true/false}`.

DUR never modifies or sends email — the scope is `gmail.readonly` only.

---

## Features

### Sidebar (Unified Screen)

The app runs as a **280×520 always-on-top frameless window** pinned to `x=0, y=180` on the left edge. Layout top to bottom:

| Widget | Description |
|--------|-------------|
| `ArchWidget` | Voice pill — continuous WASAPI mic capture with 8-second watchdog |
| `WeatherWidget` | `wttr.in` data + Google Pixel Weather Lottie animations |
| `UnifiedSearchBar` | Text input → DUR AI |
| Finance button | Opens the 390×844 finance panel overlay |
| `SlideshowWidget` | Auto-rotating content carousel (rates, quote, news, sports, orb) |
| `TimeDateWidget` | Live clock |
| `ApiStatusWidget` | Row of 8 coloured dots — live health of every configured API |

**Slideshow schedule** (7 slides, loops):

| Index | Content | Duration |
|-------|---------|----------|
| 0 | Live exchange rates (USD/EUR/JPY → UGX) | 10 s |
| 1 | Villain quote (Ollama-generated daily, 30-quote fallback) | 10 s |
| 2–5 | News headlines — 4 slots × 3 items per slot | 10 s each |
| 6 | Animated orb | 60 s |

News pool: 12 headlines from 7 categories, 15-minute cache. Each slot advances by 4 positions in the pool after 3 shows to keep slots non-overlapping.

### Finance Panel

Slides up as a full overlay when triggered by the Finance button or a voice keyword. The window expands from 280×520 to 390×844. Uses a dedicated `wallpaperRouterProvider` GoRouter with its own `GlobalKey<NavigatorState>` to isolate finance navigation from the root navigator.

**Six tabs:**

| Tab | Content |
|-----|---------|
| Dashboard | Net worth card, upcoming bills strip, quick stats |
| Bills | Bill CRUD, pay/unpay toggle, underfunded alerts, auto-pay flag, per-bill verification state and evidence timeline |
| Savings | Goal-based savings with progress cards and contribution tracking |
| Investments | Portfolio overview, asset allocation pie chart, ROI tracking |
| Dur AI | Financial chat — DUR accountant with full Firestore context, can create/update/pay bills, log income, and run allocations directly from the conversation |
| Trading | TradingView candlestick charts + trade log + DUR Trading Intelligence |

### Voice Pipeline

```
ArchWidget.initState()
  └─ VoiceService.listen(onResult, onSoundLevel, onComplete)
        ├─ WASAPI mic capture (record package)
        ├─ Silence detection → buffer flush → WAV
        ├─ POST /api/v1/transcribe/audio (multipart) → AssemblyAI
        ├─ Backstop filler-word filter (client + server side)
        ├─ Finance keyword detected?
        │     ├─ Yes → financePanelStream.add(true) → open/close panel
        │     └─ No  → ArchWidget._handleUtterance()
        │                  └─ ComputerControlService.chat()
        │                        └─ VoiceService.speak(reply)
        │                              └─ ElevenLabs TTS (or local flutter_tts) → playback
        └─ 8-second watchdog Timer restarts dead sessions automatically
```

### DUR AI Assistant (Computer Control)

Full Windows machine control via a parallel LLM tool-use race. Claude's 12-iteration loop and Ollama's 4-iteration loop start simultaneously; whichever completes first wins.

**Tools (30 total):**

| Category | Tools |
|----------|-------|
| Apps | `launch_app`, `kill_process` |
| Screen | `capture_screen`, `vision_click` |
| Mouse / Keyboard | `mouse_click`, `mouse_move`, `mouse_scroll`, `type_text`, `key_press` |
| Windows | `list_windows`, `focus_window`, `minimize_window`, `maximize_window`, `close_window`, `resize_window`, `move_window` |
| Audio | `get_volume`, `set_volume`, `set_mute` |
| Brightness | `get_brightness`, `set_brightness` |
| Files | `list_files`, `read_file`, `create_file`, `delete_path`, `move_path`, `copy_path` |
| Browser (Playwright) | `browser_navigate`, `browser_type`, `browser_click`, `browser_press`, `browser_screenshot`, `browser_run_script`, `browser_close`, `open_url` |
| Reminders | `schedule_reminder`, `list_reminders`, `cancel_reminder` |
| Music | `spotify_play`, `play_on_spotify`, `open_movie` |
| Web search | `web_search` (Anthropic built-in, max 5 uses per call) |

**`vision_click`** locates UI elements by natural-language description. It captures the screen, sends it to Claude Haiku (or `OLLAMA_VISION_MODEL` on fallback) to get pixel coordinates, then clicks. Use cases: "the large round green Play button", "the Accept cookies button", "the first song row in the Songs section".

**Fast path** — common commands run directly without touching any LLM:

| Voice pattern | Direct action |
|--------------|---------------|
| `play [song]` | `spotify_play` API |
| `pause` / `resume` / `next` / `previous` | Spotify player API |
| `volume up/down` / `set volume to X%` | `set_volume` |
| `mute` / `unmute` | `set_mute` |
| `brightness up/down` / `set brightness to X%` | `set_brightness` |
| `remind me to X in N minutes` | `schedule_reminder` |
| `show desktop` / `minimize all` | `minimize_window("all")` |
| `open [url]` | `open_url` |

**STT corrections** applied silently before any action:

| Heard | Corrected |
|-------|-----------|
| Central Sea / Central C | Central Cee |
| The Weakened / The Weekend | The Weeknd |
| Travis Cock | Travis Scott |
| Kendrick Lama | Kendrick Lamar |
| lill baby | Lil Baby |
| Juice World / Juice Word | Juice WRLD |

**Music query rule:** DUR passes song names exactly as spoken. It never invents an artist name the user did not say — `"Play Day in the Life"` → `query="Day in the Life"`, not `"Day in the Life by The Beatles"`.

**Blocked:** DUR will never interact with, launch, or assist with anything related to Exness, Exness Trader, or any Exness product.

### DUR Financial Assistant

DUR is a strict financial accountant. It:

- Checks live Firestore numbers (or a rich `financial_context` payload sent by Flutter) before any judgement
- Refuses transfers when bills are overdue or the reserve buffer is insufficient
- Probes for purpose before approving discretionary spending over 30% of savings
- Analyses uploaded bank statements — top spending categories, large transactions, recurring subscriptions
- Stores all amounts in UGX; converts foreign currencies using live exchange rates
- Can act directly from chat — see below

**Chat actions.** `POST /assistant/chat` returns structured `actions` alongside the reply. The router executes creation/update actions synchronously against Firestore before responding:

| Action type | Effect |
|-------------|--------|
| `create_bill` / `update_bill` / `delete_bill` | Bill CRUD, matched by name (case-insensitive, then substring) |
| `fund_bill` | Increments `allocatedAmount`; auto-marks `isPaid` when the bill is fully funded |
| `create_income` | Logs an income entry |
| `create_savings_goal` / `deposit_to_savings` | Creates or tops up a savings container |
| `create_investment` | Adds a new investment asset |
| `allocate` | Runs a full LLM allocation pass in the background and writes the batch to Firestore (same engine as `POST /allocation/run`) |

Every reply is also passed through a lightweight Claude Haiku "decision detector" (background task) that tags whether the user just made a committed financial decision, and stores a summary alongside the chat message for future context.

**Proactive insights.** `GET /assistant/proactive?screen=<name>` (screens: `dashboard`, `bills`, `savings`, `investments`, `income`, `chat`) loads a light, screen-specific Firestore snapshot and asks Claude Haiku (or `gpt-4o-mini`) for 1–2 sentences of numbers-based insight. `ProactiveService` on the Flutter side rate-limits this to at most 3 calls per calendar day with a minimum 2-hour gap; every main tab screen calls it in `initState` via `addPostFrameCallback`.

### Allocation Engine (LLM-Powered v3)

`POST /allocation/run` no longer executes a deterministic rules engine. **Claude (primary) or GPT-4o (fallback)** reads the user's complete financial context and returns a structured `AllocationDecision` JSON directly — per-bill, per-goal, and per-investment amounts, each with its own `reason` string, plus a `reasoning` paragraph and short `ai_message` shown on the result screen.

```
POST /allocation/run
  1. Verify the income record exists and isn't already allocated
  2. build_financial_context() — full bills/savings/investments/reserve snapshot
  3. LLMAllocationService.decide(ctx) — Claude primary, GPT-4o fallback
  4. Validate: if bills + savings + investments + reserve ≠ declared income
     (LLM arithmetic slip), auto-correct the discrepancy through the
     "General Savings" container and append a warning
  5. Single Firestore batch write: bills, savings_goals, investments, wallet/reserve,
     allocations/{id} (full decision snapshot), income.isAllocated = true
  6. Fire an FCM push notification with the summary
  7. Return the Flutter-ready result payload
```

The old deterministic `AllocationEngine` (`services/allocation_engine.py`, 8-step urgency-scoring pure function) still exists in the codebase but is **no longer wired into any router** — it is dead code kept for reference/testing, not the live decision path.

**Reserve buffer** now lives at `users/{uid}/wallet/reserve` (`{balance, last_updated}`) rather than the single `reserve_buffer` document.

**Allocation locks — financial self-discipline.** A user can lock a completed allocation for 7/14/30 days (`POST /allocation/{id}/lock`). Attempting to override a lock (`POST /allocation/{id}/unlock-request`) escalates a scripted friction sequence instead of just asking "are you sure?":

| Attempt | Allowed | Message |
|---------|---------|---------|
| 1 | ✅ | "Are you sure? You set this lock yourself to stay disciplined." |
| 2 | ❌ | "Second attempt. Your past self set this lock for a reason. No." |
| 3 | ❌ | "Third attempt. Dur is not helping you undo your own financial discipline." |
| 4 | ❌ | "Fourth attempt. Wait until the lock expires — you chose this." |
| 5+ | ❌ | "Access refused. You have attempted to override your financial lock 5 or more times. Dur will not assist." |

See [docs/ALLOCATION_ENGINE.md](docs/ALLOCATION_ENGINE.md) for the full decision schema and system prompt.

### Evidence & Reconciliation Layer

DUR doesn't just trust "mark as paid" — it can verify bill payments against real transaction evidence pulled from SMS forwards and Gmail receipts.

```
SMS body / Gmail receipt
    ↓
services/evidence/sms_parser.py  or  email_channel.py (Netflix/Spotify receipts)
    ↓  normalise into a canonical EvidenceEvent
services/evidence/normaliser.py
    → dedupe_hash = sha256(uid | amount_cents | occurred_at⌊minute⌋ | reference | counterparty)
    → upsert is idempotent by construction — same doc ID always wins
    ↓
services/evidence/matcher.py — fuzzy-scores the event against open bills (rapidfuzz)
    ├─ score ≥ AUTO_MATCH_THRESHOLD  → apply_match() — bill verificationState → "verified"
    ├─ score ≥ AMBIGUOUS_THRESHOLD   → mark_ambiguous() — surfaced for manual resolution
    └─ below both                    → status stays "unmatched"
```

**Verification states** (`models/evidence_event.py::VerificationState`), shown per-bill in the Bills tab:

| State | Meaning |
|-------|---------|
| `attested` | User marked it paid — no proof yet |
| `evidence_pending` | Subscription bill — waiting on a receipt |
| `verified` | Matcher confirmed against a real SMS/email transaction |
| `drift_flagged` | Grace period expired with no proof |
| `not_applicable` | Cash payment — unverifiable, excluded from reconciliation |

**Manual resolution** (`POST /evidence/events/{id}/resolve`): `confirm_match` (also appends the counterparty to the bill's `expectedCounterparties` as a training signal for future auto-matching), `reject` (re-runs the matcher excluding the rejected bill), or `ignore`.

`GET /evidence/reconciliation` returns counts per verification state plus the ambiguous/unmatched event counts and the latest known balance per `accountHint` — the data behind the Bills tab's reconciliation summary.

### Tier-2 Personality — Opinion Engine

Two-tier personality system on top of Mode 0 command execution:

- **Tier 1 (offline, always on):** `tier1_confirmation_service.dart` picks a mood-flavored confirmation line from `assets/task_confirmations.json`, keyed by `Mode0PersonalityService.moodBand` (`happy` / `funny` / `neutral` / `annoyed` / `lazy`).
- **Tier 2 (Mistral Medium, graceful fallback):** `mistral_opinion_service.dart` detects trigger conditions (topic match against `assets/persona_beliefs.json`) and calls `POST /assistant/opinion`, which builds a mood-conditioned system prompt from `persona_beliefs.json` + `response_styles.json` and asks Mistral Medium for a ≤41-word, TTS-ready take. A 4-second hard timeout means the opinion silently drops rather than blocking the task.

Task execution is never blocked on Tier 2 — the confirmed action always speaks first; the opinion (if any) follows. Disabled entirely via `ENABLE_OPINION_LAYER=false` or an absent `MISTRAL_API_KEY`.

### Trading Intelligence

`POST /api/v1/trades/intel` — Claude with `web_search_20250305` (up to 5 searches, max 6 iterations) analyses market conditions and returns a structured signal:

```
PAIR / DIRECTION / ENTRY / SL / TP / CONFIDENCE / REASON
```

The route loads the last 10 trades, computes today's win/loss stats and current streak, then prepends live JST session context (Tokyo open/London/NY overlap windows) to the system prompt.

Chart symbols: `FX:EURUSD`, `TVC:GOLD`, `TVC:SILVER`. Intervals: `1m`, `5m`, `1h`. Timezone: `Asia/Tokyo`.

### API Health Monitor

`GET /health/apis` (no auth) returns green/yellow/red for 8 services in a fixed order: `claude`, `assemblyai`, `mistral`, `openai`, `elevenlabs`, `ollama`, `firebase`, `spotify`.

- **red** — key missing entirely
- **yellow** — key present but the service is currently blocked (quota/credit error seen at runtime, or OAuth not completed for Spotify)
- **green** — key present and no known issue

`services/api_credit_tracker.py` and `services/quota_service.py` hold the in-memory runtime overrides — any router that hits a billing/quota error calls `mark_no_credits("claude")` / `mark_assemblyai_exhausted()` / etc., which flips that dot to yellow until the backend restarts (credits may be topped up between restarts, so state is intentionally not persisted).

`ApiStatusWidget` (Flutter) polls this every 30 seconds and renders it as a row of 8 dots under the sidebar clock. On first successful poll it announces the status out loud via TTS, with mood-conditioned phrasing pulled from the same `moodBand` system used by Tier 1/2 personality — e.g. `"APIs look good, sir. All green."` when healthy, or `"Heads up — AssemblyAI and Ollama not responding."` when something's down.

---

## LLM Provider System

### `call_llm` — parallel racing with judge (`dur_assistant.py`)

All three providers start at the same time:

```
Claude (Sonnet 4.6) ─────────────► candidate A  ┐
OpenAI (GPT-4o) ─────────────────► candidate B  ├─► Judge picks / synthesises
Ollama (local or OpenAI-compat) ─► candidate C  ┘
```

- **Judge provider:** whichever cloud model survived — Claude first, else OpenAI.
- **Judge skip:** if fewer than `JUDGE_MIN_CANDIDATES = 2` cloud responses survive, the sole survivor returns directly (this is the normal path when only Ollama responds, or only one cloud key is configured).
- **Toggle:** `ENABLE_JUDGE = False` in `dur_assistant.py` switches to pure race (first wins, rest cancelled).
- Both `call_llm` and the judge call itself track billing/quota errors via `api_credit_tracker.mark_no_credits()`, feeding the [API Health Monitor](#api-health-monitor).

### `call_mode0_llm` — parallel race, first wins (`mode0_assistant.py`)

Claude's full 12-iteration tool-use loop and Ollama's 4-iteration slim-tool loop (`_OLLAMA_CORE_TOOLS`, 16 tools) race simultaneously, each under a 25-second `asyncio.wait_for`. The first complete loop wins; the other task is cancelled. Computer control favours speed — a judge layer would cause conflicting tool-call sequences.

### `call_trading_llm` — Claude only, web search enabled (`dur_assistant.py`)

Requires `web_search_20250305`, so it does not race — Claude is the sole provider, with a plain `call_llm()` fallback on any exception or missing key.

### Tier-2 opinions — Mistral Medium only (`routers/assistant.py::get_opinion`)

Single provider, OpenAI-compatible client pointed at `https://api.mistral.ai/v1`. 4-second timeout; returns an empty string (never an error) on timeout, missing key, or the `ENABLE_OPINION_LAYER=false` toggle.

---

## Speech & Voice Providers

### STT — `POST /transcribe/audio` (`services/assemblyai_service.py`)

**AssemblyAI is the app's sole STT engine** — there is no local fallback. Flow: upload raw WAV bytes → `POST /v2/upload` → `POST /v2/transcript` → poll `GET /v2/transcript/{id}` until `completed`/`error` (0.4 s interval, 30 s timeout). A backstop regex filters pure filler transcripts (`um`, `uh`, `hmm`...) so they don't consume a quota unit. If AssemblyAI hard-fails (401/quota), `quota_service.mark_assemblyai_exhausted()` blocks further attempts until the backend restarts and the `/health/apis` dot goes yellow.

`GET /transcribe/quota` and `GET /tts/quota` both return the shared monthly budget tracker: 300 units/month, resets on the 1st, `level()` reports `generous` (>200 left) → `moderate` (>100) → `strict` (>20) → `critical`.

### TTS — `POST /tts/speak` (`services/elevenlabs_service.py`)

**Priority chain:** ElevenLabs ("jessica" voice, MP3) → local `flutter_tts` on the client. The response tells Flutter whether to play cloud audio (`use_local: false` + `audio_base64`) or speak locally (`use_local: true`). ElevenLabs failures mark the provider exhausted for the rest of the process lifetime via the same quota-tracking pattern as STT.

---

## API Reference

All endpoints: `http://localhost:8000/api/v1/...`

Authentication: Firebase ID token as `Authorization: Bearer <token>` header (except `/health/apis`, `/news/*`, `/sports/*`, `/rates`, and the OAuth callback routes, which are public).

| Method | Path | Description |
|--------|------|-------------|
| POST | `/auth/register` / `/auth/login` | Create/validate user profile, seed system savings goals |
| GET/PUT | `/auth/me` | Read/update profile |
| GET/POST/PATCH/DELETE | `/bills` / `/bills/{id}` | Bill CRUD |
| POST | `/bills/{id}/pay` / `/bills/{id}/unpay` | Toggle bill paid/unpaid |
| GET/POST/DELETE | `/savings` / `/savings/{id}` | Savings goal CRUD |
| GET/POST/DELETE | `/investments` / `/investments/{id}` | Investment CRUD |
| GET/POST/DELETE | `/income` / `/income/{id}` | Income record CRUD |
| POST | `/allocation/run` | LLM-powered allocation (Claude/GPT-4o) — see [Allocation Engine](#allocation-engine-llm-powered-v3) |
| GET/DELETE | `/allocation/reserve` | Read / clear the `wallet/reserve` buffer |
| GET | `/allocation/history` | Past allocation decisions |
| POST | `/allocation/{id}/lock` | Self-imposed 7/14/30-day allocation lock |
| POST | `/allocation/{id}/unlock-request` | Attempt to override a lock (escalating friction) |
| POST | `/assistant/chat` | DUR financial chat — can execute bill/income/savings/investment/allocation actions |
| GET | `/assistant/proactive?screen=` | Screen-specific proactive insight |
| POST | `/assistant/opinion` | Tier-2 Mistral opinion (TTS-ready, ≤41 words) |
| DELETE | `/assistant/history` | Clear chat history |
| GET | `/rates` | Live exchange rates (DFCU → open.er-api.com fallback) |
| GET | `/news/headlines?limit=12` | Headlines across 7 categories (15 min cache) |
| GET | `/sports/f1/standings?limit=6` | F1 driver standings (1 h cache) |
| GET | `/sports/nba/playoffs` / `/sports/nba/standings` / `/sports/nba/data` | NBA playoff series or regular-season standings (auto-detected via `/nba/data`) |
| GET | `/insight/villain-quote` | Daily villain quote (Ollama, 30-quote fallback) |
| POST | `/transcribe/audio` | WAV → text via AssemblyAI |
| GET | `/transcribe/quota` / `/tts/quota` | Shared monthly STT/TTS quota status |
| POST | `/tts/speak` | Text → ElevenLabs MP3 (or local fallback signal) |
| POST | `/computer/chat` | DUR computer control chat |
| GET | `/computer/info` | CPU / RAM / disk / uptime |
| GET | `/trades/stats` | Win/loss/streak summary |
| POST | `/trades/intel` | DUR Trading Intelligence signal |
| POST | `/trades/analyze-csv` | Bulk trade import/analysis from CSV |
| GET/POST/PATCH/DELETE | `/trades` / `/trades/{id}` | Trade log CRUD |
| GET | `/spotify/auth` | Start or complete Spotify OAuth (dual-role endpoint) |
| GET | `/spotify/status` | `{"authorized": true/false}` |
| GET | `/gmail/auth` / `/gmail/callback` | Gmail OAuth flow |
| GET | `/gmail/status` | `{"authorized": true/false}` |
| POST | `/evidence/ingest` | Parse and match a forwarded SMS body |
| POST | `/evidence/sync/email` | Incremental Gmail receipt sync |
| GET | `/evidence/events` | List evidence events (filter by status/bill_id) |
| POST | `/evidence/events/{id}/resolve` | Manually confirm/reject/ignore an ambiguous match |
| GET | `/evidence/balances` | Latest known balance per account |
| GET | `/evidence/reconciliation` | Verification-state and match-status summary |
| GET | `/health/apis` | Colour status (green/yellow/red) for 8 configured APIs |
| GET | `/health` | `{"status": "healthy"}` |

---

## Firestore Data Model

All data is scoped to `users/{uid}/`. No cross-user queries.

```
users/{uid}/
  profile                — name, email, currency, fcmToken, allocationRules
  bills/{id}             — name, amount, frequency, nextDueDate, isPaid,
                           autoPay, allocatedAmount, category, notes,
                           verificationState, expectedCounterparties
  income/{id}            — source, amount, date, isRecurring, isAllocated
  savings_goals/{id}     — name, targetAmount, currentAmount, priority, isSystem
  investments/{id}       — assetType, capitalInvested, currentValue,
                           allocationBuffer, targetAllocationPct, maturityDate
  allocations/{id}       — full LLM AllocationDecision snapshot, lockUntil,
                           overrideAttempts
  wallet/reserve         — single document: balance, last_updated
  chat_messages/{id}     — role, content, timestamp, context ('finance' | 'computer'),
                           contextTags, decisionMade, decisionType, decisionSummary
  trades/{id}            — symbol, type, entryPrice, exitPrice, profitLoss,
                           outcome, reasoning
  computer_commands/{id} — command, actions, timestamp, mode
  evidence/{dedupeHash}  — channel, direction, amount, currency, counterparty,
                           reference, accountHint, balanceAfter, occurredAt,
                           status, matchedBillId, matchScore
                           (document ID IS the dedupe hash — idempotent upserts)
```

**Investment asset types**:

- Lock-until-maturity (`allocationBuffer`): `treasuryBills`, `treasuryBonds`, `fixedDeposit`
- Toppable (direct top-up): `unitTrust`, `moneyMarketFund`, `mtnShares`, `airtelShares`
- Ongoing cashflow (periodic injection): `realEstate`, `agribusiness`

---

## Window Lifecycle

```
App start              setUnifiedMode()         → 280×520, always-on-top, x=0, y=180
User opens finances    setUnifiedFinanceMode()  → 390×844, always-on-top, x=0, y=0
User closes finances   setUnifiedMode()         → back to 280×520
```

`pinnedProvider` (Riverpod bool) controls `windowManager.setAlwaysOnTop()` live. The pin button in the top-right corner of the sidebar toggles it.

---

## Code Generation

After editing any `@freezed`, `@riverpod`, or `@JsonSerializable` annotated class:

```bash
flutter pub run build_runner build --delete-conflicting-outputs
```

Generated files (`*.g.dart`, `*.freezed.dart`) are committed to the repo.

---

## Key Conventions

### camelCase in Firestore, snake_case in Python

Flutter's `freezed` writes `toJson()` in camelCase. Python uses snake_case. Translation happens in each model's `from_firestore()`:

```python
is_paid = data.get("isPaid", False)
next_due_date = data.get("nextDueDate", ...)
```

Writes back always use camelCase:
```python
ref.update({"allocatedAmount": val, "updatedAt": SERVER_TIMESTAMP})
```

### Single-field Firestore queries only

Never chain two `.where()` — requires a composite index. All queries use one `.where()`, with additional filtering done in Python:

```python
# CORRECT
docs = ref.where("isPaid", "==", False).stream()
bills = [b for b in parse(docs) if b.next_due_date <= cutoff]

# WRONG — requires composite index
docs = ref.where("isPaid", "==", False).where("nextDueDate", "<=", cutoff).stream()
```

### Allocation is LLM-decided, not rule-executed

Unlike the original `AllocationEngine` design, the live `POST /allocation/run` path has the LLM produce the *entire* structured decision (`AllocationDecision`) — amounts, reasoning, and status per bill/goal/investment — which the router validates (auto-corrects arithmetic drift) and writes directly. See [Allocation Engine](#allocation-engine-llm-powered-v3).

### Evidence dedupe is content-addressed

`EvidenceEvent.make_dedupe_hash()` floors `occurred_at` to the minute and hashes `uid|amount_cents|occurred_at|reference|counterparty`. The Firestore document ID *is* this hash, so the same transaction arriving via both SMS and Gmail within the same minute collapses into a single event — upserts are idempotent by construction, no read-before-write needed.

### Proactive AI budget

`ProactiveService` enforces: max 3 triggers per calendar day, minimum 2-hour gap. State is static (survives navigation, not restarts). Every main tab screen calls `ProactiveService().getInsight('screen_name')` in `initState` via `addPostFrameCallback`.

---

## Platform-Conditional WebView (Trading Charts)

| Platform | Package | Key classes |
|----------|---------|-------------|
| Android / iOS | `webview_flutter ^4.10.0` | `WebViewController()`, `WebViewWidget(controller:)` |
| Windows | `webview_windows ^0.2.2` | `WebviewController()`, `Webview(ctrl)`, `initialize()` async |

Detection: `defaultTargetPlatform == TargetPlatform.windows`.

Neither package has an implementation on the other platform — keep all chart code behind the platform guard to avoid `MissingPluginException`.

---

## DUR Trading Intelligence (`POST /trades/intel`)

`call_trading_llm()` in `backend/services/dur_assistant.py`:
- Uses `web_search_20250305` Anthropic tool (max 5 searches)
- Runs a tool-use loop (max 6 iterations) until `stop_reason == "end_turn"`
- Falls back to plain `call_llm()` on any exception

The `POST /trades/intel` route in `backend/routers/trading.py`:
- **Must be registered before `/{trade_id}` routes** to prevent FastAPI matching `"intel"` as a trade ID
- Loads last 10 trades, computes today's wins/losses, losing/winning streaks
- Prepends live JST session context block to the system prompt
- Returns structured: PAIR / DIRECTION / ENTRY / SL / TP / CONFIDENCE / REASON

---

## Bill Auto-Reset Service

`BillResetService` in `lib/core/services/bill_reset_service.dart`:
- Marks paid bills as unpaid and advances `nextDueDate` when the due date passes
- Runs on app resume (`AppLifecycleState.resumed`) via `WidgetsBindingObserver` in `_OpenDurAppState`
- Starts when an auth user is present, stops on sign-out

---

## Documentation Index

| File | Contents |
|------|----------|
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | System design, data flow, window/auth state machines |
| [docs/BACKEND.md](docs/BACKEND.md) | Every router and service in detail |
| [docs/FLUTTER.md](docs/FLUTTER.md) | App structure, navigation, providers, design system |
| [docs/ALLOCATION_ENGINE.md](docs/ALLOCATION_ENGINE.md) | LLM-powered allocation decision schema, prompt, and lock/friction system |
| [docs/SETUP.md](docs/SETUP.md) | Local development setup guide |
| [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md) | Production deployment guide |
