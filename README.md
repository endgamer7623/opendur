# OpenDur — Your money. Your future. On autopilot.

OpenDur is an AI-powered personal finance and desktop assistant built for Windows (primary) and Android/iOS. It lives as a compact always-on-top sidebar on your desktop and combines a full financial management suite with a voice-driven computer control layer.

---

## What It Does

### Sidebar (Unified Screen)

The app runs as a **280×520 always-on-top sidebar** anchored to the left edge of the screen. It never interferes with other windows because it uses no click-through trickery — it is a compact, always-visible panel.

```
┌────────────────────────────┐  ← 280px wide
│  ● DUR  ∿∿∿               │  ← ArchWidget — voice pill, continuous WASAPI listen
│                            │
│  ☁ 24°C  Partly Cloudy    │  ← WeatherWidget — live wttr.in + Lottie animation
│    Feels 22°C · 71%       │
│                            │
│  ╔══════════════════════╗  │  ← UnifiedSearchBar — text → DUR AI
│  ║  Ask DUR…            ║  │
│  ╚══════════════════════╝  │
│                            │
│  ┌──────────────────────┐  │  ← "Open Finances" button
│  │  💼 Open Finances  ↑ │  │
│  └──────────────────────┘  │
│                            │
│  ┌──────────────────────┐  │  ← SlideshowWidget (auto-rotates)
│  │  LIVE RATES          │  │     • Exchange rates (10s)
│  │  EUR/USD  1.0823     │  │     • Villain quote (10s)
│  │  USD/UGX  3,720      │  │     • 4 news slides × 3 shows (10s each)
│  └──────────────────────┘  │     • AI orb with hints (60s)
│  ● ● — — — ○ ○            │
│                            │
│  Thursday                  │  ← TimeDateWidget — live clock
│  29 May 2026  14:32        │
└────────────────────────────┘
```

**Pin button** (top-right) toggles `always-on-top`. Unpinned = other apps can cover it.

### Finance Panel

Tapping "Open Finances" (or saying a finance command) **expands the window to 390×844** and slides a full finance app up from the bottom. The panel uses the same 6-tab GoRouter shell as the classic Mode 1 design.

```
Tabs: Dashboard · Bills · Savings · Investments · Dur AI · Trading
```

Close (↓ button, top-right) slides the panel back down and the window shrinks back to 280×520.

### Voice + AI

The **ArchWidget pill** continuously captures audio via WASAPI. Silence detection flushes the buffer → Whisper STT → intent parsing:

- Finance keywords (`"open finances"`, `"show my bills"`) → opens the finance panel
- Everything else → forwards to DUR AI (Mode 0 computer control)
- 8-second watchdog automatically restarts dead listening sessions

The **search bar** accepts typed commands with the same routing logic.

### Financial Management

When income is recorded, the allocation engine runs in 8 steps:

1. Score + rank bills by urgency (due date × amount)
2. Drain the reserve buffer into underfunded bills
3. Allocate fresh income to remaining bills
4. Refill reserve (only when all bills are fully covered)
5. Emergency mode check (emergency fund < 1 month expenses)
6. Allocate to savings goals (emergency fund first → by priority)
7. Allocate to investments (by target weight %)
8. Generate AI narrative explaining every decision

**Dur AI** (finance assistant) answers questions about your actual Firestore data — bills, savings, balances, ROI — not generic advice.

### DUR Trading Intelligence

`POST /api/v1/trades/intel` — called from the Trading tab.

1. Loads last 10 trades, computes P&L and consecutive streaks
2. Prepends live JST session context (time, open sessions, risk warnings)
3. Calls Claude with `web_search_20250305` — up to 5 live searches
4. Returns: **PAIR / DIRECTION / ENTRY / SL / TP / R:R / CONFIDENCE / REASON**

Built-in risk rules: no trade near high-impact news, R:R ≥ 1:1.5, mandatory SL, 3+ loss streak triggers break recommendation.

---

## Tech Stack

### Flutter App

