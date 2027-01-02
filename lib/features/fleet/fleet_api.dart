import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/dio_client.dart';
import '../../core/uploads/presigned_upload_providers.dart';
import '../../core/uploads/presigned_upload_service.dart';
import '../../core/uploads/upload_kind.dart';
import '../../l10n/app_localizations.dart';

/// Fleet shifts (FLEET-MODEL.md section 4): `GET fleet/shift/`, then check-out and check-in.
typedef Json = Map<String, dynamic>;

/// The fixed default list until the fleet owner's template has an API.
const defaultChecklist = <String>[
  'Tyres look fine',
  'Lights work',
  'Documents are in the car',
  'The inside is clean',
  'No warning lights',
];

/// The photo sides the server accepts, in the order they are taken.
const photoSides = <String>[
  'front',
  'back',
  'left',
  'right',
  'interior',
  'dashboard',
];

class FleetVehicle {
  FleetVehicle.fromJson(Json j)
    : plate = '${j['plate'] ?? ''}',
      make = '${j['make'] ?? ''}',
      model = '${j['model'] ?? ''}',
      colour = '${j['colour'] ?? ''}',
      fuelType = '${j['fuel_type'] ?? ''}';

  final String plate, make, model, colour, fuelType;
  bool get electric => fuelType == 'electric';
  String get title => '$make $model'.trim();
}

/// The fuel type in plain words: Petrol (Gas in the US), Diesel, CNG, Electric.
String fuelTypeLabel(AppLocalizations l, String fuelType, {bool us = false}) =>
    switch (fuelType.toLowerCase()) {
      'petrol' => us ? l.shiftFuelGas : l.shiftFuelPetrol,
      'diesel' => l.shiftFuelDiesel,
      'cng' => l.shiftFuelCng,
      'electric' => l.shiftFuelElectric,
      '' => '',
      final other => other[0].toUpperCase() + other.substring(1),
    };

const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// A shift's times as "1:54 AM" and "3:49 PM", in local time. When the end is
/// on another day than the start, the end carries the day: "Fri 3:49 PM".
({String start, String end}) shiftTimeParts(DateTime? start, DateTime? end) {
  final s = start?.toLocal(), e = end?.toLocal();
  String clock(DateTime t) {
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    return '$h:${t.minute.toString().padLeft(2, '0')} '
        '${t.hour < 12 ? 'AM' : 'PM'}';
  }

  final otherDay =
      s != null &&
      e != null &&
      (s.year, s.month, s.day) != (e.year, e.month, e.day);
  return (
    start: s == null ? '' : clock(s),
    end: e == null
        ? ''
        : (otherDay ? '${_days[e.weekday - 1]} ' : '') + clock(e),
  );
}

class FleetShift {
  FleetShift.fromJson(Json j)
    : id = (j['id'] as num).toInt(),
      status = '${j['status']}',
      plannedStart = DateTime.tryParse('${j['planned_start']}'),
      plannedEnd = DateTime.tryParse('${j['planned_end']}'),
      vehicle = FleetVehicle.fromJson(
        (j['vehicle'] as Map?)?.cast<String, dynamic>() ??
            {'plate': j['plate']},
      ),
      fleetName =
          '${(j['fleet_owner'] as Map?)?['name'] ?? j['fleet_name'] ?? ''}',
      cashCollectedMinor = ((j['cash_collected_minor'] as num?) ?? 0).toInt(),
      currency = '${j['currency'] ?? ''}';

  final int id, cashCollectedMinor;
  final String status, fleetName, currency;
  final DateTime? plannedStart, plannedEnd;
  final FleetVehicle vehicle;
  bool get active => status == 'active';
}

class FleetState {
  const FleetState({
    this.fleetName,
    this.engaged = false,
    this.shifts = const [],
  });

  FleetState.fromJson(Json j)
    : fleetName = (j['engagement'] as Map?)?['fleet_owner_name'] as String?,
      engaged = j['engagement'] != null,
      shifts = [
        for (final s in (j['shifts'] as List? ?? const []))
          FleetShift.fromJson((s as Map).cast<String, dynamic>()),
      ];

  static const none = FleetState();

  final String? fleetName;
  final bool engaged;
  final List<FleetShift> shifts;

  FleetShift? get activeShift => shifts.where((s) => s.active).firstOrNull;
  FleetShift? get plannedShift =>
      shifts.where((s) => s.status == 'planned').firstOrNull;

  /// The fleet's name, from the engagement or the first shift.
  String get fleet => (fleetName?.isNotEmpty ?? false)
      ? fleetName!
      : (shifts.firstOrNull?.fleetName ?? '');
}

/// One photo taken in the app.
class ShiftPhoto {
  const ShiftPhoto(this.bytes, this.mimeType);
  final Uint8List bytes;
  final String mimeType;
}

/// What the driver filled in for a check-out or check-in.
class ShiftEntry {
  ShiftEntry({
    this.shiftId,
    this.odometer = '',
    this.fuel = '',
    this.range = '',
    this.cashHanded = '',
    this.electric = false,
    this.miles = false,
    this.checks = const {},
    this.damage = const [],
  });

  final int? shiftId;
  final String odometer, fuel, range, cashHanded;
  final bool electric;

  /// Round 22 re-run: a US car's odometer and range read miles; the server keeps km.
  final bool miles;
  final Map<String, bool> checks;

