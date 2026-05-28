// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'income_entry_model.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

T _$identity<T>(T value) => value;

final _privateConstructorUsedError = UnsupportedError(
  'It seems like you constructed your class using `MyClass._()`. This constructor is only meant to be used by freezed and you are not supposed to need it nor use it.\nPlease check the documentation here for more information: https://github.com/rrousselGit/freezed#adding-getters-and-methods-to-our-models',
);

IncomeEntryModel _$IncomeEntryModelFromJson(Map<String, dynamic> json) {
  return _IncomeEntryModel.fromJson(json);
}

/// @nodoc
mixin _$IncomeEntryModel {
  String get id => throw _privateConstructorUsedError;
  double get amount => throw _privateConstructorUsedError;
  String get currency => throw _privateConstructorUsedError;
  IncomeSource get source => throw _privateConstructorUsedError;
  String get description => throw _privateConstructorUsedError;
  @TimestampConverter()
  DateTime get date => throw _privateConstructorUsedError;
  String? get allocationId => throw _privateConstructorUsedError;
  bool get isAllocated => throw _privateConstructorUsedError;
  @TimestampConverter()
  DateTime get createdAt => throw _privateConstructorUsedError;

  /// Serializes this IncomeEntryModel to a JSON map.
  Map<String, dynamic> toJson() => throw _privateConstructorUsedError;

  /// Create a copy of IncomeEntryModel
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  $IncomeEntryModelCopyWith<IncomeEntryModel> get copyWith =>
      throw _privateConstructorUsedError;
}

/// @nodoc
abstract class $IncomeEntryModelCopyWith<$Res> {
  factory $IncomeEntryModelCopyWith(
    IncomeEntryModel value,
    $Res Function(IncomeEntryModel) then,
  ) = _$IncomeEntryModelCopyWithImpl<$Res, IncomeEntryModel>;
  @useResult
  $Res call({
    String id,
    double amount,
    String currency,
    IncomeSource source,
    String description,
    @TimestampConverter() DateTime date,
    String? allocationId,
    bool isAllocated,
    @TimestampConverter() DateTime createdAt,
  });
}

