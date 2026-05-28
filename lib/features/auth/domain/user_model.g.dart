// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'user_model.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_$AllocationRulesImpl _$$AllocationRulesImplFromJson(
  Map<String, dynamic> json,
) => _$AllocationRulesImpl(
  billsMinimum: (json['billsMinimum'] as num?)?.toDouble() ?? 100.0,
  savingsTargetMonths: (json['savingsTargetMonths'] as num?)?.toInt() ?? 3,
  savingsPct: (json['savingsPct'] as num?)?.toInt() ?? 20,
  investmentPct: (json['investmentPct'] as num?)?.toInt() ?? 30,
  autoAllocate: json['autoAllocate'] as bool? ?? true,
  blockInvestmentsIfSavingsBelowTarget:
      json['blockInvestmentsIfSavingsBelowTarget'] as bool? ?? true,
  billsDueDaysWindow: (json['billsDueDaysWindow'] as num?)?.toInt() ?? 30,
  investmentWeights:
      (json['investmentWeights'] as Map<String, dynamic>?)?.map(
        (k, e) => MapEntry(k, (e as num).toDouble()),
      ) ??
      const {
        'TREASURY_BONDS': 20.0,
        'TREASURY_BILLS': 15.0,
        'FIXED_DEPOSIT': 10.0,
        'UNIT_TRUST': 10.0,
        'MTN_SHARES': 10.0,
        'AIRTEL_SHARES': 5.0,
        'REAL_ESTATE': 15.0,
        'AGRIBUSINESS': 10.0,
        'MONEY_MARKET_FUND': 5.0,
      },
);

Map<String, dynamic> _$$AllocationRulesImplToJson(
  _$AllocationRulesImpl instance,
) => <String, dynamic>{
  'billsMinimum': instance.billsMinimum,
  'savingsTargetMonths': instance.savingsTargetMonths,
  'savingsPct': instance.savingsPct,
  'investmentPct': instance.investmentPct,
  'autoAllocate': instance.autoAllocate,
  'blockInvestmentsIfSavingsBelowTarget':
      instance.blockInvestmentsIfSavingsBelowTarget,
  'billsDueDaysWindow': instance.billsDueDaysWindow,
  'investmentWeights': instance.investmentWeights,
};

_$UserModelImpl _$$UserModelImplFromJson(Map<String, dynamic> json) =>
    _$UserModelImpl(
      uid: json['uid'] as String,
      displayName: json['displayName'] as String,
      email: json['email'] as String,
      photoUrl: json['photoUrl'] as String?,
      currency: json['currency'] as String? ?? 'UGX',
      allocationRules: json['allocationRules'] == null
          ? const AllocationRules()
          : AllocationRules.fromJson(
              json['allocationRules'] as Map<String, dynamic>,
            ),
      totalNetWorth: (json['totalNetWorth'] as num?)?.toDouble() ?? 0.0,
      createdAt: const TimestampConverter().fromJson(json['createdAt']),
    );

Map<String, dynamic> _$$UserModelImplToJson(_$UserModelImpl instance) =>
    <String, dynamic>{
      'uid': instance.uid,
      'displayName': instance.displayName,
      'email': instance.email,
      'photoUrl': instance.photoUrl,
      'currency': instance.currency,
      'allocationRules': instance.allocationRules,
      'totalNetWorth': instance.totalNetWorth,
      'createdAt': const TimestampConverter().toJson(instance.createdAt),
    };
