/// 23 Dec: signing in as another driver after a sign-out showed the previous
/// driver's name, phone and vehicle. Each session now gets its own container.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/core/session/session_root.dart';
import 'package:saaradhigo_driver/features/auth/presentation/providers/auth_state.dart';
import 'package:saaradhigo_driver/main.dart' show sessionEnded;

class _Signed extends Notifier<bool> {
  @override
  bool build() => true;
  void signOut() => state = false;
}

final _signedIn = NotifierProvider<_Signed, bool>(_Signed.new);

class _Name extends Notifier<String> {
  @override
  String build() => 'nobody';
  void set(String v) => state = v;
}

final _profileName = NotifierProvider<_Name, String>(_Name.new);

class _Shows extends ConsumerWidget {
  const _Shows();
  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      Text(ref.watch(_profileName), textDirection: TextDirection.ltr);
}

void main() {
  testWidgets('a session end swaps in an empty container', (tester) async {
    final first = ProviderContainer();
    var created = 0;
    await tester.pumpWidget(
      SessionRoot<bool>(
        initial: first,
        create: () async {
          created++;
          return ProviderContainer();
        },
        session: _signedIn,
        resetWhen: (previous, next) => previous == true && next == false,
        child: const _Shows(),
      ),
    );
    first.read(_profileName.notifier).set('Daniel Hayes');
    await tester.pump();
    expect(find.text('Daniel Hayes'), findsOneWidget);

    first.read(_signedIn.notifier).signOut();
    await tester.pumpAndSettle();
    expect(created, 1);
    expect(find.text('Daniel Hayes'), findsNothing);
    expect(find.text('nobody'), findsOneWidget);
  });

  test('only a signed-in session becoming signed-out ends it', () {
    const out = AuthUnauthenticated();
    expect(sessionEnded(const AuthUnknown(), out), isFalse);
    expect(sessionEnded(null, out), isFalse);
    expect(sessionEnded(const AuthAuthenticated(), out), isTrue);
    expect(
      sessionEnded(const AuthAuthenticated(), const AuthAuthenticated()),
      isFalse,
    );
  });
}
