/// The Firebase-backed [PushTransport]. Deliberately thin.
///
/// Everything here is plugin glue that cannot run under `flutter test`. The
/// logic worth testing -- parsing, deduplication, stale rejection, token
/// registration, logout cleanup -- lives above the seam and is covered there.
/// Keep this file boring; if a decision starts to live in it, move the
/// decision up.
library;

import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../utils/app_logger.dart';
import 'offer_notification.dart';
import 'pending_offer_store.dart';
import 'push_notice.dart';
import 'push_offer.dart';
import 'push_transport.dart';

// iOS asks no permission here: requestPermissionAndToken() is the one prompt.
// Without iOS settings, initialize() throws on iOS and push would be off.
final _androidInit = InitializationSettings(
  android: const AndroidInitializationSettings('@drawable/ic_stat_notify'),
  iOS: DarwinInitializationSettings(
    requestAlertPermission: false,
    requestBadgePermission: false,
    requestSoundPermission: false,
    notificationCategories: offerDarwinCategories(),
  ),
);

/// Decline pressed on a ride-request notification while the app is not in
/// front. Runs in a background isolate: it touches no session and no network
/// (no token refresh: refresh tokens are single-use). Plain preferences only.
@pragma('vm:entry-point')
Future<void> driverNotificationBackgroundResponse(
  NotificationResponse response,
) async {
  try {
    if (offerResponseKind(response.actionId) != OfferResponseKind.decline) {
      return;
    }
    await declineOfferFromNotification(response.payload);
  } on Object catch (e) {
    AppLogger.w('Could not decline the offer from its notification: $e');
  }
}

/// Handles a data message while the app is backgrounded or terminated.
///
/// Must be a top-level function: Android runs it in a separate isolate with
/// no access to anything the main isolate has set up, and it cannot touch the
/// UI or the provider container.
///
/// A ride offer is now DATA-ONLY (round 5), so nothing shows it unless this
/// does: it posts the full-screen, ringing ride-request notification and keeps
/// a copy where the app finds it, so an app opened from the launcher (not from
/// the notification) still shows the offer. An older server still sends a
/// notification block; the system shows that one, and only the copy is kept.
@pragma('vm:entry-point')
Future<void> driverPushBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
  } catch (_) {
    // The offer can still be shown below: it needs no Firebase.
  }
  final closed = offerClosedTripId(message.data);
  if (closed != null) {
    // Round 16: the offer is gone; stop its ringing and never ring for it again.
    try {
      final plugin = FlutterLocalNotificationsPlugin();
      await plugin.initialize(settings: _androidInit);
      await plugin.cancel(id: closed);
      await const PendingOfferStore().markAnswered(closed);
    } on Object catch (e) {
      AppLogger.w('Could not clear a closed offer: $e');
    }
    return;
  }
  try {
    final now = DateTime.now();
    final parsed = PushOffer.tryParse(
      message.data,
      source: PushOfferSource.openedFromBackground,
      title: message.notification?.title,
      body: message.notification?.body,
      sentAt: message.sentTime,
    );
    if (parsed == null) return;
    // Time left is measured from receipt, not against this phone's clock.
    final offer = parsed.rebasedAt(now);
    if (offer.hasExpiredAt(now) == true) return;
    // A trip the driver already answered, or any push while they are on a
    // trip, must not ring: neither stored nor posted.
    final store = const PendingOfferStore();
    if (await store.shouldSkip(offer.tripId, now: now)) return;
    await store.put(offer, now: now);
    if (message.notification != null) return;
    final plugin = FlutterLocalNotificationsPlugin();
    await plugin.initialize(settings: _androidInit);
    await postRideRequest(plugin, offer, now: now);
  } on Object catch (e) {
    AppLogger.w('Could not show the ride request from the background: $e');
  }
}

class FirebasePushTransport implements PushTransport {
  FirebasePushTransport({
    FirebaseMessaging? messaging,
    FlutterLocalNotificationsPlugin? localNotifications,
  }) : _injectedMessaging = messaging,
       _local = localNotifications ?? FlutterLocalNotificationsPlugin();

