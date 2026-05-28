// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'investment_model.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

T _$identity<T>(T value) => value;

final _privateConstructorUsedError = UnsupportedError(
  'It seems like you constructed your class using `MyClass._()`. This constructor is only meant to be used by freezed and you are not supposed to need it nor use it.\nPlease check the documentation here for more information: https://github.com/rrousselGit/freezed#adding-getters-and-methods-to-our-models',
);

InvestmentModel _$InvestmentModelFromJson(Map<String, dynamic> json) {
  return _InvestmentModel.fromJson(json);
}

/// @nodoc
mixin _$InvestmentModel {
  String get id => throw _privateConstructorUsedError;
  AssetType get assetType => throw _privateConstructorUsedError;
  String get name => throw _privateConstructorUsedError;
  String get institution => throw _privateConstructorUsedError;
  double get capitalInvested => throw _privateConstructorUsedError;
  double get currentValue => throw _privateConstructorUsedError;
  String get currency => throw _privateConstructorUsedError;
  @TimestampConverter()
  DateTime get purchaseDate => throw _privateConstructorUsedError;
  double get interestRate => throw _privateConstructorUsedError;
  String get interestRateType => throw _privateConstructorUsedError;
  @NullableTimestampConverter()
  DateTime? get maturityDate => throw _privateConstructorUsedError;
  double get units => throw _privateConstructorUsedError;
  double get pricePerUnit => throw _privateConstructorUsedError;
  double get currentPricePerUnit => throw _privateConstructorUsedError;
  double get dividendsReceived => throw _privateConstructorUsedError;
  String get notes => throw _privateConstructorUsedError;
  bool get isActive => throw _privateConstructorUsedError;
  double get targetAllocationPct => throw _privateConstructorUsedError;
  @NullableTimestampConverter()
  DateTime? get createdAt => throw _privateConstructorUsedError;
  @NullableTimestampConverter()
  DateTime? get updatedAt => throw _privateConstructorUsedError;
  @NullableTimestampConverter()
  DateTime? get lastPriceUpdate => throw _privateConstructorUsedError;
  bool get useLivePricing => throw _privateConstructorUsedError;

  /// Serializes this InvestmentModel to a JSON map.
  Map<String, dynamic> toJson() => throw _privateConstructorUsedError;

  /// Create a copy of InvestmentModel
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  $InvestmentModelCopyWith<InvestmentModel> get copyWith =>
      throw _privateConstructorUsedError;
}

/// @nodoc
abstract class $InvestmentModelCopyWith<$Res> {
  factory $InvestmentModelCopyWith(
    InvestmentModel value,
    $Res Function(InvestmentModel) then,
  ) = _$InvestmentModelCopyWithImpl<$Res, InvestmentModel>;
  @useResult
  $Res call({
    String id,
    AssetType assetType,
    String name,
    String institution,
    double capitalInvested,
    double currentValue,
    String currency,
    @TimestampConverter() DateTime purchaseDate,
    double interestRate,
    String interestRateType,
    @NullableTimestampConverter() DateTime? maturityDate,
    double units,
    double pricePerUnit,
    double currentPricePerUnit,
    double dividendsReceived,
    String notes,
    bool isActive,
    double targetAllocationPct,
    @NullableTimestampConverter() DateTime? createdAt,
    @NullableTimestampConverter() DateTime? updatedAt,
    @NullableTimestampConverter() DateTime? lastPriceUpdate,
    bool useLivePricing,
  });
}

