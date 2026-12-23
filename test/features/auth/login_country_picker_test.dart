/// The sign-in country picker: India (+91) or USA (+1), defaulting to the
/// SIM's country, then the device locale's, then India; and choosing one
/// switches the app's market.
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
import 'package:saaradhigo_driver/domain/models/user_model.dart';
import 'package:saaradhigo_driver/features/auth/domain/auth_repository.dart';
import 'package:saaradhigo_driver/features/auth/presentation/login_mobile_screen.dart';
import 'package:saaradhigo_driver/features/auth/presentation/otp_verification_screen.dart'
    show maskedPhone;
import 'package:shared_preferences/shared_preferences.dart';

class _Repo implements AuthRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  final List<String> otpRequests = [];

  @override
  Future<void> requestOtp(String phoneNumber) async =>
      otpRequests.add(phoneNumber);

  @override
  Future<UserModel?> verifyOtp(String phoneNumber, String otp) async => null;

  @override
  Future<UserModel?> emailLogin({
    required String email,
    required String password,
  }) async => null;

  @override
  Future<String> requestPasswordReset(String email) async => '';

  @override
  Future<void> logout() async {}
}

/// app-config is unreachable: the market must still switch (local fallback).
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

MarketConfigStore _offlineStore() => MarketConfigStore(
  dio: Dio(BaseOptions(validateStatus: (_) => true))
    ..httpClientAdapter = _Offline(),
);

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    SecureStorageService.resetSessionRevocationCacheForTests();
  });

  group('default country', () {
    Future<SignInCountry> detect({String? sim, String? locale}) =>
        detectSignInCountry(
          simIso: () async => sim,
          networkIso: () async => null,
          localeCountry: () => locale,
        );

    test('the SIM country wins', () async {
      expect(await detect(sim: 'us', locale: 'IN'), SignInCountry.usa);
      expect(await detect(sim: 'in', locale: 'US'), SignInCountry.india);
    });

    test('no SIM: the device locale decides', () async {
      expect(await detect(sim: null, locale: 'US'), SignInCountry.usa);
      expect(await detect(sim: '', locale: 'IN'), SignInCountry.india);
    });

    test(
      'no SIM country: the network country decides, before the locale',
      () async {
        expect(
          await detectSignInCountry(
            simIso: () async => '',
            networkIso: () async => 'us',
            localeCountry: () => 'IN',
          ),
          SignInCountry.usa,
        );
      },
    );

    test('anything else, or nothing, is India', () async {
      expect(await detect(sim: 'gb', locale: 'US'), SignInCountry.india);
      expect(await detect(sim: null, locale: 'FR'), SignInCountry.india);
      expect(await detect(sim: null, locale: null), SignInCountry.india);
    });
  });

  group('sign-in screen', () {
    late _Repo repo;
    late MarketConfigStore store;

    setUp(() {
      repo = _Repo();
      store = _offlineStore();
    });

    Future<void> pump(WidgetTester tester, SignInCountry device) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(repo),
            marketConfigStoreProvider.overrideWithValue(store),
            deviceCountryProvider.overrideWith((ref) => device),
          ],
          child: const MaterialApp(home: LoginMobileScreen()),
        ),
      );
      await tester.pumpAndSettle();
    }

    String? prefix(WidgetTester tester) => tester
        .widgetList<Text>(
          find.descendant(
            of: find.byKey(const Key('login_country_prefix')),
            matching: find.byType(Text),
          ),
        )
        .map((w) => w.data)
        .whereType<String>()
        .firstWhere((s) => s.startsWith('+'));

    Future<void> choose(WidgetTester tester, String code) async {
      await tester.tap(find.byKey(const Key('login_country_prefix')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('country_option_$code')));
      await tester.pumpAndSettle();
    }

    testWidgets('a US device starts on USA and sends +1 numbers', (
      tester,
    ) async {
      await pump(tester, SignInCountry.usa);
      expect(store.current.countryCode, 'US');
      expect(prefix(tester), '+1');

      await tester.enterText(find.byType(TextFormField).last, '2125550123');
      await tester.tap(find.text('Continue'));
      await tester.pump();
      expect(repo.otpRequests, ['+12125550123']);
    });

    testWidgets(
      'the start-up India config arriving first does not keep a US phone on +91',
      (tester) async {
        // main() fetches the default (India) config at launch; it can land
        // before this screen looks the SIM up. That is not a choice.
        store.debugSet(MarketConfig.builtIn, from: 'fresh');
        await pump(tester, SignInCountry.usa);
        expect(store.current.countryCode, 'US');
        expect(prefix(tester), '+1');
      },
    );

    testWidgets('a market chosen earlier is kept over the device country', (
      tester,
    ) async {
      store.debugSet(MarketConfig.builtIn, from: 'selected');
      await pump(tester, SignInCountry.usa);
      expect(store.current.countryCode, 'IN');
      expect(prefix(tester), '+91');
    });

    testWidgets('an Indian device starts on India and sends +91 numbers', (
      tester,
    ) async {
      await pump(tester, SignInCountry.india);
      expect(store.current.countryCode, 'IN');
      expect(store.source, 'built-in');

      await tester.enterText(find.byType(TextFormField).last, '9876543210');
      await tester.tap(find.text('Continue'));
      await tester.pump();
      expect(repo.otpRequests, ['+919876543210']);
    });

    testWidgets('picking a country switches the market and the number', (
      tester,
    ) async {
      await pump(tester, SignInCountry.india);

      await choose(tester, 'US');

      expect(store.current.countryCode, 'US');
      expect(store.current.dialPrefix, '+1');
      expect(store.current.distanceUnit, 'mi');
      expect(prefix(tester), '+1');

      await tester.enterText(find.byType(TextFormField).last, '2125550123');
      await tester.tap(find.text('Continue'));
      await tester.pump();
      expect(repo.otpRequests, ['+12125550123']);
      expect(maskedPhone(repo.otpRequests.single), startsWith('+1'));

      // And back: India is exactly as before.
      await choose(tester, 'IN');
      expect(store.current.countryCode, 'IN');
      expect(prefix(tester), '+91');
    });

    testWidgets('a returning driver keeps the market they had', (tester) async {
      store.debugSet(MarketConfig.usFallback, from: 'cached');
      await pump(tester, SignInCountry.india);
      expect(store.current.countryCode, 'US');
    });

    testWidgets('a short US number is rejected', (tester) async {
      await pump(tester, SignInCountry.usa);
      await tester.enterText(find.byType(TextFormField).last, '212555');
      await tester.tap(find.text('Continue'));
      await tester.pump();
      expect(find.text('Please enter a valid 10-digit number'), findsOneWidget);
      expect(repo.otpRequests, isEmpty);
    });
  });
}
