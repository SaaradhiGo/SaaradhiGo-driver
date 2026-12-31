/// Where a tapped notification (list item or push) goes. One table for both,
/// so no tap can end on a blank page: what is not known opens the list.
library;

/// The notifications list, the fallback for anything unknown.
const String kNotificationsRoute = '/notifications';

/// The chat event the backend sends with its push.
const String kChatMessageEvent = 'trip.chat_message';

const _earningsWords = ['withdrawal', 'statement', 'earning', 'wallet'];

/// [event] is `data.event` (the server's template key), [notifType] is
/// `notif_type` (or the older `type`), [tripId] is `trip_id`. All may be
/// absent on an older server.
String notificationRoute({String? event, String? notifType, int? tripId}) {
  final e = (event ?? '').trim().toLowerCase();
  final t = (notifType ?? '').trim().toLowerCase();
  final trip = tripId != null && tripId > 0 ? tripId : null;
  if (e == kChatMessageEvent && trip != null) return '/trip-chat/$trip';
  if (trip != null) return '/history/trip/$trip';
  if (e.startsWith('payout.')) return '/onboarding/step/payouts';
  if (_earningsWords.any(e.contains)) return '/earnings';
  if (t.contains('payout')) return '/onboarding/step/payouts';
  if (_earningsWords.any(t.contains)) return '/earnings';
  if (t.contains('kyc') ||
      t.contains('document') ||
      e.contains('kyc') ||
      e.contains('document')) {
    return '/documents';
  }
  if (t == 'ride_event' || t == 'trip') return '/history';
  return kNotificationsRoute;
}
