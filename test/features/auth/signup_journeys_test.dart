/// The sign-up and language journeys (owner, 20 Dec 2026):
///
/// J1 a new driver signs up: the sign-in screen offers it, it opens the same
///    number flow, the request names role=driver, and a driver the server
///    reports as not yet approved lands on the onboarding checklist, not Home.
/// J2 languages follow the market: India te/hi/en, the United States en/es;
///    switching the country re-applies the rule.
/// J3 a returning, approved driver goes to Home as before.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:saaradhigo_driver/core/market/device_country.dart';
import 'package:saaradhigo_driver/core/market/market_config.dart';
import 'package:saaradhigo_driver/core/market/market_config_store.dart';
import 'package:saaradhigo_driver/core/market/market_providers.dart';
import 'package:saaradhigo_driver/core/errors/failures.dart';
import 'package:saaradhigo_driver/core/network/dio_client.dart';
import 'package:saaradhigo_driver/core/storage/secure_storage_service.dart';
import 'package:saaradhigo_driver/core/theme/locale_controller.dart';
import 'package:saaradhigo_driver/domain/models/driver_profile_model.dart';
import 'package:saaradhigo_driver/domain/models/user_model.dart';
import 'package:saaradhigo_driver/features/auth/domain/auth_repository.dart';
import 'package:saaradhigo_driver/features/auth/presentation/login_mobile_screen.dart';
import 'package:saaradhigo_driver/features/auth/presentation/otp_verification_screen.dart';
import 'package:saaradhigo_driver/features/auth/presentation/providers/auth_notifier.dart';
import 'package:saaradhigo_driver/features/auth/presentation/providers/auth_state.dart';
import 'package:saaradhigo_driver/features/profile/delete/delete_account.dart';
import 'package:saaradhigo_driver/features/profile/presentation/providers/profile_notifier.dart';
import 'package:saaradhigo_driver/features/profile/presentation/providers/profile_providers.dart';
import 'package:saaradhigo_driver/features/requirements/requirements_api.dart';
import 'package:saaradhigo_driver/l10n/app_localizations.dart';
import 'package:saaradhigo_driver/routing/app_router.dart';
import 'package:saaradhigo_driver/ui/sg_layout.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

