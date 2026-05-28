// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'bill_model.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_$BillModelImpl _$$BillModelImplFromJson(Map<String, dynamic> json) =>
    _$BillModelImpl(
      id: json['id'] as String,
      name: json['name'] as String,
      amount: (json['amount'] as num).toDouble(),
      currency: json['currency'] as String? ?? 'UGX',
      frequency:
          $enumDecodeNullable(_$BillFrequencyEnumMap, json['frequency']) ??
          BillFrequency.monthly,
      nextDueDate: const TimestampConverter().fromJson(json['nextDueDate']),
      category:
          $enumDecodeNullable(_$BillCategoryEnumMap, json['category']) ??
          BillCategory.other,
      isPaid: json['isPaid'] as bool? ?? false,
      autoPay: json['autoPay'] as bool? ?? false,
      allocatedAmount: (json['allocatedAmount'] as num?)?.toDouble() ?? 0.0,
      reminderDaysBefore: (json['reminderDaysBefore'] as num?)?.toInt() ?? 3,
      notes: json['notes'] as String? ?? '',
      createdAt: const TimestampConverter().fromJson(json['createdAt']),
      updatedAt: const TimestampConverter().fromJson(json['updatedAt']),
    );

Map<String, dynamic> _$$BillModelImplToJson(_$BillModelImpl instance) =>
    <String, dynamic>{
      'id': instance.id,
      'name': instance.name,
      'amount': instance.amount,
      'currency': instance.currency,
      'frequency': _$BillFrequencyEnumMap[instance.frequency]!,
      'nextDueDate': const TimestampConverter().toJson(instance.nextDueDate),
      'category': _$BillCategoryEnumMap[instance.category]!,
      'isPaid': instance.isPaid,
      'autoPay': instance.autoPay,
      'allocatedAmount': instance.allocatedAmount,
      'reminderDaysBefore': instance.reminderDaysBefore,
      'notes': instance.notes,
      'createdAt': const TimestampConverter().toJson(instance.createdAt),
      'updatedAt': const TimestampConverter().toJson(instance.updatedAt),
    };

const _$BillFrequencyEnumMap = {
  BillFrequency.daily: 'daily',
  BillFrequency.weekly: 'weekly',
  BillFrequency.biweekly: 'biweekly',
  BillFrequency.monthly: 'monthly',
  BillFrequency.quarterly: 'quarterly',
  BillFrequency.annual: 'annual',
  BillFrequency.once: 'once',
};

const _$BillCategoryEnumMap = {
  BillCategory.rent: 'rent',
  BillCategory.utility: 'utility',
  BillCategory.subscription: 'subscription',
  BillCategory.loan: 'loan',
  BillCategory.insurance: 'insurance',
  BillCategory.other: 'other',
};
