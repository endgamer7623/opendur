import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:opendur/core/utils/timestamp_converter.dart';

part 'income_entry_model.freezed.dart';
part 'income_entry_model.g.dart';

enum IncomeSource { salary, freelance, trading, dividends, rent, other }

extension IncomeSourceX on IncomeSource {
  String get label => const {
        IncomeSource.salary: 'Salary',
        IncomeSource.freelance: 'Freelance',
        IncomeSource.trading: 'Trading',
        IncomeSource.dividends: 'Dividends',
        IncomeSource.rent: 'Rent',
        IncomeSource.other: 'Other',
      }[this]!;

  String get icon => const {
        IncomeSource.salary: '💼',
        IncomeSource.freelance: '💻',
        IncomeSource.trading: '📈',
        IncomeSource.dividends: '💰',
        IncomeSource.rent: '🏠',
        IncomeSource.other: '💵',
      }[this]!;
}

@freezed
class IncomeEntryModel with _$IncomeEntryModel {
  const factory IncomeEntryModel({
    required String id,
    required double amount,
    @Default('UGX') String currency,
    @Default(IncomeSource.other) IncomeSource source,
    @Default('') String description,
    @TimestampConverter() required DateTime date,
    String? allocationId,
    @Default(false) bool isAllocated,
    @TimestampConverter() required DateTime createdAt,
  }) = _IncomeEntryModel;

  factory IncomeEntryModel.fromJson(Map<String, dynamic> json) =>
      _$IncomeEntryModelFromJson(json);
}

/// Mock data for UI development
List<IncomeEntryModel> get mockIncomeEntries => [
      IncomeEntryModel(
        id: 'i1',
        amount: 2000000,
        currency: 'UGX',
        source: IncomeSource.salary,
        description: 'Monthly salary',
        date: DateTime.now().subtract(const Duration(days: 3)),
        isAllocated: true,
        allocationId: 'a1',
        createdAt: DateTime.now().subtract(const Duration(days: 3)),
      ),
      IncomeEntryModel(
        id: 'i2',
        amount: 500000,
        currency: 'UGX',
        source: IncomeSource.freelance,
        description: 'Web design project',
        date: DateTime.now().subtract(const Duration(days: 15)),
        isAllocated: true,
        allocationId: 'a2',
        createdAt: DateTime.now().subtract(const Duration(days: 15)),
      ),
    ];
