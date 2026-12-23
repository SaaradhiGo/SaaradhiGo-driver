/// Trips this driver has already rated, kept on the phone.
///
/// WHY (round 9)
/// "Rate" showed again on the summary of a trip already rated after a cash
/// recovery: the summary remembered it in widget state only, and a restart
/// rebuilds the widget. A small capped list of trip ids survives that.
/// `LocalStorageService.clearAll` removes it at sign-out with the rest of the
/// per-driver data.
library;

import 'package:shared_preferences/shared_preferences.dart';

class RatedTripsStore {
  const RatedTripsStore();

  static const key = 'rated_trip_ids_v1';

  /// Most ids kept; the oldest are dropped first.
  static const cap = 50;

  Future<bool> isRated(int tripId) async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(key) ?? const []).contains('$tripId');
  }

  Future<void> markRated(int tripId) async {
    final prefs = await SharedPreferences.getInstance();
    final ids = [...(prefs.getStringList(key) ?? const <String>[])];
    ids.remove('$tripId');
    ids.add('$tripId');
    final kept = ids.length > cap ? ids.sublist(ids.length - cap) : ids;
    await prefs.setStringList(key, kept);
  }
}
