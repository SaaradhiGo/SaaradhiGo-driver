/// Round 5 (Moto G): a ride request while the app was in the background was a
/// plain "New Ride Request" notification: no ring, no full screen. These check
/// what the new notification asks Android for, and that an offer is never lost
/// between the background handler and the app.
library;

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:saaradhigo_driver/core/notifications/firebase_push_transport.dart';
import 'package:saaradhigo_driver/core/notifications/offer_notification.dart';
import 'package:saaradhigo_driver/core/notifications/pending_offer_store.dart';
import 'package:saaradhigo_driver/core/notifications/push_offer.dart';

void main() {
  final now = DateTime.utc(2026, 12, 22, 10, 0, 0);

  PushOffer offer({
    int tripId = 42,
    DateTime? expiresAt,
    PushOfferSource source = PushOfferSource.openedFromBackground,
  }) => PushOffer(
    tripId: tripId,
    source: source,
    title: 'New ride request',
    body: 'Sedan',
    vehicleType: 'sedan',
    expiresAt: expiresAt,
    sentAt: now,
  );

  group('the notification asks Android for a call-style alert', () {
    test('its own high-importance channel with the ringtone and vibration', () {
      expect(rideRequestsChannel.id, 'ride_requests_v2');
      expect(rideRequestsChannel.importance, Importance.max);
      expect(rideRequestsChannel.playSound, isTrue);
      expect(rideRequestsChannel.enableVibration, isTrue);
      expect(rideRequestsChannel.vibrationPattern, isNotEmpty);
      expect(
        rideRequestsChannel.audioAttributesUsage,
        AudioAttributesUsage.notificationRingtone,
      );
      // Our own bundled ring, not the phone's ringtone (which may be unset).
      expect(
        (rideRequestsChannel.sound! as RawResourceAndroidNotificationSound)
            .sound,
        'sg_ride_ring',
      );
      expect(retiredRideChannelIds, contains('ride_requests'));
      expect(retiredRideChannelIds, isNot(contains(rideRequestsChannel.id)));
    });

    test(
      'full-screen, call category, ongoing, repeating, timing out with the offer',
      () {
        final d = offerNotificationDetails(
          offer(expiresAt: now.add(const Duration(seconds: 75))),
          now: now,
        );
        expect(d.channelId, 'ride_requests_v2');
        expect(d.fullScreenIntent, isTrue);
        expect(d.category, AndroidNotificationCategory.call);
        expect(d.importance, Importance.max);
        expect(d.priority, Priority.high);
        expect(d.ongoing, isTrue);
        expect(d.autoCancel, isFalse);
        expect(d.timeoutAfter, 75000, reason: 'it goes away with the offer');
        expect(d.additionalFlags, [
          4,
        ], reason: 'FLAG_INSISTENT repeats the ring');
        expect(d.enableVibration, isTrue);
        expect(d.playSound, isTrue);
      },
    );

    test('with no server expiry it lasts the accept window; never zero', () {
      expect(offerNotificationDetails(offer(), now: now).timeoutAfter, 90000);
      expect(
        offerNotificationDetails(
          offer(expiresAt: now.subtract(const Duration(seconds: 5))),
          now: now,
        ).timeoutAfter,
        1000,
      );
    });

    test('an offer that arrives with the app open does not ring twice', () {
      final d = offerNotificationDetails(offer(), now: now, silent: true);
      expect(d.silent, isTrue);
      expect(d.playSound, isFalse);
      expect(d.enableVibration, isFalse);
      expect(d.additionalFlags, isNull);
    });

    test(
      'the tap payload rebuilds the offer; an old id-only payload reads',
      () {
        final back = offerFromNotificationPayload(
          offerNotificationPayload(
            offer(expiresAt: now.add(const Duration(seconds: 60))),
          ),
          source: PushOfferSource.openedFromTerminated,
        )!;
        expect(back.tripId, 42);
        expect(back.vehicleType, 'sedan');
        expect(back.expiresAt, now.add(const Duration(seconds: 60)));
        expect(back.source, PushOfferSource.openedFromTerminated);

        expect(
          offerFromNotificationPayload(
            '77',
            source: PushOfferSource.openedFromBackground,
          )?.tripId,
          77,
        );
        expect(
          offerFromNotificationPayload(
            'not json',
            source: PushOfferSource.openedFromBackground,
          ),
          isNull,
        );
        expect(
          offerFromNotificationPayload(
            null,
            source: PushOfferSource.openedFromBackground,
          ),
          isNull,
        );
      },
    );
  });

  group('the data-only push', () {
    test('title, body, class and expiry come from the data', () {
      final parsed = PushOffer.tryParse({
        'type': 'ride_request',
        'trip_id': '812',
        'expires_at': '2026-12-22T10:01:30+00:00',
        'vehicle_type': 'suv',
        'title': 'New ride request',
        'body': 'SUV',
      }, source: PushOfferSource.foreground)!;
      expect(parsed.tripId, 812);
      expect(parsed.vehicleType, 'suv');
      expect(parsed.title, 'New ride request');
      expect(parsed.body, 'SUV');
      expect(parsed.expiresAt, DateTime.utc(2026, 12, 22, 10, 1, 30));
    });

    test(
      'an older push (notification block, id and type only) still parses',
      () {
        final parsed = PushOffer.tryParse(
          {'type': 'ride_request', 'trip_id': '5'},
          source: PushOfferSource.foreground,
          title: 'New Ride Request',
          body: 'From Asha',
        )!;
        expect(parsed.tripId, 5);
        expect(parsed.title, 'New Ride Request');
        expect(parsed.vehicleType, isNull);
      },
    );
  });

  group('the app finds offers that arrived while it was away', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test(
      'stored offers come back, oldest first; expired ones do not',
      () async {
        const store = PendingOfferStore();
        final real = DateTime.now().toUtc();
        await store.put(
          offer(tripId: 1, expiresAt: real.add(const Duration(seconds: 60))),
          now: real,
        );
        await store.put(
          offer(
            tripId: 2,
            expiresAt: real.subtract(const Duration(seconds: 1)),
          ),
          now: real.subtract(const Duration(minutes: 5)),
        );
        await store.put(
          offer(tripId: 3, expiresAt: real.add(const Duration(seconds: 30))),
          now: real,
        );
        expect((await store.live()).map((o) => o.tripId), [1, 3]);
      },
    );

    test('removing an offer removes only that offer', () async {
      const store = PendingOfferStore();
      final real = DateTime.now().toUtc();
      for (final id in [1, 2]) {
        await store.put(
          offer(tripId: id, expiresAt: real.add(const Duration(seconds: 60))),
        );
      }
      await store.remove(1);
      expect((await store.live()).map((o) => o.tripId), [2]);
    });

    test('a second push for the same trip replaces the first', () async {
      const store = PendingOfferStore();
      final real = DateTime.now().toUtc();
      await store.put(offer(expiresAt: real.add(const Duration(seconds: 10))));
      await store.put(offer(expiresAt: real.add(const Duration(seconds: 60))));
      final live = await store.live();
      expect(live, hasLength(1));
      expect(
        live.single.expiresAt!.isAfter(real.add(const Duration(seconds: 30))),
        isTrue,
      );
    });

    test('damaged storage reads as nothing, not a crash', () async {
      SharedPreferences.setMockInitialValues({
        'pending_push_offer_v2_7': '{{{',
      });
      expect(await const PendingOfferStore().live(), isEmpty);
    });

    test(
      'the background handler keeps a data-only offer for the app',
      () async {
        final expires = DateTime.now().toUtc().add(const Duration(seconds: 80));
        await driverPushBackgroundHandler(
          RemoteMessage(
            data: {
              'type': 'ride_request',
              'trip_id': '900',
              'expires_at': expires.toIso8601String(),
              'vehicle_type': 'auto',
              'title': 'New ride request',
              'body': 'Auto',
            },
          ),
        );
        final live = await const PendingOfferStore().live();
        expect(live.map((o) => o.tripId), [900]);
        expect(live.single.vehicleType, 'auto');
      },
    );

    test(
      'the background handler drops an offer that has already expired',
      () async {
        await driverPushBackgroundHandler(
          RemoteMessage(
            data: {
              'type': 'ride_request',
              'trip_id': '901',
              'expires_at': DateTime.now()
                  .toUtc()
                  .subtract(const Duration(seconds: 5))
                  .toIso8601String(),
            },
          ),
        );
        expect(await const PendingOfferStore().live(), isEmpty);
      },
    );

    test(
      'the background handler ignores pushes that are not ride requests',
      () async {
        await driverPushBackgroundHandler(
          RemoteMessage(data: {'type': 'promo', 'trip_id': '1'}),
        );
        expect(await const PendingOfferStore().live(), isEmpty);
      },
    );
  });

  group('review fixes: answered trips, active trip, clock, isolates', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    Map<String, dynamic> push(int id, {int secondsLeft = 60}) => {
      'type': 'ride_request',
      'trip_id': '$id',
      'expires_at': DateTime.now()
          .toUtc()
          .add(Duration(seconds: secondsLeft))
          .toIso8601String(),
    };

    test('an answered trip is not stored again by a late push', () async {
      const store = PendingOfferStore();
      await store.markAnswered(77);
      await driverPushBackgroundHandler(RemoteMessage(data: push(77)));
      expect(await store.live(), isEmpty);
      expect(await store.shouldSkip(77), isTrue);
      expect(await store.shouldSkip(78), isFalse);
    });

    test('while on a trip a push is neither stored nor rung', () async {
      SharedPreferences.setMockInitialValues({'active_trip_id': '5'});
      await driverPushBackgroundHandler(RemoteMessage(data: push(80)));
      expect(await const PendingOfferStore().live(), isEmpty);
    });

    test('answering removes the stored copy and hides it for good', () async {
      const store = PendingOfferStore();
      await driverPushBackgroundHandler(RemoteMessage(data: push(90)));
      expect((await store.live()).map((o) => o.tripId), [90]);
      await store.markAnswered(90);
      expect(await store.live(), isEmpty);
    });

    test('each offer has its own key: a write cannot lose another', () async {
      const store = PendingOfferStore();
      final real = DateTime.now().toUtc();
      await Future.wait([
        for (final id in [1, 2, 3])
          store.put(
            offer(tripId: id, expiresAt: real.add(const Duration(seconds: 60))),
          ),
      ]);
      expect((await store.live()).map((o) => o.tripId).toSet(), {1, 2, 3});
    });

    test('time left is measured from receipt, not the phone clock', () {
      final sent = DateTime.utc(2026, 12, 1, 10, 0, 0);
      final received = DateTime.utc(2026, 12, 1, 10, 30, 0); // a fast clock
      final o = PushOffer(
        tripId: 1,
        source: PushOfferSource.foreground,
        sentAt: sent,
        expiresAt: sent.add(const Duration(seconds: 75)),
      ).rebasedAt(received);
      expect(o.expiresAt, received.add(const Duration(seconds: 75)));
      expect(o.hasExpiredAt(received), isFalse);
      // Without a send time nothing changes.
      final plain = PushOffer(
        tripId: 1,
        source: PushOfferSource.foreground,
        expiresAt: sent,
      );
      expect(identical(plain.rebasedAt(received), plain), isTrue);
    });

    test('a phone clock far ahead still keeps a live offer', () async {
      final sent = DateTime.now().toUtc().subtract(const Duration(hours: 2));
      await driverPushBackgroundHandler(
        RemoteMessage(
          data: {
            ...push(95),
            'expires_at': sent
                .add(const Duration(seconds: 80))
                .toIso8601String(),
          },
          sentTime: sent,
        ),
      );
      expect((await const PendingOfferStore().live()).map((o) => o.tripId), [
        95,
      ]);
    });
  });
}
