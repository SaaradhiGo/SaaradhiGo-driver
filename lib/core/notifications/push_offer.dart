/// A ride offer that arrived over push, parsed from the server's own payload.
///
/// THE PAYLOAD IS NOT NEGOTIABLE
/// -----------------------------
/// `servers/ride/dispatch.py::_enqueue_offer_pushes` sends a DATA-ONLY
/// message (round 5; no notification block, so the app shows it itself, as a
/// full-screen alert that rings):
///
///     data: {'type': 'ride_request', 'trip_id': '<id>',
///            'expires_at': '<ISO>', 'vehicle_type': '<class>',
///            'title': ..., 'body': ...}
///
/// An older server still sends `title`/`body` as a notification block and only
/// `trip_id` and `type` as data; both shapes parse here.
///
/// `send_push_notification_task` stringifies every value
/// (`{str(k): str(v) for ...}`), so `trip_id` arrives as a **String** even
/// though the WebSocket frame carries it as an int. Parsing has to accept
/// both, which is the kind of difference that is invisible until a driver
/// taps a notification and nothing happens.
library;

/// Where an offer came from. Determines what the app is allowed to assume.
enum PushOfferSource {
  /// `onMessage` — the app was in the foreground when it arrived.
  foreground,

  /// `onMessageOpenedApp` — the driver tapped the notification while the app
  /// was backgrounded.
  openedFromBackground,

  /// `getInitialMessage` — the driver tapped the notification and the app
  /// was not running at all.
  openedFromTerminated,
}

/// The trip of a silent `{"type": "offer_closed", "trip_id": "<id>"}` push
/// (round 16): another driver took the offer or the rider cancelled, so its
/// notification must stop ringing. Null for any other message.
int? offerClosedTripId(Map<String, dynamic> data) {
  if (data['type'] != 'offer_closed') return null;
  final raw = data['trip_id'];
  return raw is num ? raw.toInt() : int.tryParse('$raw');
}

class PushOffer {
  const PushOffer({
    required this.tripId,
    required this.source,
    this.title,
    this.body,
    this.sentAt,
    this.expiresAt,
    this.vehicleType,
    this.acceptRequested = false,
  });

  final int tripId;

  /// True when the driver pressed Accept on the notification itself. The app
  /// then accepts the offer as soon as it is presented, through the same path
  /// as the in-app Accept. Never stored or sent.
  final bool acceptRequested;

  /// This offer, marked as accepted from the notification.
  PushOffer withAcceptRequested() => PushOffer(
    tripId: tripId,
    source: source,
    title: title,
    body: body,
    sentAt: sentAt,
    expiresAt: expiresAt,
    vehicleType: vehicleType,
    acceptRequested: true,
  );
  final PushOfferSource source;
  final String? title;
  final String? body;

  /// The vehicle class the offer is for (`vehicle_type`), when sent.
  final String? vehicleType;

  /// When FCM says the server sent this, when it says anything.
  ///
  /// The only way to tell a fresh offer from one that has been sitting in a
  /// notification shade: the payload carries no expiry field, and a push can
  /// be delivered minutes late or tapped hours later. Compared against the
  /// backend's own `TRIP_ACCEPT_TIMEOUT_SECONDS` (90s), after which
  /// `auto_cancel_trip` has closed the trip regardless.
  final DateTime? sentAt;

  /// When the server says this offer stops being acceptable.
  ///
  /// Added to the dispatch payload so this app stops guessing. It used to
  /// compare [sentAt] against a hard-coded 90 seconds copied from the
  /// backend's `TRIP_ACCEPT_TIMEOUT_SECONDS` -- a guess about server
  /// behaviour living in a client, which goes quietly wrong the moment the
  /// timeout is retuned. When present this is authoritative; when absent the
  /// old heuristic still applies, so an older server build keeps working.
  final DateTime? expiresAt;

  /// True when the driver got here by tapping the notification, so the app
  /// should take them to the offer rather than waiting for them to notice it.
  bool get wasTapped => source != PushOfferSource.foreground;

