import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/features/investments/domain/investment_model.dart';

/// One pie/legend slice — a manually tracked asset type or a live broker
/// account, expressed as a single UGX value so both can share one chart.
class PortfolioSlice {
  final String label;
  final String icon;
  final Color color;
  final double valueUgx;

  const PortfolioSlice({
    required this.label,
    required this.icon,
    required this.color,
    required this.valueUgx,
  });
}

const _assetTypeColors = {
  AssetType.treasuryBonds: Color(0xFF1D9E75),
  AssetType.treasuryBills: Color(0xFF16C78A),
  AssetType.fixedDeposit: Color(0xFF8B5CF6),
  AssetType.unitTrust: Color(0xFF3B82F6),
  AssetType.mtnShares: Color(0xFFD4A843),
  AssetType.airtelShares: Color(0xFFF59E0B),
  AssetType.realEstate: Color(0xFFE05252),
  AssetType.agribusiness: Color(0xFF22C55E),
  AssetType.moneyMarketFund: Color(0xFF06B6D4),
};

Color colorForAssetType(AssetType type) =>
    _assetTypeColors[type] ?? AppColors.lightBorder;

class PortfolioPieChart extends StatefulWidget {
  final List<PortfolioSlice> slices;

  const PortfolioPieChart({super.key, required this.slices});

  @override
  State<PortfolioPieChart> createState() => _PortfolioPieChartState();
}

class _PortfolioPieChartState extends State<PortfolioPieChart> {
  int _touchedIndex = -1;

  @override
  Widget build(BuildContext context) {
    final total = widget.slices.fold(0.0, (sum, s) => sum + s.valueUgx);
    if (total <= 0) return const SizedBox.shrink();

    final sections = widget.slices.where((s) => s.valueUgx > 0).toList()
      ..sort((a, b) => b.valueUgx.compareTo(a.valueUgx));

    return SizedBox(
      height: 200,
      child: PieChart(
        PieChartData(
          pieTouchData: PieTouchData(
            touchCallback: (event, response) {
              setState(() {
                if (!event.isInterestedForInteractions ||
                    response == null ||
                    response.touchedSection == null) {
                  _touchedIndex = -1;
                  return;
                }
                _touchedIndex = response.touchedSection!.touchedSectionIndex;
              });
            },
          ),
          sectionsSpace: 2,
          centerSpaceRadius: 48,
          sections: sections.asMap().entries.map((entry) {
            final idx = entry.key;
            final slice = entry.value;
            final pct = slice.valueUgx / total * 100;
            final isTouched = idx == _touchedIndex;

            return PieChartSectionData(
              color: slice.color,
              value: slice.valueUgx,
              title: isTouched
                  ? '${pct.toStringAsFixed(1)}%'
                  : pct >= 10
                  ? '${pct.toStringAsFixed(0)}%'
                  : '',
              radius: isTouched ? 60 : 50,
              titleStyle: TextStyle(
                fontSize: isTouched ? 13 : 11,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
              badgeWidget: isTouched ? _Badge(slice.icon) : null,
              badgePositionPercentageOffset: 1.3,
            );
          }).toList(),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final String emoji;
  const _Badge(this.emoji);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: AppColors.lightSurface,
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.lightBorder, width: 1.5),
      ),
      child: Center(child: Text(emoji, style: const TextStyle(fontSize: 13))),
    );
  }
}
