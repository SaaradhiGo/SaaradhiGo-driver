import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../requirements/requirements_api.dart';

/// What the Add New Vehicle form offers, read from the server for the
/// driver's market (the same `/driver/requirements/` the setup steps use), so
/// the app keeps no class list or year window of its own.
class AddVehicleOptions {
  const AddVehicleOptions({
    required this.types,
    required this.minYear,
    required this.maxYear,
  });

  factory AddVehicleOptions.fromRequirements(Requirements r) {
    final years = r.vehicleYears;
    final now = DateTime.now().year;
    return AddVehicleOptions(
      types: r.vehicleTypes,
      minYear: years.isEmpty ? now - 30 : years.reduce((a, b) => a < b ? a : b),
      maxYear: years.isEmpty ? now : years.reduce((a, b) => a > b ? a : b),
    );
  }

  /// Vehicle classes, as the server names them.
  final List<String> types;

  /// The oldest and newest model year the market accepts.
  final int minYear;
  final int maxYear;
}

final addVehicleOptionsProvider = FutureProvider.autoDispose<AddVehicleOptions>(
  (ref) async {
    final r = await ref.watch(requirementsApiProvider).load();
    return AddVehicleOptions.fromRequirements(r);
  },
);
