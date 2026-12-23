/// Batch 2: the driver's own cancel says "Canceled by you" once (in the sheet,
/// not also as a heading on the screen behind), offer money keeps its cents,
/// and a copy confirmation is left to Android 13+.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:saaradhigo_driver/core/device/android_version.dart';
import 'package:saaradhigo_driver/domain/models/trip_model.dart';
import 'package:saaradhigo_driver/features/trip/presentation/providers/trip_providers.dart';
import 'package:saaradhigo_driver/features/trip/presentation/providers/trip_session_notifier.dart';
import 'package:saaradhigo_driver/features/trip/presentation/screens/trip_flow_screen.dart';
import 'package:saaradhigo_driver/features/trip/presentation/widgets/ride_cancelled_bottom_sheet.dart';
import 'package:saaradhigo_driver/ui/incoming_offer_card.dart';
import 'package:saaradhigo_driver/ui/sg_l10n.dart';

class _Seeded extends TripSessionNotifier {
  _Seeded(this.seed);
  final TripSessionState seed;
  @override
  TripSessionState build() {
    super.build();
    return seed;
  }
}

void main() {
  testWidgets('driver cancel: the cancelled title appears once', (t) async {
    t.view.devicePixelRatio = 1.0;
    await t.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() {
      t.binding.setSurfaceSize(null);
      t.view.resetDevicePixelRatio();
    });
    const trip = TripModel(
      id: 9010,
      status: TripStatus.cancelled,
      driverId: 5,
      cancelledBy: 'driver',
    );
    final router = GoRouter(
      routes: [GoRoute(path: '/', builder: (_, _) => const TripFlowScreen())],
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          tripSessionNotifierProvider.overrideWith(
            () => _Seeded(
              const TripSessionState(trip: trip, status: TripStatus.cancelled),
            ),
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await t.pump(const Duration(milliseconds: 400));
    final title = cancelledTitle(sgStrings(), CancelActor.you);
    expect(find.text(title), findsOneWidget);
    expect(find.byKey(const Key('trip_cancelled_backdrop')), findsOneWidget);
    expect(find.text('Back to home'), findsOneWidget);
    // Leave no timers behind.
    await t.pump(const Duration(seconds: 11));
  });

  test('offer money keeps its cents (US) and whole rupees (India)', () {
    final us = OfferData.fromPayload({
      'estimated_fare': '18.80',
      'earning': '16.10',
      'currency': 'USD',
    });
    expect(us.fare, r'$18.80');
    expect(us.earning, r'$16.10');
    final inr = OfferData.fromPayload({
      'estimated_fare': '248.00',
      'currency': 'INR',
    });
    expect(inr.fare, '₹248');
  });

  test('Android 13+ shows its own copy confirmation; older does not', () {
    expect(appShouldConfirmCopy(33), isFalse);
    expect(appShouldConfirmCopy(34), isFalse);
    expect(appShouldConfirmCopy(32), isTrue);
    expect(appShouldConfirmCopy(null), isTrue);
  });
}
