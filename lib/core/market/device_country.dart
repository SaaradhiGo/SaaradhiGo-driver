/// Which sign-in country to start on: the SIM's country, else the device
/// locale's, else India. Only India and the United States can sign in today.
library;

import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A country the sign-in screen offers.
enum SignInCountry {
  india(code: 'IN', callingCode: '91', flag: '🇮🇳'),
  usa(code: 'US', callingCode: '1', flag: '🇺🇸');

  const SignInCountry({
    required this.code,
    required this.callingCode,
    required this.flag,
  });

  /// ISO country code, upper case.
  final String code;

  /// Digits only, no plus.
  final String callingCode;
  final String flag;

  String get dialPrefix => '+$callingCode';

  /// IN -> India, US -> USA, anything else (or null) -> India.
  static SignInCountry fromIso(String? iso) =>
      (iso ?? '').trim().toUpperCase() == 'US' ? usa : india;
}

/// Reads the SIM country from Android (`TelephonyManager.getSimCountryIso`).
/// Null when there is no SIM, no plugin (iOS, tests) or the call fails.
Future<String?> readSimCountryIso([
  MethodChannel channel = const MethodChannel('saaradhigo/device'),
]) async {
  try {
    return await channel.invokeMethod<String>('simCountryIso');
  } on Object {
    return null;
  }
}

/// SIM country first, then the device locale's country, then India.
Future<SignInCountry> detectSignInCountry({
  Future<String?> Function()? simIso,
  String? Function()? localeCountry,
}) async {
  final sim = (await (simIso ?? readSimCountryIso)())?.trim() ?? '';
  if (sim.isNotEmpty) return SignInCountry.fromIso(sim);
  final locale =
      (localeCountry ?? () => PlatformDispatcher.instance.locale.countryCode)();
  return SignInCountry.fromIso(locale);
}

final deviceCountryProvider = FutureProvider<SignInCountry>(
  (ref) => detectSignInCountry(),
);
