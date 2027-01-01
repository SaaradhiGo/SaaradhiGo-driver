import 'dart:async';
import 'dart:ui' show Locale;
import 'package:saaradhigo_driver/ui/sg_l10n.dart';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/user_error.dart';
import '../../../../core/network/connectivity_provider.dart';
import '../../../../core/network/websocket_service.dart';
import '../../../../core/storage/local_storage_service.dart';
import '../../../../core/utils/app_logger.dart';
import '../../../../domain/models/trip_model.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../ui/sg_text.dart';
import '../../../dashboard/data/data_sources/driver_location_consumer.dart';
import '../../data/data_sources/trip_status_consumer.dart';
import '../../domain/support_end.dart';
import 'live_eta_provider.dart';
import 'trip_providers.dart';

/// Owns the per-trip socket and drives the ride lifecycle state machine.
///
/// Lifecycle (WS action verb → resulting [TripStatus]):
/// accept→accepted, reached→reached, start→in_progress, complete→completed,
/// cancel→cancelled. On success the backend does NOT reply directly — it
/// group-sends a `trip_status_update`; on failure it sends `{type:error}`.
class TripSessionNotifier extends Notifier<TripSessionState> {
  static String? _reasonCode(Map<String, dynamic> raw) {
    for (final k in const ['cancellation_reason', 'reason', 'cancel_reason']) {
      final v = raw[k]?.toString().trim();
      if (v != null && v.isNotEmpty) return v;
    }
    return null;
  }

  /// Messages this notifier puts on screen, in the app's language.
  AppLocalizations get _l =>
      lookupAppLocalizations(Locale(SgText.languageCode));

  TripStatusConsumer? _consumer;
  StreamSubscription<TripStatusEvent>? _eventSub;
  StreamSubscription<WebSocketState>? _connSub;

  /// Set between opening the socket and receiving `connection_established`, so
  /// the queued action (accept) is sent exactly once the channel is ready.
  bool _pendingAccept = false;

  /// The `command_id` of the accept for the current offer. Generated once per
  /// accepted offer and reused, so the accept is one identifiable command
  /// however the socket behaves.
  String? _acceptCommandId;

  /// Bumped whenever the session is replaced (accept, rejoin, clear,
  /// release). A server answer requested under an older generation describes
  /// a session that no longer exists and must not be applied to this one.
  int _generation = 0;

  /// True from the Accept tap until the server has answered for that trip.
  bool get acceptAwaitingServer =>
      _pendingAccept ||
      (_acceptWatchdog != null &&
          state.status != TripStatus.accepted &&
          !state.isTerminal);

  /// Bounds the wait between accepting an offer and the backend confirming it.
  ///
  /// THE FAILURE THIS CLOSES (trip #79 on QA)
  /// The driver accepted an offer the backend had ALREADY cancelled
  /// (`no_driver_accepted`). The accept was refused, no `trip_status_update`
  /// ever arrived, and the app sat on "Preparing ride…" forever -- while
  /// holding the trip screen, so it showed no further offers and the driver
  /// was invisible to dispatch while still appearing online. There was no
  /// timeout anywhere on this path.
  Timer? _acceptWatchdog;

  /// Long enough for a slow network to deliver the update, short enough that
  /// a driver is not stranded on a dead screen.
  static const Duration _acceptTimeout = Duration(seconds: 15);

  @override
  TripSessionState build() {
    // Pause/resume the trip socket's reconnect budget with platform
    // connectivity so airplane mode never exhausts the backoff while a trip is
    // in flight (docs/14_ERROR_HANDLING.md:18).
    ref.listen<bool>(isOnlineNetworkProvider, (previous, next) {
      if (previous == next) return;
      _consumer?.updateNetworkStatus(next);
    });
    ref.onDispose(_teardown);
    return const TripSessionState();
  }

  // ---------------------------------------------------------------------------
  // Public API
  // ---------------------------------------------------------------------------