/// Records the body of every request and answers success.
class _Recorder implements HttpClientAdapter {
  final bodies = <String, Object?>{};

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    bodies[options.path] = options.data;
    return ResponseBody.fromString(
      jsonEncode({'status': 'success', 'message': 'ok', 'data': {}}),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// Answers each path from a table and records the bodies in order.
class _Scripted implements HttpClientAdapter {
  _Scripted(this.answers);
  final Map<String, Object> answers;
  final calls = <(String, Map)>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls.add((options.path, Map.of(options.data as Map)));
    final a = answers[options.path]!;
    final (code, body) = a is List
        ? (a.length > 1 ? a.removeAt(0) : a.first)
              as (int, Map<String, Object?>)
        : a as (int, Map<String, Object?>);
    return ResponseBody.fromString(
      jsonEncode(body),
      code,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

const _session = {
  'status': 'success',
  'data': {
    'token': 'access',
    'refresh_token': 'refresh',
    'user': {'id': 9},
  },
};

class _FakeRepo implements AuthRepository {
  final requested = <String>[];
  final calls = <String>[];
  bool unknownNumber = false;
  bool finishFails = false;
  Failure? finishError;
  int? proofExpiresIn;

  @override
  Future<UserModel?> signUpWithCode(String phoneNumber, String otp) async {
    calls.add('signUpWithCode $phoneNumber $otp');
    return null;
  }

  @override
  Future<UserModel?> finishSignUp(String phoneNumber, String proof) async {
    calls.add('finishSignUp $phoneNumber $proof');
    if (finishError != null) throw finishError!;
    if (finishFails) throw const ValidationFailure('try again');
    return null;
  }

  @override
  Future<void> requestOtp(String phoneNumber) async =>
      requested.add(phoneNumber);

  @override
  Future<UserModel?> verifyOtp(String phoneNumber, String otp) async {
    calls.add('verifyOtp $phoneNumber $otp');
    if (unknownNumber) {
      throw AccountNotFoundFailure(
        'none',
        phoneProof: 'proof-1',
        expiresIn: proofExpiresIn,
      );
    }
    return null;
  }

  final saved = <String>[];
  Failure? saveError;

  @override
  Future<void> saveSignupDetails({
    required String fullName,
    required String email,
  }) async {
    saved.add('$fullName <$email>');
    if (saveError != null) throw saveError!;
  }

  @override
  Future<void> logout() async {}

  @override
  Future<UserModel?> emailLogin({
    required String email,
    required String password,
  }) async => null;

  @override
  Future<String> requestPasswordReset(String email) async => 'sent';
}

class _SignedIn extends AuthNotifier {
  @override
  AuthState build() => const AuthAuthenticated();
}

class _Profile extends ProfileNotifier {
  _Profile(this.model, {this.failed = false});
  final DriverProfileModel model;
  final bool failed;
  @override
  ProfileState build() =>
      failed ? const ProfileState.error('offline') : ProfileState.loaded(model);
}

class _SignedInCreated extends AuthNotifier {
  @override
  AuthState build() => const AuthAuthenticated(
    created: true,
    user: UserModel(id: 9, fullName: 'Asha Rao', email: 'asha@example.com'),
  );
}

/// Signed in, account made, but the name and email were never saved.
class _SignedInOwing extends AuthNotifier {
  @override
  AuthState build() =>
      const AuthAuthenticated(created: true, user: UserModel(id: 9));
}

/// A returning signed-in driver (killed the app after the code) whose
/// account still has no name or email.
class _SignedInReturningOwing extends AuthNotifier {
  @override
  AuthState build() => const AuthAuthenticated(user: UserModel(id: 9));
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

  Future<(ProviderContainer, _FakeRepo)> pumpLogin(
    WidgetTester tester, {
    SignInCountry country = SignInCountry.india,
    String lang = 'en',
  }) async {
    tester.view.devicePixelRatio = 2.0;
    tester.view.physicalSize = const Size(393, 852) * 2.0;
    addTearDown(tester.view.reset);
    if (country == SignInCountry.usa) store.debugSet(MarketConfig.usFallback);
    final repo = _FakeRepo();
    final container = ProviderContainer(
      overrides: [
        marketConfigStoreProvider.overrideWithValue(store),
        deviceCountryProvider.overrideWith((ref) => country),
        authRepositoryProvider.overrideWithValue(repo),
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
          builder: (context, child) => SgLayoutScope(child: child!),
          home: const LoginMobileScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (container, repo);
  }

  Future<GoRouter> pumpRouter(
    WidgetTester tester,
    DriverProfileModel profile, {
    bool created = false,
    bool profileFails = false,
    AuthNotifier Function()? auth,
  }) async {
    final container = ProviderContainer(
      overrides: [
        marketConfigStoreProvider.overrideWithValue(store),
        authNotifierProvider.overrideWith(
          auth ?? (created ? _SignedInCreated.new : _SignedIn.new),
        ),
        driverProfileNotifierProvider.overrideWith(
          () => _Profile(profile, failed: profileFails),
        ),
        requirementsProvider.overrideWith(
          (ref) => Completer<Requirements>().future,
        ),
      ],
    );
    addTearDown(container.dispose);
    final router = container.read(appRouterProvider);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          routerConfig: router,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    return router;
  }

  final signUpLink = find.byKey(const Key('login_sign_up_link'));
  final signInLink = find.byKey(const Key('login_sign_in_link'));

  group('J1 a new driver signs up', () {
    testWidgets('sign-in offers "Want to drive? Sign up"', (tester) async {
      await pumpLogin(tester);
      expect(find.text('Enter your mobile number'), findsOneWidget);
      expect(find.text('Want to drive? Sign up'), findsOneWidget);
      expect(find.text('Use email instead'), findsOneWidget);
    });

    testWidgets('it opens the same number flow under "Sign up to drive"', (
      tester,
    ) async {
      final (_, repo) = await pumpLogin(tester);
      await tester.ensureVisible(signUpLink);
      await tester.tap(signUpLink);
      await tester.pumpAndSettle();
      expect(find.text('Sign up to drive'), findsOneWidget);
      expect(find.byKey(const Key('login_phone_field')), findsOneWidget);
      expect(find.byKey(const Key('login_country_prefix')), findsOneWidget);
      // Email is for signing in only.
      expect(find.text('Use email instead'), findsNothing);
      expect(find.text('Already a driver? Sign in'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('login_phone_field')),
        '9876543210',
      );
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(repo.requested, ['+919876543210']);

      // And back to sign-in.
      await tester.ensureVisible(signInLink);
      await tester.tap(signInLink);
      await tester.pumpAndSettle();
      expect(find.text('Enter your mobile number'), findsOneWidget);
      expect(find.text('Use email instead'), findsOneWidget);
    });

    testWidgets('sign-up is offered in Spanish at +1', (tester) async {
      await pumpLogin(tester, country: SignInCountry.usa, lang: 'es');
      expect(find.text('¿Quieres conducir? Regístrate'), findsOneWidget);
      await tester.ensureVisible(signUpLink);
      await tester.tap(signUpLink);
      await tester.pumpAndSettle();
      expect(find.text('Regístrate para conducir'), findsOneWidget);
    });

    test('the code request names role=driver, so the server creates a '
        'driver on the first verified code', () async {
      final recorder = _Recorder();
      final client = DioClient();
      client.dio.httpClientAdapter = recorder;
      await AuthRepository(client).requestOtp('+919876543210');
      final body = recorder.bodies.values.single as Map;
      expect(body['role'], 'driver');
      expect(body['phone_number'], '+919876543210');
    });

    testWidgets('a new, not-yet-approved driver lands on onboarding, not '
        'Home', (tester) async {
      final router = await pumpRouter(
        tester,
        const DriverProfileModel(id: 7, approved: false),
      );
      final path = router.routerDelegate.currentConfiguration.uri.path;
      expect(path, '/onboarding/ready');
      expect(find.text('Get ready to drive'), findsOneWidget);
    });

    testWidgets('a driver still in setup may open Delete account', (
      tester,
    ) async {
      final router = await pumpRouter(
        tester,
        const DriverProfileModel(id: 7, approved: false),
      );
      unawaited(router.push('/profile/delete'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Delete account'), findsWidgets);
      expect(find.byType(DeleteAccountScreen), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(minutes: 2));
    });

    testWidgets('a new account with no name or email lands on the sign-up '
        'details before onboarding', (tester) async {
      final router = await pumpRouter(
        tester,
        const DriverProfileModel(id: 7, approved: false),
        auth: _SignedInOwing.new,
      );
      expect(
        router.routerDelegate.currentConfiguration.uri.path,
        '/signup-details',
      );
      expect(find.byKey(const Key('signup_email')), findsOneWidget);
    });

    testWidgets('launch rule: a signed-in, unapproved driver with no name or '
        'email lands on the details again; an approved one goes Home', (
      tester,
    ) async {
      final router = await pumpRouter(
        tester,
        const DriverProfileModel(id: 7, approved: false),
        auth: _SignedInReturningOwing.new,
      );
      expect(
        router.routerDelegate.currentConfiguration.uri.path,
        '/signup-details',
      );
    });

    testWidgets('an approved driver is never held on the details', (
      tester,
    ) async {
      final router = await pumpRouter(
        tester,
        const DriverProfileModel(id: 7, approved: true),
        auth: _SignedInReturningOwing.new,
      );
      expect(router.routerDelegate.currentConfiguration.uri.path, '/');
      await tester.pump(const Duration(seconds: 15));
      await tester.pump(const Duration(seconds: 15));
    });
  });

  group('J1 sign up path and unknown number, against the server contract', () {
    AuthRepository repoWith(_Scripted a) {
      final client = DioClient();
      client.dio.httpClientAdapter = a;
      return AuthRepository(client);
    }

    test('sign up: code, verify for a proof, then login with '
        'intent=sign_up and no second code', () async {
      final a = _Scripted({
        '/auth/otp/verify/': (
          200,
          {
            'status': 'success',
            'data': {'phone_proof': 'proof-9', 'expires_in': 600},
          },
        ),
        '/auth/login/': (200, _session),
      });
      await repoWith(a).signUpWithCode('+919876543210', '123456');
      expect(a.calls.map((c) => c.$1), ['/auth/otp/verify/', '/auth/login/']);
      expect(a.calls[0].$2, {'phone_number': '+919876543210', 'otp': '123456'});
      expect(a.calls[1].$2, {
        'phone_number': '+919876543210',
        'phone_proof': 'proof-9',
        'role': 'driver',
        'intent': 'sign_up',
      });
    });

    test('sign in sends intent=sign_in with the code', () async {
      final a = _Scripted({'/auth/login/': (200, _session)});
      await repoWith(a).verifyOtp('+919876543210', '123456');
      expect(a.calls.single.$2, {
        'phone_number': '+919876543210',
        'otp': '123456',
        'role': 'driver',
        'intent': 'sign_in',
      });
    });

    test('an unknown number: 404 AUTH_ACCOUNT_NOT_FOUND carries the proof '
        'and stores no session', () async {
      final a = _Scripted({
        '/auth/login/': (
          404,
          {
            'status': 'error',
            'error': {'code': 'AUTH_ACCOUNT_NOT_FOUND', 'message': 'none'},
            'data': {'phone_proof': 'proof-2', 'expires_in': 600},
          },
        ),
      });
      await expectLater(
        repoWith(a).verifyOtp('+919876543210', '123456'),
        throwsA(
          isA<AccountNotFoundFailure>().having(
            (f) => f.phoneProof,
            'phoneProof',
            'proof-2',
          ),
        ),
      );
      expect(await SecureStorageService.getAccessToken(), isNull);
    });

    Future<void> pumpOtp(
      WidgetTester tester,
      _FakeRepo repo, {
      bool signUp = false,
    }) async {
      final container = ProviderContainer(
        overrides: [authRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);
      container.listen(authNotifierProvider, (_, _) {});
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            builder: (context, child) => SgLayoutScope(child: child!),
            home: OtpVerificationScreen(
              phoneNumber: '+919876543210',
              signUp: signUp,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), '123456');
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
    }

    testWidgets('unknown number under Sign in: asks, then finishes sign-up '
        'with the proof', (tester) async {
      final repo = _FakeRepo()..unknownNumber = true;
      await pumpOtp(tester, repo);
      expect(
        find.text('No driver account for this number yet. Sign up to drive'),
        findsOneWidget,
      );
      expect(repo.calls, ['verifyOtp +919876543210 123456']);
      await tester.tap(find.byKey(const Key('no_driver_account_sign_up')));
      await tester.pumpAndSettle();
      expect(repo.calls.last, 'finishSignUp +919876543210 proof-1');
    });

    testWidgets('declining creates nothing', (tester) async {
      final repo = _FakeRepo()..unknownNumber = true;
      await pumpOtp(tester, repo);
      await tester.tap(find.byKey(const Key('no_driver_account_cancel')));
      await tester.pumpAndSettle();
      expect(repo.calls, ['verifyOtp +919876543210 123456']);
    });

    testWidgets('the Sign up path verifies the code through sign-up', (
      tester,
    ) async {
      final repo = _FakeRepo();
      await pumpOtp(tester, repo, signUp: true);
      expect(repo.calls, ['signUpWithCode +919876543210 123456']);
    });
  });

  group('backend #431: created, role mismatch, held proof', () {
    AuthRepository repoWith(_Scripted a) {
      final client = DioClient();
      client.dio.httpClientAdapter = a;
      return AuthRepository(client);
    }

    const rider409 = {
      'status': 'error',
      'error': {'code': 'AUTH_ROLE_MISMATCH', 'message': 'rider number'},
    };

    test('data.created reaches the signed-in state', () async {
      final a = _Scripted({
        '/auth/login/': (
          200,
          {
            'status': 'success',
            'data': {
              'token': 'access',
              'refresh_token': 'refresh',
              'user': {'id': 9},
              'created': true,
            },
          },
        ),
      });
      final c = ProviderContainer(
        overrides: [authRepositoryProvider.overrideWithValue(repoWith(a))],
      );
      addTearDown(c.dispose);
      c.listen(authNotifierProvider, (_, _) {});
      await c
          .read(authNotifierProvider.notifier)
          .verifyOtp('+919876543210', '1');
      final st = c.read(authNotifierProvider);
      expect(st, isA<AuthAuthenticated>());
      expect((st as AuthAuthenticated).created, isTrue);
    });

    test('a rider number: 409 AUTH_ROLE_MISMATCH shows the message, '
        'stores no session', () async {
      final a = _Scripted({'/auth/login/': (409, rider409)});
      await expectLater(
        repoWith(a).verifyOtp('+919876543210', '123456'),
        throwsA(isA<RoleMismatchFailure>()),
      );
      final c = ProviderContainer(
        overrides: [authRepositoryProvider.overrideWithValue(repoWith(a))],
      );
      addTearDown(c.dispose);
      c.listen(authNotifierProvider, (_, _) {});
      await c
          .read(authNotifierProvider.notifier)
          .verifyOtp('+919876543210', '1');
      final st = c.read(authNotifierProvider);
      expect(st, isA<AuthError>());
      expect(
        (st as AuthError).message,
        'This number is registered for a rider account. Use another number '
        'to drive.',
      );
      expect(await SecureStorageService.getAccessToken(), isNull);
      // And back to sign-in after the message.
      await Future<void>.delayed(const Duration(milliseconds: 3200));
      expect(c.read(authNotifierProvider), isA<AuthUnauthenticated>());
    });

    test('the message exists in every language', () {
      for (final code in ['en', 'te', 'hi', 'es']) {
        expect(
          lookupAppLocalizations(Locale(code)).loginRoleMismatch,
          isNotEmpty,
        );
      }
      expect(
        lookupAppLocalizations(const Locale('es')).loginRoleMismatch,
        contains('pasajero'),
      );
    });

    test('a failed sign-up confirm keeps the proof for another try', () async {
      final repo = _FakeRepo()..unknownNumber = true;
      repo.finishFails = true;
      final c = ProviderContainer(
        overrides: [authRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(c.dispose);
      c.listen(authNotifierProvider, (_, _) {});
      final n = c.read(authNotifierProvider.notifier);
      await n.verifyOtp('+919876543210', '1');
      expect(c.read(authNotifierProvider), isA<AuthAccountNotFound>());
      await n.confirmSignUp();
      expect(c.read(authNotifierProvider), isA<AuthError>());
      await Future<void>.delayed(const Duration(milliseconds: 3200));
      final back = c.read(authNotifierProvider);
      expect(back, isA<AuthAccountNotFound>());
      expect((back as AuthAccountNotFound).phoneProof, 'proof-1');
    });

    testWidgets('a driver the login just created starts at onboarding even '
        'if the profile has not loaded', (tester) async {
      final router = await pumpRouter(
        tester,
        const DriverProfileModel(id: 7),
        created: true,
        profileFails: true,
        auth: _SignedInCreated.new,
      );
      expect(
        router.routerDelegate.currentConfiguration.uri.path,
        '/onboarding/ready',
      );
    });
  });

  group('review fixes: dead proof, spent code', () {
    AuthRepository repoWith(_Scripted a) {
      final client = DioClient();
      client.dio.httpClientAdapter = a;
      return AuthRepository(client);
    }

    const verified = (
      200,
      {
        'status': 'success',
        'data': {'phone_proof': 'proof-9', 'expires_in': 600},
      },
    );
    const serverDown = (500, {'status': 'error'});
    const proofGone = (
      409,
      {
        'status': 'error',
        'error': {'code': 'AUTH_PHONE_PROOF_EXPIRED', 'message': 'expired'},
      },
    );

    Future<ProviderContainer> held(_FakeRepo repo) async {
      final c = ProviderContainer(
        overrides: [authRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(c.dispose);
      c.listen(authNotifierProvider, (_, _) {});
      await c
          .read(authNotifierProvider.notifier)
          .verifyOtp('+919876543210', '1');
      expect(c.read(authNotifierProvider), isA<AuthAccountNotFound>());
      return c;
    }

    test('an expired/used/invalid proof goes back to the number step with a '
        'fresh-code message, no dead dialog', () async {
      final repo = _FakeRepo()..unknownNumber = true;
      final c = await held(repo);
      repo.finishError = const PhoneProofFailure('expired');
      await c.read(authNotifierProvider.notifier).confirmSignUp();
      final st = c.read(authNotifierProvider);
      expect(st, isA<AuthError>());
      expect(
        (st as AuthError).message,
        "Your verification expired. We'll send a new code.",
      );
      await Future<void>.delayed(const Duration(milliseconds: 3200));
      expect(c.read(authNotifierProvider), isA<AuthUnauthenticated>());
    });

    test('a proof older than its expires_in is not even tried', () async {
      final repo = _FakeRepo()
        ..unknownNumber = true
        ..proofExpiresIn = 0;
      final c = await held(repo);
      await c.read(authNotifierProvider.notifier).confirmSignUp();
      expect(repo.calls.where((x) => x.startsWith('finishSignUp')), isEmpty);
      expect(
        (c.read(authNotifierProvider) as AuthError).message,
        "Your verification expired. We'll send a new code.",
      );
    });

    test('server code AUTH_PHONE_PROOF_* is read as a dead proof', () async {
      final a = _Scripted({
        '/auth/otp/verify/': verified,
        '/auth/login/': proofGone,
      });
      await expectLater(
        repoWith(a).signUpWithCode('+919876543210', '123456'),
        throwsA(isA<CodeSpentFailure>()),
      );
    });

    test(
      'sign-up: a failed account step retries once with the same proof',
      () async {
        final a = _Scripted({
          '/auth/otp/verify/': verified,
          '/auth/login/': [serverDown, (200, _session)],
        });
        await repoWith(a).signUpWithCode('+919876543210', '123456');
        final logins = a.calls.where((c) => c.$1 == '/auth/login/').toList();
        expect(logins.length, 2);
        expect(logins[1].$2['phone_proof'], 'proof-9');
        expect(a.calls.where((c) => c.$1 == '/auth/otp/verify/').length, 1);
      },
    );

    test('sign-up: still failing after the retry sends the driver back for '
        'a new code, never to a spent code screen', () async {
      final a = _Scripted({
        '/auth/otp/verify/': verified,
        '/auth/login/': [serverDown],
      });
      final c = ProviderContainer(
        overrides: [authRepositoryProvider.overrideWithValue(repoWith(a))],
      );
      addTearDown(c.dispose);
      c.listen(authNotifierProvider, (_, _) {});
      await c
          .read(authNotifierProvider.notifier)
          .verifyOtp('+919876543210', '123456', signUp: true);
      final st = c.read(authNotifierProvider);
      expect(st, isA<AuthError>());
      expect((st as AuthError).message, contains('send a new code'));
      await Future<void>.delayed(const Duration(milliseconds: 3200));
      expect(c.read(authNotifierProvider), isA<AuthUnauthenticated>());
    });
  });

  group('J3 a returning driver goes Home as before', () {
    testWidgets('an approved driver is sent to /', (tester) async {
      final router = await pumpRouter(
        tester,
        const DriverProfileModel(id: 7, approved: true),
      );
      expect(router.routerDelegate.currentConfiguration.uri.path, '/');
      // Let Home's own load timeouts run out before the test ends.
      await tester.pump(const Duration(seconds: 15));
      await tester.pump(const Duration(seconds: 15));
    });
  });

  group('J2 languages follow the market', () {
    test('India offers Telugu, Hindi, English; the US English, Spanish', () {
      expect(languagesForCountry('IN'), ['te', 'hi', 'en']);
      expect(languagesForCountry('US'), ['en', 'es']);
      expect(languagesForCountry(null), ['te', 'hi', 'en']);
    });

    test('the default is the system language if the market offers it', () {
      String r(String c, String s, [String? saved]) =>
          resolveLanguage(country: c, system: s, saved: saved);
      expect(r('IN', 'te'), 'te');
      expect(r('IN', 'hi'), 'hi');
      expect(r('IN', 'es'), 'en');
      expect(r('US', 'es'), 'es');
      expect(r('US', 'te'), 'en');
      expect(r('US', 'hi'), 'en');
      expect(r('US', 'fr'), 'en');
    });

    test('a saved choice wins only if the market offers it', () {
      String r(String c, String s, String saved) =>
          resolveLanguage(country: c, system: s, saved: saved);
      expect(r('IN', 'en', 'te'), 'te');
      expect(r('US', 'en', 'es'), 'es');
      expect(r('US', 'te', 'te'), 'en');
      expect(r('IN', 'es', 'es'), 'en');
    });

    test('in Telugu, switching to the US goes to English, and back', () async {
      SharedPreferences.setMockInitialValues({LocaleController.prefsKey: 'te'});
      await LocaleController.restore(systemLanguage: 'te');
      final c = ProviderContainer(
        overrides: [marketConfigStoreProvider.overrideWithValue(store)],
      );
      addTearDown(c.dispose);
      c.listen(localeControllerProvider, (_, _) {});
      expect(c.read(localeControllerProvider), const Locale('te'));

      await store.selectCountry('US');
      expect(c.read(localeControllerProvider), const Locale('en'));

      await store.selectCountry('IN');
      expect(c.read(localeControllerProvider), const Locale('te'));
    });

    test('Spanish can be chosen in the US, and is dropped in India', () async {
      SharedPreferences.setMockInitialValues({});
      await LocaleController.restore(systemLanguage: 'en');
      final c = ProviderContainer(
        overrides: [marketConfigStoreProvider.overrideWithValue(store)],
      );
      addTearDown(c.dispose);
      c.listen(localeControllerProvider, (_, _) {});
      await store.selectCountry('US');
      await c
          .read(localeControllerProvider.notifier)
          .setLocale(const Locale('es'));
      expect(c.read(localeControllerProvider), const Locale('es'));
      // A language the market does not offer is refused.
      await c
          .read(localeControllerProvider.notifier)
          .setLocale(const Locale('te'));
      expect(c.read(localeControllerProvider), const Locale('es'));
      await store.selectCountry('IN');
      expect(c.read(localeControllerProvider), const Locale('en'));
    });

    testWidgets('the globe sheet lists te/hi/en at +91', (tester) async {
      await pumpLogin(tester);
      await tester.tap(find.byKey(const Key('login_language_button')));
      await tester.pumpAndSettle();
      expect(find.text('తెలుగు'), findsOneWidget);
      expect(find.text('हिन्दी'), findsOneWidget);
      expect(find.text('English'), findsOneWidget);
      expect(find.text('Español'), findsNothing);
    });

    testWidgets('the globe sheet lists only English and Spanish at +1', (
      tester,
    ) async {
      await pumpLogin(tester, country: SignInCountry.usa);
      await tester.tap(find.byKey(const Key('login_language_button')));
      await tester.pumpAndSettle();
      expect(find.text('English'), findsOneWidget);
      expect(find.text('Español'), findsOneWidget);
      expect(find.text('తెలుగు'), findsNothing);
      expect(find.text('हिन्दी'), findsNothing);
    });

    testWidgets('switching country in the prefix sheet re-applies the rule', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({LocaleController.prefsKey: 'te'});
      await LocaleController.restore(systemLanguage: 'te');
      final (c, _) = await pumpLogin(tester);
      c.listen(localeControllerProvider, (_, _) {});
      expect(c.read(localeControllerProvider), const Locale('te'));
      await tester.tap(find.byKey(const Key('login_country_prefix')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('country_option_US')));
      await tester.pumpAndSettle();
      expect(c.read(localeControllerProvider), const Locale('en'));
    });

    test('the Spanish file is complete and marked for native review', () {
      // Every English string has a Spanish one with the same placeholders.
      final en = lookupAppLocalizations(const Locale('en'));
      final es = lookupAppLocalizations(const Locale('es'));
      expect(es.localeName, 'es');
      expect(es.loginContinue, 'Continuar');
      expect(es.loginEnterMobileHeading, 'Ingresa tu número de móvil');
      expect(es.languageSpanish, 'Español');
      expect(es.homeTodayTrips(1), isNot(en.homeTodayTrips(1)));
      expect(es.homeTodayTrips(3), contains('3'));
      // Wire values stay literal.
      expect(es.txDelete, en.txDelete);
    });

    test('app_es.arb has every key app_en.arb has, with the same '
        'placeholders', () {
      Map<String, dynamic> load(String f) =>
          jsonDecode(File('lib/l10n/$f').readAsStringSync())
              as Map<String, dynamic>;
      final en = load('app_en.arb');
      final es = load('app_es.arb');
      final ph = RegExp(r'\{(\w+)[,}]');
      for (final k in en.keys.where((k) => !k.startsWith('@'))) {
        expect(es.containsKey(k), isTrue, reason: 'missing $k');
        expect(
          ph.allMatches('${es[k]}').map((m) => m[1]).toSet(),
          ph.allMatches('${en[k]}').map((m) => m[1]).toSet(),
          reason: 'placeholders of $k',
        );
      }
      final review = File(
        'lib/l10n/needs_native_review.txt',
      ).readAsStringSync();
      expect(review, contains('app_es.arb'));
      expect(review, contains('  es: '));
    });
  });
}
