/// QA round 19: notification taps, repeated notices, the payout notice, the
/// Elite page, whole error messages, the SMS consent version and the
/// read-only chat.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/domain/models/elite_status_model.dart';
import 'package:saaradhigo_driver/domain/models/notification_model.dart';
import 'package:saaradhigo_driver/features/dashboard/presentation/widgets/payout_setup_banner.dart';
import 'package:saaradhigo_driver/features/incentives/presentation/providers/incentives_providers.dart';
import 'package:saaradhigo_driver/features/incentives/presentation/screens/elite_partner_screen.dart';
import 'package:saaradhigo_driver/features/notifications/domain/dedupe.dart';
import 'package:saaradhigo_driver/features/notifications/domain/notification_routing.dart';
import 'package:saaradhigo_driver/features/notifications/presentation/open_notification.dart';
import 'package:saaradhigo_driver/features/notifications/presentation/providers/notification_preferences_provider.dart';
import 'package:saaradhigo_driver/features/earnings/presentation/providers/tier3_providers.dart';
import 'package:saaradhigo_driver/features/requirements/requirements_api.dart';
import 'package:saaradhigo_driver/ui/sg_banner.dart';
import 'package:saaradhigo_driver/domain/models/trip_model.dart';
import 'package:saaradhigo_driver/features/support/presentation/providers/support_providers.dart';
import 'package:saaradhigo_driver/features/support/presentation/screens/trip_chat_screen.dart';
import 'package:saaradhigo_driver/ui/driver_trip_views.dart';
import 'package:saaradhigo_driver/ui/incoming_offer_card.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:go_router/go_router.dart';
import 'package:saaradhigo_driver/core/notifications/push_notice.dart';
import 'package:saaradhigo_driver/features/notifications/presentation/notification_host.dart';
import 'package:saaradhigo_driver/l10n/app_localizations.dart';
import 'package:saaradhigo_driver/routing/app_router.dart';

import '../support/driver_ui_fixtures.dart';

class _Elite extends EliteStatusNotifier {
  @override
  EliteStatusState build() => const EliteStatusState(
    status: EliteStatusStatus.success,
    eliteStatus: EliteStatusModel(
      tier: 'Gold',
      totalTrips: 1234,
      nextTier: 'Diamond',
      tripsToNextTier: 40,
      acceptanceRate: '100%',
      cancellationRate: '12.5%',
    ),
  );

  @override
  Future<void> fetchEliteStatus({bool refresh = false}) async {}
}

class _Presence extends TripChatNotifier {
  final seen = <bool>[];
  bool closed = false;

  @override
  TripChatState build() => const TripChatState();

  @override
  Future<void> open(int tripId, {bool readOnly = false}) async {}

  @override
  void setOnScreen(bool onScreen) => seen.add(onScreen);

  @override
  void close() => closed = true;
}

