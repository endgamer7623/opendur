import 'package:flutter_riverpod/flutter_riverpod.dart';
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

  // No where/orderBy — compound queries trigger a Firestore Windows
  // threading bug where the C++ SDK delivers callbacks on a non-platform
  // thread, crashing the app. Sort in Dart instead.
  //
  // No date-window filter here (unlike some other bill views) — this feeds
  // the "fraction paid" progress bar, which needs every bill (including
  // ones paid or overdue well in the past) to be counted, matching what
  // the main Bills screen shows.
  return FirebaseService.instance.bills(uid).snapshots().map((snap) {
    final items = snap.docs
        .map((d) => BillModel.fromJson({...d.data(), 'id': d.id}))
        .toList();
    items.sort((a, b) => a.nextDueDate.compareTo(b.nextDueDate));
    return items;
  });
});

// ── Savings goals ─────────────────────────────────────────────────────────────
final dashboardSavingsProvider =
    StreamProvider<List<SavingsGoalModel>>((ref) {
  final authState = ref.watch(authStateProvider);
  final uid = authState.valueOrNull?.uid;
  if (uid == null) return Stream.value(mockSavingsGoals);

  // No orderBy — compound queries trigger a Firestore Windows threading bug
  // where the C++ SDK delivers callbacks on a non-platform thread, crashing
  // the app. Sort in Dart instead.
  return FirebaseService.instance.savingsGoals(uid).snapshots().map((snap) {
    final items = snap.docs
        .map((d) => SavingsGoalModel.fromJson({...d.data(), 'id': d.id}))
        .toList();
    items.sort((a, b) => a.priority.compareTo(b.priority));
    return items;
  });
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

  // No orderBy/limit — compound queries trigger a Firestore Windows
  // threading bug where the C++ SDK delivers callbacks on a non-platform
  // thread, crashing the app. Sort and cap in Dart instead.
  return FirebaseService.instance.income(uid).snapshots().map((snap) {
    final items = snap.docs
        .map((d) => IncomeEntryModel.fromJson({...d.data(), 'id': d.id}))
        .toList();
    items.sort((a, b) => b.date.compareTo(a.date));
    return items.take(1).toList();
  });
});
