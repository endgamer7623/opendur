import 'package:flutter/material.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/core/utils/currency_formatter.dart';

/// Coloured badge showing ROI percentage.
class RoiBadge extends StatelessWidget {
  final double roiPct;
  final bool large;

  const RoiBadge({super.key, required this.roiPct, this.large = false});

  @override
  Widget build(BuildContext context) {
    final isPositive = roiPct >= 0;
    final color = isPositive ? AppColors.positive : AppColors.negative;

    return Container(
      padding: EdgeInsets.symmetric(
          horizontal: large ? 10 : 7, vertical: large ? 5 : 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isPositive ? Icons.arrow_upward : Icons.arrow_downward,
            size: large ? 14 : 11,
            color: color,
          ),
          const SizedBox(width: 2),
          Text(
            CurrencyFormatter.roi(roiPct),
            style: (large ? AppTextStyles.labelMedium : AppTextStyles.labelSmall)
                .copyWith(color: color),
          ),
        ],
      ),
    );
  }
}
