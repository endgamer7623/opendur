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
| Auth | firebase_auth + google_sign_in | ^5.2.0 |
| Database | cloud_firestore | ^5.3.0 |
| Push | firebase_messaging + flutter_local_notifications | ^15 / ^17 |
| UI | google_fonts + flutter_screenutil + shimmer + lottie | — |

---

## Project Layout

```
lib/
├── main.dart                        # Entry point
├── app.dart                         # MaterialApp.router root
├── firebase_options.dart            # Auto-generated Firebase config
│
├── core/
│   ├── constants/
│   │   ├── app_colors.dart          # All design-system color tokens
│   │   ├── app_text_styles.dart     # All text style tokens
│   │   └── app_strings.dart         # String constants
│   ├── router/
│   │   └── app_router.dart          # GoRouter — all routes + auth guard
│   ├── services/
│   │   ├── api_service.dart         # Dio client singleton + token injection
│   │   ├── firebase_service.dart    # Firestore helpers (typed reads)
│   │   ├── hive_service.dart        # Local offline cache
│   │   └── notification_service.dart # FCM token registration + local notifs
│   ├── theme/
│   │   └── app_theme.dart           # ThemeData (light & dark)
│   └── utils/
│       ├── app_date_utils.dart      # Due-date labels ("In 3 days", "Today")
│       ├── currency_formatter.dart  # UGX compact formatting (1.5M, 85K)
│       ├── roi_calculator.dart      # ROI computation helpers
│       └── timestamp_converter.dart # Firestore Timestamp ↔ DateTime
│
├── features/
│   ├── auth/
│   │   ├── domain/user_model.dart       # Freezed UserModel
│   │   ├── data/auth_repository.dart    # FirebaseAuth wrapper
│   │   └── presentation/
│   │       ├── login_screen.dart        # Google Sign-In + email/password
│   │       └── onboarding_screen.dart   # First-run name + currency setup
│   │
│   ├── dashboard/
│   │   └── presentation/
│   │       ├── dashboard_screen.dart
│   │       ├── dashboard_providers.dart
│   │       └── widgets/
│   │           ├── box_card.dart             # Generic vault card
│   │           ├── income_summary_widget.dart
│   │           └── quick_stats_bar.dart
│   │
│   ├── bills/
│   │   ├── domain/bill_model.dart
│   │   ├── data/
│   │   │   ├── bill_repository.dart
│   │   │   └── bill_remote_datasource.dart
│   │   └── presentation/
│   │       ├── bills_screen.dart
│   │       ├── add_bill_screen.dart
│   │       ├── bills_providers.dart
│   │       └── widgets/
│   │           ├── bill_tile.dart
│   │           └── upcoming_bills_strip.dart
│   │
│   ├── savings/
│   │   ├── domain/savings_goal_model.dart
│   │   ├── data/savings_repository.dart
│   │   └── presentation/
│   │       ├── savings_screen.dart
│   │       ├── add_goal_screen.dart
│   │       └── widgets/
│   │           ├── goal_progress_card.dart
│   │           └── savings_history_chart.dart
│   │
│   ├── investments/
│   │   ├── domain/investment_model.dart
│   │   ├── data/
│   │   │   ├── investment_repository.dart
│   │   │   └── investment_remote_datasource.dart
│   │   └── presentation/
│   │       ├── investments_screen.dart
│   │       ├── add_investment_screen.dart
│   │       ├── investment_detail_screen.dart
│   │       ├── portfolio_history_screen.dart
│   │       ├── investment_providers.dart
│   │       └── widgets/
│   │           ├── asset_card.dart
│   │           ├── allocation_bar.dart
│   │           ├── portfolio_pie_chart.dart
│   │           └── roi_badge.dart
│   │
│   ├── income/
│   │   ├── domain/
│   │   │   ├── income_entry_model.dart
│   │   │   └── allocation_result_model.dart
│   │   ├── data/income_repository.dart
│   │   └── presentation/
│   │       ├── record_income_screen.dart
│   │       ├── income_history_screen.dart
│   │       └── allocation_result_screen.dart
│   │
│   ├── ai_assistant/
│   │   ├── domain/chat_message_model.dart
│   │   ├── data/chat_repository.dart        # sendMessage → POST /assistant/chat
│   │   └── presentation/
│   │       ├── dur_chat_screen.dart
│   │       └── widgets/
│   │           ├── dur_avatar.dart
│   │           ├── message_bubble.dart
│   │           └── typing_indicator.dart
│   │
│   └── settings/
│       └── presentation/
│           ├── settings_screen.dart
│           ├── allocation_rules_screen.dart
│           └── bank_link_screen.dart
│
└── shared/
    ├── providers/
    │   ├── user_provider.dart      # Auth state, user profile, net worth stream
    │   └── currency_provider.dart  # Selected currency
    └── widgets/
        ├── amount_display.dart     # Formatted currency widget (large / small)
        ├── confirm_dialog.dart     # Generic "Are you sure?" dialog
        ├── empty_state.dart        # Empty list placeholder
        ├── loading_shimmer.dart    # Skeleton loading screens
        └── opendur_app_bar.dart   # Custom SliverAppBar
```

