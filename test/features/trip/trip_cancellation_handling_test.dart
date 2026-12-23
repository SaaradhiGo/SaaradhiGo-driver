import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/core/network/connectivity_provider.dart';
import 'package:saaradhigo_driver/core/network/websocket_service.dart';
import 'package:saaradhigo_driver/core/storage/local_storage_service.dart';
import 'package:saaradhigo_driver/domain/models/trip_model.dart';
import 'package:saaradhigo_driver/features/dashboard/data/data_sources/driver_location_consumer.dart';
import 'package:saaradhigo_driver/features/trip/data/data_sources/trip_status_consumer.dart';
import 'package:saaradhigo_driver/features/trip/domain/repositories/trip_repository.dart';
import 'package:saaradhigo_driver/features/trip/presentation/providers/trip_providers.dart';
import 'package:saaradhigo_driver/features/trip/presentation/widgets/ride_cancelled_bottom_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeTripStatusConsumer implements TripStatusConsumer {
  _FakeTripStatusConsumer(this.tripId);

  @override
  final int tripId;

  final _eventsController = StreamController<TripStatusEvent>.broadcast();
  final _connController = StreamController<WebSocketState>.broadcast();

  bool connected = false;
  bool disposed = false;
  bool connectSlowly = false;
  final List<String> sentActions = [];

  @override
  Stream<TripStatusEvent> get events => _eventsController.stream;

  @override
  Stream<WebSocketState> get connectionState => _connController.stream;

  @override
  void connect() {
    if (connectSlowly) return;
    finishConnecting();
  }

  void finishConnecting() {
    connected = true;
    _connController.add(WebSocketState.connected);
  }

  @override
  void disconnect() {
    connected = false;
    _connController.add(WebSocketState.disconnected);
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    await _eventsController.close();
    await _connController.close();
  }

  @override
  void sendAction(
    String action, {
    String? otp,
    String? reason,
    String? commandId,
  }) {
    sentActions.add(action);
  }

  @override
  void updateNetworkStatus(bool isOnline) {}

  void emitEvent(TripStatusEvent event) {
    _eventsController.add(event);
  }
}

class _FakeTripRepository implements TripRepository {
  TripModel? mockActiveTrip;
  bool shouldThrowOnActiveTrip = false;
  Completer<void>? gate;

  @override
  Future<TripModel?> getActiveTrip() async {
    if (gate != null) await gate!.future;
    if (shouldThrowOnActiveTrip) {
      throw Exception('Network / 404 error');
    }
    return mockActiveTrip;
  }

  @override
  Future<TripModel?> getTrip(int tripId) async => null;

  @override
  Future<void> driverCancel(
    int tripId, {
    required String reason,
    String? note,
  }) async {}

