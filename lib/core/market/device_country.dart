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

const _deviceChannel = MethodChannel('saaradhigo/device');

/// One ISO country from the `saaradhigo/device` channel (Android's TelephonyManager;
/// on iOS, which cannot read the SIM, the device's Region). Null when unknown, no
/// plugin (tests) or the call fails, so the caller can fall back.
Future<String?> _readIso(String method, MethodChannel channel) async {
  try {
    return await channel.invokeMethod<String>(method);
  } on Object {
    return null;
  }
}

/// `TelephonyManager.getSimCountryIso`.
Future<String?> readSimCountryIso([MethodChannel channel = _deviceChannel]) =>
    _readIso('simCountryIso', channel);

/// `TelephonyManager.getNetworkCountryIso`.
Future<String?> readNetworkCountryIso([
  MethodChannel channel = _deviceChannel,
]) => _readIso('networkCountryIso', channel);

/// SIM country first, then the network's, then the device locale's, then
/// India. Each lookup can be injected; a missing channel reads as empty, so
/// the locale decides.
Future<SignInCountry> detectSignInCountry({
  Future<String?> Function()? simIso,
  Future<String?> Function()? networkIso,
  String? Function()? localeCountry,
}) async {
  final sim = (await (simIso ?? readSimCountryIso)())?.trim() ?? '';
  if (sim.isNotEmpty) return SignInCountry.fromIso(sim);
  final network = (await (networkIso ?? readNetworkCountryIso)())?.trim() ?? '';
  if (network.isNotEmpty) return SignInCountry.fromIso(network);
  final locale =
      (localeCountry ?? () => PlatformDispatcher.instance.locale.countryCode)();
  return SignInCountry.fromIso(locale);
}

final deviceCountryProvider = FutureProvider<SignInCountry>(
  (ref) => detectSignInCountry(),
);
