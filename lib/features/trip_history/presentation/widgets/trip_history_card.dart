import 'package:saaradhigo_driver/ui/sg_l10n.dart';
import '../../../../core/market/market_format.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../domain/models/trip_model.dart';
import 'package:saaradhigo_driver/ui/sg_format.dart';
import 'package:saaradhigo_driver/ui/sg_tokens.dart';
import 'package:saaradhigo_driver/ui/sg_text.dart';

class TripHistoryCard extends StatelessWidget {
  final TripModel trip;
  final VoidCallback onTap;

  const TripHistoryCard({super.key, required this.trip, required this.onTap});

  /// "1 Dec 2026, 10:29 AM IST" (India) or "Nov 14, 2026, 5:55 PM MST" (US),
  /// in the trip's own time zone (the website's format).
  String _formatDate(String? dateStr) {
    if (dateStr == null || dateStr.isEmpty) return sgStrings().txRecentTrip;
    return sgStamp(dateStr, currency: trip.currency, timezone: trip.timezone) ??
        dateStr;
  }

  @override
  Widget build(BuildContext context) {
    final isCompleted = trip.status == TripStatus.completed;
    final isCancelled = trip.status == TripStatus.cancelled;
    final fareText = isCancelled
        ? (sgMoney2(0, currency: trip.currency) ?? '${marketSymbol()}0')
        // India in whole rupees (23 Nov); the trip's own currency, not the market's.
        : (sgMoney2(
                trip.finalFare ?? trip.estimatedFare ?? '0',
                currency: trip.currency,
              ) ??
              '${marketSymbol()}${trip.finalFare ?? trip.estimatedFare ?? '0'}');

    final paymentMethod = (trip.paymentMethod ?? 'DIGITAL').toUpperCase();
    final isCash = paymentMethod.contains('CASH');

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
          border: Border.all(
            color: isCompleted
                ? AppColors.outlineVariant.withValues(alpha: 0.6)
                : AppColors.outlineVariant.withValues(alpha: 0.3),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: SgColors.shadow,
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Row: Date & Rider, Fare & Status Badge
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _formatDate(trip.createdAt),
                        style: AppTypography.labelCaps.copyWith(
                          color: AppColors.onSurfaceVariant,
                          fontSize: SgText.sizeSmall,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.unit),
                      Text(
                        trip.riderName ?? 'Passenger',
                        style: AppTypography.headlineSm.copyWith(
                          color: AppColors.onBackground,
                          fontSize: SgText.sizeTitle,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      fareText,
                      style: AppTypography.dataMono.copyWith(
                        color: isCompleted
                            ? SgColors.ink
                            : AppColors.onSurfaceVariant,
                        fontSize: SgText.sizeTitle,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.unit),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        // 18 Nov: status colours for status (green for done), never a gold-cream pill.
                        color: isCompleted
                            ? SgStatus.okBg
                            : AppColors.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(
                          AppSpacing.radiusPill,
                        ),
                        border: Border.all(
                          color: isCompleted
                              ? SgStatus.okBg
                              : AppColors.outlineVariant,
                        ),
                      ),
                      child: Text(
                        isCompleted
                            ? sgStrings().cmCompleted
                            : (isCancelled
                                  ? sgStrings().cmCancelled
                                  : sgStrings().txInProgress2),
                        style: AppTypography.labelCaps.copyWith(
                          color: isCompleted
                              ? SgStatus.okInk
                              : AppColors.onSurfaceVariant,
                          fontSize: SgText.sizeSmall,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),

            // Cancellation Reason note (if cancelled and present)
            if (isCancelled &&
                trip.cancellationReason != null &&
                trip.cancellationReason!.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Icon(Icons.info_outline, size: 14, color: AppColors.error),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      trip.cancellationReason!,
                      style: AppTypography.labelCaps.copyWith(
                        color: AppColors.error,
                        fontSize: SgText.sizeSmall,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ],

            const SizedBox(height: AppSpacing.md),

            // Route Breakdown (Pickup & Dropoff)
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Timeline graphic
                Column(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.surface, width: 2),
                      ),
                    ),
                    Container(
                      width: 2,
                      height: 36,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            AppColors.primaryText,
                            AppColors.outlineVariant,
                          ],
                        ),
                      ),
                    ),
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: AppColors.outlineVariant,
                        borderRadius: BorderRadius.circular(2),
                        border: Border.all(color: AppColors.surface, width: 2),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: AppSpacing.md),
                // Addresses
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        trip.pickupAddress ?? sgStrings().txPickupLocation,
                        style: AppTypography.bodyMd.copyWith(
                          color: AppColors.onBackground,
                          fontSize: SgText.sizeSmall,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 18),
                      Text(
                        trip.destinationAddress ??
                            sgStrings().txDestinationLocation,
                        style: AppTypography.bodyMd.copyWith(
                          color: AppColors.onSurfaceVariant,
                          fontSize: SgText.sizeSmall,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: AppSpacing.md),
            Divider(color: AppColors.outlineVariant, height: 1),
            const SizedBox(height: AppSpacing.sm),

            // Footer Row: Distance, Duration, Payment Type. Wraps at large text sizes (23 Dec: it
            // overflowed at 360 dp with text at 130%).
            // Full width, so spaceBetween puts the payment type at the right edge.
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                runSpacing: AppSpacing.unit,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.route_outlined,
                        size: 16,
                        color: AppColors.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        trip.distanceKm != null
                            ? sgDistance(
                                trip.distanceKm!,
                                currency: trip.currency,
                              )
                            : '-- ${sgDistanceUnit(currency: trip.currency)}',
                        style: AppTypography.bodyMd.copyWith(
                          color: AppColors.onSurfaceVariant,
                          fontSize: SgText.sizeSmall,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Icon(
                        Icons.schedule_outlined,
                        size: 16,
                        color: AppColors.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        trip.durationMin != null
                            ? '${trip.durationMin!.round()}m'
                            : '--',
                        style: AppTypography.bodyMd.copyWith(
                          color: AppColors.onSurfaceVariant,
                          fontSize: SgText.sizeSmall,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isCash
                            ? Icons.account_balance_wallet_outlined
                            : Icons.contactless_outlined,
                        size: 16,
                        color: AppColors.primaryText,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        sgPaymentLabel(trip.paymentMethod),
                        style: AppTypography.bodyMd.copyWith(
                          color: AppColors.onSurfaceVariant,
                          fontSize: SgText.sizeSmall,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
