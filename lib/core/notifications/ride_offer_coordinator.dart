/// One place that decides whether a ride offer is shown to the driver.
///
/// TWO CHANNELS, ONE DRIVER
/// ------------------------
/// `servers/ride/dispatch.py` announces every offer twice: a `ride_request`
/// frame on the driver's dispatch WebSocket, and an FCM push to the same
/// driver. That is deliberate — the socket is only connected while the app is
/// running and reachable, and push is what reaches a backgrounded or
/// terminated app — but it means both can arrive for the same trip, and
/// without a single arbiter the driver gets the bottom sheet twice.
///
/// WHAT A PUSH CAN AND CANNOT DO
/// -----------------------------
/// The push carries `{trip_id, type}` and nothing else, and
/// `GET /ride/trip/<id>/` refuses a driver who is not yet **assigned** — only
/// the rider and the assigned driver may read a trip. So a push cannot
/// populate the offer sheet: there is no API that will tell an un-assigned
/// driver who the rider is or where they are.
///
/// Therefore a push does one job: bring the app forward and make sure the
/// dispatch socket is connected, so the socket's own `ride_request` frame can
/// supply the details. If no frame arrives within [socketGrace], the offer is
/// gone — a wave moved on, or the trip was taken or cancelled — and the
/// driver is told that rather than shown a sheet that cannot be accepted.
///
/// ROUND 5: THE OFFER IS NOT LOST ANY MORE
/// The dispatch socket frame is sent once. An app that was in the background
/// or closed had no socket, so the frame went nowhere, and opening the app
/// from the launcher found nothing. The push now carries `expires_at` and
/// `vehicle_type`, and the background handler keeps a copy of every offer. So:
///
///   * the app reads those copies when it starts and each time it comes
///     forward ([restoreLiveOffers]);
///   * if the socket still has not described a live offer after a short wait,
///     the offer is presented from the push alone (the vehicle class and the
///     countdown), because Accept needs only the trip id -- the full trip
///     arrives with the acceptance. The offer is then not "gone"; it is
///     answerable until the server's own `expires_at`.
///   * a push with no `expires_at` (an older server) behaves as before.
///
/// STALENESS
/// ---------
/// The payload has no expiry field, and a push can be delivered late or
/// tapped hours later from the notification shade. The backend schedules
/// `auto_cancel_trip` with `TRIP_ACCEPT_TIMEOUT_SECONDS` (90s), after which
/// the trip is closed no matter what the driver does. An offer older than
/// that is dead on arrival, so it is dropped silently instead of waking a
/// driver for a ride nobody can give them.
library;

import 'dart:async';

import '../utils/app_logger.dart';
import 'push_offer.dart';
import 'push_transport.dart';

/// Why the coordinator did or did not act on an announcement.
enum OfferDecision {
  /// Shown to the driver.
  presented,

  /// A push arrived; the app is being brought forward and the socket asked
  /// for details.
  awaitingSocketDetails,

  /// Already presented or already accepted/declined this session.
  duplicate,

  /// Older than the backend's accept timeout.
  stale,

  /// The driver is already on a trip.
  busy,

  /// A push for a trip whose details never arrived.
  expired,
}

/// An offer that is ready to show, with the socket payload behind it.
class PresentableOffer {
  const PresentableOffer({
    required this.tripId,
    required this.payload,
    required this.cameFromPush,
    this.acceptNow = false,
  });

  final int tripId;

  /// The raw `ride_request` frame. The sheet reads this.
  final Map<String, dynamic> payload;

  /// True when a push announced this trip first, so the driver is expecting
  /// it and the app should move straight to the offer.
  final bool cameFromPush;

  /// The driver already pressed Accept on the notification: accept straight
  /// away, through the same path as the in-app Accept, without the card.
  final bool acceptNow;
}

