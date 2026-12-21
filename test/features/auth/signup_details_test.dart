/// The sign-up details screen (owner, 20 Dec 2026): first name, last name and
/// email, all required, between the code and onboarding.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/core/errors/failures.dart';
import 'package:saaradhigo_driver/core/network/dio_client.dart';
import 'package:saaradhigo_driver/domain/models/user_model.dart';
import 'package:saaradhigo_driver/features/auth/domain/auth_repository.dart';
import 'package:saaradhigo_driver/features/auth/presentation/providers/auth_notifier.dart';
import 'package:saaradhigo_driver/features/auth/presentation/providers/auth_state.dart';
import 'package:saaradhigo_driver/features/auth/presentation/signup_details_screen.dart';
import 'package:saaradhigo_driver/l10n/app_localizations.dart';
import 'package:saaradhigo_driver/ui/sg_layout.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Records `METHOD path body` in order and answers from a queue per path.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.answers);
  final Map<String, List<(int, Map<String, Object?>)>> answers;
  final calls = <String>[];
  final bodies = <Map>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls.add('${options.method} ${options.path}');
    bodies.add(Map.of(options.data as Map));
    final queue = answers[options.path]!;
    final (code, body) = queue.length > 1 ? queue.removeAt(0) : queue.first;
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

const _ok = (200, {'status': 'success', 'data': {}});
const _notSent = (
  503,
  {
    'status': 'error',
    'error': {
      'code': 'EMAIL_NOT_SENT',
      'message': 'We could not send the email right now. Try again later.',
      'details': {'field': 'email', 'issue': 'Mail could not be sent'},
    },
  },
);

const _inUse = (
  409,
  {
    'status': 'error',
    'error': {
      'code': 'AUTH_EMAIL_IN_USE',
      'message': 'That email belongs to another account.',
      'field': 'email',
    },
  },
);

/// Answers each save from a queue: null succeeds, a Failure is thrown.
class _FakeRepo implements AuthRepository {
  _FakeRepo(this.answers);
  final List<Failure?> answers;
  final saved = <String>[];

  @override
  Future<void> saveSignupDetails({
    required String fullName,
    required String email,
  }) async {
    saved.add('$fullName <$email>');
    final a = answers.length > 1 ? answers.removeAt(0) : answers.first;
    if (a != null) throw a;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Owing extends AuthNotifier {
  @override
  AuthState build() =>
      const AuthAuthenticated(created: true, user: UserModel(id: 9));
}

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  Future<(ProviderContainer, _FakeRepo)> pump(
    WidgetTester tester,
    List<Failure?> answers, {
    String lang = 'en',
  }) async {
    tester.view.devicePixelRatio = 2.0;
    tester.view.physicalSize = const Size(393, 900) * 2.0;
    addTearDown(tester.view.reset);
    final repo = _FakeRepo(answers);
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(repo),
        authNotifierProvider.overrideWith(_Owing.new),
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
          home: const SignupDetailsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (container, repo);
  }

  Future<void> fill(
    WidgetTester tester, {
    String first = 'Asha',
    String last = 'Rao',
    String email = 'asha@example.com',
  }) async {
    await tester.enterText(find.byKey(const Key('signup_first_name')), first);
    await tester.enterText(find.byKey(const Key('signup_last_name')), last);
    await tester.enterText(find.byKey(const Key('signup_email')), email);
  }

  Future<void> submit(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(const Key('signup_continue')));
    await tester.tap(find.byKey(const Key('signup_continue')));
    await tester.pumpAndSettle();
  }

  testWidgets('every field is required; an empty email shows its error and '
      'nothing is saved', (tester) async {
    final (_, repo) = await pump(tester, [null]);
    await submit(tester);
    expect(find.text('Enter your first name'), findsOneWidget);
    expect(find.text('Enter your last name'), findsOneWidget);
    expect(find.text('Enter your email'), findsOneWidget);
    expect(repo.saved, isEmpty);

    await fill(tester, email: '');
    await submit(tester);
    expect(find.text('Enter your email'), findsOneWidget);
    expect(find.text('Enter your first name'), findsNothing);
    expect(repo.saved, isEmpty);
  });

