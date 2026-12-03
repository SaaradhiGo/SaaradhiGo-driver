import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The server's live minutes to the drop for one trip (1 Dec, owner): the same
/// `trip_eta_update` push the rider reads, so the two apps agree.
typedef LiveDropEta = ({int tripId, int? minutes});

class LiveDropEtaNotifier extends Notifier<LiveDropEta?> {
  @override
  LiveDropEta? build() => null;

  void set(int tripId, int? minutes) =>
      state = (tripId: tripId, minutes: minutes);
}

final liveDropEtaProvider = NotifierProvider<LiveDropEtaNotifier, LiveDropEta?>(
  LiveDropEtaNotifier.new,
);

/// The minutes to show for [tripId]: the live push when there is one for this
/// trip, else [planned] (the quote's duration).
double? liveOrPlannedMinutes(LiveDropEta? live, int tripId, double? planned) {
  if (live != null && live.tripId == tripId && live.minutes != null) {
    return live.minutes!.toDouble();
  }
  return planned;
}
