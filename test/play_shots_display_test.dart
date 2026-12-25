import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:saaradhigo_driver/core/utils/money_format.dart' as mf;
import 'package:saaradhigo_driver/ui/sg_format.dart';

/// Play-listing screenshot fixes (18 Dec): one minus style, document dates as
/// "31 Oct 2028", capitalised vehicle colour.
void main() {
  setUpAll(() async {
    await initializeDateFormatting('en');
    await initializeDateFormatting('hi');
    await initializeDateFormatting('te');
  });

  test('negative money uses U+2212 before the symbol, everywhere', () {
    expect(mf.formatMoney(-120, 'INR'), '−₹120');
    expect(mf.formatMoney(-4.5, 'USD'), '−\$4.50');
    expect(mf.formatMoney(120, 'INR'), '₹120');
    expect(sgMoney(-120, currency: 'INR'), '−₹120');
    expect(sgMoney(-4.5, currency: 'USD', whole: false), '−\$4.50');
    expect(sgMinus('₹30'), '−₹30');
    expect(sgMoney(-0.4, currency: 'INR'), '₹0');
  });

  test('document dates read d MMM yyyy in every supported language', () {
    expect(sgDocDateText('2028-10-31', languageCode: 'en'), '31 Oct 2028');
    expect(
      sgDocDateText('2028-10-31T10:00:00Z', languageCode: 'en'),
      '31 Oct 2028',
    );
    expect(
      sgDocDateText('2028-10-31', languageCode: 'hi'),
      isNot(contains('/')),
    );
    expect(sgDocDateText('2028-10-31', languageCode: 'te'), contains('2028'));
    // The day as written, never shifted through UTC.
    expect(
      sgDocDateText('2028-10-31T00:00:00+05:30', languageCode: 'en'),
      '31 Oct 2028',
    );
    expect(
      sgDocDateText('2028-10-31T23:30:00-08:00', languageCode: 'en'),
      '31 Oct 2028',
    );
    expect(sgDocDateText('soon'), 'soon');
    expect(sgDocDateText(null), '');
  });

  test('vehicle colour is capitalised at display', () {
    expect(sgColour('silver'), 'Silver');
    expect(sgColour(' dark GREY '), 'Dark Grey');
    expect(sgColour(null), '');
  });
}
