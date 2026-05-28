// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'user_model.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

T _$identity<T>(T value) => value;

final _privateConstructorUsedError = UnsupportedError(
  'It seems like you constructed your class using `MyClass._()`. This constructor is only meant to be used by freezed and you are not supposed to need it nor use it.\nPlease check the documentation here for more information: https://github.com/rrousselGit/freezed#adding-getters-and-methods-to-our-models',
);

AllocationRules _$AllocationRulesFromJson(Map<String, dynamic> json) {
  return _AllocationRules.fromJson(json);
}

/// @nodoc
mixin _$AllocationRules {
  double get billsMinimum => throw _privateConstructorUsedError;
  int get savingsTargetMonths => throw _privateConstructorUsedError;
  int get savingsPct => throw _privateConstructorUsedError;
  int get investmentPct => throw _privateConstructorUsedError;
  bool get autoAllocate => throw _privateConstructorUsedError;
  bool get blockInvestmentsIfSavingsBelowTarget =>
      throw _privateConstructorUsedError;
  int get billsDueDaysWindow => throw _privateConstructorUsedError;

  /// Investment allocation weights (asset type name → percentage, must sum to 100)
  Map<String, double> get investmentWeights =>
      throw _privateConstructorUsedError;

  /// Serializes this AllocationRules to a JSON map.
  Map<String, dynamic> toJson() => throw _privateConstructorUsedError;

  /// Create a copy of AllocationRules
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  $AllocationRulesCopyWith<AllocationRules> get copyWith =>
      throw _privateConstructorUsedError;
}

/// @nodoc
abstract class $AllocationRulesCopyWith<$Res> {
  factory $AllocationRulesCopyWith(
    AllocationRules value,
    $Res Function(AllocationRules) then,
  ) = _$AllocationRulesCopyWithImpl<$Res, AllocationRules>;
  @useResult
  $Res call({
    double billsMinimum,
    int savingsTargetMonths,
    int savingsPct,
    int investmentPct,
    bool autoAllocate,
    bool blockInvestmentsIfSavingsBelowTarget,
    int billsDueDaysWindow,
    Map<String, double> investmentWeights,
  });
}

/// @nodoc
class _$AllocationRulesCopyWithImpl<$Res, $Val extends AllocationRules>
    implements $AllocationRulesCopyWith<$Res> {
  _$AllocationRulesCopyWithImpl(this._value, this._then);

  // ignore: unused_field
  final $Val _value;
  // ignore: unused_field
  final $Res Function($Val) _then;

  /// Create a copy of AllocationRules
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? billsMinimum = null,
    Object? savingsTargetMonths = null,
    Object? savingsPct = null,
    Object? investmentPct = null,
    Object? autoAllocate = null,
    Object? blockInvestmentsIfSavingsBelowTarget = null,
    Object? billsDueDaysWindow = null,
    Object? investmentWeights = null,
  }) {
    return _then(
      _value.copyWith(
            billsMinimum: null == billsMinimum
                ? _value.billsMinimum
                : billsMinimum // ignore: cast_nullable_to_non_nullable
                      as double,
            savingsTargetMonths: null == savingsTargetMonths
                ? _value.savingsTargetMonths
                : savingsTargetMonths // ignore: cast_nullable_to_non_nullable
                      as int,
            savingsPct: null == savingsPct
                ? _value.savingsPct
                : savingsPct // ignore: cast_nullable_to_non_nullable
                      as int,
            investmentPct: null == investmentPct
                ? _value.investmentPct
                : investmentPct // ignore: cast_nullable_to_non_nullable
                      as int,
            autoAllocate: null == autoAllocate
                ? _value.autoAllocate
                : autoAllocate // ignore: cast_nullable_to_non_nullable
                      as bool,
            blockInvestmentsIfSavingsBelowTarget:
                null == blockInvestmentsIfSavingsBelowTarget
                ? _value.blockInvestmentsIfSavingsBelowTarget
                : blockInvestmentsIfSavingsBelowTarget // ignore: cast_nullable_to_non_nullable
                      as bool,
            billsDueDaysWindow: null == billsDueDaysWindow
                ? _value.billsDueDaysWindow
                : billsDueDaysWindow // ignore: cast_nullable_to_non_nullable
                      as int,
            investmentWeights: null == investmentWeights
                ? _value.investmentWeights
                : investmentWeights // ignore: cast_nullable_to_non_nullable
                      as Map<String, double>,
          )
          as $Val,
    );
  }
}

