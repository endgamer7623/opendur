// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'savings_goal_model.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_$SavingsGoalModelImpl _$$SavingsGoalModelImplFromJson(
  Map<String, dynamic> json,
) => _$SavingsGoalModelImpl(
  id: json['id'] as String,
  name: json['name'] as String,
  targetAmount: (json['targetAmount'] as num).toDouble(),
  currentAmount: (json['currentAmount'] as num?)?.toDouble() ?? 0.0,
  currency: json['currency'] as String? ?? 'UGX',
  deadline: const NullableTimestampConverter().fromJson(json['deadline']),
  priority: (json['priority'] as num?)?.toInt() ?? 1,
  emoji: json['emoji'] as String? ?? '🎯',
  isCompleted: json['isCompleted'] as bool? ?? false,
  createdAt: const TimestampConverter().fromJson(json['createdAt']),
);

Map<String, dynamic> _$$SavingsGoalModelImplToJson(
  _$SavingsGoalModelImpl instance,
) => <String, dynamic>{
  'id': instance.id,
  'name': instance.name,
  'targetAmount': instance.targetAmount,
  'currentAmount': instance.currentAmount,
  'currency': instance.currency,
  'deadline': const NullableTimestampConverter().toJson(instance.deadline),
  'priority': instance.priority,
  'emoji': instance.emoji,
  'isCompleted': instance.isCompleted,
  'createdAt': const TimestampConverter().toJson(instance.createdAt),
};
