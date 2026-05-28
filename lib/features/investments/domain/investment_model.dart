import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:flutter/material.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/utils/timestamp_converter.dart';

part 'investment_model.freezed.dart';
part 'investment_model.g.dart';

// ── Asset type enum ─────────────────────────────────────────────────────────

enum AssetType {
  treasuryBonds,
  treasuryBills,
  fixedDeposit,
  unitTrust,
  mtnShares,
  airtelShares,
  realEstate,
  agribusiness,
  moneyMarketFund,
  forex,
}

enum AssetGroup { fixedReturn, unitBased, illiquid }

enum InterestRateType { annual, fixed, variable }

extension AssetTypeX on AssetType {
  String get label => const {
    AssetType.treasuryBonds: 'Treasury Bonds',
    AssetType.treasuryBills: 'Treasury Bills',
    AssetType.fixedDeposit: 'Fixed Deposit',
    AssetType.unitTrust: 'Unit Trust',
    AssetType.mtnShares: 'MTN Uganda Shares',
    AssetType.airtelShares: 'Airtel Shares Uganda',
    AssetType.realEstate: 'Real Estate',
    AssetType.agribusiness: 'Agribusiness',
    AssetType.moneyMarketFund: 'Money Market Fund',
    AssetType.forex: 'Forex Trading',
  }[this]!;

  String get icon => const {
    AssetType.treasuryBonds: '🏛️',
    AssetType.treasuryBills: '📄',
    AssetType.fixedDeposit: '🏦',
    AssetType.unitTrust: '📊',
    AssetType.mtnShares: '📱',
    AssetType.airtelShares: '📡',
    AssetType.realEstate: '🏘️',
    AssetType.agribusiness: '🌾',
    AssetType.moneyMarketFund: '💹',
    AssetType.forex: '💱',
  }[this]!;

  String get category => const {
    AssetType.treasuryBonds: 'Government',
    AssetType.treasuryBills: 'Government',
    AssetType.fixedDeposit: 'Banking',
    AssetType.unitTrust: 'Fund',
    AssetType.mtnShares: 'Equity',
    AssetType.airtelShares: 'Equity',
    AssetType.realEstate: 'Property',
    AssetType.agribusiness: 'Alternative',
    AssetType.moneyMarketFund: 'Fund',
    AssetType.forex: 'Trading',
  }[this]!;

  AssetGroup get group {
    switch (this) {
      case AssetType.treasuryBonds:
      case AssetType.treasuryBills:
      case AssetType.fixedDeposit:
        return AssetGroup.fixedReturn;
      case AssetType.mtnShares:
      case AssetType.airtelShares:
      case AssetType.unitTrust:
      case AssetType.moneyMarketFund:
        return AssetGroup.unitBased;
      case AssetType.realEstate:
      case AssetType.agribusiness:
      case AssetType.forex:
        return AssetGroup.illiquid;
    }
  }

  bool get hasMaturityDate => group == AssetGroup.fixedReturn;

  bool get hasUnits => group == AssetGroup.unitBased;

  bool get canAutoCalculate => group == AssetGroup.fixedReturn;

  bool get hasInterestRate => const {
    AssetType.treasuryBonds,
    AssetType.treasuryBills,
    AssetType.fixedDeposit,
    AssetType.unitTrust,
    AssetType.moneyMarketFund,
  }.contains(this);

  Color get categoryColor => {
    'Government': AppColors.catGovernment,
    'Banking': AppColors.catBanking,
    'Fund': AppColors.catFund,
    'Equity': AppColors.catEquity,
    'Property': AppColors.catProperty,
    'Alternative': AppColors.catAlternative,
    'Trading': AppColors.catAlternative,
  }[category]!;

  String get apiKey => name
      .replaceAllMapped(
        RegExp(r'(?<=[a-z])[A-Z]'),
        (m) => '_${m.group(0)!}',
      )
      .toUpperCase();

  static AssetType fromApiKey(String key) => AssetType.values.firstWhere(
        (e) => e.apiKey == key,
        orElse: () => AssetType.moneyMarketFund,
      );

  static AssetType fromString(String value) => AssetType.values.firstWhere(
        (e) => e.name == value || e.apiKey == value,
        orElse: () => AssetType.moneyMarketFund,
      );
}

extension InterestRateTypeX on InterestRateType {
  String get label => const {
    InterestRateType.annual: 'Annual',
    InterestRateType.fixed: 'Fixed',
    InterestRateType.variable: 'Variable',
  }[this]!;
}

// ── Investment model ─────────────────────────────────────────────────────────

