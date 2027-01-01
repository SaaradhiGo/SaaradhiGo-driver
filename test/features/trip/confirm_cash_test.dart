/// Round 5 (Moto G): "Cash collected" after the rating did nothing.
///
/// `confirmCash()` wrote to the trip socket with no timeout; a closed socket
/// left the button busy for ever and nothing reached the server. It is a REST
/// call now, and it always ends. This is money: the driver must be able to
/// say the cash is in hand, whatever the socket is doing.
library;

import 'dart:async';
import 'dart:ui' show Locale;

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:saaradhigo_driver/core/network/websocket_service.dart';
import 'package:saaradhigo_driver/core/storage/local_storage_service.dart';
import 'package:saaradhigo_driver/domain/models/trip_model.dart';
import 'package:saaradhigo_driver/features/trip/data/data_sources/trip_status_consumer.dart';
import 'package:saaradhigo_driver/features/trip/domain/repositories/trip_repository.dart';
import 'package:saaradhigo_driver/features/trip/presentation/providers/trip_providers.dart';
import 'package:saaradhigo_driver/features/trip/presentation/providers/trip_session_notifier.dart';
import 'package:saaradhigo_driver/l10n/app_localizations.dart';

class _Consumer implements TripStatusConsumer {
  _Consumer(this.tripId);

  @override
  final int tripId;
  final events$ = StreamController<TripStatusEvent>.broadcast();
  final conn$ = StreamController<WebSocketState>.broadcast();
  final sent = <String>[];
  bool disconnected = false;

  @override
  Stream<TripStatusEvent> get events => events$.stream;
  @override
  Stream<WebSocketState> get connectionState => conn$.stream;
  @override
  void connect() {}
  @override
  void disconnect() => disconnected = true;
  @override
  Future<void> dispose() async {
    await events$.close();
    await conn$.close();
  }

  @override
  void sendAction(
    String action, {
    String? otp,
    String? reason,
    String? commandId,
  }) => sent.add(action);

  @override
  void updateNetworkStatus(bool isOnline) {}
}

class _Trips implements TripRepository {
  /// What the next `confirmCash` does: completes, or throws this.
  Object? failWith;
  Completer<void>? hold;
  final calls = <int>[];

  @override
  Future<void> confirmCash(int tripId) async {
    calls.add(tripId);
    await hold?.future;
    if (failWith != null) throw failWith!;
  }

  /// What `getActiveTrip` returns (the server's active trip, if any).
  TripModel? active;

  @override
  Future<TripModel?> getActiveTrip() async => active;
  /// What `getTrip` returns (the re-read after a 409).
  TripModel? fresh;

  bool readFails = false;

  @override
  Future<TripModel?> getTrip(int tripId) async {
    if (readFails) {
      throw DioException(
        requestOptions: RequestOptions(path: '/x'),
        type: DioExceptionType.connectionError,
      );
    }
    return fresh;
  }
  @override
  Future<void> driverCancel(
    int tripId, {
    required String reason,
    String? note,
  }) async {}
}

DioException _response(int status, Object? body) {
  final req = RequestOptions(path: '/ride/trip/9/confirm-cash/');
  return DioException(
    requestOptions: req,
    type: DioExceptionType.badResponse,
    response: Response(requestOptions: req, statusCode: status, data: body),
  );
}

