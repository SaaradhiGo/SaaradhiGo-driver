import '../../../../ui/sg_l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/location/location_providers.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../providers/support_providers.dart';
import '../../../../ui/sg_tokens.dart';
import '../../../../ui/sg_widgets.dart';
import 'hold_to_send.dart';
import '../../../../ui/sg_banner.dart';

/// Raises an SOS alert at the driver's last known coordinates.
///
/// Shared by the floating SOS button on the trip screens and the big SOS card
/// on the Safety Center. [tripId] is supplied when an active trip exists so the
/// alert is associated with it (`POST /sos/`); otherwise a standalone alert is
/// raised.
Future<void> triggerSos(
  BuildContext context,
  WidgetRef ref, {
  int? tripId,
}) async {
  final position = ref.read(driverPositionProvider);
  if (position == null) {
    showSgBanner(context, sgStrings().txYourLocationIsUnavailable);
    return;
  }
  // Taken before the wait: the trip screen (and this button) may change.
  final navigator = Navigator.of(context, rootNavigator: true);
  final banner = sgBannerOf(context);
  final notifier = ref.read(sosNotifierProvider.notifier);
  final container = ProviderScope.containerOf(context, listen: false);
  await notifier.raiseSos(
    tripId: tripId,
    latitude: position.latitude,
    longitude: position.longitude,
  );
  if (!navigator.mounted) return;
  final state = container.read(sosNotifierProvider);
  final error = state.errorMessage;
  final message = error ?? state.confirmationMessage;
  if (message == null) return;
  notifier
    ..acknowledgeError()
    ..clearConfirmation();
  // A dialog, not a banner: the driver must see that it went (or did not).
  final mistake = await showDialog<bool>(
    context: navigator.context,
    builder: (dialog) => AlertDialog(
      key: const Key('sos_result_dialog'),
      backgroundColor: SgColors.bg100,
      content: Text(message, style: TextStyle(color: SgColors.ink)),
      actions: [
        if (error == null && state.lastAlertId != null)
          TextButton(
            key: const Key('sos_mistake'),
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(sgStrings().sosMistake),
          ),
        TextButton(
          key: const Key('sos_ok'),
          onPressed: () => Navigator.pop(dialog, false),
          child: Text(MaterialLocalizations.of(dialog).okButtonLabel),
        ),
      ],
    ),
  );
  if (mistake != true) return;
  await notifier.reportMistake();
  final after = container.read(sosNotifierProvider);
  final result = after.errorMessage ?? after.confirmationMessage;
  notifier
    ..acknowledgeError()
    ..clearConfirmation();
  if (result != null) banner(result);
}

/// Banners for the emergency contact (saved, or why not). An SOS's own result
/// is shown by [triggerSos].
class SosFeedbackListener extends ConsumerWidget {
  const SosFeedbackListener({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(sosNotifierProvider, (previous, next) {
      // The end of an SOS or of a mistake report: triggerSos shows those.
      if ((previous?.isRaising ?? false) ||
          (previous?.isReportingMistake ?? false) ||
          previous?.errorMessage != null ||
          previous?.confirmationMessage != null) {
        return;
      }
      final banner = sgBannerOf(context);
      final error = next.errorMessage;
      if (error != null) {
        banner(error);
        ref.read(sosNotifierProvider.notifier).acknowledgeError();
        return;
      }
      final saved = next.contactSavedMessage;
      if (saved != null && saved != previous?.contactSavedMessage) {
        banner(saved);
        ref.read(sosNotifierProvider.notifier).clearConfirmation();
      }
    });
    return const SizedBox.shrink();
  }
}

/// Compact circular SOS button used as a floating affordance on trip screens.
/// Hold for 2 seconds to send (D4); a tap does nothing.
class TripSosButton extends ConsumerWidget {
  const TripSosButton({super.key, this.tripId, this.size = 48});

  /// Active trip id to attach the alert to, when the button is shown mid-trip.
  final int? tripId;

  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(sosNotifierProvider);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        HoldToSend(
          key: const Key('trip_sos_hold'),
          semanticLabel: sgStrings().sosAlertLabel,
          circular: true,
          enabled: !state.isRaising,
          onConfirmed: () => triggerSos(context, ref, tripId: tripId),
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              // Flat danger fill: no gradients or glows on mobile.
              color: AppColors.error,
            ),
            child: state.isRaising
                ? Padding(
                    padding: EdgeInsets.all(12),
                    child: CircularProgressIndicator(
                      color: AppColors.onError,
                      strokeWidth: 2,
                    ),
                  )
                : Icon(Icons.sos, color: AppColors.onError, size: 22),
          ),
        ),
        const SosFeedbackListener(),
      ],
    );
  }
}

/// Compact circular chat button that opens the live passenger chat.
class TripChatButton extends ConsumerWidget {
  const TripChatButton({
    super.key,
    required this.tripId,
    this.riderName,
    this.size = 48,
  });

  final int tripId;
  final String? riderName;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = riderName?.trim();
    final iconSize = size < 44 ? 18.0 : 22.0;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () => context.push(
          '/trip-chat/$tripId'
          '${(name == null || name.isEmpty) ? '' : '?riderName=${Uri.encodeQueryComponent(name)}'}',
        ),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: SgColors.bg100,
            border: Border.all(color: SgColors.goldLine),
          ),
          child: Center(
            child: SgIcon(SgIcons.message, size: iconSize, color: SgColors.ink),
          ),
        ),
      ),
    );
  }
}

/// Top-right action cluster (chat + SOS) layered over trip map screens.
class TripSafetyActions extends ConsumerWidget {
  const TripSafetyActions({
    super.key,
    required this.tripId,
    this.riderName,
    this.size = 48,
  });

  final int tripId;
  final String? riderName;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        TripChatButton(tripId: tripId, riderName: riderName, size: size),
        const SizedBox(width: AppSpacing.sm),
        TripSosButton(tripId: tripId, size: size),
      ],
    );
  }
}
