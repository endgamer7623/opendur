import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/core/router/app_router.dart';
import 'package:opendur/core/utils/currency_formatter.dart';
import 'package:opendur/features/bills/domain/bill_model.dart';
import 'package:opendur/features/bills/presentation/bills_providers.dart';
import 'package:opendur/shared/widgets/empty_state.dart';
import 'package:opendur/shared/widgets/loading_shimmer.dart';
import 'package:opendur/shared/widgets/opendur_app_bar.dart';
import 'widgets/bill_tile.dart';
import 'package:opendur/core/services/proactive_service.dart';
import 'package:opendur/core/services/voice_service.dart';
import 'widgets/upcoming_bills_strip.dart';

class BillsScreen extends ConsumerStatefulWidget {
  const BillsScreen({super.key});

  @override
  ConsumerState<BillsScreen> createState() => _BillsScreenState();
}

class _BillsScreenState extends ConsumerState<BillsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _fetchInsight());
  }

  Future<void> _fetchInsight() async {
    final insight = await ref.read(proactiveServiceProvider).getInsight('bills');
    if (insight != null && mounted) VoiceService.instance.speak(insight);
  }

  @override
  Widget build(BuildContext context) {
    final billsAsync = ref.watch(billsStreamProvider);
    final summary = ref.watch(billsVaultSummaryProvider);
    final critical = ref.watch(criticalBillsProvider);
    final overdueBills = ref.watch(overdueBillsProvider);

    return Scaffold(
      appBar: OpenDurAppBar(
        title: 'Bills Vault',
        actions: [
          IconButton(
            icon: const Icon(Icons.history_rounded),
            onPressed: () => context.push(AppRoutes.incomeHistory),
            tooltip: 'Payment history',
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(AppRoutes.addBill),
        backgroundColor: AppColors.billsColor,
        icon: const Icon(Icons.add_rounded),
        label: const Text(''),
      ),
      body: billsAsync.when(
        loading: () => const ShimmerList(),
        error: (e, _) => ErrorState(
          message: e.toString(),
          onRetry: () => ref.invalidate(billsStreamProvider),
        ),
        data: (bills) {
          if (bills.isEmpty) {
            return EmptyState(
              emoji: '🧾',
              title: 'No bills yet',
              subtitle:
                  'Add your recurring bills and OpenDur will always fund them first when income arrives.',
              actionLabel: 'Add First Bill',
              onAction: () => context.push(AppRoutes.addBill),
            );
          }

          final upcoming =
              bills.where((b) => !b.isPaid && b.daysUntilDue <= 7).toList()
                ..sort((a, b) => a.nextDueDate.compareTo(b.nextDueDate));

          final unpaid = bills.where((b) => !b.isPaid && !b.isOverdue).toList()
            ..sort((a, b) => a.nextDueDate.compareTo(b.nextDueDate));

          final paid = bills.where((b) => b.isPaid).toList();

          return CustomScrollView(
            slivers: [
              // ── Critical / underfunded alert banner ─────────────────────
              if (summary.hasOverdue || summary.hasCritical)
                SliverToBoxAdapter(
                  child: _UnderfundedBanner(
                    overdueCount: summary.overdueCount,
                    overdueAmount: summary.overdueAmount,
                    criticalBills: summary.dueSoon,
                    onRecordIncome: () => context.push(AppRoutes.recordIncome),
                  ),
                ),

              // ── Summary header card ──────────────────────────────────────
              SliverToBoxAdapter(child: _VaultSummaryCard(summary: summary)),

              // ── Upcoming strip (due this week) ───────────────────────────
              if (upcoming.isNotEmpty) ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: Text(
                      'Due this week',
                      style: AppTextStyles.headlineSmall,
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: UpcomingBillsStrip(upcomingBills: upcoming),
                ),
                const SliverToBoxAdapter(child: SizedBox(height: 12)),
              ],

              // ── Overdue ──────────────────────────────────────────────────
              if (overdueBills.isNotEmpty) ...[
                SliverToBoxAdapter(
                  child: _sectionHeader('⚠️ Overdue', AppColors.negative),
                ),
                SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (_, i) => _BillTileWrapper(bill: overdueBills[i]),
                    childCount: overdueBills.length,
                  ),
                ),
              ],

              // ── Unpaid ───────────────────────────────────────────────────
              if (unpaid.isNotEmpty) ...[
                SliverToBoxAdapter(
                  child: _sectionHeader(
                    'Upcoming',
                    AppColors.lightTextSecondary,
                  ),
                ),
                SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (_, i) => _BillTileWrapper(bill: unpaid[i]),
                    childCount: unpaid.length,
                  ),
                ),
              ],

              // ── Paid ─────────────────────────────────────────────────────
              if (paid.isNotEmpty) ...[
                SliverToBoxAdapter(
                  child: _sectionHeader(
                    '✅ Paid this cycle',
                    AppColors.positive,
                  ),
                ),
                SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (_, i) => _BillTileWrapper(bill: paid[i]),
                    childCount: paid.length,
                  ),
                ),
              ],

              const SliverToBoxAdapter(child: SizedBox(height: 120)),
            ],
          );
        },
      ),
    );
  }

  Widget _sectionHeader(String title, Color color) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        title,
        style: AppTextStyles.labelLarge.copyWith(color: color),
      ),
    );
  }
}