class _Capture implements HttpClientAdapter {
  Object? sent;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    sent = options.data;
    return ResponseBody.fromString(
      jsonEncode({
        'status': 'success',
        'data': {'effective': {}},
      }),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

NotificationModel _n(int id, String title, int minute) => NotificationModel(
  id: id,
  title: title,
  message: 'same',
  createdAt: DateTime.utc(2026, 12, 31, 10, minute),
);

void main() {
  group('notification routing', () {
    final table = <(String?, String?, int?), String>{
      ('trip.chat_message', 'ride_event', 7): '/trip-chat/7',
      ('ride.completed', 'ride_event', 7): '/history/trip/7',
      ('payout.missing_details', 'payout', null): '/onboarding/step/payouts',
      ('payout.details_changed', 'system', null): '/onboarding/step/payouts',
      (null, 'payout', null): '/onboarding/step/payouts',
      ('withdrawal.paid', 'payout', null): '/earnings',
      ('statement.ready', 'system', null): '/earnings',
      (null, 'wallet', null): '/earnings',
      (null, 'kyc', null): '/documents',
      ('document.expiring', 'system', null): '/documents',
      (null, 'ride_event', null): '/history',
      ('commission.increase_notice', 'system', null): kNotificationsRoute,
      (null, 'marketing', null): kNotificationsRoute,
      (null, 'something_new', null): kNotificationsRoute,
      // A server without the new fields.
      (null, null, null): kNotificationsRoute,
      ('trip.chat_message', null, null): kNotificationsRoute,
    };
    for (final e in table.entries) {
      test('${e.key} -> ${e.value}', () {
        final (event, type, trip) = e.key;
        expect(
          notificationRoute(event: event, notifType: type, tripId: trip),
          e.value,
        );
      });
    }

    test('the item reads trip_id and event from either place', () {
      final n = NotificationModel.fromJson({
        'id': 1,
        'notif_type': 'ride_event',
        'data': {'event': 'trip.chat_message', 'trip_id': '9'},
      });
      expect(n.event, 'trip.chat_message');
      expect(n.relatedTripId, 9);
    });

    test('tab routes are switched to, never pushed (the blank page)', () {
      for (final r in ['/earnings', '/documents', '/history/trip/3']) {
        expect(isTabRoute(r), isTrue, reason: r);
      }
      expect(isTabRoute('/trip-chat/3'), isFalse);
      final pushed = RegExp(r"push\(\s*'/(earnings|documents)(['?])");
      final offenders = [
        for (final f in Directory('lib').listSync(recursive: true))
          if (f is File &&
              f.path.endsWith('.dart') &&
              pushed.hasMatch(f.readAsStringSync()))
            f.path,
      ];
      expect(offenders, isEmpty);
    });
  });

  test('the same notification within 10 minutes shows once', () {
    final out = dedupeNotifications([
      _n(3, 'Add your payout details', 30),
      _n(2, 'Add your payout details', 5),
      _n(1, 'Add your payout details', 5),
      _n(0, 'Other', 5),
    ]);
    expect(out.map((n) => n.id), [3, 2, 0]);
  });

  testWidgets('the payout notice says the server line, folds and remembers', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    const line = 'UPI ••oksbi added. We are checking it.';
    Widget app() => ProviderScope(
      overrides: [
        balancePayoutSetupProvider.overrideWith(
          (ref) async => {'step': 'verifying', 'line': line, 'action': null},
        ),
        payoutReadyProvider.overrideWith((ref) => true),
        payoutSetupProvider.overrideWith((ref) => null),
      ],
      child: sgApp(const PayoutSetupBanner(hideActivationNote: false)),
    );
    setPhoneSurface(tester);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text(line), findsOneWidget);
    expect(find.byKey(const Key('home_payout_setup')), findsNothing);
    await tester.tap(find.byKey(const Key('home_payout_toggle')));
    await tester.pumpAndSettle();
    expect(find.text(line), findsNothing);
    // A fresh start reads the choice back.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text(line), findsNothing);
    expect(find.text('Payout setup'), findsOneWidget);
  });