/// @nodoc
class _$InvestmentModelCopyWithImpl<$Res, $Val extends InvestmentModel>
    implements $InvestmentModelCopyWith<$Res> {
  _$InvestmentModelCopyWithImpl(this._value, this._then);

  // ignore: unused_field
  final $Val _value;
  // ignore: unused_field
  final $Res Function($Val) _then;

  /// Create a copy of InvestmentModel
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? id = null,
    Object? assetType = null,
    Object? name = null,
    Object? institution = null,
    Object? capitalInvested = null,
    Object? currentValue = null,
    Object? currency = null,
    Object? purchaseDate = null,
    Object? interestRate = null,
    Object? interestRateType = null,
    Object? maturityDate = freezed,
    Object? units = null,
    Object? pricePerUnit = null,
    Object? currentPricePerUnit = null,
    Object? dividendsReceived = null,
    Object? notes = null,
    Object? isActive = null,
    Object? targetAllocationPct = null,
    Object? createdAt = freezed,
    Object? updatedAt = freezed,
    Object? lastPriceUpdate = freezed,
    Object? useLivePricing = null,
  }) {
    return _then(
      _value.copyWith(
            id: null == id
                ? _value.id
                : id // ignore: cast_nullable_to_non_nullable
                      as String,
            assetType: null == assetType
                ? _value.assetType
                : assetType // ignore: cast_nullable_to_non_nullable
                      as AssetType,
            name: null == name
                ? _value.name
                : name // ignore: cast_nullable_to_non_nullable
                      as String,
            institution: null == institution
                ? _value.institution
                : institution // ignore: cast_nullable_to_non_nullable
                      as String,
            capitalInvested: null == capitalInvested
                ? _value.capitalInvested
                : capitalInvested // ignore: cast_nullable_to_non_nullable
                      as double,
            currentValue: null == currentValue
                ? _value.currentValue
                : currentValue // ignore: cast_nullable_to_non_nullable
                      as double,
            currency: null == currency
                ? _value.currency
                : currency // ignore: cast_nullable_to_non_nullable
                      as String,
            purchaseDate: null == purchaseDate
                ? _value.purchaseDate
                : purchaseDate // ignore: cast_nullable_to_non_nullable
                      as DateTime,
            interestRate: null == interestRate
                ? _value.interestRate
                : interestRate // ignore: cast_nullable_to_non_nullable
                      as double,
            interestRateType: null == interestRateType
                ? _value.interestRateType
                : interestRateType // ignore: cast_nullable_to_non_nullable
                      as String,
            maturityDate: freezed == maturityDate
                ? _value.maturityDate
                : maturityDate // ignore: cast_nullable_to_non_nullable
                      as DateTime?,
            units: null == units
                ? _value.units
                : units // ignore: cast_nullable_to_non_nullable
                      as double,
            pricePerUnit: null == pricePerUnit
                ? _value.pricePerUnit
                : pricePerUnit // ignore: cast_nullable_to_non_nullable
                      as double,
            currentPricePerUnit: null == currentPricePerUnit
                ? _value.currentPricePerUnit
                : currentPricePerUnit // ignore: cast_nullable_to_non_nullable
                      as double,
            dividendsReceived: null == dividendsReceived
                ? _value.dividendsReceived
                : dividendsReceived // ignore: cast_nullable_to_non_nullable
                      as double,
            notes: null == notes
                ? _value.notes
                : notes // ignore: cast_nullable_to_non_nullable
                      as String,
            isActive: null == isActive
                ? _value.isActive
                : isActive // ignore: cast_nullable_to_non_nullable
                      as bool,
            targetAllocationPct: null == targetAllocationPct
                ? _value.targetAllocationPct
                : targetAllocationPct // ignore: cast_nullable_to_non_nullable
                      as double,
            createdAt: freezed == createdAt
                ? _value.createdAt
                : createdAt // ignore: cast_nullable_to_non_nullable
                      as DateTime?,
            updatedAt: freezed == updatedAt
                ? _value.updatedAt
                : updatedAt // ignore: cast_nullable_to_non_nullable
                      as DateTime?,
            lastPriceUpdate: freezed == lastPriceUpdate
                ? _value.lastPriceUpdate
                : lastPriceUpdate // ignore: cast_nullable_to_non_nullable
                      as DateTime?,
            useLivePricing: null == useLivePricing
                ? _value.useLivePricing
                : useLivePricing // ignore: cast_nullable_to_non_nullable
                      as bool,
          )
          as $Val,
    );
  }
}

/// @nodoc
abstract class _$$InvestmentModelImplCopyWith<$Res>
    implements $InvestmentModelCopyWith<$Res> {
  factory _$$InvestmentModelImplCopyWith(
    _$InvestmentModelImpl value,
    $Res Function(_$InvestmentModelImpl) then,
  ) = __$$InvestmentModelImplCopyWithImpl<$Res>;
  @override
  @useResult
  $Res call({
    String id,
    AssetType assetType,
    String name,
    String institution,
    double capitalInvested,
    double currentValue,
    String currency,
    @TimestampConverter() DateTime purchaseDate,
    double interestRate,
    String interestRateType,
    @NullableTimestampConverter() DateTime? maturityDate,
    double units,
    double pricePerUnit,
    double currentPricePerUnit,
    double dividendsReceived,
    String notes,
    bool isActive,
    double targetAllocationPct,
    @NullableTimestampConverter() DateTime? createdAt,
    @NullableTimestampConverter() DateTime? updatedAt,
    @NullableTimestampConverter() DateTime? lastPriceUpdate,
    bool useLivePricing,
  });
}

