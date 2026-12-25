import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:saaradhigo_driver/core/market/market_config.dart';
import 'package:saaradhigo_driver/core/market/market_config_store.dart';
import 'package:saaradhigo_driver/core/theme/locale_controller.dart';
import 'package:saaradhigo_driver/features/dashboard/presentation/widgets/driver_map.dart';
import 'package:saaradhigo_driver/features/earnings/presentation/widgets/payout_step.dart';
import 'package:saaradhigo_driver/features/notifications/presentation/screens/notifications_screen.dart';
import 'package:saaradhigo_driver/ui/driver_home_view.dart';
import 'package:saaradhigo_driver/ui/sg_format.dart';
import 'package:saaradhigo_driver/ui/sg_l10n.dart';

void _us() => MarketConfigStore.instance.debugSet(MarketConfig.usFallback);
void _india() => MarketConfigStore.instance.debugSet(MarketConfig.builtIn);

Widget _home({required String label, bool online = false}) => MaterialApp(
  home: Scaffold(
    body: DriverHomeView(
      map: const SizedBox.expand(),
      online: online,
      statusLabel: label,
      onMenu: () {},
    ),
  ),
);

void main() {
  tearDown(_india);

  group('home map centre', () {
    test('a US driver never opens on Hyderabad', () {
      _us();
      expect(marketFallbackCenter(), kUsFallbackMapCenter);
      expect(marketFallbackCenter(), isNot(kFallbackMapCenter));
    });

    test('a US market city centre wins when the server names one', () {
      MarketConfigStore.instance.debugSet(
        const MarketConfig(
          countryCode: 'US',
          countryName: 'United States',
          callingCode: '1',
          currency: CurrencyConfig(code: 'USD', symbol: r'$'),
          distanceUnit: 'mi',
          emergency: EmergencyConfig(number: '911'),
          cities: [
            CityConfig(
              code: 'boise',
              name: 'Boise',
              center: LatLng(43.7, -116.3),
            ),
          ],
        ),
      );
      expect(marketFallbackCenter(), const LatLng(43.7, -116.3));
    });

    test('India keeps the Hyderabad fallback', () {
      _india();
      expect(marketFallbackCenter(), kFallbackMapCenter);
    });
  });

  group('payout wording by country', () {
    testWidgets('US says bank account, no UPI; India keeps UPI', (t) async {
      late String us, india;
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) {
              final l = sgL10n(c);
              _us();
              us = payoutStepLine(l, {'step': 'add'})!;
              _india();
              india = payoutStepLine(l, {'step': 'add'})!;
              return const SizedBox();
            },
          ),
        ),
      );
      expect(us, 'Add a bank account to get paid');
      expect(us.toLowerCase(), isNot(contains('upi')));
      expect(india, contains('UPI'));
    });
  });

  group('home status pill', () {
    testWidgets('offline shows the heading once, no second Offline pill', (
      t,
    ) async {
      await t.pumpWidget(_home(label: 'Offline'));
      expect(find.byKey(const Key('home_status_pill')), findsNothing);
      expect(find.text("You're offline"), findsOneWidget);
    });

    testWidgets(
      'online shows the heading once; transitional states keep the pill',
      (t) async {
        await t.pumpWidget(_home(label: 'Online', online: true));
        expect(find.byKey(const Key('home_status_pill')), findsNothing);
        expect(find.text("You're online"), findsOneWidget);
        await t.pumpWidget(_home(label: 'Going online'));
        expect(find.byKey(const Key('home_status_pill')), findsOneWidget);
      },
    );
  });

  group('notification time', () {
    test('a UTC stamp is shown on the phone clock', () {
      final utc = DateTime.utc(2026, 12, 22, 15, 30);
      final local = utc.toLocal();
      final h = local.hour % 12 == 0 ? 12 : local.hour % 12;
      final mm = local.minute.toString().padLeft(2, '0');
      final ap = local.hour >= 12 ? 'PM' : 'AM';
      expect(formatNotificationTime(utc), '$h:$mm $ap');
      expect(formatNotificationTime(null), '');
    });
  });

  group('country formats', () {
    test('US phone, ZIP and date hints; India unchanged', () {
      expect(sgPhoneExample('US'), '+1 (208) 555-0123');
      expect(sgPostalHint('US'), '83642');
      expect(sgPhoneExample('IN'), isNull);
      expect(sgPostalHint('IN'), isNull);
      expect(sgDateHint('US'), 'mm/dd/yyyy');
      expect(sgDateHint('IN'), 'dd/mm/yyyy');
      expect(sgMarketDate(DateTime(2027, 3, 9), 'US'), '03/09/2027');
      expect(sgMarketDate(DateTime(2027, 3, 9), 'IN'), '09/03/2027');
    });
  });

  group('Two Englishes by account country', () {
    Future<List<String>> read(WidgetTester t, String country) async {
      late List<String> out;
      await t.pumpWidget(
        MaterialApp(
          locale: withMarketRegion(const Locale('en'), country),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Builder(
            builder: (c) {
              final l = sgL10n(c);
              out = [
                l.tripCancelledTitle,
                l.tripCancelledByPassenger,
                l.cmCancelled,
              ];
              return const SizedBox();
            },
          ),
        ),
      );
      return out;
    }

    testWidgets('US driver reads Canceled', (t) async {
      expect(await read(t, 'US'), [
        'Ride canceled',
        'Ride canceled by passenger',
        'Canceled',
      ]);
    });

    testWidgets('India driver reads Cancelled', (t) async {
      expect(await read(t, 'IN'), [
        'Ride cancelled',
        'Ride Cancelled by Passenger',
        'Cancelled',
      ]);
    });

    testWidgets('no-context strings follow the market too', (t) async {
      _us();
      expect(sgStrings().tripCancelledTitle, 'Ride canceled');
      _india();
      expect(sgStrings().tripCancelledTitle, 'Ride cancelled');
    });
  });
}
