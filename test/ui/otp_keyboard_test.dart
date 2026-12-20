// Code-entry screen with the keyboard open: the heading, the code box and the
// Continue button are all fully visible above the keyboard, at 360x640 and
// 393x852, English and Telugu, even when the inset grows in steps.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/core/theme/app_theme.dart';
import 'package:saaradhigo_driver/features/auth/presentation/otp_verification_screen.dart';
import 'package:saaradhigo_driver/l10n/app_localizations.dart';
import 'package:saaradhigo_driver/shared/widgets/buttons.dart';
import 'package:saaradhigo_driver/ui/sg_layout.dart';
import 'package:saaradhigo_driver/ui/sg_text.dart';
import 'package:saaradhigo_driver/ui/sg_tokens.dart';

import '../support/driver_ui_fixtures.dart';

void main() {
  setUpAll(loadSgFonts);
  for (final size in const [Size(360, 640), Size(393, 852)]) {
    for (final lang in ['en', 'te']) {
      testWidgets('code entry, keyboard growing 100 to 300 at '
          '${size.width.toInt()}x${size.height.toInt()} $lang: box and Continue '
          'visible', (t) async {
        SgColors.use(SgPalette.light);
        SgText.useLanguage(lang);
        t.view.devicePixelRatio = 3.0;
        t.view.physicalSize = size * 3.0;
        t.view.padding = const FakeViewPadding(top: 84);
        t.view.viewPadding = const FakeViewPadding(top: 84);
        addTearDown(t.view.reset);
        await t.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.of(SgPalette.light),
              locale: Locale(lang),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              builder: (context, child) => SgLayoutScope(child: child!),
              home: const OtpVerificationScreen(phoneNumber: '+910000000000'),
            ),
          ),
        );
        await t.pump(const Duration(milliseconds: 300));
        for (final inset in [100.0, 150.0, 200.0, 250.0, 300.0]) {
          t.view.viewInsets = FakeViewPadding(bottom: inset * 3.0);
          await t.pump(const Duration(milliseconds: 16));
        }
        await t.pump(const Duration(milliseconds: 100));
        await t.pump(const Duration(milliseconds: 400));
        final visibleBottom = size.height - 300;
        final field = t.getRect(find.byType(TextFormField));
        final button = t.getRect(find.byType(PrimaryButton));
        final head = t.getRect(find.byType(Text).first);
        expect(field.top, greaterThanOrEqualTo(0));
        expect(field.bottom, lessThanOrEqualTo(visibleBottom));
        expect(button.bottom, lessThanOrEqualTo(visibleBottom));
        expect(button.top, greaterThan(field.bottom - 1));
        expect(head.top, greaterThanOrEqualTo(0));
        expect(t.takeException(), isNull);
      });
    }
  }
}
