/// Layout tokens that follow the window: spacing, hero and badge sizes, tile
/// and button heights come from the size class (width) and the usable height.
///
/// One place: SgLayout.apply is called by SgLayoutScope on every MediaQuery
/// change (rotation, split screen, foldables), so nothing is set once at
/// start-up. Screens read SgLayout.current, never a raw layout number.
library;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'sg_text.dart';

/// A short window: usable height (height minus system insets) under this.
const double kSgShortHeight = 700;

/// Tablets get a centred column no wider than this.
const double kSgMaxContentWidth = 560;

@immutable
class SgLayout {
  const SgLayout({required this.sizeClass, required this.short});

  /// Width and height from the window, insets removed from the height.
  factory SgLayout.from(Size size, EdgeInsets insets) => SgLayout(
    sizeClass: SgSizeClass.of(size.shortestSide),
    short: size.height - insets.vertical < kSgShortHeight,
  );

  final SgSizeClass sizeClass;
  final bool short;

  static SgLayout current = const SgLayout(
    sizeClass: SgSizeClass.regular,
    short: false,
  );

  /// Sets the current layout. True when it changed. Only the size class
  /// (including the large and tablet steps) and the short flag change what
  /// screens draw, so a resize inside one class changes nothing.
  static bool apply(Size size, EdgeInsets insets) {
    final next = SgLayout.from(size, insets);
    SgText.useShortestSide(size.shortestSide);
    if (next == current) return false;
    current = next;
    return true;
  }

  bool get tablet => sizeClass == SgSizeClass.tablet;
  bool get compact => sizeClass == SgSizeClass.compact;

  /// Tablet and short-phone are the two ends; everything else is the middle.
  T _pick<T>({
    required T tabletV,
    required T shortV,
    required T compactV,
    required T largeV,
    required T regularV,
  }) => tablet
      ? tabletV
      : short
      ? shortV
      : compact
      ? compactV
      : sizeClass == SgSizeClass.large
      ? largeV
      : regularV;

  /// Side padding of a screen.
  double get gutter =>
      _pick(tabletV: 32, shortV: 16, compactV: 16, largeV: 24, regularV: 20);

  /// Vertical gap between sections.
  double get section =>
      _pick(tabletV: 32, shortV: 12, compactV: 20, largeV: 28, regularV: 24);

  /// Vertical gap between blocks and fields.
  double get block =>
      _pick(tabletV: 24, shortV: 8, compactV: 12, largeV: 16, regularV: 16);

  /// The brand mark on sign-in and the big hero.
  double get hero =>
      _pick(tabletV: 128, shortV: 64, compactV: 96, largeV: 120, regularV: 112);

  /// The badge in the top bar.
  double get badge =>
      _pick(tabletV: 44, shortV: 32, compactV: 34, largeV: 38, regularV: 38);

  /// Minimum height of a list tile or chip row.
  double get tile =>
      _pick(tabletV: 72, shortV: 56, compactV: 60, largeV: 64, regularV: 64);

  /// Minimum height of a card.
  double get card =>
      _pick(tabletV: 96, shortV: 72, compactV: 80, largeV: 88, regularV: 88);

  /// Minimum height of a primary action (they grow with the text).
  double get primaryAction =>
      _pick(tabletV: 72, shortV: 56, compactV: 60, largeV: 64, regularV: 64);

  /// Minimum touch target.
  double get touch => 56;

  /// Side padding that keeps a full-width scroll view's content in the
  /// centred column: at least [min], more on a wide tablet.
  static double sideInset(BuildContext context, double min) {
    final spare =
        (MediaQuery.sizeOf(context).width - current.maxContentWidth) / 2;
    return spare > min ? spare : min;
  }

  /// Widest content column; tablets only, phones use the full width.
  double get maxContentWidth => tablet ? kSgMaxContentWidth : double.infinity;

  @override
  bool operator ==(Object other) =>
      other is SgLayout && other.sizeClass == sizeClass && other.short == short;

  @override
  int get hashCode => Object.hash(sizeClass, short);
}

/// Recomputes SgLayout whenever the window changes and rebuilds the tree
/// below it (tokens are static, so widgets do not depend on them). It does not
/// box the app: maps, bars and backgrounds stay full-bleed, and screens wrap
/// their content in [SgContentColumn] (560dp on a tablet).
class SgLayoutScope extends StatelessWidget {
  const SgLayoutScope({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    // sizeOf and viewPaddingOf: keyboard frames (viewInsets) do not rebuild this.
    final size = MediaQuery.sizeOf(context);
    if (SgLayout.apply(size, MediaQuery.viewPaddingOf(context))) {
      _rebuildAll(context);
    }
    return child;
  }

  /// Mark the whole tree dirty (what hot reload does), keeping all state.
  static void _rebuildAll(BuildContext context) {
    void run() {
      if (!context.mounted) return;
      void visit(Element e) {
        e.markNeedsBuild();
        e.visitChildren(visit);
      }

      (context as Element).visitChildren(visit);
    }

    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.idle ||
        phase == SchedulerPhase.postFrameCallbacks) {
      run();
    } else {
      SchedulerBinding.instance.addPostFrameCallback((_) => run());
    }
  }
}

/// The content column: full width on a phone, centred and at most 560dp on a
/// tablet. Wrap forms, lists and sheet content in it; never a map, a bar or
/// a background.
class SgContentColumn extends StatelessWidget {
  const SgContentColumn({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: SgLayout.current.maxContentWidth),
      child: child,
    ),
  );
}
