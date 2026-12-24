import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:saaradhigo_driver/domain/models/driver_profile_model.dart';
import 'package:saaradhigo_driver/domain/models/user_model.dart';
import 'package:saaradhigo_driver/features/profile/presentation/providers/profile_providers.dart';
import 'package:saaradhigo_driver/features/profile/presentation/screens/driver_profile_screen.dart';
import 'package:saaradhigo_driver/features/requirements/get_ready_screen.dart';
import 'package:saaradhigo_driver/features/requirements/requirement_forms.dart';
import 'package:saaradhigo_driver/features/requirements/requirements_api.dart';
import 'package:saaradhigo_driver/features/vehicle/presentation/providers/vehicle_info_providers.dart';
import 'package:saaradhigo_driver/l10n/app_localizations.dart';

import '../../requirements_test.dart' show marketJson;
import '../profile/driver_profile_vehicle_cta_test.dart'
    show FakeProfileNotifier, FakeVehicleInfoNotifier;

/// Round 14: the photo guide always shows "Take photo", a refused camera is explained, date
/// fields look like the other fields, and vehicle classes are named like the rider app.

Widget _host(Widget child, {String country = 'IN'}) => MaterialApp(
  locale: Locale('en', country == 'US' ? 'US' : 'IN'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: child,
);

class _DeniedPicker extends ImagePickerPlatform {
  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async => throw PlatformException(code: 'camera_access_denied');
}

Json _req(String country, {List<String> types = const ['sedan']}) {
  final m = marketJson(country);
  return {
    ...m,
    'personal': {
      ...(m['personal'] as Map<String, dynamic>),
      'dob': '1990-03-09',
    },
    'identity': {
      ...(m['identity'] as Map<String, dynamic>),
      'license_expiry': '2028-10-31',
    },
    'vehicle_types': types,
  };
}

Widget _screen(Widget s, String country, {List<String>? types}) =>
    ProviderScope(
      overrides: [
        requirementsProvider.overrideWith(
          (ref) async => Requirements.fromJson(
            _req(country, types: types ?? const ['sedan']),
          ),
        ),
      ],
      child: _host(s, country: country),
    );

void main() {
  for (final (name, size) in [
    ('360x640', const Size(360, 640)),
    ('411x891', const Size(411, 891)),
  ]) {
    testWidgets(
      'GuideSheet "Take photo" is on screen and tappable at 2.0x text, $name',
      (t) async {
        t.view.physicalSize = size;
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await t.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (c, w) => MediaQuery(
              data: MediaQuery.of(c).copyWith(
                textScaler: const TextScaler.linear(2.0),
                padding: const EdgeInsets.only(top: 24, bottom: 48),
              ),
              child: w!,
            ),
            home: Builder(
              builder: (c) => Scaffold(
                body: TextButton(
                  key: const Key('open'),
                  onPressed: () => pickGuidedPhoto(
                    c,
                    guide: 'Keep your face inside the oval, in good light.',
                    oval: true,
                  ),
                  child: const Text('go'),
                ),
              ),
            ),
          ),
        );
        await t.tap(find.byKey(const Key('open')));
        await t.pumpAndSettle();
        final btn = find.text('Take photo');
        expect(btn, findsOneWidget);
        await t.ensureVisible(btn);
        await t.pumpAndSettle();
        final r = t.getRect(btn);
        expect(r.bottom, lessThanOrEqualTo(size.height - 48));
        expect(r.top, greaterThanOrEqualTo(0));
        final oval = t.getSize(find.byKey(const Key('face_oval_guide')));
        expect(oval.width, lessThanOrEqualTo(size.shortestSide * 0.4));
        await t.tap(btn);
        await t.pumpAndSettle();
        expect(find.text('Take photo'), findsNothing);
      },
    );
  }

  testWidgets('a refused camera shows the message with Open settings', (
    t,
  ) async {
    final prior = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _DeniedPicker();
    addTearDown(() => ImagePickerPlatform.instance = prior);
    await t.pumpWidget(
      _host(
        Builder(
          builder: (c) => Scaffold(
            body: TextButton(
              key: const Key('open'),
              onPressed: () => pickGuidedPhoto(c, guide: 'Guide text'),
              child: const Text('go'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.byKey(const Key('open')));
    await t.pumpAndSettle();
    await t.tap(find.text('Take photo'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('camera_needed_dialog')), findsOneWidget);
    expect(find.text('Camera access needed'), findsOneWidget);
    expect(find.text('Open settings'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('camera_needed_dialog')), findsNothing);
  });

  for (final (country, dob) in [('IN', '09/03/1990'), ('US', '03/09/1990')]) {
    testWidgets('date fields are filled fields in $country format', (t) async {
      await t.pumpWidget(_screen(const PersonalReqScreen(), country));
      await t.pumpAndSettle();
      final f = find.byKey(const Key('req_dob'));
      await t.ensureVisible(f);
      expect(find.descendant(of: f, matching: find.text(dob)), findsOneWidget);
      final dec = t.widget<InputDecorator>(
        find.descendant(of: f, matching: find.byType(InputDecorator)),
      );
      expect(dec.decoration.labelText, isNotEmpty);
      expect(dec.decoration.suffixIcon, isA<Icon>());
      expect(
        (dec.decoration.suffixIcon! as Icon).icon,
        Icons.calendar_today_rounded,
      );
    });
  }

  testWidgets('vehicle type list uses the rider app names', (t) async {
    await t.pumpWidget(
      _screen(const VehicleReqScreen(), 'US', types: ['hatchback', 'standard']),
    );
    await t.pumpAndSettle();
    await t.tap(find.byType(DropdownButtonFormField<String>).first);
    await t.pumpAndSettle();
    expect(find.text('Mini'), findsOneWidget);
    expect(find.text('Standard'), findsOneWidget);
    expect(find.text('hatchback'), findsNothing);
  });

  for (final (code, shown) in [
    ('hatchback', 'Mini'),
    ('standard', 'Standard'),
  ]) {
    testWidgets('profile Category shows $shown for $code', (t) async {
      final profile = DriverProfileModel(
        id: 1,
        user: const UserModel(id: 1, fullName: 'Vikram Singh'),
        approved: true,
        ratings: 4.8,
        totalTrips: 1,
        activeVehicleDetails: {
          'brand': 'Maruti',
          'model': 'Swift',
          'vehicle_number': 'TS09AB1234',
          'vehicle_type': {'type': code, 'description': code},
        },
      );
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            driverProfileNotifierProvider.overrideWith(
              () => FakeProfileNotifier(ProfileState.loaded(profile)),
            ),
            vehicleInfoNotifierProvider.overrideWith(
              () => FakeVehicleInfoNotifier(
                const VehicleInfoState(
                  status: VehicleInfoStatus.empty,
                  allVehicles: [],
                  activeVehicle: null,
                ),
              ),
            ),
          ],
          child: const MaterialApp(home: DriverProfileScreen()),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text(shown), findsOneWidget);
    });
  }

  group('date picker start (round 14)', () {
    final first = DateTime(1946), last = DateTime(2026, 12, 24);
    test('opens on the saved date', () {
      expect(
        pickerStart('1988-06-14', DateTime(2001), first, last),
        DateTime(1988, 6, 14),
      );
    });
    test('opens on the fallback with no date', () {
      expect(pickerStart(null, DateTime(2001), first, last), DateTime(2001));
    });
    test('a saved date outside the range is clamped', () {
      expect(pickerStart('2020-01-01', last, last, DateTime(2051)), last);
    });
  });

  test('a vehicle with no catalogue link shows its model by name', () {
    final cat = {
      'makes': [
        {
          'make': 'Toyota',
          'models': [
            {'id': 7, 'model': 'Corolla'},
            {'id': 9, 'model': 'Camry'},
          ],
        },
      ],
    };
    expect(modelIdByName(cat, 'Toyota', 'camry'), '9');
    expect(modelIdByName(cat, 'Honda', 'Camry'), isNull);
    expect(modelIdByName(cat, 'Toyota', null), isNull);
  });
}
