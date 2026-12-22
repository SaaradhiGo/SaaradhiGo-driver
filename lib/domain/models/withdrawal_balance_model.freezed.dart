// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'withdrawal_balance_model.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$WithdrawalBalanceModel {

@JsonKey(name: 'available_balance', fromJson: doubleFromJson) double get availableBalance;@JsonKey(fromJson: boolFromJson) bool get blocked;@JsonKey(name: 'block_remaining_seconds', fromJson: nullableIntFromJson) int? get blockRemainingSeconds;@JsonKey(name: 'fee_percent', fromJson: doubleFromJson) double get feePercent;@JsonKey(name: 'fee_display') String? get feeDisplay;@JsonKey(name: 'minimum_withdrawal', fromJson: doubleFromJson) double get minimumWithdrawal;@JsonKey(name: 'currency') String? get currency;@JsonKey(name: 'withdrawals_available', fromJson: _trueUnlessFalse) bool get withdrawalsAvailable;@JsonKey(name: 'block_code') String? get blockCode;@JsonKey(name: 'block_until') String? get blockUntil;@JsonKey(name: 'message') String? get message;@JsonKey(name: 'next_payout', fromJson: _nextPayoutAt) String? get nextPayoutAt;@JsonKey(name: 'instant', fromJson: _instantProvider) String? get instantProvider;@JsonKey(readValue: _readSaaradhigoFee) String? get saaradhigoFee;@JsonKey(readValue: _readInstantAvailable, fromJson: boolFromJson) bool get instantAvailable;
/// Create a copy of WithdrawalBalanceModel
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$WithdrawalBalanceModelCopyWith<WithdrawalBalanceModel> get copyWith => _$WithdrawalBalanceModelCopyWithImpl<WithdrawalBalanceModel>(this as WithdrawalBalanceModel, _$identity);

  /// Serializes this WithdrawalBalanceModel to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is WithdrawalBalanceModel&&(identical(other.availableBalance, availableBalance) || other.availableBalance == availableBalance)&&(identical(other.blocked, blocked) || other.blocked == blocked)&&(identical(other.blockRemainingSeconds, blockRemainingSeconds) || other.blockRemainingSeconds == blockRemainingSeconds)&&(identical(other.feePercent, feePercent) || other.feePercent == feePercent)&&(identical(other.feeDisplay, feeDisplay) || other.feeDisplay == feeDisplay)&&(identical(other.minimumWithdrawal, minimumWithdrawal) || other.minimumWithdrawal == minimumWithdrawal)&&(identical(other.currency, currency) || other.currency == currency)&&(identical(other.withdrawalsAvailable, withdrawalsAvailable) || other.withdrawalsAvailable == withdrawalsAvailable)&&(identical(other.blockCode, blockCode) || other.blockCode == blockCode)&&(identical(other.blockUntil, blockUntil) || other.blockUntil == blockUntil)&&(identical(other.message, message) || other.message == message)&&(identical(other.nextPayoutAt, nextPayoutAt) || other.nextPayoutAt == nextPayoutAt)&&(identical(other.instantProvider, instantProvider) || other.instantProvider == instantProvider)&&(identical(other.saaradhigoFee, saaradhigoFee) || other.saaradhigoFee == saaradhigoFee)&&(identical(other.instantAvailable, instantAvailable) || other.instantAvailable == instantAvailable));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,availableBalance,blocked,blockRemainingSeconds,feePercent,feeDisplay,minimumWithdrawal,currency,withdrawalsAvailable,blockCode,blockUntil,message,nextPayoutAt,instantProvider,saaradhigoFee,instantAvailable);

@override
String toString() {
  return 'WithdrawalBalanceModel(availableBalance: $availableBalance, blocked: $blocked, blockRemainingSeconds: $blockRemainingSeconds, feePercent: $feePercent, feeDisplay: $feeDisplay, minimumWithdrawal: $minimumWithdrawal, currency: $currency, withdrawalsAvailable: $withdrawalsAvailable, blockCode: $blockCode, blockUntil: $blockUntil, message: $message, nextPayoutAt: $nextPayoutAt, instantProvider: $instantProvider, saaradhigoFee: $saaradhigoFee, instantAvailable: $instantAvailable)';
}


}

