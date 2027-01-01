import 'package:saaradhigo_driver/features/earnings/presentation/providers/tier3_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:saaradhigo_driver/core/theme/app_theme.dart';
import 'package:saaradhigo_driver/domain/models/withdrawal_balance_model.dart';
import 'package:saaradhigo_driver/features/earnings/presentation/providers/earnings_notifier.dart';
import 'package:saaradhigo_driver/features/earnings/presentation/providers/earnings_providers.dart';
import 'package:saaradhigo_driver/features/earnings/presentation/widgets/withdraw_options.dart';
import 'package:saaradhigo_driver/features/earnings/presentation/widgets/withdrawal_request_bottom_sheet.dart';
import 'package:saaradhigo_driver/features/requirements/requirements_api.dart';
import 'package:saaradhigo_driver/l10n/app_localizations.dart';

class _FakeEarningsNotifier extends EarningsNotifier {
  _FakeEarningsNotifier(this.seed);
  final EarningsState seed;
  double? submittedAmount;

  @override
  EarningsState build() => seed;

  @override
  Future<bool> requestWithdrawal(double amount) async {
    submittedAmount = amount;
    return true;
  }
}

/// The QA India driver of round 6: ₹232, minimum ₹100, paid in three days.
final _ready = WithdrawalBalanceModel(
  availableBalance: 232.0,
  minimumWithdrawal: 100.0,
  currency: 'INR',
  nextPayoutAt: DateTime.now().add(const Duration(days: 3)).toIso8601String(),
  instantProvider: 'RazorpayX',
  saaradhigoFee: '0',
  instantAvailable: true,
);

