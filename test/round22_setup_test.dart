/// Round 22: a US driver can finish setup in the app (consent, acknowledgement,
/// inspection, expiry dates, doors); an unapproved driver can delete the
/// account; a card trip's carried fee is not called cash; US payouts say bank.
library;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/core/market/market_config.dart';
import 'package:saaradhigo_driver/core/market/market_config_store.dart';
import 'package:saaradhigo_driver/domain/models/trip_model.dart';
import 'package:saaradhigo_driver/features/earnings/presentation/widgets/payout_step.dart';
import 'package:saaradhigo_driver/features/requirements/get_ready_screen.dart';
import 'package:saaradhigo_driver/features/requirements/requirement_forms.dart';
import 'package:saaradhigo_driver/features/requirements/requirements_api.dart';
import 'package:saaradhigo_driver/features/requirements/setup_steps.dart';
import 'package:saaradhigo_driver/features/trip/presentation/providers/trip_providers.dart';
import 'package:saaradhigo_driver/features/trip/presentation/providers/trip_session_notifier.dart';
import 'package:saaradhigo_driver/features/trip/presentation/screens/trip_summary_screen.dart';
import 'package:saaradhigo_driver/l10n/app_localizations.dart';

Json _item(String key, String step, {String status = 'missing'}) => {
  'key': key,
  'section': step,
  'label': key,
  'help': '',
  'need': 'required',
  'blocks_online': true,
  'status': status,
  'reason': null,
  'expires': null,
  'step': step,
  'files': [
    if (const {'registration', 'insurance', 'inspection'}.contains(key))
      {
        'key': key,
        'label': key,
        'status': 'missing',
        'reason': null,
        'uploaded_at': null,
        'vehicle': true,
      },
  ],
};

Json _data({String country = 'US', String bg = 'not_started'}) {
  final items = [
    _item('accessibility_ack', 'personal'),
    if (country == 'US') _item('background_consent', 'identity'),
    _item('background_check', 'identity'),
    _item('vehicle', 'vehicle'),
    _item('registration', 'vehicle_docs'),
    _item('insurance', 'vehicle_docs'),
    _item('inspection', 'vehicle_docs'),
  ]..removeWhere((i) => country == 'IN' && i['key'] == 'accessibility_ack');
  const steps = ['personal', 'identity', 'vehicle', 'vehicle_docs'];
  return {
    'upload_kinds': {
      'registration': 'rc_doc',
      'insurance': 'insurance_doc',
      'inspection': 'inspection_doc',
    },
    'config': {
      'country': country,
      'languages': ['en'],
      if (country == 'US') 'vehicle_min_doors': 4,
    },
    'checklist': {
      'items': items,
      'steps': [
        for (final (n, s) in steps.indexed)
          {
            'key': s,
            'number': n + 1,
            'items': [
              for (final i in items)
                if (i['step'] == s) i['key'],
            ],
            'status': 'todo',
          },
      ],
      'done': 0,
      'total': items.length,
      'blocking': <String>[],
      'approved': false,
      'next_step': 'personal',
    },
    'personal': {
      'full_name': 'Test Driver',
      'name_pending': null,
      'dob': null,
      'address': null,
      'emergency_contacts': [],
    },
    'identity': {
      'license_number': '',
      'license_state': '',
      'license_expiry': null,
      'background_check_status': bg,
    },
    'payout_method': {'kind': 'stripe', 'stripe_status': 'not_started'},
    'states': [
      {'code': 'ID', 'name': 'Idaho'},
    ],
    'relationships': [
      {'code': 'spouse', 'label': 'Spouse'},
    ],
    'vehicle_types': ['standard'],
    'vehicle_years': [2026, 2020],
  };
}

