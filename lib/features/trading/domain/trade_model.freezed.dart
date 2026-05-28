// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'trade_model.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

T _$identity<T>(T value) => value;

final _privateConstructorUsedError = UnsupportedError(
  'It seems like you constructed your class using `MyClass._()`. This constructor is only meant to be used by freezed and you are not supposed to need it nor use it.\nPlease check the documentation here for more information: https://github.com/rrousselGit/freezed#adding-getters-and-methods-to-our-models',
);

TradeModel _$TradeModelFromJson(Map<String, dynamic> json) {
  return _TradeModel.fromJson(json);
}

/// @nodoc
mixin _$TradeModel {
  String get id => throw _privateConstructorUsedError;
  String get symbol => throw _privateConstructorUsedError;
  TradeType get type => throw _privateConstructorUsedError;
  @TimestampConverter()
  DateTime get entryDate => throw _privateConstructorUsedError;
  double get entryPrice => throw _privateConstructorUsedError;
  @NullableTimestampConverter()
  DateTime? get exitDate => throw _privateConstructorUsedError;
  double? get exitPrice => throw _privateConstructorUsedError;
  double? get profitLoss => throw _privateConstructorUsedError;
  String get reasoning => throw _privateConstructorUsedError;
  TradeOutcome get outcome => throw _privateConstructorUsedError;
  @TimestampConverter()
  DateTime get createdAt => throw _privateConstructorUsedError;

  /// Serializes this TradeModel to a JSON map.
  Map<String, dynamic> toJson() => throw _privateConstructorUsedError;

  /// Create a copy of TradeModel
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  $TradeModelCopyWith<TradeModel> get copyWith =>
      throw _privateConstructorUsedError;
}

/// @nodoc
abstract class $TradeModelCopyWith<$Res> {
  factory $TradeModelCopyWith(
    TradeModel value,
    $Res Function(TradeModel) then,
  ) = _$TradeModelCopyWithImpl<$Res, TradeModel>;
  @useResult
  $Res call({
    String id,
    String symbol,
    TradeType type,
    @TimestampConverter() DateTime entryDate,
    double entryPrice,
    @NullableTimestampConverter() DateTime? exitDate,
    double? exitPrice,
    double? profitLoss,
    String reasoning,
    TradeOutcome outcome,
    @TimestampConverter() DateTime createdAt,
  });
}

/// @nodoc
class _$TradeModelCopyWithImpl<$Res, $Val extends TradeModel>
    implements $TradeModelCopyWith<$Res> {
  _$TradeModelCopyWithImpl(this._value, this._then);

  // ignore: unused_field
  final $Val _value;
  // ignore: unused_field
  final $Res Function($Val) _then;

  /// Create a copy of TradeModel
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? id = null,
    Object? symbol = null,
    Object? type = null,
    Object? entryDate = null,
    Object? entryPrice = null,
    Object? exitDate = freezed,
    Object? exitPrice = freezed,
    Object? profitLoss = freezed,
    Object? reasoning = null,
    Object? outcome = null,
    Object? createdAt = null,
  }) {
    return _then(
      _value.copyWith(
            id: null == id
                ? _value.id
                : id // ignore: cast_nullable_to_non_nullable
                      as String,
            symbol: null == symbol
                ? _value.symbol
                : symbol // ignore: cast_nullable_to_non_nullable
                      as String,
            type: null == type
                ? _value.type
                : type // ignore: cast_nullable_to_non_nullable
                      as TradeType,
            entryDate: null == entryDate
                ? _value.entryDate
                : entryDate // ignore: cast_nullable_to_non_nullable
                      as DateTime,
            entryPrice: null == entryPrice
                ? _value.entryPrice
                : entryPrice // ignore: cast_nullable_to_non_nullable
                      as double,
            exitDate: freezed == exitDate
                ? _value.exitDate
                : exitDate // ignore: cast_nullable_to_non_nullable
                      as DateTime?,
            exitPrice: freezed == exitPrice
                ? _value.exitPrice
                : exitPrice // ignore: cast_nullable_to_non_nullable
                      as double?,
            profitLoss: freezed == profitLoss
                ? _value.profitLoss
                : profitLoss // ignore: cast_nullable_to_non_nullable
                      as double?,
            reasoning: null == reasoning
                ? _value.reasoning
                : reasoning // ignore: cast_nullable_to_non_nullable
                      as String,
            outcome: null == outcome
                ? _value.outcome
                : outcome // ignore: cast_nullable_to_non_nullable
                      as TradeOutcome,
            createdAt: null == createdAt
                ? _value.createdAt
                : createdAt // ignore: cast_nullable_to_non_nullable
                      as DateTime,
          )
          as $Val,
    );
  }
}

