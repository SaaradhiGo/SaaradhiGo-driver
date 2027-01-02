import '../../../../core/market/market_format.dart';
import '../../../../core/market/market_config_store.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../domain/models/trip_model.dart';
import '../../../../ui/driver_trip_views.dart';
import '../../../../ui/sg_format.dart';
import '../../../../ui/sg_l10n.dart';
import '../../../earnings/presentation/earnings_display.dart';
import '../../data/rated_trips_store.dart';
import '../providers/support_end_provider.dart';
import '../providers/trip_providers.dart';
import '../widgets/rate_passenger_sheet.dart';
import '../../../../ui/sg_banner.dart';

/// The summary's payment line and whether the rider has yet to pay, or null.
///
/// An online fare reads paid only once the server says so (`payment_status`
/// completed), then by what it was paid with (`paid_with`). An India card trip
/// is paid by checkout after the ride: it read "Paid by Card" before (17 Dec).
(String, bool)? summaryPaidLine(
  TripModel trip,
  AppLocalizations l, {
  required bool needsCash,
}) {
  if (needsCash || trip.paymentStatus == 'waived') return null;
  final method = (trip.paymentMethod ?? '').toLowerCase();
  if (method == 'cash') return (l.summaryCashCollected, false);
  if (trip.paymentStatus != 'completed') {
    return (l.summaryRiderPaysOnline, true);
  }
  final usCard = method == 'card' && trip.currency?.toUpperCase() == 'USD';
  final paidWith = switch ((trip.paidWith ?? '').toLowerCase()) {
    'card' => l.payCard,
    'upi' => l.payUpi,
    _ when method == 'wallet' => l.payWallet,
    // A US card held at booking is the card, whatever the gateway reports.
    _ when usCard => l.payCard,
    _ => null,
  };
  return (
    paidWith == null ? l.summaryPaidOnline : l.summaryPaidBy(paidWith),
    false,
  );
}

/// How often the summary re-reads an unpaid trip, and how many times for an
/// online one. A cash trip is re-read for as long as cash is asked for: the
/// rider may pay online instead.
const kSummaryPaymentPoll = Duration(seconds: 10);
const kSummaryPaymentPolls = 60;

/// State `completed` — post-drop-off confirmation and earnings. For a cash trip
/// the driver must confirm collection (`{"action":"confirm_cash"}`) before
/// returning to the dashboard; the socket is held open for that.
class TripSummaryScreen extends ConsumerStatefulWidget {
  const TripSummaryScreen({super.key, required this.trip});

  final TripModel trip;

  @override
  ConsumerState<TripSummaryScreen> createState() => _TripSummaryScreenState();
}

class _TripSummaryScreenState extends ConsumerState<TripSummaryScreen> {
  bool _rated = false;
  Timer? _paymentPoll;
  AppLifecycleListener? _lifecycle;

  @override
  void initState() {
    super.initState();
    // A trip rated before a restart or cash recovery must not offer Rate again.
    unawaited(_loadRated());
    // Back in front: the rider may have paid while the app was away.
    _lifecycle = AppLifecycleListener(
      onResume: () =>
          ref.read(tripSessionNotifierProvider.notifier).refreshCompletedTrip(),
    );
    var polls = 0;
    _paymentPoll = Timer.periodic(kSummaryPaymentPoll, (t) {
      if (!mounted) return t.cancel();
      final session = ref.read(tripSessionNotifierProvider);
      final current = session.trip ?? trip;
      final cash = (current.paymentMethod ?? '').toLowerCase() == 'cash';
      if (current.paymentStatus == 'completed' ||
          current.paymentStatus == 'waived' ||
          (cash
              ? !session.needsCashCollection
              : ++polls > kSummaryPaymentPolls)) {
        t.cancel();
        return;
      }
      ref.read(tripSessionNotifierProvider.notifier).refreshCompletedTrip();
    });
  }

  @override
  void dispose() {
    _paymentPoll?.cancel();
    _lifecycle?.dispose();
    super.dispose();
  }

  Future<void> _loadRated() async {
    try {
      final rated = await const RatedTripsStore().isRated(trip.id);
      if (mounted && rated) setState(() => _rated = true);
    } on Object {
      // Unreadable storage: Rate stays available, the server still refuses a
      // second rating.
    }
  }

  Future<void> _ratePassenger() async {
    final rated = await showRatePassengerSheet(
      context,
      tripId: trip.id,
      riderName: trip.riderName,
    );
    if (!mounted) return;
    if (rated) {
      // Submitted or already rated on the server: remembered either way.
      unawaited(const RatedTripsStore().markRated(trip.id));
      setState(() => _rated = true);
      showSgBanner(context, sgL10n(context).summaryRatingSaved);
    }
  }

  TripModel get trip => widget.trip;

  /// Full client fare the rider pays in cash (driver collects the gross, not the
  /// net — the platform commission is settled from the driver wallet separately).
  double get _cashAmount {
    // `rider_payable` is what the rider pays when a promo held on the trip (the
    // fare less the discount SaaradhiGo pays); otherwise the fare, as before.
    final raw = MarketConfigStore.instance.current.stripSymbol(
      trip.riderPayable ?? trip.finalFare ?? trip.estimatedFare ?? '',
    );
    return double.tryParse(raw) ?? 0;
  }

  /// What the rider pays above the fare with no promo: a cancellation fee
  /// carried from an earlier trip (round 21). Zero otherwise.
  double get _carriedFee {
    if (isPositiveAmount(trip.promoDiscount) || trip.riderPayable == null) {
      return 0;
    }
    final store = MarketConfigStore.instance.current;
    final pay = double.tryParse(store.stripSymbol(trip.riderPayable!)) ?? 0;
    final fare =
        double.tryParse(
          store.stripSymbol(trip.finalFare ?? trip.estimatedFare ?? ''),
        ) ??
        0;
    final extra = pay - fare;
    return extra > 0.004 ? double.parse(extra.toStringAsFixed(2)) : 0;
  }

