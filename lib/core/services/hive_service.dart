import 'package:hive_flutter/hive_flutter.dart';

/// Manages Hive boxes for offline caching.
///
/// All data is cached as raw JSON maps so we don't need Hive adapters
/// for every model — models are serialized/deserialized via their .toJson()
/// methods.
class HiveService {
  HiveService._();
  static final HiveService instance = HiveService._();

  static const _billsBox = 'bills_cache';
  static const _incomeBox = 'income_cache';
  static const _savingsBox = 'savings_cache';
  static const _investmentsBox = 'investments_cache';
  static const _userBox = 'user_cache';
  static const _allocationBox = 'allocation_cache';
  static const _prefsBox = 'app_prefs';
  static const _commandHistoryBox = 'command_history';

  Future<void> init() async {
    await Hive.initFlutter();
    await Future.wait([
      Hive.openBox<Map>(_billsBox),
      Hive.openBox<Map>(_incomeBox),
      Hive.openBox<Map>(_savingsBox),
      Hive.openBox<Map>(_investmentsBox),
      Hive.openBox<Map>(_userBox),
      Hive.openBox<Map>(_allocationBox),
      Hive.openBox<dynamic>(_prefsBox),
      Hive.openBox<Map>(_commandHistoryBox),
    ]);
  }

  // ── Generic helpers ───────────────────────────────────────────────────────

  Box<Map> _box(String name) => Hive.box<Map>(name);

  Future<void> put(String boxName, String key, Map<String, dynamic> value) =>
      _box(boxName).put(key, value);

  Map<String, dynamic>? get(String boxName, String key) {
    final raw = _box(boxName).get(key);
    if (raw == null) return null;
    return Map<String, dynamic>.from(raw);
  }

  List<Map<String, dynamic>> getAll(String boxName) =>
      _box(boxName).values.map((e) => Map<String, dynamic>.from(e)).toList();

  Future<void> delete(String boxName, String key) =>
      _box(boxName).delete(key);

  Future<void> clear(String boxName) => _box(boxName).clear();

  // ── Box name constants ─────────────────────────────────────────────────────
  static String get bills => _billsBox;
  static String get income => _incomeBox;
  static String get savings => _savingsBox;
  static String get investmentsBox => _investmentsBox;
  static String get user => _userBox;
  static String get allocation => _allocationBox;

  // Simple key-value prefs box (stores primitives: bool, int, String, etc.)
  static Box<dynamic> get prefs => Hive.box<dynamic>(_prefsBox);

  // Command history box — Mode 0 executed commands (list-style, trimmed to 100)
  Box<Map> get commandHistoryBox => Hive.box<Map>(_commandHistoryBox);
  static String get commandHistory => _commandHistoryBox;
}