/// @nodoc
abstract class _$$TradeModelImplCopyWith<$Res>
    implements $TradeModelCopyWith<$Res> {
  factory _$$TradeModelImplCopyWith(
    _$TradeModelImpl value,
    $Res Function(_$TradeModelImpl) then,
  ) = __$$TradeModelImplCopyWithImpl<$Res>;
  @override
  @useResult
  $Res call({
    String id,
    String symbol,
    TradeType type,
    @TimestampConverter() DateTime entryDate,
    double entryPrice,
    @NullableTimestampConverter() DateTime? exitDate,
    double? exitPrice,
    double? profitLoss,
    String reasoning,
    TradeOutcome outcome,
    @TimestampConverter() DateTime createdAt,
  });
}

/// @nodoc
class __$$TradeModelImplCopyWithImpl<$Res>
    extends _$TradeModelCopyWithImpl<$Res, _$TradeModelImpl>
    implements _$$TradeModelImplCopyWith<$Res> {
  __$$TradeModelImplCopyWithImpl(
    _$TradeModelImpl _value,
    $Res Function(_$TradeModelImpl) _then,
  ) : super(_value, _then);

  /// Create a copy of TradeModel
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? id = null,
    Object? symbol = null,
    Object? type = null,
    Object? entryDate = null,
    Object? entryPrice = null,
    Object? exitDate = freezed,
    Object? exitPrice = freezed,
    Object? profitLoss = freezed,
    Object? reasoning = null,
    Object? outcome = null,
    Object? createdAt = null,
  }) {
    return _then(
      _$TradeModelImpl(
        id: null == id
            ? _value.id
            : id // ignore: cast_nullable_to_non_nullable
                  as String,
        symbol: null == symbol
            ? _value.symbol
            : symbol // ignore: cast_nullable_to_non_nullable
                  as String,
        type: null == type
            ? _value.type
            : type // ignore: cast_nullable_to_non_nullable
                  as TradeType,
        entryDate: null == entryDate
            ? _value.entryDate
            : entryDate // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        entryPrice: null == entryPrice
            ? _value.entryPrice
            : entryPrice // ignore: cast_nullable_to_non_nullable
                  as double,
        exitDate: freezed == exitDate
            ? _value.exitDate
            : exitDate // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
        exitPrice: freezed == exitPrice
            ? _value.exitPrice
            : exitPrice // ignore: cast_nullable_to_non_nullable
                  as double?,
        profitLoss: freezed == profitLoss
            ? _value.profitLoss
            : profitLoss // ignore: cast_nullable_to_non_nullable
                  as double?,
        reasoning: null == reasoning
            ? _value.reasoning
            : reasoning // ignore: cast_nullable_to_non_nullable
                  as String,
        outcome: null == outcome
            ? _value.outcome
            : outcome // ignore: cast_nullable_to_non_nullable
                  as TradeOutcome,
        createdAt: null == createdAt
            ? _value.createdAt
            : createdAt // ignore: cast_nullable_to_non_nullable
                  as DateTime,
      ),
    );
  }
}

/// @nodoc
@JsonSerializable()
class _$TradeModelImpl extends _TradeModel {
  const _$TradeModelImpl({
    required this.id,
    required this.symbol,
    this.type = TradeType.long,
    @TimestampConverter() required this.entryDate,
    required this.entryPrice,
    @NullableTimestampConverter() this.exitDate,
    this.exitPrice,
    this.profitLoss,
    this.reasoning = '',
    this.outcome = TradeOutcome.open,
    @TimestampConverter() required this.createdAt,
  }) : super._();

