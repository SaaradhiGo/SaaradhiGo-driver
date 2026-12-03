import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/ui/sg_format.dart';

/// 2 Dec review: ₹0, never "-₹0" or "− ₹0", when an amount rounds to nothing.
void main() {
  test('a fee that rounds to nothing reads ₹0', () {
    expect(sgMoney(-0.4, currency: 'INR'), '₹0');
    expect(sgMinus(sgMoney(0.4, currency: 'INR')), '₹0');
    expect(sgMinus(sgMoney(30, currency: 'INR')), '− ₹30');
    expect(sgMinus(null), '');
  });
}
