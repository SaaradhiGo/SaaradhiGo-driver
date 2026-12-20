// Adaptive layout: the size class and layout tokens follow width AND height,
// are recomputed on every window change, and sign-in fits a short phone at
// 1.3x system font.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/core/market/device_country.dart';
import 'package:saaradhigo_driver/core/market/market_config.dart';
import 'package:saaradhigo_driver/core/market/market_providers.dart';
import 'package:saaradhigo_driver/core/storage/secure_storage_service.dart';
import 'package:saaradhigo_driver/core/theme/app_theme.dart';
import 'package:saaradhigo_driver/features/auth/presentation/login_mobile_screen.dart';
import 'package:saaradhigo_driver/l10n/app_localizations.dart';
import 'package:saaradhigo_driver/core/maps/sg_map.dart';
import 'package:saaradhigo_driver/ui/driver_documents_view.dart';
import 'package:saaradhigo_driver/ui/driver_f_logic.dart';
import 'package:saaradhigo_driver/ui/incoming_offer_card.dart';
import 'package:saaradhigo_driver/shared/widgets/buttons.dart';
import 'package:saaradhigo_driver/ui/sg_layout.dart';
import 'package:saaradhigo_driver/ui/sg_text.dart';
import 'package:saaradhigo_driver/ui/sg_tokens.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/driver_ui_fixtures.dart';

SgLayout _of(double w, double h, {EdgeInsets insets = EdgeInsets.zero}) =>
    SgLayout.from(Size(w, h), insets);

Widget _app(
  Widget home, {
  List<Override> overrides = const [],
  Locale? locale,
}) => ProviderScope(
  overrides: [
    deviceCountryProvider.overrideWith((ref) => SignInCountry.india),
    ...overrides,
  ],
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.of(SgPalette.light),
    locale: locale,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    builder: (context, child) => SgLayoutScope(child: child!),
    home: home,
  ),
);

void _surface(WidgetTester t, Size logical, {double textScale = 1.0}) {
  t.view.devicePixelRatio = 3.0;
  t.view.physicalSize = logical * 3.0;
  t.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
}

