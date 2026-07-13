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
             │ SDK writes       │  /settings  /rates  /evidence     │
┌────────────┴─────────────┐    │  /trades  /computer  /gmail       │
│    Firebase Auth         │    │  /transcribe  /news  /insight     │
│  (ID token verification) │    │  /sports  /health  /spotify       │
└──────────────────────────┘    │  LLM chain:                       │
                                │    Claude sonnet-4-6 (primary)    │
                                │    GPT-4o (fallback)              │
                                │    Ollama local/cloud (25s max)   │
                                │  Allocation v3 — LLM decides fully│
                                │  Evidence & Reconciliation        │
                                │    (SMS/Gmail → fuzzy match)      │
                                │  Tier-2 Opinions (Mistral Medium) │
                                │  Trading Intel (web_search)       │
                                │  API Health + Quota tracking      │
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
  Claude + OpenAI GPT-4o + Ollama race in parallel; judge synthesises (≥2 cloud
  candidates) or the sole survivor returns directly.
  → executes create/update/delete/fund/allocate actions embedded in the reply
  → background task tags the reply with a decision-detection pass (Claude Haiku)
```

### Allocation (LLM-Powered v3)

```
POST /api/v1/allocation/run
  └─ llm_allocation_service.LLMAllocationService.decide()
  Claude (primary) → OpenAI GPT-4o (fallback)
  → Returns the COMPLETE AllocationDecision JSON — amounts, reasoning, status —
    there is no separate deterministic execution step.
  → Router validates arithmetic (auto-corrects drift via General Savings) and
    writes the decision straight to Firestore in one batch.
```

Full detail: [ALLOCATION_ENGINE.md](ALLOCATION_ENGINE.md).

### Trading Intelligence

```
POST /api/v1/trades/intel
  └─ dur_assistant.call_trading_llm()
  Claude only (needs web_search_20250305 tool)
  Up to 5 web searches, 6 tool-use iterations
  → falls back to plain call_llm() if Claude unavailable
```

### Tier-2 Opinions

```
POST /api/v1/assistant/opinion
  └─ routers/assistant.py::get_opinion()
  Mistral Medium only, OpenAI-compatible client → api.mistral.ai/v1
  4s timeout → returns "" (never an error) on timeout/disabled/missing key
```

### Evidence Matching

```
POST /api/v1/evidence/ingest   (SMS)
POST /api/v1/evidence/sync/email (Gmail)
  └─ services/evidence/matcher.py — rapidfuzz score against open bills
  No LLM involved — pure fuzzy-string + amount/date heuristics
```

---

## Allocation Engine v3 — LLM Decides Everything

`backend/services/llm_allocation_service.py` — Claude (or GPT-4o fallback) reads a full `FinancialContext` snapshot (bills, savings, investments, reserve, income history, past chat decisions) and returns a complete `AllocationDecision` JSON: per-bill, per-goal, and per-investment amounts, each with its own `reason`, plus an overall `reasoning` paragraph and short `ai_message`.

```
Input:  FinancialContext (bills, savings containers, investments, reserve,
                           income event, 90-day history, past chat decisions)
Output: AllocationDecision (amounts + reasoning per bill/goal/investment,
                             reserve delta, status, ai_message)

1. build_financial_context() — read everything from Firestore
2. LLMAllocationService.decide(ctx) — Claude primary, GPT-4o fallback
3. Router validates totals sum to declared income; auto-corrects drift
   through the "General Savings" container if off by > UGX 100
4. One Firestore batch write; allocations/{id} stores the full decision
5. Optional: user locks the result for 7/14/30 days (self-imposed discipline)
```

**The original deterministic 8-step engine** (`backend/services/allocation_engine.py` — urgency-scored bill ranking, proportional splits, a hand-written reserve/emergency/savings/investment cascade) **still exists but is no longer called by any router.** It's a pure function (no I/O) kept for reference/testing. See [ALLOCATION_ENGINE.md § Why the Deterministic Engine Was Replaced](ALLOCATION_ENGINE.md#why-the-deterministic-engine-was-replaced) for the reasoning.

Full schema, system prompt, and the spending-lock friction system: [ALLOCATION_ENGINE.md](ALLOCATION_ENGINE.md).

---

## Evidence & Reconciliation Layer

```
SMS forward / Gmail receipt
    ↓
services/evidence/sms_parser.py | email_channel.py  → raw parsed transaction
    ↓
services/evidence/normaliser.py
    → EvidenceEvent, doc ID = sha256(uid|amount_cents|occurred_at⌊min⌋|reference|counterparty)
    → idempotent upsert — no read-before-write needed
    ↓
services/evidence/matcher.py (rapidfuzz)
    ├─ score ≥ AUTO_MATCH_THRESHOLD → apply_match() → bill.verificationState = "verified"
    ├─ score ≥ AMBIGUOUS_THRESHOLD  → mark_ambiguous() → user resolves manually
    └─ below both                   → status = "unmatched"
