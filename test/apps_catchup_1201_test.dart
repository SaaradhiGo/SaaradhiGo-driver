// 1 Dec apps catch-up: India money in whole rupees everywhere, and trip times
// in the trip's own zone in the website's format.
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:saaradhigo_driver/features/earnings/presentation/earnings_display.dart';
import 'package:saaradhigo_driver/features/trip_history/data/driver_trip_lines.dart';
import 'package:saaradhigo_driver/ui/sg_format.dart';

void main() {
  setUpAll(() async => initializeDateFormatting('en'));

  group('whole rupees', () {
    test('sgMoney keeps India whole even when asked for decimals', () {
      expect(sgMoney('803.00', currency: 'INR', whole: false), '₹803');
      expect(sgMoney('0', currency: 'INR', whole: false), '₹0');
      expect(sgMoney('176.5', currency: 'INR', whole: false), '₹177');
    });

    test('US keeps its cents', () {
      expect(sgMoney('12.40', currency: 'USD', whole: false), r'$12.40');
      expect(sgMoney2('12.4', currency: 'USD'), r'$12.40');
    });

    test(
      'sgMoney2 reads India in whole rupees; ledger lines drop empty paise',
      () {
        expect(sgMoney2('845.00', currency: 'INR'), '₹845');
        expect(ledgerMoney('845.00', symbol: '₹'), '₹845');
        expect(ledgerMoney('-845.00', symbol: '₹'), '−₹845');
        expect(ledgerMoney('12.40', symbol: r'$'), r'$12.40');
      },
    );
  });

  group('sgStamp', () {
    test('a Hyderabad trip reads in IST whatever the phone zone', () {
      // 05:05 UTC = 10:35 IST.
      expect(
        sgStamp(
          '2026-12-01T05:05:00Z',
          currency: 'INR',
          timezone: 'Asia/Kolkata',
        ),
        '1 Dec 2026, 10:35 AM IST',
      );
      // No zone from the API: India falls back to Asia/Kolkata.
      expect(
        sgStamp('2026-11-30T23:35:00Z', currency: 'INR'),
        '1 Dec 2026, 5:05 AM IST',
      );
    });

    test('a Boise trip reads month first with its own abbreviation', () {
      expect(
        sgStamp(
          '2026-12-01T17:35:00Z',
          currency: 'USD',
          timezone: 'America/Boise',
        ),
        'Dec 1, 2026, 10:35 AM MST',
      );
      expect(
        sgStamp(
          '2026-07-01T17:35:00Z',
          currency: 'USD',
          timezone: 'America/Boise',
        ),
        'Jul 1, 2026, 11:35 AM MDT',
      );
    });

    test('unparsable is null', () {
      expect(sgStamp('soon'), isNull);
    });
  });

  test('trip lines parse the website endpoint', () {
    final t = DriverTripLines.fromJson({
      'currency': 'INR',
      'public_ref': 'HYD-261201-JA3W',
      'timezone': 'Asia/Kolkata',
      'status': 'completed',
      'fare': '803.00',
      'platform_fee': '0.00',
      'tips': '0.00',
      'earned': '803.00',
      'cash_in_hand': '845.00',
      'tolls_fees_paid_back': '42.00',
      'payment': 'settled',
    });
    expect(t.reference, 'HYD-261201-JA3W');
    expect(t.tollsPaidBack, '42.00');
    expect(t.cashInHand, '845.00');
    expect(t.notCollected, isFalse);
  });
}
