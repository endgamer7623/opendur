import 'package:flutter/material.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/core/utils/currency_formatter.dart';
import 'package:opendur/features/investments/domain/investment_model.dart';
import 'roi_badge.dart';

// ── Dark palette (shared look with the Home / Bills screens) ─────────────────
const _surface = Color(0xFF161719);
const _cardBorder = Color(0x14FFFFFF);
const _accent = AppColors.investmentsColor; // gold

class AssetCard extends StatelessWidget {
  final InvestmentModel investment;
  final VoidCallback? onTap;
  final VoidCallback? onUpdatePrice;
  final VoidCallback? onUpdateValue;

  const AssetCard({
    super.key,
    required this.investment,
    this.onTap,
    this.onUpdatePrice,
    this.onUpdateValue,
  });

  @override
  Widget build(BuildContext context) {
    final inv = investment;
    final currentValue = inv.computedCurrentValue;
    final hasAction = onUpdatePrice != null || onUpdateValue != null;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: inv.isMaturingSoon
                ? AppColors.warning.withValues(alpha: 0.5)
                : inv.isMatured
                ? AppColors.positive.withValues(alpha: 0.4)
                : _cardBorder,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header row ──────────────────────────────────────────────
            Row(
              children: [
                Text(inv.assetType.icon, style: const TextStyle(fontSize: 22)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        inv.name,
                        style: AppTextStyles.labelMedium.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        inv.institution,
                        style: AppTextStyles.labelSmall.copyWith(
                          color: Colors.white54,
                        ),
                      ),
                    ],
                  ),
                ),
                RoiBadge(roiPct: inv.roiPct),
              ],
            ),

            const SizedBox(height: 14),

            // ── Values row ──────────────────────────────────────────────
            Row(
              children: [
                Expanded(
                  child: _ValueCell(
                    label: 'Current value',
                    value: CurrencyFormatter.compact(currentValue, currency: inv.currency),
                    valueColor: _accent,
                  ),
                ),
                Expanded(
                  child: _ValueCell(
                    label: 'Capital',
                    value: CurrencyFormatter.compact(inv.capitalInvested, currency: inv.currency),
                  ),
                ),
                Expanded(
                  child: _ValueCell(
                    label: 'Gain',
                    value: CurrencyFormatter.compact(inv.absoluteGain, currency: inv.currency),
                    valueColor: inv.absoluteGain >= 0
                        ? AppColors.positive
                        : AppColors.negative,
                  ),
                ),
              ],
            ),

            // ── Maturity / units row ─────────────────────────────────────
            if (inv.assetType.hasMaturityDate && inv.maturityDate != null) ...[
              const SizedBox(height: 12),
              _MaturityChip(investment: inv),
            ],

            if (inv.assetType.hasUnits && inv.units > 0) ...[
              const SizedBox(height: 12),
              _UnitsRow(investment: inv),
            ],

            // ── Action buttons ───────────────────────────────────────────
            if (hasAction) ...[
              const SizedBox(height: 12),
              const Divider(height: 1, color: _cardBorder),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (onUpdatePrice != null)
                    _ActionButton(
                      label: 'Update price',
                      icon: Icons.edit_rounded,
                      onTap: onUpdatePrice!,
                    ),
                  if (onUpdateValue != null)
                    _ActionButton(
                      label: 'Update value',
                      icon: Icons.update_rounded,
                      onTap: onUpdateValue!,
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ValueCell extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const _ValueCell({required this.label, required this.value, this.valueColor});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTextStyles.labelXSmall.copyWith(color: Colors.white38),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: AppTextStyles.amountSmall.copyWith(
            color: valueColor ?? Colors.white,
          ),
        ),
      ],
    );
  }
}

class _MaturityChip extends StatelessWidget {
  final InvestmentModel investment;
  const _MaturityChip({required this.investment});

  @override
  Widget build(BuildContext context) {
    final days = investment.daysUntilMaturity ?? 0;
    final isMatured = investment.isMatured;
    final isSoon = investment.isMaturingSoon;

    Color chipColor;
    String label;

    if (isMatured) {
      chipColor = AppColors.positive;
      label = '✅ Matured';
    } else if (isSoon) {
      chipColor = AppColors.warning;
      label = '⏳ Matures in $days day${days == 1 ? '' : 's'}';
    } else {
      chipColor = Colors.white54;
      label = '📅 $days days to maturity';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: chipColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: chipColor.withValues(alpha: 0.3)),
      ),
      child: Text(
        label,
        style: AppTextStyles.labelSmall.copyWith(color: chipColor),
      ),
    );
  }
}

class _UnitsRow extends StatelessWidget {
  final InvestmentModel investment;
  const _UnitsRow({required this.investment});

  @override
  Widget build(BuildContext context) {
    final inv = investment;
    final priceChange = inv.currentPricePerUnit - inv.pricePerUnit;
    final priceChangePct = inv.pricePerUnit > 0
        ? (priceChange / inv.pricePerUnit) * 100
        : 0.0;

    return Row(
      children: [
        Text(
          '${inv.units.toStringAsFixed(0)} units',
          style: AppTextStyles.labelSmall.copyWith(color: Colors.white54),
        ),
        const SizedBox(width: 8),
        Text(
          'Buy: ${CurrencyFormatter.format(inv.pricePerUnit, currency: inv.currency)}',
          style: AppTextStyles.labelSmall.copyWith(color: Colors.white54),
        ),
        const SizedBox(width: 8),
        Text(
          'Now: ${CurrencyFormatter.format(inv.currentPricePerUnit, currency: inv.currency)}',
          style: AppTextStyles.labelSmall.copyWith(
            color: priceChange >= 0 ? AppColors.positive : AppColors.negative,
          ),
        ),
        const SizedBox(width: 4),
        Text(
          '(${priceChange >= 0 ? '+' : ''}${priceChangePct.toStringAsFixed(1)}%)',
          style: AppTextStyles.labelSmall.copyWith(
            color: priceChange >= 0 ? AppColors.positive : AppColors.negative,
          ),
        ),
        if (inv.lastPriceUpdate != null) ...[
          const Spacer(),
          Text(
            'Updated ${_daysAgo(inv.lastPriceUpdate!)}',
            style: AppTextStyles.labelXSmall.copyWith(color: Colors.white38),
          ),
        ],
      ],
    );
  }

  String _daysAgo(DateTime date) {
    final diff = DateTime.now().difference(date).inDays;
    if (diff == 0) return 'today';
    if (diff == 1) return 'yesterday';
    return '$diff days ago';
  }
}

class _ActionButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  const _ActionButton({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 14),
      label: Text(label, style: AppTextStyles.labelSmall.copyWith(color: _accent)),
      style: TextButton.styleFrom(
        foregroundColor: _accent,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),
    );
  }
}
