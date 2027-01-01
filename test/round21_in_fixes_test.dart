// The driver failures of the round 21 India phone run (1 Jan 2027).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:saaradhigo_driver/core/location/location_providers.dart';
import 'package:saaradhigo_driver/domain/models/trip_model.dart';
import 'package:saaradhigo_driver/features/earnings/presentation/widgets/payout_step.dart';
import 'package:saaradhigo_driver/features/support/presentation/providers/support_providers.dart';
import 'package:saaradhigo_driver/features/support/presentation/widgets/sos_widgets.dart';
import 'package:saaradhigo_driver/features/trip/presentation/providers/trip_session_state.dart';
import 'package:saaradhigo_driver/l10n/app_localizations.dart';
import 'package:saaradhigo_driver/domain/models/sos_alert_model.dart';
import 'package:saaradhigo_driver/ui/driver_documents_view.dart';
import 'package:saaradhigo_driver/ui/driver_f_logic.dart';

import 'features/support/support_notifiers_test.dart'
    show StubSupportRepository;

TripSessionState _done({String method = 'cash', String? payment}) =>
    TripSessionState(
      trip: TripModel(
        id: 9,
        status: TripStatus.completed,
        paymentMethod: method,
        paymentStatus: payment,
      ),
      status: TripStatus.completed,
    );

void main() {
  test('a trip paid online asks for no cash', () {
    expect(_done(payment: 'pending').needsCashCollection, isTrue);
    expect(_done(payment: 'completed').needsCashCollection, isFalse);
    expect(
      _done(method: 'online', payment: 'completed').needsCashCollection,
      isFalse,
    );
  });

  test('the payout sentence is the app\'s own outside English', () {
    const setup = {
      'step': 'activation',
      'method': 'UPI',
      'line': 'UPI added. Nothing more to do.',
    };
    final te = lookupAppLocalizations(const Locale('te'));
    final en = lookupAppLocalizations(const Locale('en'));
    expect(payoutStepLine(te, setup), te.payStepActivation('UPI'));
    expect(payoutStepLine(en, setup), setup['line']);
    expect(payoutStepAction(te, setup), isNull);
  });

  test('the server\'s checklist items have names in Telugu', () {
    final te = lookupAppLocalizations(const Locale('te'));
    for (final key in const [
      'address_proof',
      'emergency_contact',
      'driving_licence',
      'gig_board_notice',
      'vehicle',
    ]) {
      final name = docDisplayName(
        te,
        DocItem(
          key: key,
          label: 'English',
          present: true,
          state: DocState.approved,
        ),
      );
      expect(name, isNot('English'), reason: key);
    }
  });

  testWidgets('SOS says it was sent and offers the way back', (t) async {
    final repo = StubSupportRepository()
      ..alert = const SosAlertModel(id: 21, status: 'open');
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          supportRepositoryProvider.overrideWithValue(repo),
          driverPositionProvider.overrideWithValue(const LatLng(17.4, 78.4)),
        ],
        child: const MaterialApp(
          home: Scaffold(body: Center(child: TripSosButton(tripId: 9))),
        ),
      ),
    );
    final hold = await t.startGesture(
      t.getCenter(find.byKey(const Key('trip_sos_hold'))),
    );
    await t.pump();
    await t.pump(const Duration(seconds: 3));
    await hold.up();
    await t.pumpAndSettle();
    expect(find.textContaining('SOS sent.'), findsOneWidget);
    await t.tap(find.byKey(const Key('sos_mistake')));
    await t.pumpAndSettle();
    expect(repo.lastMistakeId, 21);
    expect(find.textContaining('Marked as a mistake'), findsOneWidget);
  });
}
