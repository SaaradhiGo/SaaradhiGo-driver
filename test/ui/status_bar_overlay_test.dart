/// The black driver bar (Home, Earnings) always gets light status-bar icons;
/// a light-background screen keeps dark icons.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/main.dart';
import 'package:saaradhigo_driver/ui/driver_shell.dart';
import 'package:saaradhigo_driver/ui/sg_text.dart';
import 'package:saaradhigo_driver/ui/sg_tokens.dart';

import '../support/driver_ui_fixtures.dart';

SystemUiOverlayStyle _styleOver(WidgetTester tester, Finder bar) {
  final region = find.ancestor(
    of: bar,
    matching: find.byWidgetPredicate(
      (w) => w is AnnotatedRegion<SystemUiOverlayStyle>,
    ),
  );
  return tester
      .widget<AnnotatedRegion<SystemUiOverlayStyle>>(region.first)
      .value;
}

void main() {
  _routeTests();
  testWidgets('Home: black bar draws light status-bar icons', (tester) async {
    setPhoneSurface(tester);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(sgApp(homeFrame(online: true)));
    await tester.pump();
    final style = _styleOver(tester, find.byKey(const Key('driver_top_bar')));
    expect(style.statusBarIconBrightness, Brightness.light);
    expect(style.statusBarColor, Colors.transparent);
  });

  testWidgets('Earnings: titled black bar draws light status-bar icons', (
    tester,
  ) async {
    setPhoneSurface(tester);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(sgApp(const DriverTopBar(title: 'Earnings')));
    final style = _styleOver(tester, find.byKey(const Key('driver_top_bar')));
    expect(style.statusBarIconBrightness, Brightness.light);
  });

  testWidgets('a light AppBar keeps dark icons', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(useMaterial3: true),
        home: Scaffold(appBar: AppBar(title: const Text('Documents'))),
      ),
    );
    final region = find.descendant(
      of: find.byType(AppBar),
      matching: find.byWidgetPredicate(
        (w) => w is AnnotatedRegion<SystemUiOverlayStyle>,
      ),
    );
    final style = tester
        .widget<AnnotatedRegion<SystemUiOverlayStyle>>(region.first)
        .value;
    expect(style.statusBarIconBrightness, Brightness.dark);
  });
}

/// What the engine would be told at the top edge and at the bottom edge.
(SystemUiOverlayStyle?, SystemUiOverlayStyle?) _edges(WidgetTester tester) {
  final view = tester.binding.renderViews.first;
  final layer = view.debugLayer!;
  final w = view.size.width / 2;
  return (
    layer.find<SystemUiOverlayStyle>(Offset(w, 1)),
    layer.find<SystemUiOverlayStyle>(Offset(w, view.size.height - 1)),
  );
}

void _routeTests() {
  testWidgets('Home then a light screen with no AppBar: icons go dark again', (
    tester,
  ) async {
    setPhoneSurface(tester);
    addTearDown(tester.view.reset);
    final light = SaaradhiGoDriverApp.overlayStyleFor(SgPalette.light);
    final key = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: key,
        theme: sgDarkTheme(),
        builder: (context, child) =>
            AnnotatedRegion<SystemUiOverlayStyle>(value: light, child: child!),
        home: Scaffold(body: homeFrame(online: true)),
      ),
    );
    await tester.pump();
    var (top, bottom) = _edges(tester);
    expect(top?.statusBarIconBrightness, Brightness.light);
    expect(bottom?.systemNavigationBarIconBrightness, Brightness.dark);

    key.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('Login')),
      ),
    );
    await tester.pumpAndSettle();
    (top, bottom) = _edges(tester);
    expect(top?.statusBarIconBrightness, Brightness.dark);
    expect(bottom?.systemNavigationBarIconBrightness, Brightness.dark);
    expect(bottom?.systemNavigationBarColor, light.systemNavigationBarColor);
  });
}
