import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../ui/sg_l10n.dart';
import '../../ui/sg_text.dart';
import '../../ui/sg_tokens.dart';
import '../vehicle/presentation/screens/add_vehicle_screen.dart';
import 'fleet_api.dart';
import 'shift_card.dart';

/// The Shift entry in the menu: the same card as on home, with the cash due
/// while a shift is open. Only reachable with an engagement.
class ShiftScreen extends ConsumerWidget {
  const ShiftScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = sgL10n(context);
    final state = ref.watch(fleetShiftProvider);
    return Scaffold(
      backgroundColor: SgColors.bg000,
      appBar: AppBar(title: Text(l.menuShift)),
      body: state.when(
        loading: () =>
            Center(child: CircularProgressIndicator(color: SgColors.gold500)),
        error: (_, _) => const SizedBox.shrink(),
        data: (s) => ListView(
          padding: const EdgeInsets.all(SgSpace.s4),
          children: [
            Text(l.shiftPlannedTitle, style: SgText.title),
            const SizedBox(height: SgSpace.s3),
            ShiftCard(
              state: s,
              onStart: () => context.push('/shift/start'),
              onEnd: () => context.push('/shift/end'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Add my car, except for a driver with an engagement: one engagement rule.
class AddVehicleGate extends ConsumerWidget {
  const AddVehicleGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(fleetShiftProvider);
    return state.when(
      loading: () => Scaffold(
        backgroundColor: SgColors.bg000,
        body: Center(child: CircularProgressIndicator(color: SgColors.gold500)),
      ),
      error: (_, _) => const AddVehicleScreen(),
      data: (s) => s.engaged
          ? Scaffold(
              backgroundColor: SgColors.bg000,
              appBar: AppBar(),
              body: FleetEngagedNotice(fleet: s.fleet),
            )
          : const AddVehicleScreen(),
    );
  }
}