/// @nodoc
abstract class _$$AllocationRulesImplCopyWith<$Res>
    implements $AllocationRulesCopyWith<$Res> {
  factory _$$AllocationRulesImplCopyWith(
    _$AllocationRulesImpl value,
    $Res Function(_$AllocationRulesImpl) then,
  ) = __$$AllocationRulesImplCopyWithImpl<$Res>;
  @override
  @useResult
  $Res call({
    double billsMinimum,
    int savingsTargetMonths,
    int savingsPct,
    int investmentPct,
    bool autoAllocate,
    bool blockInvestmentsIfSavingsBelowTarget,
    int billsDueDaysWindow,
    Map<String, double> investmentWeights,
  });
}

/// @nodoc
class __$$AllocationRulesImplCopyWithImpl<$Res>
    extends _$AllocationRulesCopyWithImpl<$Res, _$AllocationRulesImpl>
    implements _$$AllocationRulesImplCopyWith<$Res> {
  __$$AllocationRulesImplCopyWithImpl(
    _$AllocationRulesImpl _value,
    $Res Function(_$AllocationRulesImpl) _then,
  ) : super(_value, _then);

  /// Create a copy of AllocationRules
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? billsMinimum = null,
    Object? savingsTargetMonths = null,
    Object? savingsPct = null,
    Object? investmentPct = null,
    Object? autoAllocate = null,
    Object? blockInvestmentsIfSavingsBelowTarget = null,
    Object? billsDueDaysWindow = null,
    Object? investmentWeights = null,
  }) {
    return _then(
      _$AllocationRulesImpl(
        billsMinimum: null == billsMinimum
            ? _value.billsMinimum
            : billsMinimum // ignore: cast_nullable_to_non_nullable
                  as double,
        savingsTargetMonths: null == savingsTargetMonths
            ? _value.savingsTargetMonths
            : savingsTargetMonths // ignore: cast_nullable_to_non_nullable
                  as int,
        savingsPct: null == savingsPct
            ? _value.savingsPct
            : savingsPct // ignore: cast_nullable_to_non_nullable
                  as int,
        investmentPct: null == investmentPct
            ? _value.investmentPct
            : investmentPct // ignore: cast_nullable_to_non_nullable
                  as int,
        autoAllocate: null == autoAllocate
            ? _value.autoAllocate
            : autoAllocate // ignore: cast_nullable_to_non_nullable
                  as bool,
        blockInvestmentsIfSavingsBelowTarget:
            null == blockInvestmentsIfSavingsBelowTarget
            ? _value.blockInvestmentsIfSavingsBelowTarget
            : blockInvestmentsIfSavingsBelowTarget // ignore: cast_nullable_to_non_nullable
                  as bool,
        billsDueDaysWindow: null == billsDueDaysWindow
            ? _value.billsDueDaysWindow
            : billsDueDaysWindow // ignore: cast_nullable_to_non_nullable
                  as int,
        investmentWeights: null == investmentWeights
            ? _value._investmentWeights
            : investmentWeights // ignore: cast_nullable_to_non_nullable
                  as Map<String, double>,
      ),
    );
  }
}

/// @nodoc
@JsonSerializable()
class _$AllocationRulesImpl implements _AllocationRules {
  const _$AllocationRulesImpl({
    this.billsMinimum = 100.0,
    this.savingsTargetMonths = 3,
    this.savingsPct = 20,
    this.investmentPct = 30,
    this.autoAllocate = true,
    this.blockInvestmentsIfSavingsBelowTarget = true,
    this.billsDueDaysWindow = 30,
    final Map<String, double> investmentWeights = const {
      'TREASURY_BONDS': 20.0,
      'TREASURY_BILLS': 15.0,
      'FIXED_DEPOSIT': 10.0,
      'UNIT_TRUST': 10.0,
      'MTN_SHARES': 10.0,
      'AIRTEL_SHARES': 5.0,
      'REAL_ESTATE': 15.0,
      'AGRIBUSINESS': 10.0,
      'MONEY_MARKET_FUND': 5.0,
    },
  }) : _investmentWeights = investmentWeights;

  factory _$AllocationRulesImpl.fromJson(Map<String, dynamic> json) =>
      _$$AllocationRulesImplFromJson(json);

