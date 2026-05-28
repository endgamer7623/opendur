import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:opendur/features/ai_assistant/presentation/dur_chat_screen.dart';
import 'package:opendur/features/bills/presentation/add_bill_screen.dart';
import 'package:opendur/features/bills/presentation/bills_screen.dart';
import 'package:opendur/features/dashboard/presentation/dashboard_screen.dart';
import 'package:opendur/features/investments/domain/investment_model.dart';
import 'package:opendur/features/investments/presentation/add_investment_screen.dart';
import 'package:opendur/features/investments/presentation/investment_detail_screen.dart';
import 'package:opendur/features/investments/presentation/investments_screen.dart';
import 'package:opendur/features/investments/presentation/portfolio_history_screen.dart';
import 'package:opendur/features/savings/domain/savings_goal_model.dart';
import 'package:opendur/features/savings/presentation/add_goal_screen.dart';
import 'package:opendur/features/savings/presentation/savings_screen.dart';
import 'package:opendur/features/settings/presentation/allocation_rules_screen.dart';
import 'package:opendur/features/settings/presentation/bank_link_screen.dart';
import 'package:opendur/features/settings/presentation/settings_screen.dart';
import 'package:opendur/features/trading/screens/trading_screen.dart';

// Separate navigator key — must not share with the main app router.
final _panelNavKey = GlobalKey<NavigatorState>(debugLabel: 'wallpaperPanel');

/// GoRouter for the Mode1 financial panel in wallpaper mode.
/// No auth redirect — the user is already authenticated to reach wallpaper mode.
final wallpaperRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    navigatorKey: _panelNavKey,
    initialLocation: '/dashboard',
    routes: [
      ShellRoute(
        builder: (context, state, child) => _PanelShell(child: child),
        routes: [
          GoRoute(
            path: '/dashboard',
            pageBuilder: (_, _) =>
                const NoTransitionPage(child: DashboardScreen()),
          ),
          GoRoute(
            path: '/bills',
            pageBuilder: (_, _) =>
                const NoTransitionPage(child: BillsScreen()),
            routes: [
              GoRoute(
                path: 'add',
                builder: (_, _) => const AddBillScreen(),
              ),
            ],
          ),
          GoRoute(
            path: '/savings',
            pageBuilder: (_, _) =>
                const NoTransitionPage(child: SavingsScreen()),
            routes: [
              GoRoute(
                path: 'add-goal',
                builder: (context, state) =>
                    AddGoalScreen(editGoal: state.extra as SavingsGoalModel?),
              ),
            ],
          ),
          GoRoute(
            path: '/investments',
            pageBuilder: (_, _) =>
                const NoTransitionPage(child: InvestmentsScreen()),
            routes: [
              GoRoute(
                path: 'add',
                builder: (context, state) => AddInvestmentScreen(
                    editInvestment: state.extra as InvestmentModel?),
              ),
              GoRoute(
                path: 'history',
                builder: (_, _) => const PortfolioHistoryScreen(),
              ),
              GoRoute(
                path: ':id',
                builder: (context, state) => InvestmentDetailScreen(
                    id: state.pathParameters['id']!),
              ),
            ],
          ),
          GoRoute(
            path: '/dur',
            pageBuilder: (_, _) =>
                const NoTransitionPage(child: DurChatScreen()),
          ),
          GoRoute(
            path: '/trading',
            pageBuilder: (_, _) =>
                const NoTransitionPage(child: TradingScreen()),
          ),
        ],
      ),

      // Settings outside shell
      GoRoute(
        path: '/settings',
        builder: (_, _) => const SettingsScreen(),
        routes: [
          GoRoute(
            path: 'allocation-rules',
            builder: (_, _) => const AllocationRulesScreen(),
          ),
          GoRoute(
            path: 'bank-link',
            builder: (_, _) => const BankLinkScreen(),
          ),
        ],
      ),
    ],
  );
});

// ── Panel shell with compact bottom nav ───────────────────────────────────────

class _PanelShell extends StatelessWidget {
  final Widget child;
  const _PanelShell({required this.child});

  static const _tabs = [
    '/dashboard',
    '/bills',
    '/savings',
    '/investments',
    '/dur',
    '/trading',
  ];

  int _activeIndex(BuildContext context) {
    final loc = GoRouterState.of(context).matchedLocation;
    for (int i = 0; i < _tabs.length; i++) {
      if (loc.startsWith(_tabs[i])) return i;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: child,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _activeIndex(context),
        labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
        onDestinationSelected: (i) => context.go(_tabs[i]),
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
            label: 'Invest',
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
