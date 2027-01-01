import 'package:saaradhigo_driver/ui/sg_l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/maps/sg_map.dart';
import 'package:saaradhigo_driver/ui/sg_text.dart';
import '../../../dashboard/presentation/widgets/driver_map.dart'
    show kFallbackMapCenter;
import '../providers/trip_route_provider.dart';

class TripRouteMiniMap extends ConsumerStatefulWidget {
  final int? tripId;
  final double? pickupLat;
  final double? pickupLng;
  final double? destinationLat;
  final double? destinationLng;

  /// The trip's planned road route (encoded polyline), when the API sent one.
  final String? plannedRoute;

  /// The full-screen view: fills its box, and has no expand button.
  final bool expanded;

  const TripRouteMiniMap({
    super.key,
    this.expanded = false,
    this.tripId,
    this.pickupLat,
    this.pickupLng,
    this.destinationLat,
    this.destinationLng,
    this.plannedRoute,
  });

  @override
  ConsumerState<TripRouteMiniMap> createState() => _TripRouteMiniMapState();
}

class _TripRouteMiniMapState extends ConsumerState<TripRouteMiniMap> {
  SgMapController? _mapController;

  LatLng? get _pickupPoint {
    if (widget.pickupLat != null && widget.pickupLng != null) {
      return LatLng(widget.pickupLat!, widget.pickupLng!);
    }
    return null;
  }

  LatLng? get _destinationPoint {
    if (widget.destinationLat != null && widget.destinationLng != null) {
      return LatLng(widget.destinationLat!, widget.destinationLng!);
    }
    return null;
  }

  LatLng get _initialCenter {
    return _pickupPoint ?? _destinationPoint ?? kFallbackMapCenter;
  }

  void _recenter() {
    final points = [?_pickupPoint, ?_destinationPoint];
    if (points.isEmpty) {
      _mapController?.moveTo(kFallbackMapCenter, zoom: 14);
    } else {
      _mapController?.fitPoints(
        points,
        padding: const EdgeInsets.all(AppSpacing.xl),
      );
    }
  }

  void _openFullscreen(BuildContext context) {
    // Above the tab bar; the back gesture and both buttons close it.
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (context) => Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(
            title: Text(
              sgStrings().txRouteMap,
              style: AppTypography.headlineSm.copyWith(
                color: AppColors.onBackground,
              ),
            ),
            leading: IconButton(
              icon: Icon(Icons.close, color: AppColors.onBackground),
              onPressed: () => Navigator.pop(context),
            ),
          ),
          body: TripRouteMiniMap(
            expanded: true,
            tripId: widget.tripId,
            plannedRoute: widget.plannedRoute,
            pickupLat: widget.pickupLat,
            pickupLng: widget.pickupLng,
            destinationLat: widget.destinationLat,
            destinationLng: widget.destinationLng,
          ),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: OutlinedButton.icon(
                key: const Key('map_close'),
                icon: const Icon(Icons.fullscreen_exit),
                label: Text(sgL10n(context).mapClose),
                onPressed: () => Navigator.pop(context),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pickup = _pickupPoint;
    final dest = _destinationPoint;

    // Graceful fallback if coordinates are completely absent
    if (pickup == null && dest == null) {
      return Container(
        width: double.infinity,
        height: 220,
        decoration: BoxDecoration(
          color: AppColors.surfaceContainer,
          border: Border(
            bottom: BorderSide(color: AppColors.outlineVariant, width: 1),
          ),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.map_outlined,
                size: 48,
                color: AppColors.outlineVariant.withValues(alpha: 0.8),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                sgStrings().txRouteCoordinatesUnavailableFor,
                style: AppTypography.bodyMd.copyWith(
                  color: AppColors.onSurfaceVariant,
                  fontSize: SgText.sizeSmall,
                ),
              ),
            ],
          ),
        ),
      );
    }

    // The road route: the trip's own, else pickup -> drop by road. While it
    // loads (or when there is none) only the markers show, never a straight
    // line that only looks like a route.
    final route = ref
        .watch(
          tripRouteProvider(
            TripRouteKey(
              tripId: widget.tripId ?? 0,
              planned: widget.plannedRoute,
              pickup: pickup,
              drop: dest,
            ),
          ),
        )
        .asData
        ?.value;

    final markers = <SgMarker>[
      if (pickup != null)
        SgMarker(
          id: 'pickup',
          point: pickup,
          icon: SgIconMarker(Icons.trip_origin, AppColors.primary, size: 28),
          anchor: const Offset(0.5, 0.5),
          label: sgStrings().offerPickup,
        ),
      if (dest != null)
        SgMarker(
          id: 'drop',
          point: dest,
          icon: SgIconMarker(
            Icons.location_on,
            AppColors.primaryContainer,
            size: 32,
          ),
          label: sgStrings().offerDrop,
        ),
    ];

    return SizedBox(
      height: widget.expanded ? double.infinity : 230,
      child: Stack(
        children: [
          SgMap(
            initialCenter: _initialCenter,
            initialZoom: 14,
            markers: markers,
            polylines: [
              if (route != null && route.length >= 2)
                SgPolyline(
                  id: 'line',
                  points: route,
                  color: AppColors.primary.withValues(alpha: 0.9),
                ),
            ],
            onMapCreated: (c) {
              _mapController = c;
              if (pickup != null && dest != null) _recenter();
            },
          ),
          // Floating Controls: Recenter & Fullscreen
          Positioned(
            right: AppSpacing.margin,
            bottom: AppSpacing.md,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!widget.expanded) ...[
                  FloatingActionButton.small(
                    heroTag: 'map_expand_${pickup?.latitude}_${dest?.latitude}',
                    backgroundColor: AppColors.surfaceContainer.withValues(
                      alpha: 0.9,
                    ),
                    foregroundColor: AppColors.onBackground,
                    elevation: 2,
                    onPressed: () => _openFullscreen(context),
                    child: const Icon(Icons.fullscreen, size: 20),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                FloatingActionButton.small(
                  heroTag: 'map_recenter_${pickup?.latitude}_${dest?.latitude}',
                  backgroundColor: AppColors.surfaceContainer.withValues(
                    alpha: 0.9,
                  ),
                  foregroundColor: AppColors.primaryText,
                  elevation: 2,
                  onPressed: _recenter,
                  child: const Icon(Icons.my_location, size: 18),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