---

## Entry Point

### `main.dart`

```dart
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await HiveService.init();                     // local cache
  await NotificationService.init();             // FCM token + local notif channels
  runApp(const ProviderScope(child: OpenDurApp()));
}
```

### `app.dart`

```dart
class OpenDurApp extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ScreenUtilInit(
      designSize: const Size(390, 844),   // iPhone 14 Pro reference
      child: MaterialApp.router(
        routerConfig: ref.watch(appRouterProvider),
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
      ),
    );
  }
}
```

---

## Navigation (GoRouter)

All routes are defined in `core/router/app_router.dart`.

### Shell routes (bottom nav — always visible)

| Tab index | Route | Screen |
|-----------|-------|--------|
| 0 | `/home` | Dashboard |
| 1 | `/bills` | Bills list |
| 2 | `/savings` | Savings goals |
| 3 | `/investments` | Portfolio |
| 4 | `/assistant` | Dur AI chat |

### Modal / pushed routes (outside shell)

| Route | Screen | Auth |
|-------|--------|------|
| `/login` | Login screen | No |
| `/onboarding` | Onboarding | No |
| `/bills/add` | Add bill | Yes |
| `/bills/:id/edit` | Edit bill | Yes |
| `/savings/add` | Add goal | Yes |
| `/savings/:id/edit` | Edit goal | Yes |
| `/investments/add` | Add investment | Yes |
| `/investments/:id` | Investment detail | Yes |
| `/investments/:id/history` | Portfolio history | Yes |
| `/income/record` | Record income | Yes |
| `/income/history` | Income history | Yes |
| `/income/allocation/:id` | Allocation result | Yes |
| `/settings` | Settings | Yes |
| `/settings/allocation-rules` | Allocation rules | Yes |
| `/settings/bank-link` | Bank link | Yes |

### Auth guard

```dart
redirect: (context, state) {
  final isLoggedIn = FirebaseAuth.instance.currentUser != null;
  final isAuthRoute = state.matchedLocation == '/login'
                   || state.matchedLocation == '/onboarding';

  if (!isLoggedIn && !isAuthRoute) return '/login';
  if (isLoggedIn && isAuthRoute) return '/home';
  return null;
},
```

---

## State Management (Riverpod 2)

All providers use `@riverpod` code generation. Generated files are `*.g.dart`.

### Provider hierarchy

