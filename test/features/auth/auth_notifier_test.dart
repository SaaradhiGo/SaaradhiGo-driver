import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:saaradhigo_driver/core/network/auth_session_events.dart';
import 'package:saaradhigo_driver/core/storage/secure_storage_service.dart';
import 'package:saaradhigo_driver/features/auth/domain/auth_repository.dart';
import 'package:saaradhigo_driver/features/auth/presentation/providers/auth_notifier.dart';
import 'package:saaradhigo_driver/features/auth/presentation/providers/auth_state.dart';

import 'package:saaradhigo_driver/domain/models/user_model.dart';

class _FakeAuthRepository implements AuthRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<void> requestOtp(String phoneNumber) async {}

  @override
  Future<UserModel?> verifyOtp(String phoneNumber, String otp) async {
    await SecureStorageService.saveTokens(accessToken: 'a', refreshToken: 'r');
    return null;
  }

  @override
  Future<void> logout() async {}

  @override
  Future<UserModel?> emailLogin({
    required String email,
    required String password,
  }) async {
    await SecureStorageService.saveTokens(accessToken: 'a', refreshToken: 'r');
    return null;
  }

  @override
  Future<String> requestPasswordReset(String email) async => 'sent';
}

/// A keystore that throws on its first [throws] reads, as some Android
/// phones do straight after a cold start.
class _FlakyKeystore extends FlutterSecureStoragePlatform {
  _FlakyKeystore(this.data, {required this.throws});
  final Map<String, String> data;
  int throws;

  @override
  Future<String?> read({
    required String key,
    required Map<String, String> options,
  }) async {
    if (throws > 0) {
      throws--;
      throw PlatformException(code: 'Exception encountered');
    }
    return data[key];
  }

  @override
  Future<bool> containsKey({
    required String key,
    required Map<String, String> options,
  }) async => data.containsKey(key);

  @override
  Future<void> delete({
    required String key,
    required Map<String, String> options,
  }) async => data.remove(key);

  @override
  Future<void> deleteAll({required Map<String, String> options}) async =>
      data.clear();

  @override
  Future<Map<String, String>> readAll({
    required Map<String, String> options,
  }) async => data;

  @override
  Future<void> write({
    required String key,
    required String value,
    required Map<String, String> options,
  }) async => data[key] = value;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProviderContainer container;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(_FakeAuthRepository()),
      ],
    );
    addTearDown(container.dispose);
  });

  test(
    'starts unknown and settles to unauthenticated without tokens',
    () async {
      expect(container.read(authNotifierProvider), isA<AuthUnknown>());
      await pumpEventQueue();
      expect(container.read(authNotifierProvider), isA<AuthUnauthenticated>());
    },
  );

  group('a restart with a flaky keystore', () {
    setUp(() {
      AuthNotifier.launchReadRetryDelay = Duration.zero;
      SecureStorageService.resetSessionRevocationCacheForTests();
    });

    test('one throw at launch: still signed in (round 9)', () async {
      FlutterSecureStoragePlatform.instance = _FlakyKeystore({
        'access_token': 'a',
        'refresh_token': 'r',
      }, throws: 1);
      final c = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(_FakeAuthRepository()),
        ],
      );
      addTearDown(c.dispose);
      c.read(authNotifierProvider);
      await pumpEventQueue();
      expect(c.read(authNotifierProvider), isA<AuthAuthenticated>());
    });

    test('two throws: fails closed, tokens left in place', () async {
      final keystore = _FlakyKeystore({
        'access_token': 'a',
        'refresh_token': 'r',
      }, throws: 2);
      FlutterSecureStoragePlatform.instance = keystore;
      final c = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(_FakeAuthRepository()),
        ],
      );
      addTearDown(c.dispose);
      c.read(authNotifierProvider);
      await pumpEventQueue();
      expect(c.read(authNotifierProvider), isA<AuthUnauthenticated>());
      expect(
        keystore.data['refresh_token'],
        'r',
        reason: 'the next launch can still sign in by itself',
      );
    });
  });

  test('session-expired event ends an active session once', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final notifier = container.read(authNotifierProvider.notifier);

    await notifier.verifyOtp('+919876543210', '1234');
    expect(container.read(authNotifierProvider), isA<AuthAuthenticated>());

    // A stale report (a 401 from before this sign-in) while the new tokens are stored: ignored.
    AuthSessionEvents.emitSessionExpired();
    await pumpEventQueue();
    expect(container.read(authNotifierProvider), isA<AuthAuthenticated>());

    // A real expiry clears the stored tokens before it reports.
    await SecureStorageService.clearTokens();
    AuthSessionEvents.emitSessionExpired();
    await pumpEventQueue();

    final state = container.read(authNotifierProvider);
    expect(state, isA<AuthUnauthenticated>());
    expect((state as AuthUnauthenticated).reason, isNotNull);

    AuthSessionEvents.emitSessionExpired();
    await pumpEventQueue();

    expect(container.read(authNotifierProvider), isA<AuthUnauthenticated>());
  });
}
