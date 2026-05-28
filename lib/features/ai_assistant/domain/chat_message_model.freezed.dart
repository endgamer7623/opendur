// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'chat_message_model.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

T _$identity<T>(T value) => value;

final _privateConstructorUsedError = UnsupportedError(
  'It seems like you constructed your class using `MyClass._()`. This constructor is only meant to be used by freezed and you are not supposed to need it nor use it.\nPlease check the documentation here for more information: https://github.com/rrousselGit/freezed#adding-getters-and-methods-to-our-models',
);

ChatMessageModel _$ChatMessageModelFromJson(Map<String, dynamic> json) {
  return _ChatMessageModel.fromJson(json);
}

/// @nodoc
mixin _$ChatMessageModel {
  String get id => throw _privateConstructorUsedError;
  ChatRole get role => throw _privateConstructorUsedError;
  String get content => throw _privateConstructorUsedError;
  @TimestampConverter()
  DateTime get timestamp => throw _privateConstructorUsedError;
  ChatContext get context => throw _privateConstructorUsedError;
  List<ChatAction> get actions => throw _privateConstructorUsedError;
  List<String> get contextTags => throw _privateConstructorUsedError;
  bool get decisionMade => throw _privateConstructorUsedError;
  String get decisionType => throw _privateConstructorUsedError;
  String get decisionSummary => throw _privateConstructorUsedError;

  /// Serializes this ChatMessageModel to a JSON map.
  Map<String, dynamic> toJson() => throw _privateConstructorUsedError;

  /// Create a copy of ChatMessageModel
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  $ChatMessageModelCopyWith<ChatMessageModel> get copyWith =>
      throw _privateConstructorUsedError;
}

/// @nodoc
abstract class $ChatMessageModelCopyWith<$Res> {
  factory $ChatMessageModelCopyWith(
    ChatMessageModel value,
    $Res Function(ChatMessageModel) then,
  ) = _$ChatMessageModelCopyWithImpl<$Res, ChatMessageModel>;
  @useResult
  $Res call({
    String id,
    ChatRole role,
    String content,
    @TimestampConverter() DateTime timestamp,
    ChatContext context,
    List<ChatAction> actions,
    List<String> contextTags,
    bool decisionMade,
    String decisionType,
    String decisionSummary,
  });
}

/// @nodoc
class _$ChatMessageModelCopyWithImpl<$Res, $Val extends ChatMessageModel>
    implements $ChatMessageModelCopyWith<$Res> {
  _$ChatMessageModelCopyWithImpl(this._value, this._then);

  // ignore: unused_field
  final $Val _value;
  // ignore: unused_field
  final $Res Function($Val) _then;

  /// Create a copy of ChatMessageModel
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? id = null,
    Object? role = null,
    Object? content = null,
    Object? timestamp = null,
    Object? context = null,
    Object? actions = null,
    Object? contextTags = null,
    Object? decisionMade = null,
    Object? decisionType = null,
    Object? decisionSummary = null,
  }) {
    return _then(
      _value.copyWith(
            id: null == id
                ? _value.id
                : id // ignore: cast_nullable_to_non_nullable
                      as String,
            role: null == role
                ? _value.role
                : role // ignore: cast_nullable_to_non_nullable
                      as ChatRole,
            content: null == content
                ? _value.content
                : content // ignore: cast_nullable_to_non_nullable
                      as String,
            timestamp: null == timestamp
                ? _value.timestamp
                : timestamp // ignore: cast_nullable_to_non_nullable
                      as DateTime,
            context: null == context
                ? _value.context
                : context // ignore: cast_nullable_to_non_nullable
                      as ChatContext,
            actions: null == actions
                ? _value.actions
                : actions // ignore: cast_nullable_to_non_nullable
                      as List<ChatAction>,
            contextTags: null == contextTags
                ? _value.contextTags
                : contextTags // ignore: cast_nullable_to_non_nullable
                      as List<String>,
            decisionMade: null == decisionMade
                ? _value.decisionMade
                : decisionMade // ignore: cast_nullable_to_non_nullable
                      as bool,
            decisionType: null == decisionType
                ? _value.decisionType
                : decisionType // ignore: cast_nullable_to_non_nullable
                      as String,
            decisionSummary: null == decisionSummary
                ? _value.decisionSummary
                : decisionSummary // ignore: cast_nullable_to_non_nullable
                      as String,
          )
          as $Val,
    );
  }
}

