// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'income_entry_model.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_$IncomeEntryModelImpl _$$IncomeEntryModelImplFromJson(
  Map<String, dynamic> json,
) => _$IncomeEntryModelImpl(
  id: json['id'] as String,
  amount: (json['amount'] as num).toDouble(),
  currency: json['currency'] as String? ?? 'UGX',
  source:
      $enumDecodeNullable(_$IncomeSourceEnumMap, json['source']) ??
      IncomeSource.other,
  description: json['description'] as String? ?? '',
  date: const TimestampConverter().fromJson(json['date']),
  allocationId: json['allocationId'] as String?,
  isAllocated: json['isAllocated'] as bool? ?? false,
  createdAt: const TimestampConverter().fromJson(json['createdAt']),
);

Map<String, dynamic> _$$IncomeEntryModelImplToJson(
  _$IncomeEntryModelImpl instance,
) => <String, dynamic>{
  'id': instance.id,
  'amount': instance.amount,
  'currency': instance.currency,
  'source': _$IncomeSourceEnumMap[instance.source]!,
  'description': instance.description,
  'date': const TimestampConverter().toJson(instance.date),
  'allocationId': instance.allocationId,
  'isAllocated': instance.isAllocated,
  'createdAt': const TimestampConverter().toJson(instance.createdAt),
};

const _$IncomeSourceEnumMap = {
  IncomeSource.salary: 'salary',
  IncomeSource.freelance: 'freelance',
  IncomeSource.trading: 'trading',
  IncomeSource.dividends: 'dividends',
  IncomeSource.rent: 'rent',
  IncomeSource.other: 'other',
};
