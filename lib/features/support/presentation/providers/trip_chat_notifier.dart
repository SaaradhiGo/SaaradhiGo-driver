import 'dart:async';
import 'dart:math' show Random;
import 'package:saaradhigo_driver/ui/sg_l10n.dart';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/connectivity_provider.dart';
import '../../../../core/network/websocket_service.dart';
import '../../../../core/utils/app_logger.dart';
import '../../../../domain/models/chat_message_model.dart';
import '../../data/data_sources/trip_chat_consumer.dart';
import 'support_providers.dart';

/// Drives one trip's passenger chat: loads the REST history, then attaches to
/// the `TripChatConsumer` socket for live messages.
///
/// Lifecycle: [open] loads history and connects the socket; [close] tears the
/// consumer down.
///
/// A sent line is shown at once as a pending bubble carrying a `client_id`.
/// The server stores it and broadcasts it back with the same `client_id`, and
/// that broadcast REPLACES the pending bubble (it used to be added beside it,
/// so every line showed twice). A server that does not echo a `client_id`
/// still matches by the sender and text; one that echoes nothing leaves the
/// pending bubble as the line.
class TripChatNotifier extends Notifier<TripChatState> {
  TripChatConsumer? _consumer;
  StreamSubscription<TripChatEvent>? _eventSub;
  StreamSubscription<WebSocketState>? _connSub;
  bool _disposed = false;
  int _sentCount = 0;
  bool _onScreen = true;
  final _random = Random();

  @override
  TripChatState build() {
    // Pause/resume the chat socket's reconnect budget with platform
    // connectivity so airplane mode never exhausts the backoff while a chat is
    // open (docs/14_ERROR_HANDLING.md:18).
    ref.listen<bool>(isOnlineNetworkProvider, (previous, next) {
      if (previous == next) return;
      _consumer?.updateNetworkStatus(next);
    });
    ref.onDispose(() {
      _disposed = true;
      _teardown();
    });
    return const TripChatState();
  }

  /// Opens a chat for [tripId]: fetch REST history, then connect the socket.
  ///
  /// With [readOnly] (the trip is over) only the history is read: no socket.
  Future<void> open(int tripId, {bool readOnly = false}) async {
    if (!readOnly && _consumer != null && _consumer!.tripId == tripId) return;

    _teardown();
    _onScreen = true;
    final repository = ref.read(supportRepositoryProvider);
    state = TripChatState(connecting: !readOnly, isLoadingHistory: true);

    // History first so the room has context before live frames arrive.
    try {
      final history = await repository.getTripChatHistory(tripId.toString());
      if (_disposed) return;
      state = state.copyWith(
        messages: history,
        isLoadingHistory: false,
        errorMessage: null,
      );
    } catch (e) {
      AppLogger.w('Chat history load failed', e);
      if (_disposed) return;
      state = state.copyWith(
        isLoadingHistory: false,
        // Non-fatal: live socket can still start a fresh conversation.
        errorMessage: sgStrings().txCouldNotLoadEarlier,
      );
    }

    if (readOnly) return;
    _attachConsumer(tripId);
    _consumer!.connect();
  }

  void _attachConsumer(int tripId) {
    final consumer = ref.read(tripChatConsumerFactoryProvider)(tripId);
    _consumer = consumer;
    _eventSub = consumer.events.listen(_onEvent);
    _connSub = consumer.connectionState.listen(_onConnectionState);
  }

