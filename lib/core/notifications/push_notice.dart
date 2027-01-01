/// A push that is not a ride offer: chat, payout, documents. The FCM layer
/// reports it here; `NotificationHost` routes it.
library;

import 'dart:async';

import '../../domain/models/json_type_converters.dart';

class PushNotice {
  const PushNotice({
    this.event,
    this.notifType,
    this.tripId,
    this.title,
    this.body,
  });

  final String? event;
  final String? notifType;
  final int? tripId;
  final String? title;
  final String? body;

  factory PushNotice.fromData(
    Map<String, dynamic> data, {
    String? title,
    String? body,
  }) => PushNotice(
    event: data['event']?.toString(),
    notifType: (data['notif_type'] ?? data['type'])?.toString(),
    tripId: nullableIntFromJson(data['trip_id']),
    title: title ?? data['title']?.toString(),
    body: body ?? data['body']?.toString(),
  );
}

class PushNotices {
  PushNotices();

  static final PushNotices instance = PushNotices();

  final _foreground = StreamController<PushNotice>.broadcast();
  final _opened = StreamController<void>.broadcast();
  PushNotice? _pending;

  /// Arrived while the app was open.
  Stream<PushNotice> get foreground => _foreground.stream;

  /// A tapped push is waiting in [takeOpened].
  Stream<void> get opened => _opened.stream;

  void received(PushNotice notice) => _foreground.add(notice);

  /// Kept until the app is ready to route it (a tap can start the app).
  void tapped(PushNotice notice) {
    _pending = notice;
    _opened.add(null);
  }

  bool get hasPending => _pending != null;

  PushNotice? takeOpened() {
    final n = _pending;
    _pending = null;
    return n;
  }
}
