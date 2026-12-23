/// The one-field sign-in: consent line only at +1, the country and language
/// sheets, keyboard-open visibility, large text, and the QA badge staying off
/// every control.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/core/market/device_country.dart';
import 'package:saaradhigo_driver/core/market/market_config.dart';
import 'package:saaradhigo_driver/core/market/market_config_store.dart';
import 'package:saaradhigo_driver/core/market/market_providers.dart';
import 'package:saaradhigo_driver/core/storage/secure_storage_service.dart';
import 'package:saaradhigo_driver/core/theme/locale_controller.dart';
import 'package:saaradhigo_driver/features/auth/presentation/login_mobile_screen.dart';
import 'package:saaradhigo_driver/l10n/app_localizations.dart';
import 'package:saaradhigo_driver/main.dart' show SaaradhiGoDriverApp;
import 'package:saaradhigo_driver/ui/sg_brand.dart';
import 'package:saaradhigo_driver/ui/sg_layout.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// app-config is unreachable: the market still switches (local fallback).
class _Offline implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(jsonEncode({}), 503);

  @override
  void close({bool force = false}) {}
}

void main() {
  late MarketConfigStore store;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    SecureStorageService.resetSessionRevocationCacheForTests();
    store = MarketConfigStore(
      dio: Dio(BaseOptions(validateStatus: (_) => true))
        ..httpClientAdapter = _Offline(),
    );
  });

  Future<ProviderContainer> pump(
    WidgetTester tester, {
    Size size = const Size(393, 852),
    double scale = 1.0,
    double keyboard = 0,
    String lang = 'en',
    SignInCountry country = SignInCountry.india,
    bool badge = false,
  }) async {
    tester.view.devicePixelRatio = 2.0;
    tester.view.physicalSize = size * 2.0;
    tester.view.padding = const FakeViewPadding(top: 56, bottom: 48);
    tester.view.viewPadding = const FakeViewPadding(top: 56, bottom: 48);
    tester.view.viewInsets = FakeViewPadding(bottom: keyboard * 2.0);
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    if (country == SignInCountry.usa) store.debugSet(MarketConfig.usFallback);
    final container = ProviderContainer(
      overrides: [
        marketConfigStoreProvider.overrideWithValue(store),
        deviceCountryProvider.overrideWith((ref) => country),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: Locale(lang),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          builder: (context, child) {
            final scoped = SgLayoutScope(child: child!);
            return badge ? SaaradhiGoDriverApp.withQaBadge(scoped) : scoped;
          },
          home: const LoginMobileScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  Finder phoneField() => find.byKey(const Key('login_phone_field'));

  group('consent line', () {
    testWidgets('is hidden at +91', (tester) async {
      await pump(tester);
      expect(find.byKey(const Key('login_sms_consent')), findsNothing);
    });

    testWidgets('shows at +1 and nowhere else', (tester) async {
      await pump(tester, country: SignInCountry.usa);
      expect(find.text('Msg & data rates may apply.'), findsOneWidget);
    });

    testWidgets('is translated in Telugu and Hindi', (tester) async {
      await pump(tester, country: SignInCountry.usa, lang: 'te');
      expect(
        find.text('సందేశం మరియు డేటా ఛార్జీలు వర్తించవచ్చు.'),
        findsOneWidget,
      );
      await pump(tester, country: SignInCountry.usa, lang: 'hi');
      expect(
        find.text('संदेश और डेटा शुल्क लागू हो सकते हैं।'),
        findsOneWidget,
      );
    });
  });

  testWidgets('the screen has the heading, one field, Continue, no tabs', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('Enter your mobile number'), findsOneWidget);
    expect(find.byType(TextFormField), findsOneWidget);
    expect(find.text('Continue'), findsOneWidget);
    expect(find.text('Use email instead'), findsOneWidget);
    expect(find.byType(Tab), findsNothing);
    expect(find.byType(DropdownButtonFormField<SignInCountry>), findsNothing);
    expect(find.byType(SgBrandLockup), findsOneWidget);
    expect(find.byKey(const Key('login_driver_pill')), findsOneWidget);
    expect(find.byKey(const Key('login_terms_line')), findsOneWidget);
    expect(
      find.textContaining('By continuing you agree to the'),
      findsOneWidget,
    );
  });

  testWidgets('the prefix sheet switches India and United States', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.byKey(const Key('login_country_prefix')));
    await tester.pumpAndSettle();
    expect(find.textContaining('United States'), findsOneWidget);
    expect(find.textContaining('India'), findsOneWidget);

    await tester.tap(find.byKey(const Key('country_option_US')));
    await tester.pumpAndSettle();
    expect(store.current.countryCode, 'US');
    expect(find.text('+1'), findsOneWidget);
    expect(find.text('Msg & data rates may apply.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('login_country_prefix')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('country_option_IN')));
    await tester.pumpAndSettle();
    expect(store.current.countryCode, 'IN');
    expect(find.byKey(const Key('login_sms_consent')), findsNothing);
  });

  testWidgets('the globe sheet switches the language', (tester) async {
    final container = await pump(tester);
    await tester.tap(find.byKey(const Key('login_language_button')));
    await tester.pumpAndSettle();
    expect(find.text('తెలుగు'), findsOneWidget);
    expect(find.text('हिन्दी'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);

    await tester.tap(find.byKey(const Key('language_option_te')));
    await tester.pumpAndSettle();
    expect(container.read(localeControllerProvider), const Locale('te'));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(LocaleController.prefsKey), 'te');

    await container
        .read(localeControllerProvider.notifier)
        .setLocale(const Locale('en'));
  });

  group('keyboard open shows the field and Continue, nothing clipped', () {
    for (final size in const [Size(360, 640), Size(393, 852)]) {
      for (final scale in const [1.0, 1.3]) {
        for (final lang in const ['en', 'te']) {
          testWidgets('${size.width.toInt()}x${size.height.toInt()} '
              '$scale $lang', (tester) async {
            await pump(
              tester,
              size: size,
              scale: scale,
              keyboard: 310,
              lang: lang,
            );
            await tester.pumpAndSettle();
            final top = 28.0; // status bar
            final bottom = size.height - 310;
            for (final f in [
              phoneField(),
              find.text(lang == 'en' ? 'Continue' : 'కొనసాగించండి'),
            ]) {
              final r = tester.getRect(f);
              expect(r.top, greaterThanOrEqualTo(top), reason: '$f');
              expect(r.bottom, lessThanOrEqualTo(bottom), reason: '$f');
              expect(r.left, greaterThanOrEqualTo(0));
              expect(r.right, lessThanOrEqualTo(size.width));
            }
            // At 1.3x the form is taller than the room above the keyboard and
            // scrolls, as on the rider's screen; at 1.0 the top row stays.
            if (scale == 1.0) {
              expect(
                tester.getRect(find.byType(SgBrandLockup)).top,
                greaterThanOrEqualTo(top),
                reason: 'the top row stays with the keyboard open',
              );
            }
            expect(
              find.byKey(const Key('login_language_button')),
              findsOneWidget,
            );
            expect(tester.takeException(), isNull);
          });
        }
      }
    }
  });

  group('large text', () {
    for (final size in const [Size(360, 640), Size(393, 852)]) {
      testWidgets('1.3x at ${size.width.toInt()}x${size.height.toInt()}: no '
          'overflow, and Continue stays visible with the keyboard open', (
        tester,
      ) async {
        await pump(tester, size: size, scale: 1.3, lang: 'te');
        expect(tester.takeException(), isNull);
        await pump(tester, size: size, scale: 1.3, country: SignInCountry.usa);
        expect(tester.takeException(), isNull);
        await pump(tester, size: size, scale: 1.3, keyboard: 310);
        await tester.pumpAndSettle();
        final r = tester.getRect(find.text('Continue'));
        expect(r.bottom, lessThanOrEqualTo(size.height - 310));
        expect(r.top, greaterThanOrEqualTo(28));
        final f = tester.getRect(phoneField());
        expect(f.bottom, lessThanOrEqualTo(size.height - 310));
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('sheets leave the keyboard alone', () {
    testWidgets('picking a country does not focus the field', (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(const Key('login_country_prefix')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('country_option_US')));
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isFalse);
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText))
            .focusNode
            .hasFocus,
        isFalse,
      );
    });

    testWidgets('picking a language does not focus the field', (tester) async {
      final c = await pump(tester);
      await tester.tap(find.byKey(const Key('login_language_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('language_option_hi')));
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isFalse);
      await c
          .read(localeControllerProvider.notifier)
          .setLocale(const Locale('en'));
    });
  });

  group('the QA tag', () {
    for (final size in const [Size(360, 640), Size(412, 915)]) {
      for (final keyboard in const [0.0, 310.0]) {
        testWidgets('is bottom-left, clear of everything at '
            '${size.width.toInt()}x${size.height.toInt()} kb=$keyboard', (
          tester,
        ) async {
          await pump(tester, size: size, keyboard: keyboard, badge: true);
          final badge = tester.getRect(find.byKey(const Key('qa_badge')));
          // Bottom-left, never at the top where app-bar actions are.
          expect(badge.left, 0);
          expect(badge.bottom, size.height);
          expect(badge.height, lessThanOrEqualTo(16));
          final others = <Finder>[
            find.byKey(const Key('login_language_button')),
            find.byType(SgBrandLockup),
            find.byKey(const Key('login_driver_pill')),
            find.byKey(const Key('login_heading')),
            phoneField(),
            find.text('Continue'),
            find.text('Use email instead'),
            if (keyboard == 0) find.byKey(const Key('login_terms_line')),
          ];
          for (final f in others) {
            expect(
              badge.overlaps(tester.getRect(f)),
              isFalse,
              reason: '$f overlaps the QA tag',
            );
          }
        });
      }
    }
  });

  group('the QA tag and app-bar actions', () {
    for (final width in const [320.0, 360.0]) {
      testWidgets('never covers a top-right action at ${width.toInt()}dp, and '
          'reserves its strip when there is no system bar', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 640);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) =>
                SaaradhiGoDriverApp.withQaBadge(child!),
            home: Scaffold(
              appBar: AppBar(
                title: const Text('Profile'),
                actions: [
                  IconButton(
                    key: const Key('profile_signout_action'),
                    icon: const Icon(Icons.logout_rounded),
                    onPressed: () {},
                  ),
                ],
              ),
              body: const SafeArea(child: Text('body', key: Key('body'))),
              bottomNavigationBar: const SafeArea(
                child: SizedBox(key: Key('bottom_bar'), height: 40),
              ),
            ),
          ),
        );
        final badge = tester.getRect(find.byKey(const Key('qa_badge')));
        final action = tester.getRect(
          find.byKey(const Key('profile_signout_action')),
        );
        expect(badge.overlaps(action), isFalse);
        // No system bar here, so the 16dp strip pushes safe-area content up.
        final bar = tester.getRect(find.byKey(const Key('bottom_bar')));
        expect(bar.bottom, lessThanOrEqualTo(640 - 16));
        expect(badge.overlaps(bar), isFalse);
      });
    }
  });
}
