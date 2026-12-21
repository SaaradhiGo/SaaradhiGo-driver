import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import 'package:saaradhigo_driver/ui/sg_layout.dart';
import 'package:saaradhigo_driver/ui/sg_text.dart';

/// The one gold button on a screen: flat gold, black label (design system).
class PrimaryButton extends StatelessWidget {
  final String text;
  final VoidCallback? onPressed;
  final bool isLoading;

  /// Minimum height; the layout's primary-action height when null.
  final double? height;

  const PrimaryButton({
    super.key,
    required this.text,
    required this.onPressed,
    this.isLoading = false,
    this.height,
  });

  @override
  Widget build(BuildContext context) {
    final isEnabled = onPressed != null && !isLoading;
    return ElevatedButton(
      onPressed: isLoading ? null : onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.darkText,
        disabledBackgroundColor: AppColors.surfaceContainerHigh,
        disabledForegroundColor: AppColors.secondaryGray,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        ),
        minimumSize: Size.fromHeight(height ?? SgLayout.current.primaryAction),
        textStyle: AppTypography.bodyMd.copyWith(
          fontSize: SgText.sizeBody,
          fontWeight: FontWeight.w600,
        ),
      ),
      child: isLoading
          ? SizedBox(
              height: 22,
              width: 22,
              child: CircularProgressIndicator(
                color: AppColors.secondaryGray,
                strokeWidth: 2,
              ),
            )
          : Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: isEnabled ? AppColors.darkText : AppColors.secondaryGray,
              ),
            ),
    );
  }
}

/// A quiet outlined action beside the gold one.
class SecondaryButton extends StatelessWidget {
  final String text;
  final VoidCallback? onPressed;

  const SecondaryButton({
    super.key,
    required this.text,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.onBackground,
        side: BorderSide(color: AppColors.outline),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        ),
        minimumSize: Size.fromHeight(SgLayout.current.primaryAction),
        textStyle: AppTypography.bodyMd.copyWith(
          fontSize: SgText.sizeBody,
          fontWeight: FontWeight.w600,
        ),
      ),
      child: Text(text, textAlign: TextAlign.center),
    );
  }
}

class GhostButton extends StatelessWidget {
  final String text;
  final VoidCallback? onPressed;

  const GhostButton({super.key, required this.text, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: AppColors.onSurfaceVariant,
        minimumSize: Size.fromHeight(SgLayout.current.touch),
        textStyle: AppTypography.bodyMd.copyWith(fontWeight: FontWeight.w600),
      ),
      child: Text(text),
    );
  }
}
