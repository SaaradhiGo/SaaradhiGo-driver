import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/notifications/push_notice.dart';
import '../../../routing/app_router.dart';
import '../../../ui/sg_l10n.dart';
import '../../auth/presentation/providers/auth_notifier.dart';
import '../../auth/presentation/providers/auth_state.dart';
import '../../profile/presentation/providers/profile_providers.dart';
import '../domain/notification_routing.dart';
import 'open_notification.dart';

/// How long the in-app chat notice stays.
const kChatNoticeDuration = Duration(seconds: 8);

/// Routes tapped pushes once the signed-in app is up, and shows a notice with
/// "Open" for a chat message while the driver is somewhere else.
class NotificationHost extends ConsumerStatefulWidget {
  const NotificationHost({super.key, required this.child, this.notices});

  final Widget child;

  /// Test seam; the app uses [PushNotices.instance].
  final PushNotices? notices;

  @override
  ConsumerState<NotificationHost> createState() => _NotificationHostState();
}

class _NotificationHostState extends ConsumerState<NotificationHost> {
  StreamSubscription<PushNotice>? _foreground;
  StreamSubscription<void>? _opened;

  PushNotices get _notices => widget.notices ?? PushNotices.instance;

  @override
  void initState() {
    super.initState();
    _foreground = _notices.foreground.listen(_onForeground);
    _opened = _notices.opened.listen((_) => _scheduleOpen());
  }

  @override
  void dispose() {
    _foreground?.cancel();
    _opened?.cancel();
    super.dispose();
  }

  /// The router redirects away from everything until sign-in and the profile
  /// are settled, so a tap waits for them.
  bool get _ready =>
      ref.read(authNotifierProvider) is AuthAuthenticated &&
      ref
          .read(driverProfileNotifierProvider)
          .maybeMap(loaded: (_) => true, orElse: () => false);

  void _scheduleOpen() {
    // Two frames: the router's own redirect off the splash runs first.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_notices.hasPending || !_ready) return;
        final notice = _notices.takeOpened()!;
        openFromNotification(
          ref.read(appRouterProvider),
          event: notice.event,
          notifType: notice.notifType,
          tripId: notice.tripId,
        );
      });
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  void _onForeground(PushNotice notice) {
    final tripId = notice.tripId;
    if (notice.event != kChatMessageEvent || tripId == null || !mounted) return;
    final router = ref.read(appRouterProvider);
    final route = notificationRoute(event: notice.event, tripId: tripId);
    if (currentPath(router) == route) return;
    final l = sgL10n(context);
    ScaffoldMessenger.maybeOf(context)
      ?..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          key: const Key('chat_notice'),
          behavior: SnackBarBehavior.floating,
          duration: kChatNoticeDuration,
          persist: false,
          content: Text(notice.body ?? l.chatNewMessage),
          action: SnackBarAction(
            label: l.chatOpen,
            onPressed: () => openAppLocation(router, route),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(driverProfileNotifierProvider, (_, _) => _scheduleOpen());
    if (_notices.hasPending) _scheduleOpen();
    return widget.child;
  }
}
