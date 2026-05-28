import 'package:flutter/material.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/features/investments/domain/investment_model.dart';

/// Full-width bar showing how the portfolio is split by asset type.
class AllocationBar extends StatelessWidget {
  final List<InvestmentModel> investments;

  const AllocationBar({super.key, required this.investments});

  @override
  Widget build(BuildContext context) {
    final total =
        investments.fold<double>(0, (s, i) => s + i.currentValue);
    if (total == 0) return const SizedBox.shrink();

    final grouped = <AssetType, double>{};
    for (final inv in investments) {
      grouped[inv.assetType] =
          (grouped[inv.assetType] ?? 0) + inv.currentValue;
    }

    final sorted = grouped.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Bar
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(
            height: 10,
            child: Row(
              children: sorted.map((e) {
                final pct = e.value / total;
                return Flexible(
                  flex: (pct * 1000).round(),
                  child: Container(color: e.key.categoryColor),
                );
              }).toList(),
            ),
          ),
        ),
        const SizedBox(height: 10),
        // Legend
        Wrap(
          spacing: 10,
          runSpacing: 6,
          children: sorted.map((e) {
            final pct = (e.value / total) * 100;
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: e.key.categoryColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  '${e.key.label.split(' ').first} ${pct.round()}%',
                  style: AppTextStyles.labelSmall,
                ),
              ],
            );
          }).toList(),
        ),
      ],
    );
  }
}
