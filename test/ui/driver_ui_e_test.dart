import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:saaradhigo_driver/core/notifications/offer_alert.dart';
import 'package:saaradhigo_driver/features/trip/presentation/trip_navigation.dart';
import 'package:saaradhigo_driver/shared/widgets/app_bottom_nav.dart';
import 'package:saaradhigo_driver/ui/driver_home_view.dart';
import 'package:saaradhigo_driver/ui/driver_trip_views.dart';

import '../support/driver_ui_fixtures.dart';

void main() {
  setUpAll(loadSgFonts);

  test('the tab bar is Home, Earnings, Trips, Documents', () {
    expect(AppBottomNav.items.map((i) => i.label), [
      'Home',
      'Earnings',
      'Trips',
      'Documents',
    ]);
  });

  testWidgets('the Home bell carries a dot only when something is unread', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      sgApp(Center(child: InboxBell(unread: 0, onTap: () => taps++))),
    );
    expect(find.byKey(const Key('home_inbox_dot')), findsNothing);
    await tester.tap(find.byKey(const Key('home_inbox')));
    expect(taps, 1);
    await tester.pumpWidget(
      sgApp(Center(child: InboxBell(unread: 3, onTap: () {}))),
    );
    expect(find.byKey(const Key('home_inbox_dot')), findsOneWidget);
    expect(find.bySemanticsLabel('Messages, 3 unread'), findsOneWidget);
  });

  test('the offer alert asks the platform once', () async {
    const channel = MethodChannel('saaradhigo/alert');
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (c) async {
          calls.add(c.method);
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    await const OfferAlert().play();
    expect(calls, ['offer']);
  });

  test('money for cash is exact; road distance gives minutes', () {
    expect(exactMoney('150.00'), '₹150');
    expect(exactMoney('12.40'), '₹12');
    expect(roadLine(const []), isNull);
    expect(
      roadLine(const [LatLng(17.4400, 78.38), LatLng(17.4490, 78.38)]),
      '1.0 km · 4 min',
    );
  });

  test('PIN refusals read calmly', () {
    expect(
      pinErrorText('Invalid OTP provided', 'Raja Kumar'),
      'That PIN does not match. Ask Raja again.',
    );
    expect(
      pinErrorText(
        'Too many invalid OTP attempts. Ask the rider for the '
        'OTP again.',
        null,
      ),
      'Too many tries. Ask the rider to read the PIN again.',
    );
    expect(pinErrorText(null, 'Raja'), isNull);
  });

  testWidgets('to pickup: first name, rating, distance, one gold action', (
    tester,
  ) async {
    setPhoneSurface(tester);
    addTearDown(tester.view.reset);
    var arrived = 0, cancelled = 0;
    await tester.pumpWidget(
      sgApp(
        toPickupFrame(onArrived: () => arrived++, onCancel: () => cancelled++),
      ),
    );
    expect(find.text('Raja'), findsOneWidget);
    expect(find.text('Raja Kumar'), findsNothing);
    expect(find.text('4.8'), findsOneWidget);
    expect(find.text('1.2 km · 4 min'), findsOneWidget);
    expect(find.text('Navigate'), findsOneWidget);
    await tester.tap(find.text('I\'ve arrived'));
    await tester.tap(find.text('Cancel ride'));
    expect((arrived, cancelled), (1, 1));
  });

  group('PIN check', () {
    late TextEditingController c;
    Future<TextEditingController> pump(
      WidgetTester tester, {
      String? error,
      VoidCallback? onStart,
      VoidCallback? onMessage,
    }) async {
      setPhoneSurface(tester);
      addTearDown(tester.view.reset);
      c = TextEditingController();
      addTearDown(c.dispose);
      await tester.pumpWidget(
        sgApp(
          StatefulBuilder(
            builder: (context, setState) => PinCheckView(
              controller: c,
              riderName: 'Raja Kumar',
              pickupAddress: 'Ameerpet Metro Station',
              error: error,
              onStart: onStart ?? () {},
              onCancel: () {},
              onMessage: onMessage,
              onChanged: (_) => setState(() {}),
            ),
          ),
        ),
      );
      return c;
    }

    testWidgets('the code goes to the server on the sixth digit; Start '
        'trip stays disabled', (tester) async {
      var started = 0;
      await pump(tester, onStart: () => started++);
      expect(find.text('Ask the rider for their ride code'), findsOneWidget);
      expect(find.text('AT PICKUP'), findsOneWidget);
      expect(
        find.text('The trip starts only when the code matches.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('pin_box_5')), findsOneWidget);
      expect(find.byKey(const Key('pin_box_6')), findsNothing);
      expect(tester.getSize(find.byKey(const Key('pin_box_0'))).height, 56);
      expect(tester.getSize(find.byKey(const Key('trip_start'))).height, 64);
      await tester.enterText(find.byKey(const Key('pin_input')), '12345');
      await tester.pump();
      await tester.tap(find.text('Start trip'));
      expect(started, 0);
      await tester.enterText(find.byKey(const Key('pin_input')), '123456');
      await tester.pump();
      expect(c.text, '123456');
      expect(started, 1);
      await tester.tap(find.text('Start trip'));
      expect(started, 1);
    });

    testWidgets('the header carries a message button', (tester) async {
      var messaged = 0;
      await pump(tester, onMessage: () => messaged++);
      expect(
        tester.getSize(find.byKey(const Key('trip_message'))),
        const Size(48, 48),
      );
      await tester.tap(find.byKey(const Key('trip_message')));
      expect(messaged, 1);
    });

    testWidgets('a wrong PIN says so calmly', (tester) async {
      await pump(tester, error: 'That PIN does not match. Ask again.');
      expect(find.byKey(const Key('trip_pin_error')), findsOneWidget);
    });
  });

  testWidgets('in trip: the drop, what is left, the fare, Complete', (
    tester,
  ) async {
    setPhoneSurface(tester);
    addTearDown(tester.view.reset);
    var done = 0;
    await tester.pumpWidget(sgApp(inTripFrame(onComplete: () => done++)));
    expect(find.text('Dropping Raja'), findsOneWidget);
    expect(find.text('Hitech City'), findsOneWidget);
    expect(find.text('Madhapur, Hyderabad'), findsOneWidget);
    expect(find.text('8.4 km · 20 min'), findsOneWidget);
    expect(find.text('₹248'), findsOneWidget);
    expect(find.text('Open in Maps'), findsOneWidget);
    expect(find.byKey(const Key('trip_night_chip')), findsNothing);
    expect(tester.getSize(find.byKey(const Key('trip_complete'))).height, 64);
    expect(
      tester.getSize(find.byKey(const Key('trip_open_in_maps'))).height,
      64,
    );
    await tester.tap(find.text('End trip at drop'));
    expect(done, 1);
  });

  testWidgets('in trip at night: the night chip shows', (tester) async {
    setPhoneSurface(tester);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(sgApp(inTripFrame(night: true)));
    expect(find.text('Night mode since sunset'), findsOneWidget);
  });

  testWidgets('complete with cash: collect first, then Done', (tester) async {
    setPhoneSurface(tester);
    addTearDown(tester.view.reset);
    var confirmed = 0;
    await tester.pumpWidget(
      sgApp(completeFrame(onConfirmCash: () => confirmed++)),
    );
    expect(find.text('Collect in cash'), findsOneWidget);
    expect(find.textContaining('Collect ₹248 cash from Raja'), findsOneWidget);
    expect(find.text('Done'), findsNothing);
    await tester.tap(find.text('Cash collected'));
    expect(confirmed, 1);
    expect(find.text('Rate Raja'), findsOneWidget);
  });

  testWidgets('a cash confirmation that failed says why and offers Retry', (
    tester,
  ) async {
    setPhoneSurface(tester);
    addTearDown(tester.view.reset);
    var confirmed = 0;
    await tester.pumpWidget(
      sgApp(
        completeFrame(
          cashError:
              'Could not confirm the cash. Check your connection and '
              'tap Retry.',
          onConfirmCash: () => confirmed++,
        ),
      ),
    );
    expect(find.byKey(const Key('trip_cash_error')), findsOneWidget);
    expect(find.text('Cash collected'), findsNothing);
    await tester.tap(find.text('Retry'));
    expect(confirmed, 1, reason: 'the button is live again');
  });

  testWidgets('a refused confirmation offers Retry and Done', (tester) async {
    setPhoneSurface(tester);
    addTearDown(tester.view.reset);
    var left = 0;
    await tester.pumpWidget(
      sgApp(
        completeFrame(cashError: 'Not confirmed', onCashDone: () => left++),
      ),
    );
    expect(find.text('Retry'), findsOneWidget);
    await tester.tap(find.byKey(const Key('trip_cash_done')));
    expect(left, 1);
  });

  testWidgets(
    'while the confirmation is in flight the button is busy, no error',
    (tester) async {
      setPhoneSurface(tester);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        sgApp(completeFrame(cashError: 'old error', busy: true)),
      );
      expect(find.byKey(const Key('trip_cash_error')), findsNothing);
      expect(find.text('Please wait'), findsOneWidget);
    },
  );

  testWidgets('complete and paid online: the fare and who paid', (
    tester,
  ) async {
    setPhoneSurface(tester);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(sgApp(completeFrame(cash: false)));
    expect(find.text('Paid by UPI'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
    expect(find.text('Collect in cash'), findsNothing);
  });
}