  testWidgets('the payout notice is gone when the step is ready', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          balancePayoutSetupProvider.overrideWith(
            (ref) async => {'step': 'ready', 'line': 'Ready', 'action': null},
          ),
          payoutReadyProvider.overrideWith((ref) => false),
          payoutSetupProvider.overrideWith((ref) => null),
        ],
        child: sgApp(const PayoutSetupBanner()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home_payout_notice')), findsNothing);
  });

  for (final (width, scale) in [
    (320.0, 1.3),
    (320.0, 2.0),
    (360.0, 1.0),
    (480.0, 1.3),
  ]) {
    testWidgets('Elite fits $width dp at text scale $scale', (tester) async {
      await loadSgFonts();
      tester.view.physicalSize = Size(width, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [eliteStatusNotifierProvider.overrideWith(_Elite.new)],
          child: sgApp(const ElitePartnerScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a long error banner shows the whole message', (tester) async {
    setPhoneSurface(tester);
    addTearDown(tester.view.reset);
    const message =
        'Too many tries. Try again in an hour, or call support and we will '
        'help you sign in.';
    await tester.pumpWidget(
      sgApp(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showSgBanner(context, message, error: true),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    final text = tester.widget<Text>(find.text(message));
    expect(text.maxLines, isNull);
    expect(text.overflow, isNull);
    // All of it is on screen.
    final box = tester.getRect(find.text(message));
    expect(box.top, greaterThanOrEqualTo(0));
    expect(box.height, greaterThan(30));
  });

  test('turning SMS offers on sends the wording version', () async {
    final capture = _Capture();
    final service = NotificationPreferencesService(
      Dio(BaseOptions(baseUrl: 'https://qa.example.test/'))
        ..httpClientAdapter = capture,
    );
    await service.save(
      channel: 'sms',
      category: 'promotional',
      optedIn: true,
      wordingVersion: 'sms-marketing-v1',
    );
    expect(
      ((capture.sent! as Map)['preferences'] as List).single,
      containsPair('wording_version', 'sms-marketing-v1'),
    );
  });

  testWidgets('a chat message elsewhere shows a notice that opens the chat', (
    tester,
  ) async {
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const Scaffold()),
        GoRoute(
          path: '/trip-chat/:id',
          builder: (_, state) =>
              Scaffold(body: Text('chat ${state.pathParameters['id']}')),
        ),
      ],
    );
    final notices = PushNotices();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appRouterProvider.overrideWithValue(router)],
        child: MaterialApp.router(
          routerConfig: router,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (_, child) =>
              NotificationHost(notices: notices, child: child!),
        ),
      ),
    );
    await tester.pumpAndSettle();
    notices.received(
      const PushNotice(event: 'trip.chat_message', tripId: 5, body: 'Hi'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Hi'), findsOneWidget);
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('chat 5'), findsOneWidget);
    // On that chat already: nothing to say.
    ScaffoldMessenger.of(tester.element(find.text('chat 5'))).clearSnackBars();
    await tester.pumpAndSettle();
    notices.received(
      const PushNotice(event: 'trip.chat_message', tripId: 5, body: 'Again'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Again'), findsNothing);
  });

  test('who is riding is read from the trip and from an offer', () {
    TripModel read(Map<String, dynamic> extra) =>
        TripModel.fromJson({'trip_id': 1, 'status': 'accepted', ...extra});
    expect(
      read({
        'passenger': {'name': 'Asha', 'has_phone': true},
      }).passengerName,
      'Asha',
    );
    expect(read({'passenger_name': 'Ravi'}).passengerName, 'Ravi');
    expect(read({'passenger_name': ''}).passengerName, isNull);
    expect(read({'passenger': null}).passengerName, isNull);
    expect(
      OfferData.fromPayload({'passenger_name': 'Ravi'}).passengerName,
      'Ravi',
    );
  });

  testWidgets('the pickup sheet says who is riding', (tester) async {
    await tester.pumpWidget(
      sgApp(
        const SingleChildScrollView(
          child: ToPickupSheet(
            riderName: 'Meena',
            pickupAddress: 'Depot',
            passengerName: 'Asha',
          ),
        ),
      ),
    );
    expect(find.text('Asha'), findsOneWidget);
    expect(find.text('Booked by Meena'), findsOneWidget);
  });

  testWidgets('the chat pings while visible and says away', (tester) async {
    final chat = _Presence();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [tripChatNotifierProvider.overrideWith(() => chat)],
        child: sgApp(const TripChatScreen(tripId: 3)),
      ),
    );
    await tester.pump();
    await tester.pump(kChatPingEvery);
    expect(chat.seen, [true]);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    expect(chat.seen.last, isFalse);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(chat.seen.last, isTrue);
    await tester.pumpWidget(const SizedBox());
    expect(chat.closed, isTrue);
  });
}
