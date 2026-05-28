import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/core/router/app_router.dart';
import 'package:opendur/core/utils/app_date_utils.dart';
import 'package:opendur/core/utils/currency_formatter.dart';
import 'package:opendur/features/income/domain/income_entry_model.dart';

/// Horizontal pill showing the last income + "+ Record income" CTA.
class IncomeSummaryWidget extends StatelessWidget {
  final IncomeEntryModel? lastIncome;

  const IncomeSummaryWidget({super.key, this.lastIncome});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.lightSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.lightBorder),
      ),
      child: Row(
        children: [
          const Icon(Icons.account_balance_wallet_outlined,
              color: AppColors.lightTextSecondary, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: lastIncome != null
                ? RichText(
                    text: TextSpan(
                      style: AppTextStyles.bodySmall,
                      children: [
                        const TextSpan(text: 'Last income: '),
                        TextSpan(
                          text: CurrencyFormatter.compact(lastIncome!.amount,
                              currency: lastIncome!.currency),
                          style: AppTextStyles.amountTiny.copyWith(
                            color: AppColors.lightTextPrimary,
                          ),
                        ),
                        TextSpan(
                          text:
                              ' — ${AppDateUtils.relativeDay(lastIncome!.date)}',
                        ),
                      ],
                    ),
                  )
                : Text('No income recorded yet',
                    style: AppTextStyles.bodySmall),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () => context.push(AppRoutes.recordIncome),
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.cardGradientStart,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '+ Record',
                style: AppTextStyles.labelSmall
                    .copyWith(color: AppColors.lightBg, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
