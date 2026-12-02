import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:saaradhigo_driver/domain/models/withdrawal_balance_model.dart';
import 'package:saaradhigo_driver/features/earnings/presentation/providers/earnings_notifier.dart';
import 'package:saaradhigo_driver/features/earnings/presentation/providers/earnings_providers.dart';
import 'package:saaradhigo_driver/features/earnings/presentation/providers/payout_plan.dart';
import 'package:saaradhigo_driver/features/earnings/presentation/screens/driver_earnings_tab.dart';
import 'package:saaradhigo_driver/features/earnings/presentation/widgets/platform_fee_section.dart';
import 'package:saaradhigo_driver/features/requirements/requirements_api.dart';

import 'support/driver_ui_fixtures.dart';

/// 1 Dec review: the earnings card is a sum the driver can check:
/// You earned + Tolls paid back − Cash you collected = Today's balance,
/// then Balance from before and Waiting for payout setup. No Tips line in
/// a market without tips.

class _Earnings extends EarningsNotifier {
  @override
  EarningsState build() => const EarningsState(
    withdrawalBalance: WithdrawalBalanceModel(
      availableBalance: 216.0,
      blocked: false,
      minimumWithdrawal: 500.0,
      currency: 'INR',
    ),
  );
  @override
  Future<void> loadInitialData() async {}
  @override
  Future<void> refresh() async {}
}

const _today = <String, dynamic>{
  'period': 'today',
  'start': '2026-12-01',
  'end': '2026-12-01',
  'currency': 'INR',
  'trips': 2,
  'gross': '1530.00',
  'commission': '0.00',
  'net': '1530.00',
  'tips': '0.00',
  'earned': '1530.00',
  'cash_collected': '1614.00',
  'tips_enabled': false,
  'tolls_paid_back': '84.00',
  'period_balance': '0.00',
  'balance_before': '216.00',
  'other_changes': '0.00',
  'balance_now': '216.00',
};

Future<void> _pump(WidgetTester tester, Map<String, dynamic> period) async {
  setPhoneSurface(tester);
  tester.view.physicalSize = const Size(1080, 3200);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        payoutReadyProvider.overrideWith((ref) => false),
        payoutSetupProvider.overrideWith((ref) => null),
        earningsNotifierProvider.overrideWith(_Earnings.new),
        driverEarningsPeriodProvider.overrideWith((ref, _) async => period),
        payoutPlanProvider.overrideWith((ref) async => null),
        feePlanProvider.overrideWith((ref) async => null),
        feeNoteProvider.overrideWith((ref) async => null),
      ],
      child: sgApp(const DriverEarningsTab()),
    ),
  );
  await tester.pump();
  await tester.pump();
}

String _value(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data ?? '';

void main() {
  setUpAll(() => initializeDateFormatting('en'));

  testWidgets('the card reads as a sum, in order', (tester) async {
    await _pump(tester, _today);
    final labels = [
      'You earned',
      'Tolls paid back',
      'Cash you collected',
      "Today's balance",
      'Balance from before',
      'Waiting for payout setup',
    ];
    final ys = [
      for (final l in labels) tester.getTopLeft(find.text(l).last).dy,
    ];
    expect(ys, orderedEquals([...ys]..sort()), reason: '$labels');
    expect(_value(tester, 'earn_tolls'), contains('84'));
    expect(_value(tester, 'earn_tolls'), startsWith('+'));
    expect(_value(tester, 'earn_period_balance'), contains('0'));
    expect(_value(tester, 'earn_balance_before'), contains('216'));
    expect(_value(tester, 'earn_ready'), contains('216'));
  });

  testWidgets('no Tips line, no repeated Trip fares, no zero other line', (
    tester,
  ) async {
    await _pump(tester, _today);
    expect(find.text('Tips'), findsNothing);
    expect(find.text('Trip fares'), findsNothing);
    expect(find.byKey(const Key('earn_other_changes')), findsNothing);
  });

  testWidgets('a payout in the period shows so the lines still add up', (
    tester,
  ) async {
    await _pump(tester, {
      ..._today,
      'other_changes': '-500.00',
      'balance_now': '-284.00',
    });
    expect(_value(tester, 'earn_other_changes'), startsWith('−'));
    expect(_value(tester, 'earn_other_changes'), contains('500'));
  });

  testWidgets('a tips market keeps its Tips line', (tester) async {
    await _pump(tester, {..._today, 'tips_enabled': true, 'tips': '4.00'});
    expect(find.text('Tips'), findsOneWidget);
  });
}
