import 'package:go_router/go_router.dart';

import '../domain/notification_routing.dart';

/// The routes that live in the tab bar. Pushing one from a screen above the
/// shell builds a second shell with the same navigator keys: a blank page (the
/// round 19 report). They are switched to with `go`.
bool isTabRoute(String location) =>
    location == '/' ||
    (location.startsWith('/earnings') &&
        !location.startsWith('/earnings/toll-claim')) ||
    location.startsWith('/history') ||
    location.startsWith('/documents');

/// The path showing now, including a pushed screen.
String currentPath(GoRouter router) {
  final matches = router.routerDelegate.currentConfiguration;
  if (matches.isEmpty) return '';
  return matches.last.matchedLocation;
}

/// Opens [location] without ever stacking a second tab shell.
void openAppLocation(GoRouter router, String location) {
  final path = Uri.parse(location).path;
  if (path == currentPath(router)) return;
  if (isTabRoute(path)) {
    router.go(location);
  } else {
    router.push(location);
  }
}

/// [openAppLocation] for the notifications list itself: the fallback route is
/// the screen already open.
void openFromNotification(
  GoRouter router, {
  String? event,
  String? notifType,
  int? tripId,
}) => openAppLocation(
  router,
  notificationRoute(event: event, notifType: notifType, tripId: tripId),
);