/// @nodoc
class _$IncomeEntryModelCopyWithImpl<$Res, $Val extends IncomeEntryModel>
    implements $IncomeEntryModelCopyWith<$Res> {
  _$IncomeEntryModelCopyWithImpl(this._value, this._then);

  // ignore: unused_field
  final $Val _value;
  // ignore: unused_field
  final $Res Function($Val) _then;

  /// Create a copy of IncomeEntryModel
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? id = null,
    Object? amount = null,
    Object? currency = null,
    Object? source = null,
    Object? description = null,
    Object? date = null,
    Object? allocationId = freezed,
    Object? isAllocated = null,
    Object? createdAt = null,
  }) {
    return _then(
      _value.copyWith(
            id: null == id
                ? _value.id
                : id // ignore: cast_nullable_to_non_nullable
                      as String,
            amount: null == amount
                ? _value.amount
                : amount // ignore: cast_nullable_to_non_nullable
                      as double,
            currency: null == currency
                ? _value.currency
                : currency // ignore: cast_nullable_to_non_nullable
                      as String,
            source: null == source
                ? _value.source
                : source // ignore: cast_nullable_to_non_nullable
                      as IncomeSource,
            description: null == description
                ? _value.description
                : description // ignore: cast_nullable_to_non_nullable
                      as String,
            date: null == date
                ? _value.date
                : date // ignore: cast_nullable_to_non_nullable
                      as DateTime,
            allocationId: freezed == allocationId
                ? _value.allocationId
                : allocationId // ignore: cast_nullable_to_non_nullable
                      as String?,
            isAllocated: null == isAllocated
                ? _value.isAllocated
                : isAllocated // ignore: cast_nullable_to_non_nullable
                      as bool,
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
abstract class _$$IncomeEntryModelImplCopyWith<$Res>
    implements $IncomeEntryModelCopyWith<$Res> {
  factory _$$IncomeEntryModelImplCopyWith(
    _$IncomeEntryModelImpl value,
    $Res Function(_$IncomeEntryModelImpl) then,
  ) = __$$IncomeEntryModelImplCopyWithImpl<$Res>;
  @override
  @useResult
  $Res call({
    String id,
    double amount,
    String currency,
    IncomeSource source,
    String description,
    @TimestampConverter() DateTime date,
    String? allocationId,
    bool isAllocated,
    @TimestampConverter() DateTime createdAt,
  });
}

/// @nodoc
class __$$IncomeEntryModelImplCopyWithImpl<$Res>
    extends _$IncomeEntryModelCopyWithImpl<$Res, _$IncomeEntryModelImpl>
    implements _$$IncomeEntryModelImplCopyWith<$Res> {
  __$$IncomeEntryModelImplCopyWithImpl(
    _$IncomeEntryModelImpl _value,
    $Res Function(_$IncomeEntryModelImpl) _then,
  ) : super(_value, _then);

  /// Create a copy of IncomeEntryModel
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? id = null,
    Object? amount = null,
    Object? currency = null,
    Object? source = null,
    Object? description = null,
    Object? date = null,
    Object? allocationId = freezed,
    Object? isAllocated = null,
    Object? createdAt = null,
  }) {
    return _then(
      _$IncomeEntryModelImpl(
        id: null == id
            ? _value.id
            : id // ignore: cast_nullable_to_non_nullable
                  as String,
        amount: null == amount
            ? _value.amount
            : amount // ignore: cast_nullable_to_non_nullable
                  as double,
        currency: null == currency
            ? _value.currency
            : currency // ignore: cast_nullable_to_non_nullable
                  as String,
        source: null == source
            ? _value.source
            : source // ignore: cast_nullable_to_non_nullable
                  as IncomeSource,
        description: null == description
            ? _value.description
            : description // ignore: cast_nullable_to_non_nullable
                  as String,
        date: null == date
            ? _value.date
            : date // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        allocationId: freezed == allocationId
            ? _value.allocationId
            : allocationId // ignore: cast_nullable_to_non_nullable
                  as String?,
        isAllocated: null == isAllocated
            ? _value.isAllocated
            : isAllocated // ignore: cast_nullable_to_non_nullable
                  as bool,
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
class _$IncomeEntryModelImpl implements _IncomeEntryModel {
  const _$IncomeEntryModelImpl({
    required this.id,
    required this.amount,
    this.currency = 'UGX',
    this.source = IncomeSource.other,
    this.description = '',
    @TimestampConverter() required this.date,
    this.allocationId,
    this.isAllocated = false,
    @TimestampConverter() required this.createdAt,
  });

  factory _$IncomeEntryModelImpl.fromJson(Map<String, dynamic> json) =>
      _$$IncomeEntryModelImplFromJson(json);

  @override
  final String id;
  @override
  final double amount;
  @override
  @JsonKey()
  final String currency;
  @override
  @JsonKey()
  final IncomeSource source;
  @override
  @JsonKey()
  final String description;
  @override
  @TimestampConverter()
  final DateTime date;
  @override
  final String? allocationId;
  @override
  @JsonKey()
  final bool isAllocated;
  @override
  @TimestampConverter()
  final DateTime createdAt;

  @override
  String toString() {
    return 'IncomeEntryModel(id: $id, amount: $amount, currency: $currency, source: $source, description: $description, date: $date, allocationId: $allocationId, isAllocated: $isAllocated, createdAt: $createdAt)';
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _$IncomeEntryModelImpl &&
            (identical(other.id, id) || other.id == id) &&
            (identical(other.amount, amount) || other.amount == amount) &&
            (identical(other.currency, currency) ||
                other.currency == currency) &&
            (identical(other.source, source) || other.source == source) &&
            (identical(other.description, description) ||
                other.description == description) &&
            (identical(other.date, date) || other.date == date) &&
            (identical(other.allocationId, allocationId) ||
                other.allocationId == allocationId) &&
            (identical(other.isAllocated, isAllocated) ||
                other.isAllocated == isAllocated) &&
            (identical(other.createdAt, createdAt) ||
                other.createdAt == createdAt));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode => Object.hash(
    runtimeType,
    id,
    amount,
    currency,
    source,
    description,
    date,
    allocationId,
    isAllocated,
    createdAt,
  );

  /// Create a copy of IncomeEntryModel
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  @pragma('vm:prefer-inline')
  _$$IncomeEntryModelImplCopyWith<_$IncomeEntryModelImpl> get copyWith =>
      __$$IncomeEntryModelImplCopyWithImpl<_$IncomeEntryModelImpl>(
        this,
        _$identity,
      );

  @override
  Map<String, dynamic> toJson() {
    return _$$IncomeEntryModelImplToJson(this);
  }
}

abstract class _IncomeEntryModel implements IncomeEntryModel {
  const factory _IncomeEntryModel({
    required final String id,
    required final double amount,
    final String currency,
    final IncomeSource source,
    final String description,
    @TimestampConverter() required final DateTime date,
    final String? allocationId,
    final bool isAllocated,
    @TimestampConverter() required final DateTime createdAt,
  }) = _$IncomeEntryModelImpl;

  factory _IncomeEntryModel.fromJson(Map<String, dynamic> json) =
      _$IncomeEntryModelImpl.fromJson;

  @override
  String get id;
  @override
  double get amount;
  @override
  String get currency;
  @override
  IncomeSource get source;
  @override
  String get description;
  @override
  @TimestampConverter()
  DateTime get date;
  @override
  String? get allocationId;
  @override
  bool get isAllocated;
  @override
  @TimestampConverter()
  DateTime get createdAt;

  /// Create a copy of IncomeEntryModel
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  _$$IncomeEntryModelImplCopyWith<_$IncomeEntryModelImpl> get copyWith =>
      throw _privateConstructorUsedError;
}
