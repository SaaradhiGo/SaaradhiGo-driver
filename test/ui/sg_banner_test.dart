import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/ui/sg_banner.dart';

Widget _app() => MaterialApp(
  home: Scaffold(
    body: Builder(
      builder: (c) => Column(
        children: [
          TextButton(
            onPressed: () => showSgBanner(c, 'First'),
            child: const Text('one'),
          ),
          TextButton(
            onPressed: () => showSgBanner(c, 'Second', error: true),
            child: const Text('two'),
          ),
        ],
      ),
    ),
    bottomSheet: const SizedBox(height: 200, child: Text('trip sheet')),
  ),
);

void main() {
  testWidgets('a banner shows one line at the top, under the status bar', (
    t,
  ) async {
    await t.pumpWidget(_app());
    await t.tap(find.text('one'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('First'), findsOneWidget);
    final top = t.getTopLeft(find.text('First')).dy;
    final sheetTop = t.getTopLeft(find.text('trip sheet')).dy;
    expect(top, lessThan(80));
    expect(t.getBottomLeft(find.text('First')).dy, lessThan(sheetTop));
  });

  testWidgets('a new banner replaces the old one; only one at a time', (
    t,
  ) async {
    await t.pumpWidget(_app());
    await t.tap(find.text('one'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await t.tap(find.text('two'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const Key('sg_banner')), findsOneWidget);
    expect(find.text('Second'), findsOneWidget);
    expect(find.text('First'), findsNothing);
  });

  testWidgets('a banner goes by itself after about three seconds', (t) async {
    await t.pumpWidget(_app());
    await t.tap(find.text('one'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('First'), findsOneWidget);
    await t.pump(kSgBannerDuration);
    await t.pump(const Duration(milliseconds: 600));
    expect(find.text('First'), findsNothing);
  });
}
