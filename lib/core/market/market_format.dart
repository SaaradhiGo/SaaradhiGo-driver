/// Small helpers for code that is not a widget (and for widgets that are
/// not worth a provider): the current market's money symbol and phone prefix.
///
/// An amount the API sent WITH a currency (the withdrawal balance) is formatted
/// from that currency instead (core/utils/money_format.dart): the API wins.
library;

import 'market_config_store.dart';

/// The symbol of the configured market's currency; the rupee sign until
/// another market is configured.
String marketSymbol() => MarketConfigStore.instance.current.currencySymbol;

/// An amount in the market's money (owner, 1 Jan): India whole rupees show no
/// decimals ("₹598"), real paise stay ("₹216.46"); others keep their cents.
String marketAmount(num value) {
  final inr =
      MarketConfigStore.instance.current.currencyCode.toUpperCase() == 'INR';
  var digits = value.abs().toStringAsFixed(2);
  if (inr && digits.endsWith('.00')) {
    digits = digits.substring(0, digits.length - 3);
  }
  final neg = value < 0 && RegExp(r'[1-9]').hasMatch(digits);
  return '${neg ? '\u2212' : ''}${marketSymbol()}$digits';
}

/// The symbol for an amount: the API's own currency when it named one,
/// otherwise the market's.
String symbolFor(String? apiCurrency) {
  final code = (apiCurrency ?? '').trim().toUpperCase();
  if (code.isEmpty) return marketSymbol();
  if (code == 'INR') return '₹';
  if (code == 'USD') return r'$';
  return '$code ';
}
