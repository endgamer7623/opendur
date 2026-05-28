import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:opendur/core/utils/timestamp_converter.dart';

part 'savings_goal_model.freezed.dart';
part 'savings_goal_model.g.dart';

@freezed
class SavingsGoalModel with _$SavingsGoalModel {
  const SavingsGoalModel._();

  const factory SavingsGoalModel({
    required String id,
    required String name,
    required double targetAmount,
    @Default(0.0) double currentAmount,
    @Default('UGX') String currency,
    @NullableTimestampConverter() DateTime? deadline,
    @Default(1) int priority,
    @Default('🎯') String emoji,
    @Default(false) bool isCompleted,
    @TimestampConverter() required DateTime createdAt,
  }) = _SavingsGoalModel;

  factory SavingsGoalModel.fromJson(Map<String, dynamic> json) =>
      _$SavingsGoalModelFromJson(json);

  double get progressPct =>
      targetAmount > 0 ? (currentAmount / targetAmount).clamp(0.0, 1.0) : 0.0;

  double get remaining => (targetAmount - currentAmount).clamp(0.0, double.infinity);

  bool get isOnTrack {
    if (deadline == null) return true;
    final daysLeft = deadline!.difference(DateTime.now()).inDays;
    if (daysLeft <= 0) return currentAmount >= targetAmount;
    return progressPct > 0.5;
  }
}

/// Mock data for UI development
List<SavingsGoalModel> get mockSavingsGoals => [
      SavingsGoalModel(
        id: 'g1',
        name: 'Emergency Fund',
        targetAmount: 4500000,
        currentAmount: 1800000,
        currency: 'UGX',
        priority: 1,
        emoji: '🛡️',
        createdAt: DateTime.now().subtract(const Duration(days: 60)),
      ),
      SavingsGoalModel(
        id: 'g2',
        name: 'New Laptop',
        targetAmount: 2500000,
        currentAmount: 750000,
        currency: 'UGX',
        deadline: DateTime.now().add(const Duration(days: 90)),
        priority: 2,
        emoji: '💻',
        createdAt: DateTime.now().subtract(const Duration(days: 30)),
      ),
      SavingsGoalModel(
        id: 'g3',
        name: 'Holiday Trip',
        targetAmount: 3000000,
        currentAmount: 3000000,
        currency: 'UGX',
        deadline: DateTime.now().add(const Duration(days: 14)),
        priority: 3,
        emoji: '✈️',
        isCompleted: true,
        createdAt: DateTime.now().subtract(const Duration(days: 120)),
      ),
    ];
