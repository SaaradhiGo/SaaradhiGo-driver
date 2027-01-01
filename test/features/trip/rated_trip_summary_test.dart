/// Round 9: after a cash recovery the summary offered "Rate" again for a trip
/// already rated. The rated ids now live on the phone.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:saaradhigo_driver/core/storage/local_storage_service.dart';
import 'package:saaradhigo_driver/domain/models/trip_model.dart';
import 'package:saaradhigo_driver/features/trip/data/rated_trips_store.dart';
import 'package:saaradhigo_driver/features/trip/presentation/providers/trip_providers.dart';
import 'package:saaradhigo_driver/features/trip/presentation/providers/trip_session_notifier.dart';
import 'package:saaradhigo_driver/features/trip/presentation/screens/trip_summary_screen.dart';
import 'package:saaradhigo_driver/l10n/app_localizations.dart';

const _cash = TripModel(
  id: 1500,
  status: TripStatus.completed,
  paymentMethod: 'cash',
  paymentStatus: 'completed',
  currency: 'INR',
  estimatedFare: '120.00',
  finalFare: '120.00',
);

class _Session extends TripSessionNotifier {
  _Session(this.trip);
  final TripModel trip;

  @override
  TripSessionState build() {
    super.build();
    return TripSessionState(trip: trip, status: TripStatus.completed);
  }
}

Future<void> _pump(WidgetTester t, {TripModel trip = _cash}) async {
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        tripSessionNotifierProvider.overrideWith(() => _Session(trip)),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: TripSummaryScreen(trip: trip),
      ),
    ),
  );
  await t.pump();
  await t.pump();
}

void main() {
  final rate = find.byKey(const Key('trip_rate'));

  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('a trip not yet rated offers Rate', (t) async {
    await _pump(t);
    expect(rate, findsOneWidget);
  });

  testWidgets('a trip already in the store shows no Rate', (t) async {
    SharedPreferences.setMockInitialValues({
      RatedTripsStore.key: ['1500'],
    });
    await _pump(t);
    expect(rate, findsNothing);
  });

  testWidgets('a fresh summary after rating shows no Rate', (t) async {
    await t.runAsync(() => const RatedTripsStore().markRated(1500));
    await _pump(t);
    expect(rate, findsNothing);
  });

  testWidgets('an unknown fare is not shown as zero', (t) async {
    await _pump(
      t,
      trip: const TripModel(
        id: 1500,
        status: TripStatus.completed,
        paymentMethod: 'cash',
        currency: 'INR',
      ),
    );
    expect(find.text('—'), findsOneWidget);
    expect(find.textContaining('₹0'), findsNothing);
  });

  group('RatedTripsStore', () {
    test('remembers ids and keeps only the newest 50', () async {
      const store = RatedTripsStore();
      for (var i = 1; i <= 55; i++) {
        await store.markRated(i);
      }
      expect(await store.isRated(1), isFalse);
      expect(await store.isRated(5), isFalse);
      expect(await store.isRated(6), isTrue);
      expect(await store.isRated(55), isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList(RatedTripsStore.key), hasLength(50));
    });

    test('is removed by sign-out cleanup', () async {
      await const RatedTripsStore().markRated(7);
      await LocalStorageService.init();
      await LocalStorageService.clearAll();
      expect(await const RatedTripsStore().isRated(7), isFalse);
    });
  });
}