  /// Accepts a socket-dispatched ride: opens the trip channel and, once
  /// connected, sends `{"action":"accept"}`.
  Future<void> acceptFromRequest(DriverLocationRideRequest request) async {
    final tripId = request.tripId;
    if (tripId == null) {
      state = state.copyWith(errorMessage: _l.tripMissingId);
      return;
    }
    // A second tap, or a second channel delivering the same offer, must not
    // open a second socket or send a second accept.
    if (state.trip != null && !state.isTerminal) {
      AppLogger.i(
        'Accept for trip $tripId ignored: trip ${state.trip?.id} is already '
        'in the session',
      );
      return;
    }

    final initial = _tripFromPayload(request.payload, tripId);
    _generation++;
    state = TripSessionState(
      trip: initial,
      status: TripStatus.requested,
      connecting: true,
    );

    _acceptCommandId =
        'accept-$tripId-${DateTime.now().microsecondsSinceEpoch}';
    AppLogger.i('Accept queued for trip $tripId ($_acceptCommandId)');
    _pendingAccept = true;
    _attachConsumer(tripId);
    _consumer!.connect();
    _armAcceptWatchdog();
  }

  /// Crash recovery: rejoins an in-flight trip returned by `GET /ride/active/`.
  void resumeActiveTrip(TripModel trip) {
    if (!trip.isActiveOnServer) return;
    if (state.trip?.id == trip.id && !state.isTerminal) return;

    // If an assigned active trip arrives with 'requested', normalize to 'accepted'
    // so the driver enters the active lifecycle (heading to pickup) immediately.
    final effectiveStatus = (trip.status == TripStatus.requested)
        ? TripStatus.accepted
        : trip.status;
    final effectiveTrip = (effectiveStatus != trip.status)
        ? trip.copyWith(status: effectiveStatus)
        : trip;

    AppLogger.i(
      'Resuming active trip ${trip.id} in state: ${effectiveStatus.name}',
    );
    _generation++;
    state = TripSessionState(
      trip: effectiveTrip,
      status: effectiveStatus,
      connecting: true,
    );
    _pendingAccept = false;
    _attachConsumer(trip.id);
    _consumer!.connect();
    unawaited(LocalStorageService.setActiveTripId(trip.id.toString()));
  }

  /// Home's crash recovery and resume check: asks the server for this
  /// driver's in-flight trip and returns it when Home should rejoin it.
  ///
  /// THE FAILURE THIS CLOSES (quick accept on resume, QA 2026-11-06)
  /// Resume fires this request. A driver who taps Accept while it is in
  /// flight starts a session the request knows nothing about; its answer
  /// ("no active trip", true when it was asked) then cleared that session
  /// and tore the trip socket down before the accept was sent. So an answer
  /// is applied only to the session it was asked about, and never to an
  /// accept still waiting for the server -- the accept watchdog asks the
  /// server again for that one.
  Future<TripModel?> reconcileWithServer() async {
    final generation = _generation;
    final trip = await ref.read(tripRepositoryProvider).getActiveTrip();
    if (!ref.mounted) return null;
    if (generation != _generation || acceptAwaitingServer) {
      AppLogger.i(
        'Active-trip answer (trip ${trip?.id}) ignored: the session changed '
        'while it was in flight (accept pending: $acceptAwaitingServer)',
      );
      return null;
    }
    if (trip == null || !trip.isActiveOnServer) {
      if (state.isActive) clear();
      return null;
    }
    return trip;
  }

  /// Launch recovery for a cash trip that was completed but not confirmed.
  ///
  /// `GET /ride/active/` 404s once a trip is completed, so a driver who closed
  /// the app on the cash screen came back to an empty Home with no way to
  /// confirm. The stored trip id is kept while cash is owed, so read that trip:
  /// completed + cash + payment not completed reopens the summary (Cash
  /// collected over REST, Rate). The id is cleared once the trip is settled or
  /// no longer owes cash; a failed read keeps it for the next try.
  /// True when the summary was reopened.
  Future<bool> recoverPendingCash() async {
    if (state.needsCashCollection) return true;
    if (state.isActive || _pendingAccept) return false;
    var stored = int.tryParse(LocalStorageService.getActiveTripId() ?? '');
    final generation = _generation;
    try {
      final repo = ref.read(tripRepositoryProvider);
      if (stored == null) {
        // No stored id (it was cleared, or never written for a trip accepted
        // from a notification): the server's own "active" trip still names a
        // completed trip whose cash is unconfirmed (seen on the Moto G, trip
        // 1460: GET /ride/active/ returned it with 200).
        stored = (await repo.getActiveTrip())?.id;
        if (stored == null) return false;
      }
      final trip = await repo.getTrip(stored);
      if (!ref.mounted || generation != _generation || state.isActive) {
        return false;
      }
      final owed =
          trip != null &&
          trip.status == TripStatus.completed &&
          trip.paymentMethod == 'cash' &&
          trip.paymentStatus != 'completed' &&
          trip.paymentStatus != 'waived';
      if (!owed) {
        // Settled, waived, not cash, or still running (the active-trip check
        // owns that): nothing to confirm.
        if (trip == null || trip.status.isTerminal) {
          unawaited(LocalStorageService.clearActiveTripId());
        }
        return false;
      }
      AppLogger.i('Reopening the cash confirmation for trip $stored');
      state = TripSessionState(trip: trip, status: TripStatus.completed);
      return true;
    } on DioException catch (error) {
      // The trip is gone (404): nothing to confirm. Anything else (offline,
      // 5xx): keep the id and try again next time.
      if (error.response?.statusCode == 404) {
        unawaited(LocalStorageService.clearActiveTripId());
      }
      return false;
    } catch (error, stackTrace) {
      AppLogger.w('Could not recover the cash confirmation', error, stackTrace);
      return false;
    }
  }

