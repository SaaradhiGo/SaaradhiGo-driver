/// Money and dates for the signed-in designs (2026-11-08): intl formats in
/// the user's language, the currency the API (or the market) names.
library;

import 'package:intl/intl.dart';
import 'package:timezone/data/latest_10y.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'sg_l10n.dart';

import '../core/market/market_config_store.dart';
import 'sg_text.dart';

/// The intl locale for the app language; Indian English for rupees in English.
String sgNumberLocale(String currency, [String? languageCode]) {
  final lang = languageCode ?? SgText.languageCode;
  if (lang == 'en' && currency == 'INR') return 'en_IN';
  // Spanish in the US: dollars read "$5", not "US$5".
  if (lang == 'es') return 'es_US';
  return lang;
}

/// India reads money in whole rupees (owner, 23 Nov); gateway fees, which are
/// formatted on their own lines, are the one exception.
bool sgWholeCurrency(String? code) =>
    (code ?? '').trim().toUpperCase() == 'INR';

/// Half up, away from zero for negatives: 176.5 -> 177, -176.5 -> -177.
double sgRoundHalfUp(double v) =>
    v < 0 ? -((-v) + 0.5).floorToDouble() : (v + 0.5).floorToDouble();

/// An amount the API returned, formatted in [currency] (default: the
/// market's). Whole units, or the currency's decimals when [whole] is false.
/// Null when [raw] is missing or does not parse: nothing is invented.
String? sgMoney(Object? raw, {String? currency, bool whole = true}) {
  if (raw == null) return null;
  final market = MarketConfigStore.instance.current;
  final value = raw is num
      ? raw.toDouble()
      : double.tryParse(market.stripSymbol('$raw').replaceAll(',', '').trim());
  if (value == null) return null;
  final code = (currency == null || currency.trim().isEmpty)
      ? market.currencyCode
      : currency.trim().toUpperCase();
  // India always reads in whole rupees, half up (owner, 23 Nov): "₹803",
  // never "₹803.00". Round 20 (owner): the US always shows cents ("$8.50",
  // "$0.00"), so [whole] no longer rounds dollars.
  final asWhole = sgWholeCurrency(code);
  final f = NumberFormat.simpleCurrency(
    locale: sgNumberLocale(code),
    name: code,
    decimalDigits: asWhole ? 0 : null,
  );
  final shown = asWhole ? sgRoundHalfUp(value) : value;
  // 2 Dec review: ₹0, never "-₹0" (-0.4 rounds to -0.0).
  return sgSignedMinus(f.format(shown == 0 ? 0.0 : shown));
}

/// The one minus style for money: the true minus sign (U+2212) before the
/// symbol, "−₹120" / "−$4.50". [text] with a leading ASCII hyphen gets it.
const String sgMinusSign = '\u2212';
String sgSignedMinus(String text) =>
    text.startsWith('-') ? '$sgMinusSign${text.substring(1)}' : text;

/// "−₹30" for an amount taken off; an amount that shows as zero carries no
/// sign, so a fee that rounds to nothing reads "₹0", never "−₹0".
String sgMinus(String? v) {
  if (v == null) return '';
  return RegExp(r'[1-9]').hasMatch(v) ? '$sgMinusSign$v' : v;
}

/// "Sun, 8 Nov" (with the year when it is not this year); "Sun, Nov 8" when
/// [country] is US.
String sgDay(
  DateTime d, {
  DateTime? now,
  String? languageCode,
  String? country,
}) {
  final n = now ?? sgMarketNow();
  final lang = languageCode ?? SgText.languageCode;
  final us = country == 'US';
  final pattern = d.year == n.year
      ? (us ? 'EEE, MMM d' : 'EEE, d MMM')
      : (us ? 'EEE, MMM d, y' : 'EEE, d MMM y');
  return DateFormat(pattern, lang).format(d);
}

/// Whether a trip reads as a US one: by its currency, else by the market.
bool sgIsUsTrip(String? currency) {
  final c = (currency ?? '').trim().toUpperCase();
  if (c.isEmpty) return MarketConfigStore.instance.current.countryCode == 'US';
  return c == 'USD';
}

/// "8/11" in India, "11/8" in the US market: the spoken day label of a chart bar.
String sgShortDate(DateTime d) =>
    sgIsUsTrip(null) ? '${d.month}/${d.day}' : '${d.day}/${d.month}';

