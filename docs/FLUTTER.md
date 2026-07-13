# OpenDur — Flutter App Reference

## Stack

| Layer | Package | Version |
|-------|---------|---------|
| State management | flutter_riverpod + riverpod_annotation | ^2.5.0 |
| Navigation | go_router | ^13.2.0 |
| HTTP | dio | ^5.4.0 |
| Models | freezed + json_serializable | ^2.5.0 |
| Local cache | hive_flutter + hive | ^1.1.0 / ^2.2.3 |
| Charts | fl_chart | ^0.67.0 |
| Auth | firebase_auth + google_sign_in | ^5.2.0 / ^6.2.0 |
| Database | cloud_firestore | ^5.3.0 |
| Push | firebase_messaging + flutter_local_notifications | ^15 / ^17 |
| Window | window_manager + screen_retriever | ^0.3.9 / ^0.1.9 |
| WebView | webview_windows (Windows) + webview_flutter (Android/iOS) | ^0.2.2 / ^4.10.0 |
| Voice | record (mic capture) + flutter_tts (local TTS fallback) + audioplayers (cloud TTS playback) | ^5.2.0 / ^4.0.0 / ^6.0.0 |
| UI | google_fonts + flutter_screenutil + shimmer + lottie | — |

**Note:** the app is Windows-first. `record` streams raw audio to the backend for AssemblyAI transcription — there is no on-device STT. `flutter_tts` only runs when the backend reports ElevenLabs is unavailable.

---

## Entry Point

### `main.dart`

```dart
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await HiveService.init();
  await NotificationService.init();
  if (defaultTargetPlatform == TargetPlatform.windows) {
    await windowManager.ensureInitialized();
    // Frameless 280×520 window, positioned at the left edge, before runApp
    // so there's no flash of a default-sized window.
  }
  runApp(const ProviderScope(child: OpenDurApp()));
}
```

### `app.dart` — single unified mode, no outer router

```dart
class OpenDurApp extends ConsumerStatefulWidget { ... }

// build():
ScreenUtilInit(
  designSize: const Size(280, 520),   // sidebar design size
  minTextAdapt: true,
  builder: (_, child) => MaterialApp(
    title: 'DUR',
    theme: AppTheme.dark,
    home: child,
  ),
  child: const UnifiedScreen(),
)
```

There is **no `MaterialApp.router`** at the app root and no GoRouter driving the sidebar — `UnifiedScreen` is the permanent `home`. `_OpenDurAppState` also owns app-lifecycle wiring: on `AppLifecycleState.resumed` it re-runs `BillResetService.checkAndReset()`, and it starts/stops `BillResetService` based on `authStateProvider`. On Windows it calls `WindowManagerHelper.setUnifiedMode()` once after the first frame.

> **Legacy code:** `lib/core/router/app_router.dart` still defines a full `routerProvider` GoRouter with a bottom-navigation shell (`AppRoutes.dashboard/bills/savings/...`) from the app's original 5-tab mobile design. **Nothing in `app.dart` references it anymore** — it is unused at runtime, kept compiled in the same way the `opendur/window_layer` native channel methods are (see [ARCHITECTURE.md](ARCHITECTURE.md)). Do not add new routes there; the live navigation is described below.

---

## Live Navigation: Sidebar + Finance Panel

There are two separate, independent navigation surfaces:

1. **The sidebar itself has no router.** `UnifiedScreen` is a single stateful widget that conditionally shows either the full 280×520 layout or an empty "idle" container (after 5 minutes of no pointer activity — see `_isIdle` / `_enterIdle()`). It is not a page in any navigation stack.

2. **The finance panel is a self-contained `MaterialApp.router`** (`FinancePanelOverlay`, `lib/features/unified/widgets/finance_panel_overlay.dart`) that mounts `wallpaperRouterProvider` — a **second, independent GoRouter** defined in `lib/features/wallpaper/wallpaper_router.dart` with its own `GlobalKey<NavigatorState>` (`_panelNavKey`). It has no auth redirect (the user is already authenticated to reach it) and no bottom nav bar of its own — the finance panel's 6-tab shell (`_PanelShell`) is just a bare `Scaffold(body: child)`; tab switching UI lives inside `DashboardScreen`/etc., not in the shell.

