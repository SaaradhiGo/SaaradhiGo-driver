/// Round 22, batch 2: the online notification speaks the app's language, the
/// make list follows the class, and a deleted account is confirmed.
/// `SG_SHOTS=<folder>` also writes the screens at 360x640.
library;

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/core/network/auth_session_events.dart';
import 'package:saaradhigo_driver/core/theme/app_theme.dart';
import 'package:saaradhigo_driver/features/auth/domain/auth_repository.dart';
import 'package:saaradhigo_driver/features/auth/presentation/login_mobile_screen.dart';
import 'package:saaradhigo_driver/features/auth/presentation/providers/auth_notifier.dart';
import 'package:saaradhigo_driver/features/auth/presentation/providers/auth_state.dart';
import 'package:saaradhigo_driver/features/board_notice/board_notice_api.dart'
    hide Json;
import 'package:saaradhigo_driver/features/board_notice/board_notice_screen.dart';
import 'package:saaradhigo_driver/features/profile/delete/delete_account.dart'
    hide Json;
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:saaradhigo_driver/core/location/background_permission.dart';
import 'package:saaradhigo_driver/core/location/geolocator_adapter.dart';
import 'package:saaradhigo_driver/core/location/location_providers.dart';
import 'package:saaradhigo_driver/core/network/connectivity_provider.dart';
import 'package:saaradhigo_driver/core/network/websocket_service.dart';
import 'package:saaradhigo_driver/core/theme/locale_controller.dart';
import 'package:saaradhigo_driver/domain/models/driver_profile_model.dart';
import 'package:saaradhigo_driver/features/dashboard/data/data_sources/driver_location_consumer.dart';
import 'package:saaradhigo_driver/features/dashboard/presentation/providers/dashboard_providers.dart';
import 'package:saaradhigo_driver/features/profile/presentation/providers/profile_providers.dart';
import 'package:saaradhigo_driver/features/requirements/requirement_forms.dart';
import 'package:saaradhigo_driver/features/requirements/requirements_api.dart';
import 'package:saaradhigo_driver/features/vehicle/presentation/providers/add_vehicle_options.dart';
import 'package:saaradhigo_driver/features/vehicle/presentation/screens/add_vehicle_screen.dart';
import 'package:saaradhigo_driver/l10n/app_localizations.dart';
import 'package:saaradhigo_driver/ui/sg_text.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/network/test_websocket_channel.dart';
import 'support/driver_ui_fixtures.dart' show loadSgFonts;
import 'requirements_test.dart' show marketJson;

const _shot = Key('shot');

