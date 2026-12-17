import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/network/environment_config.dart';
import '../../../../ui/sg_format.dart';
import '../../../../ui/sg_l10n.dart';
import '../../../../ui/sg_text.dart';
import '../../../../ui/sg_tokens.dart';
import '../../../requirements/requirements_api.dart';
import '../providers/payout_plan.dart';
import 'instant_withdraw_sheet.dart';
import 'payout_step.dart';

/// "Next payout: {date} · estimated {amount}" and, only where instant
/// cash-out is on for the driver's city, Withdraw now (owner ruling, 9 Nov).
/// Hidden entirely when the balance call fails. Until payouts are set up
/// (2 Dec review) neither shows: one "Set up payouts" button instead.
class PayoutPlanLine extends ConsumerWidget {
  const PayoutPlanLine({
    super.key,
    required this.available,
    this.hideActivationNote = EnvironmentConfig.hideEnvironmentBanner,
  });

  final double? available;

  /// Store-screenshot builds only; see [payoutActivationNoteHidden].
  final bool hideActivationNote;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = sgL10n(context);
    if (ref.watch(payoutReadyProvider) == false) {
      // 2 Dec review: only the step still missing; a button only when the driver can act.
      final setup = ref.watch(payoutSetupProvider);
      if (payoutActivationNoteHidden(setup, hide: hideActivationNote)) {
        return const SizedBox.shrink();
      }
      final line = payoutStepLine(l, setup);
      final action = setup == null
          ? l.reqStripeSetup
          : payoutStepAction(l, setup);
      return Padding(
        padding: const EdgeInsets.only(top: SgSpace.s3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (line != null)
              Text(
                line,
                key: const Key('earn_payout_step'),
                style: SgText.small.copyWith(color: SgColors.inkMuted),
              ),
            if (action != null) ...[
              if (line != null) const SizedBox(height: SgSpace.s2),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const Key('earn_setup_payouts'),
                  onPressed: () => context.push('/onboarding/step/payouts'),
                  child: Text(action),
                ),
              ),
            ],
          ],
        ),
      );
    }
    final plan = ref.watch(payoutPlanProvider).asData?.value;
    if (plan == null) return const SizedBox.shrink();
    final next = plan.nextAt;
    final text = next == null
        ? l.earnPayoutsOnRequest
        : l.earnNextPayout(
            sgDay(
              sgInZone(next, sgIsUsTrip(null) ? null : 'Asia/Kolkata'),
              country: sgIsUsTrip(null) ? 'US' : null,
            ),
            sgMoney(
                  plan.estimatedAmount,
                  currency: plan.currency,
                  whole: false,
                ) ??
                '',
          );
    return Padding(
      padding: const EdgeInsets.only(top: SgSpace.s3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            text,
            key: const Key('earn_next_payout'),
            style: SgText.small.copyWith(color: SgColors.inkMuted),
          ),
          if (plan.instantAvailable && (available ?? 0) > 0) ...[
            const SizedBox(height: SgSpace.s2),
            OutlinedButton(
              key: const Key('earn_withdraw_now'),
              onPressed: () async {
                final sent = await InstantWithdrawSheet.show(
                  context,
                  available ?? 0,
                );
                if (sent == true && context.mounted) {
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(SnackBar(content: Text(l.instantSent)));
                }
              },
              child: Text(l.instantTitle),
            ),
          ],
        ],
      ),
    );
  }
}
