import 'package:saaradhigo_driver/features/earnings/presentation/providers/tier3_providers.dart';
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

final _us = <String, dynamic>{
  ..._today,
  'currency': 'USD',
  'gross': '23.65',
  'net': '23.65',
  'earned': '23.65',
  'tips_enabled': true,
  'tips': '0.00',
};

Future<void> _pump(
  WidgetTester tester,
  Map<String, dynamic> period, {
  Map<String, dynamic>? feePlan,
  Map<String, dynamic>? setup,
}) async {
  setPhoneSurface(tester);
  tester.view.physicalSize = const Size(1080, 3200);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        payoutReadyProvider.overrideWith((ref) => false),
        balancePayoutSetupProvider.overrideWith((ref) async => null),
        payoutSetupProvider.overrideWith((ref) => setup),
        earningsNotifierProvider.overrideWith(_Earnings.new),
        driverEarningsPeriodProvider.overrideWith((ref, _) async => period),
        payoutPlanProvider.overrideWith((ref) async => null),
        feePlanProvider.overrideWith((ref) async => feePlan),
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

  testWidgets('Trip fares shows only when it differs from You earned', (
    tester,
  ) async {
    await _pump(tester, {
      ..._today,
      'commission': '100.00',
      'earned': '1430.00',
    });
    expect(find.text('Trip fares'), findsOneWidget);
  });

  testWidgets('11 Dec: no line above the first row, one between rows', (
    tester,
  ) async {
    await _pump(tester, _us);
    int lines(String label) => tester
        .widgetList<DecoratedBox>(
          find.ancestor(
            of: find.text(label).last,
            matching: find.byWidgetPredicate(
              (w) =>
                  w is DecoratedBox &&
                  w.decoration is BoxDecoration &&
                  (w.decoration as BoxDecoration).border is Border &&
                  ((w.decoration as BoxDecoration).border as Border).top !=
                      BorderSide.none,
            ),
          ),
        )
        .length;
    // The card's own outline is the one line every row sits inside.
    expect(lines('Tips'), lines('You earned') - 1);
  });

  testWidgets('US: equal fares and earned hide Trip fares', (tester) async {
    await _pump(tester, _us);
    expect(find.text('Trip fares'), findsNothing);
  });

  testWidgets('US: a tip brings Trip fares back, in dollars', (tester) async {
    await _pump(tester, {..._us, 'tips': '2.00', 'earned': '25.65'});
    expect(find.text('Trip fares'), findsOneWidget);
    expect(find.textContaining(r'$23.65'), findsWidgets);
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

  // 2 Dec review: under a daily fee plan "You earned" is before today's fee.
  Map<String, dynamic> plan(int feeMinor) => {
    'plan': {'plan_type': 'fair_share', 'currency': 'INR'},
    'today': {'fee_minor': feeMinor, 'currency': 'INR'},
  };
  testWidgets("today reads before today's platform fee, with the fee", (
    tester,
  ) async {
    await _pump(tester, _today, feePlan: plan(1000));
    expect(
      find.textContaining(
        "before today's platform fee (₹10, taken with the day's fees)",
      ),
      findsOneWidget,
    );
    expect(find.textContaining('after platform fee'), findsNothing);
  });
  testWidgets('no fee yet today says so, not ₹0', (tester) async {
    await _pump(tester, _today, feePlan: plan(0));
    expect(find.textContaining('no platform fee so far today'), findsOneWidget);
    expect(find.textContaining('(₹0'), findsNothing);
  });

  testWidgets('2 Dec review: nothing for the driver to do reads '
      '"Waiting for payouts to start"', (tester) async {
    await _pump(
      tester,
      _today,
      setup: {'step': 'activation', 'method': 'UPI ••orpay', 'action': null},
    );
    expect(find.text('Waiting for payouts to start'), findsOneWidget);
    expect(find.text('Waiting for payout setup'), findsNothing);
  });
}