```
userProvider (StreamProvider)
  └── Firestore: users/{uid}/profile
      └── consumed by: dashboard, settings, auth guard

billsProvider (StreamProvider)
  └── Firestore: users/{uid}/bills (stream)
      ├── upcomingBillsProvider     (computed — filtered by days)
      ├── vaultSummaryProvider      (computed — total allocated vs total due)
      └── criticalBillsProvider     (computed — overdue + due ≤ 3 days)

savingsGoalsProvider (StreamProvider)
  └── Firestore: users/{uid}/savings_goals (stream)
      ├── emergencyFundProvider     (computed — first system goal)
      └── totalSavingsProvider      (computed — sum currentAmount)

investmentsProvider (StreamProvider)
  └── Firestore: users/{uid}/investments (stream, isActive=true)
      ├── portfolioSummaryProvider  (computed — total value, ROI)
      └── groupedByTypeProvider     (computed — Map<AssetType, List>)

incomeProvider (FutureProvider)
  └── REST: GET /income
      └── allocationProvider (StateNotifier — triggers POST /allocation/run)

chatProvider (StateNotifier)
  └── Local state: List<ChatMessageModel>
      └── REST: POST /assistant/chat (via ChatRepository)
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

## API Service

`core/services/api_service.dart` — Dio singleton with:

- **Base URL**: `AppConstants.kApiBaseUrl` (set via `--dart-define=API_BASE_URL=...`)
- **Interceptor**: injects `Authorization: Bearer <token>` on every request
- **Token refresh**: calls `FirebaseAuth.currentUser.getIdToken(true)` if a 401 is received, then retries once
- **Timeout**: 30s connect / 60s receive

```dart
class ApiService {
  static final instance = ApiService._();
  late final Dio _dio;

  ApiService._() {
    _dio = Dio(BaseOptions(
      baseUrl: AppConstants.kApiBaseUrl,
      connectTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(seconds: 60),
    ));
    _dio.interceptors.add(AuthInterceptor());
  }

  Future<Response> post(String path, {Object? data}) =>
      _dio.post(path, data: data);

  Future<Response> get(String path, {Map<String, dynamic>? params}) =>
      _dio.get(path, queryParameters: params);
}
```

---

## Chat Repository

`features/ai_assistant/data/chat_repository.dart`

Handles all communication with the assistant endpoint. Full debug prints on every request:

```
💬 ╔══════════════════════════════════════════╗
💬 ║      CHAT REPOSITORY — sendMessage       ║
💬 ╚══════════════════════════════════════════╝
📝  Message  : How much can I save this month?
📜  History  : 3 prior message(s)
     👤 [1] user       — Hey Dur
     🤖 [2] assistant  — Hi! How can I help you?
     👤 [3] user       — What are my upcoming bills?

🚀  Sending POST /assistant/chat…
✅  Response received in 1842ms
     📊  Status code : 200
     💬  Reply       : Based on your income of 2,500,000 UGX…
     📦  Reply length: 312 chars
     📭  Actions     : none
🏁  sendMessage complete
```

```dart
Future<({String reply, List<ChatAction> actions})> sendMessage({
  required String message,
  required List<ChatMessageModel> history,
}) async { ... }
```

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
    @Default(3) int reminderDaysBefore,
    required String category,
    @Default('') String notes,
    required DateTime createdAt,
    required DateTime updatedAt,
  }) = _BillModel;

  factory BillModel.fromJson(Map<String, dynamic> json) => _$BillModelFromJson(json);

  // Computed getters (Freezed requires a private constructor for these)
  const BillModel._();

  bool get isOverdue => !isPaid && nextDueDate.isBefore(DateTime.now());
  bool get isFullyFunded => allocatedAmount >= amount;
  double get allocationProgress => amount > 0 ? (allocatedAmount / amount).clamp(0.0, 1.0) : 0.0;
  int get daysUntilDue => nextDueDate.difference(DateTime.now()).inDays;
}
```

### All domain models