@freezed
class InvestmentModel with _$InvestmentModel {
  const InvestmentModel._();

  const factory InvestmentModel({
    required String id,
    required AssetType assetType,
    required String name,
    required String institution,
    required double capitalInvested,
    required double currentValue,
    required String currency,
    @TimestampConverter() required DateTime purchaseDate,
    @Default(0.0) double interestRate,
    @Default('annual') String interestRateType,
    @NullableTimestampConverter() DateTime? maturityDate,
    @Default(0.0) double units,
    @Default(0.0) double pricePerUnit,
    @Default(0.0) double currentPricePerUnit,
    @Default(0.0) double dividendsReceived,
    @Default('') String notes,
    @Default(true) bool isActive,
    @Default(0.0) double targetAllocationPct,
    @NullableTimestampConverter() DateTime? createdAt,
    @NullableTimestampConverter() DateTime? updatedAt,
    @NullableTimestampConverter() DateTime? lastPriceUpdate,
    @Default(false) bool useLivePricing,
  }) = _InvestmentModel;

  // ── Computed values ─────────────────────────────────────────────────────

  /// Current value, calculated automatically for fixed-return assets.
  /// For unit-based assets, uses currentPricePerUnit * units.
  /// For illiquid assets, uses the manually set currentValue.
  double get computedCurrentValue {
    switch (assetType.group) {
      case AssetGroup.fixedReturn:
        return _calculateFixedReturnValue();
      case AssetGroup.unitBased:
        if (units > 0 && currentPricePerUnit > 0) {
          return units * currentPricePerUnit;
        }
        return currentValue;
      case AssetGroup.illiquid:
        return currentValue;
    }
  }

  /// Simple interest calculation for fixed-return assets.
  /// Formula: capital × (1 + rate/100 × days_elapsed/365)
  double _calculateFixedReturnValue() {
    if (interestRate <= 0) return capitalInvested;
    final now = DateTime.now();
    final end = maturityDate ?? now;
    final effectiveEnd = now.isBefore(end) ? now : end;
    final daysElapsed = effectiveEnd.difference(purchaseDate).inDays.toDouble();
    if (daysElapsed <= 0) return capitalInvested;
    return capitalInvested * (1 + (interestRate / 100) * (daysElapsed / 365));
  }

  /// ROI percentage including dividends
  double get roiPct {
    if (capitalInvested <= 0) return 0;
    final gain = computedCurrentValue - capitalInvested + dividendsReceived;
    return (gain / capitalInvested) * 100;
  }

  /// Annualised return %
  double get annualisedReturnPct {
    final days = DateTime.now().difference(purchaseDate).inDays;
    if (days <= 0 || capitalInvested <= 0) return 0;
    return roiPct * (365 / days);
  }

  /// Absolute gain/loss in currency
  double get absoluteGain =>
      computedCurrentValue - capitalInvested + dividendsReceived;

  /// Days until maturity (null if no maturity date)
  int? get daysUntilMaturity {
    if (maturityDate == null) return null;
    final diff = maturityDate!.difference(DateTime.now()).inDays;
    return diff < 0 ? 0 : diff;
  }

  bool get isMatured =>
      maturityDate != null && maturityDate!.isBefore(DateTime.now());

  bool get isMaturingSoon =>
      daysUntilMaturity != null && daysUntilMaturity! <= 30 && !isMatured;

  factory InvestmentModel.fromJson(Map<String, dynamic> json) =>
      _$InvestmentModelFromJson(json);
}

// ── Uganda sample data ──────────────────────────────────────────────────────
// Realistic Ugandan investment data for testing and onboarding