  /// Checks active trip on app resume (e.g. returning from Google Maps).
  /// If the trip was cancelled while away or no longer active on the backend,
  /// transitions to cancelled state and alerts the driver.
  ///
  /// Skipped while an Accept is still waiting for the server: the trip is not
  /// ours on the backend until the accept lands, so `/ride/active/` answers
  /// 404 and the check would cancel a ride the driver just took. Accepting
  /// from the notification resumes the app at exactly that moment (round 9).
  /// The accept watchdog owns that window.
  Future<void> checkActiveTripOnResume() async {
    if (!state.isActive || acceptAwaitingServer) return;

    // An answer to a question asked before the session moved on (a new
    // session, or the socket reporting a status meanwhile) is stale and must
    // not cancel what the socket has since confirmed.
    final generation = _generation;
    final askedAt = state.status;
    bool stale() =>
        !ref.mounted ||
        _generation != generation ||
        state.status != askedAt ||
        acceptAwaitingServer;

    try {
      final repo = ref.read(tripRepositoryProvider);
      final id = state.trip?.id;
      final trip = await repo.getActiveTrip();
      if (trip != null && trip.isActiveOnServer) return;
      if (stale()) return;
      // Not active any more: read what happened to OUR trip rather than
      // guess. A trip completed while the app was away goes to the summary
      // (and the cash confirmation); a cancel says who, when the server says.
      var ended = trip != null && trip.id == id ? trip : null;
      if (ended == null && id != null) ended = await repo.getTrip(id);
      if (stale() || state.trip?.id != id || !state.isActive) return;
      AppLogger.w(
        'Active trip check on resume: trip $id is ${ended?.status.name} '
        'on the backend',
      );
      HapticFeedback.heavyImpact();
      if (ended != null && ended.status == TripStatus.completed) {
        state = state.copyWith(
          status: TripStatus.completed,
          trip: state.trip?.copyWith(
            status: TripStatus.completed,
            finalFare: ended.finalFare ?? state.trip?.finalFare,
            estimatedFare: ended.estimatedFare ?? state.trip?.estimatedFare,
            paymentMethod: ended.paymentMethod ?? state.trip?.paymentMethod,
            paymentStatus: ended.paymentStatus ?? state.trip?.paymentStatus,
            paidWith: ended.paidWith ?? state.trip?.paidWith,
            riderPayable: ended.riderPayable ?? state.trip?.riderPayable,
            promoDiscount: ended.promoDiscount ?? state.trip?.promoDiscount,
            driverEarning: ended.driverEarning ?? state.trip?.driverEarning,
          ),
          connecting: false,
          actionInProgress: false,
        );
        // Cash still to collect: keep the channel, the backend takes the
        // confirmation only over it.
        if (!state.needsCashCollection) {
          _detachConsumer();
          unawaited(LocalStorageService.clearActiveTripId());
        }
        return;
      }
      state = state.copyWith(
        status: TripStatus.cancelled,
        trip: state.trip?.copyWith(
          status: TripStatus.cancelled,
          cancelledBy: ended?.cancelledBy,
        ),
        cancellationReason: ended?.cancellationReason,
        connecting: false,
        actionInProgress: false,
      );
      _detachConsumer();
      unawaited(LocalStorageService.clearActiveTripId());
    } catch (e, st) {
      AppLogger.w('Failed checking active trip on resume', e, st);
    }
  }

  /// Driver arrived at pickup: `{"action":"reached"}`.
  void markReached() => _sendAction('reached');

