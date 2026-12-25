/// Offers that arrived while the app was away, kept until they are dealt with
/// or expire.
///
/// WHY (round 5, Moto G)
/// A ride offer that arrived while the app was in the background showed a plain
/// notification and, if the driver then opened the app from the launcher
/// instead of tapping it, the offer was simply lost. The background handler
/// runs in its own isolate and cannot reach the UI, so it writes the offer
/// here; the app reads it when it starts and every time it comes forward.
///
/// One preferences key per offer (not one shared list), so the background
/// isolate and the app never overwrite each other's read-modify-write. The
/// same store remembers which trips the driver already answered, so a late or
/// duplicate push for them never rings again.
library;

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'push_offer.dart';

class PendingOfferStore {
  const PendingOfferStore();

  static const _offerPrefix = 'pending_push_offer_v2_';
  static const _answeredPrefix = 'answered_push_offer_v1_';

  /// The key `LocalStorageService` keeps the driver's active trip id under.
  static const _activeTripKey = 'active_trip_id';

  /// Most offers kept (a driver sees one at a time; the rest is a safety cap).
  static const _cap = 5;

  /// How long an answered trip id is remembered.
  static const _answeredFor = Duration(hours: 24);

  Future<SharedPreferences> _prefs() async {
    final prefs = await SharedPreferences.getInstance();
    // The background isolate writes through its own copy of the cache.
    await prefs.reload();
    return prefs;
  }

  /// Adds [offer].
  Future<void> put(PushOffer offer, {DateTime? now}) async {
    final prefs = await _prefs();
    await prefs.setString(
      '$_offerPrefix${offer.tripId}',
      jsonEncode(offer.toJson()),
    );
    // Safety cap and housekeeping: drop expired copies, keep the newest few.
    final live = _read(prefs, now ?? DateTime.now());
    final liveIds = {for (final o in live) o.tripId};
    for (final key in prefs.getKeys().where(_isOfferKey).toList()) {
      final id = int.tryParse(key.substring(_offerPrefix.length));
      if (id != null && !liveIds.contains(id)) await prefs.remove(key);
    }
    for (final o in live.take(live.length > _cap ? live.length - _cap : 0)) {
      await prefs.remove('$_offerPrefix${o.tripId}');
    }
  }

  /// Offers still live at [now], oldest first. Offers with no server expiry
  /// are kept for 90 seconds from when FCM says they were sent. Answered trips
  /// are never returned.
  Future<List<PushOffer>> live({DateTime? now}) async {
    final at = now ?? DateTime.now();
    final prefs = await _prefs();
    return [
      for (final o in _read(prefs, at))
        if (!_answered(prefs, o.tripId, at)) o,
    ];
  }

  /// Removes the stored copy of [tripId].
  Future<void> remove(int tripId) async {
    final prefs = await _prefs();
    await prefs.remove('$_offerPrefix$tripId');
  }

  /// Remembers that the driver dealt with [tripId] (accepted, declined or let
  /// it run out), and drops its stored copy.
  Future<void> markAnswered(int tripId, {DateTime? now}) async {
    final at = now ?? DateTime.now();
    final prefs = await _prefs();
    await prefs.setInt('$_answeredPrefix$tripId', at.millisecondsSinceEpoch);
    await prefs.remove('$_offerPrefix$tripId');
    for (final key
        in prefs
            .getKeys()
            .where((k) => k.startsWith(_answeredPrefix))
            .toList()) {
      final ms = prefs.getInt(key);
      if (ms == null ||
          at.difference(DateTime.fromMillisecondsSinceEpoch(ms)) >
              _answeredFor) {
        await prefs.remove(key);
      }
    }
  }

  /// Should a ringing notification for [tripId] be skipped: the driver already
  /// answered it, or is on a trip.
  Future<bool> shouldSkip(int tripId, {DateTime? now}) async {
    final prefs = await _prefs();
    final active = prefs.getString(_activeTripKey);
    if (active != null && active.isNotEmpty) return true;
    return _answered(prefs, tripId, now ?? DateTime.now());
  }

  Future<void> clear() async {
    final prefs = await _prefs();
    for (final key in prefs.getKeys().where(_isOfferKey).toList()) {
      await prefs.remove(key);
    }
  }

  static bool _isOfferKey(String key) => key.startsWith(_offerPrefix);

  bool _answered(SharedPreferences prefs, int tripId, DateTime now) {
    final ms = prefs.getInt('$_answeredPrefix$tripId');
    if (ms == null) return false;
    return now.difference(DateTime.fromMillisecondsSinceEpoch(ms)) <
        _answeredFor;
  }

  List<PushOffer> _read(SharedPreferences prefs, DateTime now) {
    final offers = <PushOffer>[];
    for (final key in prefs.getKeys().where(_isOfferKey)) {
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) continue;
      try {
        final json = jsonDecode(raw);
        if (json is! Map) continue;
        final offer = PushOffer.fromJson(
          Map<String, dynamic>.from(json),
          source: PushOfferSource.openedFromBackground,
        );
        if (offer != null && _isLive(offer, now)) offers.add(offer);
      } catch (_) {
        continue;
      }
    }
    // Oldest first, by when each was sent (trip id as the tie-break).
    offers.sort((a, b) {
      final c = (a.sentAt ?? DateTime.fromMillisecondsSinceEpoch(0)).compareTo(
        b.sentAt ?? DateTime.fromMillisecondsSinceEpoch(0),
      );
      return c != 0 ? c : a.tripId.compareTo(b.tripId);
    });
    return offers;
  }

  static bool _isLive(PushOffer offer, DateTime now) {
    final expired = offer.hasExpiredAt(now);
    if (expired != null) return !expired;
    final age = offer.ageAt(now);
    return age == null || age <= const Duration(seconds: 90);
  }
}