| Model | Location | Key fields |
|-------|----------|-----------|
| `UserModel` | `auth/domain/` | uid, name, email, currency, allocationRules |
| `BillModel` | `bills/domain/` | name, amount, nextDueDate, isPaid, allocatedAmount |
| `SavingsGoalModel` | `savings/domain/` | name, targetAmount, currentAmount, isSystem, priority |
| `InvestmentModel` | `investments/domain/` | assetType, capitalInvested, currentValue, allocationBuffer, maturityDate |
| `IncomeEntryModel` | `income/domain/` | source, amount, date, isAllocated |
| `AllocationResultModel` | `income/domain/` | status, aiMessage, billsBreakdown, savingsBreakdown |
| `ChatMessageModel` | `ai_assistant/domain/` | role (user/assistant), content |

---

## Design System

### Colors — `core/constants/app_colors.dart`

| Token | Hex | Usage |
|-------|-----|-------|
| `durBackground` | `#0F1117` | Screen background |
| `durSurface` | `#1A1D26` | Card / tile background |
| `durBorder` | `#2A2D3A` | Borders, dividers |
| `durTextPrimary` | `#F0F2FF` | Primary text |
| `durTextSecondary` | `#9DA3B4` | Secondary labels |
| `durTextMuted` | `#5C6070` | Muted / disabled |
| `billsColor` | `#FF8C42` | Bills Vault accent (orange) |
| `savingsColor` | `#2DD4BF` | Savings Core accent (teal) |
| `investmentsColor` | `#A78BFA` | Investment Wallet accent (purple) |
| `positive` | `#22C55E` | Paid / funded / success (green) |
| `negative` | `#EF4444` | Overdue / error / delete (red) |
| `warning` | `#F59E0B` | Due soon (amber) |
| `lightBackground` | `#F8FAFF` | Light mode background |
| `lightSurface` | `#FFFFFF` | Light mode cards |
| `lightTextPrimary` | `#0F1117` | Light mode primary text |
| `lightTextSecondary` | `#5C6070` | Light mode secondary |

### Text Styles — `core/constants/app_text_styles.dart`

| Style | Size | Weight | Usage |
|-------|------|--------|-------|
| `displayLarge` | 36sp | Bold | Hero amounts on dashboard |
| `displayMedium` | 28sp | Bold | Screen totals |
| `headingMedium` | 20sp | SemiBold | Section headers |
| `headingSmall` | 17sp | SemiBold | Card titles |
| `labelLarge` | 15sp | Medium | Bill names, goal names |
| `labelMedium` | 13sp | Medium | Percentages, status chips |
| `labelSmall` | 11sp | Medium | Badges, metadata |
| `bodyMedium` | 14sp | Regular | Body copy, descriptions |
| `bodySmall` | 12sp | Regular | Secondary body, dates |
| `amountSmall` | 14sp | SemiBold | Monetary amounts in tiles |
| `amountMedium` | 18sp | Bold | Card amounts |
| `amountLarge` | 26sp | Bold | Featured amounts |

### Shared Widgets

| Widget | Props | Usage |
|--------|-------|-------|
| `AmountDisplay.large(amount)` | amount, currency, color | Big monetary display |
| `AmountDisplay.small(amount)` | amount, currency, color | Inline monetary display |
| `ConfirmDialog(title, body, onConfirm)` | — | "Are you sure?" prompt |
| `EmptyState(icon, title, subtitle)` | — | Empty list placeholder |
| `LoadingShimmer(child)` | — | Skeleton loading overlay |
| `OpenDurAppBar(title, actions)` | — | Custom SliverAppBar |

---

## Utility Classes

### `CurrencyFormatter`

```dart
CurrencyFormatter.compact(1500000)                   // "1.5M"
CurrencyFormatter.compact(1500000, currency: "UGX")  // "UGX 1.5M"
CurrencyFormatter.compact(85000)                     // "85K"
CurrencyFormatter.full(1500000)                      // "UGX 1,500,000"
CurrencyFormatter.full(1500000, decimals: 2)         // "UGX 1,500,000.00"
```

### `AppDateUtils`

