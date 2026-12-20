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
  const SgLayout({
    required this.sizeClass,
    required this.short,
    required this.width,
    required this.usableHeight,
  });

  /// Width and height from the window, insets removed from the height.
  factory SgLayout.from(Size size, EdgeInsets insets) => SgLayout(
    sizeClass: SgSizeClass.of(size.shortestSide),
    short: size.height - insets.vertical < kSgShortHeight,
    width: size.width,
    usableHeight: size.height - insets.vertical,
  );

  final SgSizeClass sizeClass;
  final bool short;
  final double width;
  final double usableHeight;

  static SgLayout current = const SgLayout(
    sizeClass: SgSizeClass.regular,
    short: false,
    width: 393,
    usableHeight: 780,
  );

  /// Sets the current layout. True when it changed.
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

  /// Widest content column; tablets only, phones use the full width.
  double get maxContentWidth => tablet ? kSgMaxContentWidth : double.infinity;

  @override
  bool operator ==(Object other) =>
      other is SgLayout &&
      other.sizeClass == sizeClass &&
      other.short == short &&
      other.width == width &&
      other.usableHeight == usableHeight;

  @override
  int get hashCode => Object.hash(sizeClass, short, width, usableHeight);
}

/// Recomputes SgLayout whenever the window changes and rebuilds the tree
/// below it (tokens are static, so widgets do not depend on them). On a
/// tablet it centres the content in a column of at most 560dp.
class SgLayoutScope extends StatelessWidget {
  const SgLayoutScope({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    if (SgLayout.apply(mq.size, mq.viewPadding)) {
      _rebuildAll(context);
    }
    final layout = SgLayout.current;
    if (!layout.tablet || mq.size.width <= layout.maxContentWidth) return child;
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Center(
        child: SizedBox(
          width: layout.maxContentWidth,
          child: MediaQuery(
            data: mq.copyWith(
              size: Size(layout.maxContentWidth, mq.size.height),
            ),
            child: child,
          ),
        ),
      ),
    );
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
