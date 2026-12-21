/// First-launch language: the phone's language when it is te, hi or en,
/// otherwise English; a saved choice always wins.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/core/theme/locale_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<Locale> start(String system, {String? saved}) async {
    SharedPreferences.setMockInitialValues({LocaleController.prefsKey: ?saved});
    await LocaleController.restore(systemLanguage: system);
    return LocaleController.restored;
  }

  test('a phone in Telugu, Hindi or English starts in that language', () async {
    expect(await start('te'), const Locale('te'));
    expect(await start('hi'), const Locale('hi'));
    expect(await start('en'), const Locale('en'));
  });

  test('any other phone language starts in English', () async {
    expect(await start('fr'), const Locale('en'));
    expect(await start('ta'), const Locale('en'));
    expect(await start(''), const Locale('en'));
  });

  test('a saved choice wins over the phone language', () async {
    expect(await start('te', saved: 'en'), const Locale('en'));
    expect(await start('en', saved: 'hi'), const Locale('hi'));
    expect(await start('fr', saved: 'te'), const Locale('te'));
  });
}
