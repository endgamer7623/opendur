import 'package:flutter/material.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/core/utils/currency_formatter.dart';

/// A card representing one of the three money boxes.
class BoxCard extends StatelessWidget {
  final int boxNumber;
  final String title;
  final double balance;
  final String currency;
  final Color accentColor;
  final Widget? statusRow;
  final Widget? progressWidget;
  final String? nextActionLabel;
  final VoidCallback? onTap;

  const BoxCard({
    super.key,
    required this.boxNumber,
    required this.title,
    required this.balance,
    required this.currency,
    required this.accentColor,
    this.statusRow,
    this.progressWidget,
    this.nextActionLabel,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.lightSurface,
          borderRadius: BorderRadius.circular(16),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0A000000),
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Accent left border
              Container(
                width: 4,
                decoration: BoxDecoration(
                  color: accentColor,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(16),
                    bottomLeft: Radius.circular(16),
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ── Header ──────────────────────────────────────────
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: accentColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              'Box $boxNumber',
                              style: AppTextStyles.labelSmall
                                  .copyWith(color: accentColor),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(title, style: AppTextStyles.labelLarge),
                          const Spacer(),
                          Icon(Icons.chevron_right,
                              color: AppColors.lightTextMuted, size: 20),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // ── Balance ──────────────────────────────────────────
                      Text(
                        CurrencyFormatter.compact(balance, currency: currency),
                        style: AppTextStyles.amountMedium,
                      ),
                      const SizedBox(height: 12),

                      // ── Progress widget ──────────────────────────────────
                      ?progressWidget,

                      // ── Status row ───────────────────────────────────────
                      if (statusRow != null) ...[
                        const SizedBox(height: 8),
                        statusRow!,
                      ],

                      // ── Next action label ────────────────────────────────
                      if (nextActionLabel != null) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Icon(Icons.schedule,
                                size: 14, color: AppColors.lightTextMuted),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                nextActionLabel!,
                                style: AppTextStyles.bodySmall,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shimmer placeholder while box data loads.
class BoxCardShimmer extends StatelessWidget {
  const BoxCardShimmer({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      height: 110,
      decoration: BoxDecoration(
        color: AppColors.lightSurface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
    );
  }
}