| | |
|---|---|
| Language | Dart 3 |
| Framework | Flutter 3.11+ |
| State management | Riverpod 2 (`@riverpod` code-gen) |
| Navigation | GoRouter 13 (`wallpaperRouterProvider` for finance panel) |
| Data models | Freezed + JSON Serializable |
| HTTP client | Dio 5 (Bearer token auth) |
| Local cache | Hive Flutter |
| Charts | fl_chart, `webview_flutter` (Android/iOS), `webview_windows` (Windows WebView2) |
| UI scaling | flutter_screenutil — sidebar `280×520`, finance panel `360×800` design size |
| Lottie | `lottie ^3.1.0` — weather icons from Google Pixel Weather via raw.githubusercontent.com |
| Auth | Firebase Auth + Google Sign-In |
| Realtime DB | Cloud Firestore (direct SDK reads, real-time streams) |
| Push | Firebase Cloud Messaging + flutter_local_notifications |
| Window management | `window_manager ^0.3.9` |
| Voice capture | `record ^5.2.0` (WASAPI, real amplitude stream) |
| Text-to-speech | `flutter_tts ^4.0.0` |

### FastAPI Backend

| | |
|---|---|
| Language | Python 3.12 |
| Framework | FastAPI 0.111 + Uvicorn |
| Validation | Pydantic v2 |
| Database | Cloud Firestore (via `firebase-admin`) |
| Auth | Firebase ID token verification |
| AI — Primary | Anthropic Claude `claude-sonnet-4-6` |
| AI — Fallback | OpenAI GPT-4o → Ollama (`qwen2.5` local, 25 s timeout) |
| STT | faster-whisper (local) |
| Computer control | `pyautogui`, `psutil`, `pygetwindow`, `mss` |
| News images | Google News RSS + base64 URL decode + `og:image` scrape (BeautifulSoup) |
| Scheduler | APScheduler (daily reminders, auto-pay) |

---

## Architecture

```
┌────────────────────────────────────────────────────────────────┐
│                        Flutter App                             │
│                                                                │
│   UnifiedScreen (280×520 sidebar, left edge, always-on-top)   │
│   ┌─────────────────────────────────────────────────────────┐  │
│   │  ArchWidget      — voice pill, WASAPI continuous listen │  │
│   │  WeatherWidget   — wttr.in + Lottie animation           │  │
│   │  UnifiedSearchBar— text → DUR AI                        │  │
│   │  SlideshowWidget — rates/quote/news/orb auto-rotation   │  │
│   │  TimeDateWidget  — live clock                           │  │
│   └─────────────────────────────────────────────────────────┘  │
│                                                                │
│   FinancePanelOverlay (slides up, window → 390×844)           │
│   ┌─────────────────────────────────────────────────────────┐  │
│   │  wallpaperRouterProvider GoRouter                       │  │
│   │  Dashboard · Bills · Savings · Investments · Dur · Trade│  │
│   └─────────────────────────────────────────────────────────┘  │
│                                                                │
│   Riverpod:  financePanelProvider  pinnedProvider             │
│              authStateProvider     exchangeRatesProvider       │
│   Services:  VoiceService  ComputerControlService             │
│              BillResetService  ProactiveService                │
│                                                                │
│   WindowManagerHelper                                          │
│     setUnifiedMode()        → 280×520, always-on-top, x=0    │
│     setUnifiedFinanceMode() → 390×844, always-on-top, y=0    │
└──────────────────────┬──────────────────┬──────────────────────┘
                       │ Firestore SDK    │ Dio HTTPS + Firebase JWT
                       │ (real-time)      │ (allocation, AI, control)
                       ▼                  ▼
┌──────────────────────────────────────────────────────────────────┐
│  Google Firebase              FastAPI Backend (:8000)            │
│  Firestore  Auth  FCM         /auth  /bills  /savings            │
│                               /investments  /income  /allocation │
│                               /assistant  /settings  /trades     │
│                               /computer  /transcribe  /rates     │
│                               /news  /insight                    │
│                                                                  │
│                               LLM chain:                         │
│                                 Claude sonnet-4-6 (primary)      │
│                                 GPT-4o (fallback)                │
│                                 Ollama local (last resort, 25s)  │
└──────────────────────────────────────────────────────────────────┘
```

---

## Slideshow Widget

The slideshow auto-rotates through 7 fixed slides (7-position schedule):

| Slot | Content | Duration |
|------|---------|---------|
| 0 | Live exchange rates (EUR/USD, USD/UGX, JPY/USD, UGX/USD) | 10 s |
| 1 | Villain/antihero quote — Ollama-generated daily, hardcoded offline fallback | 10 s |
| 2–5 | 4 news slots (see below) | 10 s each |
| 6 | AI orb with rotating hint text | 60 s |