void main() {
  setUpAll(loadSgFonts);
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    SecureStorageService.resetSessionRevocationCacheForTests();
  });
  tearDown(() {
    SgColors.use(SgPalette.dark);
    SgLayout.apply(const Size(390, 844), EdgeInsets.zero);
  });

  group('SgLayout.from', () {
    // 360x640 with a 24 status bar and 48 nav bar: 568 usable.
    const bars = EdgeInsets.only(top: 24, bottom: 48);

    test('size class by shortest side, short by usable height', () {
      expect(_of(360, 640, insets: bars).sizeClass, SgSizeClass.regular);
      expect(_of(360, 640, insets: bars).short, isTrue);
      expect(_of(393, 852, insets: bars).short, isFalse);
      expect(_of(393, 852).sizeClass, SgSizeClass.regular);
      expect(_of(412, 915).sizeClass, SgSizeClass.large);
      expect(_of(320, 568).sizeClass, SgSizeClass.compact);
      expect(_of(600, 960).sizeClass, SgSizeClass.tablet);
      expect(_of(600, 960).short, isFalse);
    });

    test('usable height, not the raw height, decides short', () {
      expect(_of(393, 760).short, isFalse);
      expect(_of(393, 760, insets: bars).short, isTrue); // 688 usable
      expect(_of(393, 772, insets: bars).short, isFalse); // 700 usable
    });

    test('landscape phone is short and keeps the portrait text class', () {
      final l = _of(852, 393);
      expect(l.short, isTrue);
      expect(l.sizeClass, SgSizeClass.regular);
    });

    test('short tightens spacing and hero; tablet loosens and caps width', () {
      final tall = _of(393, 852);
      final short = _of(393, 640);
      final tablet = _of(600, 960);
      expect(short.section, lessThan(tall.section));
      expect(short.block, lessThan(tall.block));
      expect(short.hero, lessThan(tall.hero));
      expect(short.primaryAction, lessThan(tall.primaryAction));
      expect(tablet.section, greaterThan(tall.section));
      expect(tablet.gutter, greaterThan(tall.gutter));
      expect(tablet.maxContentWidth, 560);
      expect(tall.maxContentWidth, double.infinity);
      expect(short.touch, greaterThanOrEqualTo(48));
    });

    test('the mid-large phone step enlarges text a little', () {
      SgText.useShortestSide(393);
      final regular = SgText.body.fontSize!;
      SgText.useShortestSide(412);
      expect(SgText.body.fontSize!, greaterThan(regular));
      expect(SgText.body.fontSize!, lessThan(18));
    });
  });

  testWidgets('the layout updates when the window size changes', (t) async {
    _surface(t, const Size(393, 852));
    await t.pumpWidget(_app(const LoginMobileScreen()));
    await t.pump(const Duration(milliseconds: 300));
    expect(SgLayout.current.sizeClass, SgSizeClass.regular);
    expect(SgLayout.current.short, isFalse);
    final tallHero = SgLayout.current.hero;

    t.view.physicalSize = const Size(393, 600) * 3.0; // split screen
    await t.pump(const Duration(milliseconds: 300));
    expect(SgLayout.current.short, isTrue);
    expect(SgLayout.current.hero, lessThan(tallHero));

    t.view.physicalSize = const Size(600, 960) * 3.0; // unfolded
    await t.pump(const Duration(milliseconds: 300));
    expect(SgLayout.current.sizeClass, SgSizeClass.tablet);
    expect(SgText.sizeClass, SgSizeClass.tablet);
    // The content column is capped on a tablet.
    // The screen spans the window; its form is a centred column.
    expect(t.getSize(find.byType(LoginMobileScreen)).width, 600);
    expect(t.getSize(find.byType(TextFormField)).width, lessThanOrEqualTo(560));
  });

  testWidgets('a resize inside one class does not rebuild the tree', (t) async {
    _surface(t, const Size(393, 852));
    var builds = 0;
    await t.pumpWidget(
      MaterialApp(
        builder: (context, child) => SgLayoutScope(child: child!),
        home: Builder(
          builder: (_) {
            builds++;
            return const SizedBox();
          },
        ),
      ),
    );
    await t.pump();
    final before = builds;
    t.view.physicalSize = const Size(400, 860) * 3.0; // same class, still tall
    await t.pump();
    t.view.physicalSize = const Size(405, 800) * 3.0;
    await t.pump();
    expect(builds, before);
    t.view.physicalSize = const Size(405, 600) * 3.0; // now short
    await t.pump();
    await t.pump(); // the post-frame rebuild
    expect(builds, greaterThan(before));
  });

  group(
    'tablet 600x960: backgrounds stay full-bleed, content is a centred column',
    () {
      const w = 600.0;

      testWidgets(
        'home: map and top bar span the width, sheet is <= 560 and centred',
        (t) async {
          SgColors.use(SgPalette.light);
          _surface(t, const Size(w, 960));
          await t.pumpWidget(_app(Scaffold(body: homeFrame(online: true))));
          await t.pump(const Duration(milliseconds: 300));
          expect(t.getSize(find.byType(SgMap)).width, w);
          final sheet = t.getRect(find.byKey(const Key('home_sheet')));
          expect(sheet.width, lessThanOrEqualTo(560));
          expect(sheet.center.dx, closeTo(w / 2, 1));
        },
      );

      testWidgets('offer: map spans the width, sheet is <= 560 and centred', (
        t,
      ) async {
        SgColors.use(SgPalette.light);
        _surface(t, const Size(w, 960));
        await t.pumpWidget(
          _app(
            IncomingOfferCard(
              payload: sampleOfferWithEarning,
              alert: false,
              mapProvider: kPlaceholderMaps,
              onAccept: () {},
              onDecline: () {},
              onExpired: () {},
            ),
          ),
        );
        await t.pump(const Duration(milliseconds: 300));
        expect(t.getSize(find.byType(SgMap).first).width, w);
        final sheet = t.getRect(find.byKey(const Key('offer_tablet_card')));
        expect(sheet.width, lessThanOrEqualTo(560));
        expect(sheet.center.dx, closeTo(w / 2, 1));
        await t.pumpWidget(const SizedBox());
      });

      testWidgets('documents: list content is a centred column', (t) async {
        SgColors.use(SgPalette.light);
        _surface(t, const Size(w, 960));
        await t.pumpWidget(
          _app(
            Scaffold(
              body: DriverDocumentsView(
                overview: parseDocsOverview(sampleDocsBody)!,
                payoutMissing: true,
                onOpenCamera: (_) {},
                onAddPayout: () {},
                onCallSupport: () {},
              ),
            ),
          ),
        );
        await t.pump(const Duration(milliseconds: 300));
        final head = t.getRect(find.byKey(const Key('docs_progress')));
        expect(head.left, greaterThanOrEqualTo((w - 560) / 2 - 1));
        expect(head.left, lessThan(w / 2));
      });
    },
  );

  for (final size in const [Size(360, 640), Size(393, 852)]) {
    testWidgets(
      'keyboard open at ${size.width.toInt()}x${size.height.toInt()}: the '
      'phone field and Continue are both visible',
      (t) async {
        SgColors.use(SgPalette.light);
        _surface(t, size);
        t.view.viewInsets = const FakeViewPadding(bottom: 300 * 3.0);
        await t.pumpWidget(_app(const LoginMobileScreen()));
        await t.pump(const Duration(milliseconds: 400));
        await t.pump(const Duration(milliseconds: 400));
        final visibleBottom = size.height - 300;
        final field = t.getRect(find.byType(TextFormField));
        final button = t.getRect(find.byType(PrimaryButton));
        expect(field.top, greaterThanOrEqualTo(0));
        expect(field.bottom, lessThanOrEqualTo(visibleBottom));
        expect(button.bottom, lessThanOrEqualTo(visibleBottom));
        expect(button.top, greaterThan(field.bottom - 1));
        expect(t.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'the keyboard growing in steps (100 to 300) still ends with Continue '
    'visible, and so does the email switch while it is open',
    (t) async {
      SgColors.use(SgPalette.light);
      const size = Size(360, 640);
      _surface(t, size);
      await t.pumpWidget(_app(const LoginMobileScreen()));
      await t.pump(const Duration(milliseconds: 300));
      for (final inset in [100.0, 150.0, 200.0, 250.0, 300.0]) {
        t.view.viewInsets = FakeViewPadding(bottom: inset * 3.0);
        await t.pump(const Duration(milliseconds: 16));
      }
      await t.pump(const Duration(milliseconds: 400));
      final visibleBottom = size.height - 300;
      expect(
        t.getRect(find.byType(PrimaryButton)).bottom,
        lessThanOrEqualTo(visibleBottom),
      );
      // Email tab while the keyboard stays open.
      await t.ensureVisible(find.byKey(const Key('login_use_email')));
      await t.tap(find.byKey(const Key('login_use_email')));
      await t.pump(const Duration(milliseconds: 500));
      await t.pump(const Duration(milliseconds: 400));
      expect(
        t.getRect(find.byType(PrimaryButton).last).bottom,
        lessThanOrEqualTo(visibleBottom),
      );
      expect(t.takeException(), isNull);
    },
  );

  group('SMS consent line', () {
    final consent = find.byKey(const Key('login_sms_consent'));

    testWidgets('is hidden for India (+91)', (t) async {
      _surface(t, const Size(393, 852));
      await t.pumpWidget(_app(const LoginMobileScreen()));
      await t.pump(const Duration(milliseconds: 300));
      expect(consent, findsNothing);
    });

    for (final lang in ['en', 'te', 'hi']) {
      testWidgets('is shown for the US (+1) in $lang', (t) async {
        _surface(t, const Size(393, 852));
        await t.pumpWidget(
          _app(
            const LoginMobileScreen(),
            locale: Locale(lang),
            overrides: [
              marketConfigProvider.overrideWithValue(MarketConfig.usFallback),
            ],
          ),
        );
        await t.pump(const Duration(milliseconds: 300));
        expect(consent, findsOneWidget);
        final ctx = t.element(consent);
        expect(
          (t.widget(consent) as Text).data,
          AppLocalizations.of(ctx).loginDataRates,
        );
        if (lang != 'en') {
          expect(
            AppLocalizations.of(ctx).loginDataRates,
            isNot(lookupAppLocalizations(const Locale('en')).loginDataRates),
          );
        }
      });
    }
  });

  for (final lang in ['en', 'te']) {
    for (final email in [false, true]) {
      testWidgets(
        'sign-in ${email ? 'email' : 'mobile'} ($lang) at 360x640 and 1.3x '
        'font: no overflow',
        (t) async {
          SgColors.use(SgPalette.light);
          SgText.useLanguage(lang);
          addTearDown(() => SgText.useLanguage('en'));
          _surface(t, const Size(360, 640), textScale: 1.3);
          await t.pumpWidget(
            _app(const LoginMobileScreen(), locale: Locale(lang)),
          );
          await t.pump(const Duration(milliseconds: 300));
          if (email) {
            await t.ensureVisible(find.byKey(const Key('login_use_email')));
            await t.tap(find.byKey(const Key('login_use_email')));
            await t.pump(const Duration(milliseconds: 400));
          }
          expect(t.takeException(), isNull);
        },
      );
    }
  }
}
