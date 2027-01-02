import 'package:flutter/material.dart';

import '../../core/market/market_config_store.dart';
import '../../ui/sg_l10n.dart';
import '../../ui/sg_text.dart';
import '../../ui/sg_tokens.dart';
import 'fleet_api.dart';

/// The home sheet's shift card for a driver with an engagement: no shift, the
/// planned shift with Start shift, or the open shift with End shift.
class ShiftCard extends StatelessWidget {
  const ShiftCard({
    super.key,
    required this.state,
    required this.onStart,
    required this.onEnd,
  });

  final FleetState state;
  final VoidCallback onStart;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) {
    final l = sgL10n(context);
    final open = state.activeShift;
    final planned = state.plannedShift;
    final shift = open ?? planned;
    Widget body;
    if (shift == null) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l.shiftNoneTitle,
            key: const Key('shift_none'),
            style: SgText.body.copyWith(
              color: SgNoir.ink,
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(
            l.shiftNoneBody,
            style: SgText.small.copyWith(color: SgNoir.inkMuted),
          ),
        ],
      );
    } else {
      final fleet = shift.fleetName.isNotEmpty ? shift.fleetName : state.fleet;
      final times = shiftTimeParts(shift.plannedStart, shift.plannedEnd);
      final lines = [
        shift.vehicle.title,
        fuelTypeLabel(
          l,
          shift.vehicle.fuelType,
          us: MarketConfigStore.instance.current.distanceUnit == 'mi',
        ),
        if (fleet.isNotEmpty) l.shiftWithFleet(fleet),
        if (!shift.active) l.shiftTimes(times.start, times.end),
      ].where((s) => s.isNotEmpty).join(' · ');
      body = Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  shift.active
                      ? l.shiftOnShift(shift.vehicle.plate)
                      : shift.vehicle.plate,
                  key: Key(shift.active ? 'shift_active' : 'shift_planned'),
                  style: SgText.body.copyWith(
                    color: SgNoir.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                // Wraps rather than cutting off the shift's times.
                Text(
                  lines,
                  style: SgText.small.copyWith(color: SgNoir.inkMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: SgSpace.s3),
          _ShiftButton(
            key: Key(shift.active ? 'shift_end' : 'shift_start'),
            label: shift.active ? l.shiftEnd : l.shiftStart,
            primary: !shift.active,
            onTap: shift.active ? onEnd : onStart,
          ),
        ],
      );
    }
    return Container(
      key: const Key('shift_card'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: SgNoir.tile,
        borderRadius: BorderRadius.circular(12),
      ),
      child: body,
    );
  }
}

class _ShiftButton extends StatelessWidget {
  const _ShiftButton({
    super.key,
    required this.label,
    required this.primary,
    required this.onTap,
  });

  final String label;
  final bool primary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: primary ? SgNoir.amber : SgNoir.sheet,
    borderRadius: BorderRadius.circular(10),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        constraints: const BoxConstraints(minHeight: 44, minWidth: 96),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: primary
            ? null
            : BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: SgNoir.line),
              ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: SgText.small.copyWith(
            fontWeight: FontWeight.w600,
            color: primary ? SgNoir.onAmber : SgNoir.ink,
          ),
        ),
      ),
    ),
  );
}

/// Shown in place of Add my car to a driver who drives for a fleet.
class FleetEngagedNotice extends StatelessWidget {
  const FleetEngagedNotice({super.key, required this.fleet});
  final String fleet;

  @override
  Widget build(BuildContext context) {
    final l = sgL10n(context);
    final named = fleet.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.all(SgSpace.s5),
      child: Center(
        child: Text(
          named
              ? l.shiftCarFromFleet(fleet)
              : l.shiftOneEngagement(l.shiftYourFleet),
          key: const Key('fleet_engaged_notice'),
          textAlign: TextAlign.center,
          style: SgText.body,
        ),
      ),
    );
  }
}
