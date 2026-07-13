import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:opendur/core/utils/timestamp_converter.dart';
import 'package:opendur/features/bills/domain/verification_state.dart';

part 'bill_model.freezed.dart';
part 'bill_model.g.dart';

class _VerificationStateConverter
    implements JsonConverter<VerificationState, String?> {
  const _VerificationStateConverter();

  @override
  VerificationState fromJson(String? json) => VerificationState.fromJson(json);

  @override
  String toJson(VerificationState state) => state.toJson();
}

enum BillFrequency { daily, weekly, biweekly, monthly, quarterly, annual, once }

extension BillFrequencyX on BillFrequency {
  String get label => const {
    BillFrequency.daily: 'Daily',
    BillFrequency.weekly: 'Weekly',
    BillFrequency.biweekly: 'Biweekly',
    BillFrequency.monthly: 'Monthly',
    BillFrequency.quarterly: 'Quarterly',
    BillFrequency.annual: 'Annual',
    BillFrequency.once: 'One-time',
  }[this]!;
}

enum BillCategory { rent, utility, subscription, loan, insurance, other }

extension BillCategoryX on BillCategory {
  String get label => const {
    BillCategory.rent: 'Rent',
    BillCategory.utility: 'Utility',
    BillCategory.subscription: 'Subscription',
    BillCategory.loan: 'Loan',
    BillCategory.insurance: 'Insurance',
    BillCategory.other: 'Other',
  }[this]!;

  String get icon => const {
    BillCategory.rent: '🏠',
    BillCategory.utility: '⚡',
    BillCategory.subscription: '📺',
    BillCategory.loan: '🏦',
    BillCategory.insurance: '🛡️',
    BillCategory.other: '📋',
  }[this]!;
}

@freezed
class BillModel with _$BillModel {
  const BillModel._();

  const factory BillModel({
    required String id,
    required String name,
    required double amount,
    @Default('UGX') String currency,
    @Default(BillFrequency.monthly) BillFrequency frequency,
    @TimestampConverter() required DateTime nextDueDate,
    @Default(BillCategory.other) BillCategory category,
    @Default(false) bool isPaid,
    @Default(false) bool autoPay,
    @Default(0.0) double allocatedAmount,
    @Default(3) int reminderDaysBefore,
    @Default('') String notes,
    @TimestampConverter() required DateTime createdAt,
    @TimestampConverter() required DateTime updatedAt,
    // Verification layer
    @_VerificationStateConverter()
    @Default(VerificationState.attested)
    VerificationState verificationState,
    String? verifiedEvidenceId,
    @TimestampConverter() DateTime? verifiedAt,
    @Default([]) List<String> expectedCounterparties,
    String? paymentMethodHint,
  }) = _BillModel;

  factory BillModel.fromJson(Map<String, dynamic> json) =>
      _$BillModelFromJson(json);

  /// Days until due (negative = overdue).
  int get daysUntilDue => nextDueDate.difference(DateTime.now()).inDays;

  bool get isOverdue => !isPaid && nextDueDate.isBefore(DateTime.now());

  bool get isDueThisWeek => !isPaid && daysUntilDue >= 0 && daysUntilDue <= 7;

  double get allocationProgress =>
      amount > 0 ? (allocatedAmount / amount).clamp(0.0, 1.0) : 0.0;

  bool get isFullyFunded => !isPaid && allocatedAmount >= amount;
}

/// Mock data for UI development
List<BillModel> get mockBills => [
  BillModel(
    id: 'b1',
    name: 'Rent',
    amount: 700000,
    currency: 'UGX',
    frequency: BillFrequency.monthly,
    nextDueDate: DateTime.now().add(const Duration(days: 4)),
    category: BillCategory.rent,
    isPaid: true,
    createdAt: DateTime.now(),
    updatedAt: DateTime.now(),
  ),
  BillModel(
    id: 'b2',
    name: 'Internet',
    amount: 120000,
    currency: 'UGX',
    frequency: BillFrequency.monthly,
    nextDueDate: DateTime.now().add(const Duration(days: 4)),
    category: BillCategory.utility,
    isPaid: false,
    createdAt: DateTime.now(),
    updatedAt: DateTime.now(),
  ),
  BillModel(
    id: 'b3',
    name: 'Netflix',
    amount: 45000,
    currency: 'UGX',
    frequency: BillFrequency.monthly,
    nextDueDate: DateTime.now().add(const Duration(days: 12)),
    category: BillCategory.subscription,
    isPaid: false,
    createdAt: DateTime.now(),
    updatedAt: DateTime.now(),
  ),
  BillModel(
    id: 'b4',
    name: 'Car Loan',
    amount: 350000,
    currency: 'UGX',
    frequency: BillFrequency.monthly,
    nextDueDate: DateTime.now().subtract(const Duration(days: 2)),
    category: BillCategory.loan,
    isPaid: false,
    createdAt: DateTime.now(),
    updatedAt: DateTime.now(),
  ),
  BillModel(
    id: 'b5',
    name: 'Water Bill',
    amount: 35000,
    currency: 'UGX',
    frequency: BillFrequency.monthly,
    nextDueDate: DateTime.now().add(const Duration(days: 18)),
    category: BillCategory.utility,
    isPaid: false,
    createdAt: DateTime.now(),
    updatedAt: DateTime.now(),
  ),
];
