/// The ride-request notification: a full-screen alert that rings and vibrates
/// like a call until the offer is answered or runs out.
///
/// Built from the offer alone (a pure function), so what it asks of Android is
/// testable without a phone. Posting it is plugin glue, kept thin.
library;

import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show Locale;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../l10n/app_localizations.dart' show lookupAppLocalizations;
import '../../ui/sg_text.dart';
import 'pending_offer_store.dart';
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

/// Action ids of the notification's buttons.
const offerActionAccept = 'accept';
const offerActionDecline = 'decline';

/// What a notification response asks for.
enum OfferResponseKind { open, accept, decline }

/// A plain tap (no action id) opens the offer; the buttons carry their id.
OfferResponseKind offerResponseKind(String? actionId) => switch (actionId) {
  offerActionAccept => OfferResponseKind.accept,
  offerActionDecline => OfferResponseKind.decline,
  _ => OfferResponseKind.open,
};

/// The Accept and Decline buttons. Accept opens the app (the accept runs there,
/// with the app's own session); Decline needs no screen and clears itself.
List<AndroidNotificationAction> offerNotificationActions({
  String acceptLabel = 'Accept',
  String declineLabel = 'Decline',
}) => [
  AndroidNotificationAction(
    offerActionAccept,
    acceptLabel,
    showsUserInterface: true,
    cancelNotification: true,
  ),
  AndroidNotificationAction(
    offerActionDecline,
    declineLabel,
    cancelNotification: true,
  ),
];

/// iOS: the category that gives an offer notification its Accept and Decline
/// buttons. Registered once, at plugin initialisation.
const offerDarwinCategoryId = 'ride_offer';

List<DarwinNotificationCategory> offerDarwinCategories({
  String acceptLabel = 'Accept',
  String declineLabel = 'Decline',
}) => [
  DarwinNotificationCategory(
    offerDarwinCategoryId,
    actions: [
      DarwinNotificationAction.plain(
        offerActionAccept,
        acceptLabel,
        options: {DarwinNotificationActionOption.foreground},
      ),
      DarwinNotificationAction.plain(
        offerActionDecline,
        declineLabel,
        options: {DarwinNotificationActionOption.destructive},
      ),
    ],
  ),
];

/// The iOS half. iOS has no full-screen intent; a time-sensitive alert is the
/// closest: it breaks through Focus and the scheduled summary.
DarwinNotificationDetails offerDarwinNotificationDetails({bool silent = false}) =>
    DarwinNotificationDetails(
      presentAlert: true,
      presentBanner: true,
      presentList: true,
      presentSound: !silent,
      interruptionLevel: InterruptionLevel.timeSensitive,
      categoryIdentifier: offerDarwinCategoryId,
      threadIdentifier: offerDarwinCategoryId,
    );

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
  String acceptLabel = 'Accept',
  String declineLabel = 'Decline',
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
    actions: offerNotificationActions(
      acceptLabel: acceptLabel,
      declineLabel: declineLabel,
    ),
    ticker: defaultOfferTitle,
  );
}

/// The offer a notification response stands for, with Accept marked. Null for
/// Decline (nothing to present) or a payload that is not ours.
PushOffer? offerFromNotificationResponse({
  required String? actionId,
  required String? payload,
  required PushOfferSource source,
}) {
  final kind = offerResponseKind(actionId);
  if (kind == OfferResponseKind.decline) return null;
  final offer = offerFromNotificationPayload(payload, source: source);
  if (offer == null) return null;
  return kind == OfferResponseKind.accept ? offer.withAcceptRequested() : offer;
}

/// Decline pressed on the notification. In-app Decline makes no server call
/// (the offer lapses server-side), so this does the same: the trip is
/// remembered as answered, so a late push for it never rings. Needs no auth.
///
/// Round 16: the notification is also cancelled here, by its id (the trip id).
/// The action's own `cancelNotification` did not take it down on the Moto, so
/// the insistent ring went on after Decline until the offer expired.
Future<void> declineOfferFromNotification(
  String? payload, {
  PendingOfferStore store = const PendingOfferStore(),
  Future<void> Function(int id)? cancel,
}) async {
  final offer = offerFromNotificationPayload(
    payload,
    source: PushOfferSource.openedFromBackground,
  );
  if (offer == null) return;
  try {
    await (cancel ?? _cancelNotification)(offer.tripId);
  } on Object {
    // Still remembered as answered below; the notification times out by itself.
  }
  await store.markAnswered(offer.tripId);
}

Future<void> _cancelNotification(int id) =>
    FlutterLocalNotificationsPlugin().cancel(id: id);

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
  final l = lookupAppLocalizations(Locale(SgText.languageCode));
  await plugin.show(
    // The trip id doubles as the notification id, so a second push for the
    // same trip replaces the first rather than stacking.
    id: offer.tripId,
    title: offer.title ?? defaultOfferTitle,
    body: offer.body ?? defaultOfferBody,
    notificationDetails: NotificationDetails(
      android: offerNotificationDetails(
        offer,
        now: now,
        silent: silent,
        acceptLabel: l.offerAccept,
        declineLabel: l.offerDecline,
      ),
      iOS: offerDarwinNotificationDetails(silent: silent),
    ),
    payload: offerNotificationPayload(offer),
  );
}
