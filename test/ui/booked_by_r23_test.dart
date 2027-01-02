/// Round 23: someone else rides. The driver's pickup, PIN and trip screens lead
/// with the passenger, say who booked, Call rings the passenger (the bridge
/// dials them) and chat is labelled as going to the account holder.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/domain/models/trip_model.dart';
import 'package:saaradhigo_driver/features/support/presentation/providers/support_providers.dart';
import 'package:saaradhigo_driver/features/support/presentation/screens/trip_chat_screen.dart';
import 'package:saaradhigo_driver/features/trip/presentation/trip_navigation.dart';
import 'package:saaradhigo_driver/ui/driver_trip_views.dart';

import '../support/driver_ui_fixtures.dart';

void main() {
  testWidgets('pickup: passenger leads, booked by under it, chat to booker', (
    tester,
  ) async {
    var calls = 0, chats = 0;
    await tester.pumpWidget(
      sgApp(
        SingleChildScrollView(
          child: ToPickupSheet(
            riderName: 'Ananya Rao',
            passengerName: 'Asha QA',
            pickupAddress: 'Depot',
            riderRating: 4.8,
            onCall: () => calls++,
            onMessage: () => chats++,
          ),
        ),
      ),
    );
    expect(find.text('Asha QA'), findsOneWidget);
    expect(find.text('Booked by Ananya'), findsOneWidget);
    expect(find.text('Riding: Asha QA'), findsNothing);
    expect(find.text('4.8'), findsNothing, reason: "the booker's rating");
    expect(find.byKey(const Key('trip_message')), findsNothing);
    expect(find.bySemanticsLabel('Call Asha QA'), findsOneWidget);
    await tester.tap(find.byKey(const Key('trip_call')));
    await tester.tap(find.text('Chat with Ananya (booked this ride)'));
    expect((calls, chats), (1, 1));
  });

  testWidgets('pickup without a passenger is unchanged', (tester) async {
    await tester.pumpWidget(
      sgApp(
        SingleChildScrollView(
          child: ToPickupSheet(
            riderName: 'Ananya Rao',
            pickupAddress: 'Depot',
            onCall: () {},
            onMessage: () {},
          ),
        ),
      ),
    );
    expect(find.text('Ananya'), findsOneWidget);
    expect(find.byKey(const Key('trip_message')), findsOneWidget);
    expect(find.byKey(const Key('trip_booked_by')), findsNothing);
    expect(find.byKey(const Key('trip_chat_booker')), findsNothing);
  });

  testWidgets('PIN check: passenger in the title, booked by, chat to booker', (
    tester,
  ) async {
    final pin = TextEditingController();
    addTearDown(pin.dispose);
    var chats = 0;
    await tester.pumpWidget(
      sgApp(
        PinCheckView(
          controller: pin,
          riderName: 'Ananya Rao',
          passengerName: 'Asha QA',
          vehicleClass: 'Mini',
          onCall: () {},
          onMessage: () => chats++,
        ),
      ),
    );
    expect(find.text('Asha QA · Mini'), findsOneWidget);
    expect(find.text('Booked by Ananya'), findsOneWidget);
    expect(find.byKey(const Key('trip_message')), findsNothing);
    expect(find.bySemanticsLabel('Call Asha QA'), findsOneWidget);
    await tester.tap(find.byKey(const Key('trip_chat_booker')));
    expect(chats, 1);
  });

  testWidgets('in trip: dropping the passenger, booked by under it', (
    tester,
  ) async {
    await tester.pumpWidget(
      sgApp(
        SingleChildScrollView(
          child: InTripSheet(
            destination: 'Airport, Hyderabad',
            riderName: 'Ananya Rao',
            passengerName: 'Asha QA',
            onCall: () {},
          ),
        ),
      ),
    );
    expect(find.text('Dropping Asha QA'), findsOneWidget);
    expect(find.text('Booked by Ananya'), findsOneWidget);
  });

  test('the chat link marks the booker only when someone else rides', () {
    const mine = TripModel(
      id: 7,
      status: TripStatus.accepted,
      riderName: 'Ananya Rao',
    );
    expect(tripChatPath(mine), '/trip-chat/7?riderName=Ananya+Rao');
    expect(
      tripChatPath(mine.copyWith(passengerName: 'Asha QA')),
      '/trip-chat/7?riderName=Ananya+Rao&booker=1',
    );
  });

  testWidgets('booker chat: says who booked, no call button here', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [tripChatNotifierProvider.overrideWith(_QuietChat.new)],
        child: sgApp(
          const TripChatScreen(tripId: 7, riderName: 'Ananya', booker: true),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('booked this ride'), findsOneWidget);
    expect(
      find.text(
        'Messages sent here are visible to Ananya, who booked this ride.',
      ),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.call_rounded), findsNothing);
  });

  testWidgets('cash is collected from the passenger in the car', (
    tester,
  ) async {
    await tester.pumpWidget(
      sgApp(
        const TripCompleteView(
          title: 'Trip complete',
          riderName: 'Ananya Rao',
          passengerName: 'Asha QA',
          cashToCollect: '₹138',
        ),
      ),
    );
    expect(
      find.text('Collect ₹138 cash from Asha QA, then confirm below.'),
      findsOneWidget,
    );
  });
}

class _QuietChat extends TripChatNotifier {
  @override
  TripChatState build() => const TripChatState();

  @override
  Future<void> open(int tripId, {bool readOnly = false}) async {}

  @override
  void setOnScreen(bool onScreen) {}

  @override
  void close() {}
}
