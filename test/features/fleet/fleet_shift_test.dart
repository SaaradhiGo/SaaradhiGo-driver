import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:dio/dio.dart';
import 'package:saaradhigo_driver/core/uploads/presigned_upload_service.dart';
import 'package:saaradhigo_driver/core/uploads/upload_exceptions.dart';
import 'package:saaradhigo_driver/core/uploads/upload_kind.dart';
import 'package:saaradhigo_driver/features/fleet/fleet_api.dart';
import 'package:saaradhigo_driver/features/fleet/shift_card.dart';
import 'package:saaradhigo_driver/features/fleet/shift_form_screen.dart';
import 'package:saaradhigo_driver/features/fleet/shift_screen.dart';
import 'package:saaradhigo_driver/l10n/app_localizations.dart';

Map<String, dynamic> _shift({
  String status = 'planned',
  String fuel = 'petrol',
}) => {
  'id': 4,
  'status': status,
  'planned_start': '2026-12-12T04:30:00Z',
  'planned_end': '2026-12-12T12:30:00Z',
  'vehicle': {
    'plate': 'TS09FQ1211',
    'make': 'Maruti',
    'model': 'Dzire',
    'colour': 'White',
    'fuel_type': fuel,
    'vehicle_type': 'sedan',
  },
  'fleet_owner': {'id': 1, 'name': 'SaaradhiGo Fleet (QA)'},
  'cash_collected_minor': 45000,
};

FleetState _state(List<Map<String, dynamic>> shifts) => FleetState.fromJson({
  'engagement': {'id': 3, 'type': 'employee'},
  'shifts': shifts,
});

Widget _host(Widget child, {List<Override> overrides = const []}) =>
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: child),
      ),
    );

class _FakeUploads extends PresignedUploadService {
  _FakeUploads() : super(dio: Dio());
  int count = 0;
  @override
  Future<S3UploadResult> upload({
    required UploadKind kind,
    required Uint8List bytes,
    required String mimeType,
    void Function(int sent, int total)? onProgress,
    CancelToken? cancelToken,
  }) async {
    expect(kind, UploadKind.fleetPhoto);
    return S3UploadResult(key: 'fleet_photos/k${count++}.jpg');
  }
}

class _FakeApi extends FleetApi {
  _FakeApi(this.shifts) : super(Dio(), _FakeUploads());
  final FleetState shifts;
  ShiftEntry? sent;
  bool? sentCheckIn;
  Map<String, ShiftPhoto>? sentPhotos;
  @override
  Future<FleetState> load() async => shifts;
  @override
  Future<FleetShift> send({
    required bool checkIn,
    required ShiftEntry entry,
    required Map<String, ShiftPhoto> photos,
  }) async {
    sent = entry;
    sentCheckIn = checkIn;
    sentPhotos = photos;
    return shifts.shifts.first;
  }
}

// A 1x1 PNG, so the thumbnail decodes.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

Future<ShiftPhoto?> _photo() async => ShiftPhoto(_png, 'image/png');

