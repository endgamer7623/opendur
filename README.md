# OpenDur

> **Your money. Your future. On autopilot.**

OpenDur is a Windows-first personal finance OS with an always-on-top sidebar, a voice-controlled AI computer assistant (DUR), financial tracking across bills, savings, and investments, and a live trading intelligence layer. It runs as a 280×520 frameless overlay anchored to the left edge of the screen.

---

## Table of Contents

- [Architecture Overview](#architecture-overview)
- [Runtime Layers](#runtime-layers)
- [Flutter App Setup](#flutter-app-setup)
- [Backend Setup](#backend-setup)
- [Environment Variables](#environment-variables)
- [Spotify Integration](#spotify-integration)
- [Features](#features)
  - [Sidebar (Unified Screen)](#sidebar-unified-screen)
  - [Finance Panel](#finance-panel)
  - [Voice Pipeline](#voice-pipeline)
  - [DUR AI Assistant (Computer Control)](#dur-ai-assistant-computer-control)
  - [DUR Financial Assistant](#dur-financial-assistant)
  - [Trading Intelligence](#trading-intelligence)
- [LLM Provider System](#llm-provider-system)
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
│           spotify}                                       │
│                                                          │
│  LLM race: Claude ──┬── OpenAI ──┬── Groq               │
│  Judge synthesises  └────────────┘  (parallel start)    │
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

- Flutter SDK ≥ 3.11.5 / Dart SDK ≥ 3.0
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
| `record` | WASAPI mic capture for Whisper STT |
| `lottie` | Google Pixel Weather Lottie animations |
| `fl_chart` | Finance charts |
| `syncfusion_flutter_pdf` | Bank statement PDF text extraction |
| `audioplayers` | WAV playback for TTS responses |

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
| `openai` | GPT-4o fallback + Groq/Ollama OpenAI-compat client |
| `google-genai` | Gemini 1.5 Flash STT (primary transcription) |
| `faster-whisper` | Local Whisper STT fallback |
| `elevenlabs` | TTS voice synthesis |
| `playwright` | Browser automation for computer control |
| `mss` + `Pillow` | Screen capture |
| `pyautogui` | Mouse / keyboard automation |
| `pycaw` | Windows system audio volume |
| `screen-brightness-control` | Display brightness |
| `PyGetWindow` | Window focus/minimize/maximize |
| `apscheduler` | Background scheduled jobs |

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

# Groq — llama-3.3-70b via OpenAI-compatible endpoint (tertiary / fallback)
OLLAMA_BASE_URL=https://api.groq.com/openai/v1
OLLAMA_MODEL=llama-3.3-70b-versatile
OLLAMA_API_KEY=gsk_...

# Vision model for vision_click when Claude has no credits
OLLAMA_VISION_MODEL=meta-llama/llama-4-scout-17b-16e-instruct

# Speech-to-text
GEMINI_API_KEY=AIza...                # Gemini 1.5 Flash STT (primary)
ELEVENLABS_API_KEY=sk_...             # ElevenLabs TTS

# Spotify Web API (one-time OAuth setup, then auto-refresh)
SPOTIFY_CLIENT_ID=...
SPOTIFY_CLIENT_SECRET=...

# App
SECRET_KEY=replace-with-secure-random-string
ENVIRONMENT=development
ALLOWED_ORIGINS=http://localhost:3000,http://localhost:8080
```

> **Local Ollama** (optional): Set `OLLAMA_BASE_URL=http://localhost:11434` and `OLLAMA_MODEL=qwen2.5:7b`. Leave `OLLAMA_API_KEY` blank — it defaults to the string `"ollama"` which local Ollama ignores.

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

## Features

### Sidebar (Unified Screen)

The app runs as a **280×520 always-on-top frameless window** pinned to `x=0, y=180` on the left edge. Layout top to bottom:

| Widget | Description |
|--------|-------------|
| `ArchWidget` | Voice pill — continuous WASAPI mic capture with 8-second watchdog |
| `WeatherWidget` | `wttr.in` data + Google Pixel Weather Lottie animations |
| `UnifiedSearchBar` | Text input → DUR AI |
| Finance button | Opens the 390×844 finance panel overlay |
| `SlideshowWidget` | Auto-rotating content carousel |
| `TimeDateWidget` | Live clock |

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
| Bills | Bill CRUD, pay/unpay toggle, underfunded alerts, auto-pay flag |
| Savings | Goal-based savings with progress cards and contribution tracking |
| Investments | Portfolio overview, asset allocation pie chart, ROI tracking |
| Dur AI | Financial chat — DUR accountant with full Firestore context |
| Trading | TradingView candlestick charts + trade log + DUR Trading Intelligence |

### Voice Pipeline

```
ArchWidget.initState()
  └─ VoiceService.listen(onResult, onSoundLevel, onComplete)
        ├─ WASAPI mic capture (record package)
        ├─ Silence detection → buffer flush → WAV
        ├─ POST /api/v1/transcribe/audio (multipart)
        │     ├─ Primary:  Gemini 1.5 Flash STT
        │     └─ Fallback: faster-whisper (local CPU)
        ├─ Finance keyword detected?
        │     ├─ Yes → financePanelStream.add(true) → open/close panel
        │     └─ No  → ArchWidget._handleUtterance()
        │                  └─ ComputerControlService.chat()
        │                        └─ VoiceService.speak(reply)
        │                              └─ ElevenLabs TTS → audioplayers playback
        └─ 8-second watchdog Timer restarts dead sessions automatically
```

### DUR AI Assistant (Computer Control)

Full Windows machine control via a parallel LLM tool-use race. Claude's 12-iteration loop and Groq's 4-iteration loop start simultaneously; whichever completes first wins.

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

- Checks live Firestore numbers before any judgement
- Refuses transfers when bills are overdue or buffer (income − unpaid bills) is insufficient
- Probes for purpose before approving discretionary spending over 30% of savings
- Analyses uploaded bank statements — top spending categories, large transactions, recurring subscriptions
- Stores all amounts in UGX; converts foreign currencies using live exchange rates

**Allocation engine:** Claude generates a structured `AllocationDecision` JSON in `llm_allocation_service.py`. `allocation_engine.py` (pure deterministic function, no Firestore side effects) executes it. The router owns all DB reads before and writes after.

**Proactive insights:** `ProactiveService` triggers at most 3 times per calendar day (minimum 2-hour gap). Each main tab screen calls `ProactiveService().getInsight('screen_name')` in `initState` via `addPostFrameCallback`.

### Trading Intelligence

`POST /api/v1/trades/intel` — Claude with `web_search_20250305` (up to 5 searches, max 6 iterations) analyses market conditions and returns a structured signal:

```
PAIR / DIRECTION / ENTRY / SL / TP / CONFIDENCE / REASON
```

The route loads the last 10 trades, computes today's win/loss stats and current streak, then prepends live JST session context (Tokyo open/London/NY overlap windows) to the system prompt.

Chart symbols: `FX:EURUSD`, `TVC:GOLD`, `TVC:SILVER`. Intervals: `1m`, `5m`, `1h`. Timezone: `Asia/Tokyo`.

---

## LLM Provider System

### `call_llm` — parallel racing with judge (`dur_assistant.py`)

All three providers start at the same time:

```
Claude (Sonnet 4.6) ─────────────► candidate A  ┐
OpenAI (GPT-4o) ─────────────────► candidate B  ├─► Judge picks / synthesises
Groq (llama-3.3-70b) ────────────► candidate C  ┘
```

- **Judge provider:** whichever cloud model succeeded — Claude first, else OpenAI.
- **Judge skip:** if fewer than `JUDGE_MIN_CANDIDATES = 2` cloud responses survive, the sole survivor returns directly.
- **Toggle:** `ENABLE_JUDGE = False` in `dur_assistant.py` switches to pure race (first wins, rest cancelled).

### `call_mode0_llm` — parallel race, first wins (`mode0_assistant.py`)

Claude's full 12-iteration tool-use loop and Groq's 4-iteration loop race simultaneously. The first complete loop wins; the other task is cancelled. Computer control favours speed — a judge layer would cause conflicting tool-call sequences.

### STT providers (`transcribe.py`)

1. **Gemini 1.5 Flash** — primary (fast, quota-limited per day)
2. **faster-whisper (local)** — automatic fallback when Gemini daily quota exhausts

---

## API Reference

All endpoints: `http://localhost:8000/api/v1/...`

Authentication: Firebase ID token as `Authorization: Bearer <token>` header.

| Method | Path | Description |
|--------|------|-------------|
| POST | `/auth/token` | Verify Firebase token, return user profile |
| GET/POST/PATCH/DELETE | `/bills` / `/bills/{id}` | Bill CRUD |
| POST | `/bills/{id}/pay` | Toggle bill paid/unpaid |
| GET/POST/DELETE | `/savings` / `/savings/{id}` | Savings goal CRUD |
| GET/POST/DELETE | `/investments` / `/investments/{id}` | Investment CRUD |
| GET/POST/DELETE | `/income` / `/income/{id}` | Income record CRUD |
| POST | `/allocation/run` | Run AI allocation engine |
| POST | `/assistant/chat` | DUR financial chat |
| GET | `/rates` | Live exchange rates (DFCU → open.er-api.com fallback) |
| GET | `/news/headlines?limit=12` | Headlines across 7 categories (15 min cache) |
| GET | `/insight/villain-quote` | Daily villain quote (Ollama, 30-quote fallback) |
| POST | `/transcribe/audio` | WAV → text (Gemini → Whisper) |
| POST | `/tts/speak` | Text → ElevenLabs MP3 |
| POST | `/computer/chat` | DUR computer control chat |
| GET | `/computer/info` | CPU / RAM / disk / uptime |
| GET | `/trades/stats` | Win/loss/streak summary |
| POST | `/trades/intel` | DUR Trading Intelligence signal |
| GET/POST/PATCH/DELETE | `/trades` / `/trades/{id}` | Trade log CRUD |
| GET | `/spotify/auth` | Start or complete Spotify OAuth (dual-role endpoint) |
| GET | `/spotify/status` | `{"authorized": true/false}` |
| GET | `/health` | `{"status": "healthy"}` |

---

## Firestore Data Model

All data is scoped to `users/{uid}/`. No cross-user queries.

```
users/{uid}/
  profile                — name, email, currency, fcmToken, allocationRules
  bills/{id}             — name, amount, frequency, nextDueDate, isPaid,
                           autoPay, allocatedAmount, category, notes
  income/{id}            — source, amount, date, isRecurring, isAllocated
  savings_goals/{id}     — name, targetAmount, currentAmount, priority, isSystem
  investments/{id}       — assetType, capitalInvested, currentValue,
                           allocationBuffer, targetAllocationPct, maturityDate
  allocations/{id}       — full allocation result snapshot with aiMessage
  reserve_buffer         — single document: amount, updatedAt
  chat_messages/{id}     — role, content, timestamp, context ('finance'|'computer')
  trades/{id}            — symbol, type, entryPrice, exitPrice, profitLoss,
                           outcome, reasoning
  computer_commands/{id} — command, actions, timestamp, mode
```

**Investment asset types:**

- Lock-until-maturity (`allocationBuffer`): `treasuryBills`, `treasuryBonds`, `fixedDeposit`
- Toppable (direct top-up): `unitTrust`, `moneyMarketFund`, `mtnShares`, `airtelShares`, `realEstate`, `agribusiness`

**Firestore query rule:** Never chain two `.where()` — always use a single `.where()` and filter the remainder in Python to avoid requiring composite indexes.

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

Flutter's `freezed` writes `toJson()` in camelCase. Python uses snake_case. Each model's `from_firestore()` translates:

```python
# Reading
is_paid = data.get("isPaid", False)
next_due_date = data.get("nextDueDate", ...)

# Writing back
ref.update({"allocatedAmount": val, "updatedAt": SERVER_TIMESTAMP})
```

### ScreenUtil sizing

| Context | `ScreenUtilInit` design size |
|---------|------------------------------|
| `app.dart` (sidebar root) | 280×520 |
| `FinancePanelOverlay` (inner widget) | 360×800 with `MediaQuery(390×844)` override |

Never add a parent `ScreenUtilInit` around `FinancePanelOverlay`'s `MaterialApp.router`. The singleton re-initialises inside the overlay; a second outer one at the wrong display size corrupts all `.w`/`.h` values inside the panel.

### Platform-conditional WebView (trading charts)

```dart
if (defaultTargetPlatform == TargetPlatform.windows)
  Webview(windowsController)     // webview_windows ^0.2.2
else
  WebViewWidget(controller: mobileController)  // webview_flutter ^4.10.0
```

Neither package has an implementation on the other platform — always keep chart code behind the platform guard to avoid `MissingPluginException`.

### Bill Auto-Reset Service

`BillResetService` marks paid bills as unpaid and advances `nextDueDate` when the due date passes. Runs on `AppLifecycleState.resumed` via `WidgetsBindingObserver` in `_OpenDurAppState`. Starts when an auth user is present, stops on sign-out.

### News image pipeline

The news backend resolves images in priority order:

1. `media:thumbnail` / `media:content` in RSS feed (skip if `googleusercontent` host)
2. `<img>` tag in RSS `<description>` HTML — decode `lh3.googleusercontent.com/proxy/{base64}` to get the original URL
3. Decode Google News article identifier (`CBMi…` base64 protobuf) → extract real article URL → fetch `og:image` concurrently (4 s timeout per article)

All Google host checks use `_is_google_host(url)` which inspects `urlparse(url).netloc` — never `"google" in url`, which would falsely reject URLs containing `?utm_source=google` tracking params.

### Backend router registration order

In `trading.py`, the literal-path routes `/trades/stats` and `/trades/intel` must be defined **before** the wildcard `/{trade_id}` route to prevent FastAPI matching the string `"intel"` as a trade ID.
