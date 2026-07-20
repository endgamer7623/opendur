import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/core/router/app_router.dart';
import 'package:opendur/core/utils/currency_formatter.dart';
import 'package:opendur/features/dashboard/presentation/dashboard_screen.dart'
    show showNavMenu;
import 'package:opendur/features/investments/domain/investment_model.dart';
import 'package:opendur/features/investments/presentation/investment_providers.dart';
import 'package:opendur/shared/widgets/empty_state.dart';
import 'package:opendur/shared/widgets/loading_shimmer.dart';
import 'package:opendur/core/services/proactive_service.dart';
import 'package:opendur/core/services/voice_service.dart';
import 'live_accounts_providers.dart';
import 'widgets/asset_card.dart';
import 'widgets/live_accounts_section.dart';
import 'widgets/portfolio_pie_chart.dart';
import 'widgets/roi_badge.dart';

// ── BNPL-style dark palette (shared look with the Home / Bills screens) ──────
const _bg = Color(0xFF0B0B0D);
const _surface = Color(0xFF161719);
const _cardBorder = Color(0x14FFFFFF);
const _accent = AppColors.investmentsColor; // gold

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
    final liveUgx = ref.watch(liveAccountsUgxProvider);

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        automaticallyImplyLeading: false,
        title: const Text(
          'Investment Wallet',
          style: TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.sync_rounded, color: Colors.white),
            tooltip: 'Sync USE prices',
            onPressed: () => _syncPrices(context, ref),
          ),
          IconButton(
            icon: const Icon(Icons.bar_chart_rounded, color: Colors.white),
            tooltip: 'Portfolio history',
            onPressed: () => context.push(AppRoutes.portfolioHistory),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 4, right: 12),
            child: _GridMenuButton(onTap: () => showNavMenu(context)),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(AppRoutes.addInvestment),
        backgroundColor: _accent,
        foregroundColor: Colors.white,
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
          // Only show the empty state when there's truly nothing to show —
          // no manually tracked investments AND no connected live accounts.
          if (investments.isEmpty && liveUgx <= 0) {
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
                child: _PortfolioOverviewCard(summary: summary, liveUgx: liveUgx),
              ),

              // ── Live broker accounts (Trading212 / Exness) ─────────────
              const SliverToBoxAdapter(child: LiveAccountsSection()),

              // ── Pie chart ─────────────────────────────────────────────
              if (summary.hasInvestments || liveUgx > 0)
                const SliverToBoxAdapter(child: _PieChartSection()),

              // ── Tab bar ───────────────────────────────────────────────
              SliverToBoxAdapter(
                child: TabBar(
                  controller: _tabController,
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  labelColor: _accent,
                  unselectedLabelColor: Colors.white54,
                  indicatorColor: _accent,
                  indicatorSize: TabBarIndicatorSize.label,
                  dividerColor: _cardBorder,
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
            style: const TextStyle(color: Colors.white),
          ),
          backgroundColor: const Color(0xFF1B1B1E),
        ),
      );
    }
  }

  Future<void> _seedData(BuildContext context, WidgetRef ref) async {
    await ref.read(investmentRepositoryProvider).seedSampleData();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Sample Ugandan investments loaded',
            style: TextStyle(color: Colors.white),
          ),
          backgroundColor: Color(0xFF1B1B1E),
        ),
      );
    }
  }
}

// ── Grid menu button (opens the slide-up nav popup, same as Home / Bills) ────

class _GridMenuButton extends StatelessWidget {
  final VoidCallback onTap;

  const _GridMenuButton({required this.onTap});

