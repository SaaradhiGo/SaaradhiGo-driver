import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/network/environment_config.dart';
import '../../../../ui/driver_home_view.dart';
import '../../../../ui/sg_format.dart';
import '../../../../ui/sg_l10n.dart';
import '../../../earnings/presentation/widgets/payout_step.dart';
import '../../../requirements/requirements_api.dart';

/// Home's "Set up payouts to get paid" notice (16 Nov ruling: drive before
/// payout setup). Shown only when the server says payouts are not ready; the
/// payouts step itself picks Stripe (US) or bank/UPI (India).
class PayoutSetupBanner extends ConsumerWidget {
  const PayoutSetupBanner({
    super.key,
    this.onOpen,
    this.hideActivationNote = EnvironmentConfig.hideEnvironmentBanner,
  });

  /// Store-screenshot builds only; see [payoutActivationNoteHidden].
  final bool hideActivationNote;

  /// Opens the payouts step; defaults to the onboarding route.
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(payoutReadyProvider) != false) return const SizedBox.shrink();
    final l = sgL10n(context);
    // 2 Dec review: when there is nothing for the driver to do, say which step is missing, untappable.
    final setup = ref.watch(payoutSetupProvider);
    if (payoutActivationNoteHidden(setup, hide: hideActivationNote)) {
      return const SizedBox.shrink();
    }
    if (setup != null && payoutStepAction(l, setup) == null) {
      final line = payoutStepLine(l, setup) ?? l.payNotOnYet;
      return Semantics(
        label: line,
        excludeSemantics: true,
        child: KeyedSubtree(
          key: const Key('home_payout_step'),
          child: HomeNotice(line),
        ),
      );
    }
    final text = setup == null
        ? (sgIsUsTrip(null) ? l.payStepAddUs : l.homePayoutSetupBanner)
        : (payoutStepLine(l, setup) ??
              (sgIsUsTrip(null) ? l.payStepAddUs : l.homePayoutSetupBanner));
    return Semantics(
      button: true,
      label: text,
      excludeSemantics: true,
      child: GestureDetector(
        key: const Key('home_payout_setup'),
        behavior: HitTestBehavior.opaque,
        onTap: onOpen ?? () => context.push('/onboarding/step/payouts'),
        child: HomeNotice(text),
      ),
    );
  }
}
