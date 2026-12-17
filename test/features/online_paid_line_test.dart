/// 17 Dec (QA): an India card trip read "Paid by Card" at trip end while the
/// rider had yet to pay by checkout. The summary now says "Rider pays online"
/// until the server says the trip is paid, then what it was paid with.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/domain/models/trip_model.dart';
import 'package:saaradhigo_driver/features/trip/presentation/providers/trip_providers.dart';
import 'package:saaradhigo_driver/features/trip/presentation/providers/trip_session_notifier.dart';
import 'package:saaradhigo_driver/features/trip/presentation/screens/trip_summary_screen.dart';
import 'package:saaradhigo_driver/l10n/app_localizations.dart';

const _indiaCard = TripModel(
  id: 1427,
  status: TripStatus.completed,
  paymentMethod: 'card',
  paymentStatus: 'pending',
  currency: 'INR',
  estimatedFare: '356.00',
  finalFare: '356.00',
);

/// The session as the server reads it; each re-read returns [next].
class _Session extends TripSessionNotifier {
  _Session(this.seed, this.next);
  final TripModel seed;
  final TripModel next;
  int reads = 0;

  @override
  TripSessionState build() {
    super.build();
    return TripSessionState(trip: seed, status: TripStatus.completed);
  }

  @override
  Future<void> refreshCompletedTrip() async {
    reads++;
    state = state.copyWith(trip: next);
  }
}

void main() {
  final l = lookupAppLocalizations(const Locale('en'));

  test('the paid line: never paid before the server says so', () {
    String? line(TripModel t) => summaryPaidLine(t, l, needsCash: false)?.$1;
    expect(line(_indiaCard), 'Rider pays online');
    expect(summaryPaidLine(_indiaCard, l, needsCash: false)!.$2, isTrue);
    final paid = _indiaCard.copyWith(paymentStatus: 'completed');
    expect(line(paid.copyWith(paidWith: 'card')), 'Paid by Card');
    expect(line(paid.copyWith(paidWith: 'upi')), 'Paid by UPI');
    expect(line(paid), 'Paid online');
    // Cash is unchanged: collect first, then "Cash collected".
    final cash = _indiaCard.copyWith(paymentMethod: 'cash');
    expect(summaryPaidLine(cash, l, needsCash: true), isNull);
    expect(line(cash.copyWith(paymentStatus: 'completed')), 'Cash collected');
    // A US card held at booking, once captured, is the card.
    final us = paid.copyWith(currency: 'USD');
    expect(line(us), 'Paid by Card');
  });

  testWidgets('the summary flips to paid once the rider pays', (t) async {
    final session = _Session(
      _indiaCard,
      _indiaCard.copyWith(paymentStatus: 'completed', paidWith: 'upi'),
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [tripSessionNotifierProvider.overrideWith(() => session)],
        child: Consumer(
          builder: (context, ref, _) => MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: TripSummaryScreen(
              trip: ref.watch(tripSessionNotifierProvider).trip!,
            ),
          ),
        ),
      ),
    );
    await t.pump();
    expect(find.text('Rider pays online'), findsOneWidget);
    expect(find.text('Paid by Card'), findsNothing);

    await t.pump(kSummaryPaymentPoll);
    await t.pump();
    expect(session.reads, 1);
    expect(find.text('Paid by UPI'), findsOneWidget);
    expect(find.text('Rider pays online'), findsNothing);

    // Paid: no more reads.
    await t.pump(kSummaryPaymentPoll * 3);
    expect(session.reads, 1);
  });
}