  final FirebaseMessaging? _injectedMessaging;
  final FlutterLocalNotificationsPlugin _local;

  FirebaseMessaging get _messaging =>
      _injectedMessaging ?? FirebaseMessaging.instance;

  final _foreground = StreamController<PushOffer>.broadcast();
  final _opened = StreamController<PushOffer>.broadcast();
  final _tokenRefresh = StreamController<String>.broadcast();

  final List<StreamSubscription<Object?>> _subscriptions = [];
  // Per process, not per transport: a container rebuilt after sign-out must
  // not replay the launch offer meant for the previous driver.
  static bool _initialOfferTaken = false;

  @override
  Stream<PushOffer> get onForegroundOffer => _foreground.stream;

  @override
  Stream<PushOffer> get onOpenedOffer => _opened.stream;

  @override
  Stream<String> get onTokenRefresh => _tokenRefresh.stream;

  @override
  Future<PushAvailability> initialize() async {
    try {
      await Firebase.initializeApp();
    } on Object catch (e) {
      // The expected state until android/app/google-services.json exists.
      // Not an error: the app dispatches over the WebSocket without push.
      AppLogger.w('FCM unavailable: Firebase could not start ($e)');
      return const PushAvailability.unavailable(
        PushUnavailableReason.notConfigured,
      );
    }

    try {
      FirebaseMessaging.onBackgroundMessage(driverPushBackgroundHandler);

      final android = _local
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await retireOldRideChannels(android);
      await android?.createNotificationChannel(rideRequestsChannel);

      // v22 takes named parameters. A tap on the ride-request notification
      // (app running) comes back here with the offer in its payload.
      await _local.initialize(
        settings: _androidInit,
        onDidReceiveNotificationResponse: (response) {
          if (offerResponseKind(response.actionId) ==
              OfferResponseKind.decline) {
            unawaited(declineOfferFromNotification(response.payload));
            return;
          }
          final offer = offerFromNotificationResponse(
            actionId: response.actionId,
            payload: response.payload,
            source: PushOfferSource.openedFromBackground,
          );
          if (offer != null) _opened.add(offer);
        },
        onDidReceiveBackgroundNotificationResponse:
            driverNotificationBackgroundResponse,
      );
      _subscriptions.add(
        FirebaseMessaging.onMessage.listen((message) {
          final closed = offerClosedTripId(message.data);
          if (closed != null) {
            unawaited(dismissOffer(closed, answered: true));
            return;
          }
          final offer = _parse(message, PushOfferSource.foreground);
          // Received just now: measure the time left from now.
          if (offer != null) {
            _foreground.add(offer.rebasedAt(DateTime.now()));
          } else {
            PushNotices.instance.received(_notice(message));
          }
        }),
      );

      _subscriptions.add(
        FirebaseMessaging.onMessageOpenedApp.listen((message) {
          final offer = _parse(message, PushOfferSource.openedFromBackground);
          if (offer != null) {
            _opened.add(offer);
          } else if (offerClosedTripId(message.data) == null) {
            PushNotices.instance.tapped(_notice(message));
          }
        }),
      );

      _subscriptions.add(
        _messaging.onTokenRefresh.listen((token) {
          if (token.isNotEmpty) _tokenRefresh.add(token);
        }),
      );

      return const PushAvailability.available();
    } on Object catch (e) {
      AppLogger.w('FCM unavailable: $e');
      return const PushAvailability.unavailable(
        PushUnavailableReason.unsupported,
      );
    }
  }

  @override
  Future<String?> requestPermissionAndToken() async {
    try {
      final settings = await _messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      final granted =
          settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;
      if (!granted) {
        AppLogger.w('Notification permission not granted; push is off');
        return null;
      }
      await _waitForApnsToken();
      return await _messaging.getToken();
    } on Object catch (e) {
      AppLogger.w('Could not obtain an FCM token: $e');
      return null;
    }
  }

