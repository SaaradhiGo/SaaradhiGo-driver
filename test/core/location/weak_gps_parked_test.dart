// A parked driver (phone not moving) never passes the stream's distance
// filter, so only the cached fix arrives. That fix must count as healthy when
// it is recent and accurate; stale, inaccurate or missing fixes stay weak.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:saaradhigo_driver/core/location/background_permission.dart';
import 'package:saaradhigo_driver/core/location/geolocator_adapter.dart';
import 'package:saaradhigo_driver/core/location/location_notifier.dart';
import 'package:saaradhigo_driver/core/location/location_providers.dart';

class _Grants implements BackgroundPermissionAdapter {
  @override
  Future<BackgroundGrant> request() async => BackgroundGrant.granted;
}

class _Geo implements GeolocatorAdapter {
  Position? cached;
  Position? current;
  final positions = StreamController<Position>.broadcast();
  final statuses = StreamController<ServiceStatus>.broadcast();

  @override
  Future<bool> isLocationServiceEnabled() async => true;
  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.always;
  @override
  Future<LocationPermission> requestPermission() async =>
      LocationPermission.always;
  @override
  Stream<Position> getPositionStream(LocationSettings settings) =>
      positions.stream;
  @override
  Stream<ServiceStatus> getServiceStatusStream() => statuses.stream;
  @override
  Future<Position> getCurrentPosition(LocationSettings settings) async =>
      current ?? (throw StateError('no fix'));
  @override
  Future<Position?> getLastKnownPosition() async => cached;
  @override
  Future<bool> openAppSettings() async => true;
  @override
  Future<bool> openLocationSettings() async => true;
}

Position _fix({
  Duration age = Duration.zero,
  double accuracy = 8,
  bool hasAccuracy = true,
}) => Position(
  latitude: 16.5,
  longitude: 80.6,
  timestamp: DateTime.now().subtract(age),
  accuracy: accuracy,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
  hasAccuracy: hasAccuracy,
);

void main() {
  late _Geo geo;
  late ProviderContainer container;

  setUp(() {
    geo = _Geo();
    container = ProviderContainer(
      overrides: [
        geolocatorAdapterProvider.overrideWithValue(geo),
        backgroundPermissionProvider.overrideWithValue(_Grants()),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await geo.positions.close();
      await geo.statuses.close();
    });
  });

  Future<bool> weakAfterStart() async {
    await container.read(locationNotifierProvider.notifier).start();
    return container.read(weakGpsProvider);
  }

  test('stationary, fresh, accurate cached fix: no weak banner', () async {
    geo.cached = _fix(age: const Duration(seconds: 20));
    expect(await weakAfterStart(), isFalse);
  });

  test('stale cached fix: weak', () async {
    geo.cached = _fix(age: const Duration(minutes: 10));
    expect(await weakAfterStart(), isTrue);
  });

  test('inaccurate cached fix: weak', () async {
    geo.cached = _fix(accuracy: 400);
    expect(await weakAfterStart(), isTrue);
  });

  test('cached fix without accuracy: weak', () async {
    geo.cached = _fix(hasAccuracy: false);
    expect(await weakAfterStart(), isTrue);
  });

  test(
    'no fix at all: no position, no banner state but not tracking',
    () async {
      await container.read(locationNotifierProvider.notifier).start();
      expect(container.read(locationNotifierProvider).positionOrNull, isNull);
    },
  );

  test('isWeakFix judges age and accuracy', () {
    expect(LocationNotifier.isWeakFix(_fix()), isFalse);
    expect(
      LocationNotifier.isWeakFix(_fix(age: const Duration(minutes: 3))),
      isTrue,
    );
    expect(LocationNotifier.isWeakFix(_fix(accuracy: 101)), isTrue);
  });
}
