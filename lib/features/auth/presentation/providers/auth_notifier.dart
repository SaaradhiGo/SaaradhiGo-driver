import '../../../../core/errors/user_error.dart';
import 'package:saaradhigo_driver/ui/sg_l10n.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'dart:async';

import 'auth_state.dart';
import '../../domain/auth_repository.dart';
import '../../../../core/market/market_hosts.dart';
import '../../../../core/network/auth_session_events.dart';
import '../../../../core/storage/local_storage_service.dart';
import '../../../../core/storage/secure_storage_service.dart';
import '../../../../core/errors/failures.dart';
import '../../../../core/utils/app_logger.dart';
import '../../../../domain/models/user_model.dart';

final authNotifierProvider = NotifierProvider<AuthNotifier, AuthState>(() {
  return AuthNotifier();
});

class AuthNotifier extends Notifier<AuthState> {
  late AuthRepository _repository;
  static const _rateLimitKey = 'otp_rate_limit_timestamps';
  static const _maxAttempts = 5;
  static const _timeWindow = Duration(minutes: 60);
  StreamSubscription<void>? _sessionExpirySub;

  /// True while the driver deletes their own account: the refusals that follow
  /// are expected, so nothing says the session expired.
  bool deletingAccount = false;

  @override
  AuthState build() {
    _repository = ref.watch(authRepositoryProvider);
    _sessionExpirySub?.cancel();
    _sessionExpirySub = AuthSessionEvents.sessionExpired.listen(
      (_) => sessionExpired(),
    );
    ref.onDispose(() {
      _sessionExpirySub?.cancel();
      _sessionExpirySub = null;
    });
    _checkAuthStatus();
    return const AuthUnknown();
  }

  /// Assigns [next] unless this provider has been disposed in the meantime.
  ///
  /// Every state write in this class happens after an await or a timer, and
  /// Riverpod 3 throws `Cannot use the Ref ... after it has been disposed` if
  /// the provider went away first. That is a real crash on a real phone --
  /// leave the login screen within the three seconds an error message is held
  /// and the delayed revert lands on a dead Ref -- and it is invisible to a
  /// test that never disposes its container.
  void _setState(AuthState next) {
    if (!ref.mounted) return;
    if (next is AuthAuthenticated) AccountDeletedNotice.pending = false;
    state = keepDeletedNotice(state, next);
  }

  /// Ends the session after the network layer reports an unrecoverable auth
  /// failure (refresh token rejected). The router redirects to /login.
  void sessionExpired() => unawaited(_endExpiredSession());

  Future<void> _endExpiredSession() async {
    if (deletingAccount || state is! AuthAuthenticated) return;
    // Round 22: a 401 from before a sign-in can be delivered after it. Every real expiry clears
    // the stored tokens before reporting, so a stored token means this session is alive.
    String? token;
    try {
      token = await SecureStorageService.getAccessToken();
    } catch (_) {
      token = null;
    }
    if (token != null && token.isNotEmpty) return;
    if (deletingAccount || state is! AuthAuthenticated) return;
    unawaited(LocalStorageService.clearAll());
    _setState(
      const AuthUnauthenticated(
        reason: 'Your session has expired. Please log in again.',
      ),
    );
  }

  Future<void> _checkAuthStatus() async {
    try {
      final token = await _readAccessTokenAtLaunch();
      if (token != null && token.isNotEmpty) {
        final user = await SecureStorageService.getUser();
        _setState(AuthAuthenticated(user: user, created: _takeCreated()));
      } else {
        _setState(const AuthUnauthenticated());
      }
    } catch (e) {
      // Fail closed: an unreadable store is not a reason to assume a
      // session still exists.
      _setState(const AuthUnauthenticated());
    }
  }

  /// The stored access token, read once more if the keystore throws.
  ///
  /// Android's keystore can throw on the first read after a cold start (seen
  /// on low-end phones while the device is still unlocking its keys). Failing
  /// closed on that one throw showed a signed-in driver the login screen after
  /// a plain restart (round 9). A second throw still fails closed.
  Future<String?> _readAccessTokenAtLaunch() async {
    try {
      return await SecureStorageService.getAccessToken();
    } catch (_) {
      await Future<void>.delayed(launchReadRetryDelay);
      return SecureStorageService.getAccessToken();
    }
  }

  /// How long to wait before the second launch read. A test sets it to zero.
  @visibleForTesting
  static Duration launchReadRetryDelay = const Duration(milliseconds: 300);

