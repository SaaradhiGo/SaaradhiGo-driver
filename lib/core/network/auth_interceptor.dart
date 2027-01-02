import 'package:dio/dio.dart';

import '../storage/secure_storage_service.dart';
import 'api_endpoints.dart';
import 'auth_session_events.dart';
import 'jwt_expiry.dart';
import '../utils/app_logger.dart';

class AuthInterceptor extends Interceptor {
  static const _refreshAttemptedExtra = 'auth_refresh_attempted';
  static const _skipRefreshExtra = 'auth_skip_refresh';

  /// Endpoints where a 401 means "those credentials are wrong", not "your
  /// session ended".
  ///
  /// Only `/auth/login/` was excluded. A rejected email login therefore ran
  /// the refresh path: with no stored refresh token that clears the session
  /// and emits sessionExpired, so a driver who mistyped their password was
  /// told "Your session has expired. Please log in again." on the login
  /// screen -- and, now that clearing sets a revocation tombstone, it would
  /// also void a session they still had in another tab of the app.
  static const _unauthenticatedPaths = <String>{
    ApiEndpoints.login,
    ApiEndpoints.emailLogin,
    ApiEndpoints.requestOtp,
    ApiEndpoints.passwordForgot,
  };

  final Dio _dio;
  Future<_TokenPair?>? _refreshFuture;

  AuthInterceptor(this._dio);

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (options.extra[_skipRefreshExtra] == true) {
      options.headers.remove('Authorization');
      handler.next(options);
      return;
    }

    final accessToken = await SecureStorageService.getAccessToken();
    if (accessToken != null && accessToken.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $accessToken';
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final requestOptions = err.requestOptions;
    final statusCode = err.response?.statusCode;
    final isRefreshRequest = requestOptions.path == ApiEndpoints.refreshToken;
    final hasAlreadyRefreshed =
        requestOptions.extra[_refreshAttemptedExtra] == true;

    if (statusCode != 401 ||
        _unauthenticatedPaths.contains(requestOptions.path) ||
        isRefreshRequest ||
        requestOptions.extra[_skipRefreshExtra] == true) {
      handler.next(err);
      return;
    }
    // Round 22 final check: a request sent with no token at all (during sign-out, or racing a
    // sign-in) was answered 401, and the refresh below then cleared the tokens the sign-in had
    // just stored and ended the new session. With no token there is nothing to refresh or clear:
    // retry with a token stored since, or report the session gone (the notifier ends it only if
    // it is still signed in with no stored token, so a sign-in racing this is never bounced).
    final String? accessToken;
    if (_bearerTokenFrom(requestOptions.headers) == null) {
      final storedNow = await SecureStorageService.getAccessToken();
      if (hasAlreadyRefreshed || storedNow == null || storedNow.isEmpty) {
        AuthSessionEvents.emitSessionExpired();
        handler.next(err);
        return;
      }
      accessToken = storedNow;
    } else if (hasAlreadyRefreshed) {
      // Still 401 with a freshly refreshed token: one refresh is all we try.
      await SecureStorageService.clearTokens();
      AuthSessionEvents.emitSessionExpired();
      handler.next(err);
      return;
    } else {
      final requestAccessToken = _bearerTokenFrom(requestOptions.headers);
      final storedAccessToken = await SecureStorageService.getAccessToken();
      if (storedAccessToken != null &&
          storedAccessToken.isNotEmpty &&
          storedAccessToken != requestAccessToken) {
        // Another request refreshed the session before this 401 was processed.
        accessToken = storedAccessToken;
      } else {
        accessToken = await _getRefreshedAccessToken();
      }
    }

    if (accessToken == null) {
      handler.next(err);
      return;
    }

    final retryHeaders = Map<String, dynamic>.from(requestOptions.headers)
      ..['Authorization'] = 'Bearer $accessToken';
    final retryExtra = Map<String, dynamic>.from(requestOptions.extra)
      ..[_refreshAttemptedExtra] = true;
    final retryOptions = requestOptions.copyWith(
      headers: retryHeaders,
      extra: retryExtra,
    );

    try {
      final retryResponse = await _dio.fetch<dynamic>(retryOptions);
      handler.resolve(retryResponse);
    } on DioException catch (retryError) {
      handler.next(retryError);
    }
  }

