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
  // Round 19: the server's own plain sentence, when it sends one.
  final served = s['line']?.toString().trim() ?? '';
  // The server writes English: in another language the app's own sentence for
  // the step wins, and the server's is the fallback for a step it does not know.
  // A US driver pays out to a bank only; the server's "add" line also names UPI.
  final usAdd = s['step'] == 'add' && sgIsUsTrip(null);
  if (served.isNotEmpty && l.localeName.startsWith('en') && !usAdd) {
    return served;
  }
  final m = (s['method'] ?? '').toString();
  final own = switch (s['step']) {
    'add' => sgIsUsTrip(null) ? l.payStepAddUs : l.payStepAdd,
    'finish' => l.payStepFinish,
    'fix' => l.payStepFix(m),
    'verifying' => l.payStepVerifying(m),
    'activation' => l.payStepActivation(m),
    'held' => l.payStepHeld(m),
    _ => null,
  };
  return own ?? (served.isEmpty ? null : served);
}

/// The button's words, only when the driver has something to do (add, finish
/// or fix); verifying, activation and held are ours to finish.
String? payoutStepAction(AppLocalizations l, Map<String, dynamic>? s) {
  // A state with a `line` also decides the button: no `action`, no button.
  if (s != null && s.containsKey('line') && l.localeName.startsWith('en')) {
    final served = s['action']?.toString().trim() ?? '';
    return served.isEmpty ? null : served;
  }
  // A `line` with no `action` still means no button, in every language.
  if (s != null &&
      s.containsKey('line') &&
      (s['action']?.toString().trim() ?? '').isEmpty) {
    return null;
  }
  return switch (s?['step']) {
    'add' => l.reqStripeSetup,
    'finish' => l.payActionFinish,
    'fix' => l.payActionFix,
    _ => null,
  };
}