Future<void> _save(WidgetTester t, String name) async {
  final dir = Platform.environment['SG_SHOTS'];
  if (dir == null) return;
  await t.runAsync(() async {
    final boundary = t.renderObject<RenderRepaintBoundary>(find.byKey(_shot));
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await File('$dir/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
  });
}

Widget _app(Widget home, String lang) => MaterialApp(
  debugShowCheckedModeBanner: false,
  locale: Locale(lang),
  theme: AppTheme.lightTheme,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  builder: (_, child) => RepaintBoundary(key: _shot, child: child),
  home: home,
);

void _phone(WidgetTester t) {
  t.view.devicePixelRatio = 2;
  t.view.physicalSize = const Size(720, 1280);
  addTearDown(t.view.reset);
}

class _Repo implements AuthRepository {
  @override
  Future<void> logout() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _DeleteApi extends DeleteAccountApi {
  _DeleteApi() : super(Dio());
  @override
  Future<DeleteInfo> info() async => DeleteInfo.fallback();
  @override
  Future<DeleteResult> delete(String reason) async {
    // Another call refused while the account is going.
    AuthSessionEvents.emitSessionExpired();
    await Future<void>.delayed(Duration.zero);
    return const DeleteResult(closed: true, message: '');
  }
}

class _Root extends ConsumerWidget {
  const _Root();
  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ref.watch(authNotifierProvider) is AuthUnauthenticated
      ? const LoginMobileScreen()
      : const DeleteAccountScreen();
}

class _Notice extends BoardNoticeApi {
  _Notice(this.lang) : super(Dio());
  final String lang;
  @override
  Future<BoardNotice> fetch(String language) async => BoardNotice.fromJson({
    'version': '1',
    'title': lang == 'te' ? 'డేటా పంచుకోవడం' : 'Data sharing',
    'paragraphs': [
      for (var i = 0; i < 12; i++)
        lang == 'te'
            ? 'మీ వివరాలు బోర్డుతో పంచుకుంటాము. ' * 3
            : 'We share your details with the Welfare Board. ' * 3,
    ],
    'accept_label': lang == 'te' ? 'అంగీకరిస్తున్నాను' : 'I accept',
    'required': true,
    'pending': true,
  });
}

class _Gps implements GeolocatorAdapter {
  LocationSettings? last;
  final positions = StreamController<Position>.broadcast();
  String? get notification {
    final settings = last;
    final c = settings is AndroidSettings
        ? settings.foregroundNotificationConfig
        : null;
    return c == null ? null : '${c.notificationTitle} | ${c.notificationText}';
  }

  @override
  Stream<Position> getPositionStream(LocationSettings settings) {
    last = settings;
    return positions.stream;
  }

  @override
  Stream<ServiceStatus> getServiceStatusStream() => const Stream.empty();
  @override
  Future<bool> isLocationServiceEnabled() async => true;
  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.always;
  @override
  Future<LocationPermission> requestPermission() async =>
      LocationPermission.always;
  @override
  Future<Position?> getLastKnownPosition() async => null;
  @override
  Future<Position> getCurrentPosition(LocationSettings settings) async =>
      Position(
        latitude: 17.385,
        longitude: 78.486,
        timestamp: DateTime.now(),
        accuracy: 5,
        altitude: 0,
        altitudeAccuracy: 0,
        heading: 0,
        headingAccuracy: 0,
        speed: 0,
        speedAccuracy: 0,
      );
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _Background implements BackgroundPermissionAdapter {
  @override
  Future<BackgroundGrant> request() async => BackgroundGrant.granted;
}

/// The auto-rickshaw catalogue answers only when released.
class _Catalogue extends RequirementsApi {
  _Catalogue() : super(Dio());
  final auto = Completer<void>();
  final mini = Completer<void>();
  @override
  Future<List<Json>> vehicles() async => [];
  @override
  Future<Json> catalogue(String type) async {
    await (type == 'auto' ? auto : mini).future;
    return {
      'colours': ['White'],
      'makes': [
        {
          'make': type == 'auto' ? 'Bajaj' : 'Maruti Suzuki',
          'models': [
            {'id': 1, 'model': 'One'},
          ],
        },
      ],
    };
  }
}

void main() {
  setUpAll(loadSgFonts);

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  for (final lang in ['en', 'te']) {
    testWidgets('a deleted account is confirmed, never expired ($lang)', (
      t,
    ) async {
      _phone(t);
      SgText.useLanguage(lang);
      addTearDown(() => SgText.useLanguage('en'));
      FlutterSecureStorage.setMockInitialValues({
        'access_token': 'a',
        'refresh_token': 'r',
      });
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(_Repo()),
          deleteAccountApiProvider.overrideWithValue(_DeleteApi()),
        ],
      );
      addTearDown(container.dispose);
      await t.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: _app(const _Root(), lang),
        ),
      );
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.byKey(const Key('delete_confirm_field')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await t.enterText(
        find.byKey(const Key('delete_confirm_field')),
        kDeleteWord,
      );
      await t.pump();
      await t.ensureVisible(find.byKey(const Key('delete_submit')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('delete_submit')));
      for (var i = 0; i < 20; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump(const Duration(milliseconds: 100));
      }

      final state = container.read(authNotifierProvider);
      expect(state, isA<AuthUnauthenticated>());
      expect((state as AuthUnauthenticated).accountDeleted, isTrue);
      expect(state.reason, isNull);
      final l = lookupAppLocalizations(Locale(lang));
      expect(find.text(l.accountDeleted), findsOneWidget);
      expect(find.text(l.authSessionExpired), findsNothing);
      await _save(t, 'd8-account-deleted-360x640-$lang');
      await t.pump(const Duration(seconds: 10));
    });

    testWidgets('the notice title stays readable when scrolled ($lang)', (
      t,
    ) async {
      _phone(t);
      SgText.useLanguage(lang);
      addTearDown(() => SgText.useLanguage('en'));
      await t.pumpWidget(
        ProviderScope(
          overrides: [boardNoticeApiProvider.overrideWithValue(_Notice(lang))],
          child: _app(const BoardNoticeScreen(), lang),
        ),
      );
      await t.pumpAndSettle();
      await t.drag(
        find.byKey(const Key('board_notice_body')),
        const Offset(0, -300),
      );
      await t.pumpAndSettle();
      final title = find.text(
        lookupAppLocalizations(Locale(lang)).boardNoticeTitle,
      );
      final ink = t
          .renderObject<RenderParagraph>(
            find.descendant(of: title, matching: find.byType(RichText)),
          )
          .text
          .style!
          .color!;
      final bar = AppTheme.lightTheme.appBarTheme.backgroundColor!;
      final hi = ink.computeLuminance(), lo = bar.computeLuminance();
      final ratio = hi > lo ? (hi + .05) / (lo + .05) : (lo + .05) / (hi + .05);
      expect(ratio, greaterThan(4.5));
      await _save(t, 'd7-notice-scrolled-360x640-$lang');
    });
  }

  test('the online notification follows the app language', () async {
    final gps = _Gps();
    final channel = TestWebSocketChannel();
    final container = ProviderContainer(
      overrides: [
        geolocatorAdapterProvider.overrideWithValue(gps),
        backgroundPermissionProvider.overrideWithValue(_Background()),
        isOnlineNetworkProvider.overrideWithValue(true),
        driverProfileNotifierProvider.overrideWithBuild(
          (ref, notifier) => const ProfileState.loaded(
            DriverProfileModel(
              id: 10,
              status: DriverStatus.offline,
              approved: true,
              activeVehicle: 7,
            ),
          ),
        ),
        driverLocationConsumerFactoryProvider.overrideWithValue(
          () => DriverLocationConsumer(
            tokenReader: () async => 'jwt',
            positionReader: () => const LatLng(17.385, 78.486),
            wsBaseUrlReader: () => 'wss://api.example/',
            serviceFactory: (urlBuilder) => WebSocketService(
              urlBuilder: urlBuilder,
              channelFactory: (_) => channel,
            ),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container.read(locationNotifierProvider.notifier).start();
    gps.positions.add(await gps.getCurrentPosition(const LocationSettings()));
    await pumpEventQueue();
    await container.read(availabilityNotifierProvider.notifier).goOnline();
    await pumpEventQueue();
    channel.incoming.add(
      '{"type":"connection_established","message":"Driver 10 connected"}',
    );
    await pumpEventQueue();

    String words(String lang) {
      final l = lookupAppLocalizations(Locale(lang));
      return '${l.notifTitleOnline} | ${l.availNotifSubtitle}';
    }

    expect(gps.notification, words('en'));
    await container
        .read(localeControllerProvider.notifier)
        .setLocale(const Locale('te'));
    // What main.dart does on a language change.
    container
        .read(availabilityNotifierProvider.notifier)
        .translateNotification(const Locale('te'));
    await pumpEventQueue();
    expect(gps.notification, words('te'));
    await container.read(availabilityNotifierProvider.notifier).goOffline();
    await container
        .read(localeControllerProvider.notifier)
        .setLocale(const Locale('en'));
  });

  testWidgets('a late list of another class is not shown (setup)', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(411, 1600);
    addTearDown(t.view.reset);
    final api = _Catalogue();
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          requirementsProvider.overrideWith(
            (ref) async => Requirements.fromJson({
              ...marketJson('IN'),
              'vehicle_types': ['auto', 'hatchback'],
            }),
          ),
          requirementsApiProvider.overrideWithValue(api),
        ],
        child: _app(const VehicleReqScreen(), 'en'),
      ),
    );
    await t.pump();
    await t.pump();
    await t.tap(find.byKey(const Key('req_type')));
    await t.pumpAndSettle();
    await t.tap(find.text('Mini').last);
    await t.pumpAndSettle();
    api.mini.complete();
    await t.pumpAndSettle();
    api.auto.complete();
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('req_make')));
    await t.pumpAndSettle();
    expect(find.text('Maruti Suzuki'), findsWidgets);
    expect(find.text('Bajaj'), findsNothing);
  });

  testWidgets('the old make list leaves with its class (add vehicle)', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(411, 1600);
    addTearDown(t.view.reset);
    final api = _Catalogue()..auto.complete();
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          addVehicleOptionsProvider.overrideWith(
            (ref) async => const AddVehicleOptions(
              types: ['auto', 'hatchback'],
              minYear: 2011,
              maxYear: 2026,
            ),
          ),
          requirementsApiProvider.overrideWithValue(api),
        ],
        child: _app(const AddVehicleScreen(), 'en'),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Mini'));
    await t.pumpAndSettle();
    // Mini's list is still loading: no auto-rickshaw maker to pick.
    await t.tap(find.byKey(const Key('add_make')));
    await t.pumpAndSettle();
    expect(find.text('Bajaj'), findsNothing);
  });
}