/// @nodoc
class __$$InvestmentModelImplCopyWithImpl<$Res>
    extends _$InvestmentModelCopyWithImpl<$Res, _$InvestmentModelImpl>
    implements _$$InvestmentModelImplCopyWith<$Res> {
  __$$InvestmentModelImplCopyWithImpl(
    _$InvestmentModelImpl _value,
    $Res Function(_$InvestmentModelImpl) _then,
  ) : super(_value, _then);

  /// Create a copy of InvestmentModel
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? id = null,
    Object? assetType = null,
    Object? name = null,
    Object? institution = null,
    Object? capitalInvested = null,
    Object? currentValue = null,
    Object? currency = null,
    Object? purchaseDate = null,
    Object? interestRate = null,
    Object? interestRateType = null,
    Object? maturityDate = freezed,
    Object? units = null,
    Object? pricePerUnit = null,
    Object? currentPricePerUnit = null,
    Object? dividendsReceived = null,
    Object? notes = null,
    Object? isActive = null,
    Object? targetAllocationPct = null,
    Object? createdAt = freezed,
    Object? updatedAt = freezed,
    Object? lastPriceUpdate = freezed,
    Object? useLivePricing = null,
  }) {
    return _then(
      _$InvestmentModelImpl(
        id: null == id
            ? _value.id
            : id // ignore: cast_nullable_to_non_nullable
                  as String,
        assetType: null == assetType
            ? _value.assetType
            : assetType // ignore: cast_nullable_to_non_nullable
                  as AssetType,
        name: null == name
            ? _value.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String,
        institution: null == institution
            ? _value.institution
            : institution // ignore: cast_nullable_to_non_nullable
                  as String,
        capitalInvested: null == capitalInvested
            ? _value.capitalInvested
            : capitalInvested // ignore: cast_nullable_to_non_nullable
                  as double,
        currentValue: null == currentValue
            ? _value.currentValue
            : currentValue // ignore: cast_nullable_to_non_nullable
                  as double,
        currency: null == currency
            ? _value.currency
            : currency // ignore: cast_nullable_to_non_nullable
                  as String,
        purchaseDate: null == purchaseDate
            ? _value.purchaseDate
            : purchaseDate // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        interestRate: null == interestRate
            ? _value.interestRate
            : interestRate // ignore: cast_nullable_to_non_nullable
                  as double,
        interestRateType: null == interestRateType
            ? _value.interestRateType
            : interestRateType // ignore: cast_nullable_to_non_nullable
                  as String,
        maturityDate: freezed == maturityDate
            ? _value.maturityDate
            : maturityDate // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
        units: null == units
            ? _value.units
            : units // ignore: cast_nullable_to_non_nullable
                  as double,
        pricePerUnit: null == pricePerUnit
            ? _value.pricePerUnit
            : pricePerUnit // ignore: cast_nullable_to_non_nullable
                  as double,
        currentPricePerUnit: null == currentPricePerUnit
            ? _value.currentPricePerUnit
            : currentPricePerUnit // ignore: cast_nullable_to_non_nullable
                  as double,
        dividendsReceived: null == dividendsReceived
            ? _value.dividendsReceived
            : dividendsReceived // ignore: cast_nullable_to_non_nullable
                  as double,
        notes: null == notes
            ? _value.notes
            : notes // ignore: cast_nullable_to_non_nullable
                  as String,
        isActive: null == isActive
            ? _value.isActive
            : isActive // ignore: cast_nullable_to_non_nullable
                  as bool,
        targetAllocationPct: null == targetAllocationPct
            ? _value.targetAllocationPct
            : targetAllocationPct // ignore: cast_nullable_to_non_nullable
                  as double,
        createdAt: freezed == createdAt
            ? _value.createdAt
            : createdAt // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
        updatedAt: freezed == updatedAt
            ? _value.updatedAt
            : updatedAt // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
        lastPriceUpdate: freezed == lastPriceUpdate
            ? _value.lastPriceUpdate
            : lastPriceUpdate // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
        useLivePricing: null == useLivePricing
            ? _value.useLivePricing
            : useLivePricing // ignore: cast_nullable_to_non_nullable
                  as bool,
      ),
    );
  }
}

