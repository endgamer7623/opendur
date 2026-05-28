import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/core/router/app_router.dart';
import 'package:opendur/core/utils/currency_formatter.dart';
import 'package:opendur/features/investments/domain/investment_model.dart';
import 'package:opendur/features/investments/presentation/investment_providers.dart';
import 'package:opendur/shared/widgets/empty_state.dart';
import 'package:opendur/shared/widgets/loading_shimmer.dart';
import 'package:opendur/core/services/proactive_service.dart';
import 'package:opendur/core/services/voice_service.dart';
import 'package:opendur/shared/widgets/opendur_app_bar.dart';
import 'widgets/asset_card.dart';
import 'widgets/portfolio_pie_chart.dart';
import 'widgets/roi_badge.dart';

class InvestmentsScreen extends ConsumerStatefulWidget {
  const InvestmentsScreen({super.key});

  @override
  ConsumerState<InvestmentsScreen> createState() => _InvestmentsScreenState();
}

class _InvestmentsScreenState extends ConsumerState<InvestmentsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  // Asset groups for tab filtering
  final _tabs = ['All', 'Gov\'t', 'Equity', 'Funds', 'Other'];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _fetchInsight());
  }

  Future<void> _fetchInsight() async {
    final insight = await ref.read(proactiveServiceProvider).getInsight('investments');
    if (insight != null && mounted) VoiceService.instance.speak(insight);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final investmentsAsync = ref.watch(investmentsStreamProvider);
    final summary = ref.watch(portfolioSummaryProvider);
    final maturingSoon = ref.watch(maturingSoonProvider);

    return Scaffold(
      appBar: OpenDurAppBar(
        title: 'Investment Wallet',
        actions: [
          IconButton(
            icon: const Icon(Icons.sync_rounded),
            tooltip: 'Sync USE prices',
            onPressed: () => _syncPrices(context, ref),
          ),
          IconButton(
            icon: const Icon(Icons.bar_chart_rounded),
            tooltip: 'Portfolio history',
            onPressed: () => context.push(AppRoutes.portfolioHistory),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(AppRoutes.addInvestment),
        backgroundColor: AppColors.investmentsColor,
        icon: const Icon(Icons.add_rounded),
        label: const Text(''),
      ),
      body: investmentsAsync.when(
        loading: () => const ShimmerList(),
        error: (e, _) => ErrorState(
          message: e.toString(),
          onRetry: () => ref.invalidate(investmentsStreamProvider),
        ),
        data: (investments) {
          if (investments.isEmpty) {
            return _EmptyInvestments(
              onSeedData: () => _seedData(context, ref),
              onAddManually: () => context.push(AppRoutes.addInvestment),
            );
          }

          return CustomScrollView(
            slivers: [
              // ── Maturing soon banner ───────────────────────────────────
              if (maturingSoon.isNotEmpty)
                SliverToBoxAdapter(
                  child: _MaturingBanner(investments: maturingSoon),
                ),

              // ── Portfolio overview card ────────────────────────────────
              SliverToBoxAdapter(
                child: _PortfolioOverviewCard(summary: summary),
              ),

              // ── Pie chart ─────────────────────────────────────────────
              if (summary.hasInvestments)
                SliverToBoxAdapter(child: _PieChartSection(summary: summary)),

              // ── Tab bar ───────────────────────────────────────────────
              SliverToBoxAdapter(
                child: TabBar(
                  controller: _tabController,
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  labelColor: AppColors.investmentsColor,
                  unselectedLabelColor: AppColors.lightTextSecondary,
                  indicatorColor: AppColors.investmentsColor,
                  indicatorSize: TabBarIndicatorSize.label,
                  tabs: _tabs.map((t) => Tab(text: t)).toList(),
                  onTap: (_) => setState(() {}),
                ),
              ),

              // ── Filtered investment list ───────────────────────────────
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
                sliver: _InvestmentList(
                  investments: _filterByTab(investments, _tabController.index),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  List<InvestmentModel> _filterByTab(List<InvestmentModel> all, int tabIndex) {
    switch (tabIndex) {
      case 1: // Gov't
        return all
            .where(
              (i) =>
                  i.assetType == AssetType.treasuryBonds ||
                  i.assetType == AssetType.treasuryBills,
            )
            .toList();
      case 2: // Equity
        return all
            .where(
              (i) =>
                  i.assetType == AssetType.mtnShares ||
                  i.assetType == AssetType.airtelShares,
            )
            .toList();
      case 3: // Funds
        return all
            .where(
              (i) =>
                  i.assetType == AssetType.unitTrust ||
                  i.assetType == AssetType.moneyMarketFund ||
                  i.assetType == AssetType.fixedDeposit,
            )
            .toList();
      case 4: // Other
        return all
            .where(
              (i) =>
                  i.assetType == AssetType.realEstate ||
                  i.assetType == AssetType.agribusiness,
            )
            .toList();
      default:
        return all;
    }
  }

  Future<void> _syncPrices(BuildContext context, WidgetRef ref) async {
    final repo = ref.read(investmentRepositoryProvider);
    final count = await repo.syncUSEPrices();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            count > 0
                ? 'Updated prices for $count investment${count == 1 ? '' : 's'}'
                : 'No live-priced investments to update',
          ),
          backgroundColor: AppColors.lightSurface,
        ),
      );
    }
  }

  Future<void> _seedData(BuildContext context, WidgetRef ref) async {
    await ref.read(investmentRepositoryProvider).seedSampleData();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sample Ugandan investments loaded')),
      );
    }
  }
}

// ── Portfolio overview card ───────────────────────────────────────────────────

class _PortfolioOverviewCard extends StatelessWidget {
  final PortfolioSummary summary;
  const _PortfolioOverviewCard({required this.summary});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(18),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Total portfolio value', style: AppTextStyles.labelSmall),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text(
                  CurrencyFormatter.format(summary.totalCurrentValue),
                  style: AppTextStyles.amountLarge.copyWith(
                    color: AppColors.investmentsColor,
                  ),
                ),
              ),
              RoiBadge(roiPct: summary.overallRoiPct, large: true),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 14),
          Row(
            children: [
              _MiniStat(
                label: 'Capital',
                value: CurrencyFormatter.compact(summary.totalCapital),
              ),
              _MiniStat(
                label: 'Gain / Loss',
                value: CurrencyFormatter.compact(summary.totalGain),
                valueColor: summary.totalGain >= 0
                    ? AppColors.positive
                    : AppColors.negative,
              ),
              _MiniStat(
                label: 'Dividends',
                value: CurrencyFormatter.compact(summary.totalDividends),
                valueColor: AppColors.positive,
              ),
              _MiniStat(label: 'Holdings', value: '${summary.activeCount}'),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const _MiniStat({required this.label, required this.value, this.valueColor});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppTextStyles.labelXSmall),
          const SizedBox(height: 2),
          Text(
            value,
            style: AppTextStyles.labelMedium.copyWith(
              color: valueColor ?? AppColors.lightTextPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Pie chart section ─────────────────────────────────────────────────────────

class _PieChartSection extends StatelessWidget {
  final PortfolioSummary summary;
  const _PieChartSection({required this.summary});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Allocation', style: AppTextStyles.headlineSmall),
          const SizedBox(height: 12),
          PortfolioPieChart(valueByType: summary.valueByType),
          const SizedBox(height: 8),
          // Legend
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: summary.valueByType.entries.where((e) => e.value > 0).map(
              (e) {
                final pct = summary.totalCurrentValue > 0
                    ? (e.value / summary.totalCurrentValue * 100)
                    : 0.0;
                return _LegendItem(assetType: e.key, pct: pct);
              },
            ).toList(),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  final AssetType assetType;
  final double pct;

  const _LegendItem({required this.assetType, required this.pct});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: _colorForType(assetType),
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 4),
        Text(
          '${assetType.icon} ${pct.toStringAsFixed(1)}%',
          style: AppTextStyles.labelSmall,
        ),
      ],
    );
  }

  Color _colorForType(AssetType type) {
    switch (type.category) {
      case 'Government':
        return const Color(0xFF1D9E75);
      case 'Equity':
        return AppColors.investmentsColor;
      case 'Fund':
        return const Color(0xFF3B82F6);
      case 'Banking':
        return const Color(0xFF8B5CF6);
      case 'Property':
        return const Color(0xFFE05252);
      case 'Alternative':
        return const Color(0xFF22C55E);
      default:
        return AppColors.lightBorder;
    }
  }
}

