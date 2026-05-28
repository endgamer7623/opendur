# OpenDur — System Architecture

## Overview

OpenDur is a full-stack personal finance and desktop assistant with three runtime layers:

| Layer | Technology | Role |
|-------|-----------|------|
| Flutter app | Dart 3 / Flutter 3.11+ / Riverpod 2 | UI, local state, direct Firestore reads |
| FastAPI backend | Python 3.12 / FastAPI 0.111 | Business logic, LLM calls, scheduled jobs |
| Google Firebase | Firestore + Auth + FCM | Persistent store, identity, push notifications |

The Flutter app reads Firestore directly (real-time SDK) for most data. The FastAPI backend is called only for operations requiring server-side logic: allocation runs, AI assistant chat, computer control, news, and background jobs.

---

## High-Level Diagram

```
┌────────────────────────────────────────────────────────────────────┐
│                           Flutter App                              │
│                                                                    │
│  UnifiedScreen (280×520 sidebar, always-on-top, left edge)        │
│                                                                    │
│  ArchWidget  WeatherWidget  SearchBar  Slideshow  TimeDateWidget   │
│        └──────────────────────┬────────────────────┘              │
│                        Riverpod Providers                          │
│              financePanelProvider   pinnedProvider                 │
│              authStateProvider      exchangeRatesProvider          │
│                                                                    │
│  FinancePanelOverlay (slides up, window expands to 390×844)       │
│  ┌────────────────────────────────────────────────────────────┐    │
│  │  wallpaperRouterProvider GoRouter (separate navigator key)  │    │
│  │  Dashboard · Bills · Savings · Investments · Dur · Trading  │    │
│  └────────────────────────────────────────────────────────────┘    │
│                                                                    │
│  Services: VoiceService  ComputerControlService                    │
│            BillResetService  ProactiveService                      │
│  Window:   WindowManagerHelper  (setUnifiedMode / setUnifiedFinanceMode) │
│                                                                    │
│       Firestore SDK                  Dio HTTP Client               │
│    (StreamBuilder / watch)        Bearer <Firebase JWT>            │
└────────────┬──────────────────────────────────┬────────────────────┘
             │ real-time snapshots              │ HTTPS REST
             ▼                                  ▼
┌──────────────────────────┐    ┌───────────────────────────────────┐
│     Google Firestore     │◄───│         FastAPI Backend (:8000)   │
│  (camelCase documents)   │    │                                   │
└──────────────────────────┘    │  /auth  /bills  /savings          │
             ▲                  │  /investments  /income            │
             │ firebase-admin   │  /allocation  /assistant          │
             │ SDK writes       │  /settings  /rates                │
┌────────────┴─────────────┐    │  /trades  /computer               │
│    Firebase Auth         │    │  /transcribe  /news  /insight     │
│  (ID token verification) │    │                                   │
└──────────────────────────┘    │  LLM chain:                       │
                                │    Claude sonnet-4-6 (primary)    │
                                │    GPT-4o (fallback)              │
                                │    Ollama local (last resort, 25s)│
                                │  Allocation Engine (pure fn)      │
                                │  Trading Intel (web_search)       │
                                │  APScheduler (daily jobs)         │
                                └───────────────────────────────────┘
                    ┌──────────────────────────────────┐
                    │     Firebase Cloud Messaging      │
                    │  (bill reminders, underfunded)    │
                    └──────────────────────────────────┘
```

---

## UnifiedScreen Layout

```
┌────────────────────────────┐  280px wide, 520px tall
│  ● DUR  ∿∿∿           📌  │  ArchWidget (voice pill) + pin button
│                            │
│  ☁ 24°C  Partly Cloudy    │  WeatherWidget
│    Feels 22°C · 71%        │
│                            │
│  ╔══════════════════════╗  │  UnifiedSearchBar
│  ║  Ask DUR…            ║  │
│  ╚══════════════════════╝  │
│                            │
│  ┌──────────────────────┐  │  Finance button
│  │  💼 Open Finances  ↑ │  │
│  └──────────────────────┘  │
│                            │
│  ┌──────────────────────┐  │  SlideshowWidget
│  │  [rates/quote/news/orb]  │
│  └──────────────────────┘  │
│  ● ● — — — ○ ○            │  Progress dots
│                            │
│  Thursday                  │  TimeDateWidget
│  29 May 2026  14:32        │
└────────────────────────────┘
```

---

## Window State Machine

```
App starts
  → WindowManagerHelper.setUnifiedMode()
  → 280×520, always-on-top=true, x=0, y=180, no title bar

User opens finance panel (voice / button / search)
  → WindowManagerHelper.setUnifiedFinanceMode()
  → 390×844, always-on-top=true, x=0, y=0
  → FinancePanelOverlay slides up (AnimationController)

User closes finance panel (↓ button)
  → AnimationController.reverse()
  → WindowManagerHelper.setUnifiedMode()
  → back to 280×520

Pin toggle (📌 button)
  → windowManager.setAlwaysOnTop(bool)
  → Unpinned = other apps can layer on top
```

