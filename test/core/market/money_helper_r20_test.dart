// Owner round 20: India whole rupees show no decimals, real paise stay; US
// always shows cents.
import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/core/market/market_config.dart';
import 'package:saaradhigo_driver/core/market/market_config_store.dart';
import 'package:saaradhigo_driver/core/market/market_format.dart';
import 'package:saaradhigo_driver/ui/driver_trip_views.dart' show exactMoney;

void main() {
  tearDown(
    () => MarketConfigStore.instance.debugSet(
      MarketConfig.builtIn,
      from: 'built-in',
    ),
  );

  test('INR whole and paise', () {
    MarketConfigStore.instance.debugSet(MarketConfig.builtIn, from: 'built-in');
    expect(marketAmount(598.00), '₹598');
    expect(marketAmount(216.46), '₹216.46');
    expect(exactMoney('598.00'), '₹598');
    expect(exactMoney('216.46'), '₹216.46');
  });

  test('USD always shows cents', () {
    MarketConfigStore.instance.debugSet(MarketConfig.usFallback);
    expect(marketAmount(8.5), r'$8.50');
    expect(marketAmount(8), r'$8.00');
    expect(exactMoney('8.50'), r'$8.50');
  });
}