  @override
  @JsonKey()
  final double billsMinimum;
  @override
  @JsonKey()
  final int savingsTargetMonths;
  @override
  @JsonKey()
  final int savingsPct;
  @override
  @JsonKey()
  final int investmentPct;
  @override
  @JsonKey()
  final bool autoAllocate;
  @override
  @JsonKey()
  final bool blockInvestmentsIfSavingsBelowTarget;
  @override
  @JsonKey()
  final int billsDueDaysWindow;

  /// Investment allocation weights (asset type name → percentage, must sum to 100)
  final Map<String, double> _investmentWeights;

  /// Investment allocation weights (asset type name → percentage, must sum to 100)
  @override
  @JsonKey()
  Map<String, double> get investmentWeights {
    if (_investmentWeights is EqualUnmodifiableMapView)
      return _investmentWeights;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableMapView(_investmentWeights);
  }

  @override
  String toString() {
    return 'AllocationRules(billsMinimum: $billsMinimum, savingsTargetMonths: $savingsTargetMonths, savingsPct: $savingsPct, investmentPct: $investmentPct, autoAllocate: $autoAllocate, blockInvestmentsIfSavingsBelowTarget: $blockInvestmentsIfSavingsBelowTarget, billsDueDaysWindow: $billsDueDaysWindow, investmentWeights: $investmentWeights)';
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _$AllocationRulesImpl &&
            (identical(other.billsMinimum, billsMinimum) ||
                other.billsMinimum == billsMinimum) &&
            (identical(other.savingsTargetMonths, savingsTargetMonths) ||
                other.savingsTargetMonths == savingsTargetMonths) &&
            (identical(other.savingsPct, savingsPct) ||
                other.savingsPct == savingsPct) &&
            (identical(other.investmentPct, investmentPct) ||
                other.investmentPct == investmentPct) &&
            (identical(other.autoAllocate, autoAllocate) ||
                other.autoAllocate == autoAllocate) &&
            (identical(
                  other.blockInvestmentsIfSavingsBelowTarget,
                  blockInvestmentsIfSavingsBelowTarget,
                ) ||
                other.blockInvestmentsIfSavingsBelowTarget ==
                    blockInvestmentsIfSavingsBelowTarget) &&
            (identical(other.billsDueDaysWindow, billsDueDaysWindow) ||
                other.billsDueDaysWindow == billsDueDaysWindow) &&
            const DeepCollectionEquality().equals(
              other._investmentWeights,
              _investmentWeights,
            ));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode => Object.hash(
    runtimeType,
    billsMinimum,
    savingsTargetMonths,
    savingsPct,
    investmentPct,
    autoAllocate,
    blockInvestmentsIfSavingsBelowTarget,
    billsDueDaysWindow,
    const DeepCollectionEquality().hash(_investmentWeights),
  );

  /// Create a copy of AllocationRules
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  @pragma('vm:prefer-inline')
  _$$AllocationRulesImplCopyWith<_$AllocationRulesImpl> get copyWith =>
      __$$AllocationRulesImplCopyWithImpl<_$AllocationRulesImpl>(
        this,
        _$identity,
      );

  @override
  Map<String, dynamic> toJson() {
    return _$$AllocationRulesImplToJson(this);
  }
}

abstract class _AllocationRules implements AllocationRules {
  const factory _AllocationRules({
    final double billsMinimum,
    final int savingsTargetMonths,
    final int savingsPct,
    final int investmentPct,
    final bool autoAllocate,
    final bool blockInvestmentsIfSavingsBelowTarget,
    final int billsDueDaysWindow,
    final Map<String, double> investmentWeights,
  }) = _$AllocationRulesImpl;

  factory _AllocationRules.fromJson(Map<String, dynamic> json) =
      _$AllocationRulesImpl.fromJson;

  @override
  double get billsMinimum;
  @override
  int get savingsTargetMonths;
  @override
  int get savingsPct;
  @override
  int get investmentPct;
  @override
  bool get autoAllocate;
  @override
  bool get blockInvestmentsIfSavingsBelowTarget;
  @override
  int get billsDueDaysWindow;

  /// Investment allocation weights (asset type name → percentage, must sum to 100)
  @override
  Map<String, double> get investmentWeights;

  /// Create a copy of AllocationRules
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  _$$AllocationRulesImplCopyWith<_$AllocationRulesImpl> get copyWith =>
      throw _privateConstructorUsedError;
}

UserModel _$UserModelFromJson(Map<String, dynamic> json) {
  return _UserModel.fromJson(json);
}

