/// Every onboarding step has a way out: Sign out in the app-bar menu, and a
/// visible Sign out on the "0 of 6 steps" screen. It asks first, then signs out
/// and the app returns to sign-in.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/features/auth/presentation/providers/auth_notifier.dart';
import 'package:saaradhigo_driver/features/auth/presentation/providers/auth_state.dart';
import 'package:saaradhigo_driver/features/requirements/get_ready_screen.dart';
import 'package:saaradhigo_driver/features/requirements/requirements_api.dart';
import 'package:saaradhigo_driver/l10n/app_localizations.dart';

class _Auth extends AuthNotifier {
  static int logouts = 0;

  @override
  AuthState build() => const AuthUnknown();

  @override
  Future<void> logout({bool accountDeleted = false}) async {
    logouts++;
    state = const AuthUnauthenticated();
  }
}

Map<String, dynamic> _json() => {
  'config': {
    'country': 'US',
    'languages': ['en'],
  },
  'checklist': {
    'items': [],
    'done': 0,
    'total': 6,
    'blocking': [],
    'approved': false,
    'next_step': 'personal',
    'steps': [
      for (var i = 1; i <= 6; i++) {'key': 'step$i', 'number': i},
    ],
  },
};

class _App extends ConsumerWidget {
  const _App();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final signedOut = ref.watch(authNotifierProvider) is AuthUnauthenticated;
    return MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: signedOut
          ? const Scaffold(body: Text('SIGN_IN_SCREEN'))
          : const GetReadyScreen(),
    );
  }
}

Future<void> _pump(WidgetTester tester) async {
  _Auth.logouts = 0;
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authNotifierProvider.overrideWith(_Auth.new),
        requirementsProvider.overrideWith(
          (ref) async => Requirements.fromJson(_json()),
        ),
      ],
      child: const _App(),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the 0-of-6 screen shows a visible Sign out; confirm signs out', (
    tester,
  ) async {
    await _pump(tester);
    expect(find.byKey(const Key('req_progress')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('signout_button')));
    await tester.tap(find.byKey(const Key('signout_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('signout_dialog')), findsOneWidget);
    expect(_Auth.logouts, 0);
    await tester.tap(find.byKey(const Key('signout_confirm')));
    await tester.pumpAndSettle();
    expect(_Auth.logouts, 1);
    expect(find.text('SIGN_IN_SCREEN'), findsOneWidget);
  });

  testWidgets('the app-bar menu signs out too; cancel stays signed in', (
    tester,
  ) async {
    await _pump(tester);
    await tester.tap(find.byKey(const Key('signout_menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('signout_menu_item')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('signout_cancel')));
    await tester.pumpAndSettle();
    expect(_Auth.logouts, 0);
    expect(find.byKey(const Key('req_progress')), findsOneWidget);

    await tester.tap(find.byKey(const Key('signout_menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('signout_menu_item')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('signout_confirm')));
    await tester.pumpAndSettle();
    expect(_Auth.logouts, 1);
    expect(find.text('SIGN_IN_SCREEN'), findsOneWidget);
  });
}
