import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:opendur/shared/providers/user_provider.dart';

// ── Screen imports ────────────────────────────────────────────────────────────
import 'package:opendur/features/auth/presentation/login_screen.dart';
import 'package:opendur/features/auth/presentation/onboarding_screen.dart';
import 'package:opendur/features/dashboard/presentation/dashboard_screen.dart';
import 'package:opendur/features/bills/presentation/bills_screen.dart';
import 'package:opendur/features/bills/presentation/add_bill_screen.dart';
import 'package:opendur/features/savings/presentation/savings_screen.dart';
import 'package:opendur/features/savings/presentation/add_goal_screen.dart';
import 'package:opendur/features/investments/presentation/investments_screen.dart';
import 'package:opendur/features/investments/presentation/add_investment_screen.dart';
import 'package:opendur/features/investments/presentation/investment_detail_screen.dart';
import 'package:opendur/features/investments/presentation/portfolio_history_screen.dart';
import 'package:opendur/features/investments/domain/investment_model.dart';
import 'package:opendur/features/savings/domain/savings_goal_model.dart';
import 'package:opendur/features/ai_assistant/presentation/dur_chat_screen.dart';
import 'package:opendur/features/income/presentation/record_income_screen.dart';
import 'package:opendur/features/income/presentation/income_history_screen.dart';
import 'package:opendur/features/settings/presentation/settings_screen.dart';
import 'package:opendur/features/settings/presentation/allocation_rules_screen.dart';
import 'package:opendur/features/settings/presentation/bank_link_screen.dart';
import 'package:opendur/features/trading/screens/trading_screen.dart';

// ── Route paths ───────────────────────────────────────────────────────────────
abstract final class AppRoutes {
  static const login = '/login';
  static const onboarding = '/onboarding';
  static const dashboard = '/dashboard';
  static const bills = '/bills';
  static const addBill = '/bills/add';
  static const savings = '/savings';
  static const addGoal = '/savings/add-goal';
  static const investments = '/investments';
  static const addInvestment = '/investments/add';
  static const investmentDetail = '/investments/:id';
  static const portfolioHistory = '/investments/history';
  static const dur = '/dur';
  static const recordIncome = '/income/record';
  static const incomeHistory = '/income/history';
  static const settings = '/settings';
  static const allocationRules = '/settings/allocation-rules';
  static const bankLink = '/settings/bank-link';
  static const trading = '/trading';
}

/// Global router provider. Reads auth state for redirect logic.
final routerProvider = Provider<GoRouter>((ref) {
  debugPrint('🗺️ [app_router] routerProvider: Creating GoRouter');
  final authNotifier = _AuthRedirectNotifier(ref);
  return GoRouter(
    initialLocation: AppRoutes.login,
    refreshListenable: authNotifier,
    redirect: (context, state) {
      final authState = ref.read(authStateProvider);
      final isLoggedIn = authState.valueOrNull != null;
      final onAuthPage =
          state.matchedLocation == AppRoutes.login ||
          state.matchedLocation == AppRoutes.onboarding;

      debugPrint(
        '🗺️ [app_router] redirect: matchedLocation=${state.matchedLocation}, isLoggedIn=$isLoggedIn, onAuthPage=$onAuthPage',
      );

      if (!isLoggedIn && !onAuthPage) {
        debugPrint(
          '🗺️ [app_router] redirect: Not logged in, redirecting to login',
        );
        return AppRoutes.login;
      }
      if (isLoggedIn && state.matchedLocation == AppRoutes.login) {
        debugPrint(
          '🗺️ [app_router] redirect: Logged in on login page, redirecting to dashboard',
        );
        return AppRoutes.dashboard;
      }
      debugPrint('🗺️ [app_router] redirect: No redirect needed');
      return null;
    },
    routes: [
      // ── Auth (no shell) ──────────────────────────────────────────────────
      GoRoute(
        path: AppRoutes.login,
        builder: (_, _) {
          debugPrint('🗺️ [app_router] Builder: LoginScreen');
          return const LoginScreen();
        },
      ),
      GoRoute(
        path: AppRoutes.onboarding,
        builder: (_, _) {
          debugPrint('🗺️ [app_router] Builder: OnboardingScreen');
          return const OnboardingScreen();
        },
      ),

      // ── Income (no bottom nav) ───────────────────────────────────────────
      GoRoute(
        path: AppRoutes.recordIncome,
        builder: (_, _) {
          debugPrint('🗺️ [app_router] Builder: RecordIncomeScreen');
          return const RecordIncomeScreen();
        },
      ),
      GoRoute(
        path: AppRoutes.incomeHistory,
        builder: (_, _) {
          debugPrint('🗺️ [app_router] Builder: IncomeHistoryScreen');
          return const IncomeHistoryScreen();
        },
      ),

      // ── Main shell (bottom nav: Dashboard | Bills | Savings | Investments | Dur) ──
      ShellRoute(
        builder: (context, state, child) {
          debugPrint(
            '🗺️ [app_router] ShellRoute builder: matchedLocation=${state.matchedLocation}',
          );
          return _MainShell(child: child);
        },
        routes: [
          GoRoute(
            path: AppRoutes.dashboard,
            pageBuilder: (_, _) {
              debugPrint('🗺️ [app_router] PageBuilder: DashboardScreen');
              return const NoTransitionPage(child: DashboardScreen());
            },
          ),
          GoRoute(
            path: AppRoutes.bills,
            pageBuilder: (_, _) {
              debugPrint('🗺️ [app_router] PageBuilder: BillsScreen');
              return const NoTransitionPage(child: BillsScreen());
            },
            routes: [
              GoRoute(
                path: 'add',
                builder: (_, _) {
                  debugPrint('🗺️ [app_router] Builder: AddBillScreen');
                  return const AddBillScreen();
                },
              ),
            ],
          ),
          GoRoute(
            path: AppRoutes.savings,
            pageBuilder: (_, _) {
              debugPrint('🗺️ [app_router] PageBuilder: SavingsScreen');
              return const NoTransitionPage(child: SavingsScreen());
            },
            routes: [
              GoRoute(
                path: 'add-goal',
                builder: (context, state) {
                  final goal = state.extra as SavingsGoalModel?;
                  debugPrint(
                    '🗺️ [app_router] Builder: AddGoalScreen edit=${goal != null}',
                  );
                  return AddGoalScreen(editGoal: goal);
                },
              ),
            ],
          ),
          GoRoute(
            path: AppRoutes.investments,
            pageBuilder: (_, _) {
              debugPrint('🗺️ [app_router] PageBuilder: InvestmentsScreen');
              return const NoTransitionPage(child: InvestmentsScreen());
            },
            routes: [
              GoRoute(
                path: 'add',
                builder: (context, state) {
                  final inv = state.extra as InvestmentModel?;
                  debugPrint(
                    '🗺️ [app_router] Builder: AddInvestmentScreen edit=${inv != null}',
                  );
                  return AddInvestmentScreen(editInvestment: inv);
                },
              ),
              GoRoute(
                path: 'history',
                builder: (_, _) {
                  debugPrint(
                    '🗺️ [app_router] Builder: PortfolioHistoryScreen',
                  );
                  return const PortfolioHistoryScreen();
                },
              ),
              GoRoute(
                path: ':id',
                builder: (context, state) {
                  final id = state.pathParameters['id']!;
                  debugPrint(
                    '🗺️ [app_router] Builder: InvestmentDetailScreen for id=$id',
                  );
                  return InvestmentDetailScreen(id: id);
                },
              ),
            ],
          ),
          GoRoute(
            path: AppRoutes.dur,
            pageBuilder: (_, _) {
              debugPrint('🗺️ [app_router] PageBuilder: DurChatScreen');
              return const NoTransitionPage(child: DurChatScreen());
            },
          ),
          GoRoute(
            path: AppRoutes.trading,
            pageBuilder: (_, _) {
              debugPrint('🗺️ [app_router] PageBuilder: TradingScreen');
              return const NoTransitionPage(child: TradingScreen());
            },
          ),
        ],
      ),

      // ── Settings (outside shell for full screen) ─────────────────────────
      GoRoute(
        path: AppRoutes.settings,
        builder: (_, _) {
          debugPrint('🗺️ [app_router] Builder: SettingsScreen');
          return const SettingsScreen();
        },
        routes: [
          GoRoute(
            path: 'allocation-rules',
            builder: (_, _) {
              debugPrint('🗺️ [app_router] Builder: AllocationRulesScreen');
              return const AllocationRulesScreen();
            },
          ),
          GoRoute(
            path: 'bank-link',
            builder: (_, _) {
              debugPrint('🗺️ [app_router] Builder: BankLinkScreen');
              return const BankLinkScreen();
            },
          ),
        ],
      ),
    ],
  );
});

