/// Round 5 (Moto G): the driver's own chat line showed twice.
///
/// The notifier added an optimistic bubble AND the server's broadcast of the
/// same message. Each line now carries a `client_id`; the broadcast replaces
/// the pending bubble instead of joining it.
library;

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/core/network/connectivity_provider.dart';
import 'package:saaradhigo_driver/core/network/websocket_service.dart';
import 'package:saaradhigo_driver/domain/models/chat_message_model.dart';
import 'package:saaradhigo_driver/features/support/data/data_sources/trip_chat_consumer.dart';
import 'package:saaradhigo_driver/features/support/domain/repositories/support_repository.dart';
import 'package:saaradhigo_driver/features/support/presentation/providers/support_providers.dart';

import '../../core/network/test_websocket_channel.dart';

class _Repo implements SupportRepository {
  @override
  Future<List<ChatMessageModel>> getTripChatHistory(String tripId) async =>
      const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late ProviderContainer container;
  late TestWebSocketChannel channel;

  setUp(() {
    channel = TestWebSocketChannel();
    container = ProviderContainer(
      overrides: [
        isOnlineNetworkProvider.overrideWithValue(true),
        supportRepositoryProvider.overrideWithValue(_Repo()),
        tripChatConsumerFactoryProvider.overrideWithValue(
          (tripId) => TripChatConsumer(
            tripId: tripId,
            tokenReader: () async => 'jwt',
            wsBaseUrlReader: () => 'wss://api.example/',
            serviceFactory: (urlBuilder) => WebSocketService(
              ticketExchanger: (u) async => u,
              urlBuilder: urlBuilder,
              channelFactory: (_) => channel,
            ),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
  });

  Future<TripChatNotifier> openChat() async {
    final notifier = container.read(tripChatNotifierProvider.notifier);
    await notifier.open(101);
    await pumpEventQueue();
    return notifier;
  }

  Map<String, dynamic> lastSent() =>
      jsonDecode(channel.sink.sent.last as String) as Map<String, dynamic>;

  void deliver(Map<String, dynamic> frame) {
    channel.incoming.add(jsonEncode(frame));
  }

  test('a sent line carries a client_id and shows once when echoed', () async {
    final notifier = await openChat();

    await notifier.send("I'm stuck in traffic");
    final frame = lastSent();
    expect(frame['action'], 'send');
    expect(frame['body'], "I'm stuck in traffic");
    final clientId = frame['client_id'] as String;
    expect(clientId, isNotEmpty);
    expect(clientId.length, lessThanOrEqualTo(64));

    // The pending bubble is already on screen.
    var messages = container.read(tripChatNotifierProvider).messages;
    expect(messages, hasLength(1));
    expect(messages.single.id, 0);

    // The server stores it and broadcasts it back with the same client_id.
    deliver({
      'type': 'message',
      'id': 55,
      'sender_role': 'driver',
      'body': "I'm stuck in traffic",
      'created_at': '2026-12-22T10:00:00Z',
      'is_system': false,
      'client_id': clientId,
    });
    await pumpEventQueue();

    messages = container.read(tripChatNotifierProvider).messages;
    expect(messages, hasLength(1), reason: 'the echo replaces, never adds');
    expect(messages.single.id, 55);
    expect(messages.single.clientId, clientId);
  });

  test('the same broadcast delivered twice is still one line', () async {
    await openChat();
    final frame = {
      'type': 'message',
      'id': 60,
      'sender_role': 'rider',
      'body': 'Coming to gate 2',
      'created_at': '2026-12-22T10:01:00Z',
      'is_system': false,
      'client_id': null,
    };
    deliver(frame);
    deliver(frame);
    await pumpEventQueue();
    expect(container.read(tripChatNotifierProvider).messages, hasLength(1));
  });

  test('two identical lines sent in a row stay two lines', () async {
    final notifier = await openChat();
    await notifier.send('OK');
    final first = lastSent()['client_id'] as String;
    await notifier.send('OK');
    final second = lastSent()['client_id'] as String;
    expect(second, isNot(first));

    deliver({
      'type': 'message',
      'id': 71,
      'sender_role': 'driver',
      'body': 'OK',
      'client_id': first,
    });
    deliver({
      'type': 'message',
      'id': 72,
      'sender_role': 'driver',
      'body': 'OK',
      'client_id': second,
    });
    await pumpEventQueue();
    final ids = container
        .read(tripChatNotifierProvider)
        .messages
        .map((m) => m.id)
        .toList();
    expect(ids, [71, 72]);
  });

  test(
    'an older server that echoes without a client_id still shows once',
    () async {
      final notifier = await openChat();
      await notifier.send('OK');
      deliver({
        'type': 'message',
        'id': 80,
        'sender_role': 'driver',
        'body': 'OK',
      });
      await pumpEventQueue();
      final messages = container.read(tripChatNotifierProvider).messages;
      expect(messages, hasLength(1));
      expect(messages.single.id, 80);
    },
  );

  test('CHAT_CLOSED marks that line not sent and says why', () async {
    final notifier = await openChat();
    await notifier.send('Are you there?');
    final clientId = lastSent()['client_id'] as String;

    deliver({'type': 'error', 'reason': 'CHAT_CLOSED', 'client_id': clientId});
    await pumpEventQueue();

    final chat = container.read(tripChatNotifierProvider);
    expect(chat.chatClosed, isTrue);
    expect(chat.messages.single.failed, isTrue);
    // The conversation stays on screen: no error banner replaces it.
    expect(chat.errorMessage, isNull);
  });

  group('mergeIncoming', () {
    const mine = ChatMessageModel(
      id: 0,
      senderRole: 'driver',
      body: 'hi',
      clientId: 'a',
    );

    test('a failed line is not matched by text', () {
      final failed = mine.copyWith(failed: true);
      final merged = TripChatNotifier.mergeIncoming([
        failed,
      ], const ChatMessageModel(id: 9, senderRole: 'driver', body: 'hi'));
      expect(merged, hasLength(2));
    });

    test('a rider line with a colliding client_id is added, not swallowed', () {
      final merged = TripChatNotifier.mergeIncoming(
        [mine],
        const ChatMessageModel(
          id: 9,
          senderRole: 'rider',
          body: 'other',
          clientId: 'a',
        ),
      );
      expect(merged, hasLength(2));
      expect(merged.first.id, 0, reason: 'my pending line is untouched');
    });

    test('a peer line never replaces my pending line', () {
      final merged = TripChatNotifier.mergeIncoming([
        mine,
      ], const ChatMessageModel(id: 9, senderRole: 'rider', body: 'hi'));
      expect(merged, hasLength(2));
    });
  });
}
