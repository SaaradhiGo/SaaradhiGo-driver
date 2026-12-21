// Renders the real driver screens, with fixture data, at several phone sizes
// and font scales and writes PNGs for review. Skipped unless a folder is given:
//
//   ADAPTIVE_PROOF_DIR=<dir> flutter test test/tool/adaptive_proof_test.dart
//
// Output: <dir>/<device>/<screen>-<lang>.png (no real accounts or numbers:
// every value here is fixture data).
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/core/market/device_country.dart';
import 'package:saaradhigo_driver/core/market/market_config.dart';
import 'package:saaradhigo_driver/core/market/market_config_store.dart';
import 'package:saaradhigo_driver/core/market/market_providers.dart';
import 'package:saaradhigo_driver/core/storage/secure_storage_service.dart';
import 'package:saaradhigo_driver/core/theme/app_theme.dart';
import 'package:saaradhigo_driver/features/auth/presentation/login_mobile_screen.dart';
import 'package:saaradhigo_driver/main.dart' show SaaradhiGoDriverApp;
import 'package:saaradhigo_driver/features/auth/presentation/otp_verification_screen.dart';
import 'package:saaradhigo_driver/ui/driver_documents_view.dart';
import 'package:saaradhigo_driver/ui/driver_earnings_view.dart';
import 'package:saaradhigo_driver/ui/driver_f_logic.dart';
import 'package:saaradhigo_driver/ui/incoming_offer_card.dart';
import 'package:saaradhigo_driver/features/earnings/presentation/widgets/earnings_breakdown_card.dart';
import 'package:saaradhigo_driver/ui/driver_trip_views.dart';
import 'package:saaradhigo_driver/ui/sg_l10n.dart';
import 'package:saaradhigo_driver/ui/sg_layout.dart';
import 'package:saaradhigo_driver/ui/sg_text.dart';
import 'package:saaradhigo_driver/ui/sg_tokens.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/driver_ui_fixtures.dart';

final _dir = Platform.environment['ADAPTIVE_PROOF_DIR'];

/// ADAPTIVE_PROOF_ONLY=signin-v2 renders just the sign-in matrix.
final _onlySignIn = Platform.environment['ADAPTIVE_PROOF_ONLY'] == 'signin-v2';

const _devices = <(String, Size, double)>[
  ('360x640', Size(360, 640), 1.0),
  ('393x852', Size(393, 852), 1.0),
  ('412x915', Size(412, 915), 1.0),
  ('600x960-tablet', Size(600, 960), 1.0),
  ('393x852-font1.3x', Size(393, 852), 1.3),
];

final _key = GlobalKey();

Widget _host(
  Widget screen,
  String lang, {
  double keyboard = 0,
  bool us = false,
  bool badge = false,
}) => ProviderScope(
  overrides: <Override>[
    deviceCountryProvider.overrideWith(
      (ref) => us ? SignInCountry.usa : SignInCountry.india,
    ),
    if (us)
      marketConfigStoreProvider.overrideWithValue(
        MarketConfigStore()..debugSet(MarketConfig.usFallback),
      ),
  ],
  child: RepaintBoundary(
    key: _key,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.of(SgPalette.light),
      locale: Locale(lang),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      builder: (context, child) => Stack(
        children: [
          Positioned.fill(
            child: badge
                ? SaaradhiGoDriverApp.withQaBadge(SgLayoutScope(child: child!))
                : SgLayoutScope(child: child!),
          ),
          // Grey block where the keyboard sits, so the proof shows the edge.
          if (keyboard > 0)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: keyboard,
              child: const ColoredBox(color: Color(0xFFBDBDBD)),
            ),
        ],
      ),
      // The sign-in screen has its own Scaffold: an outer one would swallow
      // the keyboard inset.
      home: screen is LoginMobileScreen || screen is OtpVerificationScreen
          ? screen
          : Scaffold(backgroundColor: SgColors.bg000, body: screen),
    ),
  ),
);

