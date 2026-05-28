import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/core/router/app_router.dart';
import 'package:opendur/core/utils/app_date_utils.dart';
import 'package:opendur/core/utils/currency_converter.dart';
import 'package:opendur/core/utils/currency_formatter.dart';
import 'package:opendur/core/utils/roi_calculator.dart';
import 'package:opendur/core/providers/exchange_rate_provider.dart';
import 'package:opendur/features/bills/domain/bill_model.dart';
import 'package:opendur/features/investments/domain/investment_model.dart';
import 'package:opendur/features/savings/domain/savings_goal_model.dart';
import 'package:opendur/core/services/proactive_service.dart';
import 'package:opendur/core/services/voice_service.dart';
import 'package:opendur/shared/providers/user_provider.dart';
import 'dashboard_providers.dart';
import 'widgets/box_card.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  bool _balanceHidden = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _fetchInsight());
  }

  Future<void> _fetchInsight() async {
    final insight = await ref.read(proactiveServiceProvider).getInsight('dashboard');
    if (insight != null && mounted) VoiceService.instance.speak(insight);
  }

  @override
  Widget build(BuildContext context) {
    final userAsync = ref.watch(userProfileProvider);
    final billsAsync = ref.watch(dashboardBillsProvider);
    final savingsAsync = ref.watch(dashboardSavingsProvider);
    final investmentsAsync = ref.watch(dashboardInvestmentsProvider);
    final incomeAsync = ref.watch(lastIncomeProvider);

    return Scaffold(
      backgroundColor: AppColors.lightBg,
      body: SafeArea(
        child: RefreshIndicator(
          color: AppColors.cardGradientStart,
          backgroundColor: AppColors.lightSurface,
          onRefresh: () async {
            ref.invalidate(dashboardBillsProvider);
            ref.invalidate(dashboardSavingsProvider);
            ref.invalidate(dashboardInvestmentsProvider);
            ref.invalidate(lastIncomeProvider);
          },
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 16),

                // ── Header ──────────────────────────────────────────────
                _Header(userAsync: userAsync),

                const SizedBox(height: 20),

                // ── Balance card (hero gradient card) ────────────────────
                _BalanceCard(
                  billsAsync: billsAsync,
                  savingsAsync: savingsAsync,
                  investmentsAsync: investmentsAsync,
                  userAsync: userAsync,
                  balanceHidden: _balanceHidden,
                  onToggleHide: () =>
                      setState(() => _balanceHidden = !_balanceHidden),
                ),

                const SizedBox(height: 24),

                // ── Shortcuts ─────────────────────────────────────────────
                _ShortcutsSection(incomeAsync: incomeAsync),

                const SizedBox(height: 24),

                // ── Money boxes ──────────────────────────────────────────
                Text('Your money', style: AppTextStyles.headlineSmall),
                const SizedBox(height: 12),

                billsAsync.when(
                  data: (bills) => _BillsBox(bills: bills),
                  loading: () => const BoxCardShimmer(),
                  error: (_, _) => const BoxCardShimmer(),
                ),
                savingsAsync.when(
                  data: (goals) => _SavingsBox(goals: goals),
                  loading: () => const BoxCardShimmer(),
                  error: (_, _) => const BoxCardShimmer(),
                ),
                investmentsAsync.when(
                  data: (invs) => _InvestmentsBox(investments: invs),
                  loading: () => const BoxCardShimmer(),
                  error: (_, _) => const BoxCardShimmer(),
                ),

                const SizedBox(height: 32),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Header ────────────────────────────────────────────────────────────────────
class _Header extends ConsumerWidget {
  final AsyncValue userAsync;
  const _Header({required this.userAsync});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final firstName =
        userAsync.valueOrNull?.displayName.split(' ').first ?? 'there';
    final greeting = AppDateUtils.greeting();
    final photoUrl = userAsync.valueOrNull?.photoUrl;

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(greeting, style: AppTextStyles.bodySmall),
              Text('$firstName 👋', style: AppTextStyles.headlineMedium),
            ],
          ),
        ),
        // Profile avatar with notification dot
        Stack(
          children: [
            _CircleIconBtn(
              child: photoUrl != null
                  ? ClipOval(
                      child: CachedNetworkImage(
                        imageUrl: photoUrl,
                        width: 40,
                        height: 40,
                        fit: BoxFit.cover,
                      ),
                    )
                  : _placeholderAvatar(userAsync.valueOrNull?.displayName),
              onTap: () => context.push(AppRoutes.settings),
            ),
            Positioned(
              top: 2,
              right: 2,
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: AppColors.negative,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.lightBg, width: 2),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _placeholderAvatar(String? name) {
    final letter = (name?.isNotEmpty == true) ? name![0].toUpperCase() : 'O';
    return Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.cardGradientStart.withValues(alpha: 0.15),
        shape: BoxShape.circle,
      ),
      child: Text(
        letter,
        style: AppTextStyles.labelLarge.copyWith(
          color: AppColors.cardGradientStart,
        ),
      ),
    );
  }
}

