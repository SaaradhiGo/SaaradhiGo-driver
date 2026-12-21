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
  const AccountNotFoundFailure(super.message, {required this.phoneProof});
  final String phoneProof;
}

/// The number belongs to an account of another role (HTTP 409
/// AUTH_ROLE_MISMATCH): a rider number cannot sign in or sign up to drive.
class RoleMismatchFailure extends Failure {
  const RoleMismatchFailure(super.message);
}