/// @nodoc
abstract class _$$ChatMessageModelImplCopyWith<$Res>
    implements $ChatMessageModelCopyWith<$Res> {
  factory _$$ChatMessageModelImplCopyWith(
    _$ChatMessageModelImpl value,
    $Res Function(_$ChatMessageModelImpl) then,
  ) = __$$ChatMessageModelImplCopyWithImpl<$Res>;
  @override
  @useResult
  $Res call({
    String id,
    ChatRole role,
    String content,
    @TimestampConverter() DateTime timestamp,
    ChatContext context,
    List<ChatAction> actions,
    List<String> contextTags,
    bool decisionMade,
    String decisionType,
    String decisionSummary,
  });
}

/// @nodoc
class __$$ChatMessageModelImplCopyWithImpl<$Res>
    extends _$ChatMessageModelCopyWithImpl<$Res, _$ChatMessageModelImpl>
    implements _$$ChatMessageModelImplCopyWith<$Res> {
  __$$ChatMessageModelImplCopyWithImpl(
    _$ChatMessageModelImpl _value,
    $Res Function(_$ChatMessageModelImpl) _then,
  ) : super(_value, _then);

  /// Create a copy of ChatMessageModel
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? id = null,
    Object? role = null,
    Object? content = null,
    Object? timestamp = null,
    Object? context = null,
    Object? actions = null,
    Object? contextTags = null,
    Object? decisionMade = null,
    Object? decisionType = null,
    Object? decisionSummary = null,
  }) {
    return _then(
      _$ChatMessageModelImpl(
        id: null == id
            ? _value.id
            : id // ignore: cast_nullable_to_non_nullable
                  as String,
        role: null == role
            ? _value.role
            : role // ignore: cast_nullable_to_non_nullable
                  as ChatRole,
        content: null == content
            ? _value.content
            : content // ignore: cast_nullable_to_non_nullable
                  as String,
        timestamp: null == timestamp
            ? _value.timestamp
            : timestamp // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        context: null == context
            ? _value.context
            : context // ignore: cast_nullable_to_non_nullable
                  as ChatContext,
        actions: null == actions
            ? _value._actions
            : actions // ignore: cast_nullable_to_non_nullable
                  as List<ChatAction>,
        contextTags: null == contextTags
            ? _value._contextTags
            : contextTags // ignore: cast_nullable_to_non_nullable
                  as List<String>,
        decisionMade: null == decisionMade
            ? _value.decisionMade
            : decisionMade // ignore: cast_nullable_to_non_nullable
                  as bool,
        decisionType: null == decisionType
            ? _value.decisionType
            : decisionType // ignore: cast_nullable_to_non_nullable
                  as String,
        decisionSummary: null == decisionSummary
            ? _value.decisionSummary
            : decisionSummary // ignore: cast_nullable_to_non_nullable
                  as String,
      ),
    );
  }
}

/// @nodoc
@JsonSerializable()
class _$ChatMessageModelImpl implements _ChatMessageModel {
  const _$ChatMessageModelImpl({
    required this.id,
    required this.role,
    required this.content,
    @TimestampConverter() required this.timestamp,
    this.context = ChatContext.financial,
    final List<ChatAction> actions = const [],
    final List<String> contextTags = const [],
    this.decisionMade = false,
    this.decisionType = '',
    this.decisionSummary = '',
  }) : _actions = actions,
       _contextTags = contextTags;

  factory _$ChatMessageModelImpl.fromJson(Map<String, dynamic> json) =>
      _$$ChatMessageModelImplFromJson(json);