// ── Bottom nav shell ──────────────────────────────────────────────────────────

class _MainShell extends StatelessWidget {
  final Widget child;
  const _MainShell({required this.child});

  static const _tabs = [
    AppRoutes.dashboard,
    AppRoutes.bills,
    AppRoutes.savings,
    AppRoutes.investments,
    AppRoutes.dur,
    AppRoutes.trading,
  ];

  int _activeIndex(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    for (int i = 0; i < _tabs.length; i++) {
      if (location.startsWith(_tabs[i])) return i;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final idx = _activeIndex(context);
    debugPrint(
      '🗺️ [app_router] _MainShell: activeIndex=$idx, location=${GoRouterState.of(context).matchedLocation}',
    );
    return Scaffold(
      body: child,
      bottomNavigationBar: NavigationBar(
        selectedIndex: idx,
        onDestinationSelected: (i) {
          debugPrint('🗺️ [app_router] _MainShell: navigating to ${_tabs[i]}');
          context.go(_tabs[i]);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.credit_card_outlined),
            selectedIcon: Icon(Icons.credit_card_rounded),
            label: 'Bills',
          ),
          NavigationDestination(
            icon: Icon(Icons.account_balance_wallet_outlined),
            selectedIcon: Icon(Icons.account_balance_wallet_rounded),
            label: 'Savings',
          ),
          NavigationDestination(
            icon: Icon(Icons.trending_up_outlined),
            selectedIcon: Icon(Icons.trending_up_rounded),
            label: 'Investment',
          ),
          NavigationDestination(
            icon: Icon(Icons.auto_awesome_outlined),
            selectedIcon: Icon(Icons.auto_awesome),
            label: 'Dur',
          ),
          NavigationDestination(
            icon: Icon(Icons.candlestick_chart_outlined),
            selectedIcon: Icon(Icons.candlestick_chart_rounded),
            label: 'Trades',
          ),
        ],
      ),
    );
  }
}

// ── Auth redirect notifier ────────────────────────────────────────────────────
class _AuthRedirectNotifier extends ChangeNotifier {
  _AuthRedirectNotifier(Ref ref) {
    debugPrint(
      '🗺️ [app_router] _AuthRedirectNotifier: Listening to authStateProvider',
    );
    ref.listen(authStateProvider, (previous, next) {
      debugPrint(
        '🗺️ [app_router] _AuthRedirectNotifier: authState changed, notifying listeners',
      );
      notifyListeners();
    });
  }
}
