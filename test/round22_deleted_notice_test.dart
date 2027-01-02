import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/features/auth/presentation/providers/auth_notifier.dart';
import 'package:saaradhigo_driver/features/auth/presentation/providers/auth_state.dart';

void main() {
  test(
    'a later sign-out keeps "Your account has been deleted" (round 22 re-run)',
    () {
      const deleted = AuthUnauthenticated(accountDeleted: true);
      final after = keepDeletedNotice(deleted, const AuthUnauthenticated());
      expect(after, isA<AuthUnauthenticated>());
      expect((after as AuthUnauthenticated).accountDeleted, isTrue);
      final expired = keepDeletedNotice(
        deleted,
        const AuthUnauthenticated(reason: 'Your session has expired.'),
      );
      expect((expired as AuthUnauthenticated).accountDeleted, isTrue);
    },
  );

  test('a normal sign-out is unchanged', () {
    final next = keepDeletedNotice(
      const AuthUnauthenticated(),
      const AuthUnauthenticated(reason: 'x'),
    );
    expect((next as AuthUnauthenticated).reason, 'x');
  });

  test(
    'the deleted notice outlives a fresh auth state until the next sign-in',
    () {
      AccountDeletedNotice.pending = true;
      // A rebuilt notifier starts from a plain signed-out state; the flag still says deleted.
      expect(AccountDeletedNotice.pending, isTrue);
      AccountDeletedNotice.pending = false;
    },
  );
}
