/// One offer, two channels, one bottom sheet.
///
/// `servers/ride/dispatch.py` announces every offer twice on purpose: a
/// `ride_request` frame on the dispatch WebSocket, and an FCM push to the
/// same driver. The socket only reaches a running, connected app; push is
/// what reaches a backgrounded or terminated one. Both can arrive for the
/// same trip, and without one arbiter the driver gets the sheet twice -- and
/// can accept twice.
///
/// These tests cover the arbiter: deduplication across both channels, the
/// staleness bound taken from the backend's own `TRIP_ACCEPT_TIMEOUT_SECONDS`
/// (90s, after which `auto_cancel_trip` has closed the trip regardless), the
/// push-then-socket handoff that a tapped notification depends on, and the
/// settled-trip rule that stops a late push re-offering a ride the driver has
/// already dealt with.
library;

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/core/notifications/push_offer.dart';
import 'package:saaradhigo_driver/core/notifications/ride_offer_coordinator.dart';

import 'fake_push_transport.dart';

void main() {
  late FakePushTransport transport;
  late DateTime clock;
  bool busy = false;

  /// The payload the dispatch socket sends.
  Map<String, dynamic> socketPayload(int tripId) => {
    'type': 'ride_request',
    'trip_id': tripId,
    'rider_name': 'Test Rider',
    'pickup': 'Koramangala',
  };

  PushOffer pushOffer(
    int tripId, {
    PushOfferSource source = PushOfferSource.foreground,
    Duration age = Duration.zero,
  }) => PushOffer(tripId: tripId, source: source, sentAt: clock.subtract(age));

  RideOfferCoordinator build() => RideOfferCoordinator(
    transport: transport,
    hasActiveTrip: () => busy,
    now: () => clock,
  );

  setUp(() {
    transport = FakePushTransport();
    clock = DateTime.utc(2026, 10, 17, 12, 0, 0);
    busy = false;
  });

  group('the socket presents offers, because only it has the details', () {
    test('a socket frame is presented', () async {
      final coordinator = build();
      addTearDown(coordinator.dispose);

      final presented = <PresentableOffer>[];
      coordinator.offers.listen(presented.add);

      final decision = coordinator.onSocketOffer(42, socketPayload(42));
      await pumpEventQueue();

      expect(decision, OfferDecision.presented);
      expect(presented, hasLength(1));
      expect(presented.single.tripId, 42);
      expect(presented.single.payload['rider_name'], 'Test Rider');
      expect(presented.single.cameFromPush, isFalse);
    });

    test('the same trip is never presented twice', () async {
      // Dispatch runs up to three waves; a driver in range of more than one
      // can be offered the same trip again.
      final coordinator = build();
      addTearDown(coordinator.dispose);

      final presented = <PresentableOffer>[];
      coordinator.offers.listen(presented.add);

      coordinator.onSocketOffer(42, socketPayload(42));
      final second = coordinator.onSocketOffer(42, socketPayload(42));
      await pumpEventQueue();

      expect(second, OfferDecision.duplicate);
      expect(presented, hasLength(1));
    });

    test('nothing is presented while the driver is on a trip', () async {
      busy = true;
      final coordinator = build();
      addTearDown(coordinator.dispose);

      final presented = <PresentableOffer>[];
      coordinator.offers.listen(presented.add);

      expect(
        coordinator.onSocketOffer(42, socketPayload(42)),
        OfferDecision.busy,
      );
      await pumpEventQueue();
      expect(presented, isEmpty);
    });
  });

  group('a push announces; the socket describes', () {
    test('a push alone does not present an offer', () {
      // It cannot: the payload is {trip_id, type}, and
      // GET /ride/trip/<id>/ refuses a driver who is not yet assigned, so
      // there is no way to learn the rider, the pickup or the fare.
      final coordinator = build();
      addTearDown(coordinator.dispose);

      final decision = coordinator.onPushOffer(pushOffer(42));

      expect(decision, OfferDecision.awaitingSocketDetails);
      expect(coordinator.isAwaitingDetails(42), isTrue);
    });

    test(
      'the socket frame that follows is presented, and marked as expected',
      () async {
        final coordinator = build();
        addTearDown(coordinator.dispose);

        final presented = <PresentableOffer>[];
        coordinator.offers.listen(presented.add);

        coordinator.onPushOffer(
          pushOffer(42, source: PushOfferSource.openedFromTerminated),
        );
        coordinator.onSocketOffer(42, socketPayload(42));
        await pumpEventQueue();

        expect(
          presented.single.cameFromPush,
          isTrue,
          reason:
              'the driver tapped a notification and is expecting this, so '
              'the app should go straight to it',
        );
        expect(coordinator.isAwaitingDetails(42), isFalse);
      },
    );

    test('a second push for the same trip changes nothing', () {
      final coordinator = build();
      addTearDown(coordinator.dispose);

      coordinator.onPushOffer(pushOffer(42));
      expect(coordinator.onPushOffer(pushOffer(42)), OfferDecision.duplicate);
    });

    test('a push for a trip already presented is ignored', () {
      // The ordinary case: the socket got there first, then the push lands.
      final coordinator = build();
      addTearDown(coordinator.dispose);

      coordinator.onSocketOffer(42, socketPayload(42));

      expect(coordinator.onPushOffer(pushOffer(42)), OfferDecision.duplicate);
    });

    test('an announced offer the socket never describes expires', () {
      fakeAsync((async) {
        final coordinator = RideOfferCoordinator(
          transport: transport,
          hasActiveTrip: () => busy,
          now: () => clock,
          socketGrace: const Duration(seconds: 12),
        );

        final expired = <int>[];
        coordinator.expiredOffers.listen(expired.add);

        coordinator.onPushOffer(pushOffer(42));
        async.elapse(const Duration(seconds: 13));

        expect(
          expired,
          [42],
          reason:
              'the driver must be told the ride is gone, not left '
              'looking at a screen that never fills in',
        );
        expect(coordinator.isAwaitingDetails(42), isFalse);
      });
    });

    test('a described offer does not then expire', () {
      fakeAsync((async) {
        final coordinator = RideOfferCoordinator(
          transport: transport,
          hasActiveTrip: () => busy,
          now: () => clock,
          socketGrace: const Duration(seconds: 12),
        );

        final expired = <int>[];
        coordinator.expiredOffers.listen(expired.add);

        coordinator.onPushOffer(pushOffer(42));
        coordinator.onSocketOffer(42, socketPayload(42));
        async.elapse(const Duration(seconds: 30));

        expect(expired, isEmpty);
      });
    });
  });

  group('stale offers are dropped without waking anyone', () {
    test('a push older than the accept timeout is ignored', () {
      // 90s is TRIP_ACCEPT_TIMEOUT_SECONDS: after it, auto_cancel_trip has
      // closed the trip whatever the driver does.
      final coordinator = build();
      addTearDown(coordinator.dispose);

      final decision = coordinator.onPushOffer(
        pushOffer(42, age: const Duration(seconds: 91)),
      );

      expect(decision, OfferDecision.stale);
      expect(coordinator.isAwaitingDetails(42), isFalse);
    });

    test('a notification tapped hours later is ignored', () {
      // The real case: an offer sitting in the shade overnight.
      final coordinator = build();
      addTearDown(coordinator.dispose);

      expect(
        coordinator.onPushOffer(
          pushOffer(
            42,
            source: PushOfferSource.openedFromTerminated,
            age: const Duration(hours: 8),
          ),
        ),
        OfferDecision.stale,
      );
    });

    test('an offer inside the window is accepted', () {
      final coordinator = build();
      addTearDown(coordinator.dispose);

      expect(
        coordinator.onPushOffer(
          pushOffer(42, age: const Duration(seconds: 20)),
        ),
        OfferDecision.awaitingSocketDetails,
      );
    });

    test('a push with no send time is not assumed stale', () {
      // FCM does not always provide sentTime. Dropping those would mean
      // dropping real offers; the socket handoff and the settled rule still
      // protect the driver.
      final coordinator = build();
      addTearDown(coordinator.dispose);

      expect(
        coordinator.onPushOffer(
          const PushOffer(tripId: 42, source: PushOfferSource.foreground),
        ),
        OfferDecision.awaitingSocketDetails,
      );
    });
  });

  group("the server's own expiry wins over the age heuristic", () {
    test('an offer the server says has expired is dropped', () {
      // The payload now carries expires_at, so the app stops comparing the
      // FCM send time against a hard-coded 90 seconds copied from the
      // backend -- a guess about server behaviour living in a client.
      final coordinator = build();
      addTearDown(coordinator.dispose);

      final decision = coordinator.onPushOffer(
        PushOffer(
          tripId: 42,
          source: PushOfferSource.openedFromTerminated,
          sentAt: clock,
          expiresAt: clock.subtract(const Duration(seconds: 1)),
        ),
      );

      expect(decision, OfferDecision.stale);
    });

    test('a FRESH offer is accepted even when it looks old by age', () {
      // The case the heuristic got wrong: a server with a longer timeout
      // than 90s, or a push delivered late but still valid. The server said
      // it is live, so it is live.
      final coordinator = build();
      addTearDown(coordinator.dispose);

      final decision = coordinator.onPushOffer(
        PushOffer(
          tripId: 42,
          source: PushOfferSource.foreground,
          sentAt: clock.subtract(const Duration(minutes: 4)),
          expiresAt: clock.add(const Duration(minutes: 1)),
        ),
      );

      expect(
        decision,
        OfferDecision.awaitingSocketDetails,
        reason: 'the age heuristic must not override the server',
      );
    });

    test('the heuristic still applies when the server sent no expiry', () {
      // An older server build. The fallback has to keep working.
      final coordinator = build();
      addTearDown(coordinator.dispose);

      expect(
        coordinator.onPushOffer(
          pushOffer(42, age: const Duration(seconds: 91)),
        ),
        OfferDecision.stale,
      );
      expect(
        coordinator.onPushOffer(
          pushOffer(43, age: const Duration(seconds: 20)),
        ),
        OfferDecision.awaitingSocketDetails,
      );
    });

    test('an unparseable expiry falls back rather than dropping the offer', () {
      final offer = PushOffer.tryParse({
        'trip_id': '42',
        'type': 'ride_request',
        'expires_at': 'nonsense',
      }, source: PushOfferSource.foreground);

      expect(offer, isNotNull);
      expect(offer!.expiresAt, isNull);
      expect(
        offer.hasExpiredAt(DateTime.now()),
        isNull,
        reason: 'a malformed expiry must not silently expire a live offer',
      );
    });
  });

  group('a settled trip cannot be re-offered', () {
    test('after accepting, a late push is ignored', () {
      // This is the duplicate-acceptance case. The driver accepted over the
      // trip socket; a wave-two push for the same trip must not put the sheet
      // back up and invite a second accept.
      final coordinator = build();
      addTearDown(coordinator.dispose);

      coordinator.onSocketOffer(42, socketPayload(42));
      coordinator.markSettled(42);

      expect(coordinator.onPushOffer(pushOffer(42)), OfferDecision.duplicate);
      expect(
        coordinator.onSocketOffer(42, socketPayload(42)),
        OfferDecision.duplicate,
      );
    });

    test('after declining, the same trip is not offered again', () async {
      final coordinator = build();
      addTearDown(coordinator.dispose);

      final presented = <PresentableOffer>[];
      coordinator.offers.listen(presented.add);

      coordinator.onSocketOffer(42, socketPayload(42));
      coordinator.markSettled(42);
      coordinator.onSocketOffer(42, socketPayload(42));
      await pumpEventQueue();

      expect(presented, hasLength(1));
      expect(coordinator.isSettled(42), isTrue);
    });

    test('settling one trip does not block a different one', () async {
      final coordinator = build();
      addTearDown(coordinator.dispose);

      final presented = <PresentableOffer>[];
      coordinator.offers.listen(presented.add);

      coordinator.onSocketOffer(42, socketPayload(42));
      coordinator.markSettled(42);
      coordinator.onSocketOffer(99, socketPayload(99));
      await pumpEventQueue();

      expect(presented.map((o) => o.tripId), [42, 99]);
    });

    test('settling cancels a pending push wait', () {
      fakeAsync((async) {
        final coordinator = RideOfferCoordinator(
          transport: transport,
          hasActiveTrip: () => busy,
          now: () => clock,
          socketGrace: const Duration(seconds: 12),
        );

        final expired = <int>[];
        coordinator.expiredOffers.listen(expired.add);

        coordinator.onPushOffer(pushOffer(42));
        coordinator.markSettled(42);
        async.elapse(const Duration(seconds: 30));

        expect(
          expired,
          isEmpty,
          reason:
              'a trip the driver has dealt with must not then be '
              'reported as expired',
        );
      });
    });
  });

  group('start() wires the transport', () {
    test('a foreground push also posts a heads-up notification', () async {
      // Android does not display a notification for a message that arrives
      // in the foreground, so a driver with the app open and the screen off
      // would see nothing at all.
      final coordinator = build();
      addTearDown(coordinator.dispose);

      await coordinator.start();
      transport.foreground.add(pushOffer(42));
      await pumpEventQueue();

      expect(transport.shownNotifications.map((o) => o.tripId), [42]);
    });

    test('a stale foreground push posts nothing', () async {
      final coordinator = build();
      addTearDown(coordinator.dispose);

      await coordinator.start();
      transport.foreground.add(pushOffer(42, age: const Duration(minutes: 10)));
      await pumpEventQueue();

      expect(transport.shownNotifications, isEmpty);
    });

    test('a launch notification is taken and announced', () async {
      // The terminated-app case: the driver tapped a notification and the app
      // was not running.
      transport.initialOffer = pushOffer(
        77,
        source: PushOfferSource.openedFromTerminated,
      );
      final coordinator = build();
      addTearDown(coordinator.dispose);

      await coordinator.start();

      expect(transport.initialOfferReads, 1);
      expect(
        coordinator.isAwaitingDetails(77),
        isTrue,
        reason:
            'the app should connect the dispatch socket and go to the '
            'offer as soon as it is described',
      );
    });

    test('a tap on a background notification is announced', () async {
      final coordinator = build();
      addTearDown(coordinator.dispose);

      await coordinator.start();
      transport.opened.add(
        pushOffer(88, source: PushOfferSource.openedFromBackground),
      );
      await pumpEventQueue();

      expect(coordinator.isAwaitingDetails(88), isTrue);
    });

    test('start() is safe when there is no launch notification', () async {
      final coordinator = build();
      addTearDown(coordinator.dispose);

      await expectLater(coordinator.start(), completes);
      expect(coordinator.lastDecision, isNull);
    });
  });

  group(
    'round 5: an offer that arrived while the app was away is not lost',
    () {
      PushOffer live(
        int tripId, {
        PushOfferSource source = PushOfferSource.openedFromBackground,
        int secondsLeft = 60,
      }) => PushOffer(
        tripId: tripId,
        source: source,
        vehicleType: 'sedan',
        expiresAt: clock.add(Duration(seconds: secondsLeft)),
      );

      RideOfferCoordinator coordinatorFor() => RideOfferCoordinator(
        transport: transport,
        hasActiveTrip: () => busy,
        now: () => clock,
        socketGrace: const Duration(seconds: 12),
        tappedGrace: const Duration(seconds: 3),
      );

      test('opened from the launcher: the stored offer is announced', () async {
        transport.stored = [live(42)];
        final coordinator = coordinatorFor();
        addTearDown(coordinator.dispose);

        await coordinator.start();

        expect(coordinator.isAwaitingDetails(42), isTrue);
      });

      test('the socket never describes it: it is presented from the push', () {
        fakeAsync((async) {
          final coordinator = coordinatorFor();
          final shown = <PresentableOffer>[];
          coordinator.offers.listen(shown.add);
          final expired = <int>[];
          coordinator.expiredOffers.listen(expired.add);

          coordinator.onPushOffer(live(42));
          async.elapse(const Duration(seconds: 4));

          expect(shown, hasLength(1));
          expect(shown.single.tripId, 42);
          expect(shown.single.payload['vehicle_type'], 'sedan');
          expect(shown.single.payload['expires_at'], isNotNull);
          expect(shown.single.cameFromPush, isTrue);
          expect(expired, isEmpty, reason: 'it is live, not gone');
          expect(coordinator.pendingOffer?.tripId, 42);
        });
      });

      test('a push that was not tapped waits the longer grace', () {
        fakeAsync((async) {
          final coordinator = coordinatorFor();
          final shown = <PresentableOffer>[];
          coordinator.offers.listen(shown.add);

          coordinator.onPushOffer(live(42, source: PushOfferSource.foreground));
          async.elapse(const Duration(seconds: 4));
          expect(shown, isEmpty);
          async.elapse(const Duration(seconds: 9));
          expect(shown, hasLength(1));
        });
      });

      test(
        'the socket describing it first means one offer, with its details',
        () {
          fakeAsync((async) {
            final coordinator = coordinatorFor();
            final shown = <PresentableOffer>[];
            coordinator.offers.listen(shown.add);

            coordinator.onPushOffer(live(42));
            coordinator.onSocketOffer(42, socketPayload(42));
            async.elapse(const Duration(seconds: 30));

            expect(shown, hasLength(1));
            expect(shown.single.payload['rider_name'], 'Test Rider');
          });
        },
      );

      test('a push with no server expiry still expires as before', () {
        fakeAsync((async) {
          final coordinator = coordinatorFor();
          final shown = <PresentableOffer>[];
          coordinator.offers.listen(shown.add);
          final expired = <int>[];
          coordinator.expiredOffers.listen(expired.add);

          coordinator.onPushOffer(
            pushOffer(42, source: PushOfferSource.openedFromBackground),
          );
          async.elapse(const Duration(seconds: 30));

          expect(shown, isEmpty, reason: 'it may be hours old: not shown');
          expect(expired, [42]);
        });
      });

      test('an offer whose time ran out while waiting is not shown', () {
        fakeAsync((async) {
          final coordinator = RideOfferCoordinator(
            transport: transport,
            hasActiveTrip: () => busy,
            now: () => clock.add(const Duration(seconds: 100)),
            tappedGrace: const Duration(seconds: 3),
          );
          final shown = <PresentableOffer>[];
          coordinator.offers.listen(shown.add);

          // Announced 100 s into the future of its expiry: the server said it
          // ended at +60 s.
          coordinator.onPushOffer(live(42));
          async.elapse(const Duration(seconds: 30));
          expect(shown, isEmpty);
        });
      });

      test('answering it removes its notification and stored copy', () async {
        transport.stored = [live(42)];
        final coordinator = coordinatorFor();
        addTearDown(coordinator.dispose);
        await coordinator.start();

        coordinator.markSettled(42);
        await pumpEventQueue();

        expect(transport.dismissed, [42]);
        expect(transport.stored, isEmpty);
      });

      test('with the offer screen up, the notification is silenced', () async {
        final coordinator = coordinatorFor();
        addTearDown(coordinator.dispose);

        coordinator.silenceNotification(42);
        await pumpEventQueue();

        expect(transport.silenced, [42]);
      });

      test('a broken transport never stops an offer being answered', () async {
        final coordinator = RideOfferCoordinator(
          transport: HostilePushTransport(),
          hasActiveTrip: () => busy,
          now: () => clock,
        );
        addTearDown(coordinator.dispose);

        await expectLater(coordinator.restoreLiveOffers(), completes);
        expect(() => coordinator.markSettled(42), returnsNormally);
        coordinator.silenceNotification(42);
        await pumpEventQueue();
      });

      test('the driver is on a trip: nothing is shown', () {
        fakeAsync((async) {
          busy = true;
          final coordinator = coordinatorFor();
          final shown = <PresentableOffer>[];
          coordinator.offers.listen(shown.add);
          coordinator.onPushOffer(live(42));
          async.elapse(const Duration(seconds: 30));
          expect(shown, isEmpty);
        });
      });
    },
  );

  group('review fixes: an answered offer never rings again', () {
    PushOffer live(int tripId) => PushOffer(
      tripId: tripId,
      source: PushOfferSource.foreground,
      expiresAt: clock.add(const Duration(seconds: 60)),
    );

    RideOfferCoordinator coordinatorFor() => RideOfferCoordinator(
      transport: transport,
      hasActiveTrip: () => busy,
      now: () => clock,
    );

    test('answering remembers the trip (answered, not just removed)', () async {
      final coordinator = coordinatorFor();
      addTearDown(coordinator.dispose);
      coordinator.markSettled(42);
      await Future<void>.delayed(Duration.zero);
      expect(transport.dismissed, [42]);
      expect(transport.answeredTrips, [42]);
    });

    test(
      'a duplicate push for a settled trip cancels its notification',
      () async {
        final coordinator = coordinatorFor();
        addTearDown(coordinator.dispose);
        coordinator.markSettled(42);
        transport.dismissed.clear();
        expect(coordinator.onPushOffer(live(42)), OfferDecision.duplicate);
        await Future<void>.delayed(Duration.zero);
        expect(transport.dismissed, [42]);
      },
    );

    test('a push while on a trip cancels its notification', () async {
      busy = true;
      final coordinator = coordinatorFor();
      addTearDown(coordinator.dispose);
      expect(coordinator.onPushOffer(live(42)), OfferDecision.busy);
      await Future<void>.delayed(Duration.zero);
      expect(transport.dismissed, [42]);
    });

    test('a stale push cancels its notification', () async {
      final coordinator = coordinatorFor();
      addTearDown(coordinator.dispose);
      final old = PushOffer(
        tripId: 42,
        source: PushOfferSource.foreground,
        expiresAt: clock.subtract(const Duration(seconds: 5)),
      );
      expect(coordinator.onPushOffer(old), OfferDecision.stale);
      await Future<void>.delayed(Duration.zero);
      expect(transport.dismissed, [42]);
    });

    test(
      'the foreground listener rings only for an offer still open',
      () async {
        final coordinator = coordinatorFor();
        addTearDown(coordinator.dispose);
        await coordinator.start();

        transport.foreground.add(live(1));
        await Future<void>.delayed(Duration.zero);
        expect(transport.shownNotifications.map((o) => o.tripId), [1]);

        // Duplicate (already awaiting), settled and busy: nothing more rings.
        transport.foreground.add(live(1));
        coordinator.markSettled(2);
        transport.foreground.add(live(2));
        busy = true;
        transport.foreground.add(live(3));
        await Future<void>.delayed(Duration.zero);
        expect(transport.shownNotifications.map((o) => o.tripId), [1]);
      },
    );
  });

  group('the notification clears when the offer ends', () {
    RideOfferCoordinator buildFa() => RideOfferCoordinator(
      transport: transport,
      hasActiveTrip: () => busy,
      now: () => clock,
    );

    PushOffer expiring(int tripId) => PushOffer(
      tripId: tripId,
      source: PushOfferSource.foreground,
      expiresAt: clock.add(const Duration(seconds: 30)),
    );

    test('a pushed offer is dismissed when its expiry passes', () {
      fakeAsync((async) {
        final coordinator = buildFa();
        coordinator.onPushOffer(expiring(42));
        async.elapse(const Duration(seconds: 29));
        expect(transport.dismissed, isEmpty);
        async.elapse(const Duration(seconds: 2));
        expect(transport.dismissed, [42]);
        coordinator.dispose();
      });
    });

    test('a socket offer is dismissed when its expiry passes', () {
      fakeAsync((async) {
        final coordinator = buildFa();
        coordinator.onSocketOffer(7, {
          ...socketPayload(7),
          'expires_at': clock
              .add(const Duration(seconds: 20))
              .toIso8601String(),
        });
        async.elapse(const Duration(seconds: 21));
        expect(transport.dismissed, [7]);
        coordinator.dispose();
      });
    });

    test('settling cancels the timer and dismisses once, as answered', () {
      fakeAsync((async) {
        final coordinator = buildFa();
        coordinator.onPushOffer(expiring(42));
        coordinator.markSettled(42);
        async.flushMicrotasks();
        async.elapse(const Duration(minutes: 5));
        expect(transport.dismissed, [42]);
        expect(transport.answeredTrips, [42]);
        coordinator.dispose();
      });
    });
  });
}