  /// iOS: FCM has no token until APNs has given the app one, and getToken()
  /// throws until then. Waits up to five seconds; a no-op elsewhere.
  Future<void> _waitForApnsToken() async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return;
    for (var i = 0; i < 20; i++) {
      if (await _messaging.getAPNSToken() != null) return;
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
  }

  @override
  Future<String?> currentToken() async {
    try {
      await _waitForApnsToken();
      return await _messaging.getToken();
    } on Object catch (e) {
      AppLogger.w('Could not read the FCM token: $e');
      return null;
    }
  }

  PushNotice _notice(RemoteMessage message) => PushNotice.fromData(
    message.data,
    title: message.notification?.title,
    body: message.notification?.body,
  );

  @override
  Future<PushOffer?> takeInitialOffer() async {
    if (_initialOfferTaken) return null;
    _initialOfferTaken = true;
    try {
      // Bounded: on older plugins under UIScene this never completed (iOS round 1).
      final message = await _messaging
          .getInitialMessage()
          .timeout(const Duration(seconds: 3), onTimeout: () => null);
      if (message != null) {
        final offer = _parse(message, PushOfferSource.openedFromTerminated);
        if (offer == null && offerClosedTripId(message.data) == null) {
          PushNotices.instance.tapped(_notice(message));
        }
        return offer;
      }
      // A data-only offer has no FCM launch message: the app was opened by
      // the notification this app posted itself.
      final launch = await _local.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp == true) {
        return offerFromNotificationResponse(
          actionId: launch?.notificationResponse?.actionId,
          payload: launch?.notificationResponse?.payload,
          source: PushOfferSource.openedFromTerminated,
        );
      }
      return null;
    } on Object catch (e) {
      AppLogger.w('Could not read the launch notification: $e');
      return null;
    }
  }

  @override
  Future<void> showOfferNotification(PushOffer offer) async {
    // Android does not display a notification for a message that arrives in
    // the foreground. With the app open the offer screen rings itself, so
    // nothing is posted; with the screen off or another app on top, the same
    // full-screen, ringing notification as in the background is.
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      return;
    }
    try {
      await postRideRequest(_local, offer, now: DateTime.now());
    } on Object catch (e) {
      AppLogger.w('Could not show the offer notification: $e');
    }
  }

  @override
  Future<List<PushOffer>> liveStoredOffers() async {
    try {
      return await const PendingOfferStore().live();
    } on Object catch (e) {
      AppLogger.w('Could not read the stored offers: $e');
      return const [];
    }
  }

  @override
  Future<void> silenceOffer(int tripId) async {
    try {
      await _local.cancel(id: tripId);
    } on Object catch (e) {
      AppLogger.w('Could not silence the offer notification: $e');
    }
  }

  @override
  Future<void> dismissOffer(int tripId, {bool answered = false}) async {
    await silenceOffer(tripId);
    try {
      final store = const PendingOfferStore();
      if (answered) {
        await store.markAnswered(tripId);
      } else {
        await store.remove(tripId);
      }
    } on Object catch (e) {
      AppLogger.w('Could not clear the stored offer: $e');
    }
  }

  @override
  Future<void> deleteToken() async {
    try {
      await _messaging.deleteToken();
    } on Object catch (e) {
      // Best effort. The server-side clear is the one that matters, because
      // it is what stops a push being addressed to this device at all.
      AppLogger.w('Could not delete the FCM token: $e');
    }
  }

  PushOffer? _parse(RemoteMessage message, PushOfferSource source) {
    return PushOffer.tryParse(
      message.data,
      source: source,
      title: message.notification?.title,
      body: message.notification?.body,
      sentAt: message.sentTime,
    );
  }

  @override
  Future<void> dispose() async {
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    _subscriptions.clear();
    await _foreground.close();
    await _opened.close();
    await _tokenRefresh.close();
  }
}