// ── Vault Summary Card ────────────────────────────────────────────────────────

class _VaultSummaryCard extends StatelessWidget {
  final BillsVaultSummary summary;
  const _VaultSummaryCard({required this.summary});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.lightSurface,
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _StatColumn(
                  label: 'Total owed',
                  value: CurrencyFormatter.compact(summary.totalOwed),
                  valueColor: AppColors.billsColor,
                ),
              ),
              Expanded(
                child: _StatColumn(
                  label: 'Bills funded',
                  value: '${summary.paidCount} / ${summary.totalCount}',
                ),
              ),
              Expanded(
                child: _StatColumn(
                  label: 'Paid amount',
                  value: CurrencyFormatter.compact(summary.totalPaid),
                  valueColor: AppColors.positive,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // Progress bar
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: summary.totalCount == 0
                  ? 0
                  : summary.paidCount / summary.totalCount,
              backgroundColor: AppColors.lightBorder,
              color: summary.fundedPercentage == 100
                  ? AppColors.positive
                  : AppColors.billsColor,
              minHeight: 6,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${summary.fundedPercentage.toStringAsFixed(0)}% funded this cycle',
            style: AppTextStyles.labelSmall.copyWith(
              color: AppColors.lightTextSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatColumn extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const _StatColumn({
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTextStyles.labelSmall),
        const SizedBox(height: 4),
        Text(
          value,
          style: AppTextStyles.amountSmall.copyWith(
            color: valueColor ?? AppColors.lightTextPrimary,
          ),
        ),
      ],
    );
  }
}

// ── Underfunded Alert Banner ──────────────────────────────────────────────────

class _UnderfundedBanner extends StatelessWidget {
  final int overdueCount;
  final double overdueAmount;
  final List<BillModel> criticalBills;
  final VoidCallback onRecordIncome;

  const _UnderfundedBanner({
    required this.overdueCount,
    required this.overdueAmount,
    required this.criticalBills,
    required this.onRecordIncome,
  });

  @override
  Widget build(BuildContext context) {
    final isOverdue = overdueCount > 0;
    final color = isOverdue ? AppColors.negative : AppColors.warning;
    final icon = isOverdue ? '🚨' : '⚠️';

    String title;
    String subtitle;

    if (isOverdue) {
      title = '$icon $overdueCount overdue bill${overdueCount == 1 ? '' : 's'}';
      subtitle =
          '${CurrencyFormatter.compact(overdueAmount)} is past due. Record income to clear these now.';
    } else {
      final names = criticalBills.take(2).map((b) => b.name).join(', ');
      title = '$icon Bills due very soon';
      subtitle =
          '$names — due in ${criticalBills.first.daysUntilDue} day${criticalBills.first.daysUntilDue == 1 ? '' : 's'}. Make sure funds are ready.';
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.4)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTextStyles.labelMedium.copyWith(color: color),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.lightTextSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          TextButton(
            onPressed: onRecordIncome,
            style: TextButton.styleFrom(
              backgroundColor: color.withOpacity(0.15),
              foregroundColor: color,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Text('Fund now'),
          ),
        ],
      ),
    );
  }
}

// ── Bill Tile Wrapper (handles actions via provider) ─────────────────────────

class _BillTileWrapper extends ConsumerWidget {
  final BillModel bill;
  const _BillTileWrapper({required this.bill});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(billRepositoryProvider);

    return BillTile(
      bill: bill,
      onTogglePaid: () async {
        if (bill.isPaid) {
          await repo.markUnpaid(bill.id);
        } else {
          await repo.markPaid(bill.id);
        }
      },
      onEdit: () => context.push(AppRoutes.addBill, extra: bill),
      onDelete: () async {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (_) => AlertDialog(
            backgroundColor: AppColors.lightSurface,
            title: const Text('Delete bill?'),
            content: Text(
              'Remove "${bill.name}" from your Bills Vault.',
              style: AppTextStyles.bodyMedium,
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.negative,
                ),
                child: const Text('Delete'),
              ),
            ],
          ),
        );
        if (confirmed == true) await repo.delete(bill.id);
      },
    );
  }
}
