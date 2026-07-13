// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'bill_model.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

T _$identity<T>(T value) => value;

final _privateConstructorUsedError = UnsupportedError(
  'It seems like you constructed your class using `MyClass._()`. This constructor is only meant to be used by freezed and you are not supposed to need it nor use it.\nPlease check the documentation here for more information: https://github.com/rrousselGit/freezed#adding-getters-and-methods-to-our-models',
);

BillModel _$BillModelFromJson(Map<String, dynamic> json) {
  return _BillModel.fromJson(json);
}

/// @nodoc
mixin _$BillModel {
  String get id => throw _privateConstructorUsedError;
  String get name => throw _privateConstructorUsedError;
  double get amount => throw _privateConstructorUsedError;
  String get currency => throw _privateConstructorUsedError;
  BillFrequency get frequency => throw _privateConstructorUsedError;
  @TimestampConverter()
  DateTime get nextDueDate => throw _privateConstructorUsedError;
  BillCategory get category => throw _privateConstructorUsedError;
  bool get isPaid => throw _privateConstructorUsedError;
  bool get autoPay => throw _privateConstructorUsedError;
  double get allocatedAmount => throw _privateConstructorUsedError;
  int get reminderDaysBefore => throw _privateConstructorUsedError;
  String get notes => throw _privateConstructorUsedError;
  @TimestampConverter()
  DateTime get createdAt => throw _privateConstructorUsedError;
  @TimestampConverter()
  DateTime get updatedAt => throw _privateConstructorUsedError; // Verification layer
  @_VerificationStateConverter()
  VerificationState get verificationState => throw _privateConstructorUsedError;
  String? get verifiedEvidenceId => throw _privateConstructorUsedError;
  @TimestampConverter()
  DateTime? get verifiedAt => throw _privateConstructorUsedError;
  List<String> get expectedCounterparties => throw _privateConstructorUsedError;
  String? get paymentMethodHint => throw _privateConstructorUsedError;

  /// Serializes this BillModel to a JSON map.
  Map<String, dynamic> toJson() => throw _privateConstructorUsedError;

  /// Create a copy of BillModel
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  $BillModelCopyWith<BillModel> get copyWith =>
      throw _privateConstructorUsedError;
}

/// @nodoc
abstract class $BillModelCopyWith<$Res> {
  factory $BillModelCopyWith(BillModel value, $Res Function(BillModel) then) =
      _$BillModelCopyWithImpl<$Res, BillModel>;
  @useResult
  $Res call({
    String id,
    String name,
    double amount,
    String currency,
    BillFrequency frequency,
    @TimestampConverter() DateTime nextDueDate,
    BillCategory category,
    bool isPaid,
    bool autoPay,
    double allocatedAmount,
    int reminderDaysBefore,
    String notes,
    @TimestampConverter() DateTime createdAt,
    @TimestampConverter() DateTime updatedAt,
    @_VerificationStateConverter() VerificationState verificationState,
    String? verifiedEvidenceId,
    @TimestampConverter() DateTime? verifiedAt,
    List<String> expectedCounterparties,
    String? paymentMethodHint,
  });
}