/// @nodoc
abstract mixin class $WithdrawalBalanceModelCopyWith<$Res>  {
  factory $WithdrawalBalanceModelCopyWith(WithdrawalBalanceModel value, $Res Function(WithdrawalBalanceModel) _then) = _$WithdrawalBalanceModelCopyWithImpl;
@useResult
$Res call({
@JsonKey(name: 'available_balance', fromJson: doubleFromJson) double availableBalance,@JsonKey(fromJson: boolFromJson) bool blocked,@JsonKey(name: 'block_remaining_seconds', fromJson: nullableIntFromJson) int? blockRemainingSeconds,@JsonKey(name: 'fee_percent', fromJson: doubleFromJson) double feePercent,@JsonKey(name: 'fee_display') String? feeDisplay,@JsonKey(name: 'minimum_withdrawal', fromJson: doubleFromJson) double minimumWithdrawal,@JsonKey(name: 'currency') String? currency,@JsonKey(name: 'withdrawals_available', fromJson: _trueUnlessFalse) bool withdrawalsAvailable,@JsonKey(name: 'block_code') String? blockCode,@JsonKey(name: 'block_until') String? blockUntil,@JsonKey(name: 'message') String? message,@JsonKey(name: 'next_payout', fromJson: _nextPayoutAt) String? nextPayoutAt,@JsonKey(name: 'instant', fromJson: _instantProvider) String? instantProvider,@JsonKey(readValue: _readSaaradhigoFee) String? saaradhigoFee,@JsonKey(readValue: _readInstantAvailable, fromJson: boolFromJson) bool instantAvailable
});




}
/// @nodoc
class _$WithdrawalBalanceModelCopyWithImpl<$Res>
    implements $WithdrawalBalanceModelCopyWith<$Res> {
  _$WithdrawalBalanceModelCopyWithImpl(this._self, this._then);

  final WithdrawalBalanceModel _self;
  final $Res Function(WithdrawalBalanceModel) _then;

/// Create a copy of WithdrawalBalanceModel
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? availableBalance = null,Object? blocked = null,Object? blockRemainingSeconds = freezed,Object? feePercent = null,Object? feeDisplay = freezed,Object? minimumWithdrawal = null,Object? currency = freezed,Object? withdrawalsAvailable = null,Object? blockCode = freezed,Object? blockUntil = freezed,Object? message = freezed,Object? nextPayoutAt = freezed,Object? instantProvider = freezed,Object? saaradhigoFee = freezed,Object? instantAvailable = null,}) {
  return _then(WithdrawalBalanceModel(
availableBalance: null == availableBalance ? _self.availableBalance : availableBalance // ignore: cast_nullable_to_non_nullable
as double,blocked: null == blocked ? _self.blocked : blocked // ignore: cast_nullable_to_non_nullable
as bool,blockRemainingSeconds: freezed == blockRemainingSeconds ? _self.blockRemainingSeconds : blockRemainingSeconds // ignore: cast_nullable_to_non_nullable
as int?,feePercent: null == feePercent ? _self.feePercent : feePercent // ignore: cast_nullable_to_non_nullable
as double,feeDisplay: freezed == feeDisplay ? _self.feeDisplay : feeDisplay // ignore: cast_nullable_to_non_nullable
as String?,minimumWithdrawal: null == minimumWithdrawal ? _self.minimumWithdrawal : minimumWithdrawal // ignore: cast_nullable_to_non_nullable
as double,currency: freezed == currency ? _self.currency : currency // ignore: cast_nullable_to_non_nullable
as String?,withdrawalsAvailable: null == withdrawalsAvailable ? _self.withdrawalsAvailable : withdrawalsAvailable // ignore: cast_nullable_to_non_nullable
as bool,blockCode: freezed == blockCode ? _self.blockCode : blockCode // ignore: cast_nullable_to_non_nullable
as String?,blockUntil: freezed == blockUntil ? _self.blockUntil : blockUntil // ignore: cast_nullable_to_non_nullable
as String?,message: freezed == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String?,nextPayoutAt: freezed == nextPayoutAt ? _self.nextPayoutAt : nextPayoutAt // ignore: cast_nullable_to_non_nullable
as String?,instantProvider: freezed == instantProvider ? _self.instantProvider : instantProvider // ignore: cast_nullable_to_non_nullable
as String?,saaradhigoFee: freezed == saaradhigoFee ? _self.saaradhigoFee : saaradhigoFee // ignore: cast_nullable_to_non_nullable
as String?,instantAvailable: null == instantAvailable ? _self.instantAvailable : instantAvailable // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

}


/// Adds pattern-matching-related methods to [WithdrawalBalanceModel].
extension WithdrawalBalanceModelPatterns on WithdrawalBalanceModel {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _WithdrawalBalanceModel value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _WithdrawalBalanceModel() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _WithdrawalBalanceModel value)  $default,){
final _that = this;
switch (_that) {
case _WithdrawalBalanceModel():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _WithdrawalBalanceModel value)?  $default,){
final _that = this;
switch (_that) {
case _WithdrawalBalanceModel() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@JsonKey(name: 'available_balance', fromJson: doubleFromJson)  double availableBalance, @JsonKey(fromJson: boolFromJson)  bool blocked, @JsonKey(name: 'block_remaining_seconds', fromJson: nullableIntFromJson)  int? blockRemainingSeconds, @JsonKey(name: 'fee_percent', fromJson: doubleFromJson)  double feePercent, @JsonKey(name: 'fee_display')  String? feeDisplay, @JsonKey(name: 'minimum_withdrawal', fromJson: doubleFromJson)  double minimumWithdrawal, @JsonKey(name: 'currency')  String? currency, @JsonKey(name: 'withdrawals_available', fromJson: _trueUnlessFalse)  bool withdrawalsAvailable, @JsonKey(name: 'block_code')  String? blockCode, @JsonKey(name: 'block_until')  String? blockUntil, @JsonKey(name: 'message')  String? message, @JsonKey(name: 'next_payout', fromJson: _nextPayoutAt)  String? nextPayoutAt, @JsonKey(name: 'instant', fromJson: _instantProvider)  String? instantProvider, @JsonKey(readValue: _readSaaradhigoFee)  String? saaradhigoFee, @JsonKey(readValue: _readInstantAvailable, fromJson: boolFromJson)  bool instantAvailable)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _WithdrawalBalanceModel() when $default != null:
return $default(_that.availableBalance,_that.blocked,_that.blockRemainingSeconds,_that.feePercent,_that.feeDisplay,_that.minimumWithdrawal,_that.currency,_that.withdrawalsAvailable,_that.blockCode,_that.blockUntil,_that.message,_that.nextPayoutAt,_that.instantProvider,_that.saaradhigoFee,_that.instantAvailable);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@JsonKey(name: 'available_balance', fromJson: doubleFromJson)  double availableBalance, @JsonKey(fromJson: boolFromJson)  bool blocked, @JsonKey(name: 'block_remaining_seconds', fromJson: nullableIntFromJson)  int? blockRemainingSeconds, @JsonKey(name: 'fee_percent', fromJson: doubleFromJson)  double feePercent, @JsonKey(name: 'fee_display')  String? feeDisplay, @JsonKey(name: 'minimum_withdrawal', fromJson: doubleFromJson)  double minimumWithdrawal, @JsonKey(name: 'currency')  String? currency, @JsonKey(name: 'withdrawals_available', fromJson: _trueUnlessFalse)  bool withdrawalsAvailable, @JsonKey(name: 'block_code')  String? blockCode, @JsonKey(name: 'block_until')  String? blockUntil, @JsonKey(name: 'message')  String? message, @JsonKey(name: 'next_payout', fromJson: _nextPayoutAt)  String? nextPayoutAt, @JsonKey(name: 'instant', fromJson: _instantProvider)  String? instantProvider, @JsonKey(readValue: _readSaaradhigoFee)  String? saaradhigoFee, @JsonKey(readValue: _readInstantAvailable, fromJson: boolFromJson)  bool instantAvailable)  $default,) {final _that = this;
switch (_that) {
case _WithdrawalBalanceModel():
return $default(_that.availableBalance,_that.blocked,_that.blockRemainingSeconds,_that.feePercent,_that.feeDisplay,_that.minimumWithdrawal,_that.currency,_that.withdrawalsAvailable,_that.blockCode,_that.blockUntil,_that.message,_that.nextPayoutAt,_that.instantProvider,_that.saaradhigoFee,_that.instantAvailable);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@JsonKey(name: 'available_balance', fromJson: doubleFromJson)  double availableBalance, @JsonKey(fromJson: boolFromJson)  bool blocked, @JsonKey(name: 'block_remaining_seconds', fromJson: nullableIntFromJson)  int? blockRemainingSeconds, @JsonKey(name: 'fee_percent', fromJson: doubleFromJson)  double feePercent, @JsonKey(name: 'fee_display')  String? feeDisplay, @JsonKey(name: 'minimum_withdrawal', fromJson: doubleFromJson)  double minimumWithdrawal, @JsonKey(name: 'currency')  String? currency, @JsonKey(name: 'withdrawals_available', fromJson: _trueUnlessFalse)  bool withdrawalsAvailable, @JsonKey(name: 'block_code')  String? blockCode, @JsonKey(name: 'block_until')  String? blockUntil, @JsonKey(name: 'message')  String? message, @JsonKey(name: 'next_payout', fromJson: _nextPayoutAt)  String? nextPayoutAt, @JsonKey(name: 'instant', fromJson: _instantProvider)  String? instantProvider, @JsonKey(readValue: _readSaaradhigoFee)  String? saaradhigoFee, @JsonKey(readValue: _readInstantAvailable, fromJson: boolFromJson)  bool instantAvailable)?  $default,) {final _that = this;
switch (_that) {
case _WithdrawalBalanceModel() when $default != null:
return $default(_that.availableBalance,_that.blocked,_that.blockRemainingSeconds,_that.feePercent,_that.feeDisplay,_that.minimumWithdrawal,_that.currency,_that.withdrawalsAvailable,_that.blockCode,_that.blockUntil,_that.message,_that.nextPayoutAt,_that.instantProvider,_that.saaradhigoFee,_that.instantAvailable);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _WithdrawalBalanceModel implements WithdrawalBalanceModel {
  const _WithdrawalBalanceModel({@JsonKey(name: 'available_balance', fromJson: doubleFromJson) this.availableBalance = 0.0, @JsonKey(fromJson: boolFromJson) this.blocked = false, @JsonKey(name: 'block_remaining_seconds', fromJson: nullableIntFromJson) this.blockRemainingSeconds, @JsonKey(name: 'fee_percent', fromJson: doubleFromJson) this.feePercent = 0.0, @JsonKey(name: 'fee_display') this.feeDisplay, @JsonKey(name: 'minimum_withdrawal', fromJson: doubleFromJson) this.minimumWithdrawal = 0.0, @JsonKey(name: 'currency') this.currency, @JsonKey(name: 'withdrawals_available', fromJson: _trueUnlessFalse) this.withdrawalsAvailable = true, @JsonKey(name: 'block_code') this.blockCode, @JsonKey(name: 'block_until') this.blockUntil, @JsonKey(name: 'message') this.message, @JsonKey(name: 'next_payout', fromJson: _nextPayoutAt) this.nextPayoutAt, @JsonKey(name: 'instant', fromJson: _instantProvider) this.instantProvider, @JsonKey(readValue: _readSaaradhigoFee) this.saaradhigoFee, @JsonKey(readValue: _readInstantAvailable, fromJson: boolFromJson) this.instantAvailable = false});
  factory _WithdrawalBalanceModel.fromJson(Map<String, dynamic> json) => _$WithdrawalBalanceModelFromJson(json);

@override@JsonKey(name: 'available_balance', fromJson: doubleFromJson) final  double availableBalance;
@override@JsonKey(fromJson: boolFromJson) final  bool blocked;
@override@JsonKey(name: 'block_remaining_seconds', fromJson: nullableIntFromJson) final  int? blockRemainingSeconds;
@override@JsonKey(name: 'fee_percent', fromJson: doubleFromJson) final  double feePercent;
@override@JsonKey(name: 'fee_display') final  String? feeDisplay;
@override@JsonKey(name: 'minimum_withdrawal', fromJson: doubleFromJson) final  double minimumWithdrawal;
@override@JsonKey(name: 'currency') final  String? currency;
@override@JsonKey(name: 'withdrawals_available', fromJson: _trueUnlessFalse) final  bool withdrawalsAvailable;
@override@JsonKey(name: 'block_code') final  String? blockCode;
@override@JsonKey(name: 'block_until') final  String? blockUntil;
@override@JsonKey(name: 'message') final  String? message;
@override@JsonKey(name: 'next_payout', fromJson: _nextPayoutAt) final  String? nextPayoutAt;
@override@JsonKey(name: 'instant', fromJson: _instantProvider) final  String? instantProvider;
@override@JsonKey(readValue: _readSaaradhigoFee) final  String? saaradhigoFee;
@override@JsonKey(readValue: _readInstantAvailable, fromJson: boolFromJson) final  bool instantAvailable;

/// Create a copy of WithdrawalBalanceModel
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$WithdrawalBalanceModelCopyWith<_WithdrawalBalanceModel> get copyWith => __$WithdrawalBalanceModelCopyWithImpl<_WithdrawalBalanceModel>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$WithdrawalBalanceModelToJson(this, );
}

@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _WithdrawalBalanceModel&&(identical(other.availableBalance, availableBalance) || other.availableBalance == availableBalance)&&(identical(other.blocked, blocked) || other.blocked == blocked)&&(identical(other.blockRemainingSeconds, blockRemainingSeconds) || other.blockRemainingSeconds == blockRemainingSeconds)&&(identical(other.feePercent, feePercent) || other.feePercent == feePercent)&&(identical(other.feeDisplay, feeDisplay) || other.feeDisplay == feeDisplay)&&(identical(other.minimumWithdrawal, minimumWithdrawal) || other.minimumWithdrawal == minimumWithdrawal)&&(identical(other.currency, currency) || other.currency == currency)&&(identical(other.withdrawalsAvailable, withdrawalsAvailable) || other.withdrawalsAvailable == withdrawalsAvailable)&&(identical(other.blockCode, blockCode) || other.blockCode == blockCode)&&(identical(other.blockUntil, blockUntil) || other.blockUntil == blockUntil)&&(identical(other.message, message) || other.message == message)&&(identical(other.nextPayoutAt, nextPayoutAt) || other.nextPayoutAt == nextPayoutAt)&&(identical(other.instantProvider, instantProvider) || other.instantProvider == instantProvider)&&(identical(other.saaradhigoFee, saaradhigoFee) || other.saaradhigoFee == saaradhigoFee)&&(identical(other.instantAvailable, instantAvailable) || other.instantAvailable == instantAvailable));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,availableBalance,blocked,blockRemainingSeconds,feePercent,feeDisplay,minimumWithdrawal,currency,withdrawalsAvailable,blockCode,blockUntil,message,nextPayoutAt,instantProvider,saaradhigoFee,instantAvailable);

