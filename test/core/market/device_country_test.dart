/// Country default: SIM, then network, then the device locale; IN -> +91,
/// US -> +1, anything else -> +91. The lookups are injected, and a missing
/// platform channel (iOS, tests) reads as "unknown" so the locale decides.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/core/market/device_country.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<SignInCountry> detect({
    String? sim,
    String? network,
    String? locale,
  }) => detectSignInCountry(
    simIso: () async => sim,
    networkIso: () async => network,
    localeCountry: () => locale,
  );

  test('IN maps to +91, US to +1', () async {
    expect((await detect(sim: 'in')).dialPrefix, '+91');
    expect((await detect(sim: 'US')).dialPrefix, '+1');
  });

  test('any other country maps to +91', () async {
    expect((await detect(sim: 'gb')).dialPrefix, '+91');
    expect((await detect(network: 'de')).dialPrefix, '+91');
    expect((await detect(locale: 'FR')).dialPrefix, '+91');
  });

  test('empty everywhere maps to +91', () async {
    expect(await detect(), SignInCountry.india);
    expect(
      await detect(sim: '  ', network: '', locale: ''),
      SignInCountry.india,
    );
  });

  test('SIM beats network beats locale', () async {
    expect(
      await detect(sim: 'us', network: 'in', locale: 'IN'),
      SignInCountry.usa,
    );
    expect(
      await detect(sim: 'in', network: 'us', locale: 'US'),
      SignInCountry.india,
    );
    expect(
      await detect(sim: '', network: 'us', locale: 'IN'),
      SignInCountry.usa,
    );
    expect(await detect(network: 'in', locale: 'US'), SignInCountry.india);
    expect(await detect(locale: 'US'), SignInCountry.usa);
  });

  test('with no platform channel the locale decides', () async {
    expect(
      await detectSignInCountry(localeCountry: () => 'US'),
      SignInCountry.usa,
    );
    expect(
      await detectSignInCountry(localeCountry: () => null),
      SignInCountry.india,
    );
  });
}
