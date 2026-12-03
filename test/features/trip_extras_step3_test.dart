// Trip charges step 3 (29 Nov): the offer shows each toll the driver pays and
// that it is paid back; the earnings row shows the tolls paid back; a toll not
// in the fare can be claimed within 48 hours.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/domain/models/earning_model.dart';
import 'package:saaradhigo_driver/features/earnings/presentation/widgets/earning_trip_tile.dart';
import 'package:saaradhigo_driver/ui/incoming_offer_card.dart';

import '../support/driver_ui_fixtures.dart';

final offerWithToll = <String, dynamic>{
  ...sampleOfferWithEarning,
  'payment_method': 'upi',
  'estimated_fare': '783.00',
  'earning': '627.00',
  'commission_rate': '15.00',
  'commission_amount': '114.00',
  'trip_extras': [
    {
      'label': 'Toll: Outer Ring Road',
      'amount': '42.00',
      'you_pay': true,
      'words':
          'You pay it at the plaza. Paid back to you in full with this trip.',
    },
  ],
  'paid_back': '42.00',
};

void main() {
  setUpAll(loadSgFonts);

  test('the offer reads its tolls and what is paid back', () {
    final o = OfferData.fromPayload(offerWithToll);
    expect(o.extras.single.label, 'Toll: Outer Ring Road');
    expect(o.extras.single.youPay, isTrue);
    expect(o.paidBack, '₹42');
    expect(OfferData.fromPayload(sampleOfferWithEarning).extras, isEmpty);
    expect(OfferData.fromPayload(sampleOfferWithEarning).paidBack, isNull);
  });

  testWidgets('the offer card shows the toll and that it is paid back', (
    tester,
  ) async {
    setPhoneSurface(tester);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      sgApp(
        IncomingOfferCard(
          payload: offerWithToll,
          alert: false,
          mapProvider: kPlaceholderMaps,
          onAccept: () {},
          onDecline: () {},
          onExpired: () {},
        ),
      ),
    );
    await tester.pump();
    expect(find.byKey(const Key('offer_extra_0')), findsOneWidget);
    expect(find.text('Toll: Outer Ring Road'), findsOneWidget);
    expect(
      find.text(
        'You pay it at the plaza. Paid back to you in full with this trip.',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('offer_paid_back')), findsOneWidget);
    expect(find.text('+ ₹42 tolls paid back'), findsOneWidget);
  });

  testWidgets(
    'the earnings row shows tolls paid back and offers a claim within 48 h',
    (tester) async {
      final recent = DateTime.now()
          .subtract(const Duration(hours: 2))
          .toIso8601String();
      final e = EarningModel.fromJson({
        'id': 1,
        'trip_id_val': 1388,
        'amount': '743.00',
        'commission': '116.00',
        'net_amount': '627.00',
        'created_at': recent,
        'method': 'online',
        'cash_in_hand': false,
        'tolls_fees_paid_back': '42.00',
        'tolls_fees_paid_back_label': 'Tolls and fees paid back',
      });
      await tester.pumpWidget(
        sgApp(SingleChildScrollView(child: EarningTripTile(earning: e))),
      );
      expect(find.byKey(const Key('earning_tolls_paid_back')), findsOneWidget);
      expect(find.text('Tolls and fees paid back'), findsOneWidget);
      expect(find.byKey(const Key('earning_claim_toll_1388')), findsOneWidget);
    },
  );

  test('a claim is open for 48 hours after the trip', () {
    final now = DateTime.utc(2026, 11, 29, 12);
    expect(claimOpen('2026-11-28T13:00:00Z', now: now), isTrue);
    expect(claimOpen('2026-11-27T11:00:00Z', now: now), isFalse);
    expect(claimOpen(null, now: now), isFalse);
  });
}
