import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dio/dio.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/storage/secure_storage_service.dart';
import '../../../../core/errors/failures.dart';
import '../../../../core/utils/app_logger.dart';
import '../../../../core/notifications/push_providers.dart';
import '../../../../domain/models/user_model.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final dioClient = ref.watch(dioClientProvider);
  final registrar = ref.watch(pushRegistrarProvider);
  return AuthRepository(
    dioClient,
    deviceTokenReader: registrar.deviceTokenForLogin,
    onSessionEnded: registrar.clearLocalToken,
  );
});

/// Whether the last successful /auth/login/ created the account
/// (`data.created`). Read once by the notifier right after a login.
class LoginOutcome {
  LoginOutcome._();
  static bool created = false;
}

class AuthRepository {
  final DioClient _dioClient;

  /// The FCM token for this device, or null when push is unavailable.
  ///
  /// Injected rather than reached for, because `firebase_messaging` throws
  /// `MissingPluginException` under `flutter test` -- so a repository that
  /// called it directly could not be tested at all.
  final Future<String?> Function()? _deviceTokenReader;

  /// Runs when the session ends, to drop this install's push token.
  final Future<void> Function()? _onSessionEnded;

  AuthRepository(
    this._dioClient, {
    Future<String?> Function()? deviceTokenReader,
    Future<void> Function()? onSessionEnded,
  }) : _deviceTokenReader = deviceTokenReader,
       _onSessionEnded = onSessionEnded;

  /// The login body, with `device_token` present only when there is a real
  /// one to send.
  ///
  /// This used to hard-code `'device_token': 'dummy_device_token'`, which the
  /// backend stored verbatim. Every driver row then held a token that could
  /// never receive anything, while dispatch's filter -- `if
  /// getattr(r.user_id, 'fcm_token', None)` -- counted them as push-capable
  /// and queued a message for each. Omitting the key is strictly better: the
  /// login view only writes `fcm_token` when one is supplied, so a login
  /// without push leaves a previously good token alone.
  Future<Map<String, dynamic>> _withDeviceToken(
    Map<String, dynamic> body,
  ) async {
    final reader = _deviceTokenReader;
    if (reader == null) return body;
    try {
      final token = await reader();
      if (token != null && token.isNotEmpty) {
        return {...body, 'device_token': token};
      }
    } catch (e) {
      // Push registration must never be able to fail a login.
      AppLogger.w('Could not read a device token for login: $e');
    }
    return body;
  }

  /// Sign-up details: saves the name (`PATCH /auth/update/`), then links the
  /// email and sends the verification link
  /// (`POST /auth/email/verify/request/`). Throws [EmailInUseFailure] or a
  /// [ValidationFailure] whose message belongs on the email field.
  Future<void> saveSignupDetails({
    required String fullName,
    required String email,
  }) async {
    await _dioClient.request(
      () => _dioClient.dio.patch(
        ApiEndpoints.updateProfile,
        data: {'full_name': fullName},
      ),
    );
    await _dioClient.request(() async {
      try {
        return await _dioClient.dio.post(
          ApiEndpoints.emailVerifyRequest,
          data: {'email': email},
        );
      } on DioException catch (e) {
        // 503 EMAIL_NOT_SENT: the address IS linked, only the mail failed.
        // Sign-up goes on; the driver can resend the link later.
        if (isEmailNotSent(e.response?.statusCode, e.response?.data)) {
          return e.response!;
        }
        rethrow;
      }
    });
  }

  /// The verification mail could not be sent, though the email was saved.
  static bool isEmailNotSent(int? status, dynamic body) {
    if (status != 503 || body is! Map) return false;
    final error = body['error'];
    return error is Map && error['code'] == 'EMAIL_NOT_SENT';
  }

  Future<void> requestOtp(String phoneNumber) async {
    try {
      final responseData = await _dioClient.request(
        () => _dioClient.dio.post(
          ApiEndpoints.requestOtp,
          data: {'phone_number': phoneNumber, 'role': 'driver'},
        ),
      );

      if (responseData['status'] != 'success') {
        throw Exception(responseData['message'] ?? 'Failed to request OTP');
      }
    } on Failure {
      rethrow;
    } catch (e) {
      if (e is Exception) rethrow;
      throw Exception(e.toString());
    }
  }

  /// Sign in with a code. Sends intent=sign_in, so an unknown number creates
  /// nothing: the server answers 404 AUTH_ACCOUNT_NOT_FOUND with a
  /// phone_proof, surfaced here as [AccountNotFoundFailure].
  Future<UserModel?> verifyOtp(String phoneNumber, String otp) => _login({
    'phone_number': phoneNumber,
    'otp': otp,
    'role': 'driver',
    'intent': 'sign_in',
  });

  /// Sign up: the code is verified first (the server hands back a
  /// phone_proof), then the account is created, or signed in if it exists.
  Future<UserModel?> signUpWithCode(String phoneNumber, String otp) async {
    try {
      final verified = await _dioClient.request(
        () => _dioClient.dio.post(
          ApiEndpoints.verifyOtp,
          data: {'phone_number': phoneNumber, 'otp': otp},
        ),
      );
      final data = verified is Map ? verified['data'] : null;
      final proof = data is Map ? data['phone_proof'] : null;
      if (proof is! String || proof.isEmpty) {
        throw Exception(_messageFrom(verified) ?? 'Failed to verify the code');
      }
      try {
        return await finishSignUp(phoneNumber, proof);
      } on RoleMismatchFailure {
        rethrow;
      } on PhoneProofFailure catch (e) {
        throw CodeSpentFailure(e.message);
      } on Failure {
        // One retry with the same proof (a dropped connection, say).
        try {
          return await finishSignUp(phoneNumber, proof);
        } on RoleMismatchFailure {
          rethrow;
        } on Failure catch (e) {
          // The code is spent: never leave the driver on the code screen.
          throw CodeSpentFailure(e.message);
        }
      }
    } on Failure {
      rethrow;
    } catch (e) {
      if (e is Exception) rethrow;
      throw Exception(e.toString());
    }
  }

