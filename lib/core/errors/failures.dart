// ignore_for_file: use_super_parameters

abstract class Failure {
  final String message;
  const Failure(this.message);
}

class ServerFailure extends Failure {
  const ServerFailure([
    String message = 'Server error occurred, please try again.',
  ]) : super(message);
}

class AuthFailure extends Failure {
  const AuthFailure([
    String message = 'Authentication failed. Please login again.',
  ]) : super(message);
}

class NetworkFailure extends Failure {
  const NetworkFailure([
    String message = 'No internet connection. Please check your network.',
  ]) : super(message);
}

class ValidationFailure extends Failure {
  const ValidationFailure(String message) : super(message);
}

class UnknownFailure extends Failure {
  const UnknownFailure([String message = 'An unknown error occurred.'])
    : super(message);
}

/// Sign in with a number that has no driver account yet. The server created
/// nothing; [phoneProof] lets the app finish sign-up without a second code.
class AccountNotFoundFailure extends Failure {
  const AccountNotFoundFailure(
    super.message, {
    required this.phoneProof,
    this.expiresIn,
  });
  final String phoneProof;

  /// Seconds the proof stays valid, as the server said.
  final int? expiresIn;
}

/// The phone_proof was refused (AUTH_PHONE_PROOF_*: expired, used or
/// invalid). It cannot be tried again; a fresh code is needed.
class PhoneProofFailure extends Failure {
  const PhoneProofFailure(super.message);
}

/// The code was verified (and so spent) but the account step failed even
/// after one retry with the same proof. The driver must ask for a new code.
class CodeSpentFailure extends Failure {
  const CodeSpentFailure(super.message);
}

/// The number belongs to an account of another role (HTTP 409
/// AUTH_ROLE_MISMATCH): a rider number cannot sign in or sign up to drive.
class RoleMismatchFailure extends Failure {
  const RoleMismatchFailure(super.message);
}

/// The address belongs to another account (HTTP 409 AUTH_EMAIL_IN_USE). Shown
/// on the email field; the driver can change it and try again.
class EmailInUseFailure extends Failure {
  const EmailInUseFailure(super.message);
}
