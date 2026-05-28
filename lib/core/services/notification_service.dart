import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:opendur/core/utils/currency_formatter.dart';

class NotificationService {
  NotificationService._();
  static final instance = NotificationService._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  // flutter_local_notifications v17 has no Windows implementation.
  bool _supported = defaultTargetPlatform != TargetPlatform.windows;

  // Notification channel IDs
  static const _billReminderChannel = 'bill_reminders';
  static const _underfundedChannel = 'underfunded_alerts';
  static const _allocationChannel = 'allocation_updates';
  static const _investmentChannel = 'investment_alerts';

  Future<void> init() async {
    if (_initialized) return;
    if (!_supported) {
      _initialized = true;
      return;
    }
    tz_data.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Africa/Kampala'));

    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    await _plugin.initialize(
      const InitializationSettings(android: androidSettings, iOS: iosSettings),
    );

    // Create Android notification channels
    await _createChannel(
      id: _billReminderChannel,
      name: 'Bill Reminders',
      description: 'Reminds you before bills are due',
      importance: Importance.high,
    );
    await _createChannel(
      id: _underfundedChannel,
      name: 'Underfunded Alerts',
      description: 'Alerts when a bill cannot be covered',
      importance: Importance.max,
    );
    await _createChannel(
      id: _allocationChannel,
      name: 'Income Allocation',
      description: 'Shows how income was split across your boxes',
      importance: Importance.defaultImportance,
    );
    await _createChannel(
      id: _investmentChannel,
      name: 'Investment Alerts',
      description: 'Maturity dates and ROI milestones',
      importance: Importance.high,
    );

    _initialized = true;
  }

  // ── Bill reminder (scheduled) ─────────────────────────────────────────────

