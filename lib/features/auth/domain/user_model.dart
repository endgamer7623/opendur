import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:opendur/core/utils/timestamp_converter.dart';

part 'user_model.freezed.dart';
part 'user_model.g.dart';

@freezed
class AllocationRules with _$AllocationRules {
  const factory AllocationRules({
    @Default(100.0) double billsMinimum,
    @Default(3) int savingsTargetMonths,
    @Default(20) int savingsPct,
    @Default(30) int investmentPct,
    @Default(true) bool autoAllocate,
    @Default(true) bool blockInvestmentsIfSavingsBelowTarget,
    @Default(30) int billsDueDaysWindow,

    /// Investment allocation weights (asset type name → percentage, must sum to 100)
    @Default({
      'TREASURY_BONDS': 20.0,
      'TREASURY_BILLS': 15.0,
      'FIXED_DEPOSIT': 10.0,
      'UNIT_TRUST': 10.0,
      'MTN_SHARES': 10.0,
      'AIRTEL_SHARES': 5.0,
      'REAL_ESTATE': 15.0,
      'AGRIBUSINESS': 10.0,
      'MONEY_MARKET_FUND': 5.0,
    })
    Map<String, double> investmentWeights,
  }) = _AllocationRules;

  factory AllocationRules.fromJson(Map<String, dynamic> json) =>
      _$AllocationRulesFromJson(json);
}

@freezed
class UserModel with _$UserModel {
  const factory UserModel({
    required String uid,
    required String displayName,
    required String email,
    String? photoUrl,
    @Default('UGX') String currency,
    @Default(AllocationRules()) AllocationRules allocationRules,
    @Default(0.0) double totalNetWorth,
    @TimestampConverter() required DateTime createdAt,
  }) = _UserModel;

  factory UserModel.fromJson(Map<String, dynamic> json) =>
      _$UserModelFromJson(json);
}

/// Mock user for UI development
UserModel get mockUser => UserModel(
      uid: 'test-uid',
      displayName: 'Alex Nakamura',
      email: 'alex@example.com',
      currency: 'UGX',
      totalNetWorth: 11360000,
      createdAt: DateTime.now().subtract(const Duration(days: 90)),
    );