Future<void> _shoot(
  WidgetTester t, {
  required String device,
  required Size size,
  required double scale,
  required String name,
  required String lang,
  required Widget screen,
  double keyboard = 0,
  bool signIn = false,
  bool emailTab = false,
  bool us = false,
  String? outDir,
  Future<void> Function(WidgetTester t)? after,
}) async {
  t.view.devicePixelRatio = 2.0;
  t.view.physicalSize = size * 2.0;
  // The gesture-bar padding is covered by the keyboard when it is open.
  final bar = keyboard > 0 ? 0.0 : 48.0;
  t.view.padding = FakeViewPadding(top: 56, bottom: bar); // 28dp, 24dp
  t.view.viewPadding = FakeViewPadding(top: 56, bottom: bar);
  t.view.viewInsets = FakeViewPadding(bottom: keyboard * 2.0);
  t.platformDispatcher.textScaleFactorTestValue = scale;
  SgText.useLanguage(lang);
  await t.pumpWidget(
    _host(
      signIn ? const LoginMobileScreen() : screen,
      lang,
      keyboard: keyboard,
      us: us,
      badge: outDir != null,
    ),
  );
  await t.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 300)),
  );
  await t.pump(const Duration(milliseconds: 400));
  if (emailTab) {
    await t.tap(find.byKey(const Key('login_use_email')));
    await t.pump(const Duration(milliseconds: 400));
  }
  if (after != null) {
    await after(t);
    await t.pump(const Duration(milliseconds: 500));
  }
  await t.pump(const Duration(milliseconds: 900));
  await t.pump(const Duration(milliseconds: 300));
  expect(t.takeException(), isNull, reason: '$device $name $lang');
  await t.runAsync(() async {
    final boundary =
        _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 1.5);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File(
      outDir == null ? '$_dir/$device/$name-$lang.png' : '$outDir/$name.png',
    );
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(bytes!.buffer.asUint8List());
  });
  await t.pumpWidget(const SizedBox());
}