---

## Finance Panel Rendering

`FinancePanelOverlay` embeds a full `MaterialApp.router` inside `UnifiedScreen`'s `Stack`. The panel needs to render at Mode 1 scale (originally designed for a 390×844 phone screen) — so it isolates its own ScreenUtil singleton:

```
MediaQuery(size: Size(390, 844))
  └─ ScreenUtilInit(designSize: Size(360, 800), minTextAdapt: true)
       └─ MaterialApp.router(routerConfig: wallpaperRouterProvider)
            └─ _PanelShell (NavigationBar + 6 routes)
```

Scale = 390/360 ≈ 1.08, which is correct for all `.w`/`.h` finance screen values.

The `wallpaperRouterProvider` uses a dedicated `GlobalKey<NavigatorState>` so back-navigation inside the panel never interacts with the sidebar's widget tree.

---

## Authentication Flow

```
1. User taps "Sign in with Google"
         │
         ▼
2. FirebaseAuth.signInWithGoogle()
   → Firebase returns UserCredential + ID token
         │
         ▼
3. Flutter: authStateProvider (StreamProvider) updates
   → UnifiedScreen becomes active
   → BillResetService.start() — begins monitoring bill due dates
   → ComputerControlService.getSystemInfo() deferred post-frame
         │
         ▼
4. Backend calls: Dio interceptor attaches Bearer <ID token> to every request
   → FastAPI get_current_uid() verifies token with firebase-admin
   → Returns uid → scopes all Firestore queries to users/{uid}/
```

---

## Slideshow Schedule

Fixed 7-slot schedule (never changes based on news count):

```
Slot 0: _SlideKind.rates   (10s)  — live exchange rates, tap → opens finance panel
Slot 1: _SlideKind.insight (10s)  — villain/antihero quote (Ollama or hardcoded)
Slot 2: _SlideKind.news    (10s)  — news slot 0
Slot 3: _SlideKind.news    (10s)  — news slot 1
Slot 4: _SlideKind.news    (10s)  — news slot 2
Slot 5: _SlideKind.news    (10s)  — news slot 3
Slot 6: _SlideKind.orb     (60s)  — AI orb with rotating hint text
```

Each news slot independently cycles through the 12-item pool:
- Slot 0: items [0 → 4 → 8 → 0 …]
- Slot 1: items [1 → 5 → 9 → 1 …]
- Slot 2: items [2 → 6 → 10 → 2 …]
- Slot 3: items [3 → 7 → 11 → 3 …]

After 3 showings of its current item, a slot advances by 4 (`_kNewsSlots`).

---

## News Image Pipeline

Google News RSS does not include direct article image URLs. The backend resolves images in three steps per article:

```
1. RSS media tags (media:thumbnail / media:content)
   → if URL host is not Google → use directly

2. <img> in <description> HTML (BeautifulSoup parse)
   → if lh3.googleusercontent.com/proxy/{base64}
     → decode base64 → get original image URL
   → if non-Google host → use directly

3. Decode Google News article URL:
   → /articles/CBMi{base64_protobuf}
   → base64 decode → scan bytes for embedded https:// URL
   → filter: host must not be google.com/googleapis/gstatic/googleusercontent
   → fetch og:image / twitter:image from real article URL (4s timeout)
   → runs concurrently across all articles in a category
```

**Important**: Google host filtering checks `urlparse(url).netloc` only — not the full URL string. Article URLs often contain `?utm_source=google` tracking params; checking the full string would falsely reject valid image URLs.

---

## LLM Routing

### Computer Control (Mode 0)

```
POST /api/v1/computer/chat
  └─ mode0_assistant.call_mode0_llm()

  if ANTHROPIC_API_KEY present:
    Claude claude-sonnet-4-6
    30 tools, up to 12 iterations
    ↓ on failure (400/429/network)

  if Ollama configured:
    Ollama qwen2.5 (local)
    16 slim tools (_OLLAMA_CORE_TOOLS)
    4 iterations max
    asyncio.wait_for(timeout=25.0)
    ↓ on timeout or failure

  Plain call_llm() — no tools, just text response
  ↓ if all fail
  "I'm having trouble connecting right now."
```

### Finance Assistant

```
POST /api/v1/assistant/chat
  └─ dur_assistant.call_llm()
  Claude (primary) → OpenAI GPT-4o (fallback) → Ollama (last resort, 30s timeout)
```

### Allocation

```
POST /api/v1/allocation/run
  └─ llm_allocation_service.LLMAllocationService.decide()
  Claude (primary) → OpenAI GPT-4o (fallback)
  → Must return valid AllocationDecision JSON
  → allocation_engine.py executes it deterministically
```