  @override
  final String id;
  @override
  final ChatRole role;
  @override
  final String content;
  @override
  @TimestampConverter()
  final DateTime timestamp;
  @override
  @JsonKey()
  final ChatContext context;
  final List<ChatAction> _actions;
  @override
  @JsonKey()
  List<ChatAction> get actions {
    if (_actions is EqualUnmodifiableListView) return _actions;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_actions);
  }

  final List<String> _contextTags;
  @override
  @JsonKey()
  List<String> get contextTags {
    if (_contextTags is EqualUnmodifiableListView) return _contextTags;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_contextTags);
  }

  @override
  @JsonKey()
  final bool decisionMade;
  @override
  @JsonKey()
  final String decisionType;
  @override
  @JsonKey()
  final String decisionSummary;

  @override
  String toString() {
    return 'ChatMessageModel(id: $id, role: $role, content: $content, timestamp: $timestamp, context: $context, actions: $actions, contextTags: $contextTags, decisionMade: $decisionMade, decisionType: $decisionType, decisionSummary: $decisionSummary)';
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _$ChatMessageModelImpl &&
            (identical(other.id, id) || other.id == id) &&
            (identical(other.role, role) || other.role == role) &&
            (identical(other.content, content) || other.content == content) &&
            (identical(other.timestamp, timestamp) ||
                other.timestamp == timestamp) &&
            (identical(other.context, context) || other.context == context) &&
            const DeepCollectionEquality().equals(other._actions, _actions) &&
            const DeepCollectionEquality().equals(
              other._contextTags,
              _contextTags,
            ) &&
            (identical(other.decisionMade, decisionMade) ||
                other.decisionMade == decisionMade) &&
            (identical(other.decisionType, decisionType) ||
                other.decisionType == decisionType) &&
            (identical(other.decisionSummary, decisionSummary) ||
                other.decisionSummary == decisionSummary));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode => Object.hash(
    runtimeType,
    id,
    role,
    content,
    timestamp,
    context,
    const DeepCollectionEquality().hash(_actions),
    const DeepCollectionEquality().hash(_contextTags),
    decisionMade,
    decisionType,
    decisionSummary,
  );

  /// Create a copy of ChatMessageModel
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  @pragma('vm:prefer-inline')
  _$$ChatMessageModelImplCopyWith<_$ChatMessageModelImpl> get copyWith =>
      __$$ChatMessageModelImplCopyWithImpl<_$ChatMessageModelImpl>(
        this,
        _$identity,
      );

  @override
  Map<String, dynamic> toJson() {
    return _$$ChatMessageModelImplToJson(this);
  }
}

abstract class _ChatMessageModel implements ChatMessageModel {
  const factory _ChatMessageModel({
    required final String id,
    required final ChatRole role,
    required final String content,
    @TimestampConverter() required final DateTime timestamp,
    final ChatContext context,
    final List<ChatAction> actions,
    final List<String> contextTags,
    final bool decisionMade,
    final String decisionType,
    final String decisionSummary,
  }) = _$ChatMessageModelImpl;

  factory _ChatMessageModel.fromJson(Map<String, dynamic> json) =
      _$ChatMessageModelImpl.fromJson;

  @override
  String get id;
  @override
  ChatRole get role;
  @override
  String get content;
  @override
  @TimestampConverter()
  DateTime get timestamp;
  @override
  ChatContext get context;
  @override
  List<ChatAction> get actions;
  @override
  List<String> get contextTags;
  @override
  bool get decisionMade;
  @override
  String get decisionType;
  @override
  String get decisionSummary;

  /// Create a copy of ChatMessageModel
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  _$$ChatMessageModelImplCopyWith<_$ChatMessageModelImpl> get copyWith =>
      throw _privateConstructorUsedError;
}

ChatAction _$ChatActionFromJson(Map<String, dynamic> json) {
  return _ChatAction.fromJson(json);
}

/// @nodoc
mixin _$ChatAction {
  String get type => throw _privateConstructorUsedError;
  Map<String, dynamic> get payload => throw _privateConstructorUsedError;

  /// Serializes this ChatAction to a JSON map.
  Map<String, dynamic> toJson() => throw _privateConstructorUsedError;

  /// Create a copy of ChatAction
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  $ChatActionCopyWith<ChatAction> get copyWith =>
      throw _privateConstructorUsedError;
}