  factory _$TradeModelImpl.fromJson(Map<String, dynamic> json) =>
      _$$TradeModelImplFromJson(json);

  @override
  final String id;
  @override
  final String symbol;
  @override
  @JsonKey()
  final TradeType type;
  @override
  @TimestampConverter()
  final DateTime entryDate;
  @override
  final double entryPrice;
  @override
  @NullableTimestampConverter()
  final DateTime? exitDate;
  @override
  final double? exitPrice;
  @override
  final double? profitLoss;
  @override
  @JsonKey()
  final String reasoning;
  @override
  @JsonKey()
  final TradeOutcome outcome;
  @override
  @TimestampConverter()
  final DateTime createdAt;

  @override
  String toString() {
    return 'TradeModel(id: $id, symbol: $symbol, type: $type, entryDate: $entryDate, entryPrice: $entryPrice, exitDate: $exitDate, exitPrice: $exitPrice, profitLoss: $profitLoss, reasoning: $reasoning, outcome: $outcome, createdAt: $createdAt)';
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _$TradeModelImpl &&
            (identical(other.id, id) || other.id == id) &&
            (identical(other.symbol, symbol) || other.symbol == symbol) &&
            (identical(other.type, type) || other.type == type) &&
            (identical(other.entryDate, entryDate) ||
                other.entryDate == entryDate) &&
            (identical(other.entryPrice, entryPrice) ||
                other.entryPrice == entryPrice) &&
            (identical(other.exitDate, exitDate) ||
                other.exitDate == exitDate) &&
            (identical(other.exitPrice, exitPrice) ||
                other.exitPrice == exitPrice) &&
            (identical(other.profitLoss, profitLoss) ||
                other.profitLoss == profitLoss) &&
            (identical(other.reasoning, reasoning) ||
                other.reasoning == reasoning) &&
            (identical(other.outcome, outcome) || other.outcome == outcome) &&
            (identical(other.createdAt, createdAt) ||
                other.createdAt == createdAt));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode => Object.hash(
    runtimeType,
    id,
    symbol,
    type,
    entryDate,
    entryPrice,
    exitDate,
    exitPrice,
    profitLoss,
    reasoning,
    outcome,
    createdAt,
  );

  /// Create a copy of TradeModel
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  @pragma('vm:prefer-inline')
  _$$TradeModelImplCopyWith<_$TradeModelImpl> get copyWith =>
      __$$TradeModelImplCopyWithImpl<_$TradeModelImpl>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$$TradeModelImplToJson(this);
  }
}

abstract class _TradeModel extends TradeModel {
  const factory _TradeModel({
    required final String id,
    required final String symbol,
    final TradeType type,
    @TimestampConverter() required final DateTime entryDate,
    required final double entryPrice,
    @NullableTimestampConverter() final DateTime? exitDate,
    final double? exitPrice,
    final double? profitLoss,
    final String reasoning,
    final TradeOutcome outcome,
    @TimestampConverter() required final DateTime createdAt,
  }) = _$TradeModelImpl;
  const _TradeModel._() : super._();

  factory _TradeModel.fromJson(Map<String, dynamic> json) =
      _$TradeModelImpl.fromJson;

  @override
  String get id;
  @override
  String get symbol;
  @override
  TradeType get type;
  @override
  @TimestampConverter()
  DateTime get entryDate;
  @override
  double get entryPrice;
  @override
  @NullableTimestampConverter()
  DateTime? get exitDate;
  @override
  double? get exitPrice;
  @override
  double? get profitLoss;
  @override
  String get reasoning;
  @override
  TradeOutcome get outcome;
  @override
  @TimestampConverter()
  DateTime get createdAt;

  /// Create a copy of TradeModel
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  _$$TradeModelImplCopyWith<_$TradeModelImpl> get copyWith =>
      throw _privateConstructorUsedError;
}