### Trading Intelligence

```
POST /api/v1/trades/intel
  └─ dur_assistant.call_trading_llm()
  Claude only (needs web_search_20250305 tool)
  Up to 5 web searches, 6 tool-use iterations
  → falls back to plain call_llm() if Claude unavailable
```

---

## Allocation Engine (8 Steps)

Pure function in `backend/services/allocation_engine.py` — no I/O, no side effects:

```
Input:  FinancialContext (bills, savings goals, investments, reserve, income amount)
Output: AllocationResult (amounts per bill/goal/investment + reserve delta + message)

Step 1: Score bills by urgency (days overdue × amount weight)
Step 2: Drain existing reserve_buffer into underfunded bills
Step 3: Allocate fresh income to remaining bill balances
Step 4: Refill reserve buffer (only when all bills ≥ 100% funded)
Step 5: Emergency check — if emergency savings < 1 month expenses → priority refill
Step 6: Savings allocation — emergency fund → goals ordered by priority score
Step 7: Investment allocation — by targetAllocationPct weight
Step 8: Generate status flags + AI narrative message via Claude
```

The LLM produces an `AllocationDecision` JSON (which bills to fund, how much reserve to keep, etc.) that the engine executes. The engine is testable in isolation without any LLM or Firestore.

---

## Background Jobs

`backend/services/scheduler.py` runs APScheduler jobs on the FastAPI lifespan:

| Job | Schedule (JST) | Action |
|-----|---------------|--------|
| Bill reminders | 08:00 daily | FCM push for bills due within configured days |
| Auto-pay | 06:00 daily | Marks `autoPay=true` bills as paid when due |
| Underfunded alert | 09:00 daily | FCM push if any bill < 100% funded |
| USE price sync | Weekly | Uganda Securities Exchange share prices |

**BillResetService** (Flutter) runs on every `AppLifecycleState.resumed`: marks paid bills as unpaid and advances `nextDueDate` forward when the due date has passed.

---

## Firestore Document Structure

All documents are scoped under `users/{uid}/` — no cross-user reads or writes anywhere in the codebase.

```
users/{uid}/
  profile
    name: string
    email: string
    currency: string          // "UGX"
    fcmToken: string
    allocationRules: map

  bills/{id}
    name: string
    amount: number
    frequency: string         // "monthly" | "weekly" | "annual" | "one-time"
    nextDueDate: timestamp
    isPaid: bool
    autoPay: bool
    allocatedAmount: number
    category: string
    notes: string

  income/{id}
    source: string
    amount: number
    date: timestamp
    isRecurring: bool
    isAllocated: bool

  savings_goals/{id}
    name: string
    targetAmount: number
    currentAmount: number
    priority: number          // 1 = highest
    isSystem: bool            // true for emergency fund

  investments/{id}
    assetType: string
    capitalInvested: number
    currentValue: number
    allocationBuffer: number  // pending deployment for lock-until-maturity types
    targetAllocationPct: number
    maturityDate: timestamp | null

  allocations/{id}
    incomeId: string
    totalIncome: number
    billsAllocated: number
    savingsAllocated: number
    investmentsAllocated: number
    reserveAdded: number
    status: string
    aiMessage: string
    createdAt: timestamp

  reserve_buffer              // single document
    amount: number
    updatedAt: timestamp

  chat_messages/{id}
    role: string              // "user" | "assistant"
    content: string
    timestamp: timestamp
    context: string           // "finance" | "computer"

  trades/{id}
    symbol: string
    type: string              // "BUY" | "SELL"
    entryPrice: number
    exitPrice: number | null
    profitLoss: number | null
    outcome: string | null    // "WIN" | "LOSS" | "BE"
    reasoning: string

  computer_commands/{id}
    command: string
    actions: list
    timestamp: timestamp
    mode: string
```

---

## Key Invariants

1. **Firestore writes use camelCase.** `freezed` serialises camelCase; Python models translate via `from_firestore()`. Always write back as camelCase.

2. **Single `.where()` per Firestore query.** Chaining two creates a composite index requirement. Filter in Python instead.

3. **`/trades/intel` and `/trades/stats` before `/{trade_id}`.** FastAPI matches routes top-down; literal segments must come before path parameters.

4. **FinancePanelOverlay has its own ScreenUtilInit.** The outer `app.dart` uses `ScreenUtilInit(280, 520)`. The panel re-initialises inside with `ScreenUtilInit(360, 800)` + `MediaQuery(390×844)`. Do not add another ScreenUtilInit between them.

5. **WebView is platform-conditional.** `webview_flutter` and `webview_windows` have no cross-platform implementations. All chart widget code must be guarded by `defaultTargetPlatform == TargetPlatform.windows`.

6. **Google URL host check uses `urlparse().netloc`.** Never `"google" in full_url` — UTM params break this.
