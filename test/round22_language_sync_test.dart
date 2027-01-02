// Round 22 (US phone, TV-270101-MU3A): a Spanish driver got English pushes and
// server texts because the driver app never told the account its language.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/core/theme/locale_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the chosen language is what goes to the account', () async {
    SharedPreferences.setMockInitialValues({});
    await LocaleController.restore(systemLanguage: 'en');
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final sent = <String>[];
    final notifier = c.read(localeControllerProvider.notifier);
    await notifier.setLocale(const Locale('te'));
    await notifier.syncToAccount(send: (code) async => sent.add(code));
    expect(sent, ['te']);
  });

  test('a failed send never throws', () async {
    SharedPreferences.setMockInitialValues({});
    await LocaleController.restore(systemLanguage: 'en');
    final c = ProviderContainer();
    addTearDown(c.dispose);
    await c
        .read(localeControllerProvider.notifier)
        .syncToAccount(send: (_) async => throw Exception('offline'));
  });
}
