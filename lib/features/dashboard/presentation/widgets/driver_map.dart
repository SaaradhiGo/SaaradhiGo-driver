import '../../../../ui/sg_l10n.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/maps/sg_map.dart';
import '../../../../core/market/market_config_store.dart';
import '../../../../ui/sg_tokens.dart';

/// Fallback centre used until the first fix lands (Hyderabad — the launch city
/// used throughout the backend docs' sample payloads).
const LatLng kFallbackMapCenter = LatLng(17.3850, 78.4867);

/// Boise, Idaho: the centre of the Treasure Valley market, used for a US driver
/// until the first fix (never Hyderabad).
const LatLng kUsFallbackMapCenter = LatLng(43.6150, -116.2023);

/// Where the home map opens before a fix is known: the market's first city
/// centre when the server names one, else Boise for a US driver; India keeps
/// [kFallbackMapCenter].
LatLng marketFallbackCenter() {
  final market = MarketConfigStore.instance.current;
  if (market.countryCode != 'US') return kFallbackMapCenter;
  for (final c in market.cities) {
    if (c.center != null) return c.center!;
  }
  return kUsFallbackMapCenter;
}

const double kDefaultMapZoom = 15.0;

/// Full-bleed dark map with the driver as a green circle.
///
/// Google Maps with the SaaradhiGo dark style (owner decision D1). It used to
/// push OpenStreetMap's light raster tiles through a colour matrix to fake a
/// dark map, which the OSM tile usage policy does not allow for an app like
/// this.
///
/// The marker points along [heading] (a flat, rotated navigation arrow) and
/// greys out while the fix is stale. Google Maps draws markers as bitmaps, so
/// the animated pulse ring the old widget had is not carried over.
class DriverMap extends StatelessWidget {
  const DriverMap({
    super.key,
    required this.position,
    this.onMapCreated,
    this.onCameraMove,
    this.heading,
    this.pulsing = true,
    this.weakSignal = false,
  });

  /// Null before the first fix — the map still renders, centred on
  /// [marketFallbackCenter], without a driver marker.
  final LatLng? position;

  final ValueChanged<SgMapController>? onMapCreated;

  /// Reports camera movement so the parent can tell a driver's gesture from
  /// a programmatic recentre.
  final ValueChanged<SgCamera>? onCameraMove;

  final double? heading;
  final bool pulsing;
  final bool weakSignal;

  @override
  Widget build(BuildContext context) {
    final h = heading;
    final pointing = h != null && h.isFinite && h >= 0;
    return SgMap(
      initialCenter: position ?? marketFallbackCenter(),
      initialZoom: kDefaultMapZoom,
      onMapCreated: onMapCreated,
      onCameraMove: onCameraMove,
      markers: [
        if (position != null)
          SgMarker(
            id: 'me',
            point: position!,
            icon: SgIconMarker(
              pointing ? Icons.navigation_rounded : Icons.circle,
              weakSignal ? SgColors.inkSubtle : SgColors.pickup,
              size: pointing ? 36 : 20,
            ),
            anchor: const Offset(0.5, 0.5),
            rotation: pointing ? h : 0,
            label: sgStrings().mapYou,
          ),
      ],
    );
  }
}
