/// The app's strings for a widget, in English when the host (a test, say)
/// has no localizations delegate.
library;

import 'package:flutter/widgets.dart';

import '../core/market/market_config_store.dart';
import '../core/theme/locale_controller.dart';
import '../l10n/app_localizations.dart';
import 'sg_text.dart';

export '../l10n/app_localizations.dart' show AppLocalizations;

AppLocalizations sgL10n(BuildContext context) =>
    Localizations.of<AppLocalizations>(context, AppLocalizations) ??
    lookupAppLocalizations(
      withMarketRegion(
        const Locale('en'),
        MarketConfigStore.instance.current.countryCode,
      ),
    );

/// The app's strings for code with no BuildContext (notifiers, map labels),
/// in the active language.
AppLocalizations sgStrings() => lookupAppLocalizations(
  withMarketRegion(
    Locale(SgText.languageCode),
    MarketConfigStore.instance.current.countryCode,
  ),
);