void main() {
  group('quickAmounts', () {
    test('25% and 50% rounded down, each at least the minimum', () {
      expect(quickAmounts(8200, 500), [2000, 4100]);
      expect(quickAmounts(1741, 100), [430, 870]);
    });
    test('drops a share below the minimum, and all below the minimum', () {
      expect(quickAmounts(232, 100), [110]);
      expect(quickAmounts(150, 100), isEmpty);
      expect(quickAmounts(80, 100), isEmpty);
      expect(quickAmounts(0, 100), isEmpty);
    });
    test('never above the balance; a decimal balance keeps its decimals', () {
      for (final b in [101.0, 199.0, 999.0, 23.75, 12345.0]) {
        for (final v in quickAmounts(b, 1)) {
          expect(v, lessThan(b));
        }
      }
      expect(amountText(23.75), '23.75');
      expect(amountText(232), '232');
    });
  });

  group('WithdrawalRequestBottomSheet', () {
    late _FakeEarningsNotifier notifier;

    Future<void> pumpSheet(
      WidgetTester tester,
      WithdrawalBalanceModel balance, {
      Size size = const Size(390, 844),
      Locale locale = const Locale('en'),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      notifier = _FakeEarningsNotifier(
        EarningsState(withdrawalBalance: balance),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            earningsNotifierProvider.overrideWith(() => notifier),
            payoutSetupProvider.overrideWithValue(null),
            balancePayoutSetupProvider.overrideWith((ref) async => null),
          ],
          child: MaterialApp(
            locale: locale,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            theme: AppTheme.darkTheme,
            home: const Scaffold(body: WithdrawalRequestBottomSheet()),
          ),
        ),
      );
      await tester.pump();
    }

    Finder confirm() => find.byKey(const Key('withdraw_confirm'));
    bool confirmEnabled(WidgetTester tester) =>
        tester
            .widget<ElevatedButton>(
              find.descendant(
                of: confirm(),
                matching: find.byType(ElevatedButton),
              ),
            )
            .onPressed !=
        null;

    testWidgets('normal: amounts from the balance, payout day, provider fee', (
      tester,
    ) async {
      await pumpSheet(tester, _ready);
      expect(find.text('Withdraw money'), findsOneWidget);
      expect(find.text('Available to withdraw'), findsOneWidget);
      expect(find.text('₹232'), findsOneWidget);
      expect(find.text('₹500'), findsNothing);
      expect(find.text('₹1,000'), findsNothing);
      expect(find.byKey(const Key('withdraw_quick_110')), findsOneWidget);
      expect(find.byKey(const Key('withdraw_block')), findsNothing);
      expect(find.textContaining('Paid automatically on '), findsOneWidget);
      expect(
        find.textContaining('only the RazorpayX transfer fee'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('withdraw_quick_max')));
      await tester.pump();
      expect(find.text('232'), findsOneWidget);
      await tester.ensureVisible(confirm());
      expect(find.text('Confirm withdrawal'), findsOneWidget);
      await tester.tap(confirm());
      await tester.pump();
      expect(notifier.submittedAmount, 232.0);
    });

    testWidgets('no payout details: says the fix, button, Confirm off', (
      tester,
    ) async {
      await pumpSheet(
        tester,
        _ready.copyWith(
          withdrawalsAvailable: false,
          blockCode: 'PAYOUT_DETAILS_MISSING',
        ),
      );
      expect(
        find.text('Add your bank account or UPI to withdraw.'),
        findsOneWidget,
      );
      expect(find.text('Add payout details'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(confirmEnabled(tester), isFalse);
    });

    testWidgets('payout account not active (the QA 400): said up front', (
      tester,
    ) async {
      await pumpSheet(
        tester,
        _ready.copyWith(
          withdrawalsAvailable: false,
          blockCode: 'PAYOUTS_NOT_ACTIVE',
        ),
      );
      expect(
        find.text(
          "Your payout account is being set up. You can withdraw once it's active.",
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('withdraw_block_action')), findsNothing);
      expect(confirmEnabled(tester), isFalse);
    });

    testWidgets('not available in the area', (tester) async {
      await pumpSheet(
        tester,
        _ready.copyWith(
          withdrawalsAvailable: false,
          blockCode: 'WITHDRAWALS_NOT_AVAILABLE',
        ),
      );
      expect(
        find.text("Payouts aren't available yet in your area."),
        findsOneWidget,
      );
      expect(confirmEnabled(tester), isFalse);
    });

    testWidgets("an unknown refusal is said in the server's words", (
      tester,
    ) async {
      await pumpSheet(
        tester,
        _ready.copyWith(
          withdrawalsAvailable: false,
          message: 'Server says no.',
        ),
      );
      expect(find.text('Server says no.'), findsOneWidget);
      expect(confirmEnabled(tester), isFalse);
    });

    testWidgets('below the minimum: says how much is needed, Confirm off', (
      tester,
    ) async {
      await pumpSheet(tester, _ready.copyWith(availableBalance: 80));
      expect(
        find.text('You need at least ₹100 to withdraw. You have ₹80.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('withdraw_quick_max')), findsNothing);
      expect(confirmEnabled(tester), isFalse);
    });

    testWidgets('a large balance at 360 wide: amounts never wrap', (
      tester,
    ) async {
      await pumpSheet(
        tester,
        _ready.copyWith(availableBalance: 125000),
        size: const Size(360, 640),
      );
      for (final key in [
        'withdraw_quick_31000',
        'withdraw_quick_62500',
        'withdraw_quick_max',
      ]) {
        final chip = find.byKey(Key(key));
        expect(chip, findsOneWidget);
        final text = tester.widget<Text>(
          find.descendant(of: chip, matching: find.byType(Text)),
        );
        expect(text.maxLines, 1);
        expect(text.softWrap, isFalse);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('Telugu: the sheet and its fix are in Telugu', (tester) async {
      await pumpSheet(
        tester,
        _ready.copyWith(
          withdrawalsAvailable: false,
          blockCode: 'PAYOUT_DETAILS_MISSING',
        ),
        locale: const Locale('te'),
      );
      expect(find.text('డబ్బు విత్‌డ్రా చేయండి'), findsOneWidget);
      expect(find.text('పేఅవుట్ వివరాలు జోడించండి'), findsOneWidget);
    });

    // THE FEE RULE: the fee line is the server's text, shown only when the
    // server charges a fee (and then the provider-only line is not claimed).
    testWidgets('shows the transfer fee exactly as the API says it', (
      tester,
    ) async {
      await pumpSheet(
        tester,
        _ready.copyWith(
          availableBalance: 5000,
          minimumWithdrawal: 500,
          feePercent: 1.5,
          feeDisplay: '1.5%',
        ),
      );
      expect(find.text('Transfer fee'), findsOneWidget);
      expect(find.text('1.5%'), findsOneWidget);
      expect(
        find.textContaining('Minimum withdrawal is \u20B9500.'),
        findsOneWidget,
      );
    });

    testWidgets('shows no fee text at all when the server names none', (
      tester,
    ) async {
      await pumpSheet(
        tester,
        const WithdrawalBalanceModel(
          availableBalance: 5000.0,
          minimumWithdrawal: 500.0,
          currency: 'INR',
        ),
      );
      expect(find.textContaining('fee'), findsNothing);
      expect(find.textContaining('Fee'), findsNothing);
      expect(
        find.textContaining('Minimum withdrawal is \u20B9500.'),
        findsOneWidget,
      );
    });
    testWidgets('no provider-fee line where Withdraw now is off', (
      tester,
    ) async {
      await pumpSheet(tester, _ready.copyWith(instantAvailable: false));
      expect(find.byKey(const Key('withdraw_early_fee')), findsNothing);
      expect(find.byKey(const Key('withdraw_next_payout')), findsOneWidget);
    });

    testWidgets('the 7-day wait: says the day, Confirm off', (tester) async {
      await pumpSheet(
        tester,
        _ready.copyWith(blocked: true, blockRemainingSeconds: 3 * 86400),
      );
      expect(find.textContaining('You can withdraw again on '), findsOneWidget);
      expect(confirmEnabled(tester), isFalse);
    });

    testWidgets('on hold: the neutral words only, Confirm off', (tester) async {
      await pumpSheet(
        tester,
        _ready.copyWith(
          withdrawalsAvailable: false,
          blockCode: 'PAYOUT_ON_HOLD',
          message:
              'Your payouts are on hold right now. Please contact support.',
        ),
      );
      expect(find.text(kPayoutOnHoldMessage), findsOneWidget);
      expect(find.textContaining('support'), findsNothing);
      expect(confirmEnabled(tester), isFalse);
    });

    testWidgets('details just changed: says from when', (tester) async {
      await pumpSheet(
        tester,
        _ready.copyWith(
          withdrawalsAvailable: false,
          blockCode: 'PAYOUT_DETAILS_CHANGED',
          blockUntil: DateTime.now()
              .add(const Duration(hours: 20))
              .toUtc()
              .toIso8601String(),
        ),
      );
      expect(
        find.textContaining('For your safety, you can withdraw from '),
        findsOneWidget,
      );
      expect(confirmEnabled(tester), isFalse);
    });

    testWidgets('the fix button closes the sheet and opens Payout details', (
      tester,
    ) async {
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, _) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => WithdrawalRequestBottomSheet.show(context),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
          GoRoute(
            path: kPayoutDetailsRoute,
            builder: (_, _) => const Scaffold(body: Text('payout details')),
          ),
        ],
      );
      addTearDown(router.dispose);
      notifier = _FakeEarningsNotifier(
        EarningsState(
          withdrawalBalance: _ready.copyWith(
            withdrawalsAvailable: false,
            blockCode: 'PAYOUT_DETAILS_MISSING',
          ),
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [earningsNotifierProvider.overrideWith(() => notifier)],
          child: MaterialApp.router(
            routerConfig: router,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            theme: AppTheme.darkTheme,
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('withdraw_block_action')));
      await tester.pumpAndSettle();
      expect(find.byType(WithdrawalRequestBottomSheet), findsNothing);
      expect(find.text('payout details'), findsOneWidget);
    });
  });
}
