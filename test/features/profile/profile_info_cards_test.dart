/// Profile's information cards: no overflow at 320dp with long values, the
/// phone and date in the market's format, and sentence-case labels.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:saaradhigo_driver/core/market/market_config.dart';
import 'package:saaradhigo_driver/core/market/market_config_store.dart';
import 'package:saaradhigo_driver/domain/models/driver_profile_model.dart';
import 'package:saaradhigo_driver/domain/models/user_model.dart';
import 'package:saaradhigo_driver/features/profile/presentation/providers/profile_notifier.dart';
import 'package:saaradhigo_driver/features/profile/presentation/providers/profile_providers.dart';
import 'package:saaradhigo_driver/features/profile/presentation/screens/driver_profile_screen.dart';
import 'package:saaradhigo_driver/features/vehicle/presentation/providers/vehicle_info_providers.dart';
import 'package:saaradhigo_driver/ui/sg_format.dart';

import 'driver_profile_vehicle_cta_test.dart'
    show FakeProfileNotifier, FakeVehicleInfoNotifier;

DriverProfileModel _profile(String phone) => DriverProfileModel(
  id: 1,
  user: UserModel(id: 1, fullName: 'Test Driver', phoneNumber: phone),
  approved: true,
  ratings: 4.8,
  totalTrips: 12,
  licenseDoc: 'doc.jpg',
  licenseExpiry: DateTime(2029, 12, 18),
  activeVehicleDetails: const {
    'brand': 'Mercedes-Benz',
    'model': 'Sprinter Passenger Van',
    'vehicle_number': 'ABC1234',
    'color': 'Midnight Silver Metallic',
    'year': 2023,
    'vehicle_type': {'description': 'A 4-door car for up to 4 riders.'},
  },
);

Future<void> _pump(WidgetTester tester, String phone, double width) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 1800);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        driverProfileNotifierProvider.overrideWith(
          () => FakeProfileNotifier(ProfileState.loaded(_profile(phone))),
        ),
        vehicleInfoNotifierProvider.overrideWith(
          () => FakeVehicleInfoNotifier(
            const VehicleInfoState(
              status: VehicleInfoStatus.success,
              allVehicles: [],
              activeVehicle: null,
            ),
          ),
        ),
      ],
      child: const MaterialApp(home: DriverProfileScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  final store = MarketConfigStore.instance;
  setUpAll(() => initializeDateFormatting('en'));
  tearDown(() => store.debugSet(MarketConfig.builtIn, from: 'built-in'));

  for (final width in const [320.0, 360.0]) {
    testWidgets('long values wrap with no overflow at ${width.toInt()}dp', (
      tester,
    ) async {
      await _pump(tester, '+12085550182', width);
      expect(tester.takeException(), isNull);
      expect(find.text('A 4-door car for up to 4 riders.'), findsOneWidget);
    });
  }

  testWidgets('US: phone and expiry in US format, US spellings', (
    tester,
  ) async {
    store.debugSet(MarketConfig.usFallback, from: 'selected');
    await _pump(tester, '+12085550182', 360);
    expect(find.text('+1 (208) 555-0182'), findsOneWidget);
    expect(find.text('Dec 18, 2029'), findsOneWidget);
    expect(find.text('License expiry'), findsOneWidget);
  });

  testWidgets('India: phone and expiry in Indian format, Indian spellings', (
    tester,
  ) async {
    await _pump(tester, '+919704464007', 360);
    expect(find.text('+91 97044 64007'), findsOneWidget);
    expect(find.text('18 Dec 2029'), findsOneWidget);
    expect(find.text('Licence expiry'), findsOneWidget);
    expect(find.text('Personal information'), findsOneWidget);
  });

  test('trip money keeps its cents; payment reads Card in the US', () {
    store.debugSet(MarketConfig.usFallback, from: 'selected');
    expect(sgMoney2('18.80', currency: 'USD'), r'$18.80');
    expect(sgPaymentLabel('CARD'), 'Card');
    expect(sgPaymentLabel('CASH'), 'Cash');
    store.debugSet(MarketConfig.builtIn, from: 'built-in');
    expect(sgPaymentLabel('UPI'), 'Digital');
  });
}