class _Api extends RequirementsApi {
  _Api({this.cars = const []}) : super(Dio());
  final List<Json> cars;
  final calls = <String>[];
  @override
  Future<List<Json>> vehicles() async => cars;
  @override
  Future<Json> catalogue(String type) async => {
    'colours': ['White'],
    'makes': [
      {
        'make': 'Toyota',
        'models': [
          {'id': 1, 'model': 'Camry'},
        ],
      },
    ],
  };
  @override
  Future<Json> saveVehicle(int? id, Json body) async {
    calls.add('vehicle $id ${body.keys.join(',')} ${body['doors']}');
    return {'id': 5};
  }

  @override
  Future<Json> backgroundDisclosure() async => {
    'disclosure': {
      'title': 'Disclosure regarding background investigation',
      'paragraphs': ['DeepTrics LLC may obtain information about you.'],
    },
  };
  @override
  Future<Json> recordDisclosure() async {
    calls.add('read');
    return {};
  }

  @override
  Future<String> authoriseBackground() async {
    calls.add('authorise');
    return '';
  }

  @override
  Future<Json> acknowledgeAccessibility() async {
    calls.add('acknowledge');
    return {};
  }
}

Future<void> _pump(
  WidgetTester t,
  Widget child, {
  String country = 'US',
  String bg = 'not_started',
  _Api? api,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(411, 1600);
  addTearDown(t.view.reset);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        requirementsProvider.overrideWith(
          (ref) async => Requirements.fromJson(_data(country: country, bg: bg)),
        ),
        requirementsApiProvider.overrideWithValue(api ?? _Api()),
      ],
      child: MaterialApp(
        locale: Locale('en', country),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: child,
      ),
    ),
  );
  await t.pumpAndSettle();
}

class _Session extends TripSessionNotifier {
  _Session(this.seed);
  final TripModel seed;
  @override
  TripSessionState build() {
    super.build();
    return TripSessionState(trip: seed, status: TripStatus.completed);
  }

  @override
  Future<void> refreshCompletedTrip() async {}
}

