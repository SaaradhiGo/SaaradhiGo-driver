// The driver failures of the round 21 US phone run (1 Jan 2027).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:saaradhigo_driver/core/location/location_providers.dart';
import 'package:saaradhigo_driver/domain/models/driver_profile_model.dart';
import 'package:saaradhigo_driver/domain/models/earning_model.dart';
import 'package:saaradhigo_driver/domain/models/earnings_summary_model.dart';
import 'package:saaradhigo_driver/domain/models/withdrawal_model.dart';
import 'package:saaradhigo_driver/features/dashboard/presentation/driver_dashboard_screen.dart';
import 'package:saaradhigo_driver/features/earnings/presentation/screens/earnings_dashboard_screen.dart';
import 'package:saaradhigo_driver/features/earnings/presentation/widgets/earning_trip_tile.dart';
import 'package:saaradhigo_driver/features/profile/presentation/providers/profile_providers.dart';
import 'package:saaradhigo_driver/l10n/app_localizations.dart';
import 'package:saaradhigo_driver/ui/driver_home_view.dart';
import 'package:saaradhigo_driver/ui/sg_format.dart';
import 'package:saaradhigo_driver/ui/sg_text.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final tracking = LocationState.tracking(
    position: const LatLng(43.6, -116.2),
    timestamp: DateTime(2027, 1, 1),
  );
  final loaded = ProfileState.loaded(
    const DriverProfileModel(id: 1, approved: true),
  );

  test('go online is "getting ready" until profile and location are in', () {
    bool ready(ProfileState p, LocationState l, {bool preflight = false}) =>
        goOnlineGettingReady(p, l, preflight: preflight);
    expect(ready(const ProfileState.loading(), tracking), isTrue);
    expect(ready(loaded, const LocationState.acquiring()), isTrue);
    expect(ready(loaded, tracking, preflight: true), isTrue);
    expect(ready(loaded, tracking), isFalse);
    expect(
      ready(loaded, const LocationState.serviceDisabled()),
      isFalse,
      reason: 'the blocker explains that one',
    );
  });

  testWidgets('the button says so and cannot be tapped', (t) async {
    var taps = 0;
    await t.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: DriverHomeView(
            map: const SizedBox.expand(),
            online: false,
            statusLabel: 'Offline',
            gettingReady: true,
            onMenu: () {},
            onGoOnline: () => taps++,
          ),
        ),
      ),
    );
    expect(find.text('Getting ready…'), findsOneWidget);
    await t.tap(find.byKey(const Key('home_go_online')));
    expect(taps, 0);
  });

  test('Home "Today you earned" includes the tip, like Earnings', () {
    const summary = EarningsSummaryModel(todayEarned: '50.94');
    expect(
      homeTodayFigure(const AsyncData({'earned': '56.42'}), summary),
      '56.42',
    );
    expect(homeTodayFigure(const AsyncData(null), summary), '50.94');
    expect(homeTodayFigure(const AsyncLoading(), summary), isNull);
  });

  test('transactions run newest first, payouts among the trips', () {
    const old = WithdrawalModel(id: 1, requestedAt: '2026-12-28T10:35:00Z');
    const early = EarningModel(id: 2, createdAt: '2027-01-01T01:12:00Z');
    const late = EarningModel(id: 3, createdAt: '2027-01-01T04:31:00Z');
    expect(newestFirst([early, late], [old]), [late, early, old]);
  });

  testWidgets('a tip has its own line on the trip row', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EarningTripTile(
            earning: EarningModel.fromJson({
              'id': 1,
              'net_amount': '25.92',
              'tip': '5.48',
            }),
          ),
        ),
      ),
    );
    expect(find.byKey(const Key('earning_tip')), findsOneWidget);
    expect(find.text(sgMoney2('5.48')!), findsOneWidget);
  });

  test('Spanish: the words the run found in English', () {
    final before = SgText.languageCode;
    addTearDown(() => SgText.useLanguage(before));
    SgText.useLanguage('es');
    expect(sgPaymentLabel('CARD'), 'Tarjeta');
    final es = lookupAppLocalizations(const Locale('es'));
    expect(es.menuProfile, 'Perfil');
    expect(es.sosAlertLabel, isNot(contains('Alert')));
  });
}
