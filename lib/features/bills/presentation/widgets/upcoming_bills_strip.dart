import 'package:flutter/material.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/core/utils/app_date_utils.dart';
import 'package:opendur/core/utils/currency_formatter.dart';
import 'package:opendur/features/bills/domain/bill_model.dart';

/// Horizontal scrollable strip of upcoming bill chips.
class UpcomingBillsStrip extends StatelessWidget {
  final List<BillModel> upcomingBills;

  const UpcomingBillsStrip({super.key, required this.upcomingBills});

  @override
  Widget build(BuildContext context) {
    if (upcomingBills.isEmpty) return const SizedBox.shrink();

    return SizedBox(
      height: 90,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: upcomingBills.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) => _BillChip(bill: upcomingBills[i]),
      ),
    );
  }
}

class _BillChip extends StatelessWidget {
  final BillModel bill;
  const _BillChip({required this.bill});

  @override
  Widget build(BuildContext context) {
    final color = bill.isOverdue ? AppColors.negative : AppColors.billsColor;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(bill.name,
              style: AppTextStyles.labelMedium.copyWith(color: color)),
          const SizedBox(height: 2),
          Text(
            CurrencyFormatter.compact(bill.amount, currency: bill.currency),
            style: AppTextStyles.amountTiny,
          ),
          const SizedBox(height: 2),
          Text(AppDateUtils.dayMonth(bill.nextDueDate),
              style: AppTextStyles.labelSmall),
        ],
      ),
    );
  }
}
