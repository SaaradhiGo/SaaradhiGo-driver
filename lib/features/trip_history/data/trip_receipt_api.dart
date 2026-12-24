import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/network/dio_client.dart';

/// A trip receipt PDF as the server sent it.
class ReceiptFile {
  const ReceiptFile({required this.bytes, required this.fileName});

  final Uint8List bytes;
  final String fileName;
}

/// A refused or failed receipt request. [message] is the server's own wording
/// when it sent one (e.g. 409 RECEIPT_HELD), otherwise null.
class ReceiptException implements Exception {
  const ReceiptException({this.code, this.message, this.statusCode});

  final String? code;
  final String? message;
  final int? statusCode;

  @override
  String toString() => 'ReceiptException($statusCode $code)';
}

/// Streams the receipt PDF through our own API, never through a storage link.
class TripReceiptApi {
  TripReceiptApi(this._dio);

  final Dio _dio;

  Future<ReceiptFile> fetch(int tripId) async {
    try {
      final res = await _dio.get<List<int>>(
        ApiEndpoints.tripReceiptFile(tripId),
        options: Options(responseType: ResponseType.bytes),
      );
      final data = res.data;
      if (data == null || data.isEmpty) {
        throw const ReceiptException(code: 'PDF_UNAVAILABLE');
      }
      return ReceiptFile(
        bytes: Uint8List.fromList(data),
        fileName: _fileName(
          res.headers.value('content-disposition'),
          'receipt-$tripId.pdf',
        ),
      );
    } on DioException catch (e) {
      throw _fromError(e);
    }
  }

  static String _fileName(String? disposition, String fallback) {
    final m = RegExp(
      r'filename="?([^";]+)"?',
      caseSensitive: false,
    ).firstMatch(disposition ?? '');
    final raw = m?.group(1)?.trim();
    if (raw == null || raw.isEmpty) return fallback;
    // Keep it a plain file name: no folders, always .pdf.
    final safe = raw.replaceAll(RegExp(r'[\\/:*?<>|]'), '_');
    return safe.toLowerCase().endsWith('.pdf') ? safe : '$safe.pdf';
  }

  static ReceiptException _fromError(DioException e) {
    final status = e.response?.statusCode;
    var body = e.response?.data;
    if (body is List<int>) {
      try {
        body = jsonDecode(utf8.decode(body));
      } catch (_) {
        body = null;
      }
    }
    String? code;
    String? message;
    if (body is Map) {
      final inner = body['error'] is Map ? body['error'] as Map : body;
      code = inner['code']?.toString();
      final m = inner['message'] ?? body['message'];
      message = m is String && m.trim().isNotEmpty ? m : null;
    }
    return ReceiptException(code: code, message: message, statusCode: status);
  }
}

final tripReceiptApiProvider = Provider<TripReceiptApi>(
  (ref) => TripReceiptApi(ref.watch(dioClientProvider).dio),
);