**News rotation:** The backend fetches 12+ headlines across 7 interest categories. Each of the 4 news slots independently cycles through the pool — a headline is shown 3 times in its slot before advancing 4 positions to the next item, keeping all 4 slots showing different articles.

**Interest categories:** Technology (phones, laptops, GPUs, Intel/AMD/Nvidia, Apple, Samsung, Microsoft, Lenovo) · Uganda · Cars & F1 · Space & Rockets · Aviation · Gaming (Xbox, PlayStation, Nintendo) · Robotics

---

## Firestore Data Model

```
users/{uid}/
  profile                — name, email, currency, fcmToken, allocationRules
  bills/{id}             — name, amount, frequency, nextDueDate, isPaid,
                           autoPay, allocatedAmount, category, notes
  income/{id}            — source, amount, date, isRecurring, isAllocated
  savings_goals/{id}     — name, targetAmount, currentAmount, priority, isSystem
  investments/{id}       — assetType, capitalInvested, currentValue,
                           allocationBuffer, targetAllocationPct, maturityDate
  allocations/{id}       — full allocation result snapshot + aiMessage
  reserve_buffer         — amount, updatedAt (single document)
  chat_messages/{id}     — role, content, timestamp, context
  trades/{id}            — symbol, type, entryPrice, exitPrice, profitLoss,
                           outcome, reasoning
  computer_commands/{id} — command, actions, timestamp, mode
```

**Investment asset types:**

| Type | Behaviour |
|------|-----------|
| `treasuryBills`, `treasuryBonds`, `fixedDeposit` | Lock-until-maturity — allocation goes to `allocationBuffer` |
| `unitTrust`, `moneyMarketFund`, `mtnShares`, `airtelShares`, `realEstate`, `agribusiness` | Toppable — allocation added to `currentValue` directly |

---

## Allocation Flow

```
POST /api/v1/allocation/run
  └─ context_builder.py        — load bills, savings, investments, reserve from Firestore
  └─ llm_allocation_service.py — Claude → structured AllocationDecision JSON
  └─ allocation_engine.py      — pure 8-step function (no Firestore I/O)
       Step 1: Score + rank bills by urgency
       Step 2: Drain reserve buffer into bills
       Step 3: Allocate fresh income to remaining bills
       Step 4: Rebuild reserve (only when all bills clear)
       Step 5: Emergency mode check (emergency fund < 1 month expenses)
       Step 6: Savings allocation (emergency fund first → goals by priority)
       Step 7: Investment allocation (by target weight %)
       Step 8: Build status + AI narrative message
  └─ allocation.py router      — write results back to Firestore
```

---

## Mode 0 — Computer Control

When DUR receives a non-finance voice or text command it runs a tool-use loop:

```
ArchWidget / UnifiedSearchBar
  → VoiceService (WASAPI → Whisper STT)
  → ComputerControlService.chat()
  → POST /api/v1/computer/chat
  → mode0_assistant.py
      Primary:  Claude claude-sonnet-4-6 (tool-use, up to 12 iterations)
      Fallback: Ollama qwen2.5 (16 slim tools, 4 iterations, 25 s timeout)
      Last:     plain call_llm() (no tools)
  → VoiceService.speak(reply) → ElevenLabs TTS
```

**Tools available to Claude** (full set, 30 tools): `launch_app`, `capture_screen`, `mouse_click`, `type_text`, `key_press`, `open_url`, `play_on_spotify`, `open_movie`, `set_volume`, `set_brightness`, file operations, window management, reminders, `web_search`.

**Tools available to Ollama** (slim set, 16 tools): the most commonly used subset — `launch_app`, `capture_screen`, `mouse_click/move/scroll`, `type_text`, `key_press`, `open_url`, `play_on_spotify`, `open_movie`, `set_volume/mute/brightness`, `focus_window`, `close_window`.

---

## Background Jobs (APScheduler)

| Job | Schedule | What it does |
|-----|----------|-------------|
| Bill reminders | Daily 08:00 JST | FCM push for bills due soon |
| Auto-pay trigger | Daily 06:00 JST | Marks auto-pay bills as paid when due |
| Underfunded check | Daily 09:00 JST | Alerts on bills that can't be covered |
| USE price sync | Weekly | Uganda Securities Exchange price update |

