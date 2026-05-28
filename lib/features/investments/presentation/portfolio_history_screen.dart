import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/core/utils/app_date_utils.dart';
import 'package:opendur/core/utils/currency_formatter.dart';
import 'package:opendur/features/investments/data/investment_repository.dart';
import 'package:opendur/features/investments/domain/investment_model.dart';
import 'package:opendur/features/investments/presentation/investment_providers.dart';
import 'package:opendur/shared/widgets/empty_state.dart';
import 'package:opendur/shared/widgets/loading_shimmer.dart';
import 'package:opendur/shared/widgets/opendur_app_bar.dart';
import 'widgets/roi_badge.dart';

class PortfolioHistoryScreen extends ConsumerWidget {
  const PortfolioHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final historyAsync = ref.watch(portfolioHistoryProvider);
    final closedAsync = ref.watch(closedInvestmentsStreamProvider);

    return Scaffold(
      appBar: const OpenDurAppBar(title: 'Portfolio History'),
      body: CustomScrollView(
        slivers: [
          // ── Portfolio value chart ────────────────────────────────────
          SliverToBoxAdapter(
            child: historyAsync.when(
              loading: () => const SizedBox(
                height: 220,
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) => SizedBox(
                height: 100,
                child: Center(
                  child: Text('Could not load history: $e',
                      style: AppTextStyles.bodySmall),
                ),
              ),
              data: (snapshots) => snapshots.isEmpty
                  ? _NoHistoryYet()
                  : _PortfolioChart(snapshots: snapshots),
            ),
          ),

          // ── Section header: Closed investments ───────────────────────
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 12),
              child: Row(
                children: [
                  Text('Closed Investments',
                      style: AppTextStyles.headlineSmall),
                  const Spacer(),
                  closedAsync.whenData((list) => Text(
                        '${list.length} total',
                        style: AppTextStyles.labelMedium,
                      )).valueOrNull ??
                      const SizedBox.shrink(),
                ],
              ),
            ),
          ),

