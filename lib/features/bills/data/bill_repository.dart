import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import 'package:opendur/core/services/firebase_service.dart';
import 'package:opendur/core/services/notification_service.dart';
import 'package:opendur/features/bills/domain/bill_model.dart';

class BillRepository {
  final FirebaseService _firebase;
  final _uuid = const Uuid();

  BillRepository({FirebaseService? firebase})
    : _firebase = firebase ?? FirebaseService.instance;

  String get _uid => _firebase.uid ?? '';

  // ── Streams ──────────────────────────────────────────────────────────────

  Stream<List<BillModel>> watchAll() {
    // No orderBy — compound queries trigger a Firestore Windows threading bug
    // where the C++ SDK delivers callbacks on a non-platform thread, crashing
    // the app. Sort in Dart instead.
    return _firebase.bills(_uid).snapshots().map((snap) {
      final items = snap.docs
          .map((d) => BillModel.fromJson({...d.data(), 'id': d.id}))
          .toList();
      items.sort((a, b) => a.nextDueDate.compareTo(b.nextDueDate));
      return items;
    });
  }

  Stream<List<BillModel>> watchUpcoming({int days = 30}) {
    // No where/orderBy — same Windows threading issue. Filter and sort in
    // Dart instead.
    final cutoff = DateTime.now().add(Duration(days: days));
    return _firebase.bills(_uid).snapshots().map((snap) {
      final items = snap.docs
          .map((d) => BillModel.fromJson({...d.data(), 'id': d.id}))
          .where((b) => !b.isPaid && !b.nextDueDate.isAfter(cutoff))
          .toList();
      items.sort((a, b) => a.nextDueDate.compareTo(b.nextDueDate));
      return items;
    });
  }

  // ── CRUD ─────────────────────────────────────────────────────────────────

