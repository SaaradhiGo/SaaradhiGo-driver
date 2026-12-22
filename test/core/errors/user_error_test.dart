import 'dart:ui' show Locale;
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/core/errors/failures.dart';
import 'package:saaradhigo_driver/core/errors/user_error.dart';
import 'package:saaradhigo_driver/l10n/app_localizations.dart';

DioException _bad(int status, Object? body) {
  final req = RequestOptions(path: '/driver/vehicles/add/');
  return DioException(
    requestOptions: req,
    type: DioExceptionType.badResponse,
    response: Response(requestOptions: req, statusCode: status, data: body),
  );
}

void main() {
  final l = lookupAppLocalizations(const Locale('en'));

  group('userErrorOf', () {
    test('a server field error goes to that field, in the server words', () {
      final e = userErrorOf(
        _bad(400, {
          'status': 'error',
          'error': {
            'code': 'YEAR',
            'message': 'The vehicle must be from 2011 or later.',
            'details': {'field': 'year', 'issue': 'YEAR'},
          },
        }),
        l: l,
      );
      expect(e.field, 'year');
      expect(e.message, 'The vehicle must be from 2011 or later.');
    });

    test('a server message with no field has no field', () {
      final e = userErrorOf(
        _bad(409, {
          'error': {'code': 'CASH_NOT_CONFIRMED', 'message': 'Already paid.'},
        }),
        l: l,
      );
      expect(e.field, isNull);
      expect(e.message, 'Already paid.');
    });

    test('no body: a plain sentence, never the exception text', () {
      final e = userErrorOf(_bad(400, null), l: l);
      expect(e.message, l.errGeneric);
      expect(e.message, isNot(contains('DioException')));
      expect(e.message, isNot(contains('status code')));
    });

    test('a 5xx without words says the server had a problem', () {
      expect(userErrorOf(_bad(503, '<html>'), l: l).message, l.errServer);
    });

    test('a dropped connection says there is no connection', () {
      final e = DioException.connectionError(
        requestOptions: RequestOptions(path: '/x'),
        reason: 'SocketException: Failed host lookup',
      );
      expect(userErrorOf(e, l: l).message, l.errNetwork);
      final timeout = DioException.receiveTimeout(
        timeout: const Duration(seconds: 1),
        requestOptions: RequestOptions(path: '/x'),
      );
      expect(userErrorOf(timeout, l: l).message, l.errNetwork);
    });

    test(
      'the app\'s own failures keep server words, drop English defaults',
      () {
        expect(
          userErrorOf(
            const ValidationFailure('Invalid email or password.'),
            l: l,
          ).message,
          'Invalid email or password.',
        );
        expect(userErrorOf(const NetworkFailure(), l: l).message, l.errNetwork);
        expect(userErrorOf(const ServerFailure(), l: l).message, l.errServer);
        expect(userErrorOf(const UnknownFailure(), l: l).message, l.errGeneric);
      },
    );

    test('any other exception is a plain sentence', () {
      final e = userErrorOf(Exception('FormatException: bad'), l: l);
      expect(e.message, l.errGeneric);
      expect(userMessageOf(StateError('x'), l: l), l.errGeneric);
    });

    test('translated: Hindi and Telugu do not fall back to English', () {
      for (final code in ['hi', 'te', 'es']) {
        final t = lookupAppLocalizations(Locale(code));
        expect(userErrorOf(_bad(400, null), l: t).message, t.errGeneric);
        expect(t.errGeneric, isNot(l.errGeneric));
      }
    });
  });
}
