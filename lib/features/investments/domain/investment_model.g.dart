// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'investment_model.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_$InvestmentModelImpl _$$InvestmentModelImplFromJson(
  Map<String, dynamic> json,
) => _$InvestmentModelImpl(
  id: json['id'] as String,
  assetType: $enumDecode(_$AssetTypeEnumMap, json['assetType']),
  name: json['name'] as String,
  institution: json['institution'] as String,
  capitalInvested: (json['capitalInvested'] as num).toDouble(),
  currentValue: (json['currentValue'] as num).toDouble(),
  currency: json['currency'] as String,
  purchaseDate: const TimestampConverter().fromJson(json['purchaseDate']),
  interestRate: (json['interestRate'] as num?)?.toDouble() ?? 0.0,
  interestRateType: json['interestRateType'] as String? ?? 'annual',
  maturityDate: const NullableTimestampConverter().fromJson(
    json['maturityDate'],
  ),
  units: (json['units'] as num?)?.toDouble() ?? 0.0,
  pricePerUnit: (json['pricePerUnit'] as num?)?.toDouble() ?? 0.0,
  currentPricePerUnit: (json['currentPricePerUnit'] as num?)?.toDouble() ?? 0.0,
  dividendsReceived: (json['dividendsReceived'] as num?)?.toDouble() ?? 0.0,
  notes: json['notes'] as String? ?? '',
  isActive: json['isActive'] as bool? ?? true,
  targetAllocationPct: (json['targetAllocationPct'] as num?)?.toDouble() ?? 0.0,
  createdAt: const NullableTimestampConverter().fromJson(json['createdAt']),
  updatedAt: const NullableTimestampConverter().fromJson(json['updatedAt']),
  lastPriceUpdate: const NullableTimestampConverter().fromJson(
    json['lastPriceUpdate'],
  ),
  useLivePricing: json['useLivePricing'] as bool? ?? false,
);

Map<String, dynamic> _$$InvestmentModelImplToJson(
  _$InvestmentModelImpl instance,
) => <String, dynamic>{
  'id': instance.id,
  'assetType': _$AssetTypeEnumMap[instance.assetType]!,
  'name': instance.name,
  'institution': instance.institution,
  'capitalInvested': instance.capitalInvested,
  'currentValue': instance.currentValue,
  'currency': instance.currency,
  'purchaseDate': const TimestampConverter().toJson(instance.purchaseDate),
  'interestRate': instance.interestRate,
  'interestRateType': instance.interestRateType,
  'maturityDate': const NullableTimestampConverter().toJson(
    instance.maturityDate,
  ),
  'units': instance.units,
  'pricePerUnit': instance.pricePerUnit,
  'currentPricePerUnit': instance.currentPricePerUnit,
  'dividendsReceived': instance.dividendsReceived,
  'notes': instance.notes,
  'isActive': instance.isActive,
  'targetAllocationPct': instance.targetAllocationPct,
  'createdAt': const NullableTimestampConverter().toJson(instance.createdAt),
  'updatedAt': const NullableTimestampConverter().toJson(instance.updatedAt),
  'lastPriceUpdate': const NullableTimestampConverter().toJson(
    instance.lastPriceUpdate,
  ),
  'useLivePricing': instance.useLivePricing,
};

const _$AssetTypeEnumMap = {
  AssetType.treasuryBonds: 'treasuryBonds',
  AssetType.treasuryBills: 'treasuryBills',
  AssetType.fixedDeposit: 'fixedDeposit',
  AssetType.unitTrust: 'unitTrust',
  AssetType.mtnShares: 'mtnShares',
  AssetType.airtelShares: 'airtelShares',
  AssetType.realEstate: 'realEstate',
  AssetType.agribusiness: 'agribusiness',
  AssetType.moneyMarketFund: 'moneyMarketFund',
  AssetType.forex: 'forex',
};
