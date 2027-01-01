import '../../../../ui/sg_l10n.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../domain/models/earning_model.dart';
import '../../../../shared/widgets/glass_panel.dart';
import '../earnings_display.dart';
import '../../../../ui/sg_format.dart';
import 'package:saaradhigo_driver/ui/sg_text.dart';

String get kPromoPaidLabel => sgStrings().summaryPromoPaid;

/// One settled trip in the earnings list.
///
/// The top row is what it always was: trip number, time, and the net the API
/// returned. Everything underneath is shown ONLY when the API sent it, as the
/// API sent it:
///
///   * `cash_to_collect`: "Collect" with the amount on a cash trip (the fare less a
///     promo; on a US trip it already includes tax and the fee);
///   * `promo_paid_by_platform` as its own line, labelled by
///     `promo_paid_label`, with a note when it was credited to the wallet;
///   * US pass-through: the `deductions` lines (cash trips) or, on an online
///     trip, `tax_collected` / `regulatory_fee_collected`. Never earnings.
///
/// Gross, commission and net are not touched or recomputed here.
class EarningTripTile extends StatelessWidget {
  const EarningTripTile({super.key, required this.earning, this.timestamp});

  final EarningModel earning;
  final String? timestamp;

  @override
  Widget build(BuildContext context) {
    String m(String? v) => sgMoney2(v) ?? (v ?? '');
    final extras = <Widget>[];

    // 1 Dec (apps catch-up): on a trip with tolls paid back, the fare and the
    // platform fee too, so the row adds up (fare + tolls = cash collected). Other
    // rows keep their one figure; every line is on the trip's detail.
    final differs = isPositiveAmount(earning.tollsPaidBack);
    if (differs && isPositiveAmount(earning.amountCollected)) {
      extras.add(
        _line(
          key: const Key('earning_fare'),
          label: sgStrings().earnFare,
          value: m(earning.amountCollected),
          color: AppColors.onSurfaceVariant,
        ),
      );
    }
    if (differs && isPositiveAmount(earning.platformFee)) {
      extras.add(
        _line(
          key: const Key('earning_platform_fee'),
          label: sgStrings().earnPlatformFee,
          value: sgMinus(m(earning.platformFee)),
          color: AppColors.onSurfaceVariant,
        ),
      );
    }

    if (isPositiveAmount(earning.tip)) {
      extras.add(
        _line(
          key: const Key('earning_tip'),
          label: sgStrings().earnTips,
          value: m(earning.tip),
          color: AppColors.onBackground,
        ),
      );
    }

    if (earning.cashToCollect != null) {
      extras.add(
        _line(
          key: const Key('earning_collect'),
          label: sgStrings().earnCollect,
          value: m(earning.cashToCollect),
          color: AppColors.onBackground,
          bold: true,
        ),
      );
    }
    if (isPositiveAmount(earning.promoPaidByPlatform)) {
      extras.add(
        _line(
          key: const Key('earning_promo_paid'),
          label: (earning.promoPaidLabel?.trim().isNotEmpty ?? false)
              ? earning.promoPaidLabel!.trim()
              : kPromoPaidLabel,
          value: m(earning.promoPaidByPlatform),
          color: AppColors.onBackground,
          note: earning.promoCreditedToWallet == true
              ? sgStrings().txCreditedToYourWallet
              : null,
        ),
      );
    }
    // Step 3 (29 Nov): tolls and gate fees paid back, outside the earning.
    if (isPositiveAmount(earning.tollsPaidBack)) {
      extras.add(
        _line(
          key: const Key('earning_tolls_paid_back'),
          label: (earning.tollsPaidBackLabel?.trim().isNotEmpty ?? false)
              ? earning.tollsPaidBackLabel!.trim()
              : sgStrings().txTollsAndFeesPaid,
          value: m(earning.tollsPaidBack),
          color: AppColors.onBackground,
          note: earning.cashInHand == true
              ? sgStrings().txInTheCashYou
              : sgStrings().txPaidToYourBalance,
        ),
      );
    }
    if (earning.deductions.isNotEmpty) {
      for (final d in earning.deductions) {
        extras.add(
          _line(
            key: Key('earning_deduction_${d.kind}'),
            label: d.label,
            value: m(d.amount),
            color: AppColors.onSurfaceVariant,
          ),
        );
      }
    } else {
      // An online US trip: the platform collected the tax and the fee from the
      // rider. Shown on the row so the totals reconcile, never as earnings.
      if (isPositiveAmount(earning.taxCollected)) {
        extras.add(
          _line(
            key: const Key('earning_tax_collected'),
            label: sgStrings().earnSalesTaxRemitted,
            value: m(earning.taxCollected),
            color: AppColors.onSurfaceVariant,
          ),
        );
      }
      if (isPositiveAmount(earning.regulatoryFeeCollected)) {
        extras.add(
          _line(
            key: const Key('earning_fee_collected'),
            label: sgStrings().earnRegFeeRemitted,
            value: m(earning.regulatoryFeeCollected),
            color: AppColors.onSurfaceVariant,
          ),
        );
      }
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: GlassPanel(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceContainerHigh,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.directions_car,
                        color: AppColors.onBackground,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          earning.tripRef ?? 'Trip',
                          style: AppTypography.bodyMd.copyWith(
                            color: AppColors.onBackground,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          timestamp ?? sgStrings().cmCompleted,
                          style: AppTypography.labelCaps.copyWith(
                            color: AppColors.onSurfaceVariant,
                            fontSize: SgText.sizeSmall,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                Text(
                  earning.netEarning == null ? '' : '+${m(earning.netEarning)}',
                  style: AppTypography.dataMono.copyWith(
                    color: AppColors.onBackground,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            if (extras.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Divider(
                color: AppColors.outlineVariant.withValues(alpha: 0.3),
                height: 1,
              ),
              const SizedBox(height: AppSpacing.sm),
              ...extras,
            ],
            // Step 3 (29 Nov): a toll not in the fare is claimed within 48 hours.
            if (earning.tripId != null && claimOpen(earning.createdAt))
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  key: Key('earning_claim_toll_${earning.tripId}'),
                  onPressed: () => context.push(
                    '/earnings/toll-claim?trip=${earning.tripId}'
                    '${earning.tripRef == null ? '' : '&ref=${Uri.encodeComponent(earning.tripRef!)}'}',
                  ),
                  child: Text(sgStrings().earnClaimToll),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _line({
    required Key key,
    required String label,
    required String value,
    required Color color,
    String? note,
    bool bold = false,
  }) {
    return Padding(
      key: key,
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: AppTypography.bodyMd.copyWith(
                    color: AppColors.onSurfaceVariant,
                    fontSize: SgText.sizeSmall,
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
          const SizedBox(width: AppSpacing.sm),
          Text(
            value,
            style: AppTypography.dataMono.copyWith(
              color: color,
              fontSize: SgText.sizeSmall,
              fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ],
      ),
    );
  }
}

/// True while a toll can still be claimed: within 48 hours of the trip ending.
bool claimOpen(String? endedAt, {DateTime? now}) {
  final at = DateTime.tryParse(endedAt ?? '');
  if (at == null) return false;
  return (now ?? DateTime.now()).difference(at) < const Duration(hours: 48);
}