  /// Creates the driver account (or signs in) with a phone_proof, no code.
  Future<UserModel?> finishSignUp(String phoneNumber, String phoneProof) =>
      _login({
        'phone_number': phoneNumber,
        'phone_proof': phoneProof,
        'role': 'driver',
        'intent': 'sign_up',
      });

  Future<UserModel?> _login(Map<String, dynamic> body) async {
    try {
      final responseData = await _dioClient.request(
        () async => _dioClient.dio.post(
          ApiEndpoints.login,
          data: await _withDeviceToken(body),
        ),
      );

      if (responseData['status'] == 'success') {
        return await _persistSession(responseData);
      } else {
        throw Exception(responseData['message'] ?? 'Failed to verify OTP');
      }
    } on Failure {
      rethrow;
    } catch (e) {
      if (e is Exception) rethrow;
      throw Exception(e.toString());
    }
  }

  /// Email + password login.
  ///
  /// The server returns the SAME envelope as phone + OTP -- `data.token`,
  /// `data.refresh_token`, `data.user` -- which is what lets one session layer
  /// serve both. That is asserted against the server's own captured output in
  /// test/auth_contract_conformance_test.dart rather than assumed here.
  Future<UserModel?> emailLogin({
    required String email,
    required String password,
  }) async {
    try {
      final responseData = await _dioClient.request(
        () async => _dioClient.dio.post(
          ApiEndpoints.emailLogin,
          data: await _withDeviceToken({'email': email, 'password': password}),
        ),
      );

      if (responseData['status'] == 'success') {
        return await _persistSession(responseData);
      }
      throw Exception(_messageFrom(responseData) ?? 'Could not sign in');
    } on Failure {
      rethrow;
    } catch (e) {
      if (e is Exception) rethrow;
      throw Exception(e.toString());
    }
  }

  /// Asks for a reset link. Always succeeds server-side, by design: a
  /// different answer for a known and an unknown address would let anyone
  /// enumerate driver accounts.
  Future<String> requestPasswordReset(String email) async {
    try {
      final responseData = await _dioClient.request(
        () => _dioClient.dio.post(
          ApiEndpoints.passwordForgot,
          data: {'email': email},
        ),
      );
      final data = responseData['data'];
      if (data is Map && data['message'] is String) {
        return data['message'] as String;
      }
      return 'If that address belongs to an account, we have sent a link to '
          'it. Check your inbox, including spam.';
    } on Failure {
      rethrow;
    } catch (e) {
      if (e is Exception) rethrow;
      throw Exception(e.toString());
    }
  }

  /// Ends the session on the server, then locally.
  ///
  /// The server call is best-effort and deliberately first: without it the
  /// refresh token stays valid for its full lifetime, so a copy taken off a
  /// lost phone still mints access tokens long after the driver pressed Log
  /// out. A driver with no signal must still be able to log out, though, so a
  /// failure here is logged and ignored -- the local clear is what the UI
  /// depends on, and it cannot throw.
  Future<void> logout() async {
    try {
      final refreshToken = await SecureStorageService.getRefreshToken();
      if (refreshToken != null && refreshToken.isNotEmpty) {
        await _dioClient.dio.post(
          ApiEndpoints.logout,
          data: {'refresh_token': refreshToken},
          options: Options(
            sendTimeout: const Duration(seconds: 5),
            receiveTimeout: const Duration(seconds: 5),
          ),
        );
      }
    } catch (e) {
      AppLogger.w('Server-side logout did not complete; clearing locally', e);
    }

    // Drop this install's push token. `POST /auth/logout/` clears the
    // server's copy, which is the half that stops dispatch addressing this
    // handset; this is the device half, and it runs even when the call above
    // failed -- a driver with no signal still ends their session completely.
    final onSessionEnded = _onSessionEnded;
    if (onSessionEnded != null) {
      try {
        await onSessionEnded();
      } catch (e) {
        AppLogger.w('Could not clear the local push token at logout', e);
      }
    }

    await SecureStorageService.clearTokens();
  }

  /// Stores the token pair and profile from a successful login envelope.
  Future<UserModel?> _persistSession(Map<String, dynamic> responseData) async {
    final data = responseData['data'];
    if (data is! Map) {
      throw Exception('The server returned no session data');
    }

    final token = data['token'];
    final refreshToken = data['refresh_token'];
    if (token is! String ||
        token.isEmpty ||
        refreshToken is! String ||
        refreshToken.isEmpty) {
      // Never leave a half-session behind: no token means not signed in.
      throw Exception('The server returned an incomplete session');
    }

    LoginOutcome.created = data['created'] == true;

    final userRaw = data['user'];
    UserModel? user;
    if (userRaw != null && userRaw is Map<String, dynamic>) {
      user = UserModel.fromJson(userRaw);
      await SecureStorageService.saveUser(user);
    }

    await SecureStorageService.saveTokens(
      accessToken: token,
      refreshToken: refreshToken,
    );

    return user;
  }

  /// The server's own message for a refusal, without inventing one.
  String? _messageFrom(Map<String, dynamic> responseData) {
    final error = responseData['error'];
    if (error is Map && error['message'] is String) {
      return error['message'] as String;
    }
    final message = responseData['message'];
    return message is String ? message : null;
  }
}
