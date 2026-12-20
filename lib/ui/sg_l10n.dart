/// The app's strings for a widget, in English when the host (a test, say)
/// has no localizations delegate.
library;

import 'package:flutter/widgets.dart';

import '../l10n/app_localizations.dart';
import 'sg_text.dart';

export '../l10n/app_localizations.dart' show AppLocalizations;

AppLocalizations sgL10n(BuildContext context) =>
    Localizations.of<AppLocalizations>(context, AppLocalizations) ??
    lookupAppLocalizations(const Locale('en'));

/// The app's strings for code with no BuildContext (notifiers, map labels),
/// in the active language.
AppLocalizations sgStrings() =>
    lookupAppLocalizations(Locale(SgText.languageCode));
