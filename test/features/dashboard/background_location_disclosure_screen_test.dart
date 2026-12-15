import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/features/dashboard/presentation/widgets/background_location_disclosure_screen.dart';
import 'package:saaradhigo_driver/l10n/app_localizations.dart';

import '../../support/driver_ui_fixtures.dart';

Widget _host(Widget child, {Locale locale = const Locale('en')}) =>
    ProviderScope(
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: child,
      ),
    );

void _size(WidgetTester t, double w, double h) {
  t.view.physicalSize = Size(w, h);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
}

void main() {
  group('BackgroundLocationDisclosureScreen', () {
    testWidgets(
      'says what, why, when and not for ads, with Accept and Not now',
      (tester) async {
        _size(tester, 360, 640);
        await tester.pumpWidget(
          _host(
            BackgroundLocationDisclosureScreen(
              requestOverride: () async => true,
            ),
          ),
        );
        final l = AppLocalizations.of(tester.element(find.byType(Scaffold)));
        for (final s in [
          l.bgLocTitle,
          l.bgLocWhat,
          l.bgLocWhy,
          l.bgLocWhen,
          l.bgLocNoAds,
          l.bgLocAccept,
          l.bgLocNotNow,
        ]) {
          expect(find.text(s), findsOneWidget, reason: s);
        }
        // The words Play looks for.
        expect(l.bgLocWhat.toLowerCase(), contains('app is closed'));
        expect(
          l.bgLocWhen.toLowerCase(),
          contains('only while you are online'),
        );
        expect(l.bgLocNoAds.toLowerCase(), contains('advertising'));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('Not now closes it, reports a dismissal and asks for nothing', (
      tester,
    ) async {
      _size(tester, 360, 640);
      var dismissed = false, granted = false;
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => BackgroundLocationDisclosureScreen.show(
                context,
                onDismiss: () => dismissed = true,
                onGranted: () => granted = true,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('bg_location_title')), findsOneWidget);
      await tester.tap(find.byKey(const Key('bg_location_not_now')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('bg_location_title')), findsNothing);
      expect(dismissed, isTrue);
      expect(granted, isFalse);
    });

    testWidgets('Accept closes it and only then makes the OS request', (
      tester,
    ) async {
      _size(tester, 360, 640);
      final order = <String>[];
      await tester.pumpWidget(
        _host(
          BackgroundLocationDisclosureScreen(
            requestOverride: () async {
              order.add('os');
              return true;
            },
            onGranted: () => order.add('granted'),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('bg_location_accept')));
      await tester.pumpAndSettle();
      expect(order, ['os', 'granted']);
    });

    for (final size in const [
      Size(360, 480),
      Size(360, 640),
      Size(390, 844),
      Size(768, 1024),
    ]) {
      for (final lang in const ['en', 'hi', 'te']) {
        testWidgets(
          'no overflow at ${size.width.toInt()}x${size.height.toInt()} in $lang',
          (tester) async {
            _size(tester, size.width, size.height);
            await tester.pumpWidget(
              _host(
                BackgroundLocationDisclosureScreen(
                  requestOverride: () async => true,
                ),
                locale: Locale(lang),
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            await tester.ensureVisible(
              find.byKey(const Key('bg_location_accept')),
            );
            expect(find.byKey(const Key('bg_location_accept')), findsOneWidget);
          },
        );
      }
    }

    // Rendered screenshots for review; only when DISCLOSURE_SHOTS_DIR is set.
    final shots = Platform.environment['DISCLOSURE_SHOTS_DIR'];
    testWidgets('screenshots', skip: shots == null, (tester) async {
      await tester.runAsync(() async {
        await loadSgFonts();
        final icons = File(
          '${Platform.environment['FLUTTER_ROOT'] ?? 'C:/src/flutter'}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
        );
        final loader = FontLoader('MaterialIcons')
          ..addFont(
            Future.value(ByteData.sublistView(await icons.readAsBytes())),
          );
        await loader.load();
      });
      for (final size in const [
        Size(360, 640),
        Size(390, 844),
        Size(768, 1024),
      ]) {
        for (final lang in const ['en', 'hi', 'te']) {
          if (size.width != 390 && lang != 'en') continue;
          _size(tester, size.width, size.height);
          final key = GlobalKey();
          await tester.pumpWidget(
            RepaintBoundary(
              key: key,
              child: _host(
                BackgroundLocationDisclosureScreen(
                  requestOverride: () async => true,
                ),
                locale: Locale(lang),
              ),
            ),
          );
          await tester.pumpAndSettle();
          await tester.runAsync(() async {
            final boundary =
                key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            final image = await boundary.toImage(pixelRatio: 2);
            final bytes = (await image.toByteData(
              format: ui.ImageByteFormat.png,
            ))!;
            await File(
              '$shots/disclosure_${lang}_${size.width.toInt()}x${size.height.toInt()}.png',
            ).writeAsBytes(bytes.buffer.asUint8List());
          });
        }
      }
    });
  });
}
