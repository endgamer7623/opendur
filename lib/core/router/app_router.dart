import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/features/ai_assistant/presentation/dur_chat_screen.dart';
import 'package:opendur/features/auth/presentation/login_screen.dart';
import 'package:opendur/features/auth/presentation/onboarding_screen.dart';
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
import 'package:opendur/features/savings/presentation/savings_screen.dart';
import 'package:opendur/features/settings/presentation/allocation_rules_screen.dart';
import 'package:opendur/features/settings/presentation/bank_link_screen.dart';
import 'package:opendur/features/settings/presentation/settings_screen.dart';
import 'package:opendur/features/trading/screens/trading_screen.dart';
import 'package:opendur/shared/providers/user_provider.dart';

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

final routerProvider = Provider<GoRouter>((ref) {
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

      if (!isLoggedIn && !onAuthPage) return AppRoutes.login;
      if (isLoggedIn && state.matchedLocation == AppRoutes.login) {
        return AppRoutes.dashboard;
      }
      return null;
    },
    routes: [
      GoRoute(path: AppRoutes.login, builder: (_, _) => const LoginScreen()),
      GoRoute(
        path: AppRoutes.onboarding,
        builder: (_, _) => const OnboardingScreen(),
      ),
      GoRoute(
        path: AppRoutes.recordIncome,
        builder: (_, _) => const RecordIncomeScreen(),
      ),
      GoRoute(
        path: AppRoutes.incomeHistory,
        builder: (_, _) => const IncomeHistoryScreen(),
      ),
      ShellRoute(
        builder: (context, state, child) => _MainShell(child: child),
        routes: [
          GoRoute(
            path: AppRoutes.dashboard,
            pageBuilder: (_, _) =>
                const NoTransitionPage(child: DashboardScreen()),
          ),
          GoRoute(
            path: AppRoutes.bills,
            pageBuilder: (_, _) => const NoTransitionPage(child: BillsScreen()),
            routes: [
              GoRoute(path: 'add', builder: (_, _) => const AddBillScreen()),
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
            path: AppRoutes.savings,
            pageBuilder: (_, _) =>
                const NoTransitionPage(child: SavingsScreen()),
            routes: [
              GoRoute(
                path: 'add-goal',
                builder: (context, state) {
                  final goal = state.extra as SavingsGoalModel?;
                  return AddGoalScreen(editGoal: goal);
                },
              ),
            ],
          ),
          GoRoute(
            path: AppRoutes.investments,
            pageBuilder: (_, _) =>
                const NoTransitionPage(child: InvestmentsScreen()),
            routes: [
              GoRoute(
                path: 'add',
                builder: (context, state) {
                  final investment = state.extra as InvestmentModel?;
                  return AddInvestmentScreen(editInvestment: investment);
                },
              ),
              GoRoute(
                path: 'history',
                builder: (_, _) => const PortfolioHistoryScreen(),
              ),
              GoRoute(
                path: ':id',
                builder: (context, state) {
                  final id = state.pathParameters['id']!;
                  return InvestmentDetailScreen(id: id);
                },
              ),
            ],
          ),
          GoRoute(
            path: AppRoutes.dur,
            pageBuilder: (_, _) =>
                const NoTransitionPage(child: DurChatScreen()),
          ),
          GoRoute(
            path: AppRoutes.trading,
            pageBuilder: (_, _) =>
                const NoTransitionPage(child: TradingScreen()),
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.settings,
        builder: (_, _) => const SettingsScreen(),
        routes: [
          GoRoute(
            path: 'allocation-rules',
            builder: (_, _) => const AllocationRulesScreen(),
          ),
          GoRoute(path: 'bank-link', builder: (_, _) => const BankLinkScreen()),
        ],
      ),
    ],
  );
});

class _MainShell extends StatelessWidget {
  final Widget child;

  const _MainShell({required this.child});

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;

    return Scaffold(
      body: child,
      bottomNavigationBar: _WalletBottomNavigation(location: location),
    );
  }
}