/// @nodoc
abstract class $ChatActionCopyWith<$Res> {
  factory $ChatActionCopyWith(
    ChatAction value,
    $Res Function(ChatAction) then,
  ) = _$ChatActionCopyWithImpl<$Res, ChatAction>;
  @useResult
  $Res call({String type, Map<String, dynamic> payload});
}

/// @nodoc
class _$ChatActionCopyWithImpl<$Res, $Val extends ChatAction>
    implements $ChatActionCopyWith<$Res> {
  _$ChatActionCopyWithImpl(this._value, this._then);

  // ignore: unused_field
  final $Val _value;
  // ignore: unused_field
  final $Res Function($Val) _then;

  /// Create a copy of ChatAction
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? type = null, Object? payload = null}) {
    return _then(
      _value.copyWith(
            type: null == type
                ? _value.type
                : type // ignore: cast_nullable_to_non_nullable
                      as String,
            payload: null == payload
                ? _value.payload
                : payload // ignore: cast_nullable_to_non_nullable
                      as Map<String, dynamic>,
          )
          as $Val,
    );
  }
}

/// @nodoc
abstract class _$$ChatActionImplCopyWith<$Res>
    implements $ChatActionCopyWith<$Res> {
  factory _$$ChatActionImplCopyWith(
    _$ChatActionImpl value,
    $Res Function(_$ChatActionImpl) then,
  ) = __$$ChatActionImplCopyWithImpl<$Res>;
  @override
  @useResult
  $Res call({String type, Map<String, dynamic> payload});
}

/// @nodoc
class __$$ChatActionImplCopyWithImpl<$Res>
    extends _$ChatActionCopyWithImpl<$Res, _$ChatActionImpl>
    implements _$$ChatActionImplCopyWith<$Res> {
  __$$ChatActionImplCopyWithImpl(
    _$ChatActionImpl _value,
    $Res Function(_$ChatActionImpl) _then,
  ) : super(_value, _then);

  /// Create a copy of ChatAction
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? type = null, Object? payload = null}) {
    return _then(
      _$ChatActionImpl(
        type: null == type
            ? _value.type
            : type // ignore: cast_nullable_to_non_nullable
                  as String,
        payload: null == payload
            ? _value._payload
            : payload // ignore: cast_nullable_to_non_nullable
                  as Map<String, dynamic>,
      ),
    );
  }
}

/// @nodoc
@JsonSerializable()
class _$ChatActionImpl implements _ChatAction {
  const _$ChatActionImpl({
    required this.type,
    final Map<String, dynamic> payload = const {},
  }) : _payload = payload;

  factory _$ChatActionImpl.fromJson(Map<String, dynamic> json) =>
      _$$ChatActionImplFromJson(json);

  @override
  final String type;
  final Map<String, dynamic> _payload;
  @override
  @JsonKey()
  Map<String, dynamic> get payload {
    if (_payload is EqualUnmodifiableMapView) return _payload;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableMapView(_payload);
  }

  @override
  String toString() {
    return 'ChatAction(type: $type, payload: $payload)';
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _$ChatActionImpl &&
            (identical(other.type, type) || other.type == type) &&
            const DeepCollectionEquality().equals(other._payload, _payload));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode => Object.hash(
    runtimeType,
    type,
    const DeepCollectionEquality().hash(_payload),
  );

  /// Create a copy of ChatAction
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  @pragma('vm:prefer-inline')
  _$$ChatActionImplCopyWith<_$ChatActionImpl> get copyWith =>
      __$$ChatActionImplCopyWithImpl<_$ChatActionImpl>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$$ChatActionImplToJson(this);
  }
}

abstract class _ChatAction implements ChatAction {
  const factory _ChatAction({
    required final String type,
    final Map<String, dynamic> payload,
  }) = _$ChatActionImpl;

  factory _ChatAction.fromJson(Map<String, dynamic> json) =
      _$ChatActionImpl.fromJson;

  @override
  String get type;
  @override
  Map<String, dynamic> get payload;

  /// Create a copy of ChatAction
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  _$$ChatActionImplCopyWith<_$ChatActionImpl> get copyWith =>
      throw _privateConstructorUsedError;
}
