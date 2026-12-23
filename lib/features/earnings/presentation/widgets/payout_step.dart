import '../../../../core/network/environment_config.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../ui/sg_format.dart';

/// Store-screenshot builds (HIDE_ENV_BADGE) leave out the "payouts start once we
/// activate your payout account" note; normal builds always show it.
bool payoutActivationNoteHidden(
  Map<String, dynamic>? s, {
  bool hide = EnvironmentConfig.hideEnvironmentBanner,
}) => hide && s?['step'] == 'activation';

/// 2 Dec review: the one payout step still missing, in the driver's language,
/// from the server's `payout_method.setup` (backend payout_setup.py).
String? payoutStepLine(AppLocalizations l, Map<String, dynamic>? s) {
  if (s == null) return null;
  final m = (s['method'] ?? '').toString();
  return switch (s['step']) {
    'add' => sgIsUsTrip(null) ? l.payStepAddUs : l.payStepAdd,
    'finish' => l.payStepFinish,
    'fix' => l.payStepFix(m),
    'verifying' => l.payStepVerifying(m),
    'activation' => l.payStepActivation(m),
    'held' => l.payStepHeld(m),
    _ => null,
  };
}

/// The button's words, only when the driver has something to do (add, finish
/// or fix); verifying, activation and held are ours to finish.
String? payoutStepAction(AppLocalizations l, Map<String, dynamic>? s) =>
    switch (s?['step']) {
      'add' => l.reqStripeSetup,
      'finish' => l.payActionFinish,
      'fix' => l.payActionFix,
      _ => null,
    };
