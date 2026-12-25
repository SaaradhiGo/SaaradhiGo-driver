import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/ui/close_own_route.dart';

/// Round 16: two offer sheets stacked for one offer. The lower one closing
/// itself must not pop the upper one and stay up on "Offer expired".
void main() {
  late BuildContext lower;
  late BuildContext upper;

  Future<void> twoSheets(WidgetTester tester) async {
    late BuildContext home;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (ctx) {
            home = ctx;
            return const Scaffold(body: Text('home'));
          },
        ),
      ),
    );
    showModalBottomSheet<void>(
      context: home,
      builder: (ctx) {
        lower = ctx;
        return const Text('lower sheet');
      },
    );
    await tester.pumpAndSettle();
    showModalBottomSheet<void>(
      context: home,
      builder: (ctx) {
        upper = ctx;
        return const Text('upper sheet');
      },
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the lower sheet closes itself and leaves the upper one', (
    tester,
  ) async {
    await twoSheets(tester);

    expect(closeOwnRoute(lower), isTrue);
    await tester.pumpAndSettle();

    expect(find.text('lower sheet'), findsNothing);
    expect(find.text('upper sheet'), findsOneWidget);
  });

  testWidgets('the upper sheet closes with a normal pop', (tester) async {
    await twoSheets(tester);

    expect(closeOwnRoute(upper), isTrue);
    await tester.pumpAndSettle();

    expect(find.text('upper sheet'), findsNothing);
    expect(find.text('lower sheet'), findsOneWidget);
  });

  testWidgets('a closed sheet is not closed twice', (tester) async {
    await twoSheets(tester);
    final gone = upper;
    closeOwnRoute(gone);
    await tester.pumpAndSettle();

    expect(closeOwnRoute(gone), isFalse);
    await tester.pumpAndSettle();
    expect(find.text('lower sheet'), findsOneWidget);
  });
}