**BillResetService** (Flutter) also runs on every app resume: marks paid bills as unpaid and advances `nextDueDate` when the due date has passed.

---

## API Reference

| Method | Path | Auth | Description |
|--------|------|------|-------------|
| `POST` | `/api/v1/auth/register` | Yes | Create user profile |
| `GET` | `/api/v1/auth/profile` | Yes | Get user profile |
| `POST` | `/api/v1/bills` | Yes | Create bill |
| `GET` | `/api/v1/bills` | Yes | List bills |
| `PATCH` | `/api/v1/bills/{id}/pay` | Yes | Mark paid / unpaid |
| `POST` | `/api/v1/income` | Yes | Log income entry |
| `POST` | `/api/v1/allocation/run` | Yes | Run LLM + engine allocation |
| `GET` | `/api/v1/allocation/history` | Yes | Past allocation results |
| `POST` | `/api/v1/assistant/chat` | Yes | Dur AI finance chat |
| `GET` | `/api/v1/assistant/proactive` | Yes | Proactive screen insight |
| `POST` | `/api/v1/trades` | Yes | Log trade |
| `GET` | `/api/v1/trades/stats` | Yes | Win rate, avg P&L, streaks |
| `POST` | `/api/v1/trades/intel` | Yes | DUR Trading Intelligence |
| `POST` | `/api/v1/computer/chat` | Yes | Computer control (tool-use loop) |
| `GET` | `/api/v1/computer/info` | Yes | System info (CPU/RAM/Disk) |
| `POST` | `/api/v1/transcribe/audio` | Yes | Whisper STT — audio → text |
| `GET` | `/api/v1/rates` | Yes | Exchange rates |
| `GET` | `/api/v1/news/headlines` | No | Interest-based news (cached 15 min) |
| `GET` | `/api/v1/insight/villain-quote` | No | Daily villain quote (cached daily) |

All endpoints require `Authorization: Bearer <Firebase ID token>` unless marked No.

---

## Project Structure

