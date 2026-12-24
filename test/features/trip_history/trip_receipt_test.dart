import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/domain/models/trip_model.dart';
import 'package:saaradhigo_driver/features/trip_history/data/trip_receipt_api.dart';
import 'package:saaradhigo_driver/features/trip_history/domain/repositories/trip_history_repository.dart';
import 'package:saaradhigo_driver/features/trip_history/presentation/providers/trip_history_providers.dart';
import 'package:saaradhigo_driver/features/trip_history/presentation/receipt_actions.dart';
import 'package:saaradhigo_driver/features/trip_history/presentation/screens/receipt_viewer_screen.dart';
import 'package:saaradhigo_driver/features/trip_history/presentation/screens/trip_details_screen.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.handler);
  final ResponseBody Function(RequestOptions o) handler;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

TripReceiptApi _api(_Adapter a) {
  final dio = Dio(BaseOptions(baseUrl: 'https://api.test/api/v1'))
    ..httpClientAdapter = a;
  return TripReceiptApi(dio);
}

ResponseBody _error(int status, Map<String, dynamic> body) =>
    ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

class _FakeActions extends ReceiptActions {
  _FakeActions();
  final shared = <String>[];
  final saved = <String>[];
  final deleted = <File>[];
  File? stashed;

  @override
  Future<File> stash(String fileName, Uint8List bytes) async {
    final f = File('${Directory.systemTemp.path}/r11-$fileName');
    f.writeAsBytesSync(bytes);
    stashed = f;
    return f;
  }

  @override
  Future<void> share(File file, String fileName) async => shared.add(fileName);

  @override
  Future<bool> save(String fileName, Uint8List bytes) async {
    saved.add(fileName);
    return true;
  }

  @override
  Future<void> deleteQuietly(File file) async {
    deleted.add(file);
    if (file.existsSync()) file.deleteSync();
  }
}

class _Receipts implements TripReceiptApi {
  _Receipts({this.error});
  final ReceiptException? error;
  @override
  Future<ReceiptFile> fetch(int tripId) async {
    if (error != null) throw error!;
    return ReceiptFile(
      bytes: Uint8List.fromList(utf8.encode('%PDF-1.4 test')),
      fileName: 'RCP-1.pdf',
    );
  }
}

class _Repo implements TripHistoryRepository {
  _Repo(this.status);
  final TripStatus status;
  @override
  Future<List<TripModel>> getDriverHistory({
    String? status,
    DateTimeRange? dateRange,
    int page = 1,
    int pageSize = 10,
  }) async => [];
  @override
  Future<TripModel> getTripDetails(int tripId) async => TripModel(
    id: tripId,
    status: status,
    riderName: 'Rider',
    finalFare: '480',
    pickupAddress: 'A',
    destinationAddress: 'B',
  );
}

void main() {
  group('TripReceiptApi', () {
    test('returns the bytes and the file name from the header', () async {
      final a = _Adapter(
        (o) => ResponseBody.fromBytes(
          utf8.encode('%PDF-1.4 x'),
          200,
          headers: {
            Headers.contentTypeHeader: ['application/pdf'],
            'content-disposition': ['inline; filename="RCP-2026-0007.pdf"'],
          },
        ),
      );
      final r = await _api(a).fetch(7);
      expect(utf8.decode(r.bytes), '%PDF-1.4 x');
      expect(r.fileName, 'RCP-2026-0007.pdf');
      expect(a.requests.single.path, '/ride/trip/7/receipt/file/');
    });

    test('409 RECEIPT_HELD carries the server message', () async {
      final a = _Adapter(
        (o) => _error(409, {
          'success': false,
          'error': {'code': 'RECEIPT_HELD', 'message': 'Receipt on hold.'},
        }),
      );
      await expectLater(
        _api(a).fetch(1),
        throwsA(
          isA<ReceiptException>()
              .having((e) => e.code, 'code', 'RECEIPT_HELD')
              .having((e) => e.message, 'message', 'Receipt on hold.')
              .having((e) => e.statusCode, 'status', 409),
        ),
      );
    });

    test('404 PDF_UNAVAILABLE and NOT_FOUND', () async {
      for (final code in ['PDF_UNAVAILABLE', 'NOT_FOUND']) {
        final a = _Adapter((o) => _error(404, {'code': code}));
        await expectLater(
          _api(a).fetch(1),
          throwsA(
            isA<ReceiptException>()
                .having((e) => e.code, 'code', code)
                .having((e) => e.message, 'message', isNull),
          ),
        );
      }
    });
  });

  group('ReceiptViewerScreen', () {
    Future<_FakeActions> pump(WidgetTester t, TripReceiptApi api) async {
      final actions = _FakeActions();
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            tripReceiptApiProvider.overrideWithValue(api),
            receiptActionsProvider.overrideWithValue(actions),
            receiptPdfBuilderProvider.overrideWithValue(
              (f) => const Text('PDF-HERE'),
            ),
          ],
          child: const MaterialApp(home: ReceiptViewerScreen(tripId: 1)),
        ),
      );
      await t.pumpAndSettle();
      return actions;
    }

    testWidgets('shows the PDF; Share and Download work; cache is deleted', (
      t,
    ) async {
      final actions = await pump(t, _Receipts());
      expect(find.text('PDF-HERE'), findsOneWidget);

      await t.tap(find.byKey(const Key('receipt_share')));
      await t.pump();
      expect(actions.shared, ['RCP-1.pdf']);

      await t.tap(find.byKey(const Key('receipt_download')));
      await t.pumpAndSettle();
      expect(actions.saved, ['RCP-1.pdf']);

      await t.pumpWidget(const SizedBox());
      expect(actions.deleted, hasLength(1));
      expect(actions.stashed!.existsSync(), isFalse);
    });

    testWidgets('a held receipt shows the server message, no actions', (
      t,
    ) async {
      await pump(
        t,
        _Receipts(
          error: const ReceiptException(
            code: 'RECEIPT_HELD',
            message: 'Receipt on hold.',
            statusCode: 409,
          ),
        ),
      );
      expect(find.text('Receipt on hold.'), findsOneWidget);
      expect(find.text('PDF-HERE'), findsNothing);
      final share = t.widget<IconButton>(
        find.byKey(const Key('receipt_share')),
      );
      expect(share.onPressed, isNull);
    });

    testWidgets('an error without a message shows the generic text', (t) async {
      await pump(t, _Receipts(error: const ReceiptException(code: 'X')));
      expect(find.byKey(const Key('receipt_error')), findsOneWidget);
      expect(find.textContaining('Could not open the receipt'), findsOneWidget);
    });
  });

  group('Receipt action on trip details', () {
    Future<void> pump(WidgetTester t, TripStatus status) async {
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            tripHistoryRepositoryProvider.overrideWithValue(_Repo(status)),
          ],
          child: const MaterialApp(home: TripDetailsScreen(tripId: 5)),
        ),
      );
      await t.pump();
      await t.pump(const Duration(milliseconds: 200));
      await t.drag(find.byType(ListView).first, const Offset(0, -1500));
      await t.pump();
    }

    testWidgets('shown for a completed trip', (t) async {
      await pump(t, TripStatus.completed);
      expect(find.byKey(const Key('trip_receipt_action')), findsOneWidget);
    });

    testWidgets('not shown for a cancelled trip', (t) async {
      await pump(t, TripStatus.cancelled);
      expect(find.byKey(const Key('trip_receipt_action')), findsNothing);
    });
  });
}