class RideOfferCoordinator {
  RideOfferCoordinator({
    required PushTransport transport,
    required bool Function() hasActiveTrip,
    this.offerLifetime = const Duration(seconds: 90),
    this.socketGrace = const Duration(seconds: 12),
    this.tappedGrace = const Duration(seconds: 3),
    DateTime Function() now = DateTime.now,
  }) : _transport = transport,
       _hasActiveTrip = hasActiveTrip,
       _now = now;

  final PushTransport _transport;
  final bool Function() _hasActiveTrip;
  final DateTime Function() _now;

  /// Mirrors the backend's `TRIP_ACCEPT_TIMEOUT_SECONDS`.
  final Duration offerLifetime;

  /// How long to wait for the socket to supply details after a push.
  final Duration socketGrace;

  /// The same wait when the driver is already looking at the app (they tapped
  /// the notification or opened the app): short, so the offer is not delayed.
  final Duration tappedGrace;

  final _offers = StreamController<PresentableOffer>.broadcast();
  final _acceptRequests = StreamController<int>.broadcast();
  final _expired = StreamController<int>.broadcast();

  /// Trips already presented, accepted or declined this session.
  final Set<int> _settled = <int>{};

  /// Trips whose notification Accept button was pressed, until presented.
  final Set<int> _acceptRequested = <int>{};

  /// Trips a push announced, waiting for the socket to describe them.
  final Map<int, Timer> _awaitingDetails = <int, Timer>{};

  /// Per trip: clears the notification when the offer's own expiry passes, so
  /// it never lingers after the countdown ran out (even with the app in the
  /// background; the notification's `timeoutAfter` is the second safety net).
  final Map<int, Timer> _expiryTimers = <int, Timer>{};

  final List<StreamSubscription<Object?>> _subscriptions = [];

  /// Offers ready to show.
  Stream<PresentableOffer> get offers => _offers.stream;

  /// Accept was pressed on the notification of the offer already presented
  /// (its card may be on screen): the dashboard answers it as the card would.
  Stream<int> get acceptRequests => _acceptRequests.stream;

  /// Trip ids announced by push whose details never arrived. The UI tells the
  /// driver the ride is no longer available.
  Stream<int> get expiredOffers => _expired.stream;

  /// For tests and logging: what the last announcement led to.
  OfferDecision? lastDecision;

  /// The offer presented most recently and not yet settled.
  ///
  /// Retained because the terminated-app path cannot be served by a stream
  /// alone: the launch notification is read in `main()`, before any screen
  /// exists, and the dashboard subscribes several frames later -- after the
  /// splash, the auth check and the router. A broadcast stream drops events
  /// that nobody is listening to yet, so without this the offer a driver
  /// deliberately tapped would vanish on the way to the screen that shows
  /// it.
  PresentableOffer? pendingOffer;

  /// True when a push is still waiting for socket details.
  bool isAwaitingDetails(int tripId) => _awaitingDetails.containsKey(tripId);

  /// Subscribe to the push transport. Safe to call when push is unavailable.
  Future<void> start() async {
    _subscriptions.add(
      _transport.onForegroundOffer.listen((offer) async {
        // Foreground: Android shows nothing by itself, so post a heads-up
        // notification as well. The socket almost certainly delivered the
        // same offer already, in which case this is a duplicate and the
        // decision below says so -- but the notification is still correct,
        // because a driver with the app open but the screen off needs it.
        final decision = onPushOffer(offer);
        // Only an offer the driver can still answer rings. A duplicate (already
        // shown or answered), a busy driver or a stale offer must not.
        if (decision == OfferDecision.awaitingSocketDetails) {
          await _transport.showOfferNotification(offer);
        }
      }),
    );

    _subscriptions.add(
      _transport.onOpenedOffer.listen((offer) => onPushOffer(offer)),
    );

    final initial = await _transport.takeInitialOffer();
    if (initial != null) {
      // The app was launched by a notification tap. Treated exactly like a
      // background tap: the trip is expected, and the socket owes details.
      onPushOffer(initial);
    }
    await restoreLiveOffers();
  }

