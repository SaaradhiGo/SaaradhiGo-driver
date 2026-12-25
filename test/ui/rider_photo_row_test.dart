import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/ui/driver_trip_views.dart';

import '../support/driver_ui_fixtures.dart';

void main() {
  testWidgets(
    'the trip card shows the rider photo when the trip has one (round 16)',
    (tester) async {
      await tester.pumpWidget(
        sgApp(
          const RiderRow(
            name: 'Ananya Reddy',
            photoUrl: '/api/v1/ride/trips/7/rider-photo/?v=abc',
          ),
        ),
      );
      expect(find.byKey(const Key('rider_photo')), findsOneWidget);
    },
  );

  testWidgets('initials without a photo', (tester) async {
    await tester.pumpWidget(sgApp(const RiderRow(name: 'Ananya Reddy')));
    expect(find.byKey(const Key('rider_photo')), findsNothing);
    expect(find.text('AR'), findsOneWidget);
  });
}