class _WalletBottomNavigation extends StatelessWidget {
  final String location;

  const _WalletBottomNavigation({required this.location});

  bool get _onHome => location.startsWith(AppRoutes.dashboard);
  bool get _onDur => location.startsWith(AppRoutes.dur);
  bool get _onMenuRoute => !_onHome && !_onDur;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        color: const Color(0xFFF8F8F3),
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
        child: Row(
          children: [
            Expanded(
              child: _PillNavButton(
                icon: Icons.home_rounded,
                label: 'Home',
                color: AppColors.cardGradientEnd,
                selected: _onHome,
                onTap: () => context.go(AppRoutes.dashboard),
              ),
            ),
            const SizedBox(width: 18),
            _MenuNavButton(
              selected: _onMenuRoute,
              onTap: () => _showRouteMenu(context),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: _PillNavButton(
                icon: Icons.auto_awesome_rounded,
                label: 'Dur',
                color: const Color(0xFF8DFF17),
                selected: _onDur,
                onTap: () => context.go(AppRoutes.dur),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showRouteMenu(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.lightSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.lightBorder,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                const SizedBox(height: 16),
                _RouteMenuTile(
                  icon: Icons.credit_card_rounded,
                  label: 'Bills',
                  selected: location.startsWith(AppRoutes.bills),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    context.go(AppRoutes.bills);
                  },
                ),
                _RouteMenuTile(
                  icon: Icons.account_balance_wallet_rounded,
                  label: 'Savings',
                  selected: location.startsWith(AppRoutes.savings),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    context.go(AppRoutes.savings);
                  },
                ),
                _RouteMenuTile(
                  icon: Icons.trending_up_rounded,
                  label: 'Investment',
                  selected: location.startsWith(AppRoutes.investments),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    context.go(AppRoutes.investments);
                  },
                ),
                _RouteMenuTile(
                  icon: Icons.candlestick_chart_rounded,
                  label: 'Trades',
                  selected: location.startsWith(AppRoutes.trading),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    context.go(AppRoutes.trading);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PillNavButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  const _PillNavButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? color : color.withValues(alpha: 0.82),
          borderRadius: BorderRadius.circular(24),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: color.withValues(alpha: 0.28),
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: AppColors.white, size: 18),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.labelLarge.copyWith(
                  color: AppColors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MenuNavButton extends StatelessWidget {
  final bool selected;
  final VoidCallback onTap;

  const _MenuNavButton({required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: selected ? AppColors.lightTextPrimary : AppColors.lightSurface,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected
                ? AppColors.lightTextPrimary
                : AppColors.lightTextMuted,
            width: 1,
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x12000000),
              blurRadius: 14,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: Icon(
          Icons.grid_view_rounded,
          color: selected ? AppColors.white : AppColors.black,
          size: 21,
        ),
      ),
    );
  }
}

class _RouteMenuTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _RouteMenuTile({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: selected
              ? AppColors.lightTextPrimary
              : AppColors.lightBorder.withValues(alpha: 0.7),
          shape: BoxShape.circle,
        ),
        child: Icon(
          icon,
          size: 20,
          color: selected ? AppColors.white : AppColors.lightTextPrimary,
        ),
      ),
      title: Text(
        label,
        style: AppTextStyles.labelLarge.copyWith(
          color: AppColors.lightTextPrimary,
          fontWeight: FontWeight.w800,
        ),
      ),
      trailing: selected
          ? const Icon(Icons.check_rounded, color: AppColors.lightTextPrimary)
          : const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.lightTextMuted,
            ),
      onTap: onTap,
    );
  }
}

class _AuthRedirectNotifier extends ChangeNotifier {
  _AuthRedirectNotifier(Ref ref) {
    ref.listen(authStateProvider, (previous, next) {
      notifyListeners();
    });
  }
}
