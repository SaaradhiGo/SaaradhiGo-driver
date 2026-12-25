/// The offer screen rings like a call and stops when the driver answers, the
/// time runs out, or the screen goes (round 5).
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/ui/incoming_offer_card.dart';

import '../../support/driver_ui_fixtures.dart';

void main() {
  const channel = MethodChannel('saaradhigo/alert');
  late List<String> calls;

  setUp(() {
    calls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (c) async {
          calls.add(c.method);
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
  });

  // What a push-only offer looks like: only the class and the server's expiry.
  Map<String, dynamic> pushOnly({int secondsLeft = 60}) => {
    'type': 'ride_request',
    'trip_id': 42,
    'vehicle_type': 'sedan',
    'expires_at': DateTime.now()
        .add(Duration(seconds: secondsLeft))
        .toUtc()
        .toIso8601String(),
    'from_push': true,
  };

  Future<void> pumpCard(
    WidgetTester tester, {
    VoidCallback? onAccept,
    VoidCallback? onDecline,
    VoidCallback? onExpired,
    Map<String, dynamic>? payload,
  }) async {
    setPhoneSurface(tester);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      sgApp(
        IncomingOfferCard(
          payload: payload ?? pushOnly(),
          mapProvider: kPlaceholderMaps,
          onAccept: onAccept ?? () {},
          onDecline: onDecline ?? () {},
          onExpired: onExpired ?? () {},
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('it rings when the offer appears', (tester) async {
    await pumpCard(tester);
    expect(calls, ['offer']);
    // Leave the tree so no timer outlives the test.
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Accept stops the ring at once', (tester) async {
    var accepted = 0;
    await pumpCard(tester, onAccept: () => accepted++);
    await tester.tap(find.byKey(const Key('offer_accept')));
    await tester.pump();
    expect(accepted, 1);
    expect(calls.take(2), ['offer', 'stopOffer']);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Decline stops the ring at once', (tester) async {
    var declined = 0;
    await pumpCard(tester, onDecline: () => declined++);
    await tester.tap(find.byKey(const Key('offer_decline')));
    await tester.pump();
    expect(declined, 1);
    expect(calls.take(2), ['offer', 'stopOffer']);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('running out of time stops the ring and says it expired', (
    tester,
  ) async {
    var expired = 0;
    await pumpCard(
      tester,
      payload: pushOnly(secondsLeft: 2),
      onExpired: () => expired++,
    );
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Offer expired'), findsOneWidget);
    expect(calls, contains('stopOffer'));
    await tester.pump(const Duration(seconds: 2));
    expect(expired, 1);
  });

  testWidgets('the screen going away stops the ring', (tester) async {
    await pumpCard(tester);
    await tester.pumpWidget(const SizedBox());
    expect(calls.last, 'stopOffer');
  });

  testWidgets(
    'a push-only offer (class and countdown only) still shows Accept',
    (tester) async {
      await pumpCard(tester);
      expect(find.byKey(const Key('offer_accept')), findsOneWidget);
      expect(find.byKey(const Key('offer_decline')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('with the app away the card does not ring; it rings on resume', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
    await pumpCard(tester);
    expect(calls, isEmpty, reason: 'the push notification is the one ring');

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(calls, ['offer']);

    // Resuming again does not start a second ring.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(calls, ['offer']);
    await tester.pumpWidget(const SizedBox());
  });
}