  Future<bool> _checkRateLimit() async {
    final prefs = await SharedPreferences.getInstance();
    final timestampsJson = prefs.getString(_rateLimitKey) ?? '[]';
    final List<dynamic> timestampsRaw = jsonDecode(timestampsJson);
    final now = DateTime.now();

    // Filter out timestamps older than the time window
    final validTimestamps = timestampsRaw
        .map((ts) => DateTime.parse(ts as String))
        .where((ts) => now.difference(ts) <= _timeWindow)
        .toList();

    if (validTimestamps.length >= _maxAttempts) {
      return false; // Rate limit exceeded
    }

    // Add current attempt
    validTimestamps.add(now);
    await prefs.setString(
      _rateLimitKey,
      jsonEncode(validTimestamps.map((ts) => ts.toIso8601String()).toList()),
    );
    return true;
  }

  Future<void> requestOtp(String phoneNumber, {bool signUp = false}) async {
    final previousState = state;
    _setState(const AuthRequestingOtp());

    final canProceed = await _checkRateLimit();
    if (!canProceed) {
      _setState(AuthError(message: sgStrings().authTooMany));
      // Revert to previous valid state after a short delay so UI can recover
      Future.delayed(const Duration(seconds: 3), () {
        _setState(previousState);
      });
      return;
    }

    try {
      await _repository.requestOtp(phoneNumber);
      _setState(AuthOtpSent(phoneNumber: phoneNumber, signUp: signUp));
    } on Failure catch (e) {
      _setState(AuthError(message: e.message));
      Future.delayed(const Duration(seconds: 3), () {
        _setState(previousState);
      });
    } catch (e) {
      _setState(AuthError(message: userMessageOf(e)));
      Future.delayed(const Duration(seconds: 3), () {
        _setState(previousState);
      });
    }
  }

  Future<void> verifyOtp(
    String phoneNumber,
    String otp, {
    bool signUp = false,
  }) async {
    final previousState = state;
    _setState(AuthVerifyingOtp(phoneNumber: phoneNumber, signUp: signUp));

    final canProceed = await _checkRateLimit();
    if (!canProceed) {
      _setState(AuthError(message: sgStrings().authTooMany));
      Future.delayed(const Duration(seconds: 3), () {
        _setState(previousState);
      });
      return;
    }

    try {
      final user = signUp
          ? await _repository.signUpWithCode(phoneNumber, otp)
          : await _repository.verifyOtp(phoneNumber, otp);
      _setState(AuthAuthenticated(user: user, created: _takeCreated()));
    } on RoleMismatchFailure {
      _roleMismatch();
    } on AccountNotFoundFailure catch (e) {
      // Nothing was created. The screen asks whether to sign up.
      final seconds = e.expiresIn;
      _setState(
        AuthAccountNotFound(
          phoneNumber: phoneNumber,
          phoneProof: e.phoneProof,
          expiresAt: seconds == null
              ? null
              : DateTime.now().add(Duration(seconds: seconds)),
        ),
      );
    } on CodeSpentFailure {
      _backToNumber(sgStrings().loginSignUpUnfinished);
    } on Failure catch (e) {
      _setState(AuthError(message: e.message));
      Future.delayed(const Duration(seconds: 3), () {
        _setState(previousState);
      });
    } catch (e) {
      _setState(AuthError(message: userMessageOf(e)));
      Future.delayed(const Duration(seconds: 3), () {
        _setState(previousState);
      });
    }
  }

  static bool _takeCreated() {
    final created = LoginOutcome.created;
    LoginOutcome.created = false;
    return created;
  }

  /// Say why, then go back to the number step for a fresh code.
  void _backToNumber(String message) {
    _setState(AuthError(message: message));
    Future.delayed(const Duration(seconds: 3), () {
      _setState(const AuthUnauthenticated());
    });
  }

  /// A rider's number was used to drive: say so and go back to sign-in. No
  /// session was stored.
  void _roleMismatch() {
    _setState(AuthError(message: sgStrings().loginRoleMismatch));
    Future.delayed(const Duration(seconds: 3), () {
      _setState(const AuthUnauthenticated());
    });
  }

  /// The driver confirmed "Sign up to drive" after an unknown number: finish
  /// with the phone_proof (no second code).
  Future<void> confirmSignUp() async {
    final pending = state;
    if (pending is! AuthAccountNotFound) return;
    final expiresAt = pending.expiresAt;
    if (expiresAt != null && !DateTime.now().isBefore(expiresAt)) {
      // The held proof is dead: a fresh code, not the same question again.
      _backToNumber(sgStrings().loginVerificationExpired);
      return;
    }
    _setState(AuthVerifyingOtp(phoneNumber: pending.phoneNumber, signUp: true));
    try {
      final user = await _repository.finishSignUp(
        pending.phoneNumber,
        pending.phoneProof,
      );
      _setState(AuthAuthenticated(user: user, created: _takeCreated()));
    } on RoleMismatchFailure {
      _roleMismatch();
    } on PhoneProofFailure {
      _backToNumber(sgStrings().loginVerificationExpired);
    } on Failure catch (e) {
      // The proof is still held: back to the question, not to a new code.
      _setState(AuthError(message: e.message));
      Future.delayed(const Duration(seconds: 3), () {
        _setState(pending);
      });
    } catch (e) {
      _setState(AuthError(message: userMessageOf(e)));
      Future.delayed(const Duration(seconds: 3), () {
        _setState(pending);
      });
    }
  }