void main() {
  group('shift times and fuel labels', () {
    test('same day reads 1:54 AM – 3:49 PM', () {
      final p = shiftTimeParts(
        DateTime(2026, 12, 11, 1, 54),
        DateTime(2026, 12, 11, 15, 49),
      );
      expect('${p.start} – ${p.end}', '1:54 AM – 3:49 PM');
    });

    test('an end on another day carries the day', () {
      final p = shiftTimeParts(
        DateTime(2026, 12, 11, 1, 54),
        DateTime(2026, 12, 12, 15, 49),
      );
      expect(p.end, 'Sat 3:49 PM');
    });

    testWidgets('fuel types read Petrol, Diesel, CNG, Electric', (t) async {
      late AppLocalizations l;
      await t.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (c) {
              l = AppLocalizations.of(c);
              return const SizedBox();
            },
          ),
        ),
      );
      expect(
        ['petrol', 'diesel', 'cng', 'electric'].map((f) => fuelTypeLabel(l, f)),
        ['Petrol', 'Diesel', 'CNG', 'Electric'],
      );
    });
  });

  group('home shift card', () {
    testWidgets('no shift', (t) async {
      await t.pumpWidget(
        _host(ShiftCard(state: _state([]), onStart: () {}, onEnd: () {})),
      );
      expect(find.text('No shift planned'), findsOneWidget);
      expect(find.text('Your fleet plans your shifts.'), findsOneWidget);
      expect(find.byKey(const Key('shift_start')), findsNothing);
    });

    testWidgets('planned shift shows car, plate, fleet and Start shift', (
      t,
    ) async {
      var started = false;
      await t.pumpWidget(
        _host(
          ShiftCard(
            state: _state([_shift()]),
            onStart: () => started = true,
            onEnd: () {},
          ),
        ),
      );
      expect(find.text('TS09FQ1211'), findsOneWidget);
      expect(find.textContaining('Maruti Dzire'), findsOneWidget);
      expect(find.textContaining('SaaradhiGo Fleet (QA)'), findsOneWidget);
      expect(find.textContaining('Petrol'), findsOneWidget);
      expect(find.textContaining(RegExp(r'\d:\d\d [AP]M – ')), findsOneWidget);
      final details = t.widget<Text>(find.textContaining('Maruti Dzire'));
      expect(details.maxLines, isNull); // the times wrap, never cut off
      expect(details.overflow, isNot(TextOverflow.ellipsis));
      await t.tap(find.byKey(const Key('shift_start')));
      expect(started, isTrue);
    });

    testWidgets('active shift shows On shift and End shift', (t) async {
      var ended = false;
      await t.pumpWidget(
        _host(
          ShiftCard(
            state: _state([_shift(status: 'active')]),
            onStart: () {},
            onEnd: () => ended = true,
          ),
        ),
      );
      expect(find.text('On shift \u00b7 TS09FQ1211'), findsOneWidget);
      await t.tap(find.byKey(const Key('shift_end')));
      expect(ended, isTrue);
    });
  });

  group('entry validation and body', () {
    final all = photoSides.toSet();
    ShiftEntry entry({bool electric = false, String cash = '0'}) => ShiftEntry(
      shiftId: 4,
      odometer: '1200',
      fuel: '60',
      range: '210',
      cashHanded: cash,
      electric: electric,
      checks: {for (final q in defaultChecklist) q: true},
    );

    test('refuses missing numbers and photos', () {
      expect(ShiftEntry().problem(checkIn: false, photoKeys: all), 'odometer');
      expect(
        ShiftEntry(
          odometer: '5',
          fuel: '120',
          checks: entry().checks,
        ).problem(checkIn: false, photoKeys: all),
        'fuel',
      );
      expect(
        entry(electric: true).problem(checkIn: false, photoKeys: all),
        isNull,
      );
      expect(entry().problem(checkIn: false, photoKeys: {'front'}), 'photos');
      expect(entry().problem(checkIn: false, photoKeys: all), isNull);
    });

    test('check-in needs the cash amount, nobody to name', () {
      expect(entry(cash: '').problem(checkIn: true, photoKeys: all), 'cash');
      final e = ShiftEntry(
        odometer: '5',
        fuel: '5',
        cashHanded: '100',
        checks: entry().checks,
      );
      expect(e.problem(checkIn: true, photoKeys: all), isNull);
    });

    test('a US car reads miles: the body sends km (round 22 re-run)', () {
      final body = ShiftEntry(
        shiftId: 4,
        odometer: '1000',
        fuel: '60',
        range: '100',
        cashHanded: '0',
        electric: true,
        miles: true,
        checks: {for (final q in defaultChecklist) q: true},
      ).body(checkIn: false, photoKeys: const {});
      expect(body['odometer_km'], 1609);
      expect(body['range_km'], 161);
    });

    test('fuel words: Gas in the US, Petrol in India', () async {
      final en = await AppLocalizations.delegate.load(const Locale('en'));
      expect(fuelTypeLabel(en, 'petrol', us: true), 'Gas');
      expect(fuelTypeLabel(en, 'petrol'), 'Petrol');
    });

    test('check-out body: petrol uses fuel_percent and photo_ fields', () {
      final body = entry().body(
        checkIn: false,
        photoKeys: {for (final s in photoSides) 'photo_$s': 'k_$s'},
      );
      expect(body['shift_id'], 4);
      expect(body['odometer_km'], 1200);
      expect(body['fuel_percent'], 60);
      expect(body.containsKey('battery_percent'), isFalse);
      expect(body.containsKey('cash_handed_minor'), isFalse);
      expect((body['checklist'] as Map).length, defaultChecklist.length);
      for (final s in photoSides) {
        expect(body['photo_$s'], 'k_$s');
      }
    });

    test(
      'check-in body: electric sends battery and range; cash in minor units',
      () {
        final e = ShiftEntry(
          shiftId: 4,
          odometer: '1300',
          fuel: '40',
          range: '150',
          cashHanded: '450.50',
          electric: true,
          checks: {for (final q in defaultChecklist) q: false},
          damage: [
            {'ref': 'd1', 'notes': 'Scratch'},
          ],
        );
        final body = e.body(checkIn: true, photoKeys: {'damage_d1': 'k'});
        expect(body['battery_percent'], 40);
        expect(body['range_km'], 150);
        expect(body.containsKey('fuel_percent'), isFalse);
        expect(body['cash_handed_minor'], 45050);
        expect((body['checklist'] as Map).containsKey('received_by'), isFalse);
        expect(body.containsKey('cash_expected_minor'), isFalse);
        expect(body['damage'], [
          {'ref': 'd1', 'notes': 'Scratch'},
        ]);
        expect(body['damage_d1'], 'k');
      },
    );

    test(
      'send uploads photos then posts the keys under the field names',
      () async {
        final dio = Dio();
        RequestOptions? seen;
        dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (o, h) {
              seen = o;
              h.resolve(Response(requestOptions: o, data: {'data': _shift()}));
            },
          ),
        );
        final api = FleetApi(dio, _FakeUploads());
        await api.send(
          checkIn: false,
          entry: entry(),
          photos: {
            for (final s in photoSides)
              s: ShiftPhoto(Uint8List(3), 'image/jpeg'),
          },
        );
        expect(seen!.path, '/fleet/shift/check-out/');
        final data = seen!.data as Map<String, dynamic>;
        for (final s in photoSides) {
          expect(
            (data['photo_$s'] as String).startsWith('fleet_photos/'),
            isTrue,
          );
        }
      },
    );
  });

  group('refusal messages', () {
    testWidgets('every code has its own plain words', (t) async {
      late AppLocalizations l;
      await t.pumpWidget(
        _host(
          Builder(
            builder: (c) {
              l = AppLocalizations.of(c);
              return const SizedBox();
            },
          ),
        ),
      );
      const codes = [
        'FLEET_NO_PLANNED_SHIFT',
        'FLEET_SHIFT_OPEN',
        'FLEET_VEHICLE_OUT',
        'FLEET_DOCUMENT_EXPIRES',
        'FLEET_VEHICLE_NOT_READY',
        'FLEET_TRIP_IN_PROGRESS',
        'FLEET_NO_OPEN_SHIFT',
        'ODOMETER_BACKWARDS',
        'INVALID_PHOTO',
        'FLEET_DISABLED',
        'FIELD_REQUIRED',
        'OUT_OF_RANGE',
      ];
      final general = fleetRefusalMessage(l, 'SOMETHING_ELSE');
      final seen = <String>{};
      for (final c in codes) {
        final m = fleetRefusalMessage(l, c);
        expect(m, isNot(general), reason: c);
        expect(seen.add(m), isTrue, reason: 'duplicate for $c');
      }
      expect(
        fleetRefusalMessage(l, 'FLEET_TRIP_IN_PROGRESS'),
        'Finish your trip before you end your shift.',
      );
    });
  });

  group('add my car', () {
    testWidgets('an engaged driver gets the one-engagement explanation', (
      t,
    ) async {
      final api = _FakeApi(
        FleetState.fromJson({
          'engagement': {'id': 3},
          'shifts': [_shift()],
        }),
      );
      await t.pumpWidget(
        _host(
          const AddVehicleGate(),
          overrides: [fleetApiProvider.overrideWithValue(api)],
        ),
      );
      await t.pumpAndSettle();
      expect(
        find.text(
          'Your car comes from SaaradhiGo Fleet (QA). To use your own car, ask '
          'SaaradhiGo Fleet (QA) to end your engagement first.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('the notice names the fleet from the engagement', (t) async {
      final api = _FakeApi(
        FleetState.fromJson({
          'engagement': {'id': 3, 'fleet_owner_name': 'Ace Cabs'},
          'shifts': [_shift()],
        }),
      );
      await t.pumpWidget(
        _host(
          const AddVehicleGate(),
          overrides: [fleetApiProvider.overrideWithValue(api)],
        ),
      );
      await t.pumpAndSettle();
      expect(
        find.textContaining('Your car comes from Ace Cabs.'),
        findsOneWidget,
      );
    });

    testWidgets('without a fleet name the notice falls back', (t) async {
      await t.pumpWidget(_host(const FleetEngagedNotice(fleet: '')));
      expect(
        find.textContaining('You drive for your fleet now'),
        findsOneWidget,
      );
    });
  });

  group('start shift form', () {
    Future<_FakeApi> open(
      WidgetTester t, {
      bool end = false,
      String fuel = 'petrol',
    }) async {
      t.view.physicalSize = const Size(900, 3200);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      final api = _FakeApi(
        _state([_shift(status: end ? 'active' : 'planned', fuel: fuel)]),
      );
      await t.pumpWidget(
        ProviderScope(
          overrides: [fleetApiProvider.overrideWithValue(api)],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: ShiftFormScreen(end: end, pickPhoto: _photo),
          ),
        ),
      );
      await t.pumpAndSettle();
      return api;
    }

    testWidgets('validates before sending', (t) async {
      final api = await open(t);
      await t.tap(find.byKey(const Key('shift_submit')));
      await t.pump();
      expect(find.text('Enter the odometer reading.'), findsOneWidget);
      await t.enterText(find.byKey(const Key('shift_odometer')), '1200');
      await t.enterText(find.byKey(const Key('shift_fuel')), '60');
      await t.tap(find.byKey(const Key('shift_submit')));
      await t.pump();
      expect(find.text('Take all six photos.'), findsOneWidget);
      expect(api.sent, isNull);
    });

    testWidgets('sends the entry with all six photos', (t) async {
      final api = await open(t);
      await t.enterText(find.byKey(const Key('shift_odometer')), '1200');
      await t.enterText(find.byKey(const Key('shift_fuel')), '60');
      for (final s in photoSides) {
        final k = find.byKey(Key('shift_photo_$s'));
        await t.ensureVisible(k);
        await t.tap(k);
        await t.pump();
      }
      final submit = find.byKey(const Key('shift_submit'));
      await t.ensureVisible(submit);
      await t.tap(submit);
      await t.pumpAndSettle();
      expect(api.sentCheckIn, isFalse);
      expect(api.sent!.shiftId, 4);
      expect(api.sentPhotos!.keys.toSet(), photoSides.toSet());
    });

    testWidgets('end shift shows the expected cash, an empty amount, no name', (
      t,
    ) async {
      final api = await open(t, end: true);
      expect(find.textContaining('450'), findsWidgets);
      expect(find.byKey(const Key('shift_received_by')), findsNothing);
      expect(find.text('Received by'), findsNothing);
      final cash = t.widget<TextField>(find.byKey(const Key('shift_cash')));
      expect(cash.controller!.text, isEmpty);
      expect(
        find.textContaining('The person who receives the cash confirms'),
        findsOneWidget,
      );
      expect(find.text('Interior'), findsOneWidget);
      expect(find.text('Left'), findsOneWidget);
      expect(find.textContaining('Petrol'), findsOneWidget);
      await t.enterText(find.byKey(const Key('shift_odometer')), '1300');
      await t.enterText(find.byKey(const Key('shift_fuel')), '30');
      await t.enterText(find.byKey(const Key('shift_cash')), '450');
      for (final s in photoSides) {
        final k = find.byKey(Key('shift_photo_$s'));
        await t.ensureVisible(k);
        await t.tap(k);
        await t.pump();
      }
      final submit = find.byKey(const Key('shift_submit'));
      await t.ensureVisible(submit);
      await t.tap(submit);
      await t.pumpAndSettle();
      expect(api.sentCheckIn, isTrue);
      expect(api.sent!.cashHandedMinor, 45000);
    });
  });
}