/// @nodoc
@JsonSerializable()
class _$InvestmentModelImpl extends _InvestmentModel {
  const _$InvestmentModelImpl({
    required this.id,
    required this.assetType,
    required this.name,
    required this.institution,
    required this.capitalInvested,
    required this.currentValue,
    required this.currency,
    @TimestampConverter() required this.purchaseDate,
    this.interestRate = 0.0,
    this.interestRateType = 'annual',
    @NullableTimestampConverter() this.maturityDate,
    this.units = 0.0,
    this.pricePerUnit = 0.0,
    this.currentPricePerUnit = 0.0,
    this.dividendsReceived = 0.0,
    this.notes = '',
    this.isActive = true,
    this.targetAllocationPct = 0.0,
    @NullableTimestampConverter() this.createdAt,
    @NullableTimestampConverter() this.updatedAt,
    @NullableTimestampConverter() this.lastPriceUpdate,
    this.useLivePricing = false,
  }) : super._();

  factory _$InvestmentModelImpl.fromJson(Map<String, dynamic> json) =>
      _$$InvestmentModelImplFromJson(json);

  @override
  final String id;
  @override
  final AssetType assetType;
  @override
  final String name;
  @override
  final String institution;
  @override
  final double capitalInvested;
  @override
  final double currentValue;
  @override
  final String currency;
  @override
  @TimestampConverter()
  final DateTime purchaseDate;
  @override
  @JsonKey()
  final double interestRate;
  @override
  @JsonKey()
  final String interestRateType;
  @override
  @NullableTimestampConverter()
  final DateTime? maturityDate;
  @override
  @JsonKey()
  final double units;
  @override
  @JsonKey()
  final double pricePerUnit;
  @override
  @JsonKey()
  final double currentPricePerUnit;
  @override
  @JsonKey()
  final double dividendsReceived;
  @override
  @JsonKey()
  final String notes;
  @override
  @JsonKey()
  final bool isActive;
  @override
  @JsonKey()
  final double targetAllocationPct;
  @override
  @NullableTimestampConverter()
  final DateTime? createdAt;
  @override
  @NullableTimestampConverter()
  final DateTime? updatedAt;
  @override
  @NullableTimestampConverter()
  final DateTime? lastPriceUpdate;
  @override
  @JsonKey()
  final bool useLivePricing;

  @override
  String toString() {
    return 'InvestmentModel(id: $id, assetType: $assetType, name: $name, institution: $institution, capitalInvested: $capitalInvested, currentValue: $currentValue, currency: $currency, purchaseDate: $purchaseDate, interestRate: $interestRate, interestRateType: $interestRateType, maturityDate: $maturityDate, units: $units, pricePerUnit: $pricePerUnit, currentPricePerUnit: $currentPricePerUnit, dividendsReceived: $dividendsReceived, notes: $notes, isActive: $isActive, targetAllocationPct: $targetAllocationPct, createdAt: $createdAt, updatedAt: $updatedAt, lastPriceUpdate: $lastPriceUpdate, useLivePricing: $useLivePricing)';
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _$InvestmentModelImpl &&
            (identical(other.id, id) || other.id == id) &&
            (identical(other.assetType, assetType) ||
                other.assetType == assetType) &&
            (identical(other.name, name) || other.name == name) &&
            (identical(other.institution, institution) ||
                other.institution == institution) &&
            (identical(other.capitalInvested, capitalInvested) ||
                other.capitalInvested == capitalInvested) &&
            (identical(other.currentValue, currentValue) ||
                other.currentValue == currentValue) &&
            (identical(other.currency, currency) ||
                other.currency == currency) &&
            (identical(other.purchaseDate, purchaseDate) ||
                other.purchaseDate == purchaseDate) &&
            (identical(other.interestRate, interestRate) ||
                other.interestRate == interestRate) &&
            (identical(other.interestRateType, interestRateType) ||
                other.interestRateType == interestRateType) &&
            (identical(other.maturityDate, maturityDate) ||
                other.maturityDate == maturityDate) &&
            (identical(other.units, units) || other.units == units) &&
            (identical(other.pricePerUnit, pricePerUnit) ||
                other.pricePerUnit == pricePerUnit) &&
            (identical(other.currentPricePerUnit, currentPricePerUnit) ||
                other.currentPricePerUnit == currentPricePerUnit) &&
            (identical(other.dividendsReceived, dividendsReceived) ||
                other.dividendsReceived == dividendsReceived) &&
            (identical(other.notes, notes) || other.notes == notes) &&
            (identical(other.isActive, isActive) ||
                other.isActive == isActive) &&
            (identical(other.targetAllocationPct, targetAllocationPct) ||
                other.targetAllocationPct == targetAllocationPct) &&
            (identical(other.createdAt, createdAt) ||
                other.createdAt == createdAt) &&
            (identical(other.updatedAt, updatedAt) ||
                other.updatedAt == updatedAt) &&
            (identical(other.lastPriceUpdate, lastPriceUpdate) ||
                other.lastPriceUpdate == lastPriceUpdate) &&
            (identical(other.useLivePricing, useLivePricing) ||
                other.useLivePricing == useLivePricing));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode => Object.hashAll([
    runtimeType,
    id,
    assetType,
    name,
    institution,
    capitalInvested,
    currentValue,
    currency,
    purchaseDate,
    interestRate,
    interestRateType,
    maturityDate,
    units,
    pricePerUnit,
    currentPricePerUnit,
    dividendsReceived,
    notes,
    isActive,
    targetAllocationPct,
    createdAt,
    updatedAt,
    lastPriceUpdate,
    useLivePricing,
  ]);

