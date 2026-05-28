import 'package:flutter/material.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/core/utils/currency_formatter.dart';

/// A horizontal scrollable row of quick stat chips at the top of the dashboard.
class QuickStatsBar extends StatelessWidget {
  final double billsBalance;
  final double savingsBalance;
  final double investmentsBalance;
  final String currency;
  final double portfolioRoi;
  final int unpaidBillsCount;

  const QuickStatsBar({
    super.key,
    required this.billsBalance,
    required this.savingsBalance,
    required this.investmentsBalance,
    required this.currency,
    this.portfolioRoi = 0.0,
    this.unpaidBillsCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _stat('Bills', billsBalance, AppColors.billsColor,
              badge: unpaidBillsCount > 0
                  ? '$unpaidBillsCount unpaid'
                  : null),
          const SizedBox(width: 8),
          _stat('Savings', savingsBalance, AppColors.savingsColor),
          const SizedBox(width: 8),
          _stat('Invested', investmentsBalance, AppColors.investmentsColor,
              roiPct: portfolioRoi),
        ],
      ),
    );
  }

  Widget _stat(String label, double amount, Color color,
      {String? badge, double? roiPct}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppTextStyles.labelSmall),
          const SizedBox(height: 2),
          Text(
            CurrencyFormatter.compact(amount),
            style: AppTextStyles.amountTiny.copyWith(color: color),
          ),
          if (badge != null)
            Container(
              margin: const EdgeInsets.only(top: 3),
              padding:
                  const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: AppColors.warning.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(badge,
                  style: AppTextStyles.labelXSmall
                      .copyWith(color: AppColors.warning)),
            ),
          if (roiPct != null)
            Container(
              margin: const EdgeInsets.only(top: 3),
              padding:
                  const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: (roiPct >= 0 ? AppColors.positive : AppColors.negative)
                    .withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                CurrencyFormatter.roi(roiPct),
                style: AppTextStyles.labelXSmall.copyWith(
                  color: roiPct >= 0 ? AppColors.positive : AppColors.negative,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
