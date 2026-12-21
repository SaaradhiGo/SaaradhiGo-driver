/// Brand v2: the "SaaradhiGo" wordmark (Inter Display Black, "Go" in amber).
library;

import 'package:flutter/material.dart';

import 'sg_text.dart';
import 'sg_tokens.dart';

/// Text wordmark. "Saaradhi" is ink on light surfaces and white on dark
/// headers or the dark map; "Go" is always amber. Scales down, never overflows.
/// [badgeSize] drives the height (kept from the v1 API so callers still size it
/// the same way); [onDark] forces the white cut, otherwise it follows the theme.
class SgBrandLockup extends StatelessWidget {
  const SgBrandLockup({
    super.key,
    this.badgeSize = 32,
    this.onDark,
    this.overDarkMap = false,
  });

  final double badgeSize;

  /// Null follows the active theme.
  final bool? onDark;

  /// Drawn straight on the basemap, which stays dark in both themes.
  final bool overDarkMap;

  @override
  Widget build(BuildContext context) {
    final dark =
        overDarkMap ||
        (onDark ?? Theme.of(context).brightness == Brightness.dark);
    final size = badgeSize * 0.75;
    final style = SgText.brandWordmark(size: size);
    return Semantics(
      label: 'SaaradhiGo',
      image: true,
      child: ExcludeSemantics(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'Saaradhi',
                  style: style.copyWith(
                    color: dark ? SgColors.white : SgColors.brandInk,
                  ),
                ),
                TextSpan(
                  text: 'Go',
                  style: style.copyWith(color: SgColors.brandGo),
                ),
              ],
            ),
            maxLines: 1,
            softWrap: false,
          ),
        ),
      ),
    );
  }
}

/// Larger centred wordmark for the in-app splash.
class SgFullLogo extends StatelessWidget {
  const SgFullLogo({super.key, this.size = 56});
  final double size;

  @override
  Widget build(BuildContext context) => SgBrandLockup(badgeSize: size);
}
