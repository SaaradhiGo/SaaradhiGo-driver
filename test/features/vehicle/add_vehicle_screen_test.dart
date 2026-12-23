import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/core/market/market_config.dart';
import 'package:saaradhigo_driver/core/market/market_config_store.dart';
import 'package:saaradhigo_driver/domain/models/vehicle_model.dart';
import 'package:saaradhigo_driver/features/onboarding/data/models/vehicle_request_dto.dart';
import 'package:saaradhigo_driver/features/vehicle/domain/repositories/vehicles_repository.dart';
import 'package:saaradhigo_driver/features/vehicle/presentation/providers/add_vehicle_options.dart';
import 'package:saaradhigo_driver/features/vehicle/presentation/providers/vehicle_info_providers.dart';
import 'package:saaradhigo_driver/features/vehicle/presentation/screens/add_vehicle_screen.dart';
import 'package:saaradhigo_driver/features/requirements/requirements_api.dart';
import 'package:saaradhigo_driver/shared/widgets/buttons.dart';

/// What the server offers for a market (Hyderabad on QA).
const _options = AddVehicleOptions(
  types: ['auto', 'hatchback', 'sedan', 'suv'],
  minYear: 2011,
  maxYear: 2026,
);

final _optionsOverride = addVehicleOptionsProvider.overrideWith(
  (ref) async => _options,
);

/// The catalogue the server returns for a class (US standard order).
class _Api extends RequirementsApi {
  _Api() : super(Dio());
  @override
  Future<Map<String, dynamic>> catalogue(String type) async => {
    'makes': [
      {
        'make': 'Toyota',
        'models': [
          {'id': 1, 'model': 'Camry'},
          {'id': 2, 'model': 'Corolla'},
        ],
      },
      {
        'make': 'Honda',
        'models': [
          {'id': 3, 'model': 'Civic'},
        ],
      },
    ],
    'colours': ['White'],
  };
}

final _apiOverride = requirementsApiProvider.overrideWithValue(_Api());