  void _onEvent(TripChatEvent event) {
    switch (event) {
      case TripChatConnectionEstablished():
        state = state.copyWith(connecting: false, socketError: false);
        // Ask the backend to mark this driver's view as read. A reconnect in
        // the background counts as present on the server, so say away.
        if (_onScreen) {
          _consumer?.markAllRead();
        } else {
          _consumer?.away();
        }

      case TripChatMessageReceived(:final message):
        state = state.copyWith(
          messages: mergeIncoming(state.messages, message),
          errorMessage: null,
        );

      case TripChatErrorEvent(
        :final message,
        :final isChatClosed,
        :final clientId,
      ):
        if (isChatClosed) {
          // The trip is over: the line was not sent. Mark it, say why, and
          // keep the conversation on screen (a banner would replace it).
          state = state.copyWith(
            sending: false,
            chatClosed: true,
            messages: [
              for (final m in state.messages)
                if (clientId != null && m.clientId == clientId)
                  m.copyWith(failed: true)
                else
                  m,
            ],
          );
          return;
        }
        state = state.copyWith(sending: false, errorMessage: message);

      case TripChatUnknownEvent(:final type):
        AppLogger.w('Unhandled chat event type: $type');
    }
  }

  void _onConnectionState(WebSocketState wsState) {
    switch (wsState) {
      case WebSocketState.connecting:
      case WebSocketState.connected:
      case WebSocketState.disconnected:
        break;
      case WebSocketState.error:
        state = state.copyWith(
          socketError: true,
          connecting: false,
          errorMessage: sgStrings().txLostConnectionToChat,
        );
    }
  }

  /// The list after [incoming] arrives: it replaces the sender's pending
  /// bubble (matched by `client_id`, else by the sender's own text), is
  /// dropped when its server id is already shown, and is otherwise appended.
  @visibleForTesting
  static List<ChatMessageModel> mergeIncoming(
    List<ChatMessageModel> current,
    ChatMessageModel incoming,
  ) {
    final clientId = incoming.clientId;
    // Only the driver's own broadcast can replace the driver's pending line:
    // the server sends client_id to both sides, so a rider's line carrying a
    // colliding id must be added, not swallowed.
    var pending =
        clientId == null || clientId.isEmpty || incoming.senderRole != 'driver'
        ? -1
        : current.indexWhere((m) => m.id == 0 && m.clientId == clientId);
    if (pending < 0 && incoming.senderRole == 'driver' && incoming.id > 0) {
      // An older server echoes without the client_id.
      pending = current.indexWhere(
        (m) =>
            m.id == 0 &&
            !m.failed &&
            m.senderRole == 'driver' &&
            m.body == incoming.body,
      );
    }
    if (pending >= 0) {
      return [
        for (var i = 0; i < current.length; i++)
          if (i == pending) incoming else current[i],
      ];
    }
    if (incoming.id > 0 && current.any((m) => m.id == incoming.id)) {
      return current;
    }
    return [...current, incoming];
  }

  /// Sends a line over the socket and shows it as a pending bubble.
  Future<void> send(String body) async {
    final consumer = _consumer;
    final text = body.trim();
    if (consumer == null || text.isEmpty) {
      if (consumer == null) {
        state = state.copyWith(errorMessage: sgStrings().txChatIsNotConnected);
      }
      return;
    }
    state = state.copyWith(sending: true, errorMessage: null);
    final clientId =
        'd-${DateTime.now().millisecondsSinceEpoch}-'
        '${_random.nextInt(1 << 32).toRadixString(36)}-${_sentCount++}';
    consumer.sendMessage(text, clientId: clientId);
    final optimistic = ChatMessageModel(
      id: 0,
      senderRole: 'driver',
      body: text,
      createdAt: DateTime.now().toUtc().toIso8601String(),
      clientId: clientId,
    );
    state = state.copyWith(
      sending: false,
      messages: [...state.messages, optimistic],
    );
  }

  void acknowledgeError() {
    state = state.copyWith(errorMessage: null);
  }

  /// The screen's presence: called every few tens of seconds while it is
  /// visible, and once when it stops being visible.
  void setOnScreen(bool onScreen) {
    final back = onScreen && !_onScreen;
    final gone = !onScreen && _onScreen;
    _onScreen = onScreen;
    if (onScreen) {
      _consumer?.ping();
      if (back) _consumer?.markAllRead();
    } else if (gone) {
      _consumer?.away();
    }
  }

  /// Closes the chat (navigating away, trip settled).
  void close() {
    _consumer?.away();
    _teardown();
  }

  void _teardown() {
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
}