/// One distance for every trip screen: "7.6 mi" for a US trip, "12.3 km" else.
String sgDistance(double km, {String? currency}) => sgIsUsTrip(currency)
    ? '${(km * 0.621371).toStringAsFixed(1)} ${sgStrings().unitMi}'
    : '${km.toStringAsFixed(1)} ${sgStrings().unitKm}';

/// The unit alone ("mi" / "km"), for a placeholder or a stat label.
String sgDistanceUnit({String? currency}) =>
    sgIsUsTrip(currency) ? sgStrings().unitMi : sgStrings().unitKm;

bool _tzReady = false;

/// The market's IANA zone (2 Dec review): IST in India, Boise in the USA (the only US market).
/// Every "today", chip and date range uses it, never the phone's own zone.
String sgMarketZone() => MarketConfigStore.instance.current.countryCode == 'US'
    ? 'America/Boise'
    : 'Asia/Kolkata';

/// Now, as the market's wall clock.
DateTime sgMarketNow([DateTime? instant]) =>
    sgInZone(instant ?? DateTime.now(), sgMarketZone());

/// The wall-clock time of [instant] in the IANA [zone]; device time when the
/// zone is missing or unknown.
DateTime sgInZone(DateTime instant, String? zone) {
  if (zone == null || zone.isEmpty) return instant.toLocal();
  try {
    if (!_tzReady) {
      tzdata.initializeTimeZones();
      _tzReady = true;
    }
    final t = tz.TZDateTime.from(instant, tz.getLocation(zone));
    return DateTime(t.year, t.month, t.day, t.hour, t.minute, t.second);
  } catch (_) {
    return instant.toLocal();
  }
}

/// The website's one date-and-time format (owner, 24 Nov), in the trip's own
/// zone with its name: "1 Dec 2026, 10:35 AM IST" (India) or
/// "Dec 1, 2026, 10:35 AM MST" (US). [timezone] is the trip's IANA zone; when
/// missing, India trips read in Asia/Kolkata. Null when [iso] does not parse.
String? sgStamp(
  String? iso, {
  String? currency,
  String? timezone,
  String? languageCode,
}) {
  final at = DateTime.tryParse((iso ?? '').trim());
  if (at == null) return null;
  final us = sgIsUsTrip(currency) || (timezone ?? '').startsWith('America/');
  final zone = (timezone ?? '').isNotEmpty
      ? timezone!
      : (us ? '' : 'Asia/Kolkata');
  final d = sgInZone(at, zone);
  final lang = languageCode ?? SgText.languageCode;
  final day = DateFormat(us ? 'MMM d, y' : 'd MMM y', lang).format(d);
  final time = DateFormat('h:mm a', lang).format(d).toUpperCase();
  final label = sgZoneLabel(at, zone);
  return '$day, $time${label.isEmpty ? '' : ' $label'}';
}

/// "IST" for India; the zone's own abbreviation at [instant] elsewhere
/// ("MST" in winter, "MDT" in summer). Empty when the zone is unknown.
String sgZoneLabel(DateTime instant, String zone) {
  if (zone.isEmpty) return '';
  if (zone == 'Asia/Kolkata' || zone == 'Asia/Calcutta') return 'IST';
  try {
    if (!_tzReady) {
      tzdata.initializeTimeZones();
      _tzReady = true;
    }
    return tz.TZDateTime.from(instant, tz.getLocation(zone)).timeZoneName;
  } catch (_) {
    return '';
  }
}

/// A trip's time in its own zone and market order: "Sat, Nov 14, 5:55 PM"
/// (US) or "Sun, 8 Nov · 9:12 am" (India, Asia/Kolkata). Null when unparsable.
String? sgTripDayTime(
  String? iso, {
  String? currency,
  String? timezone,
  DateTime? now,
  String? languageCode,
}) {
  final at = DateTime.tryParse((iso ?? '').trim());
  if (at == null) return null;
  final us = sgIsUsTrip(currency);
  final zone = (timezone ?? '').isNotEmpty
      ? timezone
      : (us ? null : 'Asia/Kolkata');
  final d = sgInZone(at, zone);
  final lang = languageCode ?? SgText.languageCode;
  if (!us) return sgDayTime(d, now: now, languageCode: lang);
  final day = sgDay(d, now: now, languageCode: lang, country: 'US');
  return '$day, ${DateFormat('h:mm a', lang).format(d)}';
}

