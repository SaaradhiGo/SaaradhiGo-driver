/// The ride-request notification: a full-screen alert that rings and vibrates
/// like a call until the offer is answered or runs out.
///
/// Built from the offer alone (a pure function), so what it asks of Android is
/// testable without a phone. Posting it is plugin glue, kept thin.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'push_offer.dart';

/// Android's FLAG_INSISTENT: repeat the sound until the notification is
/// cancelled or times out.
const int _flagInsistent = 4;

/// Our own two-tone ring (`res/raw/sg_ride_ring.wav`). The phone's ringtone is
/// not used: a phone with none set (the Moto G) played nothing at all.
const RawResourceAndroidNotificationSound rideRequestSound =
    RawResourceAndroidNotificationSound('sg_ride_ring');

/// Channels whose sound is the phone's ringtone; replaced by [rideRequestsChannel]
/// (a channel's sound cannot change after it is created).
const retiredRideChannelIds = ['ride_requests', 'ride_offers_v1'];

/// Ring, pause, ring: the pattern the call-style alert vibrates with.
final Int64List rideRequestVibration = Int64List.fromList([
  0,
  800,
  400,
  800,
  400,
  800,
]);

/// The channel ride requests are posted to. Importance and sound are fixed when
/// a channel is created, so this id is new (`ride_requests_v2`); the earlier
/// ones are deleted ([retireOldRideChannels]).
final AndroidNotificationChannel rideRequestsChannel =
    AndroidNotificationChannel(
      'ride_requests_v2',
      'Ride requests',
      description:
          'A rider is requesting a trip. Rings and shows full screen, like a '
          'call.',
      importance: Importance.max,
      playSound: true,
      sound: rideRequestSound,
      enableVibration: true,
      vibrationPattern: rideRequestVibration,
      audioAttributesUsage: AudioAttributesUsage.notificationRingtone,
      showBadge: false,
    );

/// Removes the earlier ride-request channels, whose sound was the phone's
/// ringtone. Safe to call every time.
Future<void> retireOldRideChannels(
  AndroidFlutterLocalNotificationsPlugin? android,
) async {
  if (android == null) return;
  for (final id in retiredRideChannelIds) {
    await android.deleteNotificationChannel(channelId: id);
  }
}

/// What a notification says when the server sent no words of its own.
const defaultOfferTitle = 'New ride request';
const defaultOfferBody = 'A rider is requesting a trip';

/// How long an offer notification stays up: until the server's own expiry,
/// else the accept window. Never less than a second.
Duration offerLifetime(PushOffer offer, DateTime now) {
  final expiry = offer.expiresAt;
  final left = expiry == null
      ? const Duration(seconds: 90)
      : expiry.difference(now);
  return left < const Duration(seconds: 1) ? const Duration(seconds: 1) : left;
}

/// The Android half: high priority, call category, full-screen intent, ringing,
/// vibrating, ongoing (cannot be swiped away) and timing out with the offer.
///
/// [silent] is for an offer that arrives while the app is open: the in-app
/// offer screen rings itself, so the notification adds nothing audible.
AndroidNotificationDetails offerNotificationDetails(
  PushOffer offer, {
  required DateTime now,
  bool silent = false,
}) {
  return AndroidNotificationDetails(
    rideRequestsChannel.id,
    rideRequestsChannel.name,
    channelDescription: rideRequestsChannel.description,
    importance: Importance.max,
    priority: Priority.high,
    category: AndroidNotificationCategory.call,
    fullScreenIntent: true,
    ongoing: true,
    autoCancel: false,
    timeoutAfter: offerLifetime(offer, now).inMilliseconds,
    visibility: NotificationVisibility.public,
    playSound: !silent,
    sound: rideRequestSound,
    enableVibration: !silent,
    vibrationPattern: rideRequestVibration,
    audioAttributesUsage: AudioAttributesUsage.notificationRingtone,
    additionalFlags: silent ? null : Int32List.fromList([_flagInsistent]),
    silent: silent,
    ticker: defaultOfferTitle,
  );
}

/// The payload a tap carries back: enough to rebuild the offer.
String offerNotificationPayload(PushOffer offer) => jsonEncode(offer.toJson());

/// The offer inside a notification [payload], or null when it is not ours.
/// An older payload that is just the trip id still reads.
PushOffer? offerFromNotificationPayload(
  String? payload, {
  required PushOfferSource source,
}) {
  if (payload == null || payload.isEmpty) return null;
  final asId = int.tryParse(payload);
  if (asId != null) {
    return PushOffer(tripId: asId, source: source);
  }
  try {
    final json = jsonDecode(payload);
    if (json is! Map) return null;
    return PushOffer.fromJson(Map<String, dynamic>.from(json), source: source);
  } catch (_) {
    return null;
  }
}

/// Creates the channel and posts the notification for [offer]. The channel is
/// created every time: it is a no-op once it exists, and a background isolate
/// cannot assume the app ever created it.
Future<void> postRideRequest(
  FlutterLocalNotificationsPlugin plugin,
  PushOffer offer, {
  required DateTime now,
  bool silent = false,
}) async {
  final android = plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();
  await retireOldRideChannels(android);
  await android?.createNotificationChannel(rideRequestsChannel);
  await plugin.show(
    // The trip id doubles as the notification id, so a second push for the
    // same trip replaces the first rather than stacking.
    id: offer.tripId,
    title: offer.title ?? defaultOfferTitle,
    body: offer.body ?? defaultOfferBody,
    notificationDetails: NotificationDetails(
      android: offerNotificationDetails(offer, now: now, silent: silent),
    ),
    payload: offerNotificationPayload(offer),
  );
}
