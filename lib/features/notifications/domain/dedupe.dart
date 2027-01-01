import '../../../domain/models/notification_model.dart';

/// The window inside which the same title and message are one notification.
const kDuplicateWindow = Duration(minutes: 10);

/// [items] (newest first, as the server sends them) without repeats of the
/// same title and message within [kDuplicateWindow] (round 19: "Add your
/// payout details" twice at 10:05).
List<NotificationModel> dedupeNotifications(List<NotificationModel> items) {
  final kept = <NotificationModel>[];
  for (final item in items) {
    final repeat = kept.any((k) {
      if (k.title != item.title || k.message != item.message) return false;
      final a = k.createdAt, b = item.createdAt;
      if (a == null || b == null) return false;
      return a.difference(b).abs() <= kDuplicateWindow;
    });
    if (!repeat) kept.add(item);
  }
  return kept;
}