final ugandaSampleInvestments = [
  // T-Bill — 91 days at 14.5% (Bank of Uganda rate)
  InvestmentModel(
    id: 'sample_tbill_1',
    assetType: AssetType.treasuryBills,
    name: '91-Day T-Bill (BOU)',
    institution: 'Bank of Uganda',
    capitalInvested: 5000000,
    currentValue: 5000000,
    currency: 'UGX',
    purchaseDate: DateTime.now().subtract(const Duration(days: 45)),
    maturityDate: DateTime.now().add(const Duration(days: 46)),
    interestRate: 14.5,
    interestRateType: 'annual',
    targetAllocationPct: 15,
    isActive: true,
    notes: 'Rolled over from previous cycle',
  ),
  // T-Bond — 2-year at 16.5%
  InvestmentModel(
    id: 'sample_tbond_1',
    assetType: AssetType.treasuryBonds,
    name: '2-Year Treasury Bond',
    institution: 'Bank of Uganda',
    capitalInvested: 10000000,
    currentValue: 10000000,
    currency: 'UGX',
    purchaseDate: DateTime.now().subtract(const Duration(days: 120)),
    maturityDate: DateTime.now().add(const Duration(days: 610)),
    interestRate: 16.5,
    interestRateType: 'annual',
    targetAllocationPct: 20,
    isActive: true,
  ),
  // Fixed Deposit — Stanbic Bank 12% for 1 year
  InvestmentModel(
    id: 'sample_fd_1',
    assetType: AssetType.fixedDeposit,
    name: 'Stanbic Fixed Deposit',
    institution: 'Stanbic Bank Uganda',
    capitalInvested: 3000000,
    currentValue: 3000000,
    currency: 'UGX',
    purchaseDate: DateTime.now().subtract(const Duration(days: 90)),
    maturityDate: DateTime.now().add(const Duration(days: 275)),
    interestRate: 12.0,
    interestRateType: 'annual',
    targetAllocationPct: 10,
    isActive: true,
    notes: 'Auto-renew on maturity',
  ),
  // MTN Uganda shares — USE listed
  InvestmentModel(
    id: 'sample_mtn_1',
    assetType: AssetType.mtnShares,
    name: 'MTN Uganda Ltd',
    institution: 'Uganda Securities Exchange',
    capitalInvested: 2500000,
    currentValue: 2750000,
    currency: 'UGX',
    purchaseDate: DateTime.now().subtract(const Duration(days: 200)),
    units: 10000,
    pricePerUnit: 250, // buy price UGX 250/share
    currentPricePerUnit: 275, // current market price
    dividendsReceived: 120000,
    targetAllocationPct: 10,
    isActive: true,
    useLivePricing: true,
    notes: 'Dividend received Dec 2025',
  ),
  // Airtel Uganda shares
  InvestmentModel(
    id: 'sample_airtel_1',
    assetType: AssetType.airtelShares,
    name: 'Airtel Africa (Uganda)',
    institution: 'Uganda Securities Exchange',
    capitalInvested: 1200000,
    currentValue: 1080000,
    currency: 'UGX',
    purchaseDate: DateTime.now().subtract(const Duration(days: 150)),
    units: 10000,
    pricePerUnit: 120,
    currentPricePerUnit: 108,
    dividendsReceived: 0,
    targetAllocationPct: 5,
    isActive: true,
    useLivePricing: true,
  ),
  // Unit Trust — UAP Old Mutual
  InvestmentModel(
    id: 'sample_ut_1',
    assetType: AssetType.unitTrust,
    name: 'UAP Old Mutual Unit Trust',
    institution: 'UAP Old Mutual Uganda',
    capitalInvested: 2000000,
    currentValue: 2180000,
    currency: 'UGX',
    purchaseDate: DateTime.now().subtract(const Duration(days: 365)),
    units: 20000,
    pricePerUnit: 100,
    currentPricePerUnit: 109,
    dividendsReceived: 85000,
    targetAllocationPct: 10,
    isActive: true,
  ),
  // Money Market Fund — ICEA Lion
  InvestmentModel(
    id: 'sample_mmf_1',
    assetType: AssetType.moneyMarketFund,
    name: 'ICEA Lion Money Market',
    institution: 'ICEA Lion Asset Management',
    capitalInvested: 1500000,
    currentValue: 1612500,
    currency: 'UGX',
    purchaseDate: DateTime.now().subtract(const Duration(days: 180)),
    interestRate: 14.0,
    interestRateType: 'variable',
    targetAllocationPct: 5,
    isActive: true,
    notes: 'Quarterly interest payout',
  ),
  // Real Estate — Land in Wakiso
  InvestmentModel(
    id: 'sample_re_1',
    assetType: AssetType.realEstate,
    name: 'Plot — Wakiso District',
    institution: 'Private',
    capitalInvested: 15000000,
    currentValue: 19000000,
    currency: 'UGX',
    purchaseDate: DateTime.now().subtract(const Duration(days: 730)),
    targetAllocationPct: 15,
    isActive: true,
    notes: 'Land title under transfer. Valuation updated Mar 2026.',
  ),
  // Agribusiness — Maize farming
  InvestmentModel(
    id: 'sample_agri_1',
    assetType: AssetType.agribusiness,
    name: 'Maize Farm — Lira',
    institution: 'Private',
    capitalInvested: 2500000,
    currentValue: 3100000,
    currency: 'UGX',
    purchaseDate: DateTime.now().subtract(const Duration(days: 270)),
    targetAllocationPct: 10,
    isActive: true,
    notes: 'Harvest cycle: April–July. Return estimated at 24% per season.',
  ),
];