  /// Start the ride with the rider's 6-digit OTP: `{"action":"start","otp":…}`.
  void startRide(String otp) {
    state = state.copyWith(otpError: null);
    _sendAction('start', otp: otp);
  }

  /// Complete the ride: `{"action":"complete"}`.
  void completeRide() => _sendAction('complete');

  /// Cancel the ride over the socket: `{"action":"cancel","reason":…}`.
  void cancelTrip({String? reason}) => _sendAction('cancel', reason: reason);

  /// Confirm cash collected (cash trips).
  ///
  /// THE FAILURE THIS CLOSES (round 5, Moto G)
  /// This used to write `{"action":"confirm_cash"}` to the trip socket and
  /// wait. After the rating, or a pause, the socket was closed, so nothing
  /// reached the server and the button stayed busy for ever. It is a REST call
  /// now (`POST /ride/trip/<id>/confirm-cash/`, idempotent), which does not
  /// depend on the socket, and it always ends: confirmed, the server's
  /// refusal, or a translated "try again" with the button free to Retry.
  Future<void> confirmCash() async {
    final trip = state.trip;
    if (trip == null || state.actionInProgress || state.cashConfirmed) return;
    final generation = _generation;
    state = state.copyWith(
      actionInProgress: true,
      cashError: null,
      cashCanLeave: false,
    );
    try {
      await ref.read(tripRepositoryProvider).confirmCash(trip.id);
      if (!ref.mounted || generation != _generation) return;
      _applyCashConfirmed();
    } catch (error, stackTrace) {
      AppLogger.w('Cash confirmation failed', error, stackTrace);
      if (!ref.mounted || generation != _generation) return;
      final conflict =
          error is DioException && error.response?.statusCode == 409;
      if (conflict && await _cashAlreadySettled(trip.id, generation)) return;
      if (!ref.mounted || generation != _generation) return;
      state = state.copyWith(
        actionInProgress: false,
        cashError: _cashMessage(error),
        // A refusal that retrying cannot change (409 CASH_NOT_CONFIRMED):
        // Retry would 409 again, so the driver can also leave.
        cashCanLeave: conflict,
      );
    }
  }

