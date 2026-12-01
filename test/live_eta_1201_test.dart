// 1 Dec (owner): the driver's on-trip minutes come from the same server push
// the rider reads, so the two apps agree.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/features/dashboard/data/data_sources/driver_location_consumer.dart';
import 'package:saaradhigo_driver/features/trip/data/data_sources/trip_status_consumer.dart';
import 'package:saaradhigo_driver/features/trip/presentation/providers/live_eta_provider.dart';

void main() {
  test('trip_eta_update is read, not dropped as unknown', () {
    final e = TripStatusConsumer.parseEvent({
      'type': 'trip_eta_update',
      'trip_id': 1393,
      'eta': {
        'phase': 'to_drop',
        'drop_eta_min': 39,
        'source': 'planned_route',
      },
    });
    expect(e, isA<TripEtaUpdated>());
    expect((e as TripEtaUpdated).tripId, 1393);
    expect(e.dropEtaMin, 39);
  });

  test('the location socket carries the driver\'s copy', () {
    final e = DriverLocationConsumer.parseEvent({
      'type': 'trip_eta_update',
      'trip_id': 1393,
      'eta': {'phase': 'to_drop', 'drop_eta_min': 37},
    });
    expect(e, isA<DriverLocationTripEta>());
    expect((e as DriverLocationTripEta).tripId, 1393);
    expect(e.dropEtaMin, 37);
  });

  test('a null estimate is carried as null', () {
    final e = TripStatusConsumer.parseEvent({
      'type': 'trip_eta_update',
      'trip_id': 7,
      'eta': null,
    });
    expect((e as TripEtaUpdated).dropEtaMin, isNull);
  });

  test('the live minutes win for their own trip only', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    expect(liveOrPlannedMinutes(c.read(liveDropEtaProvider), 1393, 39), 39);
    c.read(liveDropEtaProvider.notifier).set(1393, 31);
    expect(liveOrPlannedMinutes(c.read(liveDropEtaProvider), 1393, 39), 31);
    expect(liveOrPlannedMinutes(c.read(liveDropEtaProvider), 1400, 22), 22);
    c.read(liveDropEtaProvider.notifier).set(1393, null);
    expect(liveOrPlannedMinutes(c.read(liveDropEtaProvider), 1393, 39), 39);
  });
}