  /// Create a copy of InvestmentModel
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  @pragma('vm:prefer-inline')
  _$$InvestmentModelImplCopyWith<_$InvestmentModelImpl> get copyWith =>
      __$$InvestmentModelImplCopyWithImpl<_$InvestmentModelImpl>(
        this,
        _$identity,
      );

  @override
  Map<String, dynamic> toJson() {
    return _$$InvestmentModelImplToJson(this);
  }
}

abstract class _InvestmentModel extends InvestmentModel {
  const factory _InvestmentModel({
    required final String id,
    required final AssetType assetType,
    required final String name,
    required final String institution,
    required final double capitalInvested,
    required final double currentValue,
    required final String currency,
    @TimestampConverter() required final DateTime purchaseDate,
    final double interestRate,
    final String interestRateType,
    @NullableTimestampConverter() final DateTime? maturityDate,
    final double units,
    final double pricePerUnit,
    final double currentPricePerUnit,
    final double dividendsReceived,
    final String notes,
    final bool isActive,
    final double targetAllocationPct,
    @NullableTimestampConverter() final DateTime? createdAt,
    @NullableTimestampConverter() final DateTime? updatedAt,
    @NullableTimestampConverter() final DateTime? lastPriceUpdate,
    final bool useLivePricing,
  }) = _$InvestmentModelImpl;
  const _InvestmentModel._() : super._();

  factory _InvestmentModel.fromJson(Map<String, dynamic> json) =
      _$InvestmentModelImpl.fromJson;

  @override
  String get id;
  @override
  AssetType get assetType;
  @override
  String get name;
  @override
  String get institution;
  @override
  double get capitalInvested;
  @override
  double get currentValue;
  @override
  String get currency;
  @override
  @TimestampConverter()
  DateTime get purchaseDate;
  @override
  double get interestRate;
  @override
  String get interestRateType;
  @override
  @NullableTimestampConverter()
  DateTime? get maturityDate;
  @override
  double get units;
  @override
  double get pricePerUnit;
  @override
  double get currentPricePerUnit;
  @override
  double get dividendsReceived;
  @override
  String get notes;
  @override
  bool get isActive;
  @override
  double get targetAllocationPct;
  @override
  @NullableTimestampConverter()
  DateTime? get createdAt;
  @override
  @NullableTimestampConverter()
  DateTime? get updatedAt;
  @override
  @NullableTimestampConverter()
  DateTime? get lastPriceUpdate;
  @override
  bool get useLivePricing;

  /// Create a copy of InvestmentModel
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  _$$InvestmentModelImplCopyWith<_$InvestmentModelImpl> get copyWith =>
      throw _privateConstructorUsedError;
}
