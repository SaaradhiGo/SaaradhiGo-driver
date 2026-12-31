import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/network/environment_config.dart';
import '../../../../ui/sg_format.dart';
import '../../../../ui/sg_l10n.dart';
import '../../../../ui/sg_text.dart';
import '../../../../ui/sg_tokens.dart';
import '../../../earnings/presentation/providers/tier3_providers.dart';
import '../../../earnings/presentation/widgets/payout_step.dart';

/// Where "collapsed" is remembered.
const kPayoutBannerCollapsedKey = 'payout_banner_collapsed';

/// Home's payout notice (16 Nov ruling: drive before payout setup). Shown only
/// when the server says payouts are not ready. A tap folds it to one line and
/// back (remembered); the button opens the payouts step, which picks Stripe
/// (US) or bank/UPI (India).
class PayoutSetupBanner extends ConsumerStatefulWidget {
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
  ConsumerState<PayoutSetupBanner> createState() => _PayoutSetupBannerState();
}

class _PayoutSetupBannerState extends ConsumerState<PayoutSetupBanner> {
  bool _collapsed = false;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    final v = prefs.getBool(kPayoutBannerCollapsedKey) ?? false;
    if (mounted && v != _collapsed) setState(() => _collapsed = v);
  }

  Future<void> _toggle() async {
    setState(() => _collapsed = !_collapsed);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(kPayoutBannerCollapsedKey, _collapsed);
  }

  @override
  Widget build(BuildContext context) {
    if (ref.watch(livePayoutReadyProvider) != false) {
      return const SizedBox.shrink();
    }
    final l = sgL10n(context);
    // 2 Dec review: when there is nothing for the driver to do, say which step is missing, with no button.
    final setup = ref.watch(livePayoutSetupProvider);
    if (payoutActivationNoteHidden(setup, hide: widget.hideActivationNote)) {
      return const SizedBox.shrink();
    }
    final nothingToDo = setup != null && payoutStepAction(l, setup) == null;
    final fallback = sgIsUsTrip(null)
        ? l.payStepAddUs
        : l.homePayoutSetupBanner;
    final text = setup == null
        ? fallback
        : (payoutStepLine(l, setup) ??
              (nothingToDo ? l.payNotOnYet : fallback));
    final action = nothingToDo
        ? null
        : (payoutStepAction(l, setup) ?? l.earnAddPayout);
    return PayoutNotice(
      text: text,
      collapsed: _collapsed,
      actionLabel: action,
      onToggle: _toggle,
      onAction: widget.onOpen ?? () => context.push('/onboarding/step/payouts'),
    );
  }
}

/// The notice itself: the whole sentence and its button, or one short line.
class PayoutNotice extends StatelessWidget {
  const PayoutNotice({
    super.key,
    required this.text,
    required this.collapsed,
    required this.onToggle,
    this.actionLabel,
    this.onAction,
  });

  final String text;
  final bool collapsed;
  final VoidCallback onToggle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final l = sgL10n(context);
    return Container(
      key: const Key('home_payout_notice'),
      margin: const EdgeInsets.only(bottom: SgSpace.s2),
      constraints: const BoxConstraints(minHeight: kSgTouch),
      decoration: BoxDecoration(
        color: SgColors.bg100,
        borderRadius: BorderRadius.circular(SgRadius.md),
        border: Border.all(color: SgColors.line),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: const Key('home_payout_toggle'),
          borderRadius: BorderRadius.circular(SgRadius.md),
          onTap: onToggle,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: SgSpace.s4,
              vertical: SgSpace.s2,
            ),
            child: Row(
              crossAxisAlignment: collapsed
                  ? CrossAxisAlignment.center
                  : CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, size: 20, color: SgStatus.warnInk),
                const SizedBox(width: SgSpace.s2),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        collapsed ? l.homePayoutCollapsed : text,
                        key: const Key('home_payout_text'),
                        style: SgText.small.copyWith(
                          color: SgColors.ink,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (!collapsed && actionLabel != null)
                        TextButton(
                          key: const Key('home_payout_setup'),
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            minimumSize: const Size(kSgTouch, kSgTouch),
                            alignment: Alignment.centerLeft,
                          ),
                          onPressed: onAction,
                          child: Text(
                            actionLabel!,
                            style: SgText.body.copyWith(
                              color: SgColors.goldText,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: SgSpace.s2),
                Icon(
                  collapsed ? Icons.expand_more : Icons.expand_less,
                  size: 20,
                  color: SgColors.inkMuted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
