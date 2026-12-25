/// Round 9: an unlocked phone showed the ride offer as a heads-up with no
/// buttons. The notification now has Accept and Decline.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:saaradhigo_driver/core/notifications/offer_notification.dart';
import 'package:saaradhigo_driver/core/notifications/pending_offer_store.dart';
import 'package:saaradhigo_driver/core/notifications/push_offer.dart';
import 'package:saaradhigo_driver/core/notifications/ride_offer_coordinator.dart';

import 'fake_push_transport.dart';

void main() {
  final now = DateTime.utc(2026, 12, 22, 10);
  const offer = PushOffer(
    tripId: 42,
    source: PushOfferSource.openedFromBackground,
  );

  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('the buttons', () {
    for (final silent in [false, true]) {
      test('Accept and Decline, silent=$silent', () {
        final d = offerNotificationDetails(offer, now: now, silent: silent);
        final actions = d.actions!;
        expect(actions.map((a) => a.id), ['accept', 'decline']);
        expect(actions.map((a) => a.title), ['Accept', 'Decline']);
        // Accept opens the app; Decline needs no screen. Both clear the card.
        expect(actions[0].showsUserInterface, isTrue);
        expect(actions[1].showsUserInterface, isFalse);
        expect(actions.every((a) => a.cancelNotification), isTrue);
      });
    }

    test('labels follow the app language', () {
      final d = offerNotificationDetails(
        offer,
        now: now,
        acceptLabel: 'Aceptar',
        declineLabel: 'Rechazar',
      );
      expect(d.actions!.map((a) => a.title), ['Aceptar', 'Rechazar']);
    });
  });

  group('the response', () {
    final payload = offerNotificationPayload(offer);

    test('a plain tap opens the offer, not accepted', () {
      final o = offerFromNotificationResponse(
        actionId: null,
        payload: payload,
        source: PushOfferSource.openedFromBackground,
      );
      expect(o!.tripId, 42);
      expect(o.acceptRequested, isFalse);
    });

    test('Accept routes to accept', () {
      final o = offerFromNotificationResponse(
        actionId: offerActionAccept,
        payload: payload,
        source: PushOfferSource.openedFromBackground,
      );
      expect(o!.acceptRequested, isTrue);
      expect(offerResponseKind(offerActionAccept), OfferResponseKind.accept);
    });

    test('Decline routes to decline and presents nothing', () async {
      expect(offerResponseKind(offerActionDecline), OfferResponseKind.decline);
      expect(
        offerFromNotificationResponse(
          actionId: offerActionDecline,
          payload: payload,
          source: PushOfferSource.openedFromBackground,
        ),
        isNull,
      );
      // It is remembered as answered, with no network and no session, and
      // the ringing notification is taken down (round 16).
      final cancelled = <int>[];
      await declineOfferFromNotification(
        payload,
        cancel: (id) async => cancelled.add(id),
      );
      expect(cancelled, [42]);
      expect(
        await const PendingOfferStore().shouldSkip(42, now: DateTime.now()),
        isTrue,
      );
    });

    test('a payload that is not ours is ignored', () async {
      expect(
        offerFromNotificationResponse(
          actionId: offerActionAccept,
          payload: 'nonsense',
          source: PushOfferSource.openedFromBackground,
        ),
        isNull,
      );
      final cancelled = <int>[];
      await declineOfferFromNotification(
        'nonsense',
        cancel: (id) async => cancelled.add(id),
      );
      expect(cancelled, isEmpty);
    });

    test('a failed cancel still remembers the decline', () async {
      await declineOfferFromNotification(
        payload,
        cancel: (id) async => throw StateError('no plugin'),
      );
      expect(
        await const PendingOfferStore().shouldSkip(42, now: DateTime.now()),
        isTrue,
      );
    });
  });

  test('Accept on the notification accepts the offer when it is presented', () {
    final coordinator = RideOfferCoordinator(
      transport: FakePushTransport(),
      hasActiveTrip: () => false,
    );
    final presented = <PresentableOffer>[];
    coordinator.offers.listen(presented.add);

    coordinator.onPushOffer(offer.withAcceptRequested());
    coordinator.onSocketOffer(42, {'trip_id': 42});

    return Future<void>.delayed(Duration.zero).then((_) {
      expect(presented.single.acceptNow, isTrue);
    });
  });

  test('a plain tap is presented for the driver to answer', () async {
    final coordinator = RideOfferCoordinator(
      transport: FakePushTransport(),
      hasActiveTrip: () => false,
    );
    final presented = <PresentableOffer>[];
    coordinator.offers.listen(presented.add);

    coordinator.onPushOffer(offer);
    coordinator.onSocketOffer(42, {'trip_id': 42});
    await Future<void>.delayed(Duration.zero);
    expect(presented.single.acceptNow, isFalse);
  });

  test(
    'Accept on an expired notification does not accept a later offer',
    () async {
      final coordinator = RideOfferCoordinator(
        transport: FakePushTransport(),
        hasActiveTrip: () => false,
      );
      final presented = <PresentableOffer>[];
      coordinator.offers.listen(presented.add);

      final expired = PushOffer(
        tripId: 42,
        source: PushOfferSource.openedFromBackground,
        expiresAt: DateTime.now().toUtc().subtract(const Duration(minutes: 1)),
      ).withAcceptRequested();
      expect(coordinator.onPushOffer(expired), OfferDecision.stale);
      coordinator.onSocketOffer(42, {'trip_id': 42});
      await Future<void>.delayed(Duration.zero);
      expect(presented.single.acceptNow, isFalse);
    },
  );

  test(
    'Accept on the notification of an offer already on screen answers it',
    () async {
      // The app was alive in the background: the socket presented the offer
      // first, then the driver pressed Accept on its notification.
      final coordinator = RideOfferCoordinator(
        transport: FakePushTransport(),
        hasActiveTrip: () => false,
      );
      final accepts = <int>[];
      coordinator.acceptRequests.listen(accepts.add);
      coordinator.onSocketOffer(42, {'trip_id': 42});
      expect(
        coordinator.onPushOffer(offer.withAcceptRequested()),
        OfferDecision.duplicate,
      );
      await Future<void>.delayed(Duration.zero);
      expect(accepts, [42]);
    },
  );

  test('a plain tap on an offer already on screen is not an accept', () async {
    final coordinator = RideOfferCoordinator(
      transport: FakePushTransport(),
      hasActiveTrip: () => false,
    );
    final accepts = <int>[];
    coordinator.acceptRequests.listen(accepts.add);
    coordinator.onSocketOffer(42, {'trip_id': 42});
    coordinator.onPushOffer(offer);
    coordinator.markSettled(42);
    coordinator.onPushOffer(offer.withAcceptRequested());
    await Future<void>.delayed(Duration.zero);
    expect(accepts, isEmpty, reason: 'answered offers are never re-accepted');
  });
}
