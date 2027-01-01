import 'package:saaradhigo_driver/ui/sg_l10n.dart';
import '../../../../core/market/market_format.dart';
import '../../../earnings/presentation/earnings_display.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../domain/models/trip_model.dart';
import '../providers/trip_history_providers.dart';
import '../../../../ui/driver_trip_views.dart' show RidingLine;
import '../widgets/driver_trip_money.dart';
import '../widgets/trip_route_mini_map.dart';
import 'receipt_viewer_screen.dart';
import 'package:saaradhigo_driver/ui/sg_format.dart';
import 'package:saaradhigo_driver/ui/sg_text.dart';

class TripDetailsScreen extends ConsumerStatefulWidget {
  final int tripId;

  const TripDetailsScreen({super.key, required this.tripId});

  @override
  ConsumerState<TripDetailsScreen> createState() => _TripDetailsScreenState();
}

class _TripDetailsScreenState extends ConsumerState<TripDetailsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(tripDetailsNotifierProvider.notifier).loadTrip(widget.tripId);
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(tripDetailsNotifierProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: AppColors.primaryText),
          onPressed: () => context.pop(),
        ),
        title: Text(
          sgStrings().txTripDetails,
          style: AppTypography.headlineSm.copyWith(
            color: AppColors.primaryText,
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Builder(
          builder: (context) {
            if (state.isLoading) {
              return Center(
                child: CircularProgressIndicator(color: AppColors.primaryText),
              );
            }

            if (state.hasError || state.trip == null) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.margin),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.error_outline,
                        size: 48,
                        color: AppColors.error,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        state.errorMessage ?? sgStrings().txFailedToLoadTrip3,
                        style: AppTypography.bodyLg.copyWith(
                          color: AppColors.onBackground,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: AppColors.darkText,
                        ),
                        onPressed: () {
                          ref
                              .read(tripDetailsNotifierProvider.notifier)
                              .loadTrip(widget.tripId);
                        },
                        child: Text(sgStrings().cmRetry),
                      ),
                    ],
                  ),
                ),
              );
            }

            final trip = state.trip!;
            final isCancelled = trip.status == TripStatus.cancelled;

            return ListView(
              padding: EdgeInsets.zero,
              children: [
                // Route Map Section
                TripRouteMiniMap(
                  tripId: trip.id,
                  plannedRoute: trip.plannedRoutePolyline,
                  pickupLat: trip.pickupLat,
                  pickupLng: trip.pickupLng,
                  destinationLat: trip.destinationLat,
                  destinationLng: trip.destinationLng,
                ),

                Padding(
                  padding: const EdgeInsets.all(AppSpacing.margin),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Passenger Info Card
                      _buildPassengerCard(trip),
                      const SizedBox(height: AppSpacing.md),

                      // Route Addresses
                      _buildRouteCard(trip),
                      const SizedBox(height: AppSpacing.md),

                      // Quick Stats Grid
                      _buildQuickStats(trip),
                      const SizedBox(height: AppSpacing.md),

                      // Cancellation Banner if cancelled
                      if (isCancelled) ...[
                        _buildCancellationBanner(trip),
                        const SizedBox(height: AppSpacing.md),
                      ],

                      // 1 Dec: the website's money lines (GET /driver/trips/<id>/);
                      // the old breakdown only while they load or if they fail.
                      if (isCancelled)
                        _buildFinancialBreakdown(trip, isCancelled)
                      else
                        DriverTripMoney(
                          tripId: widget.tripId,
                          fallback: _buildFinancialBreakdown(trip, isCancelled),
                        ),
                      const SizedBox(height: AppSpacing.md),

                      // Rating Section (Hidden on Cancelled Rides)
                      if (!isCancelled) ...[
                        _buildRatingSection(trip),
                        const SizedBox(height: AppSpacing.md),
                      ],

                      if (trip.status == TripStatus.completed) ...[
                        OutlinedButton.icon(
                          key: const Key('trip_receipt_action'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.primaryText,
                            side: BorderSide(color: AppColors.primaryText),
                            padding: const EdgeInsets.symmetric(
                              vertical: AppSpacing.md,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                AppSpacing.radiusMd,
                              ),
                            ),
                          ),
                          icon: const Icon(
                            Icons.receipt_long_outlined,
                            size: 20,
                          ),
                          label: Text(sgL10n(context).receiptAction),
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  ReceiptViewerScreen(tripId: widget.tripId),
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                      ],

                      // The trip's chat, read-only once the trip is over.
                      if (trip.status == TripStatus.completed ||
                          trip.status == TripStatus.cancelled) ...[
                        OutlinedButton.icon(
                          key: const Key('trip_chat_action'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.primaryText,
                            side: BorderSide(color: AppColors.primaryText),
                            padding: const EdgeInsets.symmetric(
                              vertical: AppSpacing.md,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                AppSpacing.radiusMd,
                              ),
                            ),
                          ),
                          icon: const Icon(Icons.chat_bubble_outline, size: 20),
                          label: Text(sgL10n(context).tripChatAction),
                          onPressed: () =>
                              context.push('/trip-chat/${trip.id}'),
                        ),
                        const SizedBox(height: AppSpacing.md),
                      ],

                      // Support Help Action
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.primaryText,
                          side: BorderSide(color: AppColors.primaryText),
                          padding: const EdgeInsets.symmetric(
                            vertical: AppSpacing.md,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              AppSpacing.radiusMd,
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.help_outline, size: 20),
                        label: Text(
                          sgStrings().txNeedHelpWithThis,
                          style: AppTypography.bodyMd.copyWith(
                            color: AppColors.primaryText,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onPressed: () => context.push('/support'),
                      ),
                      SizedBox(
                        height:
                            AppSpacing.xl +
                            MediaQuery.paddingOf(context).bottom,
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildPassengerCard(TripModel trip) {
    final riderName = trip.riderName ?? 'Passenger';
    final riderInitial = riderName.isNotEmpty
        ? riderName[0].toUpperCase()
        : 'P';
    final riderRating = trip.riderRating != null
        ? trip.riderRating!.toStringAsFixed(1)
        : '4.9';

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(
          color: AppColors.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 28,
            backgroundColor: AppColors.primaryContainer,
            child: Text(
              riderInitial,
              style: AppTypography.headlineSm.copyWith(
                color: AppColors.darkText,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  riderName,
                  style: AppTypography.headlineSm.copyWith(
                    color: AppColors.onBackground,
                    fontSize: SgText.sizeTitle,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                RidingLine(trip.passengerName),
                const SizedBox(height: AppSpacing.unit),
                Row(
                  children: [
                    Icon(Icons.star, size: 16, color: AppColors.primaryText),
                    const SizedBox(width: 4),
                    Text(
                      riderRating,
                      style: AppTypography.bodyMd.copyWith(
                        color: AppColors.onSurfaceVariant,
                        fontSize: SgText.sizeSmall,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRouteCard(TripModel trip) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(
          color: AppColors.outlineVariant.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              const SizedBox(height: 4),
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: AppColors.background,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.primaryText, width: 3),
                ),
              ),
              Container(
                width: 2,
                height: 48,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [AppColors.primaryText, AppColors.outlineVariant],
                  ),
                ),
              ),
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: AppColors.primaryContainer,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  sgStrings().txPickup,
                  style: AppTypography.labelCaps.copyWith(
                    color: AppColors.onSurfaceVariant,
                    fontSize: SgText.sizeSmall,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  trip.pickupAddress ?? sgStrings().txPickupAddress,
                  style: AppTypography.bodyMd.copyWith(
                    color: AppColors.onBackground,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  sgStrings().txDestination,
                  style: AppTypography.labelCaps.copyWith(
                    color: AppColors.onSurfaceVariant,
                    fontSize: SgText.sizeSmall,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  trip.destinationAddress ?? sgStrings().txDestinationAddress,
                  style: AppTypography.bodyMd.copyWith(
                    color: AppColors.onBackground,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickStats(TripModel trip) {
    final paymentMethod = (trip.paymentMethod ?? 'Digital').toUpperCase();
    final isCash = paymentMethod.contains('CASH');

    return Row(
      children: [
        Expanded(
          child: _buildStatTile(
            icon: Icons.route_outlined,
            value: trip.distanceKm != null
                ? sgDistance(
                    trip.distanceKm!,
                    currency: trip.currency,
                  ).split(' ').first
                : '--',
            label: sgDistanceUnit(currency: trip.currency).toUpperCase(),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: _buildStatTile(
            icon: Icons.timer_outlined,
            value: trip.durationMin != null
                ? '${trip.durationMin!.round()}'
                : '--',
            label: 'MINS',
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: _buildStatTile(
            icon: isCash
                ? Icons.account_balance_wallet_outlined
                : Icons.contactless_outlined,
            value: sgPaymentLabel(trip.paymentMethod),
            label: sgStrings().txPayment,
            isPrimaryIcon: true,
          ),
        ),
      ],
    );
  }

  Widget _buildStatTile({
    required IconData icon,
    required String value,
    required String label,
    bool isPrimaryIcon = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(
        vertical: AppSpacing.md,
        horizontal: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainer,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(
          color: AppColors.outlineVariant.withValues(alpha: 0.2),
        ),
      ),
      child: Column(
        children: [
          Icon(
            icon,
            color: isPrimaryIcon ? AppColors.primaryText : AppColors.outline,
            size: 20,
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              style: AppTypography.headlineSm.copyWith(
                color: AppColors.onBackground,
                fontSize: SgText.sizeBody,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: AppTypography.labelCaps.copyWith(
                color: AppColors.onSurfaceVariant,
                fontSize: SgText.sizeSmall,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCancellationBanner(TripModel trip) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.errorContainer.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.cancel_outlined, color: AppColors.error, size: 20),
              const SizedBox(width: 8),
              Text(
                sgStrings().txTripCancelled,
                style: AppTypography.bodyLg.copyWith(
                  color: AppColors.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            trip.cancellationReason ?? sgStrings().txThisTripWasCancelled,
            style: AppTypography.bodyMd.copyWith(
              color: AppColors.onBackground,
              fontSize: SgText.sizeSmall,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'No fare was charged to the rider. Net Earnings: ${_zero(trip)}',
            style: AppTypography.labelCaps.copyWith(
              color: AppColors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  /// Zero in the trip's currency: "₹0", "$0.00" (round 20: US shows cents).
  String _zero(TripModel trip) =>
      sgMoney2(0, currency: trip.currency) ?? '${marketSymbol()}0';

  Widget _buildFinancialBreakdown(TripModel trip, bool isCancelled) {
    final fare = trip.finalFare ?? trip.estimatedFare ?? '0';
    final breakdown = trip.fareBreakdown;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(
          color: AppColors.outlineVariant.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            sgStrings().txEarningsBreakdown,
            style: AppTypography.headlineSm.copyWith(
              color: AppColors.onBackground,
              fontSize: SgText.sizeTitle,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Divider(color: AppColors.outlineVariant, height: 1),
          const SizedBox(height: AppSpacing.md),

          if (isCancelled) ...[
            _buildBreakdownRow(sgStrings().txTripFare, _zero(trip)),
            const SizedBox(height: AppSpacing.sm),
            _buildBreakdownRow(
              sgStrings().txCancellationAdjustment,
              _zero(trip),
              isDeduction: true,
            ),
          ] else if (breakdown != null && breakdown.isNotEmpty) ...[
            for (final entry in breakdown.entries)
              if (entry.key != 'driver_earnings' &&
                  entry.key != 'net_earnings') ...[
                _buildBreakdownRow(
                  _formatBreakdownKey(entry.key),
                  // 13 Nov: a multiplier is "1.25×", not money.
                  entry.key.contains('multiplier')
                      ? '${entry.value}×'
                      : (sgMoney2(entry.value, currency: trip.currency) ??
                            '${entry.value}'),
                  isDeduction:
                      entry.key.contains('fee') ||
                      entry.key.contains('commission') ||
                      entry.key.contains('tax'),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
          ] else ...[
            // No breakdown from the server: show the fare only. A "Platform
            // Service Fee -0" line used to be drawn here, a fee nobody read
            // from anywhere.
            _buildBreakdownRow(
              sgStrings().txTripFare,
              sgMoney2(fare, currency: trip.currency) ?? fare,
            ),
          ],

          // Round 21 (owner): the pickup waiting charge on its own line.
          if (!isCancelled && isPositiveAmount(trip.waitingAmount)) ...[
            _buildBreakdownRow(
              sgStrings().summaryWaitingCharge(trip.waitingMinutes ?? 0),
              sgMoney2(trip.waitingAmount, currency: trip.currency) ??
                  '${trip.waitingAmount}',
            ),
            const SizedBox(height: AppSpacing.sm),
          ],

          // A rider promo SaaradhiGo paid on this trip. Its own lines; the
          // fare above and the earnings below are not touched.
          if (!isCancelled && isPositiveAmount(trip.promoDiscount)) ...[
            _buildBreakdownRow(
              sgStrings().summaryPromoPaid,
              sgMoney2(trip.promoDiscount, currency: trip.currency) ??
                  '${marketSymbol()}${trip.promoDiscount}',
            ),
            if (trip.riderPayable != null) ...[
              const SizedBox(height: AppSpacing.sm),
              _buildBreakdownRow(
                sgStrings().txRiderPaid,
                sgMoney2(trip.riderPayable, currency: trip.currency) ??
                    '${marketSymbol()}${trip.riderPayable}',
              ),
            ],
          ],

          Divider(color: AppColors.outlineVariant, height: AppSpacing.lg),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                sgStrings().txDriverEarnings,
                style: AppTypography.headlineSm.copyWith(
                  color: AppColors.onBackground,
                  fontSize: SgText.sizeBody,
                ),
              ),
              Text(
                isCancelled
                    ? _zero(trip)
                    : (trip.driverEarning == null
                          ? '—'
                          : (sgMoney2(
                                  trip.driverEarning,
                                  currency: trip.currency,
                                ) ??
                                '—')),
                style: AppTypography.headlineMd.copyWith(
                  color: AppColors.primaryText,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _formatBreakdownKey(String key) {
    return key
        .replaceAll('_', ' ')
        .split(' ')
        .map(
          (word) => word.isNotEmpty
              ? '${word[0].toUpperCase()}${word.substring(1)}'
              : '',
        )
        .join(' ');
  }

  Widget _buildBreakdownRow(
    String label,
    String value, {
    bool isDeduction = false,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: AppTypography.bodyMd.copyWith(
            color: AppColors.onSurfaceVariant,
            fontSize: SgText.sizeSmall,
          ),
        ),
        Text(
          value,
          style: AppTypography.dataMono.copyWith(
            color: isDeduction ? AppColors.error : AppColors.onBackground,
            fontSize: SgText.sizeSmall,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _buildRatingSection(TripModel trip) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainer,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(
          color: AppColors.outlineVariant.withValues(alpha: 0.2),
        ),
      ),
      child: Column(
        children: [
          Text(
            sgStrings().txYourRatingForPassenger,
            style: AppTypography.labelCaps.copyWith(
              color: AppColors.onSurfaceVariant,
              fontSize: SgText.sizeSmall,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
              5,
              (index) => Padding(
                padding: EdgeInsets.symmetric(horizontal: 4),
                child: Icon(Icons.star, size: 28, color: AppColors.primaryText),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
