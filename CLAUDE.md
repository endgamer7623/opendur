# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

---

## Commands

### Flutter

```bash
# Install dependencies
flutter pub get

# Generate code (Freezed models, Riverpod providers, JSON serializers)
flutter pub run build_runner build --delete-conflicting-outputs

# Run on Windows — COLD BUILD required for first run or after any C++ change
flutter clean && flutter run -d windows

# Hot restart after first Windows build (no native plugin changes)
flutter run -d windows

# Android emulator
flutter run -d emulator-5554

# Physical device with custom backend URL
flutter run --dart-define=API_BASE_URL=http://192.168.x.x:8000/api/v1
```

**Windows cold build requirement**: `webview_windows`, `window_manager`, `record`, and the custom `opendur/window_layer` MethodChannel are all C++ plugins. Any change to `.cpp`/`.h` files in `windows/runner/` requires `flutter clean && flutter run -d windows`. Hot restart is safe after the first successful cold build.

### Backend

```bash
cd backend
python -m venv .venv

# Windows
.venv\Scripts\Activate.ps1
# macOS / Linux
source .venv/bin/activate

pip install -r requirements.txt

# Start with hot reload
uvicorn main:app --reload --host 0.0.0.0 --port 8000

# Swagger UI
http://localhost:8000/docs
```

---

## Architecture

### Single Unified Mode

The app runs as a **280×520 always-on-top sidebar** anchored to the left edge of the screen. There is no mode switching — the old three-mode architecture (Mode 0 arch notch / Mode 1 finance / Wallpaper overlay) has been replaced by one unified screen.

```
UnifiedScreen (280×520, left edge, always-on-top)
  ArchWidget          — compact voice pill, continuous WASAPI listen, 8s watchdog
  WeatherWidget       — wttr.in + Lottie weather icons
  UnifiedSearchBar    — text → DUR AI
  _FinanceButton      — "Open Finances" tap trigger
  SlideshowWidget     — rates/quote/4 news slots/orb auto-rotation
  TimeDateWidget      — live clock

FinancePanelOverlay (slides up, window expands to 390×844)
  wallpaperRouterProvider GoRouter
  6-tab shell: Dashboard · Bills · Savings · Investments · Dur AI · Trading
```

### Window Lifecycle

```
setUnifiedMode()         → 280×520, always-on-top, x=0, y=180
  user opens finances
setUnifiedFinanceMode()  → 390×844, always-on-top, x=0, y=0
  user closes finance panel
setUnifiedMode()         → back to 280×520
```

`pinnedProvider` (bool) controls `windowManager.setAlwaysOnTop()` live — the pin button in the top-right corner of the sidebar.

### Voice Pipeline

```
ArchWidget.initState() → _startListening()
  VoiceService.listen(onResult, onSoundLevel, onComplete)
    WASAPI mic capture (record package)
    silence detection → buffer flush
    POST /api/v1/transcribe/audio (multipart WAV)
    AssemblyAI → text
  VoiceService: if finance keyword → financePanelStream.add(true)
                else → onResult(text, isFinal=true) → ArchWidget._handleUtterance()
                     → widget.onCommand(text) → ComputerControlService.chat()
                     → VoiceService.speak(reply) → ElevenLabs TTS
8-second watchdog Timer restarts dead sessions automatically
```

`UnifiedScreen._financeSub` listens on `VoiceService.financePanelStream` to open/close the finance panel.

### Finance Panel

`FinancePanelOverlay` uses `wallpaperRouterProvider` — a GoRouter with a separate `GlobalKey<NavigatorState>` — to isolate finance navigation from the root navigator. It wraps the panel in:

```dart
MediaQuery(size: Size(390, 844))
  ScreenUtilInit(360, 800)
    MaterialApp.router(routerConfig: wallpaperRouter)
```

**Critical**: `app.dart` has `ScreenUtilInit(280, 520)`. The finance panel re-initialises the singleton with its own `ScreenUtilInit(360, 800)` plus a `MediaQuery(390×844)` override. This produces scale ≈ 1.08, matching classic Mode 1 widget sizing. Adding an outer `ScreenUtilInit` to the finance panel's `MaterialApp.router` would pick up the wrong display size and corrupt all `.w`/`.h` values.

### Three runtime layers

| Layer | Technology |
|-------|-----------|
| Flutter app | Dart 3 / Flutter 3.11+ / Riverpod 2 |
| FastAPI backend | Python 3.12 / FastAPI 0.111 / Pydantic v2 |
| Google Firebase | Firestore + Auth + FCM |

### How data flows

- Flutter reads Firestore **directly** via SDK (real-time streams) for bills, savings, investments, income, chat history, trades.
- Flutter calls the **FastAPI backend** via Dio with Bearer JWT auth for: allocation runs, AI chat, computer control, AssemblyAI STT, trade CRUD, trading intelligence, news, villain quotes, exchange rates.
- The backend writes allocation results back to Firestore via `firebase-admin` SDK.

### Six app tabs (GoRouter shell — finance panel)

1. Dashboard — net worth, upcoming bills strip, quick stats
2. Bills — bill CRUD, pay/unpay, underfunded alerts
3. Savings — goal-based savings, progress cards
4. Investments — portfolio, asset allocation pie, ROI tracking
5. Dur AI — chat interface, DUR financial assistant
6. Trading — TradingView candlestick charts + trade log + DUR Trading Intelligence

---

## Slideshow Widget (`lib/features/unified/widgets/slideshow_widget.dart`)

Fixed 7-slide schedule (`_kSchedule` const):

| Index | Kind | Duration |
|-------|------|---------|
| 0 | `rates` | 10 s |
| 1 | `insight` (villain quote) | 10 s |
| 2–5 | `news` slots 0–3 | 10 s each |
| 6 | `orb` | 60 s |