class _CircleIconBtn extends StatelessWidget {
  final Widget? child;
  final VoidCallback? onTap;

  const _CircleIconBtn({this.child, this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: const BoxDecoration(
          color: AppColors.lightSurface,
          shape: BoxShape.circle,
        ),
        child: child,
      ),
    );
  }
}

// ── Balance Card (gradient hero) ──────────────────────────────────────────────
class _BalanceCard extends ConsumerWidget {
  final AsyncValue<List<BillModel>> billsAsync;
  final AsyncValue<List<SavingsGoalModel>> savingsAsync;
  final AsyncValue<List<InvestmentModel>> investmentsAsync;
  final AsyncValue userAsync;
  final bool balanceHidden;
  final VoidCallback onToggleHide;

  const _BalanceCard({
    required this.billsAsync,
    required this.savingsAsync,
    required this.investmentsAsync,
    required this.userAsync,
    required this.balanceHidden,
    required this.onToggleHide,
  });

  double _netWorth(Map<String, dynamic>? rates) {
    final bills = billsAsync.valueOrNull;
    final savings = savingsAsync.valueOrNull;
    final investments = investmentsAsync.valueOrNull;
    final billsBalance = bills
            ?.where((b) => !b.isPaid)
            .fold<double>(0, (s, b) => s + CurrencyConverter.toUgx(b.amount, b.currency, rates)) ??
        0;
    final savingsBalance = savings?.fold<double>(
            0, (s, g) => s + CurrencyConverter.toUgx(g.currentAmount, g.currency, rates)) ??
        0;
    final investBalance = investments?.fold<double>(
            0, (s, i) => s + CurrencyConverter.toUgx(i.currentValue, i.currency, rates)) ??
        0;
    return savingsBalance + investBalance - billsBalance;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rates = ref.watch(exchangeRatesProvider).valueOrNull;
    final nw = _netWorth(rates);
    final userName = userAsync.valueOrNull?.displayName ?? 'Account';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            AppColors.cardGradientStart,
            AppColors.cardGradientMid,
            AppColors.cardGradientEnd,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Stack(
        children: [
          // Decorative blobs
          Positioned(
            right: -20,
            top: -20,
            child: Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.08),
              ),
            ),
          ),
          Positioned(
            right: 30,
            bottom: -30,
            child: Container(
              width: 100,
              height: 100,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.06),
              ),
            ),
          ),

          // Edit icon (top-right)
          Positioned(
            top: 0,
            right: 0,
            child: GestureDetector(
              onTap: () => context.push(AppRoutes.settings),
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.edit_outlined,
                  size: 16,
                  color: Colors.white,
                ),
              ),
            ),
          ),

          // Card content
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Account chip
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Main account',
                      style: AppTextStyles.labelMedium.copyWith(
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: Colors.white,
                      size: 16,
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 28),

              // Balance
              balanceHidden
                  ? Text(
                      '••••••••',
                      style: AppTextStyles.amountLarge.copyWith(
                        color: Colors.white,
                        fontSize: 32,
                      ),
                    )
                  : Text(
                      CurrencyFormatter.format(nw, currency: 'UGX'),
                      style: AppTextStyles.amountLarge.copyWith(
                        color: Colors.white,
                      ),
                    ),

              const SizedBox(height: 6),

              // Masked name / identifier
              Text(
                '${userName.substring(0, userName.length > 4 ? 4 : userName.length).padRight(4, '*')} **** **** ****',
                style: AppTextStyles.bodySmall.copyWith(
                  color: Colors.white70,
                  letterSpacing: 1.5,
                ),
              ),

              const SizedBox(height: 28),

              // Action buttons
              _ActionButtonsRow(
                onNewTransfer: () => context.push(AppRoutes.recordIncome),
                onToggleHide: onToggleHide,
                balanceHidden: balanceHidden,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ActionButtonsRow extends StatelessWidget {
  final VoidCallback onNewTransfer;
  final VoidCallback onToggleHide;
  final bool balanceHidden;

  const _ActionButtonsRow({
    required this.onNewTransfer,
    required this.onToggleHide,
    required this.balanceHidden,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _CardAction(
          icon: Icons.add_rounded,
          label: 'New transfer',
          filled: true,
          onTap: onNewTransfer,
        ),
        const SizedBox(width: 20),
        _CardAction(
          icon: balanceHidden
              ? Icons.visibility_outlined
              : Icons.visibility_off_outlined,
          label: 'Details',
          filled: false,
          onTap: onToggleHide,
        ),
        const SizedBox(width: 20),
        _CardAction(
          icon: Icons.more_horiz_rounded,
          label: 'More',
          filled: false,
          onTap: () => _showMoreSheet(context),
        ),
      ],
    );
  }

  void _showMoreSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      builder: (_) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.history_rounded),
              title: const Text('Income history'),
              onTap: () {
                Navigator.pop(context);
                context.push(AppRoutes.incomeHistory);
              },
            ),
            ListTile(
              leading: const Icon(Icons.settings_outlined),
              title: const Text('Settings'),
              onTap: () {
                Navigator.pop(context);
                context.push(AppRoutes.settings);
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _CardAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool filled;
  final VoidCallback onTap;

  const _CardAction({
    required this.icon,
    required this.label,
    required this.filled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: filled
                  ? AppColors.lightTextPrimary
                  : Colors.white.withValues(alpha: 0.15),
              border: filled
                  ? null
                  : Border.all(color: Colors.white.withValues(alpha: 0.4)),
            ),
            child: Icon(
              icon,
              color: filled ? Colors.white : Colors.white,
              size: 22,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: AppTextStyles.labelXSmall.copyWith(color: Colors.white70),
          ),
        ],
      ),
    );
  }
}