/// @nodoc
mixin _$UserModel {
  String get uid => throw _privateConstructorUsedError;
  String get displayName => throw _privateConstructorUsedError;
  String get email => throw _privateConstructorUsedError;
  String? get photoUrl => throw _privateConstructorUsedError;
  String get currency => throw _privateConstructorUsedError;
  AllocationRules get allocationRules => throw _privateConstructorUsedError;
  double get totalNetWorth => throw _privateConstructorUsedError;
  @TimestampConverter()
  DateTime get createdAt => throw _privateConstructorUsedError;

  /// Serializes this UserModel to a JSON map.
  Map<String, dynamic> toJson() => throw _privateConstructorUsedError;

  /// Create a copy of UserModel
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  $UserModelCopyWith<UserModel> get copyWith =>
      throw _privateConstructorUsedError;
}

/// @nodoc
abstract class $UserModelCopyWith<$Res> {
  factory $UserModelCopyWith(UserModel value, $Res Function(UserModel) then) =
      _$UserModelCopyWithImpl<$Res, UserModel>;
  @useResult
  $Res call({
    String uid,
    String displayName,
    String email,
    String? photoUrl,
    String currency,
    AllocationRules allocationRules,
    double totalNetWorth,
    @TimestampConverter() DateTime createdAt,
  });

  $AllocationRulesCopyWith<$Res> get allocationRules;
}

/// @nodoc
class _$UserModelCopyWithImpl<$Res, $Val extends UserModel>
    implements $UserModelCopyWith<$Res> {
  _$UserModelCopyWithImpl(this._value, this._then);

  // ignore: unused_field
  final $Val _value;
  // ignore: unused_field
  final $Res Function($Val) _then;

  /// Create a copy of UserModel
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? uid = null,
    Object? displayName = null,
    Object? email = null,
    Object? photoUrl = freezed,
    Object? currency = null,
    Object? allocationRules = null,
    Object? totalNetWorth = null,
    Object? createdAt = null,
  }) {
    return _then(
      _value.copyWith(
            uid: null == uid
                ? _value.uid
                : uid // ignore: cast_nullable_to_non_nullable
                      as String,
            displayName: null == displayName
                ? _value.displayName
                : displayName // ignore: cast_nullable_to_non_nullable
                      as String,
            email: null == email
                ? _value.email
                : email // ignore: cast_nullable_to_non_nullable
                      as String,
            photoUrl: freezed == photoUrl
                ? _value.photoUrl
                : photoUrl // ignore: cast_nullable_to_non_nullable
                      as String?,
            currency: null == currency
                ? _value.currency
                : currency // ignore: cast_nullable_to_non_nullable
                      as String,
            allocationRules: null == allocationRules
                ? _value.allocationRules
                : allocationRules // ignore: cast_nullable_to_non_nullable
                      as AllocationRules,
            totalNetWorth: null == totalNetWorth
                ? _value.totalNetWorth
                : totalNetWorth // ignore: cast_nullable_to_non_nullable
                      as double,
            createdAt: null == createdAt
                ? _value.createdAt
                : createdAt // ignore: cast_nullable_to_non_nullable
                      as DateTime,
          )
          as $Val,
    );
  }

  /// Create a copy of UserModel
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $AllocationRulesCopyWith<$Res> get allocationRules {
    return $AllocationRulesCopyWith<$Res>(_value.allocationRules, (value) {
      return _then(_value.copyWith(allocationRules: value) as $Val);
    });
  }
}

/// @nodoc
abstract class _$$UserModelImplCopyWith<$Res>
    implements $UserModelCopyWith<$Res> {
  factory _$$UserModelImplCopyWith(
    _$UserModelImpl value,
    $Res Function(_$UserModelImpl) then,
  ) = __$$UserModelImplCopyWithImpl<$Res>;
  @override
  @useResult
  $Res call({
    String uid,
    String displayName,
    String email,
    String? photoUrl,
    String currency,
    AllocationRules allocationRules,
    double totalNetWorth,
    @TimestampConverter() DateTime createdAt,
  });

  @override
  $AllocationRulesCopyWith<$Res> get allocationRules;
}

