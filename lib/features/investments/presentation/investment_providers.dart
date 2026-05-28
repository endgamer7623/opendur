import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:opendur/core/providers/exchange_rate_provider.dart';
import 'package:opendur/core/utils/currency_converter.dart';
import 'package:opendur/features/investments/data/investment_repository.dart';
import 'package:opendur/features/investments/domain/investment_model.dart';
import 'package:opendur/shared/providers/user_provider.dart';

// ── Repository ─────────────────────────────────────────────────────────────
final investmentRepositoryProvider = Provider<InvestmentRepository>((ref) {
  return InvestmentRepository();
});

// ── Active investments stream ───────────────────────────────────────────────
final investmentsStreamProvider = StreamProvider<List<InvestmentModel>>((ref) {
  final uid = ref.watch(authStateProvider).valueOrNull?.uid;
  if (uid == null) return Stream.value([]);
  return ref
      .watch(investmentRepositoryProvider)
      .watchAll()
      .map((all) => all.where((i) => i.isActive).toList());
});

// ── Closed investments stream ───────────────────────────────────────────────
final closedInvestmentsStreamProvider =
    StreamProvider<List<InvestmentModel>>((ref) {
  final uid = ref.watch(authStateProvider).valueOrNull?.uid;
  if (uid == null) return Stream.value([]);
  return ref.watch(investmentRepositoryProvider).watchInactive();
});

// ── Portfolio summary ───────────────────────────────────────────────────────
final portfolioSummaryProvider = Provider<PortfolioSummary>((ref) {
  final investments = ref.watch(investmentsStreamProvider).valueOrNull ?? [];
  final rates = ref.watch(exchangeRatesProvider).valueOrNull;
  return PortfolioSummary.from(investments, rates);
});

// ── Grouped by asset type ───────────────────────────────────────────────────
final investmentsByTypeProvider =
    Provider<Map<AssetType, List<InvestmentModel>>>((ref) {
      final investments =
          ref.watch(investmentsStreamProvider).valueOrNull ?? [];
      final map = <AssetType, List<InvestmentModel>>{};
      for (final inv in investments) {
        map.putIfAbsent(inv.assetType, () => []).add(inv);
      }
      return map;
    });

// ── Maturing within 30 days ─────────────────────────────────────────────────
final maturingSoonProvider = Provider<List<InvestmentModel>>((ref) {
  final investments = ref.watch(investmentsStreamProvider).valueOrNull ?? [];
  final now = DateTime.now();
  return investments
      .where(
        (inv) =>
            inv.maturityDate != null &&
            inv.isActive &&
            inv.maturityDate!.isAfter(now) &&
            inv.maturityDate!.difference(now).inDays <= 30,
      )
      .toList()
    ..sort((a, b) => a.maturityDate!.compareTo(b.maturityDate!));
});

// ── Single investment by id ─────────────────────────────────────────────────
final investmentByIdProvider = Provider.family<InvestmentModel?, String>((
  ref,
  id,
) {
  final investments = ref.watch(investmentsStreamProvider).valueOrNull ?? [];
  try {
    return investments.firstWhere((inv) => inv.id == id);
  } catch (_) {
    return null;
  }
});

// ── Portfolio history (monthly snapshots) ───────────────────────────────────
final portfolioHistoryProvider = FutureProvider<List<PortfolioSnapshot>>((ref) {
  final uid = ref.watch(authStateProvider).valueOrNull?.uid;
  if (uid == null) return Future.value([]);
  return ref.watch(investmentRepositoryProvider).getPortfolioHistory();
});

// ────────────────────────────────────────────────────────────────────────────
// Data classes
// ────────────────────────────────────────────────────────────────────────────

class PortfolioSummary {
  final double totalCapital;
  final double totalCurrentValue;
  final double totalDividends;
  final double overallRoiPct;
  final double totalGain;
  final int activeCount;
  final Map<AssetType, double> valueByType;

  const PortfolioSummary({
    required this.totalCapital,
    required this.totalCurrentValue,
    required this.totalDividends,
    required this.overallRoiPct,
    required this.totalGain,
    required this.activeCount,
    required this.valueByType,
  });

  factory PortfolioSummary.from(
    List<InvestmentModel> investments, [
    Map<String, dynamic>? rates,
  ]) {
    final active = investments.where((i) => i.isActive).toList();
    double totalCapital = 0;
    double totalValue = 0;
    double totalDividends = 0;
    final valueByType = <AssetType, double>{};

    for (final inv in active) {
      final value = CurrencyConverter.toUgx(inv.computedCurrentValue, inv.currency, rates);
      final capital = CurrencyConverter.toUgx(inv.capitalInvested, inv.currency, rates);
      final dividends = CurrencyConverter.toUgx(inv.dividendsReceived, inv.currency, rates);
      totalCapital += capital;
      totalValue += value;
      totalDividends += dividends;
      valueByType[inv.assetType] = (valueByType[inv.assetType] ?? 0) + value;
    }

    final gain = totalValue - totalCapital;
    final roi = totalCapital > 0
        ? ((gain + totalDividends) / totalCapital) * 100
        : 0.0;

    return PortfolioSummary(
      totalCapital: totalCapital,
      totalCurrentValue: totalValue,
      totalDividends: totalDividends,
      overallRoiPct: roi,
      totalGain: gain,
      activeCount: active.length,
      valueByType: valueByType,
    );
  }

  bool get isPositive => overallRoiPct >= 0;
  bool get hasInvestments => activeCount > 0;
}

class AllocationDrift {
  final AssetType assetType;
  final double actualPct;
  final double targetPct;
  final double driftPct;

  const AllocationDrift({
    required this.assetType,
    required this.actualPct,
    required this.targetPct,
    required this.driftPct,
  });
}