```
opendur/
├── lib/
│   ├── main.dart                         # Firebase, Hive, window_manager init
│   ├── app.dart                          # Root widget — ScreenUtilInit(280×520) → UnifiedScreen
│   ├── core/
│   │   ├── constants/app_colors.dart     # Design tokens (durDark, durGold, durSurface…)
│   │   ├── providers/
│   │   │   └── app_mode_provider.dart    # financePanelProvider, pinnedProvider
│   │   ├── services/
│   │   │   ├── voice_service.dart        # WASAPI → Whisper → TTS; financePanelStream
│   │   │   ├── computer_control_service.dart  # chat() + getSystemInfo()
│   │   │   ├── proactive_service.dart    # Budget-limited proactive insights
│   │   │   ├── bill_reset_service.dart   # Auto-advance bill due dates on resume
│   │   │   ├── api_service.dart          # Dio singleton with Firebase JWT interceptor
│   │   │   └── notification_service.dart # FCM + local notifications
│   │   ├── theme/app_theme.dart          # ThemeData dark + light
│   │   └── utils/
│   │       ├── window_manager_helper.dart # setUnifiedMode / setUnifiedFinanceMode
│   │       └── window_layer_helper.dart  # MethodChannel 'opendur/window_layer' (legacy)
│   ├── features/
│   │   ├── unified/
│   │   │   ├── unified_screen.dart       # Root screen — sidebar + finance panel overlay
│   │   │   └── widgets/
│   │   │       ├── arch_widget.dart      # Voice pill (continuous listen + 8s watchdog)
│   │   │       ├── weather_widget.dart   # wttr.in weather + Google Pixel Lottie icons
│   │   │       ├── unified_search_bar.dart # Text input → DUR AI
│   │   │       ├── slideshow_widget.dart # Rates/quote/news/orb rotation
│   │   │       ├── time_date_widget.dart # Live clock
│   │   │       └── finance_panel_overlay.dart # Full finance panel (slides up)
│   │   ├── mode0/
│   │   │   └── presentation/widgets/
│   │   │       └── voice_visualizer.dart # Waveform bars (used by ArchWidget)
│   │   ├── wallpaper/
│   │   │   └── wallpaper_router.dart     # GoRouter for finance panel (6-tab shell)
│   │   ├── dashboard/
│   │   ├── bills/
│   │   ├── savings/
│   │   ├── investments/
│   │   ├── income/
│   │   ├── ai_assistant/
│   │   ├── trading/
│   │   └── settings/
│   └── shared/
│       ├── providers/user_provider.dart
│       └── widgets/
│
├── backend/
│   ├── main.py                           # FastAPI app, lifespan, router registration
│   ├── core/
│   │   ├── config.py                     # Pydantic settings (env vars)
│   │   ├── firebase_admin.py             # firebase-admin init
│   │   └── dependencies.py              # get_current_uid, get_firestore
│   ├── routers/
│   │   ├── auth.py                       # /auth
│   │   ├── bills.py                      # /bills
│   │   ├── savings.py                    # /savings/goals
│   │   ├── investments.py                # /investments
│   │   ├── income.py                     # /income
│   │   ├── allocation.py                 # /allocation
│   │   ├── assistant.py                  # /assistant
│   │   ├── trading.py                    # /trades (intel + stats registered before /{id})
│   │   ├── computer.py                   # /computer (AI + system info + screenshot)
│   │   ├── transcribe.py                 # /transcribe (Whisper STT)
│   │   ├── rates.py                      # /rates (exchange rates)
│   │   ├── news.py                       # /news/headlines (Google News RSS + og:image)
│   │   ├── insight.py                    # /insight/villain-quote (Ollama + fallback)
│   │   └── settings_router.py            # /settings
│   ├── models/
│   │   ├── bill.py
│   │   ├── investment.py
│   │   ├── allocation_decision.py        # LLM output schema
│   │   └── allocation_result.py          # API response schema
│   └── services/
│       ├── dur_assistant.py              # build_system_prompt, call_llm, call_trading_llm
│       ├── llm_allocation_service.py     # Claude/OpenAI → AllocationDecision
│       ├── allocation_engine.py          # Pure 8-step allocation algorithm
│       ├── context_builder.py            # Assemble FinancialContext from Firestore
│       ├── computer_service.py           # pyautogui / psutil / mss wrappers
│       ├── mode0_assistant.py            # Computer control tool-use loop
│       ├── ollama_service.py             # Local LLM fallback (25 s timeout, slim tools)
│       ├── fast_path_service.py          # Rule-based fast path for simple commands
│       └── scheduler.py                  # APScheduler daily jobs
│
├── windows/
│   └── runner/
│       ├── flutter_window.cpp/.h         # Registers 'opendur/window_layer' MethodChannel
│       └── win32_window.cpp/.h           # Zone hit-testing, SetWallpaperMode (legacy)
│
├── pubspec.yaml
├── CLAUDE.md                             # Dev guide for Claude Code
└── README.md                             # This file
```

---

## Quick Start

### Prerequisites

| Tool | Minimum version |
|------|----------------|
| Flutter SDK | 3.11.5 |
| Python | 3.12 |
| Firebase CLI | latest (`npm i -g firebase-tools`) |
| Visual Studio Build Tools | 2022 (Windows native build) |
| Windows SDK | 10.0.22000+ |

### 1 — Install

```bash
git clone <repo-url>
cd opendur
flutter pub get
flutter pub run build_runner build --delete-conflicting-outputs
```

### 2 — Firebase

```bash
dart pub global activate flutterfire_cli
flutterfire configure   # updates lib/firebase_options.dart
```

Download `google-services.json` → `android/app/`. Generate a service account key → `backend/serviceAccountKey.json`.

### 3 — Backend

```bash
cd backend
python -m venv .venv
.venv\Scripts\Activate.ps1   # Windows
# source .venv/bin/activate  # macOS / Linux

pip install -r requirements.txt
cp .env.example .env          # fill in keys
uvicorn main:app --reload --host 0.0.0.0 --port 8000
# Swagger → http://localhost:8000/docs
```

Minimum `.env`:
```env
ANTHROPIC_API_KEY=sk-ant-...
OPENAI_API_KEY=sk-...
ALLOWED_ORIGINS=http://localhost:8000
```

### 4 — Run

