// A trip's money in the driver app, line for line with the website's driver
// trip detail (1 Dec, apps catch-up): Fare, Platform fee, Tips, You earned,
// then the tolls and fees paid back (never earnings) and the cash collected.
import 'package:saaradhigo_driver/ui/sg_l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../ui/sg_format.dart';
import '../../../../ui/sg_text.dart';
import '../../../earnings/presentation/earnings_display.dart';
import '../../../earnings/presentation/widgets/earning_trip_tile.dart'
    show claimOpen;
import '../../data/driver_trip_lines.dart';

class DriverTripMoney extends ConsumerWidget {
  const DriverTripMoney({
    super.key,
    required this.tripId,
    required this.fallback,
  });

  final int tripId;

  /// What to show while the lines load or when they cannot be loaded.
  final Widget fallback;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lines = ref.watch(driverTripLinesProvider(tripId));
    return lines.maybeWhen(
      data: (t) => _Lines(t: t, tripId: tripId),
      orElse: () => fallback,
    );
  }
}

class _Lines extends StatelessWidget {
  const _Lines({required this.t, required this.tripId});

  final DriverTripLines t;
  final int tripId;

  String _m(String? v) =>
      sgMoney(v ?? '0', currency: t.currency.isEmpty ? null : t.currency) ?? '';

  @override
  Widget build(BuildContext context) {
    final fee = double.tryParse(t.platformFee ?? '') ?? 0;
    final rows = <Widget>[
      _row('Fare', _m(t.fare), key: const Key('trip_line_fare')),
      _row(
        sgStrings().earnPlatformFee,
        fee > 0 ? '−${_m(t.platformFee)}' : _m('0'),
        key: const Key('trip_line_platform_fee'),
        red: fee > 0,
      ),
      if (isPositiveAmount(t.platformFeeRefunded))
        _row(
          sgStrings().txPlatformFeeRefunded,
          '+${_m(t.platformFeeRefunded)}',
          green: true,
        ),
      // 1 Dec review: no Tips line where the market has no tips (the server sends none).
      if (t.tips != null) _row('Tips', _m(t.tips)),
      const Divider(height: AppSpacing.lg),
      _row(
        sgStrings().earnYouEarned,
        _m(t.earned),
        key: const Key('trip_line_earned'),
        bold: true,
        green: true,
      ),
      if (isPositiveAmount(t.tollsPaidBack))
        _row(
          sgStrings().txTollsAndFeesPaid,
          '+${_m(t.tollsPaidBack)}',
          key: const Key('trip_line_tolls_paid_back'),
          note: t.cashInHand != null
              ? sgStrings().txInTheCashYou
              : sgStrings().txPaidToYourBalance,
          green: true,
        ),
      if (isPositiveAmount(t.tollsRemitted) && t.cashInHand != null)
        _row(
          sgStrings().txAirportAndPermitFees,
          '−${_m(t.tollsRemitted)}',
          red: true,
        ),
      if (t.cashInHand != null)
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.sm),
          child: Text(
            'You collected ${_m(t.cashInHand)} in cash from the rider.',
            key: const Key('trip_line_cash'),
            style: AppTypography.bodyMd.copyWith(
              color: AppColors.onSurfaceVariant,
            ),
          ),
        ),
      if (t.notCollected)
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.sm),
          child: Text(
            "The rider's card payment was not collected, so this trip is not in your earnings yet.",
            style: AppTypography.bodyMd.copyWith(
              color: AppColors.onSurfaceVariant,
            ),
          ),
        ),
    ];
    final when = sgStamp(
      t.completedAt,
      currency: t.currency,
      timezone: t.timezone,
    );
    return Container(
      key: const Key('trip_money_lines'),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (t.reference != null)
            Text(
              t.reference!,
              key: const Key('trip_reference'),
              style: AppTypography.headlineSm.copyWith(
                color: AppColors.onBackground,
                fontSize: SgText.sizeTitle,
              ),
            ),
          if (when != null)
            Padding(
              padding: const EdgeInsets.only(top: 2, bottom: AppSpacing.sm),
              child: Text(
                sgStrings().thDropped(when),
                style: AppTypography.bodyMd.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
            ),
          ...rows,
          if (t.status == 'completed' && claimOpen(t.completedAt))
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: const Key('trip_claim_toll'),
                onPressed: () => context.push(
                  '/earnings/toll-claim?trip=$tripId'
                  '${t.reference == null ? '' : '&ref=${Uri.encodeQueryComponent(t.reference!)}'}',
                ),
                child: Text(sgStrings().earnClaimToll),
              ),
            ),
        ],
      ),
    );
  }

  Widget _row(
    String label,
    String value, {
    Key? key,
    String? note,
    bool bold = false,
    bool green = false,
    bool red = false,
  }) {
    final color = green
        ? AppColors.success
        : red
        ? AppColors.error
        : AppColors.onBackground;
    return Padding(
      key: key,
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: AppTypography.bodyMd.copyWith(
                    color: AppColors.onBackground,
                    fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
                if (note != null)
                  Text(
                    note,
                    style: AppTypography.labelCaps.copyWith(
                      color: AppColors.onSurfaceVariant,
                      fontSize: SgText.sizeSmall,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Text(
            value,
            style: AppTypography.bodyMd.copyWith(
              color: color,
              fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ],
      ),
    );
  }
}