/// @nodoc
class _$BillModelCopyWithImpl<$Res, $Val extends BillModel>
    implements $BillModelCopyWith<$Res> {
  _$BillModelCopyWithImpl(this._value, this._then);

  // ignore: unused_field
  final $Val _value;
  // ignore: unused_field
  final $Res Function($Val) _then;

  /// Create a copy of BillModel
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? id = null,
    Object? name = null,
    Object? amount = null,
    Object? currency = null,
    Object? frequency = null,
    Object? nextDueDate = null,
    Object? category = null,
    Object? isPaid = null,
    Object? autoPay = null,
    Object? allocatedAmount = null,
    Object? reminderDaysBefore = null,
    Object? notes = null,
    Object? createdAt = null,
    Object? updatedAt = null,
    Object? verificationState = null,
    Object? verifiedEvidenceId = freezed,
    Object? verifiedAt = freezed,
    Object? expectedCounterparties = null,
    Object? paymentMethodHint = freezed,
  }) {
    return _then(
      _value.copyWith(
            id: null == id
                ? _value.id
                : id // ignore: cast_nullable_to_non_nullable
                      as String,
            name: null == name
                ? _value.name
                : name // ignore: cast_nullable_to_non_nullable
                      as String,
            amount: null == amount
                ? _value.amount
                : amount // ignore: cast_nullable_to_non_nullable
                      as double,
            currency: null == currency
                ? _value.currency
                : currency // ignore: cast_nullable_to_non_nullable
                      as String,
            frequency: null == frequency
                ? _value.frequency
                : frequency // ignore: cast_nullable_to_non_nullable
                      as BillFrequency,
            nextDueDate: null == nextDueDate
                ? _value.nextDueDate
                : nextDueDate // ignore: cast_nullable_to_non_nullable
                      as DateTime,
            category: null == category
                ? _value.category
                : category // ignore: cast_nullable_to_non_nullable
                      as BillCategory,
            isPaid: null == isPaid
                ? _value.isPaid
                : isPaid // ignore: cast_nullable_to_non_nullable
                      as bool,
            autoPay: null == autoPay
                ? _value.autoPay
                : autoPay // ignore: cast_nullable_to_non_nullable
                      as bool,
            allocatedAmount: null == allocatedAmount
                ? _value.allocatedAmount
                : allocatedAmount // ignore: cast_nullable_to_non_nullable
                      as double,
            reminderDaysBefore: null == reminderDaysBefore
                ? _value.reminderDaysBefore
                : reminderDaysBefore // ignore: cast_nullable_to_non_nullable
                      as int,
            notes: null == notes
                ? _value.notes
                : notes // ignore: cast_nullable_to_non_nullable
                      as String,
            createdAt: null == createdAt
                ? _value.createdAt
                : createdAt // ignore: cast_nullable_to_non_nullable
                      as DateTime,
            updatedAt: null == updatedAt
                ? _value.updatedAt
                : updatedAt // ignore: cast_nullable_to_non_nullable
                      as DateTime,
            verificationState: null == verificationState
                ? _value.verificationState
                : verificationState // ignore: cast_nullable_to_non_nullable
                      as VerificationState,
            verifiedEvidenceId: freezed == verifiedEvidenceId
                ? _value.verifiedEvidenceId
                : verifiedEvidenceId // ignore: cast_nullable_to_non_nullable
                      as String?,
            verifiedAt: freezed == verifiedAt
                ? _value.verifiedAt
                : verifiedAt // ignore: cast_nullable_to_non_nullable
                      as DateTime?,
            expectedCounterparties: null == expectedCounterparties
                ? _value.expectedCounterparties
                : expectedCounterparties // ignore: cast_nullable_to_non_nullable
                      as List<String>,
            paymentMethodHint: freezed == paymentMethodHint
                ? _value.paymentMethodHint
                : paymentMethodHint // ignore: cast_nullable_to_non_nullable
                      as String?,
          )
          as $Val,
    );
  }
}

/// @nodoc
abstract class _$$BillModelImplCopyWith<$Res>
    implements $BillModelCopyWith<$Res> {
  factory _$$BillModelImplCopyWith(
    _$BillModelImpl value,
    $Res Function(_$BillModelImpl) then,
  ) = __$$BillModelImplCopyWithImpl<$Res>;
  @override
  @useResult
  $Res call({
    String id,
    String name,
    double amount,
    String currency,
    BillFrequency frequency,
    @TimestampConverter() DateTime nextDueDate,
    BillCategory category,
    bool isPaid,
    bool autoPay,
    double allocatedAmount,
    int reminderDaysBefore,
    String notes,
    @TimestampConverter() DateTime createdAt,
    @TimestampConverter() DateTime updatedAt,
    @_VerificationStateConverter() VerificationState verificationState,
    String? verifiedEvidenceId,
    @TimestampConverter() DateTime? verifiedAt,
    List<String> expectedCounterparties,
    String? paymentMethodHint,
  });
}

