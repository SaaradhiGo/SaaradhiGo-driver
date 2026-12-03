// Toll claims (trip charges step 3, 29 Nov): a toll the driver paid that was
// not in the trip's locked fare, claimed within 48 hours with the receipt. An
// operator sends it for approval and a second person approves it; it is then
// paid back into the driver's balance (backend `servers/driver/toll_claims.py`).
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dio_client.dart';

/// One claim as the server returns it. Nothing here is worked out on the phone.
class TollClaim {
  const TollClaim({
    required this.id,
    required this.tripId,
    required this.plaza,
    required this.amount,
    required this.status,
    required this.statusWords,
    this.reason = '',
    this.currency = '',
  });

  /// ISO code when the API sends one ("INR"); empty otherwise.
  final String currency;

  factory TollClaim.fromJson(Map<String, dynamic> j) => TollClaim(
    id: (j['id'] as num?)?.toInt() ?? 0,
    tripId: (j['trip_id'] as num?)?.toInt() ?? 0,
    plaza: '${j['plaza'] ?? ''}',
    amount: '${j['amount'] ?? ''}',
    currency: '${j['currency'] ?? ''}',
    status: '${j['status'] ?? ''}',
    statusWords: '${j['status_words'] ?? ''}',
    reason: '${j['decision_reason'] ?? ''}',
  );

  final int id;
  final int tripId;
  final String plaza;
  final String amount;
  final String status;
  final String statusWords;
  final String reason;
}

/// The server's refusal message, or null.
String? claimError(Object e) {
  if (e is DioException) {
    final data = e.response?.data;
    if (data is Map && data['error'] is Map) {
      final m = (data['error'] as Map)['message'];
      if (m is String && m.trim().isNotEmpty) return m;
    }
  }
  return null;
}

class TollClaimsApi {
  TollClaimsApi(this.dio);
  final Dio dio;
  static const _upload = Duration(seconds: 120);

  Future<List<TollClaim>> mine() async {
    final body = (await dio.get('/driver/toll-claims/')).data;
    final data = body is Map ? (body['data'] ?? body) : body;
    final rows = data is Map ? data['results'] : null;
    return [
      for (final r in (rows is List ? rows : const []))
        if (r is Map) TollClaim.fromJson(Map<String, dynamic>.from(r)),
    ];
  }

  Future<TollClaim> file({
    required int tripId,
    required String amount,
    required String plaza,
    required String receiptPath,
    String note = '',
  }) async {
    final r = await dio.post(
      '/driver/toll-claims/',
      data: FormData.fromMap({
        'trip_id': '$tripId',
        'amount': amount,
        'plaza': plaza,
        'note': note,
        'receipt': await MultipartFile.fromFile(receiptPath),
      }),
      options: Options(sendTimeout: _upload, receiveTimeout: _upload),
    );
    final body = r.data;
    final data = body is Map ? (body['data'] ?? body) : body;
    return TollClaim.fromJson(Map<String, dynamic>.from(data as Map));
  }
}

final tollClaimsApiProvider = Provider<TollClaimsApi>(
  (ref) => TollClaimsApi(ref.watch(dioClientProvider).dio),
);