// ── Shortcuts Section ─────────────────────────────────────────────────────────
class _ShortcutsSection extends StatelessWidget {
  final AsyncValue incomeAsync;
  const _ShortcutsSection({required this.incomeAsync});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('Shortcuts', style: AppTextStyles.headlineSmall),
            const Spacer(),
            const Icon(
              Icons.edit_outlined,
              size: 18,
              color: AppColors.lightTextMuted,
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _Shortcut(
              icon: Icons.arrow_upward_rounded,
              label: 'record\nincome',
              color: const Color(0xFF4361EE),
              onTap: () => context.push(AppRoutes.recordIncome),
            ),
            _Shortcut(
              icon: Icons.receipt_long_outlined,
              label: 'bills\nvault',
              color: const Color(0xFFFF6B6B),
              onTap: () => context.go(AppRoutes.bills),
            ),
            _Shortcut(
              icon: Icons.savings_outlined,
              label: 'New\nsaving',
              color: const Color(0xFF22C55E),
              onTap: () => context.go(AppRoutes.savings),
            ),
            _Shortcut(
              icon: Icons.auto_awesome_outlined,
              label: 'DurAi',
              color: const Color(0xFFE879F9),
              onTap: () => context.go(AppRoutes.dur),
            ),
          ],
        ),
      ],
    );
  }
}