  Future<String> add(BillModel bill) async {
    final id = _uuid.v4();
    final newBill = bill.copyWith(id: id);
    await _firebase.bills(_uid).doc(id).set({
      ...newBill.toJson(),
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    // Schedule local notification for this bill's due date
    await _scheduleNotification(newBill);
    return id;
  }

  Future<void> update(BillModel bill) async {
    await _firebase.bills(_uid).doc(bill.id).update({
      ...bill.toJson(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    // Reschedule notification with updated due date
    await NotificationService.instance.cancelBillNotification(bill.id);
    await _scheduleNotification(bill);
  }

  Future<void> delete(String billId) async {
    await _firebase.bills(_uid).doc(billId).delete();
    await NotificationService.instance.cancelBillNotification(billId);
  }

  // ── Pay / Unpay ──────────────────────────────────────────────────────────

  /// Marks a bill as paid and — for recurring bills — automatically advances
  /// the due date to the next cycle. No manual work needed.
  Future<void> markPaid(String billId) async {
    final doc = await _firebase.bills(_uid).doc(billId).get();
    if (!doc.exists) return;

    final bill = BillModel.fromJson({...doc.data()!, 'id': doc.id});

    if (bill.frequency == BillFrequency.once) {
      // One-time bill — just mark paid, no next cycle
      await _firebase.bills(_uid).doc(billId).update({
        'isPaid': true,
        'paidAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } else {
      // Recurring bill — mark paid AND auto-advance to next due date
      final nextDue = _nextDueDate(bill.nextDueDate, bill.frequency);
      await _firebase.bills(_uid).doc(billId).update({
        'isPaid': true,
        'paidAt': FieldValue.serverTimestamp(),
        'nextDueDate': Timestamp.fromDate(nextDue),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      // Schedule notification for the NEXT cycle already
      final updatedBill = bill.copyWith(isPaid: false, nextDueDate: nextDue);
      await NotificationService.instance.cancelBillNotification(billId);
      await _scheduleNotification(updatedBill);
    }
  }

  /// Unmarks a bill as paid (e.g. undo accidental payment)
  Future<void> markUnpaid(String billId) async {
    await _firebase.bills(_uid).doc(billId).update({
      'isPaid': false,
      'paidAt': null,
      'allocatedAmount': 0.0,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Adds [amount] toward a bill's allocated total.
  /// For autoPay bills: auto-pays and resets allocatedAmount when fully funded.
  Future<void> allocateToBill(String billId, double amount) async {
    final ref = _firebase.bills(_uid).doc(billId);
    final doc = await ref.get();
    if (!doc.exists) return;

    final bill = BillModel.fromJson({...doc.data()!, 'id': doc.id});
    final newAllocated = bill.allocatedAmount + amount;

    await ref.update({
      'allocatedAmount': newAllocated,
      'updatedAt': FieldValue.serverTimestamp(),
    });

    if (newAllocated >= bill.amount && bill.autoPay && !bill.isPaid) {
      await markPaid(billId);
      await ref.update({'allocatedAmount': 0.0});
    }
  }

  /// Called by the allocation engine after splitting income.
  /// Marks all bills in [billIds] as paid automatically.
  Future<void> autoPayBills(List<String> billIds) async {
    final batch = FirebaseFirestore.instance.batch();
    for (final id in billIds) {
      final ref = _firebase.bills(_uid).doc(id);
      final doc = await ref.get();
      if (!doc.exists) continue;

      final bill = BillModel.fromJson({...doc.data()!, 'id': doc.id});

      if (bill.frequency == BillFrequency.once) {
        batch.update(ref, {
          'isPaid': true,
          'paidAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      } else {
        final nextDue = _nextDueDate(bill.nextDueDate, bill.frequency);
        batch.update(ref, {
          'isPaid': true,
          'paidAt': FieldValue.serverTimestamp(),
          'nextDueDate': Timestamp.fromDate(nextDue),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
    }
    await batch.commit();
  }

  // ── Underfunded check ─────────────────────────────────────────────────────

  /// Returns bills that are due within [days] days and unpaid.
  /// Used by the allocation engine and notification service to raise alerts.
  Future<List<BillModel>> getUnderfundedBills({
    required double availableBalance,
    int days = 7,
  }) async {
    final cutoff = DateTime.now().add(Duration(days: days));
    final snap = await _firebase
        .bills(_uid)
        .where('nextDueDate', isLessThanOrEqualTo: Timestamp.fromDate(cutoff))
        .where('isPaid', isEqualTo: false)
        .orderBy('nextDueDate')
        .get();

    final bills = snap.docs
        .map((d) => BillModel.fromJson({...d.data(), 'id': d.id}))
        .toList();

    // Simulate funding in order — find which ones can't be covered
    double remaining = availableBalance;
    final underfunded = <BillModel>[];

    for (final bill in bills) {
      if (remaining >= bill.amount) {
        remaining -= bill.amount;
      } else {
        underfunded.add(bill);
      }
    }
    return underfunded;
  }

  /// Sends an immediate push alert for bills that can't be covered.
  Future<void> alertUnderfundedBills(List<BillModel> underfunded) async {
    for (final bill in underfunded) {
      await NotificationService.instance.showUnderfundedAlert(
        billName: bill.name,
        amount: bill.amount,
        dueDate: bill.nextDueDate,
        daysUntilDue: bill.daysUntilDue,
      );
    }
  }

  // ── Reset support ────────────────────────────────────────────────────────

  /// Returns all bills currently marked as paid (used by BillResetService).
  Future<List<BillModel>> getPaidBills() async {
    if (_uid.isEmpty) return [];
    final snap = await _firebase
        .bills(_uid)
        .where('isPaid', isEqualTo: true)
        .get();
    return snap.docs
        .map((d) => BillModel.fromJson({...d.data(), 'id': d.id}))
        .toList();
  }

  /// Resets a bill back to unpaid with zero allocation (auto-reset cycle).
  Future<void> resetBill(String billId) async {
    debugPrint('🔔 [BillReset] Resetting bill $billId');
    await _firebase.bills(_uid).doc(billId).update({
      'isPaid': false,
      'allocatedAmount': 0.0,
      'paidAt': null,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  // ── Vault balance ─────────────────────────────────────────────────────────

  /// Returns the total amount of all unpaid bills — the "owed" figure
  /// shown in the Bills Vault header.
  Future<double> getTotalOwed() async {
    final snap = await _firebase
        .bills(_uid)
        .where('isPaid', isEqualTo: false)
        .get();
    double total = 0.0;
    for (final doc in snap.docs) {
      total += (doc.data()['amount'] as num).toDouble();
    }
    return total;
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  /// Computes the next due date based on billing frequency.
  DateTime _nextDueDate(DateTime current, BillFrequency frequency) {
    switch (frequency) {
      case BillFrequency.daily:
        return current.add(const Duration(days: 1));
      case BillFrequency.weekly:
        return current.add(const Duration(days: 7));
      case BillFrequency.biweekly:
        return current.add(const Duration(days: 14));
      case BillFrequency.monthly:
        // Preserve the day-of-month (e.g. always the 25th)
        final next = DateTime(current.year, current.month + 1, current.day);
        return next;
      case BillFrequency.quarterly:
        return DateTime(current.year, current.month + 3, current.day);
      case BillFrequency.annual:
        return DateTime(current.year + 1, current.month, current.day);
      case BillFrequency.once:
        return current; // no advance for one-time bills
    }
  }

  /// Schedules a local push notification N days before the bill is due.
  Future<void> _scheduleNotification(BillModel bill) async {
    if (bill.isPaid) return;
    final reminderDate = bill.nextDueDate.subtract(
      Duration(days: bill.reminderDaysBefore),
    );
    if (reminderDate.isAfter(DateTime.now())) {
      await NotificationService.instance.scheduleBillReminder(
        billId: bill.id,
        billName: bill.name,
        amount: bill.amount,
        dueDate: bill.nextDueDate,
        notifyAt: reminderDate,
      );
    }
  }
}
