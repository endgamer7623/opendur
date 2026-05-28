// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'chat_message_model.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_$ChatMessageModelImpl _$$ChatMessageModelImplFromJson(
  Map<String, dynamic> json,
) => _$ChatMessageModelImpl(
  id: json['id'] as String,
  role: $enumDecode(_$ChatRoleEnumMap, json['role']),
  content: json['content'] as String,
  timestamp: const TimestampConverter().fromJson(json['timestamp']),
  context:
      $enumDecodeNullable(_$ChatContextEnumMap, json['context']) ??
      ChatContext.financial,
  actions:
      (json['actions'] as List<dynamic>?)
          ?.map((e) => ChatAction.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
  contextTags:
      (json['contextTags'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      const [],
  decisionMade: json['decisionMade'] as bool? ?? false,
  decisionType: json['decisionType'] as String? ?? '',
  decisionSummary: json['decisionSummary'] as String? ?? '',
);

Map<String, dynamic> _$$ChatMessageModelImplToJson(
  _$ChatMessageModelImpl instance,
) => <String, dynamic>{
  'id': instance.id,
  'role': _$ChatRoleEnumMap[instance.role]!,
  'content': instance.content,
  'timestamp': const TimestampConverter().toJson(instance.timestamp),
  'context': _$ChatContextEnumMap[instance.context]!,
  'actions': instance.actions,
  'contextTags': instance.contextTags,
  'decisionMade': instance.decisionMade,
  'decisionType': instance.decisionType,
  'decisionSummary': instance.decisionSummary,
};

const _$ChatRoleEnumMap = {
  ChatRole.user: 'user',
  ChatRole.assistant: 'assistant',
};

const _$ChatContextEnumMap = {
  ChatContext.financial: 'financial',
  ChatContext.calendar: 'calendar',
  ChatContext.general: 'general',
};

_$ChatActionImpl _$$ChatActionImplFromJson(Map<String, dynamic> json) =>
    _$ChatActionImpl(
      type: json['type'] as String,
      payload: json['payload'] as Map<String, dynamic>? ?? const {},
    );

Map<String, dynamic> _$$ChatActionImplToJson(_$ChatActionImpl instance) =>
    <String, dynamic>{'type': instance.type, 'payload': instance.payload};
