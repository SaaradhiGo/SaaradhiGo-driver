import 'package:flutter/material.dart';

import '../../../../core/notifications/offer_alert.dart';
import '../../../../core/storage/local_storage_service.dart';
import '../../../../core/utils/app_logger.dart';
import '../../../../ui/sg_l10n.dart';
import '../../../../ui/sg_text.dart';
import '../../../../ui/sg_tokens.dart';

/// After sign-in: tells the driver, in a few words, why the app wants
/// notifications and full-screen alerts, then asks.
///
/// A ride request must reach a locked phone and ring like a call. That needs
/// notifications (Android 13+ asks with a system prompt) and, on Android 14+,
/// the "full screen notifications" switch, which only Settings can turn on, so
/// the driver is sent there. Asked once per sign-in, and only when something
/// is actually missing.
Future<void> askOfferPermissions(
  BuildContext context, {
  required Future<void> Function() requestNotifications,
  OfferAlert alert = const OfferAlert(),
}) async {
  if (LocalStorageService.offerPermissionsExplained()) return;
  final state = await alert.permissions();
  if (state.allGranted || !context.mounted) return;

  final l = sgL10n(context);
  final agreed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      key: const Key('offer_permission_dialog'),
      backgroundColor: SgColors.bg100,
      title: Text(l.offerPermTitle, style: SgText.title),
      content: Text(l.offerPermBody, style: SgText.body),
      actions: [
        TextButton(
          key: const Key('offer_permission_later'),
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(l.offerPermLater),
        ),
        TextButton(
          key: const Key('offer_permission_allow'),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(l.offerPermAllow),
        ),
      ],
    ),
  );
  await LocalStorageService.setOfferPermissionsExplained();
  if (agreed != true) return;

  try {
    if (!state.notifications) {
      await requestNotifications();
      final after = await alert.permissions();
      // The system prompt can only be shown so many times; after that the
      // driver has to switch notifications on in Settings.
      if (!after.notifications) await alert.openNotificationSettings();
    }
    if (!state.fullScreen) {
      if (context.mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(sgL10n(context).offerPermFullScreenHelp),
            backgroundColor: SgColors.bg200,
          ),
        );
      }
      await alert.openFullScreenSettings();
    }
  } catch (e) {
    AppLogger.w('Could not finish asking for offer permissions: $e');
  }
}