@override
String toString() {
  return 'WithdrawalBalanceModel(availableBalance: $availableBalance, blocked: $blocked, blockRemainingSeconds: $blockRemainingSeconds, feePercent: $feePercent, feeDisplay: $feeDisplay, minimumWithdrawal: $minimumWithdrawal, currency: $currency, withdrawalsAvailable: $withdrawalsAvailable, blockCode: $blockCode, blockUntil: $blockUntil, message: $message, nextPayoutAt: $nextPayoutAt, instantProvider: $instantProvider, saaradhigoFee: $saaradhigoFee, instantAvailable: $instantAvailable)';
}


}

/// @nodoc
abstract mixin class _$WithdrawalBalanceModelCopyWith<$Res> implements $WithdrawalBalanceModelCopyWith<$Res> {
  factory _$WithdrawalBalanceModelCopyWith(_WithdrawalBalanceModel value, $Res Function(_WithdrawalBalanceModel) _then) = __$WithdrawalBalanceModelCopyWithImpl;
@override @useResult
$Res call({
@JsonKey(name: 'available_balance', fromJson: doubleFromJson) double availableBalance,@JsonKey(fromJson: boolFromJson) bool blocked,@JsonKey(name: 'block_remaining_seconds', fromJson: nullableIntFromJson) int? blockRemainingSeconds,@JsonKey(name: 'fee_percent', fromJson: doubleFromJson) double feePercent,@JsonKey(name: 'fee_display') String? feeDisplay,@JsonKey(name: 'minimum_withdrawal', fromJson: doubleFromJson) double minimumWithdrawal,@JsonKey(name: 'currency') String? currency,@JsonKey(name: 'withdrawals_available', fromJson: _trueUnlessFalse) bool withdrawalsAvailable,@JsonKey(name: 'block_code') String? blockCode,@JsonKey(name: 'block_until') String? blockUntil,@JsonKey(name: 'message') String? message,@JsonKey(name: 'next_payout', fromJson: _nextPayoutAt) String? nextPayoutAt,@JsonKey(name: 'instant', fromJson: _instantProvider) String? instantProvider,@JsonKey(readValue: _readSaaradhigoFee) String? saaradhigoFee,@JsonKey(readValue: _readInstantAvailable, fromJson: boolFromJson) bool instantAvailable
});




}
/// @nodoc
class __$WithdrawalBalanceModelCopyWithImpl<$Res>
    implements _$WithdrawalBalanceModelCopyWith<$Res> {
  __$WithdrawalBalanceModelCopyWithImpl(this._self, this._then);

  final _WithdrawalBalanceModel _self;
  final $Res Function(_WithdrawalBalanceModel) _then;

/// Create a copy of WithdrawalBalanceModel
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? availableBalance = null,Object? blocked = null,Object? blockRemainingSeconds = freezed,Object? feePercent = null,Object? feeDisplay = freezed,Object? minimumWithdrawal = null,Object? currency = freezed,Object? withdrawalsAvailable = null,Object? blockCode = freezed,Object? blockUntil = freezed,Object? message = freezed,Object? nextPayoutAt = freezed,Object? instantProvider = freezed,Object? saaradhigoFee = freezed,Object? instantAvailable = null,}) {
  return _then(_WithdrawalBalanceModel(
availableBalance: null == availableBalance ? _self.availableBalance : availableBalance // ignore: cast_nullable_to_non_nullable
as double,blocked: null == blocked ? _self.blocked : blocked // ignore: cast_nullable_to_non_nullable
as bool,blockRemainingSeconds: freezed == blockRemainingSeconds ? _self.blockRemainingSeconds : blockRemainingSeconds // ignore: cast_nullable_to_non_nullable
as int?,feePercent: null == feePercent ? _self.feePercent : feePercent // ignore: cast_nullable_to_non_nullable
as double,feeDisplay: freezed == feeDisplay ? _self.feeDisplay : feeDisplay // ignore: cast_nullable_to_non_nullable
as String?,minimumWithdrawal: null == minimumWithdrawal ? _self.minimumWithdrawal : minimumWithdrawal // ignore: cast_nullable_to_non_nullable
as double,currency: freezed == currency ? _self.currency : currency // ignore: cast_nullable_to_non_nullable
as String?,withdrawalsAvailable: null == withdrawalsAvailable ? _self.withdrawalsAvailable : withdrawalsAvailable // ignore: cast_nullable_to_non_nullable
as bool,blockCode: freezed == blockCode ? _self.blockCode : blockCode // ignore: cast_nullable_to_non_nullable
as String?,blockUntil: freezed == blockUntil ? _self.blockUntil : blockUntil // ignore: cast_nullable_to_non_nullable
as String?,message: freezed == message ? _self.message : message // ignore: cast_nullable_to_non_nullable
as String?,nextPayoutAt: freezed == nextPayoutAt ? _self.nextPayoutAt : nextPayoutAt // ignore: cast_nullable_to_non_nullable
as String?,instantProvider: freezed == instantProvider ? _self.instantProvider : instantProvider // ignore: cast_nullable_to_non_nullable
as String?,saaradhigoFee: freezed == saaradhigoFee ? _self.saaradhigoFee : saaradhigoFee // ignore: cast_nullable_to_non_nullable
as String?,instantAvailable: null == instantAvailable ? _self.instantAvailable : instantAvailable // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}


}

// dart format on
