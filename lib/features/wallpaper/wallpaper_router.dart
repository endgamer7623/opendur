import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:opendur/features/ai_assistant/presentation/dur_chat_screen.dart';
import 'package:opendur/features/bills/domain/bill_model.dart';
import 'package:opendur/features/bills/presentation/add_bill_screen.dart';
import 'package:opendur/features/bills/presentation/bill_detail_screen.dart';
import 'package:opendur/features/bills/presentation/bills_screen.dart';
import 'package:opendur/features/dashboard/presentation/dashboard_screen.dart';
import 'package:opendur/features/income/presentation/income_history_screen.dart';
import 'package:opendur/features/income/presentation/record_income_screen.dart';
import 'package:opendur/features/investments/domain/investment_model.dart';
import 'package:opendur/features/investments/presentation/add_investment_screen.dart';
import 'package:opendur/features/investments/presentation/investment_detail_screen.dart';
import 'package:opendur/features/investments/presentation/investments_screen.dart';
import 'package:opendur/features/investments/presentation/portfolio_history_screen.dart';
import 'package:opendur/features/savings/domain/savings_goal_model.dart';
import 'package:opendur/features/savings/presentation/add_goal_screen.dart';
import 'package:opendur/features/savings/presentation/goal_detail_screen.dart';
import 'package:opendur/features/savings/presentation/savings_screen.dart';
import 'package:opendur/features/settings/presentation/allocation_rules_screen.dart';
import 'package:opendur/features/settings/presentation/bank_link_screen.dart';
import 'package:opendur/features/settings/presentation/settings_screen.dart';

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
                builder: (context, state) =>
                    AddBillScreen(editBill: state.extra as BillModel?),
              ),
              GoRoute(
                path: ':id',
                builder: (context, state) => BillDetailScreen(
                  billId: state.pathParameters['id']!,
                  initial: state.extra as BillModel?,
                ),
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
              GoRoute(
                path: ':id',
                builder: (context, state) => GoalDetailScreen(
                  goalId: state.pathParameters['id']!,
                  initial: state.extra as SavingsGoalModel?,
                ),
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
        ],
      ),

      // Income (outside shell)
      GoRoute(
        path: '/income/record',
        builder: (_, _) => const RecordIncomeScreen(),
      ),
      GoRoute(
        path: '/income/history',
        builder: (_, _) => const IncomeHistoryScreen(),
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

// ── Panel shell (no bottom nav) ───────────────────────────────────────────────

class _PanelShell extends StatelessWidget {
  final Widget child;
  const _PanelShell({required this.child});

  @override
  Widget build(BuildContext context) {
    return Scaffold(body: child);
  }
}