  int _km(String typed) {
    final v = int.parse(typed.trim());
    return miles ? (v * 1.609344).round() : v;
  }

  /// New damage: {ref, notes}.
  final List<Json> damage;

  /// The first thing wrong with the form as a key, or null when it can be sent.
  String? problem({required bool checkIn, required Set<String> photoKeys}) {
    final km = int.tryParse(odometer.trim());
    if (km == null || km < 0) return 'odometer';
    final pct = int.tryParse(fuel.trim());
    if (pct == null || pct < 0 || pct > 100) return 'fuel';
    if (electric && (int.tryParse(range.trim()) ?? -1) < 0) return 'range';
    if (checks.length < defaultChecklist.length) return 'checklist';
    if (photoSides.any((s) => !photoKeys.contains(s))) return 'photos';
    if (checkIn) {
      final cash = double.tryParse(cashHanded.trim());
      if (cash == null || cash < 0) return 'cash';
    }
    return null;
  }

  /// The cash handed over, in minor units (the field is typed in major units).
  int get cashHandedMinor =>
      ((double.tryParse(cashHanded.trim()) ?? 0) * 100).round();

  /// The JSON body. Photos go up first as `fleet_photo` keys and are sent under the
  /// field names the server reads: `photo_<side>` and `damage_<ref>`.
  Json body({required bool checkIn, required Map<String, String> photoKeys}) {
    final checklist = <String, dynamic>{
      for (final e in checks.entries) e.key: e.value ? 'yes' : 'no',
    };
    return {
      if (shiftId != null) 'shift_id': shiftId,
      'odometer_km': _km(odometer),
      if (electric) 'battery_percent': int.parse(fuel.trim()),
      if (electric) 'range_km': _km(range),
      if (!electric) 'fuel_percent': int.parse(fuel.trim()),
      'checklist': checklist,
      'damage': damage,
      if (checkIn) 'cash_handed_minor': cashHandedMinor,
      for (final e in photoKeys.entries) e.key: e.value,
    };
  }
}

class FleetApi {
  FleetApi(this.dio, this.uploads);
  final Dio dio;
  final PresignedUploadService uploads;

  Json _data(Response<dynamic> r) {
    final body = r.data as Json;
    return (body['data'] as Json?) ?? body;
  }

  Future<FleetState> load() async =>
      FleetState.fromJson(_data(await dio.get('/fleet/shift/')));

  /// Uploads each photo, then posts the entry; photo fields are `photo_<side>`
  /// and `damage_<ref>`. [photos] is keyed by the side or `damage_<ref>`.
  Future<FleetShift> send({
    required bool checkIn,
    required ShiftEntry entry,
    required Map<String, ShiftPhoto> photos,
  }) async {
    final keys = <String, String>{};
    for (final e in photos.entries) {
      final field = e.key.startsWith('damage_') ? e.key : 'photo_${e.key}';
      final up = await uploads.upload(
        kind: UploadKind.fleetPhoto,
        bytes: e.value.bytes,
        mimeType: e.value.mimeType,
      );
      keys[field] = up.key;
    }
    final res = await dio.post(
      checkIn ? '/fleet/shift/check-in/' : '/fleet/shift/check-out/',
      data: entry.body(checkIn: checkIn, photoKeys: keys),
    );
    return FleetShift.fromJson(_data(res));
  }
}

final fleetApiProvider = Provider<FleetApi>(
  (ref) => FleetApi(
    ref.watch(dioClientProvider).dio,
    ref.watch(presignedUploadServiceProvider),
  ),
);

/// The driver's engagement and open shifts. A failure reads as "no fleet", so
/// driver-owned drivers never see a fleet error.
final fleetShiftProvider = FutureProvider.autoDispose<FleetState>((ref) async {
  try {
    return await ref.watch(fleetApiProvider).load();
  } catch (_) {
    return FleetState.none;
  }
});

/// The refusal code in the server's error body, else null.
String? fleetErrorCode(Object e) {
  if (e is DioException) {
    final data = e.response?.data;
    if (data is Map && data['error'] is Map) {
      return (data['error'] as Map)['code'] as String?;
    }
  }
  return null;
}

/// Plain words for a refusal; unknown codes get the general line.
String fleetRefusalMessage(AppLocalizations l, String? code) => switch (code) {
  'FLEET_NO_PLANNED_SHIFT' => l.shiftErrNoPlanned,
  'FLEET_SHIFT_OPEN' => l.shiftErrOpen,
  'FLEET_VEHICLE_OUT' => l.shiftErrVehicleOut,
  'FLEET_DOCUMENT_EXPIRES' => l.shiftErrDocument,
  'FLEET_VEHICLE_NOT_READY' => l.shiftErrNotReady,
  'FLEET_TRIP_IN_PROGRESS' => l.shiftErrTrip,
  'FLEET_NO_OPEN_SHIFT' => l.shiftErrNoOpen,
  'ODOMETER_BACKWARDS' => l.shiftErrOdometer,
  'INVALID_PHOTO' => l.shiftErrPhoto,
  'FLEET_DISABLED' => l.shiftErrDisabled,
  'FIELD_REQUIRED' => l.shiftErrRequired,
  'OUT_OF_RANGE' => l.shiftErrRange,
  _ => l.shiftErrGeneral,
};
