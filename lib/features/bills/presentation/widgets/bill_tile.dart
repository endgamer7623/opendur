import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/core/utils/app_date_utils.dart';
import 'package:opendur/core/utils/currency_formatter.dart';
import 'package:opendur/features/bills/domain/bill_model.dart';

class BillTile extends StatelessWidget {
  final BillModel bill;
  final VoidCallback? onTogglePaid;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  const BillTile({
    super.key,
    required this.bill,
    this.onTogglePaid,
    this.onEdit,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Dismissible(
      key: Key(bill.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        color: AppColors.negative.withValues(alpha: 0.15),
        child: const Icon(Icons.delete_outline, color: AppColors.negative),
      ),
      confirmDismiss: (_) async => onDelete != null
          ? await _confirmDelete(context)
          : false,
      onDismissed: (_) => onDelete?.call(),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.lightSurface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: bill.isOverdue
                ? AppColors.billsColor.withValues(alpha: 0.4)
                : AppColors.lightBorder,
          ),
        ),
        child: Row(
          children: [
            // Category icon
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: _accentColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Center(
                child: Text(bill.category.icon,
                    style: const TextStyle(fontSize: 18)),
              ),
            ),
            const SizedBox(width: 12),

            // Bill info
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(bill.name, style: AppTextStyles.labelLarge),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      _DueChip(bill: bill),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          bill.category.label,
                          style: AppTextStyles.labelSmall,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (bill.autoPay && !bill.isPaid) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 5, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.billsColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text('Auto',
                              style: AppTextStyles.labelSmall.copyWith(
                                  color: AppColors.billsColor, fontSize: 10.sp)),
                        ),
                      ],
                    ],
                  ),
                  if (!bill.isPaid && bill.allocatedAmount > 0) ...[
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: bill.allocationProgress,
                        backgroundColor: AppColors.lightBorder,
                        color: bill.isFullyFunded
                            ? AppColors.positive
                            : AppColors.billsColor,
                        minHeight: 4,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${CurrencyFormatter.compact(bill.allocatedAmount)} / ${CurrencyFormatter.compact(bill.amount)} saved',
                      style: AppTextStyles.labelSmall.copyWith(
                          color: AppColors.lightTextSecondary, fontSize: 10.sp),
                    ),
                  ],
                ],
              ),
            ),

            // Amount + toggle
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  CurrencyFormatter.compact(bill.amount,
                      currency: bill.currency),
                  style: AppTextStyles.amountSmall.copyWith(
                    color: bill.isPaid
                        ? AppColors.lightTextMuted
                        : AppColors.lightTextPrimary,
                    decoration:
                        bill.isPaid ? TextDecoration.lineThrough : null,
                  ),
                ),
                const SizedBox(height: 4),
                GestureDetector(
                  onTap: onTogglePaid,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: bill.isPaid
                          ? AppColors.positive.withValues(alpha: 0.15)
                          : AppColors.lightBorder,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      bill.isPaid ? '✓ Paid' : 'Mark paid',
                      style: AppTextStyles.labelSmall.copyWith(
                        color: bill.isPaid
                            ? AppColors.positive
                            : AppColors.lightTextSecondary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Color get _accentColor =>
      bill.isOverdue ? AppColors.negative : AppColors.billsColor;

  Future<bool> _confirmDelete(BuildContext context) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Delete "${bill.name}"?'),
        content: const Text('This action cannot be undone.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.negative,
                foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    return result ?? false;
  }
}

class _DueChip extends StatelessWidget {
  final BillModel bill;
  const _DueChip({required this.bill});

  @override
  Widget build(BuildContext context) {
    if (bill.isPaid) {
      return _chip('Paid', AppColors.positive);
    }
    if (bill.isOverdue) {
      return _chip('Overdue', AppColors.negative);
    }
    final days = bill.daysUntilDue;
    if (days <= 3) {
      return _chip(AppDateUtils.dueLabel(bill.nextDueDate), AppColors.warning);
    }
    return _chip(AppDateUtils.dueLabel(bill.nextDueDate),
        AppColors.lightTextSecondary);
  }

  Widget _chip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(label,
          style: AppTextStyles.labelSmall.copyWith(color: color)),
    );
  }
}
