/// What the withdrawal sheet offers and why it might not (round 6, 22 Dec).
///
/// On QA the sheet let a driver type ₹232 and tap Confirm, and only then did
/// the server refuse (`PAYOUTS_NOT_ACTIVE`), shown as raw exception text. The
/// balance call now carries the same reason (`block_code`, backend
/// withdrawal_gate.py), so the sheet says it, with its fix, before Confirm.
library;

import '../../../../domain/models/withdrawal_balance_model.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../ui/sg_format.dart';
import '../../../../core/utils/money_format.dart';
import 'payout_step.dart';

/// Where the driver adds or fixes payout details.
const String kPayoutDetailsRoute = '/onboarding/step/payouts';

/// Quick amounts from the balance: 25% and 50%, rounded down to a round step,
/// each at least [minimum] and below the balance. "Max" (the whole balance) is
/// offered separately. Empty when the balance is below the minimum.
List<double> quickAmounts(double balance, double minimum) {
  if (balance <= 0 || balance < minimum) return const [];
  double step(double v) => v >= 10000
      ? 500
      : v >= 1000
      ? 100
      : v >= 100
      ? 10
      : 1;
  final out = <double>[];
  for (final share in const [0.25, 0.5]) {
    final raw = balance * share;
    final s = step(raw);
    final v = (raw / s).floor() * s;
    if (v > 0 && v >= minimum && v < balance && !out.contains(v)) out.add(v);
  }
  return out;
}

/// The amount as typed into the field: whole when it is whole, else 2 decimals
/// (a USD balance of 23.75 must not become "24", above the balance).
String amountText(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

/// Why the driver cannot withdraw now, in their language, and the fix when
/// there is one they can do.
class WithdrawBlock {
  const WithdrawBlock(
    this.text, {
    this.action,
    this.route,
    this.payoutBlock = true,
  });

  final String text;

  /// The button's words and where it goes; null when the fix is not theirs.
  final String? action;
  final String? route;

  /// A payout-account reason (code from the server), as opposed to the 7-day
  /// wait or a balance below the minimum.
  final bool payoutBlock;
}

/// The reason, in the server's order (withdrawal_gate.py), then the 7-day
/// wait, then a balance below the minimum. Null when nothing is in the way.
WithdrawBlock? withdrawBlockOf(
  AppLocalizations l,
  WithdrawalBalanceModel b, {
  Map<String, dynamic>? payoutSetup,
  DateTime? now,
}) {
  final us = sgIsUsTrip(b.currency);
  switch (b.blockCode) {
    case 'PAYOUT_DETAILS_MISSING':
      return WithdrawBlock(
        us ? l.wdBlockMissingUs : l.wdBlockMissing,
        action: l.wdAddPayout,
        route: kPayoutDetailsRoute,
      );
    case 'PAYOUTS_NOT_ACTIVE':
      final action = payoutStepAction(l, payoutSetup);
      return WithdrawBlock(
        payoutStepLine(l, payoutSetup) ?? l.wdBlockNotActive,
        action: action,
        route: action == null ? null : kPayoutDetailsRoute,
      );
    case 'PAYOUT_DETAILS_CHANGED':
      final at = sgTripDayTime(b.blockUntil, currency: b.currency);
      return WithdrawBlock(
        at == null
            ? ((b.message ?? '').trim().isEmpty
                  ? l.wdBlockNotAvailable
                  : b.message!.trim())
            : l.wdBlockChanged(at),
      );
    case 'PAYOUT_ON_HOLD':
      return WithdrawBlock(l.wdBlockOnHold);
    case 'WITHDRAWALS_NOT_AVAILABLE':
      return WithdrawBlock(l.wdBlockNotAvailable);
  }
  // A code this build does not know, or a server from before `block_code`:
  // still blocked, in the server's own words.
  if (b.blockCode != null || !b.withdrawalsAvailable) {
    final m = (b.message ?? '').trim();
    return WithdrawBlock(m.isEmpty ? l.wdBlockNotAvailable : m);
  }
  if (b.blocked) {
    final secs = b.blockRemainingSeconds;
    final until = (now ?? DateTime.now()).add(Duration(seconds: secs ?? 0));
    final zone = us ? null : 'Asia/Kolkata';
    return WithdrawBlock(
      l.wdBlockWeekly(sgDay(sgInZone(until, zone), country: us ? 'US' : null)),
      payoutBlock: false,
    );
  }
  if (b.availableBalance <= 0 || b.availableBalance < b.minimumWithdrawal) {
    return WithdrawBlock(
      l.wdBelowMin(
        formatThreshold(b.minimumWithdrawal, b.currency),
        formatMoney(b.availableBalance, b.currency),
      ),
      payoutBlock: false,
    );
  }
  return null;
}

/// "Paid automatically on Thu, 25 Dec.", or null when payouts are on request.
String? nextPayoutLine(AppLocalizations l, WithdrawalBalanceModel b) {
  final at = DateTime.tryParse((b.nextPayoutAt ?? '').trim());
  if (at == null) return null;
  final us = sgIsUsTrip(b.currency);
  return l.wdNextPayout(
    sgDay(sgInZone(at, us ? null : 'Asia/Kolkata'), country: us ? 'US' : null),
  );
}

/// Owner's rule: withdrawing early costs only the payout provider's fee.
/// That is Withdraw now (instant), so the line shows only where the server
/// says it is on, names the provider and says SaaradhiGo's fee is zero.
String? earlyFeeLine(AppLocalizations l, WithdrawalBalanceModel b) {
  final provider = b.instantProvider;
  final ours = double.tryParse((b.saaradhigoFee ?? '').trim());
  if (!b.instantAvailable || provider == null || ours != 0) return null;
  return l.wdEarlyFee(provider);
}
