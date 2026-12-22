/// What the Add New Vehicle form checks before it asks the server, and how the
/// server's field names map back onto the form (round 5).
///
/// The server stays the judge (plate format per country, year window per
/// market); these checks only catch what is plainly wrong so the driver is not
/// sent to the network for it.
library;

import '../../../l10n/app_localizations.dart';

/// The form fields a server error can point at.
enum VehicleField { type, brand, model, plate, year, color, document }

/// The server's field name -> the form field, or null when the form has no
/// such field (the message then shows in the banner).
VehicleField? vehicleFieldFor(String? serverField) => switch (serverField) {
  'vehicle_type' => VehicleField.type,
  'brand' || 'make' || 'catalogue_entry' => VehicleField.brand,
  'model' => VehicleField.model,
  'vehicle_number' || 'registration_number' => VehicleField.plate,
  'year' => VehicleField.year,
  'color' => VehicleField.color,
  'rc_doc' || 'vehicle_pic' => VehicleField.document,
  _ => null,
};

/// The plate as the server compares it: letters and digits only, upper case.
String normalisePlate(String raw) =>
    raw.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();

/// Null when [value] looks like a number plate: 5 to 12 letters and digits,
/// at least one of each. The country's exact pattern is the server's call.
String? plateProblem(String? value, AppLocalizations l) {
  final plate = normalisePlate(value ?? '');
  if (plate.isEmpty) return l.txLicensePlateNumberIs;
  final ok =
      plate.length >= 5 &&
      plate.length <= 12 &&
      RegExp(r'[A-Z]').hasMatch(plate) &&
      RegExp(r'[0-9]').hasMatch(plate);
  return ok ? null : l.vehPlateInvalid;
}

/// Null when [value] is a year inside [min]..[max] (the server's window).
String? yearProblem(String? value, int min, int max, AppLocalizations l) {
  final text = (value ?? '').trim();
  if (text.isEmpty) return l.txInvalidYear;
  final year = int.tryParse(text);
  if (year == null || year < min || year > max) {
    return l.vehYearRange(min, max);
  }
  return null;
}
