import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:opendur/features/bills/data/bill_repository.dart';
import 'package:opendur/features/bills/domain/bill_model.dart';
import 'package:opendur/shared/providers/user_provider.dart';

// ── Core repository provider ───────────────────────────────────────────────
final billRepositoryProvider = Provider<BillRepository>((ref) {
  return BillRepository();
});

// ── All bills stream ───────────────────────────────────────────────────────
final billsStreamProvider = StreamProvider<List<BillModel>>((ref) {
  final uid = ref.watch(authStateProvider).valueOrNull?.uid;
  if (uid == null) return Stream.value([]);
  return ref.watch(billRepositoryProvider).watchAll();
});

// ── Upcoming bills (due within 30 days, unpaid) ────────────────────────────
final upcomingBillsProvider = StreamProvider<List<BillModel>>((ref) {
  final uid = ref.watch(authStateProvider).valueOrNull?.uid;
  if (uid == null) return Stream.value([]);
  return ref.watch(billRepositoryProvider).watchUpcoming(days: 30);
});

// ── Bills vault summary ────────────────────────────────────────────────────
final billsVaultSummaryProvider = Provider<BillsVaultSummary>((ref) {
  final bills = ref.watch(billsStreamProvider).valueOrNull ?? [];
  return BillsVaultSummary.from(bills);
});

// ── Underfunded bills alert ────────────────────────────────────────────────
// Bills due within 7 days that are still unpaid
final criticalBillsProvider = Provider<List<BillModel>>((ref) {
  final bills = ref.watch(billsStreamProvider).valueOrNull ?? [];
  return bills
      .where((b) => !b.isPaid && b.daysUntilDue <= 7)
      .toList()
    ..sort((a, b) => a.nextDueDate.compareTo(b.nextDueDate));
});

// ── Overdue bills ──────────────────────────────────────────────────────────
final overdueBillsProvider = Provider<List<BillModel>>((ref) {
  final bills = ref.watch(billsStreamProvider).valueOrNull ?? [];
  return bills.where((b) => b.isOverdue).toList();
});

// ── Total amount due this month ────────────────────────────────────────────
final totalDueThisMonthProvider = Provider<double>((ref) {
  final bills = ref.watch(billsStreamProvider).valueOrNull ?? [];
  final now = DateTime.now();
  final endOfMonth = DateTime(now.year, now.month + 1, 0);
  return bills
      .where((b) =>
          !b.isPaid &&
          b.nextDueDate.isBefore(endOfMonth.add(const Duration(days: 1))))
      .fold(0.0, (sum, b) => sum + b.amount);
});

// ── Summary data class ─────────────────────────────────────────────────────
class BillsVaultSummary {
  final double totalOwed;
  final double totalPaid;
  final int paidCount;
  final int totalCount;
  final int overdueCount;
  final double overdueAmount;
  final List<BillModel> dueSoon; // due within 3 days

  const BillsVaultSummary({
    required this.totalOwed,
    required this.totalPaid,
    required this.paidCount,
    required this.totalCount,
    required this.overdueCount,
    required this.overdueAmount,
    required this.dueSoon,
  });

  factory BillsVaultSummary.from(List<BillModel> bills) {
    final unpaid = bills.where((b) => !b.isPaid);
    final paid = bills.where((b) => b.isPaid);
    final overdue = bills.where((b) => b.isOverdue);
    final dueSoon = bills
        .where((b) => !b.isPaid && !b.isOverdue && b.daysUntilDue <= 3)
        .toList()
      ..sort((a, b) => a.nextDueDate.compareTo(b.nextDueDate));

    return BillsVaultSummary(
      totalOwed: unpaid.fold(0.0, (s, b) => s + b.amount),
      totalPaid: paid.fold(0.0, (s, b) => s + b.amount),
      paidCount: paid.length,
      totalCount: bills.length,
      overdueCount: overdue.length,
      overdueAmount: overdue.fold(0.0, (s, b) => s + b.amount),
      dueSoon: dueSoon,
    );
  }

  double get fundedPercentage =>
      totalCount == 0 ? 0 : (paidCount / totalCount) * 100;

  bool get hasOverdue => overdueCount > 0;
  bool get hasCritical => dueSoon.isNotEmpty;
}