/// Picks "Other" for make and types a make and a model.
Future<void> _typeMakeModel(
  WidgetTester tester,
  String make,
  String model,
) async {
  await tester.tap(find.byKey(const Key('add_make')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Other').last);
  await tester.pumpAndSettle();
  final fields = find.byType(TextFormField);
  await tester.enterText(fields.at(0), make);
  await tester.enterText(fields.at(1), model);
  await tester.pumpAndSettle();
}

class FakeVehiclesRepository implements VehiclesRepository {
  VehicleRequestDto? lastAddedDto;
  Object? throwOnAdd;

  @override
  Future<List<VehicleModel>> getVehicles() async => [];

  @override
  Future<void> switchActiveVehicle(int vehicleId) async {}

  @override
  Future<VehicleModel> updateVehicle(
    int vehicleId,
    Map<String, dynamic> data,
  ) async => const VehicleModel(
    id: 1,
    vehicleNumber: 'TS07AB1234',
    vehicleType: 'sedan',
  );

  @override
  Future<VehicleModel> addVehicle(
    VehicleRequestDto dto, {
    dynamic onProgress,
  }) async {
    lastAddedDto = dto;
    if (throwOnAdd != null) throw throwOnAdd!;
    return VehicleModel(
      id: 101,
      vehicleNumber: dto.registrationNumber,
      vehicleType: dto.vehicleType,
      brand: dto.make,
      model: dto.model,
    );
  }
}

void main() {
  testWidgets(
    'AddVehicleScreen renders title, chips, inputs, and action buttons',
    (tester) async {
      final fakeRepo = FakeVehiclesRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            vehiclesRepositoryProvider.overrideWithValue(fakeRepo),
            _optionsOverride,
            _apiOverride,
          ],
          child: const MaterialApp(home: AddVehicleScreen()),
        ),
      );

      await tester.pumpAndSettle();

      // Verify Title & Description
      expect(find.text('Add vehicle'), findsOneWidget);
      expect(find.text('Vehicle details'), findsOneWidget);

      // Verify Category Chips
      // The classes come from the server, not a built-in list: no BIKE here.
      expect(find.text('Sedan'), findsOneWidget);
      expect(find.text('SUV'), findsOneWidget);
      expect(find.text('Hatchback'), findsOneWidget);
      expect(find.text('Auto'), findsOneWidget);
      expect(find.text('BIKE'), findsNothing);

      // Verify Form Inputs
      expect(find.text('Make'), findsOneWidget);
      expect(find.text('Model'), findsOneWidget);
      expect(find.text('Number plate'), findsOneWidget);
      expect(find.text('Year'), findsOneWidget);
      expect(find.text('Colour'), findsOneWidget);

      // Verify Document Upload Cards
      expect(find.text('Registration Certificate (RC)'), findsOneWidget);
      expect(find.text('Vehicle Front/Side Photo'), findsOneWidget);

      // Verify Submit & Cancel Buttons
      expect(find.byType(PrimaryButton), findsOneWidget);
      expect(find.text('Register & Set Active Vehicle'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
    },
  );

  testWidgets('AddVehicleScreen shows validation errors on empty submit', (
    tester,
  ) async {
    final fakeRepo = FakeVehiclesRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          vehiclesRepositoryProvider.overrideWithValue(fakeRepo),
          _optionsOverride,
          _apiOverride,
        ],
        child: const MaterialApp(home: AddVehicleScreen()),
      ),
    );

    await tester.pumpAndSettle();

    // Tap submit button without filling fields
    final submitButton = find.text('Register & Set Active Vehicle');
    await tester.ensureVisible(submitButton);
    await tester.tap(submitButton);
    await tester.pumpAndSettle();

    // Verify form validation errors appear
    expect(find.text('Brand is required'), findsOneWidget);
    expect(find.text('Model is required'), findsOneWidget);
    expect(find.text('License plate number is required'), findsOneWidget);
  });

  testWidgets(
    'AddVehicleScreen shows Discard Changes dialog when form is dirty',
    (tester) async {
      final fakeRepo = FakeVehiclesRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            vehiclesRepositoryProvider.overrideWithValue(fakeRepo),
            _optionsOverride,
            _apiOverride,
          ],
          child: const MaterialApp(home: AddVehicleScreen()),
        ),
      );

      await tester.pumpAndSettle();

      // Pick a make from the catalogue.
      await tester.tap(find.byKey(const Key('add_make')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Toyota').last);
      await tester.pumpAndSettle();

      // Tap back button in AppBar
      final backButton = find.byIcon(Icons.arrow_back_rounded);
      await tester.tap(backButton);
      await tester.pumpAndSettle();

      // Verify Discard Changes dialog appears
      expect(find.text('Discard Changes?'), findsOneWidget);
      expect(find.text('Keep Editing'), findsOneWidget);
      expect(find.text('Discard'), findsOneWidget);
    },
  );

  testWidgets(
    'a year older than the market allows is stopped before the server',
    (tester) async {
      final fakeRepo = FakeVehiclesRepository();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            vehiclesRepositoryProvider.overrideWithValue(fakeRepo),
            _optionsOverride,
            _apiOverride,
          ],
          child: const MaterialApp(home: AddVehicleScreen()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, '2023'),
        '2005',
      );
      final submit = find.text('Register & Set Active Vehicle');
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.text('Enter a year from 2011 to 2026'), findsOneWidget);
      expect(fakeRepo.lastAddedDto, isNull);
    },
  );

  testWidgets('a plate that cannot be a plate is stopped before the server', (
    tester,
  ) async {
    final fakeRepo = FakeVehiclesRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          vehiclesRepositoryProvider.overrideWithValue(fakeRepo),
          _optionsOverride,
          _apiOverride,
        ],
        child: const MaterialApp(home: AddVehicleScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'TS09AB1234'),
      'AAAAAAA',
    );
    final submit = find.text('Register & Set Active Vehicle');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid number plate'), findsOneWidget);
  });

  testWidgets('no RC: the banner is scrolled into view, not left off screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final fakeRepo = FakeVehiclesRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          vehiclesRepositoryProvider.overrideWithValue(fakeRepo),
          _optionsOverride,
          _apiOverride,
        ],
        child: const MaterialApp(home: AddVehicleScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await _typeMakeModel(tester, 'Maruti', 'Dzire');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'TS09AB1234'),
      'TS09AB1234',
    );
    await tester.enterText(find.widgetWithText(TextFormField, '2023'), '2020');
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.last, 'White');
    final submit = find.text('Register & Set Active Vehicle');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();

    final banner = find.text(
      'Registration Certificate (RC) document is required.',
    );
    expect(banner, findsOneWidget);
    expect(
      tester.getTopLeft(banner).dy,
      inInclusiveRange(0, 640),
      reason: 'the message is on screen where the driver is looking',
    );
    expect(fakeRepo.lastAddedDto, isNull);
  });

  testWidgets('a long server error wraps instead of ending in an ellipsis', (
    tester,
  ) async {
    final fakeRepo = FakeVehiclesRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          vehiclesRepositoryProvider.overrideWithValue(fakeRepo),
          _optionsOverride,
          _apiOverride,
        ],
        child: const MaterialApp(home: AddVehicleScreen()),
      ),
    );
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(
      find
          .descendant(
            of: find.widgetWithText(TextFormField, 'TS09AB1234'),
            matching: find.byType(TextField),
          )
          .first,
    );
    expect(field.decoration!.errorMaxLines, 3);
  });

  testWidgets('make and model come from the class catalogue, Other last', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          vehiclesRepositoryProvider.overrideWithValue(
            FakeVehiclesRepository(),
          ),
          _optionsOverride,
          _apiOverride,
        ],
        child: const MaterialApp(home: AddVehicleScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add_make')));
    await tester.pumpAndSettle();
    final names = [
      for (final w in tester.widgetList<Text>(
        find.descendant(
          of: find.byType(DropdownMenuItem<String>),
          matching: find.byType(Text),
        ),
      ))
        w.data,
    ];
    expect(names, ['Toyota', 'Honda', 'Other']);
    await tester.tap(find.text('Toyota').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add_model')));
    await tester.pumpAndSettle();
    expect(find.text('Camry'), findsWidgets);
    expect(find.text('Civic'), findsNothing);
  });

  group('hints follow the driver\'s country', () {
    test('a US driver sees a US plate hint, an Indian one an Indian plate', () {
      expect(AddVehicleScreen.plateHint('US'), '7ABC123');
      expect(AddVehicleScreen.plateHint('IN'), 'TS09AB1234');
    });

    testWidgets('no Indian examples are shown to a US driver', (tester) async {
      MarketConfigStore.instance.debugSet(
        MarketConfig.usFallback,
        from: 'selected',
      );
      addTearDown(
        () => MarketConfigStore.instance.debugSet(
          MarketConfig.builtIn,
          from: 'built-in',
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            vehiclesRepositoryProvider.overrideWithValue(
              FakeVehiclesRepository(),
            ),
            _optionsOverride,
            _apiOverride,
          ],
          child: const MaterialApp(home: AddVehicleScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('7ABC123'), findsOneWidget);
      expect(find.textContaining('Maruti'), findsNothing);
      expect(find.textContaining('TS09'), findsNothing);
      expect(find.textContaining('Dzire'), findsNothing);
    });
  });
}