  Widget _tile() => Container(
    width: 7,
    height: 7,
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.85),
      borderRadius: BorderRadius.circular(2),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: const BoxDecoration(
          color: Color(0xFF1B1B1E),
          shape: BoxShape.circle,
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [_tile(), const SizedBox(width: 3), _tile()],
              ),
              const SizedBox(height: 3),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [_tile(), const SizedBox(width: 3), _tile()],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Portfolio overview card ───────────────────────────────────────────────────

class _PortfolioOverviewCard extends StatelessWidget {
  final PortfolioSummary summary;
  final double liveUgx;
  const _PortfolioOverviewCard({required this.summary, required this.liveUgx});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Total portfolio value',
            style: AppTextStyles.labelSmall.copyWith(color: Colors.white54),
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text(
                  CurrencyFormatter.format(
                    summary.totalCurrentValue + liveUgx,
                  ),
                  style: AppTextStyles.amountLarge.copyWith(color: _accent),
                ),
              ),
              RoiBadge(roiPct: summary.overallRoiPct, large: true),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: _cardBorder),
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
          Text(
            label,
            style: AppTextStyles.labelXSmall.copyWith(color: Colors.white38),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: AppTextStyles.labelMedium.copyWith(
              color: valueColor ?? Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Pie chart section ─────────────────────────────────────────────────────────

const _trading212SliceColor = Color(0xFF0F8A5F);
const _exnessSliceColor = Color(0xFFCE0000);

class _PieChartSection extends ConsumerWidget {
  const _PieChartSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(portfolioSummaryProvider);
    final trading212Ugx = ref.watch(trading212UgxProvider);
    final exnessUgx = ref.watch(exnessUgxProvider);

    final slices = <PortfolioSlice>[
      for (final e in summary.valueByType.entries)
        if (e.value > 0)
          PortfolioSlice(
            label: e.key.label,
            icon: e.key.icon,
            color: colorForAssetType(e.key),
            valueUgx: e.value,
          ),
      if (trading212Ugx != null && trading212Ugx > 0)
        PortfolioSlice(
          label: 'Trading212',
          icon: '📈',
          color: _trading212SliceColor,
          valueUgx: trading212Ugx,
        ),
      if (exnessUgx != null && exnessUgx > 0)
        PortfolioSlice(
          label: 'Exness',
          icon: '💹',
          color: _exnessSliceColor,
          valueUgx: exnessUgx,
        ),
    ];
    final total = slices.fold(0.0, (sum, s) => sum + s.valueUgx);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Allocation',
            style: AppTextStyles.headlineSmall.copyWith(color: Colors.white),
          ),
          const SizedBox(height: 12),
          PortfolioPieChart(slices: slices),
          const SizedBox(height: 8),
          // Legend
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              for (final s in slices)
                _LegendItem(
                  slice: s,
                  pct: total > 0 ? (s.valueUgx / total * 100) : 0.0,
                ),
            ],
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  final PortfolioSlice slice;
  final double pct;

  const _LegendItem({required this.slice, required this.pct});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: slice.color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          '${slice.icon} ${pct.toStringAsFixed(1)}%',
          style: AppTextStyles.labelSmall.copyWith(color: Colors.white70),
        ),
      ],
    );
  }
}

// ── Investment list ───────────────────────────────────────────────────────────

class _InvestmentList extends ConsumerWidget {
  final List<InvestmentModel> investments;
  const _InvestmentList({required this.investments});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (investments.isEmpty) {
      return SliverToBoxAdapter(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Text(
              'No investments in this category',
              style: AppTextStyles.bodyMedium.copyWith(color: Colors.white54),
            ),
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
      backgroundColor: const Color(0xFF1B1B1E),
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
              style: AppTextStyles.headlineSmall.copyWith(color: Colors.white),
            ),
            const SizedBox(height: 4),
            Text(
              'Current: UGX ${inv.currentPricePerUnit.toStringAsFixed(0)}/unit',
              style: AppTextStyles.bodySmall.copyWith(color: Colors.white54),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              autofocus: true,
              style: const TextStyle(color: Colors.white),
              decoration: _sheetInputDecoration(
                label: 'New price per unit (UGX)',
                prefixText: 'UGX ',
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _accent,
                  foregroundColor: Colors.white,
                ),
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
      backgroundColor: const Color(0xFF1B1B1E),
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
              style: AppTextStyles.headlineSmall.copyWith(color: Colors.white),
            ),
            const SizedBox(height: 4),
            Text(
              'Last: ${CurrencyFormatter.format(inv.currentValue, currency: inv.currency)}',
              style: AppTextStyles.bodySmall.copyWith(color: Colors.white54),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: valueController,
              keyboardType: TextInputType.number,
              autofocus: true,
              style: const TextStyle(color: Colors.white),
              decoration: _sheetInputDecoration(
                label: 'Current estimated value (${inv.currency})',
                prefixText: '${inv.currency} ',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: noteController,
              style: const TextStyle(color: Colors.white),
              decoration: _sheetInputDecoration(
                label: 'Note (e.g. "Valuation after harvest")',
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _accent,
                  foregroundColor: Colors.white,
                ),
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

// Dark input decoration for the update sheets.
InputDecoration _sheetInputDecoration({required String label, String? prefixText}) {
  return InputDecoration(
    labelText: label,
    prefixText: prefixText,
    labelStyle: const TextStyle(color: Colors.white54),
    prefixStyle: const TextStyle(color: Colors.white70),
    enabledBorder: const OutlineInputBorder(
      borderSide: BorderSide(color: Colors.white24),
    ),
    focusedBorder: const OutlineInputBorder(
      borderSide: BorderSide(color: _accent),
    ),
  );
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
        color: AppColors.warning.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.4)),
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
                    color: Colors.white54,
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
            Text(
              'No investments yet',
              style:
                  AppTextStyles.headlineMedium.copyWith(color: Colors.white),
            ),
            const SizedBox(height: 8),
            Text(
              'Track your T-Bills, shares, real estate, and more.',
              style: AppTextStyles.bodyMedium.copyWith(color: Colors.white54),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _accent,
                  foregroundColor: Colors.white,
                ),
                onPressed: onAddManually,
                child: const Text('Add Investments'),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: _accent,
                  side: const BorderSide(color: _accent),
                ),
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