**News rotation state** (`_newsSlotIndex`, `_newsSlotCount`): each of the 4 slots independently tracks which pool item it shows and how many times. After 3 shows, the slot advances by 4 positions in the pool (`+= _kNewsSlots`), keeping slots non-overlapping. The backend returns 12 headlines; 4 slots × 3 items per slot = full pool coverage before any repeat.

**Villain quote** is fetched from `/insight/villain-quote` — Ollama-generated daily (cached in-process per server run), falls back to a 30-quote hardcoded rotation keyed to day-of-year.

---

## Weather Widget (`lib/features/unified/widgets/weather_widget.dart`)

- Data: `wttr.in/?format=j1` (no API key needed)
- Lottie: Google Pixel Weather animations via `raw.githubusercontent.com/mrdarrengriffin/google-weather-icons/main/sets/lottie/phone_portrait/`
- Fallback: emoji text if `Lottie.network` fails

---

## News Backend (`backend/routers/news.py`)

Image resolution order (highest to lowest):
1. `media:thumbnail` / `media:content` in RSS (skip if `googleusercontent` host)
2. `<img>` in RSS `<description>` HTML — decode `lh3.googleusercontent.com/proxy/{base64}` to get the original image URL
3. Decode Google News article identifier (`CBMi…` base64 protobuf) to extract the real article URL → fetch `og:image` concurrently (4 s timeout per article)

**Key invariant**: all Google host checks use `_is_google_host(url)` which checks `urlparse(url).netloc` — never `"google" in url`, which falsely rejects URLs containing `?utm_source=google` tracking params.

Cached 15 minutes in-process. Log: `📰 [news] Fetched N headlines (X with images)`.

---

## Computer Control (Mode 0)

`call_mode0_llm()` in `backend/services/mode0_assistant.py`:
- Primary: Claude `claude-sonnet-4-6` with full 30-tool set, up to 12 iterations
- Fallback: Ollama with 16-tool slim set (`_OLLAMA_CORE_TOOLS`), 4 iterations max, **25-second hard `asyncio.wait_for` timeout**
- Last resort: plain `call_llm()` (no tools)

**Ollama slim tools** (`_OLLAMA_CORE_TOOLS`): `launch_app`, `capture_screen`, `get_system_info`, `mouse_click/move/scroll`, `type_text`, `key_press`, `open_url`, `play_on_spotify`, `open_movie`, `set_volume/mute/brightness`, `focus_window`, `close_window`.

`call_ollama_chat()` (used for villain quotes, financial chat) has a separate 30-second timeout.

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

### LLM decides, engine executes (allocation)

`llm_allocation_service.py` calls Claude for a structured `AllocationDecision` JSON. `allocation_engine.py` (pure function, no Firestore) executes deterministically from that decision. The router owns all DB reads before and all writes after.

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

Chart symbols: `FX:EURUSD`, `TVC:GOLD`, `TVC:SILVER`. Intervals: `'1'` (1m), `'5'` (5m), `'60'` (1h). Timezone: `Asia/Tokyo`.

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

## Firestore Data Model (path summary)

All data is scoped to `users/{uid}/`. No cross-user data.

```
users/{uid}/
  profile                — name, email, currency, fcmToken, allocationRules
  bills/{id}             — name, amount, frequency, nextDueDate, isPaid, autoPay,
                           allocatedAmount, category, notes
  income/{id}            — source, amount, date, isRecurring, isAllocated
  savings_goals/{id}     — name, targetAmount, currentAmount, priority, isSystem
  investments/{id}       — assetType, capitalInvested, currentValue, allocationBuffer,
                           targetAllocationPct, maturityDate
  allocations/{id}       — full allocation result snapshot with aiMessage
  reserve_buffer         — single document: amount, updatedAt
  chat_messages/{id}     — role, content, timestamp, context ('finance' | 'computer')
  trades/{id}            — symbol, type, entryPrice, exitPrice, profitLoss,
                           outcome, reasoning
  computer_commands/{id} — command, actions, timestamp, mode
```

### Investment asset types

- Lock-until-maturity (`allocationBuffer`): `treasuryBills`, `treasuryBonds`, `fixedDeposit`
- Toppable (direct top-up): `unitTrust`, `moneyMarketFund`, `mtnShares`, `airtelShares`, `realEstate`, `agribusiness`

---

## Backend Router Registration Order

In `backend/main.py`, `/trades/stats` and `/trades/intel` use literal path segments. Define fixed-path routes **before** `/{trade_id}` inside `trading.py`. Same rule applies to any resource router with wildcard ID routes.

---

## ScreenUtil Rules

| Context | ScreenUtilInit | Design size |
|---------|----------------|-------------|
| `app.dart` (sidebar root) | Yes | 280×520 |
| `FinancePanelOverlay` inner | Yes (inside widget) | 360×800 with `MediaQuery(390×844)` override |

Never add a parent `ScreenUtilInit` to `FinancePanelOverlay`'s `MaterialApp.router`. The singleton re-initialises inside the overlay's own `ScreenUtilInit`; a second outer one at the wrong display size corrupts all `.w`/`.h` values inside the panel.

---

## Windows Native Channel (`opendur/window_layer`)

Registered in `flutter_window.cpp` `OnCreate()` after `RegisterPlugins(...)`. The channel methods (`setWallpaperMode`, `exitWallpaperMode`, etc.) are legacy from the wallpaper mode and currently unused at runtime but remain compiled in the native layer.

---

## Code Generation

After editing any `@freezed`, `@riverpod`, or `@JsonSerializable` annotated class:

```bash
flutter pub run build_runner build --delete-conflicting-outputs
```

Generated files (`*.g.dart`, `*.freezed.dart`) are committed to the repo.
