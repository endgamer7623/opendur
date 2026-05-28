import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:opendur/core/services/api_service.dart';
import 'package:opendur/core/services/hive_service.dart';

/// Flutter-side service that communicates with the backend /computer/* endpoints.
class ComputerControlService {
  ComputerControlService._();
  static final ComputerControlService instance = ComputerControlService._();

  final _api = ApiService.instance;

  /// Send a message to the Mode 0 AI and get a reply + executed actions.
  Future<({String reply, List<Map<String, dynamic>> actions})> chat({
    required String message,
    required List<Map<String, dynamic>> history,
  }) async {
    final preview = message.substring(0, min(50, message.length));
    debugPrint('🖥️ [ComputerService] Sending: "$preview…"');
    try {
      final res = await _api.post<Map<String, dynamic>>(
        '/computer/chat',
        data: {'message': message, 'history': history},
      );
      final data = res.data!;
      final reply = data['reply'] as String? ?? '';
      final rawActions = data['executed_actions'] as List<dynamic>? ?? [];
      final actions = rawActions
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      debugPrint('🖥️ [ComputerService] Reply received (${reply.length} chars), ${actions.length} action(s)');
      return (reply: reply, actions: actions);
    } catch (e) {
      debugPrint('🖥️ [ComputerService] chat error: $e');
      return (reply: 'Connection error — is the backend running?', actions: <Map<String, dynamic>>[]);
    }
  }

  /// Fetch current system info (CPU, RAM, disk).
  Future<Map<String, dynamic>> getSystemInfo() async {
    debugPrint('🖥️ [ComputerService] Fetching system info');
    try {
      final res = await _api.get<Map<String, dynamic>>('/computer/info');
      return Map<String, dynamic>.from(res.data ?? {});
    } catch (e) {
      debugPrint('🖥️ [ComputerService] getSystemInfo error: $e');
      return {'error': e.toString()};
    }
  }

  /// Request a screenshot from the backend (base64 PNG string).
  Future<String> captureScreenshot() async {
    debugPrint('📸 [Screenshot] Requesting from backend');
    try {
      final res = await _api.post<Map<String, dynamic>>('/computer/screenshot');
      return (res.data?['image_base64'] as String?) ?? '';
    } catch (e) {
      debugPrint('📸 [Screenshot] captureScreenshot error: $e');
      return '';
    }
  }

  /// Save an executed command record to the local Hive cache (trimmed to 100 entries).
  Future<void> saveToHive(Map<String, dynamic> record) async {
    debugPrint('🖥️ [ComputerService] Saving to Hive: ${record['command']}');
    try {
      final box = HiveService.instance.commandHistoryBox;
      await box.add(record);
      // Trim oldest entries
      while (box.length > 100) {
        await box.deleteAt(0);
      }
    } catch (e) {
      debugPrint('🖥️ [ComputerService] saveToHive error: $e');
    }
  }

  /// Load recent commands from Hive (newest first).
  List<Map<String, dynamic>> getRecentCommands({int limit = 10}) {
    try {
      final box = HiveService.instance.commandHistoryBox;
      final all = box.values
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      // Return in reverse (newest first)
      return all.reversed.take(limit).toList();
    } catch (e) {
      debugPrint('🖥️ [ComputerService] getRecentCommands error: $e');
      return [];
    }
  }
}
