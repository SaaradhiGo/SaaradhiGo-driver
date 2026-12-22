/// Offers that arrived while the app was away, kept until they are dealt with
/// or expire.
///
/// WHY (round 5, Moto G)
/// A ride offer that arrived while the app was in the background showed a plain
/// notification and, if the driver then opened the app from the launcher
/// instead of tapping it, the offer was simply lost. The background handler
/// runs in its own isolate and cannot reach the UI, so it writes the offer
/// here; the app reads it when it starts and every time it comes forward.
library;

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'push_offer.dart';

class PendingOfferStore {
  const PendingOfferStore();

  static const _key = 'pending_push_offers_v1';

  /// Most offers kept (a driver sees one at a time; the rest is a safety cap).
  static const _cap = 5;

  Future<SharedPreferences> _prefs() async {
    final prefs = await SharedPreferences.getInstance();
    // The background isolate writes through its own copy of the cache.
    await prefs.reload();
    return prefs;
  }

  /// Adds [offer], dropping anything already expired at [now].
  Future<void> put(PushOffer offer, {DateTime? now}) async {
    final at = now ?? DateTime.now();
    final prefs = await _prefs();
    final kept = [
      for (final o in _read(prefs, at))
        if (o.tripId != offer.tripId) o,
      offer,
    ];
    final recent = kept.length > _cap ? kept.sublist(kept.length - _cap) : kept;
    await prefs.setString(
      _key,
      jsonEncode([for (final o in recent) o.toJson()]),
    );
  }

  /// Offers still live at [now], oldest first. Offers with no server expiry
  /// are kept for 90 seconds from when FCM says they were sent.
  Future<List<PushOffer>> live({DateTime? now}) async {
    final at = now ?? DateTime.now();
    return _read(await _prefs(), at);
  }

  Future<void> remove(int tripId) async {
    final prefs = await _prefs();
    final kept = [
      for (final o in _read(prefs, DateTime.now()))
        if (o.tripId != tripId) o,
    ];
    await prefs.setString(_key, jsonEncode([for (final o in kept) o.toJson()]));
  }

  Future<void> clear() async {
    final prefs = await _prefs();
    await prefs.remove(_key);
  }

  List<PushOffer> _read(SharedPreferences prefs, DateTime now) {
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List;
      return [
        for (final item in list)
          if (item is Map)
            if (PushOffer.fromJson(
                  Map<String, dynamic>.from(item),
                  source: PushOfferSource.openedFromBackground,
                )
                case final offer?)
              if (_isLive(offer, now)) offer,
      ];
    } catch (_) {
      return const [];
    }
  }

  static bool _isLive(PushOffer offer, DateTime now) {
    final expired = offer.hasExpiredAt(now);
    if (expired != null) return !expired;
    final age = offer.ageAt(now);
    return age == null || age <= const Duration(seconds: 90);
  }
}
