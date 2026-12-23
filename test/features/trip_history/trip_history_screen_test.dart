import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/domain/models/trip_model.dart';
import 'package:saaradhigo_driver/features/trip_history/domain/repositories/trip_history_repository.dart';
import 'package:saaradhigo_driver/features/trip_history/presentation/providers/trip_history_providers.dart';
import 'package:saaradhigo_driver/features/trip_history/presentation/screens/trip_history_screen.dart';
import 'package:saaradhigo_driver/features/trip_history/presentation/widgets/trip_history_card.dart';

class FakeTripHistoryRepository implements TripHistoryRepository {
  List<TripModel> trips = [
    const TripModel(
      id: 1,
      status: TripStatus.completed,
      riderName: 'Rahul Sharma',
      finalFare: '480',
      pickupAddress: 'Taj Mahal Palace',
      destinationAddress: 'BKC',
      distanceKm: 8.4,
      durationMin: 22,
    ),
    const TripModel(
      id: 2,
      status: TripStatus.cancelled,
      riderName: 'Priya Desai',
      pickupAddress: 'Andheri West',
      destinationAddress: 'Juhu Beach',
      cancellationReason: 'Rider cancelled',
    ),
  ];

  @override
  Future<List<TripModel>> getDriverHistory({
    String? status,
    DateTimeRange? dateRange,
    int page = 1,
    int pageSize = 10,
  }) async {
    if (status == 'completed') {
      return trips.where((t) => t.status == TripStatus.completed).toList();
    }
    if (status == 'cancelled') {
      return trips.where((t) => t.status == TripStatus.cancelled).toList();
    }
    return trips;
  }

  @override
  Future<TripModel> getTripDetails(int tripId) async {
    return trips.firstWhere((t) => t.id == tripId);
  }
}

Widget _buildHarness(FakeTripHistoryRepository repository) {
  return ProviderScope(
    overrides: [tripHistoryRepositoryProvider.overrideWithValue(repository)],
    child: const MaterialApp(home: TripHistoryScreen()),
  );
}

void main() {
  testWidgets('renders trips, header, and filter chips', (tester) async {
    final repo = FakeTripHistoryRepository();

    await tester.pumpWidget(_buildHarness(repo));
    await tester.pumpAndSettle();

    expect(find.text('Trips'), findsOneWidget);
    expect(find.text('Date range'), findsOneWidget);
    expect(find.text('All'), findsOneWidget);
    expect(find.text('Completed'), findsNWidgets(2));
    expect(find.text('Cancelled'), findsNWidgets(2));

    expect(find.byType(TripHistoryCard), findsNWidgets(2));
    expect(find.text('Rahul Sharma'), findsOneWidget);
    expect(find.text('Priya Desai'), findsOneWidget);
    expect(find.text('₹480'), findsOneWidget);
    expect(find.text('₹0'), findsOneWidget);
  });

  // 23 Dec store screenshot: "Cancelled" was half off the right edge. Every chip must be whole on
  // screen at phone widths, at the default and a large text size.
  for (final (width, scale) in [(360.0, 1.0), (411.0, 1.0), (360.0, 1.3)]) {
    testWidgets(
      'filter chips are all fully on screen at ${width.toInt()} dp, text x$scale',
      (tester) async {
        tester.view.physicalSize = Size(width * 3, 800 * 3);
        tester.view.devicePixelRatio = 3;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpWidget(_buildHarness(FakeTripHistoryRepository()));
        await tester.pumpAndSettle();

        for (final label in ['Date range', 'All', 'Completed', 'Cancelled']) {
          final rect = tester.getRect(
            find.descendant(
              of: find.byKey(const Key('trip_filter_bar')),
              matching: find.text(label),
            ),
          );
          expect(rect.left, greaterThanOrEqualTo(0), reason: label);
          expect(rect.right, lessThanOrEqualTo(width), reason: label);
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  // 23 Dec device check: a bare Wrap shrank to its content, so the chips sat centred and the
  // payment type sat next to the duration instead of at the card's right edge.
  testWidgets('chips start at the left; payment type sits at the card right', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800 * 3, 800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_buildHarness(FakeTripHistoryRepository()));
    await tester.pumpAndSettle();

    // Wide, so the row has room to spare and a centred row would start far from the edge.
    final bar = tester.getRect(find.byKey(const Key('trip_filter_bar')));
    final firstChip = tester.getRect(
      find.descendant(
        of: find.byKey(const Key('trip_filter_bar')),
        matching: find.text('Date range'),
      ),
    );
    expect(firstChip.left - bar.left, lessThan(72));

    final card = tester.getRect(find.byType(TripHistoryCard).first);
    final payment = tester.getRect(
      find
          .descendant(
            of: find.byType(TripHistoryCard).first,
            matching: find.text('Digital'),
          )
          .first,
    );
    expect(card.right - payment.right, lessThan(72));
  });

  testWidgets('filters list when tapping Completed chip', (tester) async {
    final repo = FakeTripHistoryRepository();

    await tester.pumpWidget(_buildHarness(repo));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Completed').first);
    await tester.pumpAndSettle();

    expect(find.byType(TripHistoryCard), findsOneWidget);
    expect(find.text('Rahul Sharma'), findsOneWidget);
    expect(find.text('Priya Desai'), findsNothing);
  });

  testWidgets('renders empty state when no trips match filter', (tester) async {
    final repo = FakeTripHistoryRepository();
    repo.trips = [];

    await tester.pumpWidget(_buildHarness(repo));
    await tester.pumpAndSettle();

    expect(find.byType(TripHistoryCard), findsNothing);
    expect(find.text('No Recent Trips'), findsOneWidget);
  });
}
