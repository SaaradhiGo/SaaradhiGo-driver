import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/l10n/app_localizations.dart';
import 'package:saaradhigo_driver/features/requirements/display_names.dart';

void main() {
  test('vehicle class codes show display names', () {
    expect(vehicleClassName('standard'), 'Standard');
    expect(vehicleClassName('xl'), 'XL');
    expect(vehicleClassName('premium_suv'), 'Premium SUV');
    expect(vehicleClassName('auto'), 'Auto');
    expect(vehicleClassName(''), '');
  });
  test('US spells Grey as Gray; India keeps it; other colours untouched', () {
    expect(colourLabel('Grey', us: true), 'Gray');
    expect(colourLabel('Dark grey', us: true), 'Dark gray');
    expect(colourLabel('Grey', us: false), 'Grey');
    expect(colourLabel('White', us: true), 'White');
  });
  test(
    'US English says License, Color, License plate; India keeps its own',
    () {
      final us = lookupAppLocalizations(const Locale('en', 'US'));
      final inn = lookupAppLocalizations(const Locale('en', 'IN'));
      expect(us.setupStepIdentity, 'License and identity');
      expect(us.reqColour, 'Color');
      expect(us.reqPlate, 'License plate');
      expect(us.setupStepVehicleDocsDesc, isNot(contains('RC')));
      expect(us.setupStepVehicleDocsDesc, isNot(contains('permit')));
      expect(inn.setupStepIdentity, 'Licence and identity');
      expect(inn.reqColour, 'Colour');
    },
  );
}
