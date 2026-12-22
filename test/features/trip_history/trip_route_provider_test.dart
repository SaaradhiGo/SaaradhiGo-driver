/// Round 5 (Moto G): the Trips tab drew a straight line pickup -> drop.
///
/// The map now draws the trip's own planned road route, else the road route
/// pickup -> drop, else only the two markers.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:saaradhigo_driver/domain/models/trip_model.dart';
import 'package:saaradhigo_driver/features/trip/data/data_sources/directions_remote_data_source.dart';
import 'package:saaradhigo_driver/features/trip/presentation/providers/route_providers.dart';
import 'package:saaradhigo_driver/features/trip_history/presentation/providers/trip_route_provider.dart';

/// Google's documented example: three points.
const _polyline = '_p~iF~ps|U_ulLnnqC_mqNvxq`@';

class _Directions implements DirectionsRemoteDataSource {
  _Directions(this.answer);
  List<LatLng> answer;
  int calls = 0;

  @override
  Future<List<LatLng>> routeBetween(LatLng origin, LatLng destination) async {
    calls++;
    return answer;
  }
}

void main() {
  const pickup = LatLng(17.385, 78.486);
  const drop = LatLng(17.44, 78.35);
  final road = [pickup, const LatLng(17.41, 78.42), drop];

  ProviderContainer containerWith(_Directions d) {
    final c = ProviderContainer(
      overrides: [directionsDataSourceProvider.overrideWithValue(d)],
    );
    addTearDown(c.dispose);
    return c;
  }

  test(
    'the trip\'s own planned route is drawn, with no directions call',
    () async {
      final d = _Directions(road);
      final c = containerWith(d);
      final points = await c.read(
        tripRouteProvider(
          const TripRouteKey(
            tripId: 5,
            planned: _polyline,
            pickup: pickup,
            drop: drop,
          ),
        ).future,
      );
      expect(points, hasLength(3));
      expect(points.first.latitude, closeTo(38.5, 0.001));
      expect(d.calls, 0);
    },
  );

  test(
    'no planned route: the road route pickup -> drop, not a straight line',
    () async {
      final d = _Directions(road);
      final c = containerWith(d);
      final points = await c.read(
        tripRouteProvider(
          const TripRouteKey(tripId: 6, pickup: pickup, drop: drop),
        ).future,
      );
      expect(
        points,
        road,
        reason: 'three road points, not just [pickup, drop]',
      );
      expect(d.calls, 1);
    },
  );

  test('an unreadable planned route falls back to the road route', () async {
    final d = _Directions(road);
    final c = containerWith(d);
    final points = await c.read(
      tripRouteProvider(
        const TripRouteKey(tripId: 7, planned: '!', pickup: pickup, drop: drop),
      ).future,
    );
    expect(points, road);
  });

  test(
    'a route found is cached per trip: reopening costs no request',
    () async {
      final d = _Directions(road);
      final c = containerWith(d);
      const key = TripRouteKey(tripId: 8, pickup: pickup, drop: drop);
      // Hold a listener, as the screen does, then let it go (screen closed).
      final sub = c.listen(tripRouteProvider(key), (_, _) {});
      await c.read(tripRouteProvider(key).future);
      sub.close();
      await pumpEventQueue();
      await c.read(tripRouteProvider(key).future);
      expect(d.calls, 1);
    },
  );

  test('no route and no coordinates: nothing to draw', () async {
    final c = containerWith(_Directions(const []));
    expect(
      await c.read(tripRouteProvider(const TripRouteKey(tripId: 9)).future),
      isEmpty,
    );
    expect(
      await c.read(
        tripRouteProvider(
          const TripRouteKey(tripId: 10, pickup: pickup, drop: drop),
        ).future,
      ),
      isEmpty,
      reason: 'a failed lookup draws no line rather than a false one',
    );
  });

  test('the trip detail carries planned_route_polyline', () {
    final trip = TripModel.fromJson({
      'trip_id': 5,
      'planned_route_polyline': _polyline,
    });
    expect(trip.plannedRoutePolyline, _polyline);
  });
}
