import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/domain/models/earning_model.dart';
import 'package:saaradhigo_driver/domain/models/earnings_summary_model.dart';
import 'package:saaradhigo_driver/domain/models/withdrawal_balance_model.dart';
import 'package:saaradhigo_driver/domain/models/withdrawal_model.dart';
import 'package:saaradhigo_driver/features/earnings/domain/repositories/earnings_repository.dart';
import 'package:saaradhigo_driver/features/earnings/presentation/providers/earnings_notifier.dart';
import 'package:saaradhigo_driver/features/earnings/presentation/providers/earnings_providers.dart';
import 'package:saaradhigo_driver/ui/driver_home_view.dart';

/// The summary fails on its first call only: a slow first request after sign-in.
class _FlakyRepo extends Fake implements EarningsRepository {
  int calls = 0;

  @override
  Future<EarningsSummaryModel> getEarningsSummary({
    String period = 'today',
  }) async {
    calls++;
    if (calls == 1) throw Exception('first call fails');
    return const EarningsSummaryModel(todayEarned: '273.00', todayTrips: 1);
  }

  @override
  Future<List<EarningModel>> getEarningsList({
    int page = 1,
    int pageSize = 20,
  }) async => [];
  @override
  Future<WithdrawalBalanceModel> getWithdrawalBalance() async =>
      throw Exception('unused');
  @override
  Future<List<WithdrawalModel>> getWithdrawalHistory({
    int page = 1,
    int pageSize = 20,
  }) async => [];
}

Widget _home({HomeBlocker? blocker, Widget? shiftCard}) => MaterialApp(
  home: Scaffold(
    body: DriverHomeView(
      map: const SizedBox.expand(),
      online: false,
      statusLabel: 'Offline',
      onMenu: () {},
      blocker: blocker,
      shiftCard: shiftCard,
      notices: const [Text('payout notice')],
    ),
  ),
);

void main() {
  test(
    'a failed first summary load is retried once before it counts',
    () async {
      final repo = _FlakyRepo();
      final container = ProviderContainer(
        overrides: [earningsRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);
      await container.read(earningsNotifierProvider.notifier).loadInitialData();
      final s = container.read(earningsNotifierProvider);
      expect(s.summary?.todayTrips, 1);
      expect(s.summaryFailed, isFalse);
      expect(repo.calls, 2);
    },
  );

  testWidgets('fleet shift card shown: no duplicate blocker banner', (t) async {
    await t.pumpWidget(
      _home(
        blocker: const HomeBlocker(title: 'Start your shift', body: 'b'),
        shiftCard: const Text('shift card'),
      ),
    );
    expect(find.byKey(const Key('home_blocker')), findsNothing);
    expect(find.text('payout notice'), findsOneWidget);
  });

  testWidgets('a blocker alone hides the notices: one banner', (t) async {
    await t.pumpWidget(
      _home(
        blocker: const HomeBlocker(title: 'Add a vehicle', body: 'b'),
      ),
    );
    expect(find.byKey(const Key('home_blocker')), findsOneWidget);
    expect(find.text('payout notice'), findsNothing);
  });
}