```

Per-bill `verificationState` (`attested | evidence_pending | verified | drift_flagged | not_applicable`) is surfaced in the Bills tab so "paid" and "proven paid" are visually distinct. `GET /evidence/reconciliation` aggregates verification-state counts plus ambiguous/unmatched event counts and the latest known balance per `accountHint`.

---

## API Health & Quota Tracking

`GET /health/apis` (no auth) drives the sidebar's `ApiStatusWidget` — 8 dots (`claude, assemblyai, mistral, openai, elevenlabs, ollama, firebase, spotify`), red/yellow/green. Two in-memory trackers feed it:

- `services/api_credit_tracker.py` — any LLM call that hits a billing/quota error calls `mark_no_credits(api)`; cleared on the next successful call.
- `services/quota_service.py` — the same block-flag pattern for AssemblyAI (STT) and ElevenLabs (TTS), plus the shared 300-unit/month usage budget persisted to `backend/quota_state.json`.

Both reset on backend restart by design — a stale red dot after a manual credit top-up would be worse than a brief re-check.

---

## Background Jobs

`backend/services/scheduler.py` runs APScheduler jobs on the FastAPI lifespan:

| Job | Schedule | Action |
|-----|---------------|--------|
| Bill reminders | 08:00 daily | FCM push for bills due within configured days |
| Auto-pay | 06:00 daily | Marks `autoPay=true` bills as paid when due |
| Underfunded alert | 09:00 daily | FCM push if any bill < 100% funded |
| USE price sync | Sunday 02:00 | Uganda Securities Exchange share prices (`services/use_price_service.py`) |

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
    verificationState: string // "attested" | "evidence_pending" | "verified" |
                               // "drift_flagged" | "not_applicable"
    expectedCounterparties: string[]  // SMS/email sender strings that count as evidence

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

  allocations/{id}           // full LLM AllocationDecision snapshot (see ALLOCATION_ENGINE.md)
    income_id: string | null
    total_income: number
    bills_allocated: number
    savings_allocated: number
    investments_allocated: number
    reserve_added: number
    status: string
    reasoning: string
    ai_message: string
    model_used: string        // "claude-sonnet-4-6" | "gpt-4o"
    bills_detail: list
    savings_detail: list
    investment_detail: list
    lockUntil: timestamp | null      // self-imposed spending lock
    overrideAttempts: number
    created_at: timestamp

  wallet/reserve               // single document — NOT "reserve_buffer"
    balance: number
    last_updated: timestamp

  chat_messages/{id}
    role: string              // "user" | "assistant"
    content: string
    timestamp: timestamp
    context: string           // "finance" | "computer"
    contextTags: string[]     // ["finance","trading","goals","uni"]
    decisionMade: bool
    decisionType: string
    decisionSummary: string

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

  evidence/{dedupeHash}        // doc ID IS the dedupe hash — idempotent upserts
    uid: string
    channel: string            // "email" | "sms_auto" | "sms_forward" | "statement"
    direction: string          // "debit" | "credit"
    amount: number
    currency: string
    counterparty: string
    reference: string | null
    accountHint: string | null
    balanceAfter: number | null
    occurredAt: timestamp
    rawText: string | null     // truncated to 500 chars
    status: string             // "unmatched" | "matched" | "ambiguous" | "ignored"
    matchedBillId: string | null
    matchScore: number | null
```

---

## Key Invariants

1. **Firestore writes use camelCase.** `freezed` serialises camelCase; Python models translate via `from_firestore()`. Always write back as camelCase.

2. **Single `.where()` per Firestore query.** Chaining two creates a composite index requirement. Filter in Python instead.

3. **`/trades/intel` and `/trades/stats` before `/{trade_id}`.** FastAPI matches routes top-down; literal segments must come before path parameters.

4. **FinancePanelOverlay has its own ScreenUtilInit.** The outer `app.dart` uses `ScreenUtilInit(280, 520)`. The panel re-initialises inside with `ScreenUtilInit(360, 800)` + `MediaQuery(390×844)`. Do not add another ScreenUtilInit between them.

5. **WebView is platform-conditional.** `webview_flutter` and `webview_windows` have no cross-platform implementations. All chart widget code must be guarded by `defaultTargetPlatform == TargetPlatform.windows`.

6. **Google URL host check uses `urlparse().netloc`.** Never `"google" in full_url` — UTM params break this.

7. **The reserve buffer lives at `wallet/reserve`, not `reserve_buffer`.** The single-document path changed when the allocation router was rewritten for v3 — don't reintroduce the old path name.

8. **Allocation is LLM-decided, not rule-executed.** `services/allocation_engine.py`'s deterministic 8-step function still exists but is dead code — the live `/allocation/run` path lets Claude/GPT-4o produce the entire decision. Don't assume a bug in "the allocation engine" is in that file; check `llm_allocation_service.py` and the system prompt in `models/allocation_decision.py` first.

9. **Evidence dedupe hash is content-addressed, not random.** `EvidenceEvent.make_dedupe_hash()` floors `occurred_at` to the minute — the same transaction reported via SMS and Gmail in the same minute must collapse to one document. Don't switch this to a UUID; it would break idempotency.

10. **AssemblyAI is the only STT provider.** There is no local Whisper/Gemini fallback in the current codebase (both were removed) — a missing or blocked `ASSEMBLYAI_API_KEY` disables voice input entirely rather than degrading to a local engine.