  @override
  Future<void> confirmCash(int tripId) async {}
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStorageService.init();
  });

  tearDown(() async {
    await LocalStorageService.clearAll();
  });

  group('Phase 12.3: Action verb normalization in TripStatusConsumer', () {
    test(
      'tripStatusFromWsAction handles casing, whitespace, and variations',
      () {
        expect(tripStatusFromWsAction('cancel'), equals(TripStatus.cancelled));
        expect(tripStatusFromWsAction('CANCEL'), equals(TripStatus.cancelled));
        expect(
          tripStatusFromWsAction('cancelled'),
          equals(TripStatus.cancelled),
        );
        expect(
          tripStatusFromWsAction('CANCELLED'),
          equals(TripStatus.cancelled),
        );
        expect(
          tripStatusFromWsAction('canceled'),
          equals(TripStatus.cancelled),
        );
        expect(
          tripStatusFromWsAction('CANCELED'),
          equals(TripStatus.cancelled),
        );
        expect(
          tripStatusFromWsAction(' ride_cancelled '),
          equals(TripStatus.cancelled),
        );

        // Other actions
        expect(tripStatusFromWsAction('ACCEPT'), equals(TripStatus.accepted));
        expect(tripStatusFromWsAction(' reached '), equals(TripStatus.reached));
        expect(tripStatusFromWsAction('START'), equals(TripStatus.inProgress));
        expect(
          tripStatusFromWsAction('COMPLETE'),
          equals(TripStatus.completed),
        );
        expect(tripStatusFromWsAction('unknown_verb'), isNull);
      },
    );

    test(
      'TripStatusConsumer.parseEvent extracts cancellation and reason strings',
      () {
        // 1. Standard trip_status_update with 'cancelled'
        final event1 = TripStatusConsumer.parseEvent({
          'type': 'trip_status_update',
          'status': 'cancelled',
          'message': 'Rider found another cab',
        });
        expect(event1, isA<TripStatusChanged>());
        final changed1 = event1 as TripStatusChanged;
        expect(changed1.status, equals(TripStatus.cancelled));
        expect(changed1.message, equals('Rider found another cab'));

        // 2. trip_status_update with uppercase CANCELLED and 'reason' fallback
        final event2 = TripStatusConsumer.parseEvent({
          'type': 'trip_status_update',
          'status': 'CANCELLED',
          'reason': 'Passenger requested cancellation',
        });
        expect(event2, isA<TripStatusChanged>());
        final changed2 = event2 as TripStatusChanged;
        expect(changed2.status, equals(TripStatus.cancelled));
        expect(changed2.message, equals('Passenger requested cancellation'));

        // 3. Dedicated event type 'trip_cancelled'
        final event3 = TripStatusConsumer.parseEvent({
          'type': 'trip_cancelled',
          'message': 'Cancelled via backend admin',
        });
        expect(event3, isA<TripStatusChanged>());
        final changed3 = event3 as TripStatusChanged;
        expect(changed3.status, equals(TripStatus.cancelled));
        expect(changed3.message, equals('Cancelled via backend admin'));
      },
    );
  });

  group('Phase 12.3: TripSessionNotifier cancellation handling & teardown', () {
    test(
      'transitions to cancelled status, sets cancellationReason, and clears active trip id',
      () async {
        late _FakeTripStatusConsumer consumer;
        final fakeRepo = _FakeTripRepository();

        final container = ProviderContainer(
          overrides: [
            isOnlineNetworkProvider.overrideWithValue(true),
            tripStatusConsumerFactoryProvider.overrideWithValue((id) {
              consumer = _FakeTripStatusConsumer(id);
              return consumer;
            }),
            tripRepositoryProvider.overrideWithValue(fakeRepo),
          ],
        );
        addTearDown(container.dispose);

        final notifier = container.read(tripSessionNotifierProvider.notifier);

        // Start an active trip in accepted state
        const initialTrip = TripModel(
          id: 505,
          status: TripStatus.accepted,
          pickupAddress: 'Banjara Hills',
          destinationAddress: 'Airport',
        );
        notifier.resumeActiveTrip(initialTrip);

        var state = container.read(tripSessionNotifierProvider);
        expect(state.isActive, isTrue);
        expect(state.status, equals(TripStatus.accepted));
        expect(LocalStorageService.getActiveTripId(), equals('505'));

        // Emit cancellation event over socket
        consumer.emitEvent(
          const TripStatusChanged(
            status: TripStatus.cancelled,
            message: 'Your ride has been cancelled.',
            raw: {
              'type': 'trip_status_update',
              'status': 'cancelled',
              'reason': 'too_long',
              'cancelled_by': 'rider',
            },
          ),
        );
        await Future<void>.delayed(Duration.zero);

        state = container.read(tripSessionNotifierProvider);
        // Status is cancelled
        expect(state.status, equals(TripStatus.cancelled));
        // The reason CODE and the actor, never the generic message.
        expect(state.cancellationReason, equals('too_long'));
        expect(state.trip?.cancelledBy, equals('rider'));
        // Route guard flags
        expect(state.isTerminal, isTrue);
        expect(state.isActive, isFalse);
        // Consumer detached and active trip id cleared
        expect(LocalStorageService.getActiveTripId(), isNull);
      },
    );

    test(
      'checkActiveTripOnResume transitions active session to cancelled when backend returns terminal/null',
      () async {
        late _FakeTripStatusConsumer consumer;
        final fakeRepo = _FakeTripRepository();

        final container = ProviderContainer(
          overrides: [
            isOnlineNetworkProvider.overrideWithValue(true),
            tripStatusConsumerFactoryProvider.overrideWithValue((id) {
              consumer = _FakeTripStatusConsumer(id);
              return consumer;
            }),
            tripRepositoryProvider.overrideWithValue(fakeRepo),
          ],
        );
        addTearDown(container.dispose);

        final notifier = container.read(tripSessionNotifierProvider.notifier);

        // In active session
        const initialTrip = TripModel(
          id: 707,
          status: TripStatus.inProgress,
          pickupAddress: 'Madhapur',
          destinationAddress: 'Secunderabad',
        );
        notifier.resumeActiveTrip(initialTrip);

        expect(container.read(tripSessionNotifierProvider).isActive, isTrue);

        // Backend now returns cancelled trip
        fakeRepo.mockActiveTrip = const TripModel(
          id: 707,
          status: TripStatus.cancelled,
          cancelledBy: 'rider',
        );

        await notifier.checkActiveTripOnResume();

        final state = container.read(tripSessionNotifierProvider);
        expect(state.status, equals(TripStatus.cancelled));
        expect(state.isTerminal, isTrue);
        expect(state.isActive, isFalse);
        // No invented reason; the actor is the server's.
        expect(state.cancellationReason, isNull);
        expect(state.trip?.cancelledBy, 'rider');
        expect(LocalStorageService.getActiveTripId(), isNull);
      },
    );

    // Round 9 on the Moto: Accept in the notification brings the app to the
    // front, the resume check asked /ride/active/ before the accept reached
    // the server, got 404 and cancelled the ride the driver had just taken.
    for (final socketUp in [false, true]) {
      test(
        'checkActiveTripOnResume leaves a just-accepted ride alone '
        '(${socketUp ? 'accept sent' : 'socket still connecting'})',
        () async {
          late _FakeTripStatusConsumer consumer;
          final fakeRepo = _FakeTripRepository(); // 404: no active trip yet
          final container = ProviderContainer(
            overrides: [
              isOnlineNetworkProvider.overrideWithValue(true),
              tripStatusConsumerFactoryProvider.overrideWithValue((id) {
                consumer = _FakeTripStatusConsumer(id)..connectSlowly = true;
                return consumer;
              }),
              tripRepositoryProvider.overrideWithValue(fakeRepo),
            ],
          );
          addTearDown(container.dispose);
          final notifier = container.read(tripSessionNotifierProvider.notifier);

          await notifier.acceptFromRequest(
            const DriverLocationRideRequest({'trip_id': 1486}),
          );
          if (socketUp) {
            consumer
              ..finishConnecting()
              ..emitEvent(const TripConnectionEstablished(tripId: 1486));
            await Future<void>.delayed(Duration.zero);
            expect(consumer.sentActions, contains('accept'));
          }
          expect(notifier.acceptAwaitingServer, isTrue);

          await notifier.checkActiveTripOnResume();

          final state = container.read(tripSessionNotifierProvider);
          expect(state.status, isNot(TripStatus.cancelled));
          expect(state.trip?.id, 1486);
          expect(consumer.disposed, isFalse);
        },
      );
    }

    test('a stale resume answer does not cancel what the socket confirmed '
        'meanwhile', () async {
      late _FakeTripStatusConsumer consumer;
      final fakeRepo = _FakeTripRepository()..gate = Completer<void>();
      final container = ProviderContainer(
        overrides: [
          isOnlineNetworkProvider.overrideWithValue(true),
          tripStatusConsumerFactoryProvider.overrideWithValue((id) {
            consumer = _FakeTripStatusConsumer(id);
            return consumer;
          }),
          tripRepositoryProvider.overrideWithValue(fakeRepo),
        ],
      );
      addTearDown(container.dispose);
      final notifier = container.read(tripSessionNotifierProvider.notifier);
      notifier.resumeActiveTrip(
        const TripModel(id: 808, status: TripStatus.accepted),
      );

      final check = notifier.checkActiveTripOnResume();
      // The socket moves the trip on while /ride/active/ is in flight.
      consumer.emitEvent(
        const TripStatusChanged(status: TripStatus.reached, raw: {}),
      );
      await Future<void>.delayed(Duration.zero);
      fakeRepo.gate!.complete(); // ...then the old 404 arrives.
      await check;

      final state = container.read(tripSessionNotifierProvider);
      expect(state.status, TripStatus.reached);
      expect(consumer.disposed, isFalse);
    });
  });

  group('Phase 12.3: RideCancelledBottomSheet widget test', () {
    testWidgets('renders cancellation modal and triggers onDismiss', (
      tester,
    ) async {
      bool dismissed = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RideCancelledBottomSheet(
              reason: 'too_long',
              autoDismissSeconds: 0, // disable countdown during tap test
              onDismiss: () {
                dismissed = true;
              },
            ),
          ),
        ),
      );

      // No actor from the server: a neutral title, never a guess.
      expect(find.text('Trip cancelled'), findsOneWidget);
      expect(find.text('Reason: Waited too long'), findsOneWidget);
      expect(find.text('Back to home'), findsOneWidget);

      await tester.tap(find.text('Back to home'));
      await tester.pump();

      expect(dismissed, isTrue);
    });
  });
}
