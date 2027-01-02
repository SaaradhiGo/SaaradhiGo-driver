import '../../../../domain/models/user_model.dart';

sealed class AuthState {
  const AuthState();
}

class AuthUnknown extends AuthState {
  const AuthUnknown();
}

class AuthUnauthenticated extends AuthState {
  final String? reason;

  /// The driver has just deleted their account: the sign-in screen says so.
  final bool accountDeleted;

  const AuthUnauthenticated({this.reason, this.accountDeleted = false});
}

class AuthRequestingOtp extends AuthState {
  const AuthRequestingOtp();
}

class AuthOtpSent extends AuthState {
  final String phoneNumber;

  /// Whether this code is for "Want to drive? Sign up".
  final bool signUp;
  const AuthOtpSent({required this.phoneNumber, this.signUp = false});
}

class AuthVerifyingOtp extends AuthState {
  final String phoneNumber;
  final bool signUp;
  const AuthVerifyingOtp({required this.phoneNumber, this.signUp = false});
}

/// Signed in with a number that has no driver account. Nothing was created;
/// [phoneProof] finishes sign-up if the driver confirms.
class AuthAccountNotFound extends AuthState {
  final String phoneNumber;
  final String phoneProof;

  /// When the proof stops being valid, if the server said.
  final DateTime? expiresAt;
  const AuthAccountNotFound({
    required this.phoneNumber,
    required this.phoneProof,
    this.expiresAt,
  });
}

/// Email + password is in flight. A separate state from the OTP ones because
/// the UI shows a different form and must not light up the OTP spinner.
class AuthSigningIn extends AuthState {
  const AuthSigningIn();
}

class AuthAuthenticated extends AuthState {
  final UserModel? user;

  /// The login just created this account: it starts at onboarding step 1.
  final bool created;
  const AuthAuthenticated({this.user, this.created = false});
}

class AuthError extends AuthState {
  final String message;
  const AuthError({required this.message});
}
