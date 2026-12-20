/// The app language: English, Telugu or Hindi. Persisted on the device;
/// A first launch follows the phone's language when it is Telugu, Hindi or
/// English (anything else starts in English); a saved choice always wins.
library;

import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

final localeControllerProvider = NotifierProvider<LocaleController, Locale>(
  LocaleController.new,
);

class LocaleController extends Notifier<Locale> {
  static const prefsKey = 'driver_locale_v1';
  static const supported = [Locale('en'), Locale('te'), Locale('hi')];

  static Locale _restored = const Locale('en');

  /// Load the persisted language before the first frame. Never throws.
  ///
  /// [systemLanguage] stands in for the phone's language in tests.
  static Future<void> restore({String? systemLanguage}) async {
    final system = _parse(
      systemLanguage ?? PlatformDispatcher.instance.locale.languageCode,
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(prefsKey);
      _restored = saved == null ? system : _parse(saved);
    } catch (_) {
      _restored = system;
    }
  }

  /// The language the app currently starts in (after [restore]).
  @visibleForTesting
  static Locale get restored => _restored;

  static Locale _parse(String? code) => supported.firstWhere(
    (l) => l.languageCode == code,
    orElse: () => const Locale('en'),
  );

  @override
  Locale build() => _restored;

  Future<void> setLocale(Locale locale) async {
    final next = _parse(locale.languageCode);
    _restored = next;
    state = next;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(prefsKey, next.languageCode);
    } catch (_) {
      // Holds for this session.
    }
  }
}
