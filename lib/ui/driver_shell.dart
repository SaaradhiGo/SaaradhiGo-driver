/// The driver app's own chrome (signed-in designs, 2026-11-08): a dark top bar
/// with the badge and a DRIVER pill, the same in both themes.
library;

import 'sg_layout.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'sg_brand.dart';
import 'sg_l10n.dart';
import 'sg_text.dart';
import 'sg_tokens.dart';
import 'sg_widgets.dart';

/// Status-bar style over the black bar: light icons and clock in both themes.
/// The app-wide style follows the theme (dark icons on a light screen), which
/// left the clock unreadable on this bar in light mode. Status bar only: the
/// navigation bar keeps the app-wide style.
const SystemUiOverlayStyle kDriverBarOverlay = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.light,
  statusBarBrightness: Brightness.dark,
);

/// Status-bar style over a map-first screen (offer, heading to pickup, trip):
/// dark icons, because the map under them is light. Only the black Home header
/// uses [kDriverBarOverlay].
const SystemUiOverlayStyle kMapScreenOverlay = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.dark,
  statusBarBrightness: Brightness.light,
);

/// Gives [child] dark status-bar icons (see [kMapScreenOverlay]).
class MapFirstStatusBar extends StatelessWidget {
  const MapFirstStatusBar({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: kMapScreenOverlay,
    child: child,
  );
}

/// 72px dark bar under the status bar. Home: logo, DRIVER, menu on the right.
/// A tab: [title] (and a back chevron when [onBack] is set).
class DriverTopBar extends StatelessWidget {
  const DriverTopBar({super.key, this.title, this.onMenu, this.onBack});

  final String? title;
  final VoidCallback? onMenu;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final l = sgL10n(context);
    final top = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: kDriverBarOverlay,
      child: Container(
        key: const Key('driver_top_bar'),
        color: SgNoir.bar,
        padding: EdgeInsets.only(top: top, left: SgSpace.s4, right: SgSpace.s4),
        height: 72 + top,
        child: Row(
          children: [
            if (onBack != null) ...[
              Semantics(
                button: true,
                label: MaterialLocalizations.of(context).backButtonTooltip,
                child: InkWell(
                  onTap: onBack,
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: Center(
                      child: SgIcon(SgIcons.back, color: SgNoir.onBar),
                    ),
                  ),
                ),
              ),
            ],
            if (title != null)
              Expanded(
                child: Text(
                  title!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: SgText.title.copyWith(color: SgNoir.onBar),
                ),
              )
            else ...[
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SgBrandLockup(
                          badgeSize: SgLayout.current.badge,
                          onDark: true,
                        ),
                        const SizedBox(width: 10),
                        Container(
                          key: const Key('driver_badge'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: SgNoir.amber,
                            borderRadius: BorderRadius.circular(SgRadius.pill),
                          ),
                          child: Text(
                            l.shellDriverBadge,
                            style: SgText.small.copyWith(
                              color: SgNoir.onAmber,
                              fontWeight: FontWeight.w600,
                              height: 1.2,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
            if (onMenu != null)
              Semantics(
                button: true,
                label: l.commonMenu,
                excludeSemantics: true,
                child: InkWell(
                  key: const Key('driver_menu'),
                  customBorder: const CircleBorder(),
                  onTap: onMenu,
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: SgNoir.barLine),
                    ),
                    child: Center(
                      child: SgIcon(
                        '<path d="M4 7h16M4 12h16M4 17h16"/>',
                        color: SgNoir.onBar,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A warn card under the top bar: bold line, muted line, chevron.
class DriverWarnCard extends StatelessWidget {
  const DriverWarnCard({super.key, required this.title, this.body, this.onTap});

  final String title;
  final String? body;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: SgStatus.warnBg,
    borderRadius: BorderRadius.circular(SgRadius.md),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(SgRadius.md),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(SgRadius.md),
          border: Border.all(color: SgStatus.warnLine),
        ),
        child: Row(
          children: [
            SgIcon(
              '<circle cx="12" cy="12" r="9"/><path d="M12 7v6M12 16h.01"/>',
              color: SgStatus.warnInk,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: SgText.small.copyWith(
                      fontWeight: FontWeight.w600,
                      color: SgColors.ink,
                    ),
                  ),
                  if (body != null)
                    Text(
                      body!,
                      style: SgText.small.copyWith(color: SgColors.inkMuted),
                    ),
                ],
              ),
            ),
            if (onTap != null)
              SgIcon('<path d="M9 18l6-6-6-6"/>', color: SgColors.ink),
          ],
        ),
      ),
    ),
  );
}
