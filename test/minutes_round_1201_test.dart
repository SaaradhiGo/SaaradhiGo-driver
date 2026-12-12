import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:saaradhigo_driver/domain/models/trip_model.dart';
import 'package:saaradhigo_driver/features/trip_history/presentation/widgets/trip_history_card.dart';

/// 1 Dec review: one duration everywhere. The server sends 38.95 minutes; the
/// drop screen rounds it to 39, so the trips list must not truncate it to 38.
void main() {
  setUpAll(() => initializeDateFormatting('en'));

  testWidgets('the trips card rounds the minutes', (t) async {
    const trip = TripModel(
      id: 1,
      status: TripStatus.completed,
      distanceKm: 35.2,
      durationMin: 38.95,
      createdAt: '2026-12-01T20:19:00Z',
      currency: 'INR',
      timezone: 'Asia/Kolkata',
    );
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TripHistoryCard(trip: trip, onTap: () {}),
        ),
      ),
    );
    expect(find.text('39m'), findsOneWidget);
    expect(find.text('38m'), findsNothing);
  });
}
