/// Brand v1 marks: the mark tile (the launcher icon) and the header lockup
/// (mark beside "Saaradhi Go" in Cinzel 600).
library;

import 'package:flutter/material.dart';

import 'sg_text.dart';
import 'sg_tokens.dart';

const kBrandMarkAsset = 'assets/brand/app-icon.png';

/// The brand v1 driver mark: the launcher icon tile (gold "S." on near-black).
class SgBrandMark extends StatelessWidget {
  const SgBrandMark({super.key, this.size = 32});
  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size * 0.22),
    child: Image.asset(
      kBrandMarkAsset,
      width: size,
      height: size,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
    ),
  );
}

/// Header lockup: badge + "Saaradhi Go" in gold-text. Scales down, never
/// overflows, when the header is tight.
class SgBrandLockup extends StatelessWidget {
  const SgBrandLockup({
    super.key,
    this.badgeSize = 32,
    this.showName = true,
    this.overDarkMap = false,
  });

  final double badgeSize;
  final bool showName;

  /// Drawn straight on the basemap, which stays dark in both themes: use the
  /// bright gold cut and lettering so it reads at noon too.
  final bool overDarkMap;

  @override
  Widget build(BuildContext context) {
    final badge = SgBrandMark(size: badgeSize);
    return Semantics(
      label: 'Saaradhi Go',
      image: true,
      child: ExcludeSemantics(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              badge,
              if (showName) ...[
                SizedBox(width: badgeSize * 0.25),
                Text(
                  'Saaradhi Go',
                  style: SgText.brandLettering(
                    size: badgeSize * 0.56,
                  ).copyWith(color: overDarkMap ? SgColors.gold500 : null),
                  maxLines: 1,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
