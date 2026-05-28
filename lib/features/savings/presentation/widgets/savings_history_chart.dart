import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/core/utils/currency_formatter.dart';

/// Simple line chart showing savings balance over time.
/// Pass a list of (date, balance) data points.
class SavingsHistoryChart extends StatelessWidget {
  final List<({DateTime date, double balance})> data;
  final double targetAmount;

  const SavingsHistoryChart({
    super.key,
    required this.data,
    this.targetAmount = 0,
  });

  @override
  Widget build(BuildContext context) {
    if (data.isEmpty) return const SizedBox.shrink();

    final maxY =
        (data.map((d) => d.balance).reduce((a, b) => a > b ? a : b) *
                1.1)
            .ceilToDouble();

    final spots = data.asMap().entries.map((e) {
      return FlSpot(e.key.toDouble(), e.value.balance);
    }).toList();

    return SizedBox(
      height: 140,
      child: LineChart(
        LineChartData(
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            getDrawingHorizontalLine: (_) => FlLine(
              color: AppColors.lightBorder,
              strokeWidth: 1,
            ),
          ),
          titlesData: FlTitlesData(
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 52,
                getTitlesWidget: (v, meta) => Text(
                  CurrencyFormatter.compact(v),
                  style: AppTextStyles.labelSmall,
                ),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            topTitles:
                AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles:
                AxisTitles(sideTitles: SideTitles(showTitles: false)),
          ),
          borderData: FlBorderData(show: false),
          minY: 0,
          maxY: maxY,
          extraLinesData: targetAmount > 0
              ? ExtraLinesData(horizontalLines: [
                  HorizontalLine(
                    y: targetAmount,
                    color: AppColors.positive.withValues(alpha: 0.4),
                    strokeWidth: 1.5,
                    dashArray: [4, 4],
                    label: HorizontalLineLabel(
                      show: true,
                      labelResolver: (_) => 'Target',
                      style: AppTextStyles.labelSmall
                          .copyWith(color: AppColors.positive),
                    ),
                  ),
                ])
              : null,
          lineBarsData: [
            LineChartBarData(
              spots: spots,
              isCurved: true,
              color: AppColors.savingsColor,
              barWidth: 2.5,
              dotData: FlDotData(show: false),
              belowBarData: BarAreaData(
                show: true,
                color: AppColors.savingsColor.withValues(alpha: 0.1),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