/// @nodoc
class __$$UserModelImplCopyWithImpl<$Res>
    extends _$UserModelCopyWithImpl<$Res, _$UserModelImpl>
    implements _$$UserModelImplCopyWith<$Res> {
  __$$UserModelImplCopyWithImpl(
    _$UserModelImpl _value,
    $Res Function(_$UserModelImpl) _then,
  ) : super(_value, _then);

  /// Create a copy of UserModel
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? uid = null,
    Object? displayName = null,
    Object? email = null,
    Object? photoUrl = freezed,
    Object? currency = null,
    Object? allocationRules = null,
    Object? totalNetWorth = null,
    Object? createdAt = null,
  }) {
    return _then(
      _$UserModelImpl(
        uid: null == uid
            ? _value.uid
            : uid // ignore: cast_nullable_to_non_nullable
                  as String,
        displayName: null == displayName
            ? _value.displayName
            : displayName // ignore: cast_nullable_to_non_nullable
                  as String,
        email: null == email
            ? _value.email
            : email // ignore: cast_nullable_to_non_nullable
                  as String,
        photoUrl: freezed == photoUrl
            ? _value.photoUrl
            : photoUrl // ignore: cast_nullable_to_non_nullable
                  as String?,
        currency: null == currency
            ? _value.currency
            : currency // ignore: cast_nullable_to_non_nullable
                  as String,
        allocationRules: null == allocationRules
            ? _value.allocationRules
            : allocationRules // ignore: cast_nullable_to_non_nullable
                  as AllocationRules,
        totalNetWorth: null == totalNetWorth
            ? _value.totalNetWorth
            : totalNetWorth // ignore: cast_nullable_to_non_nullable
                  as double,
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
class _$UserModelImpl implements _UserModel {
  const _$UserModelImpl({
    required this.uid,
    required this.displayName,
    required this.email,
    this.photoUrl,
    this.currency = 'UGX',
    this.allocationRules = const AllocationRules(),
    this.totalNetWorth = 0.0,
    @TimestampConverter() required this.createdAt,
  });

  factory _$UserModelImpl.fromJson(Map<String, dynamic> json) =>
      _$$UserModelImplFromJson(json);

  @override
  final String uid;
  @override
  final String displayName;
  @override
  final String email;
  @override
  final String? photoUrl;
  @override
  @JsonKey()
  final String currency;
  @override
  @JsonKey()
  final AllocationRules allocationRules;
  @override
  @JsonKey()
  final double totalNetWorth;
  @override
  @TimestampConverter()
  final DateTime createdAt;

  @override
  String toString() {
    return 'UserModel(uid: $uid, displayName: $displayName, email: $email, photoUrl: $photoUrl, currency: $currency, allocationRules: $allocationRules, totalNetWorth: $totalNetWorth, createdAt: $createdAt)';
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _$UserModelImpl &&
            (identical(other.uid, uid) || other.uid == uid) &&
            (identical(other.displayName, displayName) ||
                other.displayName == displayName) &&
            (identical(other.email, email) || other.email == email) &&
            (identical(other.photoUrl, photoUrl) ||
                other.photoUrl == photoUrl) &&
            (identical(other.currency, currency) ||
                other.currency == currency) &&
            (identical(other.allocationRules, allocationRules) ||
                other.allocationRules == allocationRules) &&
            (identical(other.totalNetWorth, totalNetWorth) ||
                other.totalNetWorth == totalNetWorth) &&
            (identical(other.createdAt, createdAt) ||
                other.createdAt == createdAt));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode => Object.hash(
    runtimeType,
    uid,
    displayName,
    email,
    photoUrl,
    currency,
    allocationRules,
    totalNetWorth,
    createdAt,
  );

  /// Create a copy of UserModel
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  @pragma('vm:prefer-inline')
  _$$UserModelImplCopyWith<_$UserModelImpl> get copyWith =>
      __$$UserModelImplCopyWithImpl<_$UserModelImpl>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$$UserModelImplToJson(this);
  }
}

abstract class _UserModel implements UserModel {
  const factory _UserModel({
    required final String uid,
    required final String displayName,
    required final String email,
    final String? photoUrl,
    final String currency,
    final AllocationRules allocationRules,
    final double totalNetWorth,
    @TimestampConverter() required final DateTime createdAt,
  }) = _$UserModelImpl;

  factory _UserModel.fromJson(Map<String, dynamic> json) =
      _$UserModelImpl.fromJson;

  @override
  String get uid;
  @override
  String get displayName;
  @override
  String get email;
  @override
  String? get photoUrl;
  @override
  String get currency;
  @override
  AllocationRules get allocationRules;
  @override
  double get totalNetWorth;
  @override
  @TimestampConverter()
  DateTime get createdAt;

  /// Create a copy of UserModel
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  _$$UserModelImplCopyWith<_$UserModelImpl> get copyWith =>
      throw _privateConstructorUsedError;
}
