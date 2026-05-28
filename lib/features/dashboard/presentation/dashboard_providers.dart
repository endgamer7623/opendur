import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:opendur/core/services/firebase_service.dart';
import 'package:opendur/features/bills/domain/bill_model.dart';
import 'package:opendur/features/income/domain/income_entry_model.dart';
import 'package:opendur/features/investments/domain/investment_model.dart';
import 'package:opendur/features/savings/domain/savings_goal_model.dart';
import 'package:opendur/shared/providers/user_provider.dart';

// ── Bills ─────────────────────────────────────────────────────────────────────
final dashboardBillsProvider =
    StreamProvider<List<BillModel>>((ref) {
  final authState = ref.watch(authStateProvider);
  final uid = authState.valueOrNull?.uid;
  if (uid == null) return Stream.value(mockBills);

  return FirebaseService.instance
      .bills(uid)
      .where('nextDueDate',
          isGreaterThanOrEqualTo: Timestamp.fromDate(
              DateTime.now().subtract(const Duration(days: 1))))
      .orderBy('nextDueDate')
      .snapshots()
      .map((snap) => snap.docs
          .map((d) => BillModel.fromJson({...d.data(), 'id': d.id}))
          .toList());
});

// ── Savings goals ─────────────────────────────────────────────────────────────
final dashboardSavingsProvider =
    StreamProvider<List<SavingsGoalModel>>((ref) {
  final authState = ref.watch(authStateProvider);
  final uid = authState.valueOrNull?.uid;
  if (uid == null) return Stream.value(mockSavingsGoals);

  return FirebaseService.instance
      .savingsGoals(uid)
      .orderBy('priority')
      .snapshots()
      .map((snap) => snap.docs
          .map((d) => SavingsGoalModel.fromJson({...d.data(), 'id': d.id}))
          .toList());
});

// ── Investments ───────────────────────────────────────────────────────────────
final dashboardInvestmentsProvider =
    StreamProvider<List<InvestmentModel>>((ref) {
  final authState = ref.watch(authStateProvider);
  final uid = authState.valueOrNull?.uid;
  if (uid == null) return Stream.value(ugandaSampleInvestments);

  return FirebaseService.instance
      .investments(uid)
      .where('isActive', isEqualTo: true)
      .snapshots()
      .map((snap) => snap.docs
          .map((d) => InvestmentModel.fromJson({...d.data(), 'id': d.id}))
          .toList());
});

// ── Last income ────────────────────────────────────────────────────────────────
final lastIncomeProvider =
    StreamProvider<List<IncomeEntryModel>?>((ref) {
  final authState = ref.watch(authStateProvider);
  final uid = authState.valueOrNull?.uid;
  if (uid == null) return Stream.value(mockIncomeEntries);

  return FirebaseService.instance
      .income(uid)
      .orderBy('date', descending: true)
      .limit(1)
      .snapshots()
      .map((snap) => snap.docs
          .map((d) => IncomeEntryModel.fromJson({...d.data(), 'id': d.id}))
          .toList());
});
