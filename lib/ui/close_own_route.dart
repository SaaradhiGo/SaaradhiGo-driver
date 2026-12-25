import 'package:flutter/widgets.dart';

/// Closes the route that [routeCtx] belongs to, and only that route.
///
/// `Navigator.pop(ctx)` pops whatever is on top of the navigator, whichever
/// route `ctx` sits in. With two offer sheets stacked (a Home rebuilt on resume
/// presents the pending offer again over the sheet it left behind), the lower
/// sheet's own close popped the upper one, and the lower one then stayed up on
/// "Offer expired" until the app was restarted (round 16, Moto).
///
/// Returns true when the route was closed.
bool closeOwnRoute(BuildContext routeCtx) {
  if (!routeCtx.mounted) return false;
  final route = ModalRoute.of(routeCtx);
  if (route == null || !route.isActive) return false;
  final navigator = Navigator.of(routeCtx);
  if (route.isCurrent) {
    navigator.pop();
  } else {
    navigator.removeRoute(route);
  }
  return true;
}