class _Shortcut extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _Shortcut({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: AppColors.lightSurface,
              shape: BoxShape.circle,
              boxShadow: const [
                BoxShadow(
                  color: Color(0x0D000000),
                  blurRadius: 10,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Icon(icon, color: color, size: 26),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: AppTextStyles.labelSmall.copyWith(
              color: AppColors.lightTextSecondary,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

// ── Bills Vault box card ──────────────────────────────────────────────────────
class _BillsBox extends ConsumerWidget {
  final List<BillModel> bills;
  const _BillsBox({required this.bills});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rates = ref.watch(exchangeRatesProvider).valueOrNull;
    final unpaid = bills.where((b) => !b.isPaid).toList();
    final total = bills.length;
    final paid = total - unpaid.length;
    // Sum in UGX — convert non-UGX bills before adding
    final balance = unpaid.fold<double>(
        0, (s, b) => s + CurrencyConverter.toUgx(b.amount, b.currency, rates));
    final nextDue = unpaid.isEmpty
        ? null
        : (unpaid..sort((a, b) => a.nextDueDate.compareTo(b.nextDueDate)))
              .first;

    return BoxCard(
      boxNumber: 1,
      title: 'Bills Vault',
      balance: balance,
      currency: 'UGX',
      accentColor: AppColors.billsColor,
      onTap: () => context.go(AppRoutes.bills),
      progressWidget: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LinearProgressIndicator(
            value: total > 0 ? paid / total : 0,
            backgroundColor: AppColors.lightBorder,
            color: AppColors.billsColor,
            borderRadius: BorderRadius.circular(4),
            minHeight: 6,
          ),
          const SizedBox(height: 4),
          Text(
            '$paid of $total bills covered this month',
            style: AppTextStyles.bodySmall,
          ),
        ],
      ),
      // Show each bill in its own currency (USD stays USD, JPY stays JPY)
      nextActionLabel: nextDue != null
          ? '${nextDue.name} — ${CurrencyFormatter.compact(nextDue.amount, currency: nextDue.currency)} due in ${nextDue.daysUntilDue} days'
          : null,
    );
  }
}

// ── Savings Core box card ─────────────────────────────────────────────────────
class _SavingsBox extends ConsumerWidget {
  final List<SavingsGoalModel> goals;
  const _SavingsBox({required this.goals});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rates = ref.watch(exchangeRatesProvider).valueOrNull;
    // Convert each goal's amounts to UGX before summing
    final totalCurrent = goals.fold<double>(
        0, (s, g) => s + CurrencyConverter.toUgx(g.currentAmount, g.currency, rates));
    final totalTarget = goals.fold<double>(
        0, (s, g) => s + CurrencyConverter.toUgx(g.targetAmount, g.currency, rates));
    final pct = totalTarget > 0 ? totalCurrent / totalTarget : 0.0;
    final activeGoals = goals.where((g) => !g.isCompleted).length;

    return BoxCard(
      boxNumber: 2,
      title: 'Savings Core',
      balance: totalCurrent,
      currency: 'UGX',
      accentColor: AppColors.savingsColor,
      onTap: () => context.go(AppRoutes.savings),
      progressWidget: Row(
        children: [
          SizedBox(
            width: 52,
            height: 52,
            child: Stack(
              children: [
                CircularProgressIndicator(
                  value: pct.clamp(0.0, 1.0),
                  backgroundColor: AppColors.lightBorder,
                  color: AppColors.savingsColor,
                  strokeWidth: 5,
                ),
                Center(
                  child: Text(
                    '${(pct * 100).round()}%',
                    style: AppTextStyles.labelXSmall.copyWith(
                      color: AppColors.savingsColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${CurrencyFormatter.compact(totalCurrent)} of ${CurrencyFormatter.compact(totalTarget)} goal',
                  style: AppTextStyles.bodySmall,
                ),
                Text(
                  '$activeGoals goal${activeGoals == 1 ? '' : 's'} active',
                  style: AppTextStyles.labelSmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Investment Wallet box card ────────────────────────────────────────────────
class _InvestmentsBox extends ConsumerWidget {
  final List<InvestmentModel> investments;
  const _InvestmentsBox({required this.investments});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rates = ref.watch(exchangeRatesProvider).valueOrNull;
    // Convert each investment's value and capital to UGX before aggregating
    final totalValue = investments.fold<double>(
      0, (s, i) => s + CurrencyConverter.toUgx(i.currentValue, i.currency, rates));
    final totalCapital = investments.fold<double>(
      0, (s, i) => s + CurrencyConverter.toUgx(i.capitalInvested, i.currency, rates));
    final roi = RoiCalculator.portfolioRoi(totalCapital, totalValue);

    return BoxCard(
      boxNumber: 3,
      title: 'Investment Wallet',
      balance: totalValue,
      currency: 'UGX',
      accentColor: AppColors.investmentsColor,
      onTap: () => context.go(AppRoutes.investments),
      statusRow: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: (roi >= 0 ? AppColors.positive : AppColors.negative)
                  .withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              '${roi >= 0 ? '+' : ''}${roi.toStringAsFixed(1)}% overall',
              style: AppTextStyles.labelSmall.copyWith(
                color: roi >= 0 ? AppColors.positive : AppColors.negative,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${investments.length} asset${investments.length == 1 ? '' : 's'}',
            style: AppTextStyles.bodySmall,
          ),
        ],
      ),
      progressWidget: investments.isEmpty
          ? null
          : _AllocationMiniBar(investments: investments),
    );
  }
}

class _AllocationMiniBar extends StatelessWidget {
  final List<InvestmentModel> investments;
  const _AllocationMiniBar({required this.investments});

  @override
  Widget build(BuildContext context) {
    final total = investments.fold<double>(0, (s, i) => s + i.currentValue);
    if (total == 0) return const SizedBox.shrink();

    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        height: 8,
        child: Row(
          children: investments.map((inv) {
            final pct = inv.currentValue / total;
            return Flexible(
              flex: (pct * 1000).round(),
              child: Container(color: inv.assetType.categoryColor),
            );
          }).toList(),
        ),
      ),
    );
  }
}
