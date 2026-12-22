import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/features/vehicle/domain/vehicle_form_rules.dart';
import 'package:saaradhigo_driver/l10n/app_localizations.dart';

void main() {
  final l = lookupAppLocalizations(const Locale('en'));

  test('server field names map onto the form fields', () {
    expect(vehicleFieldFor('vehicle_number'), VehicleField.plate);
    expect(vehicleFieldFor('year'), VehicleField.year);
    expect(vehicleFieldFor('brand'), VehicleField.brand);
    expect(vehicleFieldFor('model'), VehicleField.model);
    expect(vehicleFieldFor('vehicle_type'), VehicleField.type);
    expect(vehicleFieldFor('rc_doc'), VehicleField.document);
    expect(vehicleFieldFor('something_else'), isNull);
    expect(vehicleFieldFor(null), isNull);
  });

  group('year', () {
    test('inside the server window passes', () {
      expect(yearProblem('2011', 2011, 2026, l), isNull);
      expect(yearProblem('2026', 2011, 2026, l), isNull);
    });
    test('outside it names the window', () {
      expect(
        yearProblem('2010', 2011, 2026, l),
        'Enter a year from 2011 to 2026',
      );
      expect(
        yearProblem('2027', 2011, 2026, l),
        'Enter a year from 2011 to 2026',
      );
      expect(yearProblem('', 2011, 2026, l), isNotNull);
      expect(yearProblem('abcd', 2011, 2026, l), isNotNull);
    });
  });

  group('plate', () {
    test('real plates pass, with or without spaces and dashes', () {
      expect(plateProblem('TS09AB1234', l), isNull);
      expect(plateProblem('ts 09 ab 1234', l), isNull);
      expect(plateProblem('ABC-1234', l), isNull);
    });
    test('empty, short, all letters or all digits fail', () {
      expect(plateProblem('', l), l.txLicensePlateNumberIs);
      expect(plateProblem('TS09', l), l.vehPlateInvalid);
      expect(plateProblem('AAAAAAA', l), l.vehPlateInvalid);
      expect(plateProblem('1234567', l), l.vehPlateInvalid);
      expect(plateProblem('TS09AB1234567', l), l.vehPlateInvalid);
    });
    test('normalised the way the server compares', () {
      expect(normalisePlate('ts-09 ab.1234'), 'TS09AB1234');
    });
  });
}