  /// The driver declined to sign up; back to the sign-in screen.
  void declineSignUp() {
    if (state is AuthAccountNotFound) _setState(const AuthUnauthenticated());
  }

  /// Email + password sign-in.
  ///
  /// No client-side rate limit, deliberately. The OTP paths have one because
  /// every attempt costs an SMS; an email attempt costs nothing, the server
  /// enforces the lockout, and a client-side counter here would lock a driver
  /// out of their own login screen without being any obstacle to an attacker
  /// who is not using this app.
  Future<void> emailLogin({
    required String email,
    required String password,
  }) async {
    final previousState = state;
    _setState(const AuthSigningIn());

    try {
      final user = await _repository.emailLogin(
        email: email.trim(),
        password: password,
      );
      _setState(AuthAuthenticated(user: user, created: _takeCreated()));
    } on Failure catch (e) {
      // The server's own words -- "Invalid email or password." for both a
      // wrong password and an unknown address, so nothing here reveals which.
      _setState(AuthError(message: e.message));
      Future.delayed(const Duration(seconds: 3), () {
        _setState(previousState);
      });
    } catch (e) {
      _setState(AuthError(message: userMessageOf(e)));
      Future.delayed(const Duration(seconds: 3), () {
        _setState(previousState);
      });
    }
  }

  /// Asks for a password reset link. Returns the server's message, which is
  /// identical for a known and an unknown address by design.
  Future<String> requestPasswordReset(String email) =>
      _repository.requestPasswordReset(email.trim());

  /// Persists a mutation of the authenticated user (e.g. after a successful
  /// `PATCH /auth/update/`) into both the live auth state and secure storage so
  /// the change survives a restart without a fresh profile fetch.
  Future<void> updateUser(UserModel user) async {
    await SecureStorageService.saveUser(user);
    _setState(AuthAuthenticated(user: user, created: _takeCreated()));
  }

  /// Saves the sign-up details (name, then email + verification link) and
  /// puts them on the signed-in user. Failures are thrown for the screen to
  /// show on the right field.
  Future<void> saveSignupDetails({
    required String firstName,
    required String lastName,
    required String email,
  }) async {
    final fullName = '${firstName.trim()} ${lastName.trim()}';
    final cleanEmail = email.trim();
    await ref
        .read(authRepositoryProvider)
        .saveSignupDetails(fullName: fullName, email: cleanEmail);
    final current = state;
    final user = current is AuthAuthenticated ? current.user : null;
    await updateUser(
      (user ?? const UserModel(id: 0)).copyWith(
        fullName: fullName,
        email: cleanEmail,
      ),
    );
  }

  /// Ends the session locally no matter what the stores do.
  ///
  /// The state change used to sit on the line AFTER `await
  /// _repository.logout()`, so a throw from secure storage skipped it and
  /// left the driver signed in on a screen they had just logged out of.
  /// Clearing the store is best-effort and cannot now throw either -- see
  /// SecureStorageService.clearTokens.
  Future<void> logout({bool accountDeleted = false}) async {
    if (accountDeleted) AccountDeletedNotice.pending = true;
    try {
      // The server has already ended a deleted account's session: with no
      // tokens left the sign-out does not call it and get a 401.
      if (accountDeleted) await SecureStorageService.clearTokens();
      await _repository.logout();
    } catch (e) {
      AppLogger.e('Clearing stored credentials failed during logout', e);
    } finally {
      await MarketHosts.instance.clear();
      // The previous driver's active trip id, stored ride offers and
      // one-time notices must not reach the next driver (23 Dec review).
      await LocalStorageService.clearAll();
      _setState(AuthUnauthenticated(accountDeleted: accountDeleted));
    }
  }
}

/// Round 22 re-run: a driver deleted while still in setup landed on sign-in without "Your account
/// has been deleted": a later sign-out (the setup screen's in-flight reload) replaced the state.
/// Once signed out after a deletion, another plain signed-out state keeps the notice.
AuthState keepDeletedNotice(AuthState current, AuthState next) {
  if (current is AuthUnauthenticated &&
      current.accountDeleted &&
      next is AuthUnauthenticated &&
      !next.accountDeleted) {
    return current;
  }
  return next;
}

/// Round 22 final check: "Your account has been deleted" after a deletion during setup still went
/// missing (the sign-in screen was built from a fresh auth state). This app-wide flag outlives any
/// provider rebuild; the next successful sign-in clears it.
class AccountDeletedNotice {
  AccountDeletedNotice._();
  static bool pending = false;
}
