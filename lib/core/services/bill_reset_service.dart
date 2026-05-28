import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:opendur/features/bills/data/bill_repository.dart';
import 'package:opendur/features/bills/domain/bill_model.dart';

/// Auto-resets paid recurring bills on calendar-defined schedules.
///
/// Instead of global "last reset" timestamps (which fire on first run),
/// each bill is evaluated against its own [BillModel.updatedAt] field
/// (set when the bill is paid). A bill resets only when it was paid
/// BEFORE the most recent reset date for its frequency.
///
///  Frequency   │ Reset anchor
/// ─────────────┼────────────────────────────────────────────────────────
///  daily       │ 12 hours after the bill's own updatedAt
///  weekly      │ Every Wednesday (bills paid before last Wednesday reset)
///  biweekly    │ Every other Wednesday (14-day cycle from 2025-01-01)
///  monthly     │ The 15th of every month
///  quarterly   │ The 15th of March / June / September / December
///  annual      │ December 27th each year
///  once        │ Never auto-resets
class BillResetService {
  BillResetService._();
  static final instance = BillResetService._();

  // Reference Wednesday for biweekly cycle alignment (Jan 1 2025 = Wednesday)
  static final _biweeklyEpoch = DateTime(2025, 1, 1);

  Timer? _timer;

  // ── Public API ──────────────────────────────────────────────────────────────

  void start(BillRepository repo) {
    debugPrint('🔔 [BillReset] Service started');
    checkAndReset(repo);
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(hours: 1), (_) => checkAndReset(repo));
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    debugPrint('🔔 [BillReset] Service stopped');
  }

  Future<void> checkAndReset(BillRepository repo) async {
    final now = DateTime.now();
    final bills = await repo.getPaidBills();
    if (bills.isEmpty) return;

    debugPrint('🔔 [BillReset] Checking ${bills.length} paid bill(s)');

    final toReset = bills.where((b) => _shouldReset(b, now)).map((b) => b.id).toList();

    if (toReset.isEmpty) {
      debugPrint('🔔 [BillReset] Nothing to reset');
      return;
    }

    debugPrint('🔔 [BillReset] Resetting ${toReset.length} bill(s)');
    for (final id in toReset) {
      await repo.resetBill(id);
    }
  }

  // ── Per-bill reset logic ────────────────────────────────────────────────────

  bool _shouldReset(BillModel bill, DateTime now) {
    switch (bill.frequency) {
      case BillFrequency.daily:
        // Reset 12 hours after the bill was last paid (updatedAt = paid time)
        return now.difference(bill.updatedAt).inHours >= 12;

      case BillFrequency.weekly:
        // Reset if paid before the most recent Wednesday
        final lastWed = _latestWeekday(now, DateTime.wednesday);
        return bill.updatedAt.isBefore(lastWed);

      case BillFrequency.biweekly:
        // Reset if paid before the most recent biweekly Wednesday
        final lastBiweeklyWed = _latestBiweeklyWednesday(now);
        return bill.updatedAt.isBefore(lastBiweeklyWed);

      case BillFrequency.monthly:
        // Reset if paid before the 15th of the most recently completed cycle
        final target = _latestMonthlyDate(now);
        return bill.updatedAt.isBefore(target);

      case BillFrequency.quarterly:
        // Reset if paid before the 15th of the most recent quarter month
        final target = _latestQuarterlyDate(now);
        return target != null && bill.updatedAt.isBefore(target);

      case BillFrequency.annual:
        // Reset if paid before Dec 27 of the most recent annual cycle
        final target = _latestAnnualDate(now);
        return bill.updatedAt.isBefore(target);

      case BillFrequency.once:
        return false;
    }
  }

  // ── Reset-anchor date helpers ───────────────────────────────────────────────

  /// Most recent 15th that has arrived (today if day ≥ 15, else last month's 15th).
  DateTime _latestMonthlyDate(DateTime now) {
    return now.day >= 15
        ? DateTime(now.year, now.month, 15)
        : DateTime(now.year, now.month - 1, 15); // Dart normalises month 0 → Dec
  }

  /// Most recent occurrence of [weekday] (today included if it matches).
  DateTime _latestWeekday(DateTime now, int weekday) {
    final daysBack = (now.weekday - weekday + 7) % 7;
    final d = now.subtract(Duration(days: daysBack));
    return DateTime(d.year, d.month, d.day);
  }

  /// Most recent Wednesday that falls on the 14-day biweekly cycle.
  /// [_biweeklyEpoch] (Jan 1 2025) is a Wednesday and the cycle anchor.
  DateTime _latestBiweeklyWednesday(DateTime now) {
    final latestWed = _latestWeekday(now, DateTime.wednesday);
    final daysSinceEpoch = latestWed.difference(_biweeklyEpoch).inDays;
    if (daysSinceEpoch <= 0) return _biweeklyEpoch;
    // Both dates are Wednesdays so daysSinceEpoch is always a multiple of 7.
    // Multiples of 14 are biweekly reset Wednesdays; multiples of 7 (but not 14)
    // are the in-between Wednesdays — step back 7 days to the previous reset.
    return daysSinceEpoch % 14 == 0
        ? latestWed
        : latestWed.subtract(const Duration(days: 7));
  }

  /// Most recent 15th of a quarter month (Mar/Jun/Sep/Dec) that has arrived.
  DateTime? _latestQuarterlyDate(DateTime now) {
    const quarterMonths = [3, 6, 9, 12];
    for (int y = now.year; y >= now.year - 1; y--) {
      for (final m in quarterMonths.reversed) {
        final candidate = DateTime(y, m, 15);
        if (!candidate.isAfter(now)) return candidate;
      }
    }
    return null;
  }

  /// Dec 27 of the current year, or Dec 27 of last year if not yet reached.
  DateTime _latestAnnualDate(DateTime now) {
    final thisYear = DateTime(now.year, 12, 27);
    return now.isBefore(thisYear)
        ? DateTime(now.year - 1, 12, 27)
        : thisYear;
  }
}
