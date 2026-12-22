import 'package:freezed_annotation/freezed_annotation.dart';

import 'json_type_converters.dart';

part 'withdrawal_balance_model.freezed.dart';
part 'withdrawal_balance_model.g.dart';

@freezed
abstract class WithdrawalBalanceModel with _$WithdrawalBalanceModel {
  const factory WithdrawalBalanceModel({
    @JsonKey(name: 'available_balance', fromJson: doubleFromJson)
    @Default(0.0)
    double availableBalance,
    @JsonKey(fromJson: boolFromJson) @Default(false) bool blocked,
    @JsonKey(name: 'block_remaining_seconds', fromJson: nullableIntFromJson)
    int? blockRemainingSeconds,
    @JsonKey(name: 'fee_percent', fromJson: doubleFromJson)
    @Default(0.0)
    double feePercent,
    // The fee text exactly as the server charges it (null when there is no fee,
    // so the app shows nothing). The app never builds this from feePercent.
    @JsonKey(name: 'fee_display') String? feeDisplay,
    // No client-side default: the minimum is the driver's country's, and the
    // server is the authority (it used to default to 500 for everyone).
    @JsonKey(name: 'minimum_withdrawal', fromJson: doubleFromJson)
    @Default(0.0)
    double minimumWithdrawal,
    // The currency of every amount here, named by the API.
    @JsonKey(name: 'currency') String? currency,
    // Round 6: why a withdrawal would be refused, said before Confirm. The
    // server's `block_code` (backend withdrawal_gate.py) is null when nothing
    // stops it; `withdrawals_available` is absent then, so it defaults true.
    @JsonKey(name: 'withdrawals_available', fromJson: _trueUnlessFalse)
    @Default(true)
    bool withdrawalsAvailable,
    @JsonKey(name: 'block_code') String? blockCode,
    @JsonKey(name: 'block_until') String? blockUntil,
    @JsonKey(name: 'message') String? message,
    // The next automatic payout (`next_payout.at`), null when payouts here
    // are on request.
    @JsonKey(name: 'next_payout', fromJson: _nextPayoutAt) String? nextPayoutAt,
    // Withdraw early costs only the provider's fee (owner rule): the
    // provider's name and SaaradhiGo's own fee, as the server says them.
    @JsonKey(name: 'instant', fromJson: _instantProvider)
    String? instantProvider,
    @JsonKey(readValue: _readSaaradhigoFee) String? saaradhigoFee,
    // Whether Withdraw now (instant, at the provider's fee) is on here.
    @JsonKey(readValue: _readInstantAvailable, fromJson: boolFromJson)
    @Default(false)
    bool instantAvailable,
  }) = _WithdrawalBalanceModel;

  factory WithdrawalBalanceModel.fromJson(Map<String, dynamic> json) =>
      _$WithdrawalBalanceModelFromJson(json);
}

bool _trueUnlessFalse(dynamic v) => v != false;

String? _nextPayoutAt(dynamic v) => v is Map ? v['at']?.toString() : null;

String? _instantProvider(dynamic v) {
  final p = v is Map ? v['provider']?.toString().trim() : null;
  return (p == null || p.isEmpty) ? null : p;
}

Object? _readInstantAvailable(Map json, String _) {
  final i = json['instant'];
  return i is Map ? i['available'] : null;
}

Object? _readSaaradhigoFee(Map json, String _) {
  final i = json['instant'];
  return i is Map ? i['saaradhigo_fee']?.toString() : null;
}
