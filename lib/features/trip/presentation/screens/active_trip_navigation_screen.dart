import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/location/location_providers.dart';
import '../../../../domain/models/trip_model.dart';
import '../../../../core/theme/appearance_controller.dart';
import '../../../../ui/driver_trip_views.dart';
import '../../../../ui/sg_l10n.dart';
import '../../../../ui/sg_tokens.dart';
import '../../../support/presentation/widgets/sos_widgets.dart';
import '../providers/live_eta_provider.dart';
import '../providers/trip_providers.dart';
import '../trip_navigation.dart';
import '../widgets/trip_route_map.dart';
import '../masked_call.dart';

/// State `in_progress` — trip is underway toward the destination.
class ActiveTripNavigationScreen extends ConsumerWidget {
  const ActiveTripNavigationScreen({super.key, required this.trip});

  final TripModel trip;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(tripSessionNotifierProvider);
    final appearance = ref.watch(appearanceControllerProvider);
    final driver = ref.watch(driverPositionProvider);
    // 1 Dec: the server's live minutes (the rider's number), else the quote's.
    final minutes = liveOrPlannedMinutes(
      ref.watch(liveDropEtaProvider),
      trip.id,
      trip.durationMin,
    );
    final pickup = (trip.pickupLat != null && trip.pickupLng != null)
        ? LatLng(trip.pickupLat!, trip.pickupLng!)
        : null;
    final destination =
        (trip.destinationLat != null && trip.destinationLng != null)
        ? LatLng(trip.destinationLat!, trip.destinationLng!)
        : null;
    final fare = trip.riderPayable ?? trip.finalFare ?? trip.estimatedFare;

    return DriverTripScaffold(
      map: TripRouteMap(
        driver: driver,
        pickup: pickup,
        destination: destination,
        focus: destination,
        padding: kTripMapPadding,
      ),
      // The light "Open in Maps" banner (no turn-by-turn data), with chat and
      // SOS beside it; the night chip only when Automatic chose dark.
      top: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: destination == null
                    ? const SizedBox.shrink()
                    : OpenInMapsBanner(
                        onTap: () => openNavigation(context, destination),
                      ),
              ),
              const SizedBox(width: SgSpace.s2),
              TripSafetyActions(tripId: trip.id, riderName: trip.riderName),
            ],
          ),
          if (appearance.mode == AppearanceMode.automatic &&
              appearance.brightness == Brightness.dark) ...[
            const SizedBox(height: SgSpace.s2),
            const NightModeChip(),
          ],
        ],
      ),
      sheet: InTripSheet(
        destination: trip.destinationAddress ?? sgL10n(context).tripDropOnMap,
        riderName: trip.riderName,
        passengerName: trip.passengerName,
        leftLine: distanceTimeLine(
          trip.distanceKm,
          minutes,
          currency: trip.currency,
        ),
        fare: fare == null ? null : exactMoney(fare, currency: trip.currency),
        earning: trip.driverEarning == null
            ? null
            : exactMoney(trip.driverEarning, currency: trip.currency),
        payment: paymentLabel(trip.paymentMethod, sgL10n(context)),
        busy: session.isBusy,
        onComplete: () =>
            ref.read(tripSessionNotifierProvider.notifier).completeRide(),
        onCall: () => callRider(context, ref, trip.id),
      ),
    );
  }
}