/// @nodoc
class __$$BillModelImplCopyWithImpl<$Res>
    extends _$BillModelCopyWithImpl<$Res, _$BillModelImpl>
    implements _$$BillModelImplCopyWith<$Res> {
  __$$BillModelImplCopyWithImpl(
    _$BillModelImpl _value,
    $Res Function(_$BillModelImpl) _then,
  ) : super(_value, _then);

  /// Create a copy of BillModel
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? id = null,
    Object? name = null,
    Object? amount = null,
    Object? currency = null,
    Object? frequency = null,
    Object? nextDueDate = null,
    Object? category = null,
    Object? isPaid = null,
    Object? autoPay = null,
    Object? allocatedAmount = null,
    Object? reminderDaysBefore = null,
    Object? notes = null,
    Object? createdAt = null,
    Object? updatedAt = null,
    Object? verificationState = null,
    Object? verifiedEvidenceId = freezed,
    Object? verifiedAt = freezed,
    Object? expectedCounterparties = null,
    Object? paymentMethodHint = freezed,
  }) {
    return _then(
      _$BillModelImpl(
        id: null == id
            ? _value.id
            : id // ignore: cast_nullable_to_non_nullable
                  as String,
        name: null == name
            ? _value.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String,
        amount: null == amount
            ? _value.amount
            : amount // ignore: cast_nullable_to_non_nullable
                  as double,
        currency: null == currency
            ? _value.currency
            : currency // ignore: cast_nullable_to_non_nullable
                  as String,
        frequency: null == frequency
            ? _value.frequency
            : frequency // ignore: cast_nullable_to_non_nullable
                  as BillFrequency,
        nextDueDate: null == nextDueDate
            ? _value.nextDueDate
            : nextDueDate // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        category: null == category
            ? _value.category
            : category // ignore: cast_nullable_to_non_nullable
                  as BillCategory,
        isPaid: null == isPaid
            ? _value.isPaid
            : isPaid // ignore: cast_nullable_to_non_nullable
                  as bool,
        autoPay: null == autoPay
            ? _value.autoPay
            : autoPay // ignore: cast_nullable_to_non_nullable
                  as bool,
        allocatedAmount: null == allocatedAmount
            ? _value.allocatedAmount
            : allocatedAmount // ignore: cast_nullable_to_non_nullable
                  as double,
        reminderDaysBefore: null == reminderDaysBefore
            ? _value.reminderDaysBefore
            : reminderDaysBefore // ignore: cast_nullable_to_non_nullable
                  as int,
        notes: null == notes
            ? _value.notes
            : notes // ignore: cast_nullable_to_non_nullable
                  as String,
        createdAt: null == createdAt
            ? _value.createdAt
            : createdAt // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        updatedAt: null == updatedAt
            ? _value.updatedAt
            : updatedAt // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        verificationState: null == verificationState
            ? _value.verificationState
            : verificationState // ignore: cast_nullable_to_non_nullable
                  as VerificationState,
        verifiedEvidenceId: freezed == verifiedEvidenceId
            ? _value.verifiedEvidenceId
            : verifiedEvidenceId // ignore: cast_nullable_to_non_nullable
                  as String?,
        verifiedAt: freezed == verifiedAt
            ? _value.verifiedAt
            : verifiedAt // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
        expectedCounterparties: null == expectedCounterparties
            ? _value._expectedCounterparties
            : expectedCounterparties // ignore: cast_nullable_to_non_nullable
                  as List<String>,
        paymentMethodHint: freezed == paymentMethodHint
            ? _value.paymentMethodHint
            : paymentMethodHint // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// @nodoc
@JsonSerializable()
class _$BillModelImpl extends _BillModel {
  const _$BillModelImpl({
    required this.id,
    required this.name,
    required this.amount,
    this.currency = 'UGX',
    this.frequency = BillFrequency.monthly,
    @TimestampConverter() required this.nextDueDate,
    this.category = BillCategory.other,
    this.isPaid = false,
    this.autoPay = false,
    this.allocatedAmount = 0.0,
    this.reminderDaysBefore = 3,
    this.notes = '',
    @TimestampConverter() required this.createdAt,
    @TimestampConverter() required this.updatedAt,
    @_VerificationStateConverter()
    this.verificationState = VerificationState.attested,
    this.verifiedEvidenceId,
    @TimestampConverter() this.verifiedAt,
    final List<String> expectedCounterparties = const [],
    this.paymentMethodHint,
  }) : _expectedCounterparties = expectedCounterparties,
       super._();

  factory _$BillModelImpl.fromJson(Map<String, dynamic> json) =>
      _$$BillModelImplFromJson(json);

  @override
  final String id;
  @override
  final String name;
  @override
  final double amount;
  @override
  @JsonKey()
  final String currency;
  @override
  @JsonKey()
  final BillFrequency frequency;
  @override
  @TimestampConverter()
  final DateTime nextDueDate;
  @override
  @JsonKey()
  final BillCategory category;
  @override
  @JsonKey()
  final bool isPaid;
  @override
  @JsonKey()
  final bool autoPay;
  @override
  @JsonKey()
  final double allocatedAmount;
  @override
  @JsonKey()
  final int reminderDaysBefore;
  @override
  @JsonKey()
  final String notes;
  @override
  @TimestampConverter()
  final DateTime createdAt;
  @override
  @TimestampConverter()
  final DateTime updatedAt;
  // Verification layer
  @override
  @JsonKey()
  @_VerificationStateConverter()
  final VerificationState verificationState;
  @override
  final String? verifiedEvidenceId;
  @override
  @TimestampConverter()
  final DateTime? verifiedAt;
  final List<String> _expectedCounterparties;
  @override
  @JsonKey()
  List<String> get expectedCounterparties {
    if (_expectedCounterparties is EqualUnmodifiableListView)
      return _expectedCounterparties;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_expectedCounterparties);
  }

  @override
  final String? paymentMethodHint;

  @override
  String toString() {
    return 'BillModel(id: $id, name: $name, amount: $amount, currency: $currency, frequency: $frequency, nextDueDate: $nextDueDate, category: $category, isPaid: $isPaid, autoPay: $autoPay, allocatedAmount: $allocatedAmount, reminderDaysBefore: $reminderDaysBefore, notes: $notes, createdAt: $createdAt, updatedAt: $updatedAt, verificationState: $verificationState, verifiedEvidenceId: $verifiedEvidenceId, verifiedAt: $verifiedAt, expectedCounterparties: $expectedCounterparties, paymentMethodHint: $paymentMethodHint)';
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _$BillModelImpl &&
            (identical(other.id, id) || other.id == id) &&
            (identical(other.name, name) || other.name == name) &&
            (identical(other.amount, amount) || other.amount == amount) &&
            (identical(other.currency, currency) ||
                other.currency == currency) &&
            (identical(other.frequency, frequency) ||
                other.frequency == frequency) &&
            (identical(other.nextDueDate, nextDueDate) ||
                other.nextDueDate == nextDueDate) &&
            (identical(other.category, category) ||
                other.category == category) &&
            (identical(other.isPaid, isPaid) || other.isPaid == isPaid) &&
            (identical(other.autoPay, autoPay) || other.autoPay == autoPay) &&
            (identical(other.allocatedAmount, allocatedAmount) ||
                other.allocatedAmount == allocatedAmount) &&
            (identical(other.reminderDaysBefore, reminderDaysBefore) ||
                other.reminderDaysBefore == reminderDaysBefore) &&
            (identical(other.notes, notes) || other.notes == notes) &&
            (identical(other.createdAt, createdAt) ||
                other.createdAt == createdAt) &&
            (identical(other.updatedAt, updatedAt) ||
                other.updatedAt == updatedAt) &&
            (identical(other.verificationState, verificationState) ||
                other.verificationState == verificationState) &&
            (identical(other.verifiedEvidenceId, verifiedEvidenceId) ||
                other.verifiedEvidenceId == verifiedEvidenceId) &&
            (identical(other.verifiedAt, verifiedAt) ||
                other.verifiedAt == verifiedAt) &&
            const DeepCollectionEquality().equals(
              other._expectedCounterparties,
              _expectedCounterparties,
            ) &&
            (identical(other.paymentMethodHint, paymentMethodHint) ||
                other.paymentMethodHint == paymentMethodHint));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode => Object.hashAll([
    runtimeType,
    id,
    name,
    amount,
    currency,
    frequency,
    nextDueDate,
    category,
    isPaid,
    autoPay,
    allocatedAmount,
    reminderDaysBefore,
    notes,
    createdAt,
    updatedAt,
    verificationState,
    verifiedEvidenceId,
    verifiedAt,
    const DeepCollectionEquality().hash(_expectedCounterparties),
    paymentMethodHint,
  ]);

  /// Create a copy of BillModel
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  @pragma('vm:prefer-inline')
  _$$BillModelImplCopyWith<_$BillModelImpl> get copyWith =>
      __$$BillModelImplCopyWithImpl<_$BillModelImpl>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$$BillModelImplToJson(this);
  }
}

abstract class _BillModel extends BillModel {
  const factory _BillModel({
    required final String id,
    required final String name,
    required final double amount,
    final String currency,
    final BillFrequency frequency,
    @TimestampConverter() required final DateTime nextDueDate,
    final BillCategory category,
    final bool isPaid,
    final bool autoPay,
    final double allocatedAmount,
    final int reminderDaysBefore,
    final String notes,
    @TimestampConverter() required final DateTime createdAt,
    @TimestampConverter() required final DateTime updatedAt,
    @_VerificationStateConverter() final VerificationState verificationState,
    final String? verifiedEvidenceId,
    @TimestampConverter() final DateTime? verifiedAt,
    final List<String> expectedCounterparties,
    final String? paymentMethodHint,
  }) = _$BillModelImpl;
  const _BillModel._() : super._();

  factory _BillModel.fromJson(Map<String, dynamic> json) =
      _$BillModelImpl.fromJson;

  @override
  String get id;
  @override
  String get name;
  @override
  double get amount;
  @override
  String get currency;
  @override
  BillFrequency get frequency;
  @override
  @TimestampConverter()
  DateTime get nextDueDate;
  @override
  BillCategory get category;
  @override
  bool get isPaid;
  @override
  bool get autoPay;
  @override
  double get allocatedAmount;
  @override
  int get reminderDaysBefore;
  @override
  String get notes;
  @override
  @TimestampConverter()
  DateTime get createdAt;
  @override
  @TimestampConverter()
  DateTime get updatedAt; // Verification layer
  @override
  @_VerificationStateConverter()
  VerificationState get verificationState;
  @override
  String? get verifiedEvidenceId;
  @override
  @TimestampConverter()
  DateTime? get verifiedAt;
  @override
  List<String> get expectedCounterparties;
  @override
  String? get paymentMethodHint;

  /// Create a copy of BillModel
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  _$$BillModelImplCopyWith<_$BillModelImpl> get copyWith =>
      throw _privateConstructorUsedError;
}
