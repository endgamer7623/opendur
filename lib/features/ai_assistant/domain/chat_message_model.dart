import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:opendur/core/utils/timestamp_converter.dart';

part 'chat_message_model.freezed.dart';
part 'chat_message_model.g.dart';

enum ChatRole { user, assistant }

enum ChatContext { financial, calendar, general }

@freezed
class ChatMessageModel with _$ChatMessageModel {
  const factory ChatMessageModel({
    required String id,
    required ChatRole role,
    required String content,
    @TimestampConverter() required DateTime timestamp,
    @Default(ChatContext.financial) ChatContext context,
    @Default([]) List<ChatAction> actions,
    @Default([]) List<String> contextTags,
    @Default(false) bool decisionMade,
    @Default('') String decisionType,
    @Default('') String decisionSummary,
  }) = _ChatMessageModel;

  factory ChatMessageModel.fromJson(Map<String, dynamic> json) =>
      _$ChatMessageModelFromJson(json);
}

@freezed
class ChatAction with _$ChatAction {
  const factory ChatAction({
    required String type,
    @Default({}) Map<String, dynamic> payload,
  }) = _ChatAction;

  factory ChatAction.fromJson(Map<String, dynamic> json) =>
      _$ChatActionFromJson(json);
}

/// Mock initial messages for UI development
List<ChatMessageModel> get mockChatHistory => [
      ChatMessageModel(
        id: 'cm1',
        role: ChatRole.assistant,
        content:
            "Hello! I'm Dur, your personal financial assistant. I have access to all your bills, savings, and investments. How can I help you today?",
        timestamp: DateTime.now().subtract(const Duration(minutes: 2)),
        context: ChatContext.general,
      ),
    ];