```bash
# Windows — cold build required on first run or after any C++ change
flutter clean && flutter run -d windows

# Hot restart after first build (no native plugin changes)
flutter run -d windows

# Android emulator
flutter run -d emulator-5554

# Physical device with custom backend URL
flutter run --dart-define=API_BASE_URL=http://192.168.x.x:8000/api/v1
```

> **Windows cold build:** `webview_windows`, `window_manager`, `record`, and the `opendur/window_layer` MethodChannel are all C++ plugins. Any change to `.cpp`/`.h` files requires `flutter clean && flutter run`. Hot restart is safe after the first successful cold build.

---

## Environment Variables

| Variable | Required | Description |
|----------|----------|-------------|
| `ANTHROPIC_API_KEY` | Yes* | Claude API key (primary LLM) |
| `OPENAI_API_KEY` | Yes* | OpenAI key (fallback LLM + Whisper) |
| `ALLOWED_ORIGINS` | Yes | Comma-separated CORS origins |
| `OLLAMA_BASE_URL` | No | Local Ollama URL (default: `http://localhost:11434`) |
| `OLLAMA_MODEL` | No | Ollama model (default: `qwen2.5:7b`) |
| `ENVIRONMENT` | No | `development` or `production` |

\* At least one of `ANTHROPIC_API_KEY` or `OPENAI_API_KEY` is needed. Ollama is used as last resort with no key.

---

## Key Design Decisions

- **Single unified screen.** The old three-mode architecture (Mode 0 notch / Mode 1 finance / Wallpaper overlay) was replaced by a single 280×520 sidebar. The finance panel is an overlay that slides up inside the same window, which expands to 390×844 to render it at its design size.

- **Firestore as source of truth.** Flutter reads via real-time SDK streams. The backend only writes — allocation results, computer commands — via `firebase-admin`. No REST layer for CRUD reads.

- **camelCase in Firestore, snake_case in Python.** `freezed` writes camelCase. Python models translate in `from_firestore()`.

- **Single-field Firestore queries.** Never chain two `.where()` — composite index required. Additional filtering in Python.

- **LLM decides, engine calculates.** `allocation_engine.py` is a pure function. The LLM produces `AllocationDecision` JSON; the engine executes deterministically from it.

- **Dual WebView for charts.** `webview_flutter` on Android/iOS; `webview_windows` on Windows. Neither has a platform implementation for the other — always guard behind `defaultTargetPlatform`.

- **ScreenUtilInit placement.** Outer `app.dart` uses `ScreenUtilInit(280, 520)` for the sidebar. `FinancePanelOverlay` has its own inner `ScreenUtilInit(360, 800)` + `MediaQuery(size: 390×844)` — isolating the panel's scale factor from the sidebar's.

- **Ollama 25-second hard timeout.** When both Claude and OpenAI are unavailable, Ollama gets 25 seconds for the Mode 0 tool-use loop. It uses a 16-tool slim set (vs. 30 for Claude) to reduce prompt length and generation time.

- **News image pipeline.** Google News RSS `lh3.googleusercontent.com/proxy/` thumbnails are decoded from their base64 content to get the original image URL. Google News article links (`CBMi…` identifiers) are decoded from base64 protobuf to extract the real article URL, then `og:image` is fetched concurrently with a 4-second timeout. UTM tracking params (`?utm_source=google`) are handled by checking only the URL host, not the full string.

---

## Debug Log Emoji Convention

### Backend

| Emoji | Meaning |
|-------|---------|
| 🤖 | DUR AI assistant boundary |
| 🖥️ | Computer control / Mode 0 |
| 🦙 | Ollama local LLM |
| 🟣 | Anthropic Claude call |
| 🟢 | OpenAI call |
| 📰 | News fetch |
| 💡 | Insight / villain quote |
| 🔊 | TTS (ElevenLabs) |
| 🎙️ | Whisper transcription |
| ✅ | Success |
| ❌ | Hard failure |
| ⚠️ | Non-fatal skip |
| ⏱️ | Timeout |

### Flutter

| Emoji | Meaning |
|-------|---------|
| 🔄 | Window transition |
| 🎙️ | VoiceService / ArchWidget |
| 🖥️ | ComputerControlService |
| 💬 | ChatRepository |
| 🔔 | BillResetService |

---

## License

Private — all rights reserved.