  /// Schedules a local notification N days before a bill is due.
  Future<void> scheduleBillReminder({
    required String billId,
    required String billName,
    required double amount,
    required DateTime dueDate,
    required DateTime notifyAt,
  }) async {
    if (!_supported) return;
    final id = _billNotificationId(billId);
    final formattedAmount = CurrencyFormatter.format(amount);
    final daysLeft = dueDate.difference(DateTime.now()).inDays;

    await _plugin.zonedSchedule(
      id,
      '📋 Bill due in $daysLeft day${daysLeft == 1 ? '' : 's'}',
      '$billName — $formattedAmount due on ${_formatDate(dueDate)}',
      tz.TZDateTime.from(notifyAt, tz.local),
      NotificationDetails(
        android: AndroidNotificationDetails(
          _billReminderChannel,
          'Bill Reminders',
          channelDescription: 'Reminds you before bills are due',
          importance: Importance.high,
          priority: Priority.high,
          styleInformation: BigTextStyleInformation(
            '$billName — $formattedAmount\nDue: ${_formatDate(dueDate)}\nTap to mark as paid or record income.',
          ),
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      payload: 'bill:$billId',
    );
  }

  Future<void> cancelBillNotification(String billId) async {
    if (!_supported) return;
    await _plugin.cancel(_billNotificationId(billId));
  }

  // ── Underfunded alert (immediate) ────────────────────────────────────────

  /// Shows an immediate alert when a bill is due soon but vault has insufficient funds.
  Future<void> showUnderfundedAlert({
    required String billName,
    required double amount,
    required DateTime dueDate,
    required int daysUntilDue,
  }) async {
    if (!_supported) return;
    final formattedAmount = CurrencyFormatter.format(amount);
    final urgency = daysUntilDue <= 1 ? '🚨 URGENT' : '⚠️ Alert';

    await _plugin.show(
      _underfundedNotificationId(billName),
      '$urgency — Bill may go unpaid',
      '$billName ($formattedAmount) is due in $daysUntilDue day${daysUntilDue == 1 ? '' : 's'} and your Bills Vault may not have enough funds.',
      NotificationDetails(
        android: AndroidNotificationDetails(
          _underfundedChannel,
          'Underfunded Alerts',
          channelDescription: 'Alerts when a bill cannot be covered',
          importance: Importance.max,
          priority: Priority.max,
          color: const Color(0xFFE05252),
          styleInformation: BigTextStyleInformation(
            '$billName — $formattedAmount\nDue: ${_formatDate(dueDate)}\n\nRecord income now to make sure this bill is covered.',
            summaryText: 'Tap to record income',
          ),
          actions: [
            AndroidNotificationAction(
              'record_income',
              'Record Income',
              showsUserInterface: true,
            ),
            AndroidNotificationAction(
              'view_bills',
              'View Bills',
              showsUserInterface: true,
            ),
          ],
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
          interruptionLevel: InterruptionLevel.timeSensitive,
        ),
      ),
      payload: 'underfunded:$billName',
    );
  }

  // ── Allocation result notification ────────────────────────────────────────

  /// Shows a summary notification after income is allocated across the three boxes.
  Future<void> showAllocationResult({
    required double totalIncome,
    required double billsAmount,
    required double savingsAmount,
    required double investmentsAmount,
    required int billsCoveredCount,
  }) async {
    if (!_supported) return;
    final total = CurrencyFormatter.compact(totalIncome);
    final bills = CurrencyFormatter.compact(billsAmount);
    final savings = CurrencyFormatter.compact(savingsAmount);
    final investments = CurrencyFormatter.compact(investmentsAmount);

    await _plugin.show(
      9000,
      '✅ Income allocated — $total',
      '$bills → Bills | $savings → Savings | $investments → Investments',
      NotificationDetails(
        android: AndroidNotificationDetails(
          _allocationChannel,
          'Income Allocation',
          channelDescription: 'Shows how income was split across your boxes',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
          styleInformation: BigTextStyleInformation(
            '🧾 Bills Vault: $bills ($billsCoveredCount bill${billsCoveredCount == 1 ? '' : 's'} covered)\n'
            '💰 Savings Core: $savings\n'
            '📈 Investment Wallet: $investments',
            summaryText: 'Tap to view your dashboard',
          ),
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentSound: false,
        ),
      ),
      payload: 'allocation_result',
    );
  }

  // ── Investment maturity alert ─────────────────────────────────────────────

  /// Alerts when an investment is maturing within [daysLeft] days.
  Future<void> showMaturityAlert({
    required String investmentId,
    required String investmentName,
    required double currentValue,
    required int daysLeft,
  }) async {
    if (!_supported) return;
    final value = CurrencyFormatter.format(currentValue);
    await _plugin.show(
      _investmentNotificationId(investmentId),
      '🏛️ Investment maturing in $daysLeft day${daysLeft == 1 ? '' : 's'}',
      '$investmentName — $value. Plan your next move.',
      NotificationDetails(
        android: AndroidNotificationDetails(
          _investmentChannel,
          'Investment Alerts',
          channelDescription: 'Maturity dates and ROI milestones',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentSound: true,
        ),
      ),
      payload: 'investment:$investmentId',
    );
  }

  // ── Investment helpers ────────────────────────────────────────────────────

  Future<void> cancelInvestmentNotification(String investmentId) async {
    if (!_supported) return;
    await _plugin.cancel(_investmentNotificationId(investmentId));
  }

  Future<void> scheduleMaturityReminder({
    required String investmentId,
    required String investmentName,
    required double currentValue,
    required DateTime maturityDate,
    required DateTime notifyAt,
    required int daysLeft,
  }) async {
    if (!_supported) return;
    if (notifyAt.isBefore(DateTime.now())) return;
    final value = CurrencyFormatter.format(currentValue);
    await _plugin.zonedSchedule(
      _investmentNotificationId('${investmentId}_$daysLeft'),
      '🏛️ $investmentName matures in $daysLeft day${daysLeft == 1 ? '' : 's'}',
      '$value — plan your next move before ${_formatDate(maturityDate)}.',
      tz.TZDateTime.from(notifyAt, tz.local),
      NotificationDetails(
        android: AndroidNotificationDetails(
          _investmentChannel,
          'Investment Alerts',
          channelDescription: 'Maturity dates and ROI milestones',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentSound: true,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      payload: 'investment:$investmentId',
    );
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  Future<void> _createChannel({
    required String id,
    required String name,
    required String description,
    required Importance importance,
  }) async {
    final channel = AndroidNotificationChannel(
      id,
      name,
      description: description,
      importance: importance,
    );
    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(channel);
  }

  // Deterministic notification IDs from string IDs
  int _billNotificationId(String billId) => billId.hashCode.abs() % 100000;

  int _underfundedNotificationId(String name) =>
      ('underfunded_$name').hashCode.abs() % 100000 + 100000;

  int _investmentNotificationId(String id) =>
      id.hashCode.abs() % 100000 + 200000;

  String _formatDate(DateTime date) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }
}
