import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/ui/driver_trip_views.dart';

import '../support/driver_ui_fixtures.dart';

/// The ride-code screen with the number pad up must not overflow (it showed
/// "BOTTOM OVERFLOWED BY 22 PIXELS" at 1080x1920) and must stay reachable.
void main() {
  setUpAll(loadSgFonts);

  void sized(WidgetTester tester, Size logical, double dpr, double keyboard) {
    tester.view.devicePixelRatio = dpr;
    tester.view.physicalSize = logical * dpr;
    tester.view.viewInsets = FakeViewPadding(bottom: keyboard * dpr);
    addTearDown(tester.view.reset);
  }

  for (final (name, size, dpr) in [
    ('411x731', const Size(411, 731), 2.625),
    ('360x640', const Size(360, 640), 3.0),
  ]) {
    testWidgets('no overflow with the keyboard open at $name', (tester) async {
      sized(tester, size, dpr, 300);
      final c = TextEditingController();
      addTearDown(c.dispose);
      await tester.pumpWidget(
        sgApp(
          PinCheckView(
            controller: c,
            riderName: 'Raja Kumar',
            pickupAddress: 'Ameerpet Metro Station',
            earning: '₹120',
            onStart: () {},
            onCancel: () {},
            onMessage: () {},
            onCall: () {},
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      // The sheet scrolls: the cancel link can be brought into view.
      await tester.ensureVisible(find.byKey(const Key('trip_cancel')));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  }
}
