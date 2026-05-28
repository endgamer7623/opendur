import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/core/utils/app_date_utils.dart';
import 'package:opendur/core/utils/currency_formatter.dart';
import 'package:opendur/features/investments/domain/investment_model.dart';
import 'package:opendur/features/investments/presentation/investment_providers.dart';
import 'package:opendur/shared/widgets/confirm_dialog.dart';
import 'package:opendur/shared/widgets/loading_shimmer.dart';
import 'package:opendur/shared/widgets/opendur_app_bar.dart';
import 'widgets/roi_badge.dart';

class InvestmentDetailScreen extends ConsumerWidget {
  final String id;
  const InvestmentDetailScreen({super.key, required this.id});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inv = ref.watch(investmentByIdProvider(id));

    if (inv == null) {
      // Still loading — check if stream has data yet
      final async = ref.watch(investmentsStreamProvider);
      return async.isLoading
          ? const Scaffold(body: ShimmerList())
          : Scaffold(
              appBar: const OpenDurAppBar(title: 'Investment'),
              body: const Center(child: Text('Investment not found')),
            );
    }

    return Scaffold(
      appBar: OpenDurAppBar(
        title: inv.assetType.label,
        actions: [
          if (inv.isActive)
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => context.push(
                '/investments/add',
                extra: inv,
              ),
            ),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            color: AppColors.negative,
            onPressed: () => _confirmDelete(context, ref, inv),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Status banner for closed investments ───────────────────
            if (!inv.isActive)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                    horizontal: 14, vertical: 10),
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: AppColors.lightTextSecondary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                      color: AppColors.lightTextSecondary.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.archive_outlined,
                        size: 16, color: AppColors.lightTextSecondary),
                    const SizedBox(width: 8),
                    Text(
                      'This investment is closed',
                      style: AppTextStyles.labelMedium,
                    ),
                  ],
                ),
              ),

            // ── Hero card ──────────────────────────────────────────────
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.lightSurface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.lightBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(inv.assetType.icon,
                          style: const TextStyle(fontSize: 36)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(inv.name,
                                style: AppTextStyles.headlineMedium),
                            Text(inv.institution,
                                style: AppTextStyles.bodySmall),
                          ],
                        ),
                      ),
                      RoiBadge(roiPct: inv.roiPct, large: true),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: _statCell(
                          'Capital Invested',
                          CurrencyFormatter.format(inv.capitalInvested, currency: inv.currency),
                        ),
                      ),
                      Expanded(
                        child: _statCell(
                          'Current Value',
                          CurrencyFormatter.format(inv.computedCurrentValue, currency: inv.currency),
                          valueColor: inv.roiPct >= 0
                              ? AppColors.positive
                              : AppColors.negative,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _statCell(
                          'Gain / Loss',
                          CurrencyFormatter.format(inv.absoluteGain, currency: inv.currency),
                          valueColor: inv.absoluteGain >= 0
                              ? AppColors.positive
                              : AppColors.negative,
                        ),
                      ),
                      Expanded(
                        child: _statCell(
                          'Annualised Return',
                          CurrencyFormatter.percent(inv.annualisedReturnPct),
                        ),
                      ),
                    ],
                  ),
                  if (inv.dividendsReceived > 0) ...[
                    const SizedBox(height: 16),
                    _statCell(
                      'Dividends / Interest Received',
                      CurrencyFormatter.format(inv.dividendsReceived, currency: inv.currency),
                      valueColor: AppColors.positive,
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 20),

            // ── Data source label ──────────────────────────────────────
            _DataSourceBadge(inv: inv),

            const SizedBox(height: 20),

            // ── Details ────────────────────────────────────────────────
            Text('Details', style: AppTextStyles.headlineSmall),
            const SizedBox(height: 12),

            _detailTile('Asset Type', inv.assetType.label),
            _detailTile('Category', inv.assetType.category),
            _detailTile('Institution', inv.institution),
            _detailTile(
                'Purchase Date', AppDateUtils.shortDate(inv.purchaseDate)),
            if (inv.interestRate > 0)
              _detailTile('Interest Rate',
                  '${inv.interestRate}% ${inv.interestRateType}'),
            if (inv.maturityDate != null)
              _detailTile(
                'Maturity Date',
                AppDateUtils.shortDate(inv.maturityDate!),
                trailingBadge: inv.isMatured
                    ? 'Matured'
                    : 'in ${inv.daysUntilMaturity} days',
                badgeColor: inv.isMaturingSoon
                    ? AppColors.warning
                    : AppColors.lightTextMuted,
              ),
            if (inv.units > 0) ...[
              _detailTile('Units', CurrencyFormatter.plain(inv.units)),
              _detailTile(
                  'Buy Price / Unit',
                  CurrencyFormatter.format(inv.pricePerUnit, currency: inv.currency)),
              if (inv.currentPricePerUnit > 0)
                _detailTile(
                  'Current Price / Unit',
                  CurrencyFormatter.format(inv.currentPricePerUnit, currency: inv.currency),
                  valueColor: inv.currentPricePerUnit >= inv.pricePerUnit
                      ? AppColors.positive
                      : AppColors.negative,
                ),
            ],
            _detailTile('Currency', inv.currency),

            if (inv.notes.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text('Notes', style: AppTextStyles.headlineSmall),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.lightSurface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.lightBorder),
                ),
                child: Text(inv.notes, style: AppTextStyles.bodyMedium),
              ),
            ],

            const SizedBox(height: 28),

            // ── Actions ────────────────────────────────────────────────
            if (inv.isActive) ...[
              if (inv.assetType.hasUnits)
                _ActionTile(
                  icon: Icons.price_change_outlined,
                  label: 'Log Dividend / Interest',
                  color: AppColors.positive,
                  onTap: () => _showDividendSheet(context, ref, inv),
                ),
              const SizedBox(height: 8),
              _ActionTile(
                icon: Icons.lock_outline,
                label: 'Close Investment',
                subtitle: 'Mark as exited — keeps history intact',
                color: AppColors.warning,
                onTap: () => _showCloseSheet(context, ref, inv),
              ),
            ],

            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  // ── Helpers ──────────────────────────────────────────────────────────────

  Widget _statCell(String label, String value, {Color? valueColor}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTextStyles.labelSmall),
        const SizedBox(height: 2),
        Text(
          value,
          style: AppTextStyles.amountSmall.copyWith(color: valueColor),
        ),
      ],
    );
  }

  Widget _detailTile(String label, String value,
      {String? trailingBadge, Color? badgeColor, Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
              child: Text(label, style: AppTextStyles.labelMedium)),
          Text(
            value,
            style: AppTextStyles.bodyMedium.copyWith(color: valueColor),
          ),
          if (trailingBadge != null) ...[
            const SizedBox(width: 6),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: (badgeColor ?? AppColors.cardGradientStart)
                    .withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                trailingBadge,
                style: AppTextStyles.labelSmall
                    .copyWith(color: badgeColor ?? AppColors.cardGradientStart),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    InvestmentModel inv,
  ) async {
    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Delete investment?',
      message: 'This will permanently remove "${inv.name}".',
    );
    if (confirmed == true && context.mounted) {
      await ref.read(investmentRepositoryProvider).delete(inv.id);
      if (context.mounted) context.pop();
    }
  }

  void _showDividendSheet(
    BuildContext context,
    WidgetRef ref,
    InvestmentModel inv,
  ) {
    final ctrl = TextEditingController();
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.lightSurface,
      isScrollControlled: true,
      builder: (_) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Log Dividend / Interest',
                style: AppTextStyles.headlineSmall),
            const SizedBox(height: 4),
            Text(
              'Total received so far: ${CurrencyFormatter.format(inv.dividendsReceived, currency: inv.currency)}',
              style: AppTextStyles.bodySmall,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: ctrl,
              keyboardType: TextInputType.number,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Amount received (UGX)',
                prefixText: 'UGX ',
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () async {
                  final amount = double.tryParse(ctrl.text);
                  if (amount == null || amount <= 0) return;
                  await ref
                      .read(investmentRepositoryProvider)
                      .logDividend(inv.id, amount);
                  if (context.mounted) Navigator.pop(context);
                },
                child: const Text('Log'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showCloseSheet(
    BuildContext context,
    WidgetRef ref,
    InvestmentModel inv,
  ) {
    final ctrl = TextEditingController(
      text: inv.computedCurrentValue.toStringAsFixed(0),
    );
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.lightSurface,
      isScrollControlled: true,
      builder: (_) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Close Investment', style: AppTextStyles.headlineSmall),
            const SizedBox(height: 4),
            Text(
              'The investment stays in your history. '
              'Enter the final exit value.',
              style: AppTextStyles.bodySmall,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: ctrl,
              keyboardType: TextInputType.number,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Exit value (UGX)',
                prefixText: 'UGX ',
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.warning),
                onPressed: () async {
                  final value = double.tryParse(ctrl.text);
                  await ref
                      .read(investmentRepositoryProvider)
                      .close(inv.id, exitValue: value);
                  if (context.mounted) {
                    Navigator.pop(context);
                    context.pop();
                  }
                },
                child: const Text('Close Investment'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Data source badge ─────────────────────────────────────────────────────────

class _DataSourceBadge extends StatelessWidget {
  final InvestmentModel inv;
  const _DataSourceBadge({required this.inv});

  @override
  Widget build(BuildContext context) {
    final (label, icon, color) = switch (inv.assetType.group) {
      AssetGroup.fixedReturn => (
        'Value calculated from interest rate — accurate to today',
        Icons.functions_outlined,
        AppColors.positive,
      ),
      AssetGroup.unitBased => (
        inv.lastPriceUpdate != null
            ? 'Price updated ${AppDateUtils.relativeDay(inv.lastPriceUpdate!)} — tap sync on list for latest USE prices'
            : 'Price not yet updated — use the sync button or update manually',
        Icons.refresh_outlined,
        inv.lastPriceUpdate != null
            ? AppColors.info
            : AppColors.warning,
      ),
      AssetGroup.illiquid => (
        'Manually valued — update when you get a new appraisal',
        Icons.edit_note_outlined,
        AppColors.lightTextSecondary,
      ),
    };

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style:
                  AppTextStyles.bodySmall.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Action tile ───────────────────────────────────────────────────────────────

class _ActionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? subtitle;
  final Color color;
  final VoidCallback onTap;

  const _ActionTile({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: AppTextStyles.labelLarge
                          .copyWith(color: color)),
                  if (subtitle != null)
                    Text(subtitle!,
                        style: AppTextStyles.bodySmall),
                ],
              ),
            ),
            Icon(Icons.chevron_right,
                color: color.withValues(alpha: 0.6), size: 18),
          ],
        ),
      ),
    );
  }
}
