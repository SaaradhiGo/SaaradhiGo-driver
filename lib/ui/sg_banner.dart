/// In-app banners: small, gone in a few seconds, one at a time.
///
/// Round 7 (US tester round): banners were full SnackBars that stacked up and
/// sat on top of the booking sheet. A banner now replaces the one showing and
/// floats at the top of the screen, so it never covers the bottom sheet. It
/// shows the whole message, however many lines (round 19: "Too many tries.
/// Try again in an ...").
library;

import 'package:flutter/material.dart';

import 'sg_text.dart';
import 'sg_tokens.dart';

/// How long a banner stays.
const kSgBannerDuration = Duration(seconds: 3);

/// Space from the top edge to the banner's top (below the status bar).
const double kSgBannerTopGap = 8;

/// The bottom margin that parks a floating SnackBar at the top of a screen
/// that is [screenHeight] tall with [topInset] of status bar.
double sgBannerBottomMargin(
  double screenHeight,
  double topInset, {
  double belowAppBar = 0,
  double bannerHeight = 48,
}) {
  final m =
      screenHeight - topInset - belowAppBar - kSgBannerTopGap - bannerHeight;
  return m < 0 ? 0 : m;
}

/// Shows [text] as the one banner on screen, replacing any other.
///
/// [belowAppBar] parks it under the app bar too, for screens whose app bar has
/// a back arrow or actions that the banner must not cover.
void showSgBanner(
  BuildContext context,
  String text, {
  bool error = false,
  bool belowAppBar = false,
}) => sgBannerOf(context)(text, error: error, belowAppBar: belowAppBar);

void _show(
  ScaffoldMessengerState messenger,
  double height,
  double topInset,
  String text,
  bool error,
  bool belowAppBar,
  double width,
  TextScaler scaler,
) {
  // The banner is placed by its bottom edge, so a taller one needs a smaller
  // margin or it would reach up past the top of the screen.
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(fontSize: SgText.sizeBody),
    ),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
  )..layout(maxWidth: (width - 64).clamp(100, double.infinity));
  final bannerHeight = (painter.height + 28).clamp(48.0, height / 2);
  painter.dispose();
  messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        key: const Key('sg_banner'),
        // Long enough to read a long message.
        duration: text.length > 60 ? kSgBannerDuration * 2 : kSgBannerDuration,
        behavior: SnackBarBehavior.floating,
        dismissDirection: DismissDirection.up,
        backgroundColor: error ? SgColors.danger : null,
        margin: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          sgBannerBottomMargin(
            height,
            topInset,
            belowAppBar: belowAppBar ? kToolbarHeight : 0,
            bannerHeight: bannerHeight,
          ),
        ),
        content: Text(
          text,
          style: error ? TextStyle(color: SgColors.onDanger) : null,
        ),
      ),
    );
}

/// A banner function that captured its messenger and screen size now, so it
/// stays safe to call after an await or after the caller's own widget has
/// been popped.
typedef SgBannerFn = void Function(String text, {bool error, bool belowAppBar});

SgBannerFn sgBannerOf(BuildContext context) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final media = MediaQuery.maybeOf(context);
  return (String text, {bool error = false, bool belowAppBar = false}) {
    if (messenger == null) return;
    _show(
      messenger,
      media?.size.height ?? 0,
      media?.padding.top ?? 0,
      text,
      error,
      belowAppBar,
      media?.size.width ?? 360,
      media?.textScaler ?? TextScaler.noScaling,
    );
  };
}
