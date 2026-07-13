import 'package:flutter/material.dart';
import 'package:opendur/core/utils/app_date_utils.dart';
import 'package:opendur/core/utils/currency_formatter.dart';
import 'package:opendur/features/bills/domain/bill_model.dart';
import 'bill_brand.dart';

/// A single coloured payment card in the overlapping bills stack.
///
/// - Tap        → toggle paid / unpaid
/// - Long-press → actions (edit / delete)
class BillCard extends StatelessWidget {
  final BillModel bill;
  final BillBrand brand;
  final double height;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  const BillCard({
    super.key,
    required this.bill,
    required this.brand,
    required this.height,
    this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    // Dark overlay on every tab: darken the brand colour but stay opaque.
    final cardColor = Color.alphaBlend(
      Colors.black.withValues(alpha: 0.4),
      brand.color,
    );
    const on = Colors.white;
    final paid = bill.isPaid;

    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        height: height,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        decoration: BoxDecoration(
          color: cardColor,
          // Rounded top, square bottom — the tabs tuck under each other.
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          boxShadow: const [
            // Upward shadow so each card lifts off the one it overlaps.
            BoxShadow(
              color: Color(0x66000000),
              blurRadius: 18,
              offset: Offset(0, -4),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _LogoBadge(brand: brand, bill: bill),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    bill.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: on,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      decoration: paid ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    _subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: on.withValues(alpha: 0.7),
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  CurrencyFormatter.compact(
                    bill.amount,
                    currency: bill.currency,
                  ),
                  style: TextStyle(
                    color: on,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 7),
                _ProgressDots(
                  filled: paid
                      ? 4
                      : (bill.allocationProgress * 4).ceil().clamp(0, 4),
                  onColor: on,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String get _subtitle {
    if (bill.isPaid) return 'Paid';
    if (bill.isOverdue) return AppDateUtils.dueLabel(bill.nextDueDate);
    return AppDateUtils.shortDate(bill.nextDueDate);
  }
}

class _LogoBadge extends StatelessWidget {
  final BillBrand brand;
  final BillModel bill;

  const _LogoBadge({required this.brand, required this.bill});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.black.withValues(alpha: 0.06)),
      ),
      alignment: Alignment.center,
      child: brand.asset != null
          ? Padding(
              padding: const EdgeInsets.all(9),
              child: Image.asset(
                brand.asset!,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.medium,
                errorBuilder: (_, _, _) => _emoji(),
              ),
            )
          : _emoji(),
    );
  }

  Widget _emoji() =>
      Text(bill.category.icon, style: const TextStyle(fontSize: 20));
}

class _ProgressDots extends StatelessWidget {
  final int filled;
  final Color onColor;

  const _ProgressDots({required this.filled, required this.onColor});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 4; i++) ...[
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(
              color: onColor.withValues(alpha: i < filled ? 0.95 : 0.32),
              shape: BoxShape.circle,
            ),
          ),
          if (i != 3) const SizedBox(width: 3),
        ],
      ],
    );
  }
}