void main() {
  testWidgets('consent: read the disclosure, tick, authorise', (t) async {
    final api = _Api();
    await _pump(t, const SetupStepScreen(stepKey: 'identity'), api: api);
    expect(find.text('Background check: Not started'), findsOneWidget);
    expect(find.textContaining('not_started'), findsNothing);
    await t.tap(find.byKey(const Key('background_read')));
    await t.pumpAndSettle();
    expect(find.textContaining('DeepTrics LLC'), findsOneWidget);
    await t.tap(find.byKey(const Key('background_authorise')));
    await t.pump();
    expect(api.calls, isEmpty, reason: 'not ticked yet');
    await t.tap(find.byKey(const Key('background_agree')));
    await t.pump();
    await t.tap(find.byKey(const Key('background_authorise')));
    await t.pumpAndSettle();
    expect(api.calls, ['read', 'authorise']);
    expect(find.byType(SetupStepScreen), findsOneWidget);
  });

  testWidgets('the background states read as words', (t) async {
    for (final (code, words) in const [
      ('pending', 'In progress'),
      ('clear', 'Passed'),
      ('consider', 'Being reviewed'),
      ('failed', 'Not passed'),
    ]) {
      await t.pumpWidget(const SizedBox());
      await _pump(t, const IdentityReqScreen(), bg: code);
      expect(find.text('Background check: $words'), findsOneWidget);
    }
  });

  testWidgets('accessibility: the driver agrees on the personal step', (
    t,
  ) async {
    final api = _Api();
    await _pump(t, const SetupStepScreen(stepKey: 'personal'), api: api);
    await t.ensureVisible(find.byKey(const Key('accessibility_agree')));
    await t.tap(find.byKey(const Key('accessibility_agree')));
    await t.pumpAndSettle();
    expect(api.calls, ['acknowledge']);
  });

  testWidgets('vehicle papers: inspection upload and both expiry dates', (
    t,
  ) async {
    final api = _Api(
      cars: [
        {'id': 5},
      ],
    );
    await _pump(t, const SetupStepScreen(stepKey: 'vehicle_docs'), api: api);
    expect(find.byKey(const Key('setup_upload_inspection')), findsOneWidget);
    expect(find.byKey(const Key('setup_expiry_inspection')), findsNothing);
    for (final key in ['registration', 'insurance']) {
      await t.ensureVisible(find.byKey(Key('setup_expiry_$key')));
      await t.tap(find.byKey(Key('setup_expiry_$key')));
      await t.pumpAndSettle();
      await t.tap(find.text('OK'));
      await t.pumpAndSettle();
    }
    expect(api.calls, [
      'vehicle 5 registration_expiry null',
      'vehicle 5 insurance_expiry null',
    ]);
  });

  testWidgets('a US vehicle asks for doors and saves them on a new car', (
    t,
  ) async {
    final api = _Api();
    await _pump(t, const VehicleReqScreen(), api: api);
    await t.tap(find.byKey(const Key('req_doors')));
    await t.pumpAndSettle();
    await t.tap(find.text('4').last);
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const Key('req_save_vehicle')));
    await t.tap(find.byKey(const Key('req_save_vehicle')));
    await t.pumpAndSettle();
    expect(api.calls.last, 'vehicle 5 doors 4');
  });

  testWidgets('India is unchanged: no consent, expiry dates or doors', (
    t,
  ) async {
    final api = _Api(
      cars: [
        {'id': 5},
      ],
    );
    for (final step in ['identity', 'vehicle_docs']) {
      await t.pumpWidget(const SizedBox());
      await _pump(
        t,
        SetupStepScreen(stepKey: step),
        country: 'IN',
        api: api,
      );
      expect(find.byKey(const Key('setup_background_consent')), findsNothing);
      expect(find.byKey(const Key('setup_expiry_insurance')), findsNothing);
    }
    await t.pumpWidget(const SizedBox());
    await _pump(t, const VehicleReqScreen(), country: 'IN');
    expect(find.byKey(const Key('req_doors')), findsNothing);
  });

  testWidgets('a driver in setup can delete the account', (t) async {
    await _pump(t, const GetReadyScreen());
    expect(find.byKey(const Key('delete_account_link')), findsOneWidget);
    await t.tap(find.byKey(const Key('signout_menu')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('delete_menu_item')), findsOneWidget);
  });

  test('the US payout line names a bank account only', () {
    addTearDown(
      () => MarketConfigStore.instance.debugSet(MarketConfig.builtIn),
    );
    final l = lookupAppLocalizations(const Locale('en'));
    const served = {
      'step': 'add',
      'line': 'Add a bank account or UPI ID to get paid.',
    };
    MarketConfigStore.instance.debugSet(MarketConfig.usFallback);
    expect(payoutStepLine(l, served), 'Add a bank account to get paid');
    MarketConfigStore.instance.debugSet(MarketConfig.builtIn);
    expect(payoutStepLine(l, served), served['line']);
  });

  testWidgets('a carried fee is cash only on a cash trip', (t) async {
    for (final (method, currency, text) in const [
      ('card', 'USD', "charged to the rider's card"),
      ('cash', 'USD', 'in the cash to collect'),
      ('online', 'INR', 'paid online by the rider'),
    ]) {
      final trip = TripModel(
        id: 1,
        status: TripStatus.completed,
        paymentMethod: method,
        paymentStatus: 'completed',
        currency: currency,
        finalFare: '28.98',
        riderPayable: '33.73',
      );
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(
        ProviderScope(
          key: ValueKey(method),
          overrides: [
            tripSessionNotifierProvider.overrideWith(() => _Session(trip)),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: TripSummaryScreen(trip: trip),
          ),
        ),
      );
      await t.pump();
      expect(find.textContaining(text), findsOneWidget, reason: method);
      await t.pumpWidget(const SizedBox());
    }
  });
}
