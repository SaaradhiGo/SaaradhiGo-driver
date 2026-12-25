// One trip's money as the website's driver area shows it (1 Dec, apps
// catch-up): GET /driver/trips/<id>/ — fare, platform fee (and any refund of
// it), tips, what the driver earned, tolls and fees paid back, and the cash a
// cash trip put in the driver's hand. The trip endpoint the screen already
// loads (/ride/trip/<id>/) has none of these, so "Driver Earnings" used to
// repeat the fare.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dio_client.dart';

class DriverTripLines {
  const DriverTripLines({
    required this.currency,
    this.reference,
    this.timezone,
    this.status = '',
    this.completedAt,
    this.fare,
    this.platformFee,
    this.platformFeeRefunded,
    this.tips,
    this.earned,
    this.cashInHand,
    this.tollsPaidBack,
    this.tollsRemitted,
    this.notCollected = false,
  });

  factory DriverTripLines.fromJson(Map<String, dynamic> j) {
    String? s(String k) {
      final v = j[k];
      if (v == null) return null;
      final t = '$v'.trim();
      return t.isEmpty ? null : t;
    }

    return DriverTripLines(
      currency: s('currency') ?? '',
      reference: s('public_ref') ?? s('trip_ref'),
      timezone: s('timezone'),
      status: s('status') ?? '',
      completedAt: s('completed_at'),
      fare: s('fare'),
      platformFee: s('platform_fee'),
      platformFeeRefunded: s('platform_fee_refunded'),
      tips: s('tips'),
      earned: s('earned'),
      cashInHand: s('cash_in_hand'),
      tollsPaidBack: s('tolls_fees_paid_back'),
      tollsRemitted: s('tolls_fees_remitted'),
      notCollected: j['payment'] == 'not_collected',
    );
  }

  final String currency;
  final String? reference;
  final String? timezone;
  final String status;
  final String? completedAt;
  final String? fare;
  final String? platformFee;
  final String? platformFeeRefunded;
  final String? tips;
  final String? earned;
  final String? cashInHand;
  final String? tollsPaidBack;
  final String? tollsRemitted;
  final bool notCollected;
}

final driverTripLinesProvider = FutureProvider.autoDispose
    .family<DriverTripLines, int>((ref, id) async {
      final body =
          (await ref.watch(dioClientProvider).dio.get('/driver/trips/$id/'))
              .data;
      final data = body is Map ? (body['data'] ?? body) : body;
      return DriverTripLines.fromJson(Map<String, dynamic>.from(data as Map));
    });
