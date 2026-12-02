import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:saaradhigo_driver/features/earnings/presentation/providers/payout_plan.dart';
import 'package:saaradhigo_driver/features/earnings/presentation/widgets/payout_plan_line.dart';
import 'package:saaradhigo_driver/features/requirements/requirements_api.dart';

import 'support/driver_ui_fixtures.dart';

/// 2 Dec review: until payouts are set up, the earnings screen shows one
/// "Set up payouts" button, and no next payout date or Withdraw now.

final _plan = PayoutPlan(
  nextAt: DateTime.utc(2026, 12, 8, 4, 30),
  estimatedAmount: '186.00',
  currency: 'INR',
  instantAvailable: true,
);

Future<void> _pump(WidgetTester tester, {required bool? ready}) async {
  setPhoneSurface(tester);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        payoutReadyProvider.overrideWith((ref) => ready),
        payoutPlanProvider.overrideWith((ref) async => _plan),
      ],
      child: sgApp(const Scaffold(body: PayoutPlanLine(available: 186))),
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
}
