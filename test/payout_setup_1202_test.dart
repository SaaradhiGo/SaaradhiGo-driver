import 'package:saaradhigo_driver/features/earnings/presentation/providers/tier3_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:saaradhigo_driver/features/earnings/presentation/providers/payout_plan.dart';
import 'package:saaradhigo_driver/features/earnings/presentation/widgets/payout_plan_line.dart';
import 'package:saaradhigo_driver/features/earnings/presentation/widgets/payout_step.dart';
import 'package:saaradhigo_driver/core/utils/date_range_utils.dart';
import 'package:saaradhigo_driver/features/requirements/requirements_api.dart';
import 'package:saaradhigo_driver/ui/sg_format.dart';

import 'support/driver_ui_fixtures.dart';

/// 2 Dec review: until payouts are set up, the earnings screen shows one
/// "Set up payouts" button, and no next payout date or Withdraw now.

final _plan = PayoutPlan(
  nextAt: DateTime.utc(2026, 12, 8, 4, 30),
  estimatedAmount: '186.00',
  currency: 'INR',
  instantAvailable: true,
);

Future<void> _pump(
  WidgetTester tester, {
  required bool? ready,
  Map<String, dynamic>? setup,
  bool hideActivationNote = false,
}) async {
  setPhoneSurface(tester);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        payoutReadyProvider.overrideWith((ref) => ready),
        balancePayoutSetupProvider.overrideWith((ref) async => null),
        payoutSetupProvider.overrideWith((ref) => setup),
        payoutPlanProvider.overrideWith((ref) async => _plan),
      ],
      child: sgApp(
        Scaffold(
          body: PayoutPlanLine(
            available: 186,
            hideActivationNote: hideActivationNote,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  setUpAll(() => initializeDateFormatting('en'));

  testWidgets('payouts not set up: one Set up payouts button', (t) async {
    await _pump(t, ready: false);
    expect(find.byKey(const Key('earn_setup_payouts')), findsOneWidget);
    expect(find.text('Set up payouts'), findsOneWidget);
    expect(find.byKey(const Key('earn_next_payout')), findsNothing);
    expect(find.byKey(const Key('earn_withdraw_now')), findsNothing);
  });

  testWidgets('payouts set up: the next payout date and Withdraw now', (
    t,
  ) async {
    await _pump(t, ready: true);
    expect(find.byKey(const Key('earn_setup_payouts')), findsNothing);
    expect(find.byKey(const Key('earn_next_payout')), findsOneWidget);
    expect(find.byKey(const Key('earn_withdraw_now')), findsOneWidget);
  });

  testWidgets('2 Dec review: nothing to do, so the step and no button', (
    t,
  ) async {
    await _pump(
      t,
      ready: false,
      setup: {'step': 'activation', 'method': 'UPI ••orpay', 'action': null},
    );
    expect(
      find.text(
        'UPI ••orpay added · payouts start once SaaradhiGo activates your payout account',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('earn_setup_payouts')), findsNothing);
    expect(find.byKey(const Key('earn_next_payout')), findsNothing);
  });

  testWidgets('store-screenshot build: the activation note is hidden', (
    t,
  ) async {
    await _pump(
      t,
      ready: false,
      setup: {'step': 'activation', 'method': 'UPI ••orpay', 'action': null},
      hideActivationNote: true,
    );
    expect(find.byKey(const Key('earn_payout_step')), findsNothing);
    expect(find.textContaining('payouts start once'), findsNothing);
  });

  test('the note is hidden only for the activation step in those builds', () {
    final activation = {'step': 'activation'};
    expect(payoutActivationNoteHidden(activation, hide: true), isTrue);
    expect(payoutActivationNoteHidden(activation, hide: false), isFalse);
    expect(payoutActivationNoteHidden({'step': 'fix'}, hide: true), isFalse);
    expect(payoutActivationNoteHidden(null, hide: true), isFalse);
  });

  testWidgets('2 Dec review: a failed check asks for a fix', (t) async {
    await _pump(
      t,
      ready: false,
      setup: {'step': 'fix', 'method': 'Bank account ••1234', 'action': 'x'},
    );
    expect(find.text('Fix payout details'), findsOneWidget);
    expect(find.byKey(const Key('earn_setup_payouts')), findsOneWidget);
  });

  test("2 Dec review: today is the market's, not the phone's", () {
    // 1 Dec 19:00 in Los Angeles is 2 Dec 08:30 in India.
    final at = DateTime.utc(2026, 12, 2, 3);
    final india = sgMarketNow(at);
    expect([india.year, india.month, india.day], [2026, 12, 2]);
    expect(
      tripCreatedAtWithin(
        '2026-12-02T03:00:00Z',
        DateTimeRange(
          start: DateTime(2026, 12, 2),
          end: DateTime(2026, 12, 2, 23, 59, 59),
        ),
      ),
      isTrue,
    );
  });
}