  /// An access token that is actually usable right now.
  ///
  /// The WebSocket handshake puts the token in the query string and never goes
  /// through Dio, so the 401 path above cannot help it: the server refuses the
  /// upgrade and the client sees only `WebSocketChannelException`. Observed on
  /// QA -- a driver app left open past the access-token lifetime could not go
  /// online again at all. It retried six times, gave up ("Max reconnect
  /// attempts reached"), and settled on "You're Offline" with no explanation,
  /// while a freshly minted token for the same account connected first try.
  ///
  /// So the socket asks for a token it can rely on, and the expiry is read
  /// from the token rather than discovered by being rejected. Refreshes are
  /// deduplicated with the 401 path, so a REST call and a reconnect racing
  /// each other still perform one refresh.
  ///
  /// Returns null only when there is no session left to refresh, in which case
  /// `_refreshTokens` has already cleared it and emitted `sessionExpired`.
  Future<String?> ensureFreshAccessToken() async {
    final stored = await SecureStorageService.getAccessToken();
    if (stored != null && stored.isNotEmpty && !isJwtExpired(stored)) {
      return stored;
    }
    if (stored == null || stored.isEmpty) {
      // Nothing to present and nothing to prove; let the refresh token decide.
      return _getRefreshedAccessToken();
    }
    AppLogger.i('Access token expired; refreshing before connecting a socket');
    return _getRefreshedAccessToken();
  }

  String? _bearerTokenFrom(Map<String, dynamic> headers) {
    final authorization = headers.entries
        .where((entry) => entry.key.toLowerCase() == 'authorization')
        .map((entry) => entry.value)
        .whereType<String>()
        .firstOrNull;
    if (authorization == null || !authorization.startsWith('Bearer ')) {
      return null;
    }
    return authorization.substring('Bearer '.length);
  }

  Future<String?> _getRefreshedAccessToken() async {
    final currentRefresh = _refreshFuture;
    if (currentRefresh != null) {
      return (await currentRefresh)?.accessToken;
    }

    final refreshFuture = _refreshTokens();
    _refreshFuture = refreshFuture;
    refreshFuture.then<void>(
      (_) {
        if (identical(_refreshFuture, refreshFuture)) {
          _refreshFuture = null;
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        if (identical(_refreshFuture, refreshFuture)) {
          _refreshFuture = null;
        }
      },
    );
    return (await refreshFuture)?.accessToken;
  }

  Future<_TokenPair?> _refreshTokens() async {
    final refreshToken = await SecureStorageService.getRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) {
      await SecureStorageService.clearTokens();
      AuthSessionEvents.emitSessionExpired();
      return null;
    }

    try {
      AppLogger.i('Attempting to refresh token');
      final refreshResponse = await _dio.post<Map<String, dynamic>>(
        ApiEndpoints.refreshToken,
        data: {'refresh_token': refreshToken},
        options: Options(
          headers: const <String, dynamic>{},
          extra: const <String, dynamic>{_skipRefreshExtra: true},
        ),
      );

      final data = refreshResponse.data;
      final responseData = data?['data'];
      final newAccessToken = responseData is Map ? responseData['token'] : null;
      final newRefreshToken = responseData is Map
          ? responseData['refresh_token']
          : null;

      if (refreshResponse.statusCode != 200 ||
          data?['status'] != 'success' ||
          newAccessToken is! String ||
          newAccessToken.isEmpty ||
          newRefreshToken is! String ||
          newRefreshToken.isEmpty) {
        AppLogger.e(
          'Refresh response did not match the authentication contract',
        );
        await SecureStorageService.clearTokens();
        AuthSessionEvents.emitSessionExpired();
        return null;
      }

      await SecureStorageService.saveTokens(
        accessToken: newAccessToken,
        refreshToken: newRefreshToken,
      );
      return _TokenPair(accessToken: newAccessToken);
    } on DioException catch (error) {
      final statusCode = error.response?.statusCode;
      AppLogger.e('Token refresh failed', error.type);
      // A used or rotated refresh token comes back 400, not 401. Any 4xx
      // means the session cannot be recovered: end it, so no screen keeps
      // waiting on calls that will only fail again.
      if (statusCode != null &&
          statusCode >= 400 &&
          statusCode < 500 &&
          statusCode != 408 &&
          statusCode != 429) {
        await SecureStorageService.clearTokens();
        AuthSessionEvents.emitSessionExpired();
      }
      return null;
    } catch (error) {
      AppLogger.e('Token refresh failed', error);
      return null;
    }
  }
}

class _TokenPair {
  final String accessToken;

  const _TokenPair({required this.accessToken});
}
