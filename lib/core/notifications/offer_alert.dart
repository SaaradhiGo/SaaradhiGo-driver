import 'package:flutter/services.dart';

import '../utils/app_logger.dart';

/// What the driver has allowed for ride-request alerts.
class OfferPermissionState {
  const OfferPermissionState({
    required this.notifications,
    required this.fullScreen,
  });

  /// Notifications are on for this app (Android 13+ POST_NOTIFICATIONS).
  final bool notifications;

  /// The app may show a full-screen alert over the lock screen (Android 14+
  /// `canUseFullScreenIntent`; always true before).
  final bool fullScreen;

  bool get allGranted => notifications && fullScreen;

  /// Used where the platform cannot say (tests, other platforms): nothing to ask.
  static const granted = OfferPermissionState(
    notifications: true,
    fullScreen: true,
  );
}

/// The call-style ring and buzz while an offer is up, and the permissions that
/// let the offer reach a locked phone.
///
/// The platform side decides from the phone's own settings: sound and
/// vibration in normal mode, vibration only in vibrate mode, nothing in
/// silent mode or Do Not Disturb (Android ringer mode; the iOS switch).
///
/// [play] starts the ring and keeps it going (it loops, with a repeating
/// vibration) until [stop], and stops by itself after the offer's lifetime.
/// The offer screen calls [stop] when the driver accepts or declines, or the
/// offer runs out.
class OfferAlert {
  const OfferAlert([this._channel = const MethodChannel('saaradhigo/alert')]);

  final MethodChannel _channel;

  Future<void> play() => _call('offer');

  Future<void> stop() => _call('stopOffer');

  /// Notifications and full-screen alerts, as the OS reports them now.
  Future<OfferPermissionState> permissions() async {
    try {
      final raw = await _channel.invokeMapMethod<String, bool>(
        'offerPermissions',
      );
      if (raw == null) return OfferPermissionState.granted;
      return OfferPermissionState(
        notifications: raw['notifications'] ?? true,
        fullScreen: raw['fullScreen'] ?? true,
      );
    } on MissingPluginException {
      return OfferPermissionState.granted;
    } on PlatformException catch (e) {
      AppLogger.w('Offer permission check failed: ${e.message}');
      return OfferPermissionState.granted;
    }
  }

  /// Android 14+: the screen where "Full screen notifications" is switched on.
  Future<void> openFullScreenSettings() => _call('openFullScreenSettings');

  /// This app's notification settings (when the system prompt is used up).
  Future<void> openNotificationSettings() => _call('openNotificationSettings');

  Future<void> _call(String method) async {
    try {
      await _channel.invokeMethod<void>(method);
    } on MissingPluginException {
      // Tests and platforms without the channel: the card still shows.
    } on PlatformException catch (e) {
      AppLogger.w('Offer alert $method failed: ${e.message}');
    }
  }
}