```dart
AppDateUtils.dueLabel(date)    // "Today", "Tomorrow", "In 3 days", "Overdue", "Mar 15"
AppDateUtils.shortDate(date)   // "Mar 15, 2025"
AppDateUtils.monthYear(date)   // "January 2025"
AppDateUtils.fromTimestamp(ts) // Firestore Timestamp → DateTime
```

### `ROICalculator`

```dart
ROICalculator.pct(capitalInvested, currentValue)   // ((current - capital) / capital) * 100
ROICalculator.annualized(roi, daysSincePurchase)   // annualised rate
```

---

## Feature Details

### Bills Vault

- Bills are streamed live from Firestore (`bills/` collection)
- `BillTile` shows: category icon, bill name, due-date chip (color-coded by urgency), allocation progress bar, amount, paid/unpay toggle, swipe-to-delete
- `UpcomingBillsStrip` — horizontal scroll of bills due in the next 7 days, shown on Dashboard
- `AddBillScreen` — validates amount (numeric), date, category; supports currency dropdown (UGX/USD/JPY)
- When a bill is marked paid, the backend advances `nextDueDate` by the bill's frequency

### Savings Core

- Goals streamed from `savings_goals/` ordered by `priority`
- System goals (Emergency Fund, General Savings) always appear first and cannot be deleted
- `GoalProgressCard` shows: emoji, name, `█░░` progress bar, `currentAmount / targetAmount`, "Add Funds" button
- `SavingsHistoryChart` — line chart of `currentAmount` over time (fl_chart)
- `AddGoalScreen` — name, emoji picker, target amount, deadline (optional), priority order

### Investment Wallet

- Streamed from `investments/` where `isActive=true`
- `PortfolioPieChart` — pie chart by asset type, colored by type accent
- `AssetCard` — asset name, type badge, current value, ROI badge (green/red), days to maturity chip
- `AllocationBar` — shows `allocationBuffer` progress toward minimum purchase amount (lock-type assets)
- `InvestmentDetailScreen` — full timeline, ROI history, top-up button (toppable) or buffer status (lock-type)

### Dur AI Chat

- `DurChatScreen` — standard chat UI, messages scroll from bottom
- `MessageBubble` — user (right, accent color) vs assistant (left, surface color)
- `TypingIndicator` — animated dots while waiting for response
- `DurAvatar` — animated avatar shown next to assistant messages
- History is kept in-memory per session; backend persists to Firestore `chat_messages/`
- Last 10 messages are sent as context on each request

### Allocation Result Screen

Shown after a successful `/allocation/run` call:

```
┌─────────────────────────────────┐
│  UGX 2,500,000 allocated        │
│  Dur says: "All bills covered…" │
├──────────┬──────────┬───────────┤
│  Bills   │ Savings  │ Invest.   │
│ 850,000  │ 330,000  │ 247,500   │
├──────────┴──────────┴───────────┤
│  Per-bill breakdown             │
│  Rent           700,000  ✅     │
│  Electricity     85,000  ✅     │
│  Internet        65,000  ✅     │
├─────────────────────────────────┤
│  Per-goal breakdown             │
│  Emergency Fund  200,000        │
│  General Savings 130,000        │
├─────────────────────────────────┤
│  Investment suggestions         │
│  T-Bill buffer  +150,000        │
└─────────────────────────────────┘
```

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

# Run on device
flutter run -d <device_id>

# Run with custom API URL
flutter run --dart-define=API_BASE_URL=http://192.168.1.x:8000/api/v1

# Production Android APK
flutter build apk --release --dart-define=API_BASE_URL=https://api.yourdomain.com/api/v1

# Production Android AAB (Play Store)
flutter build appbundle --release --dart-define=API_BASE_URL=https://api.yourdomain.com/api/v1

# Production iOS IPA
flutter build ipa --release --dart-define=API_BASE_URL=https://api.yourdomain.com/api/v1

# Analyse code
flutter analyze

# Run tests
flutter test
```