          // ── Closed investments list ──────────────────────────────────
          closedAsync.when(
            loading: () => const SliverToBoxAdapter(child: ShimmerList()),
            error: (e, _) => SliverToBoxAdapter(
              child: ErrorState(message: e.toString()),
            ),
            data: (closed) {
              if (closed.isEmpty) {
                return SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      children: [
                        const Text('📦',
                            style: TextStyle(fontSize: 40)),
                        const SizedBox(height: 12),
                        Text(
                          'No closed investments yet',
                          style: AppTextStyles.bodyMedium.copyWith(
                              color: AppColors.lightTextSecondary),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'When you close an investment from its detail screen, it appears here.',
                          style: AppTextStyles.bodySmall,
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                );
              }

              return SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (_, i) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _ClosedInvestmentCard(
                        investment: closed[i],
                        onTap: () => context
                            .push('/investments/${closed[i].id}'),
                      ),
                    ),
                    childCount: closed.length,
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

// ── Portfolio value chart ─────────────────────────────────────────────────────

class _PortfolioChart extends StatelessWidget {
  final List<PortfolioSnapshot> snapshots;
  const _PortfolioChart({required this.snapshots});

  @override
  Widget build(BuildContext context) {
    final maxValue =
        snapshots.map((s) => s.totalValue).reduce((a, b) => a > b ? a : b);
    final minValue =
        snapshots.map((s) => s.totalValue).reduce((a, b) => a < b ? a : b);

    // Latest vs first snapshot delta
    final first = snapshots.first;
    final latest = snapshots.last;
    final gain = latest.totalValue - first.totalCapital;
    final roiPct = first.totalCapital > 0
        ? (gain / first.totalCapital) * 100
        : 0.0;

    final spots = snapshots.asMap().entries.map((e) {
      return FlSpot(e.key.toDouble(), e.value.totalValue);
    }).toList();

    final capitalSpots = snapshots.asMap().entries.map((e) {
      return FlSpot(e.key.toDouble(), e.value.totalCapital);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Summary row
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Portfolio value today',
                        style: AppTextStyles.labelSmall),
                    const SizedBox(height: 2),
                    Text(
                      CurrencyFormatter.format(latest.totalValue),
                      style: AppTextStyles.amountMedium.copyWith(
                          color: AppColors.investmentsColor),
                    ),
                  ],
                ),
              ),
              RoiBadge(roiPct: roiPct, large: true),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // Chart
        SizedBox(
          height: 180,
          child: Padding(
            padding: const EdgeInsets.only(right: 12, left: 4),
            child: LineChart(
              LineChartData(
                minY: minValue * 0.95,
                maxY: maxValue * 1.05,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: (maxValue - minValue) / 4,
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: AppColors.lightBorder,
                    strokeWidth: 0.5,
                  ),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  leftTitles: const AxisTitles(),
                  rightTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 56,
                      getTitlesWidget: (value, _) => Text(
                        CurrencyFormatter.compact(value),
                        style: AppTextStyles.labelXSmall,
                      ),
                    ),
                  ),
                  topTitles: const AxisTitles(),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: snapshots.length <= 6
                          ? 1
                          : (snapshots.length / 6).roundToDouble(),
                      getTitlesWidget: (value, _) {
                        final idx = value.toInt();
                        if (idx < 0 || idx >= snapshots.length) {
                          return const SizedBox.shrink();
                        }
                        return Text(
                          AppDateUtils.dayMonth(snapshots[idx].date),
                          style: AppTextStyles.labelXSmall,
                        );
                      },
                    ),
                  ),
                ),
                lineBarsData: [
                  // Capital invested line (dashed)
                  LineChartBarData(
                    spots: capitalSpots,
                    isCurved: false,
                    color: AppColors.lightTextMuted,
                    barWidth: 1,
                    dashArray: [4, 4],
                    dotData: const FlDotData(show: false),
                  ),
                  // Portfolio value line
                  LineChartBarData(
                    spots: spots,
                    isCurved: true,
                    color: AppColors.investmentsColor,
                    barWidth: 2.5,
                    dotData: const FlDotData(show: false),
                    belowBarData: BarAreaData(
                      show: true,
                      color: AppColors.investmentsColor.withValues(alpha: 0.08),
                    ),
                  ),
                ],
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) => AppColors.lightSurface,
                    getTooltipItems: (spots) => spots.map((s) {
                      final idx = s.x.toInt();
                      final snap = snapshots[idx];
                      return LineTooltipItem(
                        '${AppDateUtils.dayMonth(snap.date)}\n${CurrencyFormatter.compact(s.y)}',
                        AppTextStyles.labelSmall,
                      );
                    }).toList(),
                  ),
                ),
              ),
            ),
          ),
        ),

        // Legend
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Row(
            children: [
              _LegendDot(
                  color: AppColors.investmentsColor, label: 'Portfolio value'),
              const SizedBox(width: 16),
              _LegendDot(
                  color: AppColors.lightTextMuted,
                  label: 'Capital invested',
                  dashed: true),
            ],
          ),
        ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;
  final bool dashed;

  const _LegendDot(
      {required this.color, required this.label, this.dashed = false});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 16,
          height: 2,
          decoration: BoxDecoration(
            color: dashed ? Colors.transparent : color,
            border: dashed
                ? Border(
                    bottom: BorderSide(
                        color: color, width: 1, style: BorderStyle.solid))
                : null,
          ),
        ),
        const SizedBox(width: 5),
        Text(label, style: AppTextStyles.labelXSmall),
      ],
    );
  }
}

class _NoHistoryYet extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.lightSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.lightBorder),
      ),
      child: Column(
        children: [
          const Text('📈', style: TextStyle(fontSize: 36)),
          const SizedBox(height: 10),
          Text('No history yet', style: AppTextStyles.headlineSmall),
          const SizedBox(height: 6),
          Text(
            'Portfolio snapshots are saved automatically when you add or update investments.',
            style: AppTextStyles.bodySmall,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

// ── Closed investment card ────────────────────────────────────────────────────

class _ClosedInvestmentCard extends StatelessWidget {
  final InvestmentModel investment;
  final VoidCallback onTap;

  const _ClosedInvestmentCard({
    required this.investment,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final inv = investment;
    final gain = inv.computedCurrentValue - inv.capitalInvested;
    final roiPct = inv.capitalInvested > 0
        ? ((gain + inv.dividendsReceived) / inv.capitalInvested) * 100
        : 0.0;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.lightSurface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.lightBorder),
        ),
        child: Row(
          children: [
            Text(inv.assetType.icon, style: const TextStyle(fontSize: 26)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(inv.name,
                      style: AppTextStyles.labelLarge,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                  Text(
                    '${inv.institution}  ·  ${AppDateUtils.shortDate(inv.purchaseDate)}',
                    style: AppTextStyles.labelSmall
                        .copyWith(color: AppColors.lightTextSecondary),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Text(
                        'Capital: ${CurrencyFormatter.compact(inv.capitalInvested)}',
                        style: AppTextStyles.labelXSmall,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Exit: ${CurrencyFormatter.compact(inv.currentValue)}',
                        style: AppTextStyles.labelXSmall.copyWith(
                          color: gain >= 0
                              ? AppColors.positive
                              : AppColors.negative,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            RoiBadge(roiPct: roiPct),
          ],
        ),
      ),
    );
  }
}
