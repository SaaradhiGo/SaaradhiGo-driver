import 'package:shared_preferences/shared_preferences.dart';

class LocalStorageService {
  static SharedPreferences? _prefs;

  static Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
  }

  static const _keyIsOnboardingComplete = 'is_onboarding_complete';
  static const _keyActiveTripId = 'active_trip_id';

  static Future<void> setOnboardingComplete(bool complete) async {
    await _prefs?.setBool(_keyIsOnboardingComplete, complete);
  }

  static bool isOnboardingComplete() {
    return _prefs?.getBool(_keyIsOnboardingComplete) ?? false;
  }

  static const _keyOfferPermissionsExplained = 'offer_permissions_explained';
  static const _keyBgLocationExplained = 'bg_location_explained';

  /// The driver has been told why ride requests need notifications and
  /// full-screen alerts (once per sign-in: [clearAll] resets it).
  static bool offerPermissionsExplained() =>
      _prefs?.getBool(_keyOfferPermissionsExplained) ?? false;

  static Future<void> setOfferPermissionsExplained() async {
    await _prefs?.setBool(_keyOfferPermissionsExplained, true);
  }

  /// The background-location disclosure was offered on going online.
  static bool bgLocationExplained() =>
      _prefs?.getBool(_keyBgLocationExplained) ?? false;

  static Future<void> setBgLocationExplained() async {
    await _prefs?.setBool(_keyBgLocationExplained, true);
  }

  static Future<void> setActiveTripId(String tripId) async {
    await _prefs?.setString(_keyActiveTripId, tripId);
  }

  static Future<void> clearActiveTripId() async {
    await _prefs?.remove(_keyActiveTripId);
  }

  static String? getActiveTripId() {
    return _prefs?.getString(_keyActiveTripId);
  }

  /// Device choices that outlive a session (owner brief: the driver's
  /// appearance choice survives logout). Never removed by [clearAll].
  /// Language follows the device owner, and the OTP rate limit must not
  /// reset by signing out.
  static const keptAcrossSessions = {
    'driver_appearance_mode_v1',
    'driver_locale_v1',
    'otp_rate_limit_timestamps',
  };

  /// Clears this install's session data, keeping [keptAcrossSessions].
  static Future<void> clearAll() async {
    final prefs = _prefs;
    if (prefs == null) return;
    for (final key in prefs.getKeys().toList()) {
      if (!keptAcrossSessions.contains(key)) await prefs.remove(key);
    }
  }
}