  /// Parse a dispatch payload, or null when it is not a ride offer.
  ///
  /// Returns null rather than throwing: an unrecognised push must never be
  /// able to crash the app, and the server sends other notification types
  /// through the same channel (trip updates, ops alerts, marketing).
  static PushOffer? tryParse(
    Map<String, dynamic> data, {
    required PushOfferSource source,
    String? title,
    String? body,
    DateTime? sentAt,
  }) {
    if (data['type'] != 'ride_request') return null;

    final tripId = _asInt(data['trip_id']);
    if (tripId == null) return null;

    return PushOffer(
      tripId: tripId,
      source: source,
      title: title ?? _asText(data['title']),
      body: body ?? _asText(data['body']),
      sentAt: sentAt,
      expiresAt: _asUtcDate(data['expires_at']),
      vehicleType: _asText(data['vehicle_type']),
    );
  }

  /// This offer as the plain map the store and a notification payload keep.
  Map<String, String> toJson() => {
    'type': 'ride_request',
    'trip_id': '$tripId',
    'expires_at': ?expiresAt?.toUtc().toIso8601String(),
    'vehicle_type': ?vehicleType,
    'title': ?title,
    'body': ?body,
    'sent_at': ?sentAt?.toUtc().toIso8601String(),
  };

  /// Reads back what [toJson] wrote.
  static PushOffer? fromJson(
    Map<String, dynamic> json, {
    required PushOfferSource source,
  }) {
    final offer = tryParse(json, source: source);
    if (offer == null) return null;
    final sent = _asUtcDate(json['sent_at']);
    if (sent == null) return offer;
    return PushOffer(
      tripId: offer.tripId,
      source: source,
      title: offer.title,
      body: offer.body,
      sentAt: sent,
      expiresAt: offer.expiresAt,
      vehicleType: offer.vehicleType,
    );
  }

  static String? _asText(Object? raw) {
    final text = raw?.toString().trim();
    return text == null || text.isEmpty ? null : text;
  }

  /// This offer with its expiry measured from [receivedAt] on this phone's own
  /// clock: the time left when it was sent (`expires_at` minus FCM's send
  /// time, both from the servers' clocks) applied from receipt. A phone clock
  /// that is fast or slow then cannot drop a live offer or keep a dead one.
  /// Unchanged when either time is missing or the gap is implausible.
  PushOffer rebasedAt(DateTime receivedAt) {
    final sent = sentAt;
    final expiry = expiresAt;
    if (sent == null || expiry == null) return this;
    final left = expiry.difference(sent);
    if (left.isNegative || left > const Duration(minutes: 10)) return this;
    return PushOffer(
      tripId: tripId,
      source: source,
      title: title,
      body: body,
      sentAt: receivedAt.toUtc(),
      expiresAt: receivedAt.toUtc().add(left),
      vehicleType: vehicleType,
    );
  }

  /// True when the server's own expiry has passed. Null when it said nothing.
  bool? hasExpiredAt(DateTime now) {
    final expiry = expiresAt;
    if (expiry == null) return null;
    return now.isAfter(expiry);
  }

  static DateTime? _asUtcDate(Object? raw) {
    if (raw is DateTime) return raw;
    if (raw is String && raw.trim().isNotEmpty) {
      return DateTime.tryParse(raw.trim())?.toUtc();
    }
    return null;
  }

  /// How old this offer is, or null when FCM gave no send time.
  Duration? ageAt(DateTime now) {
    final sent = sentAt;
    if (sent == null) return null;
    final age = now.difference(sent);
    return age.isNegative ? Duration.zero : age;
  }

  static int? _asInt(Object? raw) {
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    // The server stringifies every data value, so this is the real case.
    if (raw is String) return int.tryParse(raw.trim());
    return null;
  }

  @override
  String toString() => 'PushOffer(trip $tripId, ${source.name})';
}
