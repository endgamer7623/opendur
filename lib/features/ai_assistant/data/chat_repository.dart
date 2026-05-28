import 'package:flutter/foundation.dart';
import 'package:opendur/core/services/api_service.dart';
import 'package:opendur/features/ai_assistant/domain/chat_message_model.dart';

class ChatRepository {
  final ApiService _api;
  ChatRepository({ApiService? api}) : _api = api ?? ApiService.instance;

  /// Sends a user message to the Dur accountant AI.
  ///
  /// [financialContext] is a structured snapshot of the user's current
  /// financial state (bills, savings, investments, bank statement) built by
  /// [_buildFinancialContext] in dur_chat_screen.dart.  The backend uses it
  /// as grounding for all accountant decisions — approvals, refusals, advice.
  Future<({String reply, List<ChatAction> actions})> sendMessage({
    required String message,
    required List<ChatMessageModel> history,
    Map<String, dynamic>? financialContext,
  }) async {
    debugPrint('\n💬 ╔══════════════════════════════════════════╗');
    debugPrint('💬 ║      CHAT REPOSITORY — sendMessage       ║');
    debugPrint('💬 ╚══════════════════════════════════════════╝');
    debugPrint('📝  Message  : ${message.length > 100 ? '${message.substring(0, 100)}…' : message}');
    debugPrint('📜  History  : ${history.length} prior message(s)');
    debugPrint('💰  Context  : ${financialContext != null ? 'attached (${financialContext.keys.join(', ')})' : 'none'}');

    final historyPayload = history
        .map((m) => {'role': m.role.name, 'content': m.content})
        .toList();

    final body = <String, dynamic>{
      'message': message,
      'history': historyPayload,
      if (financialContext != null) 'financial_context': financialContext,
    };

    debugPrint('\n🚀  Sending POST /assistant/chat…');
    final sw = Stopwatch()..start();

    try {
      final response = await _api.post('/assistant/chat', data: body);
      sw.stop();
      debugPrint('✅  Response in ${sw.elapsedMilliseconds}ms  status=${response.statusCode}');

      final data = response.data as Map<String, dynamic>;
      final reply = data['reply'] as String? ?? 'Sorry, I encountered an issue.';
      final actionsRaw = data['actions'] as List? ?? [];
      final actions = actionsRaw
          .map((a) => ChatAction.fromJson(a as Map<String, dynamic>))
          .toList();

      debugPrint('     💬  Reply: ${reply.length > 120 ? '${reply.substring(0, 120)}…' : reply}');
      debugPrint('     ⚡  Actions: ${actions.isEmpty ? 'none' : actions.map((a) => a.type).join(', ')}');
      debugPrint('🏁  sendMessage complete\n');

      return (reply: reply, actions: actions);
    } catch (e, stack) {
      sw.stop();
      debugPrint('❌  FAILED after ${sw.elapsedMilliseconds}ms');
      debugPrint('     🔴  Error: $e');
      debugPrint('     📍  Stack: ${stack.toString().split('\n').take(5).join('\n             ')}');
      rethrow;
    }
  }
}
