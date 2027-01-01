/// "Allow all the time": the disclosure's Accept asks the system for background
/// location (which opens the app's location permission page on Android 11+),
/// and opens app settings only when the system will no longer show it.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:saaradhigo_driver/core/location/background_permission.dart';
import 'package:saaradhigo_driver/core/location/geolocator_adapter.dart';
import 'package:saaradhigo_driver/core/location/location_providers.dart';
import 'package:saaradhigo_driver/core/location/location_service.dart';

class _Geo implements GeolocatorAdapter {
  LocationPermission permission = LocationPermission.whileInUse;
  int requests = 0;

  @override
  Future<bool> isLocationServiceEnabled() async => true;
  @override
  Future<LocationPermission> checkPermission() async => permission;
  @override
  Future<LocationPermission> requestPermission() async {
    requests++;
    return permission;
  }

  @override
  Future<Position?> getLastKnownPosition() async => null;
  @override
  Future<Position> getCurrentPosition(LocationSettings settings) =>
      throw UnimplementedError();
  @override
  Stream<Position> getPositionStream(LocationSettings settings) =>
      const Stream.empty();
  @override
  Stream<ServiceStatus> getServiceStatusStream() => const Stream.empty();
  @override
  Future<bool> openAppSettings() async => true;
  @override
  Future<bool> openLocationSettings() async => true;
}

class _Bg implements BackgroundPermissionAdapter {
  _Bg(this.answer);
  final BackgroundGrant answer;
  int asked = 0;
  @override
  Future<BackgroundGrant> request() async {
    asked++;
    return answer;
  }
}

void main() {
  Future<(LocationAvailabilityResult, _Bg)> run(
    BackgroundGrant answer, {
    LocationPermission foreground = LocationPermission.whileInUse,
  }) async {
    final geo = _Geo()..permission = foreground;
    final bg = _Bg(answer);
    final c = ProviderContainer(
      overrides: [
        geolocatorAdapterProvider.overrideWithValue(geo),
        backgroundPermissionProvider.overrideWithValue(bg),
      ],
    );
    addTearDown(c.dispose);
    final r = await c
        .read(locationNotifierProvider.notifier)
        .requestBackgroundPermission();
    return (r, bg);
  }

  test('while in use: starting location never asks again (that would ask for '
      'background location without the disclosure)', () async {
    final geo = _Geo();
    await LocationService(geo).ensureAvailable();
    expect(geo.requests, 0);
  });

  test('granted: background access, asked through the system flow', () async {
    final (r, bg) = await run(BackgroundGrant.granted);
    expect(bg.asked, 1);
    expect(r.hasBackgroundAccess, isTrue);
    expect(r.availability, LocationAvailability.ready);
  });

  test('denied once: no background access, settings are NOT opened', () async {
    final (r, _) = await run(BackgroundGrant.denied);
    expect(r.hasBackgroundAccess, isFalse);
    expect(r.availability, LocationAvailability.ready);
  });

  test('permanently denied: the screen is told to open app settings', () async {
    final (r, _) = await run(BackgroundGrant.permanentlyDenied);
    expect(r.hasBackgroundAccess, isFalse);
    expect(r.availability, LocationAvailability.permissionDeniedForever);
  });

  test('foreground not granted: the background request is not made', () async {
    final (r, bg) = await run(
      BackgroundGrant.granted,
      foreground: LocationPermission.deniedForever,
    );
    expect(bg.asked, 0);
    expect(r.availability, LocationAvailability.permissionDeniedForever);
  });
}
