import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:opendur/core/services/api_service.dart';
import 'package:opendur/core/services/hive_service.dart';

class ProactiveService {
  final ApiService _api;
  ProactiveService({ApiService? api}) : _api = api ?? ApiService.instance;

  // ── On/off toggle (persisted to Hive) ────────────────────────────────────────
  static const _enabledKey = 'proactive_enabled';

  static bool get enabled =>
      HiveService.prefs.get(_enabledKey, defaultValue: true) as bool;

  static set enabled(bool value) =>
      HiveService.prefs.put(_enabledKey, value);

  // ── Daily budget: max 3 proactive messages per calendar day, at least 2 h apart.
  static int _todayCount = 0;
  static String _todayDate = '';
  static DateTime? _lastSpoke;

  static const _dailyMax = 3;
  static const _minInterval = Duration(hours: 2);

  Future<String?> getInsight(String screenName) async {
    if (!enabled) return null;

    final now = DateTime.now();
    final today = '${now.year}-${now.month}-${now.day}';

    // Reset counter on new calendar day
    if (_todayDate != today) {
      _todayDate = today;
      _todayCount = 0;
      _lastSpoke = null;
    }

    if (_todayCount >= _dailyMax) return null;
    if (_lastSpoke != null && now.difference(_lastSpoke!) < _minInterval) return null;

    try {
      final response = await _api.get(
        '/assistant/proactive',
        queryParameters: {'screen': screenName},
      );
      final data = response.data as Map<String, dynamic>;
      final msg = data['message'] as String?;
      if (msg == null || msg.isEmpty) return null;
      _todayCount++;
      _lastSpoke = now;
      return msg;
    } catch (_) {
      return null;
    }
  }
}

final proactiveServiceProvider = Provider<ProactiveService>((_) => ProactiveService());

/// Riverpod state for the proactive toggle — keeps the Settings UI reactive.
final proactiveEnabledProvider = StateProvider<bool>(
  (_) => ProactiveService.enabled,
);