  testWidgets('an invalid email is refused before any call', (tester) async {
    final (_, repo) = await pump(tester, [null]);
    await fill(tester, email: 'asha@example');
    await submit(tester);
    expect(find.text('Enter a valid email address'), findsOneWidget);
    expect(repo.saved, isEmpty);
  });

  testWidgets('happy path: the details are saved and the account now carries '
      'both name and email', (tester) async {
    final (c, repo) = await pump(tester, [null]);
    await fill(tester);
    await submit(tester);
    expect(repo.saved, ['Asha Rao <asha@example.com>']);
    final user = (c.read(authNotifierProvider) as AuthAuthenticated).user!;
    expect(user.fullName, 'Asha Rao');
    expect(user.email, 'asha@example.com');
    expect(owesSignupDetails(user.fullName, user.email), isFalse);
  });

  testWidgets('409 email in use shows on the email field; changing it and '
      'retrying works', (tester) async {
    final (c, repo) = await pump(tester, [
      const EmailInUseFailure('That email belongs to another account.'),
      null,
    ]);
    await fill(tester);
    await submit(tester);
    expect(find.text('That email belongs to another account.'), findsOneWidget);
    expect(
      (c.read(authNotifierProvider) as AuthAuthenticated).user!.email,
      isNull,
    );

    await tester.enterText(
      find.byKey(const Key('signup_email')),
      'asha.rao@example.com',
    );
    await tester.pump();
    expect(find.text('That email belongs to another account.'), findsNothing);
    await submit(tester);
    expect(repo.saved.last, 'Asha Rao <asha.rao@example.com>');
    expect(
      (c.read(authNotifierProvider) as AuthAuthenticated).user!.email,
      'asha.rao@example.com',
    );
  });

  testWidgets('the screen is translated', (tester) async {
    await pump(tester, [null], lang: 'es');
    expect(find.text('Tus datos'), findsOneWidget);
    expect(find.text('Nombre'), findsOneWidget);
  });

  test('owesSignupDetails: blank, phone-like or email-less accounts owe', () {
    expect(owesSignupDetails(null, null), isTrue);
    expect(owesSignupDetails('+919876543210', 'a@b.co'), isTrue);
    expect(owesSignupDetails('Asha Rao', ''), isTrue);
    expect(owesSignupDetails('Asha Rao', 'a@b.co'), isFalse);
  });

  group('the repository calls', () {
    AuthRepository repoWith(_Adapter a) {
      final client = DioClient()..dio.httpClientAdapter = a;
      return AuthRepository(client);
    }

    test('name first (PATCH /auth/update/), then the email verification '
        'request', () async {
      final a = _Adapter({
        '/auth/update/': [_ok],
        '/auth/email/verify/request/': [_ok],
      });
      await repoWith(
        a,
      ).saveSignupDetails(fullName: 'Asha Rao', email: 'asha@example.com');
      expect(a.calls, [
        'PATCH /auth/update/',
        'POST /auth/email/verify/request/',
      ]);
      expect(a.bodies[0], {'full_name': 'Asha Rao'});
      expect(a.bodies[1], {'email': 'asha@example.com'});
    });

    test('503 EMAIL_NOT_SENT still completes: the email is linked, only '
        'the mail failed (seen on QA, 20 Dec)', () async {
      final a = _Adapter({
        '/auth/update/': [_ok],
        '/auth/email/verify/request/': [_notSent],
      });
      await repoWith(
        a,
      ).saveSignupDetails(fullName: 'Asha Rao', email: 'asha@example.com');
      expect(a.calls, [
        'PATCH /auth/update/',
        'POST /auth/email/verify/request/',
      ]);
    });

    test('409 AUTH_EMAIL_IN_USE becomes EmailInUseFailure', () async {
      final a = _Adapter({
        '/auth/update/': [_ok],
        '/auth/email/verify/request/': [_inUse],
      });
      await expectLater(
        repoWith(
          a,
        ).saveSignupDetails(fullName: 'Asha Rao', email: 'asha@example.com'),
        throwsA(isA<EmailInUseFailure>()),
      );
    });
  });
}