### Finance panel routes (`wallpaperRouterProvider`)

| Route | Screen | Notes |
|-------|--------|-------|
| `/dashboard` | `DashboardScreen` | Initial location |
| `/bills` | `BillsScreen` | |
| `/bills/add` | `AddBillScreen` | |
| `/bills/:id` | `BillDetailScreen` | Per-bill detail, evidence timeline, verification state |
| `/savings` | `SavingsScreen` | |
| `/savings/add-goal` | `AddGoalScreen` | `state.extra` carries an optional `SavingsGoalModel` for edit mode |
| `/investments` | `InvestmentsScreen` | |
| `/investments/add` | `AddInvestmentScreen` | |
| `/investments/history` | `PortfolioHistoryScreen` | |
| `/investments/:id` | `InvestmentDetailScreen` | |
| `/dur` | `DurChatScreen` | |
| `/trading` | `TradingScreen` | |
| `/income/record` | `RecordIncomeScreen` | Outside the shell |
| `/income/history` | `IncomeHistoryScreen` | Outside the shell |
| `/settings` | `SettingsScreen` | Outside the shell |
| `/settings/allocation-rules` | `AllocationRulesScreen` | |
| `/settings/bank-link` | `BankLinkScreen` | |

`FinancePanelOverlay` wraps the router in `MediaQuery(size: Size(390, 844))` → `ScreenUtilInit(designSize: Size(360, 800))` and floats a fixed "close" chevron button (top-right, `Positioned` inside the `MaterialApp.router`'s `builder`) above every route so it's always reachable regardless of which finance screen is showing.

### Sidebar → finance panel lifecycle

`UnifiedScreen._openFinance()` / `_closeFinance()`:

```
Trigger: Finance button tap, UnifiedSearchBar "show finances", or
         VoiceService.financePanelStream (finance keyword detected in speech)
    ↓
_openFinance()
  → WindowManagerHelper.setUnifiedFinanceMode()   (Windows only — 390×844)
  → 60ms delay for layout constraints to settle
  → financePanelProvider.state = true
  → AnimationController.forward()  (380ms easeOutCubic slide-up)
    ↓
FinancePanelOverlay renders, offset animated via Transform.translate

_closeFinance()
  → AnimationController.reverse()
  → financePanelProvider.state = false
  → WindowManagerHelper.setUnifiedMode()   (back to 280×520)
```

---

## Project Layout

```
lib/
├── main.dart                        # Entry point
├── app.dart                         # Root widget — ScreenUtilInit(280,520) → UnifiedScreen
├── firebase_options.dart            # Auto-generated Firebase config
│
├── core/
│   ├── constants/                   # app_colors.dart, app_text_styles.dart, app_strings.dart
│   ├── router/
│   │   └── app_router.dart          # LEGACY — unused bottom-nav router, kept compiled only
│   ├── providers/
│   │   ├── app_mode_provider.dart
│   │   ├── exchange_rate_provider.dart
│   │   └── mode0_personality_provider.dart
│   ├── services/
│   │   ├── api_service.dart              # Dio client singleton + Bearer token injection
│   │   ├── firebase_service.dart         # Firestore helpers (typed reads)
│   │   ├── hive_service.dart             # Local offline cache
│   │   ├── notification_service.dart     # FCM token registration + local notifs
│   │   ├── bill_reset_service.dart       # Advances nextDueDate on resume
│   │   ├── proactive_service.dart        # Rate-limits GET /assistant/proactive calls
│   │   ├── background_sensor_service.dart # Detects a bright window behind the sidebar
│   │   ├── exchange_rate_service.dart
│   │   ├── voice_service.dart            # Mic capture → AssemblyAI → TTS playback
│   │   ├── computer_control_service.dart # POST /computer/chat
│   │   ├── mode0_personality_service.dart # Owns the shared moodBand
│   │   ├── tier1_confirmation_service.dart # Offline mood-flavored confirmations
│   │   └── mistral_opinion_service.dart  # Tier-2 opinion trigger + POST /assistant/opinion
│   ├── theme/
│   │   └── app_theme.dart           # ThemeData (light & dark)
│   └── utils/
│       ├── app_date_utils.dart
│       ├── currency_formatter.dart
│       ├── roi_calculator.dart
│       ├── timestamp_converter.dart
│       └── window_manager_helper.dart  # setUnifiedMode / setUnifiedFinanceMode / setIdleMode
│
├── features/
│   ├── auth/                        # login, onboarding, UserModel
│   ├── dashboard/                   # net worth, upcoming bills strip, quick stats
│   │
│   ├── bills/
│   │   ├── domain/
│   │   │   ├── bill_model.dart          # includes verificationState, expectedCounterparties
│   │   │   └── verification_state.dart  # VerificationState enum (attested/evidence_pending/verified/drift_flagged/not_applicable)
│   │   ├── data/{bill_repository, bill_remote_datasource}.dart
│   │   └── presentation/
│   │       ├── bills_screen.dart
│   │       ├── bill_detail_screen.dart      # per-bill evidence timeline + verification badge
│   │       ├── add_bill_screen.dart
│   │       └── widgets/
│   │           ├── bill_tile.dart
│   │           ├── bill_brand.dart          # per-category/merchant icon + brand color
│   │           ├── evidence_panel.dart      # matched/ambiguous/unmatched evidence events for a bill
│   │           └── upcoming_bills_strip.dart
│   │
│   ├── savings/                     # goal-based savings, unchanged shape
│   ├── investments/                 # portfolio, ROI, unchanged shape
│   │
│   ├── income/
│   │   ├── domain/{income_entry_model, allocation_result_model}.dart
│   │   ├── data/{income_repository, allocation_lock_repository}.dart  # lock/unlock-request calls
│   │   └── presentation/{record_income_screen, income_history_screen, allocation_result_screen}.dart
│   │
│   ├── ai_assistant/
│   │   ├── domain/{chat_message_model, bank_transaction_model}.dart
│   │   ├── data/
│   │   │   ├── chat_repository.dart           # POST /assistant/chat
│   │   │   ├── bank_statement_parser.dart
│   │   │   └── pdf_bank_statement_parser.dart # syncfusion_flutter_pdf text extraction
│   │   └── presentation/
│   │       ├── dur_chat_screen.dart
│   │       └── widgets/{action_card, dur_avatar, message_bubble, typing_indicator}.dart
│   │
│   ├── trading/
│   │   ├── domain/trade_model.dart
│   │   ├── data/trading_repository.dart
│   │   └── presentation/{trading_providers.dart, screens/trading_screen.dart}
│   │
│   ├── settings/                    # settings, allocation rules, bank link
│   │
│   ├── mode0/
│   │   └── presentation/widgets/voice_visualizer.dart   # 5-bar waveform, used inside ArchWidget
│   │
│   ├── unified/                     # ★ the live sidebar — see below
│   │   ├── unified_screen.dart
│   │   └── widgets/
│   │       ├── arch_widget.dart          # voice pill, 8s watchdog
│   │       ├── weather_widget.dart
│   │       ├── unified_search_bar.dart
│   │       ├── slideshow_widget.dart     # rates/quote/news/orb rotation
│   │       ├── time_date_widget.dart
│   │       ├── api_status_widget.dart    # 8-dot health row + TTS launch announcement
│   │       └── finance_panel_overlay.dart
│   │
│   └── wallpaper/
│       └── wallpaper_router.dart    # ★ the live finance-panel GoRouter
│
└── shared/
    ├── providers/
    │   ├── user_provider.dart       # authStateProvider, financePanelProvider, pinnedProvider
    │   └── currency_provider.dart
    └── widgets/
        ├── amount_display.dart
        ├── confirm_dialog.dart
        ├── empty_state.dart
        ├── loading_shimmer.dart
        └── opendur_app_bar.dart
```

---

## State Management (Riverpod 2)

All providers use `@riverpod` code generation. Generated files are `*.g.dart`.

### Sidebar-level providers (`shared/providers/user_provider.dart`)

```
authStateProvider (StreamProvider)     — FirebaseAuth.authStateChanges()
financePanelProvider (StateProvider<bool>)  — is the finance panel currently open?
pinnedProvider (StateProvider<bool>)        — is the window always-on-top?
```

### Finance-panel providers

```
userProvider (StreamProvider)          → Firestore: users/{uid}
  └── consumed by dashboard, settings

billsProvider (StreamProvider)         → Firestore: users/{uid}/bills (stream)
  ├── upcomingBillsProvider     (computed — filtered by days)
  ├── vaultSummaryProvider      (computed — total allocated vs total due)
  └── criticalBillsProvider     (computed — overdue + due ≤ 3 days)

savingsGoalsProvider (StreamProvider)  → Firestore: users/{uid}/savings_goals (stream)
investmentsProvider (StreamProvider)   → Firestore: users/{uid}/investments (stream, isActive=true)
incomeProvider (FutureProvider)        → REST: GET /income
  └── allocationProvider (StateNotifier — triggers POST /allocation/run)
chatProvider (StateNotifier)           → Local state + REST: POST /assistant/chat
tradingProviders                       → REST: GET/POST /trades, POST /trades/intel
```

### Data flow

```
Firestore snapshot → Repository.stream() → Provider → ConsumerWidget.watch() → UI

User action → Provider.notifier.method() → Repository → Firestore write / API call
                                                        → snapshot fires
                                                        → Provider updates
                                                        → UI rebuilds
```

---

## Voice Pipeline (Flutter side)

`core/services/voice_service.dart` owns the full mic → text → action → speech loop:

```
listen(onResult, onSoundLevel, onComplete)
  → record package opens a WASAPI stream, buffers on silence detection
  → buffered WAV → POST /transcribe/audio (multipart) → AssemblyAI transcript
  → _isMeaningfulTranscript(text): client-side word-count/quality gate
      (the backend's _FILLER_RE regex is only a backstop for pure "um/uh" noise)
  → _checkModeSwitch() / finance-keyword check
      → match  → financePanelStream.add(true/false)
      → no match → onResult(text, isFinal: true) fires to the caller (ArchWidget)
  → 8-second watchdog Timer restarts a dead capture session automatically
```

`speak(text)`:

```
POST /tts/speak {text, mood_band}
  use_local == false → decode audio_base64 (mp3) → audioplayers playback
  use_local == true  → flutter_tts.speak(text) (local, no network)
```

`GET /transcribe/quota` / `/tts/quota` back a usage meter shown somewhere in the settings/finance UI (shared 300-unit/month budget — see [BACKEND.md § TTS](BACKEND.md#tts--apiv1tts-elevenlabs)).

---

## Tier 1 / Tier 2 Personality (Mode 0 command flow)

`ArchWidget` and `UnifiedScreen._handleCommand()` orchestrate three phases per computer-control command:

```
1. ComputerControlService.chat() → { reply, actions }
2. If actions.isEmpty → speak(reply) directly, done.
3. Otherwise, in order:
   a. Fire MistralOpinionService.getOpinion() concurrently (Tier 2, HTTP call started
      but NOT awaited yet)
   b. Tier1ConfirmationService.selectConfirmation(actions) → mood-flavored line from
      assets/task_confirmations.json, keyed by Mode0PersonalityService.moodBand →
      speak() it immediately (task feedback is never blocked on Tier 2)
   c. Await the Tier 2 future with a short post-T1 grace window (kPostT1GraceMs) —
      a miss is a silent drop, never a late utterance seconds after the confirmation
   d. If a Tier 2 opinion arrived in time, speak() it too
```

`Mode0PersonalityService` (`core/services/mode0_personality_service.dart`) owns the single shared `moodBand` (`happy | funny | neutral | annoyed | lazy`) that both tiers and `ApiStatusWidget`'s launch announcement read from.

---

## API Status Widget

`features/unified/widgets/api_status_widget.dart` — a row of 8 small coloured dots rendered under the sidebar clock, one per backend-configured API (`claude, assemblyai, mistral, openai, elevenlabs, ollama, firebase, spotify`, in that fixed order). Polls `GET /health/apis` every 30 seconds. On the very first successful poll it speaks a mood-conditioned status line via `VoiceService` — e.g. `"APIs look good, sir. All green."` when everything is green, or a two-part templated line naming the failing services otherwise (`"Heads up — AssemblyAI and Ollama not responding."`). If the backend is unreachable, all dots dim rather than showing a false-red state.

---

## Evidence & Bill Verification UI

`features/bills/domain/verification_state.dart` mirrors the backend `VerificationState` enum exactly (`attested | evidence_pending | verified | drift_flagged | not_applicable`), serialized via `@JsonEnum(valueField: 'value')` with a defensive `fromJson()` that falls back to `attested` on any unrecognised string.

`features/bills/presentation/widgets/evidence_panel.dart` — shown on `BillDetailScreen`, lists the `EvidenceEvent`s the backend matched (or flagged as ambiguous) for a given bill via `GET /evidence/events?bill_id=`, and lets the user resolve ambiguous matches (`confirm_match` / `reject` / `ignore`) through `POST /evidence/events/{id}/resolve`.

`features/bills/presentation/widgets/bill_brand.dart` — maps a bill's category/name to a merchant icon and brand colour (used by both `BillTile` and `BillDetailScreen`).

---

## API Service

`core/services/api_service.dart` — Dio singleton with:

- **Base URL**: `AppConstants.kApiBaseUrl` (set via `--dart-define=API_BASE_URL=...`)
- **Interceptor**: injects `Authorization: Bearer <token>` on every request
- **Token refresh**: calls `FirebaseAuth.currentUser.getIdToken(true)` on a 401, then retries once
- **Timeout**: 30s connect / 60s receive

---

## Chat Repository

`features/ai_assistant/data/chat_repository.dart` — `sendMessage({message, history})` posts to `/assistant/chat` and returns `(reply, actions)`. Heavily emoji-tagged debug prints on every request (mirrors the backend's logging convention) make round-trip latency and action counts visible in the Flutter console during development.

---

## Models (Freezed)

All domain models are immutable, generated by `freezed`. JSON serialization is generated by `json_serializable`. Run after any model change:

```bash
flutter pub run build_runner build --delete-conflicting-outputs
```

### Pattern

```dart
@freezed
class BillModel with _$BillModel {
  const factory BillModel({
    required String id,
    required String name,
    required double amount,
    required String currency,
    required String frequency,
    required DateTime nextDueDate,
    @Default(false) bool isPaid,
    @Default(false) bool autoPay,
    @Default(0.0) double allocatedAmount,
    required String category,
    @Default('') String notes,
    @Default(VerificationState.attested) VerificationState verificationState,
    @Default([]) List<String> expectedCounterparties,
    required DateTime createdAt,
    required DateTime updatedAt,
  }) = _BillModel;

  factory BillModel.fromJson(Map<String, dynamic> json) => _$BillModelFromJson(json);

  const BillModel._();
  bool get isOverdue => !isPaid && nextDueDate.isBefore(DateTime.now());
  bool get isFullyFunded => allocatedAmount >= amount;
  double get allocationProgress => amount > 0 ? (allocatedAmount / amount).clamp(0.0, 1.0) : 0.0;
}
```

### All domain models

| Model | Location | Key fields |
|-------|----------|-----------|
| `UserModel` | `auth/domain/` | uid, name, email, currency, allocationRules |
| `BillModel` | `bills/domain/` | name, amount, nextDueDate, isPaid, allocatedAmount, verificationState, expectedCounterparties |
| `VerificationState` | `bills/domain/` | enum — attested/evidencePending/verified/driftFlagged/notApplicable |
| `SavingsGoalModel` | `savings/domain/` | name, targetAmount, currentAmount, isSystem, priority |
| `InvestmentModel` | `investments/domain/` | assetType, capitalInvested, currentValue, allocationBuffer, maturityDate |
| `IncomeEntryModel` | `income/domain/` | source, amount, date, isAllocated |
| `AllocationResultModel` | `income/domain/` | status, aiMessage, reasoning, modelUsed, bills/savings/investment detail |
| `ChatMessageModel` | `ai_assistant/domain/` | role (user/assistant), content |
| `BankTransactionModel` | `ai_assistant/domain/` | parsed bank-statement line item |
| `TradeModel` | `trading/domain/` | symbol, type, entryPrice, exitPrice, outcome, reasoning |

---

## Design System

### Colors — `core/constants/app_colors.dart`

| Token | Hex | Usage |
|-------|-----|-------|
| `durDark` / `durBackground` | dark | Sidebar shell background |
| `durGold` | gold | Finance button, accents |
| `durTextPrimary` | light | Primary text on dark surfaces |
| `durTextSecondary` | muted | Secondary labels |
| `billsColor` | orange | Bills Vault accent |
| `savingsColor` | teal | Savings Core accent |
| `investmentsColor` | purple | Investment Wallet accent |
| `positive` | green | Paid / funded / verified / success |
| `negative` | red | Overdue / error / delete |
| `warning` | amber | Due soon / drift-flagged |
| `lightBackground` / `lightSurface` / `lightTextPrimary` | — | Finance panel light theme |

### Shared Widgets

| Widget | Usage |
|--------|-------|
| `AmountDisplay.large/.small` | Formatted currency display |
| `ConfirmDialog` | "Are you sure?" prompt |
| `EmptyState` | Empty list placeholder |
| `LoadingShimmer` | Skeleton loading overlay |
| `OpenDurAppBar` | Custom SliverAppBar (finance panel screens) |

---

## Utility Classes

```dart
CurrencyFormatter.compact(1500000)                   // "1.5M"
CurrencyFormatter.full(1500000)                      // "UGX 1,500,000"
AppDateUtils.dueLabel(date)    // "Today", "Tomorrow", "In 3 days", "Overdue", "Mar 15"
ROICalculator.pct(capitalInvested, currentValue)
WindowManagerHelper.setUnifiedMode()          // 280×520, x=0, y=180
WindowManagerHelper.setUnifiedFinanceMode()   // 390×844, x=0, y=0
WindowManagerHelper.setIdleMode()             // compact top-center "island"
```

---

## Feature Details

### Bills Vault + Evidence Verification

- Bills stream live from Firestore (`bills/` collection)
- `BillTile` shows: `bill_brand.dart` merchant icon, name, due-date chip, allocation progress bar, amount, paid/unpay toggle, verification-state badge, swipe-to-delete
- `BillDetailScreen` adds the full `evidence_panel.dart` — every matched/ambiguous evidence event for that bill, with resolve actions for ambiguous matches
- `UpcomingBillsStrip` — horizontal scroll of bills due in the next 7 days, shown on Dashboard
- When a bill is marked paid, the backend advances `nextDueDate` by frequency and resets `verificationState` on unpay

### Savings Core / Investment Wallet

Unchanged from the original design — goal-based containers with system goals pinned first; portfolio pie chart grouped by asset type with ROI badges.

### Dur AI Chat

- `DurChatScreen` — standard chat UI; assistant replies may include executed-action confirmations (bill created, income logged, allocation run) rendered via `action_card.dart`
- History kept in-memory per session; backend persists to `chat_messages/` with decision-detection metadata attached in the background
- Last 50 messages are sent as context on each request (see [BACKEND.md](BACKEND.md#assistant--apiv1assistant))

### Allocation Result Screen

Shown after `POST /allocation/run` or a chat-triggered `allocate` action — renders the full LLM `AllocationDecision`: per-bill/goal/investment breakdown with each item's `reason`, the overall `reasoning` paragraph, `ai_message`, and (if the user chooses) a lock button (`allocation_lock_repository.dart` → `POST /allocation/{id}/lock`).

---

## Code Generation

Run after modifying any `freezed` model or `@riverpod` provider:

```bash
flutter pub run build_runner build --delete-conflicting-outputs
```

Files committed to git:
- `*.freezed.dart` — immutable class boilerplate (do not edit manually)
- `*.g.dart` — JSON serialization + Riverpod provider factories (do not edit manually)

---

## Build Commands

```bash
# Get dependencies
flutter pub get

# Run code generation
flutter pub run build_runner build --delete-conflicting-outputs

# Windows — cold build required after any C++ plugin change
flutter clean && flutter run -d windows

# Run on device
flutter run -d <device_id>

# Run with custom API URL
flutter run --dart-define=API_BASE_URL=http://192.168.1.x:8000/api/v1

# Production Android APK / AAB
flutter build apk --release --dart-define=API_BASE_URL=https://api.yourdomain.com/api/v1
flutter build appbundle --release --dart-define=API_BASE_URL=https://api.yourdomain.com/api/v1

# Production iOS IPA
flutter build ipa --release --dart-define=API_BASE_URL=https://api.yourdomain.com/api/v1

# Analyse code
flutter analyze

# Run tests
flutter test
```