/// "Sun, 8 Nov · 9:12 am" for list rows.
String sgDayTime(DateTime d, {DateTime? now, String? languageCode}) {
  final lang = languageCode ?? SgText.languageCode;
  final time = DateFormat('h:mm a', lang).format(d).toLowerCase();
  return '${sgDay(d, now: now, languageCode: lang)} · $time';
}

/// Driver area v2 (10 Nov): money with two decimals in [currency] (the
/// driver's); India in whole rupees (23 Nov). Null when [raw] does not parse.
String? sgMoney2(Object? raw, {String? currency}) {
  if (raw == null) return null;
  final value = raw is num ? raw.toDouble() : double.tryParse('$raw'.trim());
  if (value == null) return null;
  final code = (currency == null || currency.trim().isEmpty)
      ? MarketConfigStore.instance.current.currencyCode
      : currency.trim().toUpperCase();
  final locale = sgNumberLocale(code);
  final symbol = NumberFormat.simpleCurrency(
    locale: locale,
    name: code,
  ).currencySymbol;
  final whole = sgWholeCurrency(code);
  return NumberFormat.currency(
    locale: locale,
    name: code,
    symbol: symbol,
    decimalDigits: whole ? 0 : 2,
  ).format(whole ? sgRoundHalfUp(value) : value);
}

/// The market's numeric date: dd/MM/yyyy in India, MM/dd/yyyy in the USA.
String sgMarketDate(DateTime d, String? country) =>
    DateFormat(country == 'US' ? 'MM/dd/yyyy' : 'dd/MM/yyyy').format(d);

/// An ISO date from the API ("2027-03-09", or a full timestamp) in the market's
/// numeric order. The text unchanged when it is not a date; empty for null.
String sgMarketDateText(String? iso, String? country) {
  final raw = (iso ?? '').trim();
  if (raw.isEmpty) return '';
  final d = DateTime.tryParse(raw);
  return d == null ? raw : sgMarketDate(d, country);
}

/// A document's expiry or issue date, "31 Oct 2028" (US: "Oct 31, 2028"); the month
/// name follows the app language. The text unchanged when it is not a date;
/// empty for null.
String sgDocDateText(String? iso, {String? languageCode}) {
  final raw = (iso ?? '').trim();
  if (raw.isEmpty) return '';
  // The calendar date as written: "2028-10-31T00:00:00+05:30" is 31 Oct, never
  // shifted through UTC into 30 Oct.
  final day = raw.length >= 10 ? raw.substring(0, 10) : raw;
  final d = RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(day)
      ? DateTime.tryParse(day)
      : DateTime.tryParse(raw);
  if (d == null) return raw;
  // The US reads "Dec 18, 2029"; India keeps "18 Dec 2029".
  final us = MarketConfigStore.instance.current.countryCode == 'US';
  return DateFormat(
    us ? 'MMM d, yyyy' : 'd MMM yyyy',
    languageCode ?? SgText.languageCode,
  ).format(d);
}

/// How a trip was paid: Cash, Card (every US trip, and a card trip anywhere),
/// otherwise Digital (India's UPI and wallets keep that wording).
String sgPaymentLabel(String? method) {
  final m = (method ?? '').toUpperCase();
  if (m.contains('CASH')) return sgStrings().payCash;
  if (m.contains('CARD') ||
      MarketConfigStore.instance.current.countryCode == 'US') {
    return sgStrings().payCard;
  }
  return sgStrings().payDigital;
}

/// A vehicle colour as people read it: stored lower-case ("silver"), shown
/// "Silver"; each word of "dark grey" is capitalised. Empty stays empty.
String sgColour(String? raw) => (raw ?? '')
    .trim()
    .split(RegExp(r'\s+'))
    .where((w) => w.isNotEmpty)
    .map((w) => w[0].toUpperCase() + w.substring(1).toLowerCase())
    .join(' ');

/// A sample phone number in the market's own style, or null when the app keeps
/// its existing hint (India).
String? sgPhoneExample(String? country) =>
    country == 'US' ? '+1 (208) 555-0123' : null;

/// The sample ZIP code for the US market; null elsewhere (India keeps its PIN hint).
String? sgPostalHint(String? country) => country == 'US' ? '83642' : null;

/// The hint for a date input in the market's order.
String sgDateHint(String? country) =>
    country == 'US' ? 'mm/dd/yyyy' : 'dd/mm/yyyy';
