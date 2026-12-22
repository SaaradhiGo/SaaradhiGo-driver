/// One place that turns anything thrown into words a driver can read.
///
/// WHY THIS EXISTS (round 5, Add New Vehicle)
/// A refused save showed "DioException [bad response]: This exception was
/// thrown because the response has a status code of 400..." on the screen.
/// Every catch block did its own `e.toString()`, so each screen could leak raw
/// exception text. They all go through here now:
///
///   1. the server's field error (`error.details.field`) -> that form field;
///   2. else the server's own `error.message` (it is written for people);
///   3. else a plain, translated sentence for the kind of failure.
///
/// Exception text, class names and status lines are never returned.
library;

import 'package:dio/dio.dart';

import '../../ui/sg_l10n.dart';
import '../uploads/upload_exceptions.dart';
import 'failures.dart';

/// What to show, and which form field (the server's name for it) it is about.
class UserError {
  const UserError(this.message, {this.field});

  final String message;

  /// The server's field name (`vehicle_number`, `year`, ...), or null when the
  /// problem is not about one field.
  final String? field;
}

/// English defaults the app's own failure classes carry. They are placeholders,
/// not server words, so they are replaced by translated text.
const _englishDefaults = {
  'Server error occurred, please try again.',
  'Server error occurred',
  'An unknown error occurred.',
  'An unknown error occurred',
  'Network request failed',
  'No internet connection. Please check your network.',
  'Authentication failed. Please login again.',
  'Authentication failed',
  'Validation failed',
};

/// The words and field for [error]. [l] defaults to the app's active language.
UserError userErrorOf(Object? error, {AppLocalizations? l}) {
  final s = l ?? sgStrings();
  if (error is DioException) return _fromDio(error, s);
  if (error is NetworkFailure) return UserError(s.errNetwork);
  if (error is Failure) {
    final m = error.message.trim();
    if (m.isEmpty || _englishDefaults.contains(m)) {
      return UserError(error is ServerFailure ? s.errServer : s.errGeneric);
    }
    return UserError(m);
  }
  if (error is UploadNetworkException || error is UploadExpiredException) {
    return UserError(s.errNetwork);
  }
  if (error is UploadException) return UserError(error.message);
  return UserError(s.errGeneric);
}

/// Just the sentence, for places that have no form field to mark.
String userMessageOf(Object? error, {AppLocalizations? l}) =>
    userErrorOf(error, l: l).message;

UserError _fromDio(DioException e, AppLocalizations s) {
  switch (e.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.connectionError:
      return UserError(s.errNetwork);
    default:
      break;
  }
  final status = e.response?.statusCode;
  final body = e.response?.data;
  final error = body is Map ? body['error'] : null;
  if (error is Map) {
    final message = error['message']?.toString().trim();
    final details = error['details'];
    final field = details is Map ? details['field']?.toString().trim() : null;
    if (message != null && message.isNotEmpty) {
      return UserError(
        message,
        field: field == null || field.isEmpty ? null : field,
      );
    }
  }
  if (status != null && status >= 500) return UserError(s.errServer);
  if (status == null) return UserError(s.errNetwork);
  return UserError(s.errGeneric);
}