// ── Investment list ───────────────────────────────────────────────────────────

class _InvestmentList extends ConsumerWidget {
  final List<InvestmentModel> investments;
  const _InvestmentList({required this.investments});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (investments.isEmpty) {
      return const SliverToBoxAdapter(
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(32),
            child: Text('No investments in this category'),
          ),
        ),
      );
    }

    return SliverList(
      delegate: SliverChildBuilderDelegate(
        (_, i) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: AssetCard(
            investment: investments[i],
            onTap: () => context.push('/investments/${investments[i].id}'),
            onUpdatePrice: investments[i].assetType.hasUnits
                ? () => _showPriceUpdateSheet(context, ref, investments[i])
                : null,
            onUpdateValue: investments[i].assetType.group == AssetGroup.illiquid
                ? () => _showValueUpdateSheet(context, ref, investments[i])
                : null,
          ),
        ),
        childCount: investments.length,
      ),
    );
  }

  void _showPriceUpdateSheet(
    BuildContext context,
    WidgetRef ref,
    InvestmentModel inv,
  ) {
    final controller = TextEditingController(
      text: inv.currentPricePerUnit.toStringAsFixed(0),
    );

    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.lightSurface,
      isScrollControlled: true,
      builder: (_) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Update price — ${inv.name}',
              style: AppTextStyles.headlineSmall,
            ),
            const SizedBox(height: 4),
            Text(
              'Current: UGX ${inv.currentPricePerUnit.toStringAsFixed(0)}/unit',
              style: AppTextStyles.bodySmall,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'New price per unit (UGX)',
                prefixText: 'UGX ',
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () async {
                  final price = double.tryParse(controller.text);
                  if (price == null || price <= 0) return;
                  await ref
                      .read(investmentRepositoryProvider)
                      .updateUnitPrice(inv.id, price);
                  if (context.mounted) Navigator.pop(context);
                },
                child: const Text('Update Price'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showValueUpdateSheet(
    BuildContext context,
    WidgetRef ref,
    InvestmentModel inv,
  ) {
    final valueController = TextEditingController(
      text: inv.currentValue.toStringAsFixed(0),
    );
    final noteController = TextEditingController();

    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.lightSurface,
      isScrollControlled: true,
      builder: (_) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Update valuation — ${inv.name}',
              style: AppTextStyles.headlineSmall,
            ),
            const SizedBox(height: 4),
            Text(
              'Last: ${CurrencyFormatter.format(inv.currentValue, currency: inv.currency)}',
              style: AppTextStyles.bodySmall,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: valueController,
              keyboardType: TextInputType.number,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Current estimated value (${inv.currency})',
                prefixText: '${inv.currency} ',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: noteController,
              decoration: const InputDecoration(
                labelText: 'Note (e.g. "Valuation after harvest")',
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () async {
                  final value = double.tryParse(valueController.text);
                  if (value == null || value <= 0) return;
                  await ref
                      .read(investmentRepositoryProvider)
                      .updateIlliquidValue(inv.id, value, noteController.text);
                  if (context.mounted) Navigator.pop(context);
                },
                child: const Text('Update Valuation'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Maturing soon banner ──────────────────────────────────────────────────────

class _MaturingBanner extends StatelessWidget {
  final List<InvestmentModel> investments;
  const _MaturingBanner({required this.investments});

  @override
  Widget build(BuildContext context) {
    final first = investments.first;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.warning.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.warning.withOpacity(0.4)),
      ),
      child: Row(
        children: [
          const Text('🏛️', style: TextStyle(fontSize: 22)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  investments.length == 1
                      ? '${first.name} matures in ${first.daysUntilMaturity} days'
                      : '${investments.length} investments maturing within 30 days',
                  style: AppTextStyles.labelMedium.copyWith(
                    color: AppColors.warning,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Tap to review and plan your rollover strategy.',
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.lightTextSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Empty state ───────────────────────────────────────────────────────────────

class _EmptyInvestments extends StatelessWidget {
  final VoidCallback onSeedData;
  final VoidCallback onAddManually;

  const _EmptyInvestments({
    required this.onSeedData,
    required this.onAddManually,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('📈', style: TextStyle(fontSize: 48)),
            const SizedBox(height: 16),
            Text('No investments yet', style: AppTextStyles.headlineMedium),
            const SizedBox(height: 8),
            Text(
              'Track your T-Bills, shares, real estate, and more.',
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.lightTextSecondary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: onAddManually,
                child: const Text('Add Investments'),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: onSeedData,
                child: const Text('Load sample Ugandan data'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