void main() {
  final l = lookupAppLocalizations(const Locale('en'));
  late _Trips trips;
  late _Consumer consumer;
  late ProviderContainer c;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStorageService.init();
    trips = _Trips();
    c = ProviderContainer(
      overrides: [
        tripRepositoryProvider.overrideWithValue(trips),
        tripStatusConsumerFactoryProvider.overrideWithValue((id) {
          consumer = _Consumer(id);
          return consumer;
        }),
      ],
    );
    addTearDown(c.dispose);
  });

  /// A completed cash trip waiting for the driver to confirm.
  Future<TripSessionNotifier> completedCashTrip() async {
    final notifier = c.read(tripSessionNotifierProvider.notifier);
    notifier.resumeActiveTrip(
      const TripModel(
        id: 9,
        status: TripStatus.inProgress,
        paymentMethod: 'cash',
        estimatedFare: '200.00',
      ),
    );
    consumer.events$.add(
      const TripStatusChanged(
        status: TripStatus.completed,
        raw: {'status': 'complete'},
      ),
    );
    await pumpEventQueue();
    expect(c.read(tripSessionNotifierProvider).needsCashCollection, isTrue);
    return notifier;
  }

  test(
    'success: confirmed, the socket is released, the button is free',
    () async {
      final notifier = await completedCashTrip();
      await notifier.confirmCash();

      final s = c.read(tripSessionNotifierProvider);
      expect(trips.calls, [9]);
      expect(s.cashConfirmed, isTrue);
      expect(s.needsCashCollection, isFalse);
      expect(s.actionInProgress, isFalse);
      expect(s.cashError, isNull);
      expect(consumer.disconnected, isTrue);
      expect(LocalStorageService.getActiveTripId(), isNull);
    },
  );

  test(
    'works when the trip socket is closed (nothing is sent over it)',
    () async {
      final notifier = await completedCashTrip();
      // The socket dropped after the rating: the connection state says so.
      consumer.conn$.add(WebSocketState.disconnected);
      await pumpEventQueue();

      await notifier.confirmCash();

      expect(c.read(tripSessionNotifierProvider).cashConfirmed, isTrue);
      expect(consumer.sent, isEmpty, reason: 'no socket action is needed');
    },
  );

  test('already confirmed: the server says 200 again and it is fine', () async {
    final notifier = await completedCashTrip();
    await notifier.confirmCash(); // first
    // A second tap (or a retry after a lost response) must not break anything.
    await notifier.confirmCash();
    expect(c.read(tripSessionNotifierProvider).cashConfirmed, isTrue);
    expect(trips.calls, [9], reason: 'confirmed trips are not asked twice');
  });

  test('409: the server\'s own message, the button is free to retry', () async {
    final notifier = await completedCashTrip();
    trips.failWith = _response(409, {
      'status': 'error',
      'error': {
        'code': 'CASH_NOT_CONFIRMED',
        'message': 'This trip was already paid in the app.',
      },
    });
    await notifier.confirmCash();

    final s = c.read(tripSessionNotifierProvider);
    expect(s.cashError, 'This trip was already paid in the app.');
    expect(s.cashConfirmed, isFalse);
    expect(s.actionInProgress, isFalse, reason: 'never left spinning');
    expect(s.needsCashCollection, isTrue);
  });

  test('503: a translated "try again", then Retry succeeds', () async {
    final notifier = await completedCashTrip();
    trips.failWith = _response(503, {
      'status': 'error',
      'error': {'code': 'CASH_NOT_CONFIRMED', 'message': 'Try again.'},
    });
    await notifier.confirmCash();
    var s = c.read(tripSessionNotifierProvider);
    expect(s.cashError, l.tripCashFailed);
    expect(s.actionInProgress, isFalse);

    trips.failWith = null; // the server is back
    await notifier.confirmCash();
    s = c.read(tripSessionNotifierProvider);
    expect(s.cashConfirmed, isTrue);
    expect(s.cashError, isNull);
  });

  test('no network: a translated error, never a DioException text', () async {
    final notifier = await completedCashTrip();
    trips.failWith = DioException.connectionError(
      requestOptions: RequestOptions(path: '/x'),
      reason: 'SocketException: Failed host lookup',
    );
    await notifier.confirmCash();

    final s = c.read(tripSessionNotifierProvider);
    expect(s.cashError, l.tripCashFailed);
    expect(s.cashError, isNot(contains('Dio')));
    expect(s.actionInProgress, isFalse);
  });

  test('a second tap while the call is in flight sends one request', () async {
    final notifier = await completedCashTrip();
    trips.hold = Completer<void>();
    final first = notifier.confirmCash();
    await notifier.confirmCash(); // ignored: busy
    expect(c.read(tripSessionNotifierProvider).actionInProgress, isTrue);
    trips.hold!.complete();
    await first;
    expect(trips.calls, [9]);
  });

  test('the socket\'s own acknowledgement still settles it', () async {
    await completedCashTrip();
    consumer.events$.add(const TripCashConfirmed());
    await pumpEventQueue();
    final s = c.read(tripSessionNotifierProvider);
    expect(s.cashConfirmed, isTrue);
    expect(s.actionInProgress, isFalse);
  });

  group('a 409 CASH_NOT_CONFIRMED is never a dead end', () {
    test('the trip no longer needs cash: settles to Done, active trip cleared',
        () async {
      await completedCashTrip();
      await LocalStorageService.setActiveTripId('9');
      trips.failWith = _response(409, {
        'status': 'error',
        'error': {'code': 'CASH_NOT_CONFIRMED', 'message': 'Not confirmed'},
      });
      trips.fresh = const TripModel(
        id: 9,
        status: TripStatus.completed,
        paymentMethod: 'cash',
        paymentStatus: 'completed',
      );
      await c.read(tripSessionNotifierProvider.notifier).confirmCash();

      final s = c.read(tripSessionNotifierProvider);
      expect(s.cashConfirmed, isTrue);
      expect(s.needsCashCollection, isFalse);
      expect(s.cashError, isNull);
      expect(LocalStorageService.getActiveTripId(), isNull);
    });

    test('still owed: the message shows with Retry and a way to leave',
        () async {
      await completedCashTrip();
      trips.failWith = _response(409, {
        'status': 'error',
        'error': {'code': 'CASH_NOT_CONFIRMED', 'message': 'Not confirmed'},
      });
      trips.fresh = const TripModel(
        id: 9,
        status: TripStatus.completed,
        paymentMethod: 'cash',
        paymentStatus: 'pending',
      );
      await c.read(tripSessionNotifierProvider.notifier).confirmCash();

      final s = c.read(tripSessionNotifierProvider);
      expect(s.cashConfirmed, isFalse);
      expect(s.cashError, 'Not confirmed');
      expect(s.cashCanLeave, isTrue);
    });

    test('a network failure keeps Retry only (no way to skip the cash)',
        () async {
      await completedCashTrip();
      trips.failWith = DioException(
        requestOptions: RequestOptions(path: '/x'),
        type: DioExceptionType.connectionError,
      );
      await c.read(tripSessionNotifierProvider.notifier).confirmCash();
      expect(c.read(tripSessionNotifierProvider).cashCanLeave, isFalse);
    });
  });

  group('launch recovery: a completed cash trip is not lost on restart', () {
    TripModel owed({String? payment = 'pending', String method = 'cash'}) =>
        TripModel(
          id: 1455,
          status: TripStatus.completed,
          paymentMethod: method,
          paymentStatus: payment,
        );

    test('stored completed cash trip, payment pending: summary reopens',
        () async {
      await LocalStorageService.setActiveTripId('1455');
      trips.fresh = owed();
      final ok = await c
          .read(tripSessionNotifierProvider.notifier)
          .recoverPendingCash();
      expect(ok, isTrue);
      final s = c.read(tripSessionNotifierProvider);
      expect(s.needsCashCollection, isTrue);
      expect(s.trip?.id, 1455);
      expect(LocalStorageService.getActiveTripId(), '1455',
          reason: 'kept until the cash is confirmed');

      // Cash collected goes over REST and settles it.
      await c.read(tripSessionNotifierProvider.notifier).confirmCash();
      expect(trips.calls, [1455]);
      expect(c.read(tripSessionNotifierProvider).cashConfirmed, isTrue);
      expect(LocalStorageService.getActiveTripId(), isNull);
    });

    test('already paid: nothing to recover, stored id cleared', () async {
      await LocalStorageService.setActiveTripId('1455');
      trips.fresh = owed(payment: 'completed');
      expect(
        await c.read(tripSessionNotifierProvider.notifier).recoverPendingCash(),
        isFalse,
      );
      expect(LocalStorageService.getActiveTripId(), isNull);
    });

    test('no longer a cash trip: cleared', () async {
      await LocalStorageService.setActiveTripId('1455');
      trips.fresh = owed(method: 'upi');
      expect(
        await c.read(tripSessionNotifierProvider.notifier).recoverPendingCash(),
        isFalse,
      );
      expect(LocalStorageService.getActiveTripId(), isNull);
    });

    test('a failed read keeps the stored id for the next launch', () async {
      await LocalStorageService.setActiveTripId('1455');
      trips.readFails = true;
      expect(
        await c.read(tripSessionNotifierProvider.notifier).recoverPendingCash(),
        isFalse,
      );
      expect(LocalStorageService.getActiveTripId(), '1455');
    });

    test('nothing stored: nothing to do', () async {
      expect(
        await c.read(tripSessionNotifierProvider.notifier).recoverPendingCash(),
        isFalse,
      );
    });
  });

  group('Moto G trip 1460: cash confirmation survives a restart', () {
    test('accepted from a notification: no payment method at completion, '
        'the stored id is kept and the cash is still collectable', () async {
      final notifier = c.read(tripSessionNotifierProvider.notifier);
      // A push-only offer builds the trip with no payment details.
      notifier.resumeActiveTrip(
        const TripModel(id: 1460, status: TripStatus.inProgress),
      );
      expect(LocalStorageService.getActiveTripId(), '1460');
      trips.fresh = const TripModel(
        id: 1460,
        status: TripStatus.completed,
        paymentMethod: 'cash',
        paymentStatus: 'pending',
      );
      consumer.events$.add(
        const TripStatusChanged(
          status: TripStatus.completed,
          raw: {'status': 'complete'},
        ),
      );
      await pumpEventQueue();

      expect(c.read(tripSessionNotifierProvider).needsCashCollection, isTrue);
      expect(LocalStorageService.getActiveTripId(), '1460',
          reason: 'cleared too early, a restart lost the cash screen');
    });

    test('a completed non-cash trip is released once the method is known',
        () async {
      final notifier = c.read(tripSessionNotifierProvider.notifier);
      notifier.resumeActiveTrip(
        const TripModel(id: 1461, status: TripStatus.inProgress),
      );
      trips.fresh = const TripModel(
        id: 1461,
        status: TripStatus.completed,
        paymentMethod: 'upi',
        paymentStatus: 'completed',
      );
      consumer.events$.add(
        const TripStatusChanged(
          status: TripStatus.completed,
          raw: {'status': 'complete'},
        ),
      );
      await pumpEventQueue();
      expect(LocalStorageService.getActiveTripId(), isNull);
      expect(consumer.disconnected, isTrue);
    });

    test('no stored id, but /ride/active/ returns the unconfirmed trip: '
        'the summary reopens', () async {
      expect(LocalStorageService.getActiveTripId(), isNull);
      const trip = TripModel(
        id: 1460,
        status: TripStatus.completed,
        paymentMethod: 'cash',
        paymentStatus: 'pending',
      );
      trips.active = trip;
      trips.fresh = trip;
      final ok = await c
          .read(tripSessionNotifierProvider.notifier)
          .recoverPendingCash();
      expect(ok, isTrue);
      expect(c.read(tripSessionNotifierProvider).trip?.id, 1460);
      expect(c.read(tripSessionNotifierProvider).needsCashCollection, isTrue);
    });
  });

  // Round 19: "Fare ₹0" after "Cash collected". The server leaves `final_fare`
  // null on an ordinary trip, and a trip accepted from a notification starts
  // with no fare at all.
  test('the read-back fills the fare when final_fare is null', () async {
    final notifier = c.read(tripSessionNotifierProvider.notifier);
    notifier.resumeActiveTrip(
      const TripModel(id: 9, status: TripStatus.inProgress),
    );
    trips.fresh = const TripModel(
      id: 9,
      status: TripStatus.completed,
      paymentMethod: 'cash',
      estimatedFare: '135.68',
    );
    await notifier.refreshCompletedTrip();
    await notifier.confirmCash();
    final trip = c.read(tripSessionNotifierProvider).trip!;
    expect(trip.finalFare ?? trip.estimatedFare, '135.68');
  });

  // Round 20, trip 1539: the fare read back ₹344 (₹2 waiting), the earning
  // stayed the offer's ₹342.
  test('the read-back takes the settled earning', () async {
    final notifier = c.read(tripSessionNotifierProvider.notifier);
    notifier.resumeActiveTrip(
      const TripModel(
        id: 10,
        status: TripStatus.inProgress,
        estimatedFare: '342.00',
        driverEarning: '342.00',
      ),
    );
    trips.fresh = const TripModel(
      id: 10,
      status: TripStatus.completed,
      paymentMethod: 'cash',
      estimatedFare: '342.00',
      finalFare: '344.00',
      driverEarning: '344.00',
    );
    await notifier.refreshCompletedTrip();
    final trip = c.read(tripSessionNotifierProvider).trip!;
    expect(trip.finalFare, '344.00');
    expect(trip.driverEarning, '344.00');
  });
}
