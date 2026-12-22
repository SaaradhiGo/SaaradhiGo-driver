// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'withdrawal_balance_model.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_WithdrawalBalanceModel _$WithdrawalBalanceModelFromJson(
  Map<String, dynamic> json,
) => _WithdrawalBalanceModel(
  availableBalance: json['available_balance'] == null
      ? 0.0
      : doubleFromJson(json['available_balance']),
  blocked: json['blocked'] == null ? false : boolFromJson(json['blocked']),
  blockRemainingSeconds: nullableIntFromJson(json['block_remaining_seconds']),
  feePercent: json['fee_percent'] == null
      ? 0.0
      : doubleFromJson(json['fee_percent']),
  feeDisplay: json['fee_display'] as String?,
  minimumWithdrawal: json['minimum_withdrawal'] == null
      ? 0.0
      : doubleFromJson(json['minimum_withdrawal']),
  currency: json['currency'] as String?,
  withdrawalsAvailable: json['withdrawals_available'] == null
      ? true
      : _trueUnlessFalse(json['withdrawals_available']),
  blockCode: json['block_code'] as String?,
  blockUntil: json['block_until'] as String?,
  message: json['message'] as String?,
  nextPayoutAt: _nextPayoutAt(json['next_payout']),
  instantProvider: _instantProvider(json['instant']),
  saaradhigoFee: _readSaaradhigoFee(json, 'saaradhigoFee') as String?,
  instantAvailable: _readInstantAvailable(json, 'instantAvailable') == null
      ? false
      : boolFromJson(_readInstantAvailable(json, 'instantAvailable')),
);

Map<String, dynamic> _$WithdrawalBalanceModelToJson(
  _WithdrawalBalanceModel instance,
) => <String, dynamic>{
  'available_balance': instance.availableBalance,
  'blocked': instance.blocked,
  'block_remaining_seconds': instance.blockRemainingSeconds,
  'fee_percent': instance.feePercent,
  'fee_display': instance.feeDisplay,
  'minimum_withdrawal': instance.minimumWithdrawal,
  'currency': instance.currency,
  'withdrawals_available': instance.withdrawalsAvailable,
  'block_code': instance.blockCode,
  'block_until': instance.blockUntil,
  'message': instance.message,
  'next_payout': instance.nextPayoutAt,
  'instant': instance.instantProvider,
  'saaradhigoFee': instance.saaradhigoFee,
  'instantAvailable': instance.instantAvailable,
};