  /// After a 409, re-read the trip: when it no longer needs cash collected
  /// (not a cash trip, waived, or already paid) the summary settles to Done
  /// and the stored active trip is cleared. True when it did.
  Future<bool> _cashAlreadySettled(int tripId, int generation) async {
    try {
      final fresh = await ref.read(tripRepositoryProvider).getTrip(tripId);
      if (!ref.mounted || generation != _generation) return true;
      if (fresh == null) return false;
      final stillOwed =
          fresh.paymentMethod == 'cash' &&
          fresh.paymentStatus != 'waived' &&
          fresh.paymentStatus != 'completed';
      if (stillOwed) return false;
      // Paid online meanwhile: the summary says so, not "cash collected".
      await _refreshCompletedTrip(tripId);
      if (!ref.mounted || generation != _generation) return true;
      _applyCashConfirmed();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// The server's own words for a refusal (409: not a cash trip, already paid
  /// another way; 404), a plain "try again" for everything else (no network,
  /// 5xx, a timeout).
  String _cashMessage(Object error) {
    if (error is DioException) {
      final status = error.response?.statusCode;
      if (status != null && status >= 400 && status < 500) {
        final problem = userErrorOf(error, l: _l);
        if (error.response?.data is Map) return problem.message;
      }
    }
    return _l.tripCashFailed;
  }

  void _applyCashConfirmed() {
    state = state.copyWith(
      cashConfirmed: true,
      actionInProgress: false,
      cashError: null,
      cashCanLeave: false,
    );
    _detachConsumer();
    unawaited(LocalStorageService.clearActiveTripId());
  }

  /// Clears a settled/aborted session so the driver returns to idle.
  void clear() {
    _cancelAcceptWatchdog();
    _teardown();
    _generation++;
    _pendingAccept = false;
    _acceptCommandId = null;
    state = const TripSessionState();
    unawaited(LocalStorageService.clearActiveTripId());
  }

  /// Dismisses a non-fatal banner error without tearing down the session.
  void acknowledgeError() =>
      state = state.copyWith(errorMessage: null, otpError: null);

  // ---------------------------------------------------------------------------
  // Socket wiring
  // ---------------------------------------------------------------------------

  void _attachConsumer(int tripId) {
    _detachConsumer();
    final consumer = ref.read(tripStatusConsumerFactoryProvider)(tripId);
    _consumer = consumer;
    _eventSub = consumer.events.listen(_onEvent);
    _connSub = consumer.connectionState.listen(_onConnectionState);
  }

  void _detachConsumer() {
    _eventSub?.cancel();
    _eventSub = null;
    _connSub?.cancel();
    _connSub = null;
    final consumer = _consumer;
    _consumer = null;
    if (consumer != null) {
      consumer.disconnect();
      unawaited(consumer.dispose());
    }
  }

  void _sendAction(
    String action, {
    String? otp,
    String? reason,
    String? commandId,
  }) {
    final consumer = _consumer;
    if (consumer == null) {
      state = state.copyWith(errorMessage: _l.tripNotConnected);
      return;
    }
    AppLogger.i(
      'Sending $action for trip ${consumer.tripId}'
      '${commandId == null ? '' : ' ($commandId)'}',
    );
    state = state.copyWith(actionInProgress: true, errorMessage: null);
    consumer.sendAction(action, otp: otp, reason: reason, commandId: commandId);
  }

  void _onEvent(TripStatusEvent event) {
    switch (event) {
      case TripConnectionEstablished():
        state = state.copyWith(connecting: false);
        if (_pendingAccept) {
          _pendingAccept = false;
          _sendAction('accept', commandId: _acceptCommandId);
        }

      case TripStatusChanged(:final status, :final message, :final raw):
        AppLogger.i('Trip ${_consumer?.tripId} → ${status.name}');
        // The backend has spoken about this trip, so the acceptance is no
        // longer in doubt and the watchdog must not fire later and tear down
        // a ride that is genuinely ours.
        _cancelAcceptWatchdog();
        // Who cancelled, exactly as the frame says (`cancelled_by`).
        final actor = raw['cancelled_by']?.toString();
        final trip = state.trip?.copyWith(
          status: status,
          cancelledBy: status == TripStatus.cancelled
              ? (actor ?? state.trip?.cancelledBy)
              : state.trip?.cancelledBy,
        );
        if (status == TripStatus.cancelled) {
          HapticFeedback.heavyImpact();
        }
        final endedBySupport =
            status == TripStatus.completed && isSupportEndMessage(message);
        final releasedBySupport =
            status == TripStatus.cancelled && isSupportCancelMessage(message);
        state = state.copyWith(
          status: status,
          trip: trip,
          // The reason CODE the frame carries, never its generic message:
          // the screen shows a reason only for a code it can translate.
          cancellationReason: (status == TripStatus.cancelled)
              ? (_reasonCode(raw) ?? state.cancellationReason)
              : state.cancellationReason,
          connecting: false,
          actionInProgress: false,
          otpError: null,
          endedBySupport: endedBySupport,
          releasedBySupport: releasedBySupport,
        );
        // A completed cash trip, or one support ended, is read back from the
        // server: its final fare, and `rider_payable` when a promo held on it
        // (the cash to collect), are not on the socket.
        // A trip accepted from a notification has no payment method yet
        // either: read it back for every completed trip.
        if (status == TripStatus.completed) {
          unawaited(_refreshCompletedTrip(trip?.id));
        }
        if (status == TripStatus.accepted) {
          final id = _consumer?.tripId;
          if (id != null) {
            unawaited(LocalStorageService.setActiveTripId(id.toString()));
          }
        }
        if (status.isTerminal) {
          // A completed cash trip still needs the driver to confirm collection,
          // which the backend accepts only over a live socket while the trip is
          // `completed`. Keep the channel (and the persisted id, for recovery)
          // open in that case; release it for every other terminal outcome.
          if (state.needsCashCollection) {
            AppLogger.i('Holding socket open for cash confirmation');
          } else if (status == TripStatus.completed &&
              trip?.paymentMethod == null) {
            // The payment method is not known yet (a trip accepted from a
            // notification carries none): keep the stored id. Clearing it here
            // lost the cash confirmation on a restart (Moto G, trip 1460).
            // `_refreshCompletedTrip` settles it once the trip is read back.
            AppLogger.i('Completed; waiting to learn the payment method');
          } else {
            _detachConsumer();
            unawaited(LocalStorageService.clearActiveTripId());
          }
        }

      case TripCashConfirmed():
        // The socket's own acknowledgement, if the REST call has not already
        // settled it.
        AppLogger.i('Cash collection confirmed for trip ${_consumer?.tripId}');
        _applyCashConfirmed();

      case TripTakenEvent():
        AppLogger.i(sgStrings().txTripTakenByAnother);
        _cancelAcceptWatchdog();
        _detachConsumer();
        unawaited(LocalStorageService.clearActiveTripId());
        state = state.copyWith(
          takenByOther: true,
          connecting: false,
          actionInProgress: false,
        );

      case TripStatusErrorEvent(:final message, :final isOtpError):
        AppLogger.w('Trip action rejected: $message');
        // The backend refused something. If we were still waiting for an
        // accept to be confirmed, that refusal IS the answer -- reconcile now
        // rather than sitting on the screen until the watchdog fires.
        if (_acceptWatchdog != null && state.status != TripStatus.accepted) {
          _cancelAcceptWatchdog();
          // Hand the backend's reason along. Without this the driver was told
          // "That ride is no longer available" when the truth was a fatigue
          // lockout with an expiry time -- seen on QA, where the app logged
          // the real message and then showed a different one.
          unawaited(_reconcileAfterAcceptTimeout(refusal: message));
          return;
        }
        if (isOtpError) {
          state = state.copyWith(actionInProgress: false, otpError: message);
        } else {
          state = state.copyWith(
            actionInProgress: false,
            errorMessage: message,
          );
        }

      case TripEtaUpdated(:final tripId, :final dropEtaMin):
        final id = tripId ?? state.trip?.id;
        if (id != null) {
          ref.read(liveDropEtaProvider.notifier).set(id, dropEtaMin);
        }

      case TripStatusUnknownEvent(:final type):
        AppLogger.w('Unhandled trip event type: $type');
    }
  }

  /// The summary asks again while an online fare is still unpaid, so it says
  /// "Paid" only once the server does.
  Future<void> refreshCompletedTrip() => _refreshCompletedTrip(state.trip?.id);

  /// Reads the finished trip back and merges the money fields into the
  /// session's trip. Best effort: on any failure the summary keeps what it had.
  Future<void> _refreshCompletedTrip(int? tripId) async {
    if (tripId == null) return;
    try {
      final fresh = await ref.read(tripRepositoryProvider).getTrip(tripId);
      final current = state.trip;
      if (fresh == null || current == null || current.id != tripId) return;
      state = state.copyWith(
        trip: current.copyWith(
          finalFare: fresh.finalFare ?? current.finalFare,
          // The server writes `final_fare` only for a promo or a waiting
          // charge: otherwise the fare is this one, and a trip accepted from a
          // notification does not have it yet.
          estimatedFare: fresh.estimatedFare ?? current.estimatedFare,
          paymentMethod: fresh.paymentMethod ?? current.paymentMethod,
          paymentStatus: fresh.paymentStatus ?? current.paymentStatus,
          paidWith: fresh.paidWith ?? current.paidWith,
          distanceKm: fresh.distanceKm ?? current.distanceKm,
          durationMin: fresh.durationMin ?? current.durationMin,
          promoDiscount: fresh.promoDiscount,
          riderPayable: fresh.riderPayable,
          // Round 20: the earning is settled at completion (a waiting charge
          // raises it); the one the offer carried is stale (trip 1539).
          driverEarning: fresh.driverEarning ?? current.driverEarning,
          waitingAmount: fresh.waitingAmount ?? current.waitingAmount,
          waitingMinutes: fresh.waitingMinutes ?? current.waitingMinutes,
        ),
      );
      // Now the payment method is known: a trip that owes no cash is done
      // (release the socket and the stored id); one that owes cash keeps both.
      if (state.status == TripStatus.completed &&
          state.trip?.paymentMethod != null &&
          !state.needsCashCollection &&
          _consumer != null) {
        _detachConsumer();
        unawaited(LocalStorageService.clearActiveTripId());
      }
    } catch (error, stackTrace) {
      AppLogger.w('Could not read the finished trip back', error, stackTrace);
    }
  }

  void _onConnectionState(WebSocketState wsState) {
    if (state.isTerminal) return;
    switch (wsState) {
      case WebSocketState.connecting:
      case WebSocketState.connected:
      case WebSocketState.disconnected:
        break;
      case WebSocketState.error:
        // Backoff exhausted. Surface it but keep the trip data so the driver
        // can retry via /ride/active/ recovery rather than losing the fare.
        state = state.copyWith(
          socketError: true,
          connecting: false,
          actionInProgress: false,
          errorMessage: _l.tripLostConnection,
        );
    }
  }

  TripModel _tripFromPayload(Map<String, dynamic> payload, int tripId) {
    final json = <String, dynamic>{...payload, 'trip_id': tripId};
    try {
      return TripModel.fromJson(json);
    } catch (error, stackTrace) {
      AppLogger.e('Failed to parse ride_request payload', error, stackTrace);
      return TripModel(id: tripId, status: TripStatus.requested);
    }
  }

  void _teardown() {
    _cancelAcceptWatchdog();
    _detachConsumer();
  }

  // ---------------------------------------------------------------------------
  // Acceptance watchdog
  // ---------------------------------------------------------------------------

  void _armAcceptWatchdog() {
    _cancelAcceptWatchdog();
    _acceptWatchdog = Timer(_acceptTimeout, () {
      unawaited(_reconcileAfterAcceptTimeout());
    });
  }

  void _cancelAcceptWatchdog() {
    _acceptWatchdog?.cancel();
    _acceptWatchdog = null;
  }

  /// The accept was not confirmed in time. Ask the BACKEND what is true.
  ///
  /// The app's own state is the thing in doubt here, so it is not consulted:
  /// `/ride/active/` is authoritative about whether this driver is on a trip.
  ///
  ///   * a live trip for us  -> adopt it and carry on (the update was lost,
  ///                            not the trip)
  ///   * anything else       -> the offer is gone. Release the screen so the
  ///                            driver returns to the duty screen and dispatch
  ///                            can offer them the next ride.
  /// [refusal] is the backend's own words for why an accept was refused,
  /// when there are any. It is preferred over the generic "no longer
  /// available" text, because the two mean very different things to a driver:
  /// one is "somebody else got it", the other is "you are locked out until
  /// 08:25 and nothing you do will help before then".
  Future<void> _reconcileAfterAcceptTimeout({String? refusal}) async {
    _acceptWatchdog = null;

    // Already settled while the timer was pending.
    if (state.isTerminal || state.status == TripStatus.accepted) return;
    if (state.trip == null) return;

    final pendingTripId = state.trip?.id;
    AppLogger.w(
      'Accept not confirmed in time for trip $pendingTripId; '
      'reconciling against the backend',
    );

    TripModel? active;
    try {
      active = await ref.read(tripRepositoryProvider).getActiveTrip();
    } catch (error, stackTrace) {
      // Could not ask. Do NOT strand the driver on the trip screen on the
      // strength of a failed request -- release it and let /ride/active/
      // recovery re-adopt the trip if there really is one.
      AppLogger.w('Reconcile failed', error, stackTrace);
      _releaseUnconfirmedRide(_l.tripUnconfirmed);
      return;
    }

    if (active != null && active.isActiveOnServer) {
      AppLogger.i('Reconcile: backend has trip ${active.id} active; adopting');
      _cancelAcceptWatchdog();
      _pendingAccept = false;

      // Adopt the backend's view directly rather than calling
      // `resumeActiveTrip`: that method early-returns when the session
      // already holds this trip id, which is exactly the situation here --
      // so routing through it left the driver on "Preparing ride…" with a
      // trip the backend had confirmed. Caught by the test below.
      final adopted = (active.status == TripStatus.requested)
          ? active.copyWith(status: TripStatus.accepted)
          : active;
      state = state.copyWith(
        trip: adopted,
        status: adopted.status,
        connecting: false,
        actionInProgress: false,
        errorMessage: null,
      );
      unawaited(LocalStorageService.setActiveTripId(adopted.id.toString()));

      // Re-attach only if we lost the channel; the existing one is already
      // subscribed to this trip.
      if (_consumer == null) {
        _attachConsumer(adopted.id);
        _consumer!.connect();
      }
      return;
    }

    _releaseUnconfirmedRide(
      refusal ?? _l.tripNoLongerAvailable,
      refused: refusal != null,
    );
  }

  /// Drops an unconfirmed ride and returns the driver to the duty screen.
  void _releaseUnconfirmedRide(String message, {bool refused = false}) {
    _cancelAcceptWatchdog();
    _pendingAccept = false;
    _acceptCommandId = null;
    _generation++;
    _detachConsumer();
    unawaited(LocalStorageService.clearActiveTripId());
    state = TripSessionState(
      offerLost: true,
      errorMessage: message,
      refusedByBackend: refused,
    );
  }
}
