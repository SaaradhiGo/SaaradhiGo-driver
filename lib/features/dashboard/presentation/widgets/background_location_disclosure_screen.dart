import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:saaradhigo_driver/ui/sg_l10n.dart';
import 'package:saaradhigo_driver/ui/sg_text.dart';

import '../../../../core/location/location_providers.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../shared/widgets/buttons.dart';

/// Google Play's prominent disclosure for background location.
///
/// A full screen, shown BEFORE the system "Allow all the time" request, and
/// the only path to that request (`requestBackgroundPermission` has no other
/// caller). It says what is collected (location in the background), why
/// (dispatch and trip safety), when (only while online) and that it is not
/// used for ads, then offers Accept or Not now. Play rejects the background
/// location declaration without it. Hindi and Telugu are drafts that need
/// native review (see lib/l10n/needs_native_review.txt).
class BackgroundLocationDisclosureScreen extends ConsumerWidget {
  const BackgroundLocationDisclosureScreen({
    super.key,
    this.onGranted,
    this.onDismiss,
    @visibleForTesting this.requestOverride,
  });

  final VoidCallback? onGranted;
  final VoidCallback? onDismiss;

  /// Test seam: replaces the OS permission request. Returns true when the
  /// background permission was granted.
  final Future<bool> Function()? requestOverride;

  static Future<void> show(
    BuildContext context, {
    VoidCallback? onGranted,
    VoidCallback? onDismiss,
  }) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => BackgroundLocationDisclosureScreen(
          onGranted: onGranted,
          onDismiss: onDismiss,
        ),
      ),
    );
  }

  Future<void> _accept(BuildContext context, WidgetRef ref) async {
    final navigator = Navigator.of(context);
    navigator.pop();
    if (requestOverride != null) {
      await requestOverride!();
      onGranted?.call();
      return;
    }
    final notifier = ref.read(locationNotifierProvider.notifier);
    final result = await notifier.requestBackgroundPermission();
    // The system request opens the location permission page itself. Only a
    // request the system will no longer show falls back to the app's settings.
    if (!result.hasBackgroundAccess &&
        result.availability == LocationAvailability.permissionDeniedForever) {
      await notifier.openAppSettings();
    }
    onGranted?.call();
  }

  void _notNow(BuildContext context) {
    Navigator.of(context).pop();
    onDismiss?.call();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = sgL10n(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _notNow(context);
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.lg,
                    AppSpacing.lg,
                    AppSpacing.sm,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (MediaQuery.sizeOf(context).height >= 720)
                        Center(
                          child: Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              color: AppColors.surfaceContainer,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: AppColors.primary.withValues(alpha: 0.3),
                                width: 2,
                              ),
                            ),
                            child: Icon(
                              Icons.location_on,
                              color: AppColors.primaryText,
                              size: 28,
                            ),
                          ),
                        ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        l.bgLocTitle,
                        key: const Key('bg_location_title'),
                        style: AppTypography.headlineMd.copyWith(
                          color: AppColors.onBackground,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      _point(Icons.my_location, l.bgLocWhat),
                      const SizedBox(height: AppSpacing.sm),
                      _point(Icons.local_taxi, l.bgLocWhy),
                      const SizedBox(height: AppSpacing.sm),
                      _point(Icons.toggle_on, l.bgLocWhen),
                      const SizedBox(height: AppSpacing.sm),
                      _point(Icons.block, l.bgLocNoAds),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.sm,
                  AppSpacing.lg,
                  AppSpacing.lg,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      l.bgLocNext,
                      style: AppTypography.bodyMd.copyWith(
                        color: AppColors.onSurfaceVariant,
                        fontSize: SgText.sizeSmall,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    PrimaryButton(
                      key: const Key('bg_location_accept'),
                      text: l.bgLocAccept,
                      onPressed: () => _accept(context, ref),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    SecondaryButton(
                      key: const Key('bg_location_not_now'),
                      text: l.bgLocNotNow,
                      onPressed: () => _notNow(context),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _point(IconData icon, String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: AppColors.primaryText, size: 22),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Text(
            text,
            style: AppTypography.bodyMd.copyWith(
              color: AppColors.onBackground,
              height: 1.4,
            ),
          ),
        ),
      ],
    );
  }
}
