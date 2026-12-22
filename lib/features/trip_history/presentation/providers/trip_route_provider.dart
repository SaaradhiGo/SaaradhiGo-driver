import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/network/polyline_codec.dart';
import '../../../../core/utils/app_logger.dart';
import '../../../trip/presentation/providers/route_providers.dart';

/// What the Trips-tab map needs to draw ONE trip's road route.
///
/// THE FAILURE THIS CLOSES (round 5, Moto G)
/// The trip details map drew a straight line from pickup to drop. The line is
/// now the trip's own planned route when the trip detail API returned one
/// (`planned_route_polyline`), else the road route from pickup to drop (the
/// same directions call the live trip screen uses). When neither is available
/// the map shows the two markers and no line: a straight line looks like a
/// route and is not one.
class TripRouteKey {
  const TripRouteKey({
    required this.tripId,
    this.planned,
    this.pickup,
    this.drop,
  });

  final int tripId;

  /// The server's encoded polyline for the trip, if it sent one.
  final String? planned;
  final LatLng? pickup;
  final LatLng? drop;

  @override
  bool operator ==(Object other) =>
      other is TripRouteKey &&
      other.tripId == tripId &&
      other.planned == planned &&
      other.pickup == pickup &&
      other.drop == drop;

  @override
  int get hashCode => Object.hash(tripId, planned, pickup, drop);
}

/// The road geometry for a trip, cached for the session once found (a finished
/// trip's route never changes, so reopening it costs nothing).
final tripRouteProvider = FutureProvider.family<List<LatLng>, TripRouteKey>((
  ref,
  key,
) async {
  final planned = key.planned;
  if (planned != null && planned.isNotEmpty) {
    try {
      final points = decodePolyline(planned);
      if (points.length >= 2) {
        ref.keepAlive();
        return points;
      }
    } catch (e) {
      AppLogger.w('Planned route could not be decoded for trip ${key.tripId}');
    }
  }
  final pickup = key.pickup;
  final drop = key.drop;
  if (pickup == null || drop == null) return const [];
  final points = await ref
      .watch(directionsDataSourceProvider)
      .routeBetween(pickup, drop);
  // An empty answer (no route, a failed call) is not kept, so reopening asks
  // again.
  if (points.isNotEmpty) ref.keepAlive();
  return points;
});
