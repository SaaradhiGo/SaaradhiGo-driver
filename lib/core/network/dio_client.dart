import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'api_endpoints.dart';
import 'auth_interceptor.dart';
import 'logging_interceptor.dart';
import '../errors/failures.dart';
import '../utils/app_logger.dart';
import '../market/app_headers_interceptor.dart';
import '../market/active_host_interceptor.dart';

final dioClientProvider = Provider<DioClient>((ref) {
  return DioClient();
});

/// The access token a WebSocket should connect with.
///
/// Sockets used to read storage directly, which meant connecting with whatever
/// was last written there -- including an access token that had already
/// expired. This goes through the same refresh the REST client uses, so the
/// three driver sockets and Dio can never disagree about who is signed in.
final socketAccessTokenProvider = Provider<Future<String?> Function()>((ref) {
  final client = ref.watch(dioClientProvider);
  return client.freshAccessToken;
});

class DioClient {
  late final Dio _dio;
  late final AuthInterceptor _auth;

  DioClient() {
    _dio = Dio(
      BaseOptions(
        baseUrl: ApiEndpoints.baseUrl,
        connectTimeout: const Duration(seconds: 10),
        sendTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(seconds: 30),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );

    _auth = AuthInterceptor(_dio);
    _dio.interceptors.addAll([
      // Follows the country chosen at sign-in; see MarketHosts.
      const ActiveHostInterceptor(),
      // First, so the X-App-* headers are on every request (the refresh call
      // and the retry included) and a 426 is seen whatever else fails.
      AppHeadersInterceptor(),
      LoggingInterceptor(),
      _auth,
    ]);
  }

  Dio get dio => _dio;

  /// An access token that has not already expired, refreshing it if needed.
  /// Used by the WebSocket URL builders, which cannot rely on a 401.
  Future<String?> freshAccessToken() => _auth.ensureFreshAccessToken();

  /// Helper method to execute requests and standardise error handling
  Future<dynamic> request(Future<Response> Function() requestFunction) async {
    try {
      final response = await requestFunction();
      return response.data;
    } on DioException catch (e) {
      _handleDioError(e);
    } catch (e) {
      AppLogger.e('Unexpected error', e);
      throw const UnknownFailure();
    }
  }

  /// The server's own explanation of a failure.
  ///
  /// This read only `data['message']`, which this API never sends. Every
  /// error envelope is `{"status": "error", "error": {"code": ..., "message":
  /// ...}}`, so a rejected login showed the hardcoded "Authentication failed"
  /// instead of "Invalid email or password." -- the one message that tells a
  /// driver what to do next. `detail` is DRF's own default, which a view that
  /// raises before the envelope wrapper can still produce.
  String? _messageFrom(dynamic data) {
    if (data is! Map) return null;

    final error = data['error'];
    if (error is Map && error['message'] != null) {
      return error['message'].toString();
    }
    if (data['message'] != null) return data['message'].toString();
    if (data['detail'] != null) return data['detail'].toString();
    return null;
  }

  String? _errorCode(dynamic body) {
    if (body is! Map) return null;
    final error = body['error'];
    final code = error is Map ? error['code'] : body['code'];
    return code is String ? code : null;
  }

  /// `phone_proof` from a 404 AUTH_ACCOUNT_NOT_FOUND body, wherever the
  /// envelope carries it (`data`, `error.data` or the top level).
  String? _accountNotFoundProof(dynamic body) {
    if (body is! Map) return null;
    final error = body['error'];
    final code = error is Map ? error['code'] : body['code'];
    if (code != 'AUTH_ACCOUNT_NOT_FOUND') return null;
    for (final holder in [
      body['data'],
      if (error is Map) error['data'],
      body,
    ]) {
      if (holder is Map && holder['phone_proof'] is String) {
        return holder['phone_proof'] as String;
      }
    }
    return null;
  }

  int? _accountNotFoundExpiresIn(dynamic body) {
    if (body is! Map) return null;
    final error = body['error'];
    for (final holder in [
      body['data'],
      if (error is Map) error['data'],
      body,
    ]) {
      if (holder is Map && holder['expires_in'] is num) {
        return (holder['expires_in'] as num).toInt();
      }
    }
    return null;
  }

  void _handleDioError(DioException e) {
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.sendTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.connectionError) {
      throw const NetworkFailure();
    }

    if (e.response != null) {
      final statusCode = e.response?.statusCode;
      final data = e.response?.data;

      final errorMessage = _messageFrom(data);

      final code = _errorCode(data);
      if (code != null && code.startsWith('AUTH_PHONE_PROOF')) {
        throw PhoneProofFailure(errorMessage ?? 'Verification expired');
      }

      final proof = _accountNotFoundProof(data);
      if (statusCode == 404 && proof != null) {
        throw AccountNotFoundFailure(
          errorMessage ?? 'No account for this number',
          phoneProof: proof,
          expiresIn: _accountNotFoundExpiresIn(data),
        );
      }

      if (statusCode == 409 && _errorCode(data) == 'AUTH_ROLE_MISMATCH') {
        throw RoleMismatchFailure(errorMessage ?? 'Wrong account type');
      }

      if (statusCode == 409 && _errorCode(data) == 'AUTH_EMAIL_IN_USE') {
        throw EmailInUseFailure(errorMessage ?? 'Email already in use');
      }

      if (statusCode == 401 || statusCode == 403) {
        throw AuthFailure(errorMessage ?? 'Authentication failed');
      } else if (statusCode == 400 || statusCode == 422) {
        throw ValidationFailure(errorMessage ?? 'Validation failed');
      } else if (statusCode != null && statusCode >= 500) {
        throw ServerFailure(errorMessage ?? 'Server error occurred');
      } else {
        throw UnknownFailure(errorMessage ?? 'An unknown error occurred');
      }
    } else {
      throw const UnknownFailure('Network request failed');
    }
  }
}