  /// Announces every offer that arrived while the app was away and is still
  /// live. Called at start and whenever the app comes forward, so opening the
  /// app from the launcher shows the offer a notification would have.
  Future<void> restoreLiveOffers() async {
    final List<PushOffer> stored;
    try {
      stored = await _transport.liveStoredOffers();
    } catch (_) {
      return;
    }
    for (final offer in stored) {
      onPushOffer(offer);
    }
  }

  /// The in-app offer screen is up: stop the notification ringing.
  void silenceNotification(int tripId) {
    unawaited(_quietly(() => _transport.silenceOffer(tripId)));
  }

  /// Stops and forgets the notification of an offer that must not ring.
  void _clearNotification(int tripId) {
    unawaited(_quietly(() => _transport.dismissOffer(tripId)));
  }

  /// Clears the notification when [expiresAt] passes. No-op without an expiry.
  void _scheduleExpiry(int tripId, DateTime? expiresAt) {
    if (expiresAt == null) return;
    var left = expiresAt.difference(_now());
    if (left < Duration.zero) left = Duration.zero;
    _expiryTimers.remove(tripId)?.cancel();
    _expiryTimers[tripId] = Timer(left, () {
      _expiryTimers.remove(tripId);
      _clearNotification(tripId);
    });
  }

  Future<void> _quietly(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      AppLogger.w('Offer notification call failed: $e');
    }
  }

  /// A push announced an offer.
  OfferDecision onPushOffer(PushOffer offer) {
    // The server's own expiry wins when it sent one. The age heuristic below
    // stays as the fallback for an older server build that does not.
    final expired = offer.hasExpiredAt(_now());
    if (expired == true) {
      AppLogger.i(
        'Push offer for trip ${offer.tripId} ignored: the server said it '
        'expired at ${offer.expiresAt}',
      );
      _clearNotification(offer.tripId);
      return lastDecision = OfferDecision.stale;
    }

    final age = offer.ageAt(_now());
    if (expired == null && age != null && age > offerLifetime) {
      AppLogger.i(
        'Push offer for trip ${offer.tripId} ignored: ${age.inSeconds}s old, '
        'past the ${offerLifetime.inSeconds}s accept timeout',
      );
      _clearNotification(offer.tripId);
      return lastDecision = OfferDecision.stale;
    }
    if (offer.acceptRequested && pendingOffer?.tripId == offer.tripId) {
      // The socket presented this offer first (the app was alive in the
      // background) and the driver pressed Accept on its notification: answer
      // the offer on screen instead of ignoring a "duplicate" (round 9, Moto).
      if (!_acceptRequests.isClosed) _acceptRequests.add(offer.tripId);
      return lastDecision = OfferDecision.duplicate;
    }
    if (_settled.contains(offer.tripId)) {
      // Already shown or answered: any ringing notification for it stops.
      _clearNotification(offer.tripId);
      return lastDecision = OfferDecision.duplicate;
    }
    if (_hasActiveTrip()) {
      AppLogger.i(
        'Push offer for trip ${offer.tripId} ignored: already on a trip',
      );
      _clearNotification(offer.tripId);
      return lastDecision = OfferDecision.busy;
    }
    // Only an offer that can still be answered carries an Accept forward: one
    // pressed on a stale, answered or busy push must not auto-accept a later
    // offer for the same trip (review, round 9).
    if (offer.acceptRequested) _acceptRequested.add(offer.tripId);
    if (_awaitingDetails.containsKey(offer.tripId)) {
      return lastDecision = OfferDecision.duplicate;
    }

    _scheduleExpiry(offer.tripId, offer.expiresAt);
    _awaitingDetails[offer.tripId] = Timer(
      offer.wasTapped ? tappedGrace : socketGrace,
      () {
        _awaitingDetails.remove(offer.tripId);
        if (_settled.contains(offer.tripId)) return;
        if (_presentFromPush(offer)) return;
        AppLogger.i(
          'Push offer for trip ${offer.tripId} expired: the dispatch socket '
          'never described it',
        );
        lastDecision = OfferDecision.expired;
        if (!_expired.isClosed) _expired.add(offer.tripId);
      },
    );

    return lastDecision = OfferDecision.awaitingSocketDetails;
  }

  /// The socket never described a push that the server says is still live:
  /// present it from the push alone. Only an offer that carries the server's
  /// `expires_at` qualifies, because that is what says it can still be
  /// answered; without it the push may be hours old.
  bool _presentFromPush(PushOffer offer) {
    final expired = offer.hasExpiredAt(_now());
    if (expired != false) return false;
    if (_hasActiveTrip()) return false;
    AppLogger.i(
      'Offer for trip ${offer.tripId} presented from its push: the socket '
      'did not describe it',
    );
    _settled.add(offer.tripId);
    final presentable = PresentableOffer(
      tripId: offer.tripId,
      payload: {
        'type': 'ride_request',
        'trip_id': offer.tripId,
        'vehicle_type': ?offer.vehicleType,
        'expires_at': offer.expiresAt?.toUtc().toIso8601String(),
        'from_push': true,
      },
      cameFromPush: true,
      acceptNow: _acceptRequested.remove(offer.tripId),
    );
    pendingOffer = presentable;
    lastDecision = OfferDecision.presented;
    if (!_offers.isClosed) _offers.add(presentable);
    return true;
  }

  /// The dispatch socket delivered a `ride_request` frame.
  ///
  /// This is the only path that can present an offer, because it is the only
  /// one that carries the rider, the pickup and the fare.
  OfferDecision onSocketOffer(int tripId, Map<String, dynamic> payload) {
    if (_settled.contains(tripId)) {
      _clearNotification(tripId);
      return lastDecision = OfferDecision.duplicate;
    }
    if (_hasActiveTrip()) {
      _clearNotification(tripId);
      return lastDecision = OfferDecision.busy;
    }

    final expected = _awaitingDetails.remove(tripId);
    expected?.cancel();

    _settled.add(tripId);
    final rawExpiry = payload['expires_at'];
    if (rawExpiry is String) {
      _scheduleExpiry(tripId, DateTime.tryParse(rawExpiry)?.toUtc());
    }
    final offer = PresentableOffer(
      tripId: tripId,
      payload: payload,
      cameFromPush: expected != null,
      acceptNow: _acceptRequested.remove(tripId),
    );
    pendingOffer = offer;
    if (!_offers.isClosed) _offers.add(offer);
    return lastDecision = OfferDecision.presented;
  }

  /// The driver accepted or declined, or the offer was withdrawn.
  ///
  /// Keeps the trip out of the sheet for the rest of the session, which is
  /// what stops a late push re-offering a ride the driver has already dealt
  /// with -- the case that would otherwise let them accept twice.
  void markSettled(int tripId) {
    _settled.add(tripId);
    _acceptRequested.remove(tripId);
    _awaitingDetails.remove(tripId)?.cancel();
    _expiryTimers.remove(tripId)?.cancel();
    if (pendingOffer?.tripId == tripId) pendingOffer = null;
    // Its notification stops ringing and its stored copy goes.
    unawaited(_quietly(() => _transport.dismissOffer(tripId, answered: true)));
  }

  /// Has this trip already been presented, accepted or declined?
  bool isSettled(int tripId) => _settled.contains(tripId);

  Future<void> dispose() async {
    for (final timer in _awaitingDetails.values) {
      timer.cancel();
    }
    _awaitingDetails.clear();
    for (final timer in _expiryTimers.values) {
      timer.cancel();
    }
    _expiryTimers.clear();
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    _subscriptions.clear();
    await _offers.close();
    await _acceptRequests.close();
    await _expired.close();
  }
}