void main() {
  if (_dir == null) {
    test('adaptive proof (set ADAPTIVE_PROOF_DIR to run)', () {}, skip: true);
    return;
  }
  setUpAll(() async {
    await loadSgFonts();
    // flutter test draws icons as boxes unless the icon font is loaded.
    final icons = File(
      '${Platform.environment['FLUTTER_ROOT'] ?? 'C:/src/flutter'}'
      '/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
    );
    if (icons.existsSync()) {
      final l = FontLoader('MaterialIcons')
        ..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())));
      await l.load();
    }
    // Flags: Segoe UI Emoji when the machine has it (Windows).
    final emoji = File('C:/Windows/Fonts/seguiemj.ttf');
    if (emoji.existsSync()) {
      final l = FontLoader('Inter')
        ..addFont(Future.value(ByteData.sublistView(emoji.readAsBytesSync())));
      await l.load();
    }
  });
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    SecureStorageService.resetSessionRevocationCacheForTests();
    SgColors.use(SgPalette.light);
  });

  final screens = <String, (Widget, {bool signIn, bool email, double kb})>{
    'signin-mobile': (const SizedBox(), signIn: true, email: false, kb: 0),
    'signin-email': (const SizedBox(), signIn: true, email: true, kb: 0),
    'home-online': (
      Builder(
        builder: (c) =>
            homeFrame(online: true, statusLabel: sgL10n(c).statusOnline),
      ),
      signIn: false,
      email: false,
      kb: 0,
    ),
    'ride-offer': (
      IncomingOfferCard(
        payload: sampleOfferWithEarning,
        alert: false,
        mapProvider: kPlaceholderMaps,
        onAccept: () {},
        onDecline: () {},
        onExpired: () {},
      ),
      signIn: false,
      email: false,
      kb: 0,
    ),
    'trip': (
      Builder(
        builder: (c) => inTripFrame(
          leftLine: distanceTimeLine(8.4, 20)!,
          payment: paymentLabel('cash', sgL10n(c)),
        ),
      ),
      signIn: false,
      email: false,
      kb: 0,
    ),
    'earnings': (
      Builder(
        builder: (context) => ListView(
          padding: EdgeInsets.symmetric(
            horizontal: SgLayout.sideInset(context, 16),
            vertical: 16,
          ),
          children: [
            EarningsPeriodTabs(selected: 0, onSelect: (_) {}),
            const SizedBox(height: 16),
            EarningsNoirPanel(
              periodLabel: sgL10n(context).earnPeriodToday,
              trips: 3,
              amount: '₹364',
              isNet: true,
              commission: '₹64',
              commissionRate: '15%',
            ),
            const SizedBox(height: 16),
            EarningsWeekChart(
              days: parseDailyEarnings(sampleDailyBody)!,
              money: (v) => '₹${v.round()}',
            ),
            const SizedBox(height: 16),
            const EarningsBreakdownCard(
              grossFares: '428.00',
              commission: '64.00',
              commissionRate: '15%',
              netEarnings: '364.00',
              tips: '₹20',
            ),
            const SizedBox(height: 16),
            WithdrawPanel(
              balance: '₹1,240',
              canWithdraw: true,
              payoutMissing: true,
              onWithdraw: () {},
              onAddPayout: () {},
            ),
          ],
        ),
      ),
      signIn: false,
      email: false,
      kb: 0,
    ),
    'documents': (
      DriverDocumentsView(
        overview: parseDocsOverview(sampleDocsBody)!,
        payoutMissing: true,
        onOpenCamera: (_) {},
        onAddPayout: () {},
        onCallSupport: () {},
      ),
      signIn: false,
      email: false,
      kb: 0,
    ),
  };

  for (final d in _onlySignIn ? <(String, Size, double)>[] : _devices) {
    for (final lang in ['en', 'te']) {
      for (final e in screens.entries) {
        testWidgets('${d.$1} ${e.key} $lang', (t) async {
          addTearDown(t.view.reset);
          addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
          await _shoot(
            t,
            device: d.$1,
            size: d.$2,
            scale: d.$3,
            name: e.key,
            lang: lang,
            screen: e.value.$1,
            signIn: e.value.signIn,
            emailTab: e.value.email,
          );
        });
      }
    }
  }

  for (final lang in _onlySignIn ? <String>[] : ['en', 'te']) {
    for (final kbSize in const [Size(393, 852), Size(360, 640)]) {
      testWidgets(
        '${kbSize.width.toInt()}x${kbSize.height.toInt()} signin keyboard open $lang',
        (t) async {
          addTearDown(t.view.reset);
          addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
          await _shoot(
            t,
            device: '${kbSize.width.toInt()}x${kbSize.height.toInt()}',
            size: kbSize,
            scale: 1.0,
            name: 'signin-keyboard',
            lang: lang,
            screen: const SizedBox(),
            signIn: true,
            keyboard: 310,
          );
        },
      );
      testWidgets(
        '${kbSize.width.toInt()}x${kbSize.height.toInt()} otp keyboard open $lang',
        (t) async {
          addTearDown(t.view.reset);
          addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
          await _shoot(
            t,
            device: '${kbSize.width.toInt()}x${kbSize.height.toInt()}',
            size: kbSize,
            scale: 1.0,
            name: 'otp-keyboard',
            lang: lang,
            // Fixture number; the code boxes stay empty.
            screen: const OtpVerificationScreen(phoneNumber: '+910000000000'),
            keyboard: 310,
          );
        },
      );
    }
  }

  // Sign-in v2: 360x640 and 393x852, keyboard closed and open, +91 and +1.
  // India shows en and te, the United States en and es. Plus the language
  // sheet per market and the sign-up mode. Flat files in <dir>/signin-v2/.
  const combos = <(String, bool)>[
    ('en', false),
    ('te', false),
    ('en', true),
    ('es', true),
  ];
  for (final size in const [Size(360, 640), Size(393, 852)]) {
    for (final (lang, us) in combos) {
      for (final kb in [false, true]) {
        for (final variant in ['', '-signup', '-language-sheet']) {
          if (kb && variant == '-language-sheet') continue;
          final name =
              '${size.width.toInt()}x${size.height.toInt()}-$lang-'
              'keyboard-${kb ? 'open' : 'closed'}-${us ? 'plus1' : 'plus91'}'
              '$variant';
          testWidgets('signin-v2 $name', (t) async {
            addTearDown(t.view.reset);
            addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
            await _shoot(
              t,
              device: 'signin-v2',
              size: size,
              scale: 1.0,
              name: name,
              lang: lang,
              screen: const SizedBox(),
              signIn: true,
              keyboard: kb ? 310 : 0,
              us: us,
              outDir: '$_dir/signin-v2',
              after: variant.isEmpty
                  ? null
                  : (t) async {
                      if (variant == '-signup') {
                        final link = find.byKey(
                          const Key('login_sign_up_link'),
                        );
                        await t.ensureVisible(link);
                        await t.tap(link);
                      } else {
                        await t.tap(
                          find.byKey(const Key('login_language_button')),
                        );
                      }
                      await t.pump(const Duration(milliseconds: 600));
                    },
            );
          });
        }
      }
    }
  }
}
