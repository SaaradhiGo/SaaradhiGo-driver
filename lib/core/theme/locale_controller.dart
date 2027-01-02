/// The app language, by market: India offers Telugu, Hindi and English; the
/// United States English and Spanish. Persisted on the device. The default is
/// the phone's language when the market offers it, else English; a saved
/// choice wins only if the market offers it.
library;

import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../market/market_providers.dart';
import '../network/api_endpoints.dart';
import '../network/dio_client.dart';
import '../storage/secure_storage_service.dart';

/// The languages each market offers: India reads Telugu, Hindi or English;
/// the United States reads English or Spanish.
const kIndiaLanguages = ['te', 'hi', 'en'];
const kUsLanguages = ['en', 'es'];

/// The languages offered in [country] (an ISO code; anything but US is India).
List<String> languagesForCountry(String? country) =>
    (country ?? '').trim().toUpperCase() == 'US'
    ? kUsLanguages
    : kIndiaLanguages;

/// The language to use: a saved choice if this market offers it, else the
/// phone's language if this market offers it, else English.
String resolveLanguage({
  required String? country,
  String? system,
  String? saved,
}) {
  final allowed = languagesForCountry(country);
  if (saved != null && allowed.contains(saved)) return saved;
  if (system != null && allowed.contains(system)) return system;
  return 'en';
}

/// The locale the app is shown in: English is US English for a US account
/// and Indian English ("Cancelled") for an India account; the other languages
/// carry no region.
Locale withMarketRegion(Locale language, String? country) =>
    language.languageCode == 'en'
    ? Locale('en', (country ?? '').trim().toUpperCase() == 'US' ? 'US' : 'IN')
    : language;

final localeControllerProvider = NotifierProvider<LocaleController, Locale>(
  LocaleController.new,
);

class LocaleController extends Notifier<Locale> {
  static const prefsKey = 'driver_locale_v1';
  static const supported = [
    Locale('en'),
    Locale('te'),
    Locale('hi'),
    Locale('es'),
  ];

  static String _system = 'en';
  static String? _saved;
  static String _country = 'IN';

  /// Load the persisted language before the first frame. Never throws.
  ///
  /// [systemLanguage] stands in for the phone's language in tests.
  static Future<void> restore({String? systemLanguage}) async {
    _system = systemLanguage ?? PlatformDispatcher.instance.locale.languageCode;
    _country = 'IN';
    try {
      final prefs = await SharedPreferences.getInstance();
      _saved = prefs.getString(prefsKey);
    } catch (_) {
      _saved = null;
    }
  }

  /// The language the app currently starts in (after [restore]).
  @visibleForTesting
  static Locale get restored => Locale(
    resolveLanguage(country: _country, system: _system, saved: _saved),
  );

  @override
  Locale build() {
    // Watching the market re-applies the rule when the country changes: in
    // Telugu, switch to the US and the app goes to English.
    _country = ref.watch(marketConfigProvider).countryCode;
    return restored;
  }

  /// Choose a language. A language the market does not offer is ignored.
  Future<void> setLocale(Locale locale) async {
    var code = locale.languageCode;
    if (!supported.any((l) => l.languageCode == code)) code = 'en';
    if (!languagesForCountry(_country).contains(code)) return;
    _saved = code;
    state = Locale(code);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(prefsKey, code);
    } catch (_) {
      // Holds for this session.
    }
  }

  /// Keep the account's language (`preferred_language`) in step with the app,
  /// so pushes and server-written texts (offer, cancel, fee notes, the day's
  /// fee line) come in it. Round 22: the driver app never sent it, so a
  /// Spanish driver got English pushes. Sent at sign-in and on every change.
  /// Best effort: a failure (signed out, offline) is ignored.
  Future<void> syncToAccount({Future<void> Function(String code)? send}) async {
    final code = state.languageCode;
    try {
      if (send != null) {
        await send(code);
        return;
      }
      // No session (signing out, or a sign-in still storing its tokens): nothing to send.
      final token = await SecureStorageService.getAccessToken();
      if (token == null || token.isEmpty) return;
      await ref
          .read(dioClientProvider)
          .dio
          .patch(
            ApiEndpoints.updateProfile,
            data: {'preferred_language': code},
          );
    } catch (_) {
      // The next sign-in or change sends it again.
    }
  }
}