  /// Null until the fare is known: an unknown fare is never shown as zero.
  String? get _fare {
    final raw = trip.finalFare ?? trip.estimatedFare;
    return raw == null
        ? null
        : MarketConfigStore.instance.current.withSymbol(raw);
  }

  void _confirmCash() =>
      ref.read(tripSessionNotifierProvider.notifier).confirmCash();

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(tripSessionNotifierProvider);
    final needsCash = session.needsCashCollection;
    final endedBySupport = session.endedBySupport;
    final platformPaid = trip.paymentStatus == 'waived';
    final l = sgL10n(context);
    final fare = _fare;
    final cashKnown = trip.riderPayable != null || fare != null;
    final payment = paymentLabel(trip.paymentMethod, l);
    final paid = summaryPaidLine(trip, l, needsCash: needsCash);

    return TripCompleteView(
      title: endedBySupport ? l.tripSupportEndedTitle : l.summaryTripComplete,
      riderName: trip.riderName,
      passengerName: trip.passengerName,
      // A platform-paid end: the rider's fare is zero and means nothing to
      // the driver, whose earning is in the panel below. Never show ₹0.
      amount: fare == null || (endedBySupport && platformPaid)
          ? null
          : exactMoney(fare, currency: trip.currency),
      amountCaption: fare == null || (endedBySupport && platformPaid)
          ? null
          : (endedBySupport ? l.summaryFareDistance : l.summaryFare),
      cashToCollect: needsCash
          ? (cashKnown
                ? exactMoney('$_cashAmount', currency: trip.currency)
                : '—')
          : null,
      paidLine: paid?.$1,
      paidLinePending: paid?.$2 ?? false,
      facts: [
        if (trip.distanceKm != null)
          (
            l.summaryDistance,
            sgDistance(trip.distanceKm!, currency: trip.currency),
          ),
        if (trip.durationMin != null)
          (l.summaryTime, l.commonMinutes(trip.durationMin!.round())),
        (l.summaryPayment, payment),
      ],
      notes: [
        if (endedBySupport && platformPaid)
          TripNote(
            key: const Key('summary_platform_paid'),
            text: l.tripSupportEndedPlatformPaid,
          ),
        if (isPositiveAmount(trip.promoDiscount))
          TripNote(
            key: const Key('summary_promo_paid'),
            text: l.summaryPromoPaid,
            trailing: exactMoney(trip.promoDiscount, currency: trip.currency),
          ),
        if (endedBySupport) _supportEarnings(),
        // Round 21: a cancellation fee the rider carried from an earlier trip is
        // in what the rider pays (rider_payable above the fare, with no promo):
        // the cash to collect, or the card / online payment.
        if (!endedBySupport && _carriedFee > 0)
          TripNote(
            key: const Key('summary_carried_fee'),
            text: switch ((trip.paymentMethod ?? '').toLowerCase()) {
              'cash' => l.summaryCarriedFee,
              'card' => l.summaryCarriedFeeCard,
              _ =>
                trip.currency == 'USD'
                    ? l.summaryCarriedFeeCard
                    : l.summaryCarriedFeeOnline,
            },
            trailing: exactMoney('$_carriedFee', currency: trip.currency),
          ),
        // Round 21 (owner): the waiting charge on its own line; it is in the
        // fare above and the driver keeps it.
        if (!endedBySupport && isPositiveAmount(trip.waitingAmount))
          TripNote(
            key: const Key('summary_waiting_charge'),
            text: l.summaryWaitingCharge(trip.waitingMinutes ?? 0),
            trailing: exactMoney(trip.waitingAmount, currency: trip.currency),
          ),
        // 1 Dec (apps catch-up): what the driver keeps, beside what was collected;
        // the full lines (fee, tolls paid back) are on the trip's detail.
        if (!endedBySupport &&
            !needsCash &&
            isPositiveAmount(trip.driverEarning))
          TripNote(
            key: const Key('summary_you_earned'),
            text: sgStrings().earnYouEarned,
            trailing: exactMoney(trip.driverEarning, currency: trip.currency),
          ),
      ],
      busy: session.actionInProgress,
      cashError: session.cashError,
      onCashDone: session.cashCanLeave
          ? () {
              ref.read(tripSessionNotifierProvider.notifier).clear();
              context.go('/');
            }
          : null,
      onConfirmCash: _confirmCash,
      // Rating the passenger: the only record that a rider was abusive or
      // kept the driver waiting. An action, not a modal, so a driver with
      // the next ride waiting is not held here.
      onRate: _rated ? null : _ratePassenger,
      onDone: () {
        ref.read(tripSessionNotifierProvider.notifier).clear();
        context.go('/');
      },
    );
  }

  /// What the driver earned on a trip support ended, as the API says it.
  Widget _supportEarnings() {
    final info = ref.watch(supportEndInfoProvider(trip.id));
    final data = info.asData?.value;
    final earning = data?.earning;
    final notice = data?.notice;
    final l = sgL10n(context);
    String body;
    if (earning?.netEarning != null) {
      body = l.summarySupportEarned(
        sgMoney2(earning!.netEarning, currency: trip.currency) ??
            '${marketSymbol()}${earning.netEarning}',
      );
    } else if (notice != null) {
      body = notice;
    } else if (info.isLoading) {
      body = l.summaryWorkingOut;
    } else {
      body = l.summaryEarningsLater;
    }
    return TripNote(key: const Key('summary_support_earnings'), text: body);
  }
}
