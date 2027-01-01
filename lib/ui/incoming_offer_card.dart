/// The ride offer (signed-in designs, 2026-11-08): the map with the pickup and
/// drop, and a white sheet with the class and distance to pickup, a countdown
/// ring, the pickup and drop, Trip fare / Commission / You earn (each only
/// when the API sent it), Decline and Accept.
library;

import 'driver_trip_views.dart' show RidingLine;
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../core/notifications/offer_alert.dart';
import '../core/maps/sg_map.dart';
import '../domain/models/trip_model.dart';
import '../features/requirements/display_names.dart' show vehicleClassLabel;
import 'driver_home_view.dart';
import 'sg_format.dart';
import 'sg_l10n.dart';
import 'sg_layout.dart';
import 'sg_text.dart';
import 'sg_tokens.dart';

/// An address split for a glance: the part before the first comma (the area)
/// and the rest, or null when there is no rest. No geocoding.
(String, String?) splitArea(String address) {
  final t = address.trim();
  final at = t.indexOf(',');
  if (at <= 0) return (t, null);
  final head = t.substring(0, at).trim();
  final rest = t.substring(at + 1).trim();
  return (head, rest.isEmpty ? null : rest);
}

/// "20" for "20.00", "12.5" for "12.50". A rate given as a fraction (0.2) is
/// shown as a percentage (20). Null when it does not parse.
String? percentText(Object? raw) {
  final v = raw is num ? raw.toDouble() : double.tryParse('${raw ?? ''}');
  if (v == null || v < 0) return null;
  final pct = v > 0 && v < 1 ? v * 100 : v;
  final fixed = pct.toStringAsFixed(2);
  return fixed.replaceFirst(RegExp(r'\.?0+$'), '');
}

/// What the card shows, read from a `ride_request` frame.
///
/// Fields the frame does not carry are null and their element is left out;
/// the card never invents a figure. The driver's earning is the frame's own
/// `earning` (the backend's figure), never worked out on the phone.
class OfferData {
  const OfferData({
    this.fare,
    this.earning,
    this.commissionPercent,
    this.commissionAmount,
    this.feePlanType,
    this.platformFeeToday,
    this.platformFeeCap,
    this.riderRating,
    this.passengerName,
    this.classCode,
    this.className,
    this.cash,
    this.pickupKm,
    this.pickupMin,
    this.tripKm,
    this.tripMin,
    this.pickupAddress,
    this.destinationAddress,
    this.pickup,
    this.destination,
    this.expiresAt,
    this.currency,
    this.extras = const [],
    this.paidBack,
  });

  /// Step 3 (29 Nov): the trip's tolls and fees (`trip_extras`), each with the
  /// server's words on who pays it, and `paid_back`: what the driver gets back.
  final List<OfferExtra> extras;
  final String? paidBack;

  /// Whole currency: "₹248".
  final String? fare;

  /// The backend's `earning`, whole currency. Null when the frame has none.
  final String? earning;

  /// "20" from `commission_rate`.
  final String? commissionPercent;

  /// Whole currency from `commission_amount`.
  final String? commissionAmount;

  /// Driver fee plans (9 Nov): `fee_plan_type`, and for a non-commission plan
  /// this driver's platform fee today so far and the daily cap (whole money).
  final String? feePlanType;
  final String? platformFeeToday;
  final String? platformFeeCap;

  bool get onDailyFee =>
      feePlanType != null &&
      feePlanType!.isNotEmpty &&
      feePlanType != 'percent_commission';
  final double? riderRating;

  /// Who to pick up, when the rider booked for someone else.
  final String? passengerName;
  final String? classCode;
  final String? className;

  /// True for cash, false for paid in the app, null when unknown.
  final bool? cash;
  final double? pickupKm;
  final double? pickupMin;
  final double? tripKm;
  final double? tripMin;
  final String? pickupAddress;
  final String? destinationAddress;
  final LatLng? pickup;
  final LatLng? destination;
  final DateTime? expiresAt;

  /// The trip's currency from the frame ("USD"): money and distance follow it.
  final String? currency;

  /// The "Fare ₹X − Y% commission ₹Z" line is shown only when every part of
  /// it came from the frame.
  bool get hasFareLine =>
      earning != null &&
      fare != null &&
      commissionPercent != null &&
      commissionAmount != null;

  factory OfferData.fromPayload(Map<String, dynamic> p) {
    TripModel? trip;
    try {
      trip = TripModel.fromJson({...p, 'trip_id': p['trip_id'] ?? 0});
    } catch (_) {}

    num? number(List<String> keys) {
      for (final k in keys) {
        final v = p[k];
        if (v is num) return v;
        final parsed = num.tryParse('${v ?? ''}');
        if (parsed != null) return parsed;
      }
      return null;
    }

    String? text(List<String> keys) {
      for (final k in keys) {
        final v = p[k]?.toString().trim();
        if (v != null && v.isNotEmpty) return v;
      }
      return null;
    }

    final pay = (trip?.paymentMethod ?? text(['payment_mode']))
        ?.trim()
        .toLowerCase();
    final klass = trip?.vehicleType ?? text(['ride_class', 'vehicle_class']);
    final rating = number(['rider_rating'])?.toDouble();
    final cur = trip?.currency ?? text(['currency']);
    LatLng? point(double? lat, double? lng) =>
        lat == null || lng == null ? null : LatLng(lat, lng);

    return OfferData(
      fare: _cents(
        trip?.estimatedFare ?? text(['estimated_fare', 'fare']),
        currency: cur,
      ),
      earning: _cents(text(['earning']), currency: cur),
      commissionPercent: percentText(p['commission_rate']),
      commissionAmount: _cents(text(['commission_amount']), currency: cur),
      feePlanType: text(['fee_plan_type']),
      platformFeeToday: _cents(text(['platform_fee_today']), currency: cur),
      platformFeeCap: _cents(text(['platform_fee_cap']), currency: cur),
      riderRating: rating != null && rating > 0 ? rating : null,
      passengerName: trip?.passengerName,
      classCode: klass,
      className: vehicleClassLabel(klass),
      cash: pay == null || pay.isEmpty ? null : pay == 'cash',
      pickupKm: number([
        'pickup_distance_km',
        'distance_to_pickup_km',
      ])?.toDouble(),
      pickupMin: number([
        'pickup_eta_min',
        'eta_to_pickup_min',
        'pickup_eta_minutes',
      ])?.toDouble(),
      tripKm: trip?.distanceKm,
      tripMin: trip?.durationMin,
      pickupAddress: trip?.pickupAddress ?? text(['pickup_address']),
      destinationAddress:
          trip?.destinationAddress ?? text(['destination_address']),
      pickup: point(trip?.pickupLat, trip?.pickupLng),
      destination: point(trip?.destinationLat, trip?.destinationLng),
      expiresAt: DateTime.tryParse(text(['expires_at']) ?? '')?.toLocal(),
      currency: cur,
      extras: [
        for (final x
            in (p['trip_extras'] is List ? p['trip_extras'] as List : const []))
          if (x is Map)
            OfferExtra(
              label: '${x['label'] ?? ''}',
              amount: _cents('${x['amount'] ?? ''}', currency: cur) ?? '',
              youPay: x['you_pay'] == true,
              words: '${x['words'] ?? ''}',
            ),
      ],
      paidBack: _cents(text(['paid_back']), currency: cur),
    );
  }
}

/// One toll or fee on an offer: the server's label, amount and words.
class OfferExtra {
  const OfferExtra({
    required this.label,
    required this.amount,
    required this.youPay,
    required this.words,
  });
  final String label;
  final String amount;

  /// True when the driver pays it at a plaza or gate (and gets it back).
  final bool youPay;
  final String words;
}

/// Offer money with its cents ("$18.80"), like the trip cards; India stays in
/// whole rupees. Falls back to the whole-unit text when the amount carries a
/// symbol or other text that is not a plain number.
String? _cents(String? raw, {String? currency}) =>
    sgMoney2(raw, currency: currency) ?? wholeMoney(raw, currency: currency);

class IncomingOfferCard extends StatefulWidget {
  const IncomingOfferCard({
    super.key,
    required this.payload,
    required this.onAccept,
    required this.onDecline,
    required this.onExpired,
    this.timeoutSeconds = 20,
    this.mapProvider,
    this.alert = true,
    this.commissionRate,
    this.topAction,
  });

  /// The commission rate as the earnings API reports it ("15%"), shown when
  /// the frame carries no commission amount of its own.
  final String? commissionRate;

  /// Top right over the map: the SOS button.
  final Widget? topAction;

  final Map<String, dynamic> payload;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  /// Called a moment after the countdown ends, once "Offer expired" has shown.
  final VoidCallback onExpired;

  /// The UI countdown when the frame carries no `expires_at`.
  final int timeoutSeconds;

  final MapsProvider? mapProvider;

  /// Sound and vibration on arrival; off in tests.
  final bool alert;

  @override
  State<IncomingOfferCard> createState() => _IncomingOfferCardState();
}

class _IncomingOfferCardState extends State<IncomingOfferCard>
    with WidgetsBindingObserver {
  late final OfferData _offer = OfferData.fromPayload(widget.payload);
  late final int _total;
  late int _remaining;
  Timer? _timer;
  bool _expired = false;
  bool _ringing = false;

  /// One ring source per offer. With the app in front this card rings; with
  /// the app away (screen off, another app on top) the push's own call-style
  /// notification rings, and this card takes over when the app comes forward
  /// (the dashboard silences the notification then).
  bool get _inFront {
    final state = WidgetsBinding.instance.lifecycleState;
    return state == null || state == AppLifecycleState.resumed;
  }

  void _startRinging() {
    if (!widget.alert || _ringing || _expired) return;
    _ringing = true;
    // Sound and vibration as the phone's ringer and silent mode allow.
    unawaited(const OfferAlert().play());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _startRinging();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final until = _offer.expiresAt?.difference(DateTime.now()).inSeconds;
    _total = math.max(1, until ?? widget.timeoutSeconds);
    _remaining = _total;
    if (_inFront) _startRinging();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      if (_remaining <= 1) {
        t.cancel();
        setState(() {
          _remaining = 0;
          _expired = true;
        });
        // The time is up: stop ringing now, not when the card closes.
        _stopRinging();
        _timer = Timer(const Duration(milliseconds: 1500), () {
          if (mounted) widget.onExpired();
        });
      } else {
        setState(() => _remaining--);
      }
    });
  }

  /// Silences the call-style ring the moment the driver answers.
  void _stopRinging() {
    _ringing = false;
    if (widget.alert) unawaited(const OfferAlert().stop());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    // Accepted, declined, expired or dismissed: the ringing ends with the card.
    if (widget.alert) unawaited(const OfferAlert().stop());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = sgL10n(context);
    // The modal sheet this sits in drops the top inset from MediaQuery, so
    // read the window's own: the top row must clear the status bar.
    final media = MediaQuery.paddingOf(context);
    final view = MediaQueryData.fromView(View.of(context)).padding;
    final top = media.top > view.top ? media.top : view.top;
    final bottom = media.bottom > view.bottom ? media.bottom : view.bottom;
    final tablet = SgText.sizeClass == SgSizeClass.tablet;
    final sheet = Container(
      key: const Key('offer_sheet'),
      decoration: BoxDecoration(
        color: SgColors.bg100,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: SgColors.shadow,
            blurRadius: 30,
            offset: const Offset(0, -10),
          ),
        ],
      ),
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + bottom),
      child: _expired
          ? ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: SgLayout.current.card * 2.25,
              ),
              child: Center(
                child: Text(
                  l.offerExpired,
                  textAlign: TextAlign.center,
                  style: SgText.title.copyWith(color: SgColors.inkMuted),
                ),
              ),
            )
          : _body(l, _offer),
    );
    final content = Stack(
      children: [
        Positioned.fill(
          child: _MiniMap(offer: _offer, provider: widget.mapProvider),
        ),
        Positioned(
          top: top + SgSpace.s4,
          left: SgSpace.s4,
          right: SgSpace.s4,
          child: Row(
            children: [
              Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: SgStatus.okBg,
                  borderRadius: BorderRadius.circular(SgRadius.pill),
                  boxShadow: [
                    BoxShadow(
                      color: SgColors.shadow,
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: SgStatus.okInk,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      l.statusOnline,
                      style: SgText.small.copyWith(
                        fontWeight: FontWeight.w600,
                        color: SgStatus.okInk,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              ?widget.topAction,
            ],
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Align(
            alignment: Alignment.bottomCenter,
            // A 560dp sheet over the full-bleed map on a tablet.
            child: ConstrainedBox(
              key: tablet ? const Key('offer_tablet_card') : null,
              constraints: BoxConstraints(
                maxWidth: SgLayout.current.maxContentWidth,
              ),
              child: SingleChildScrollView(
                key: const Key('offer_scroll'),
                child: sheet,
              ),
            ),
          ),
        ),
      ],
    );
    return Material(
      color: SgColors.bg000,
      child: tablet
          ? content
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: content,
              ),
            ),
    );
  }

  Widget _body(AppLocalizations l, OfferData o) {
    final pickupDistance = o.pickupKm == null
        ? null
        : sgDistance(o.pickupKm!, currency: o.currency);
    final headline = [
      ?_className(o),
      if (pickupDistance != null)
        o.pickupMin == null
            ? l.offerToPickupDistance(pickupDistance)
            : l.offerToPickupDistanceMinutes(
                pickupDistance,
                o.pickupMin!.round().clamp(1, 999),
              ),
    ].join(' · ');
    String place(String label, String? address, String? fallback) {
      final area = address == null ? null : splitArea(address).$1;
      final detail = area ?? fallback;
      return detail == null ? label : '$label · $detail';
    }

    final tripDistance = o.tripKm == null
        ? null
        : l.offerTripDistance(sgDistance(o.tripKm!, currency: o.currency));
    // Commission: the frame's own amount, else the rate the earnings API
    // reports (the fee rule: shown as the API sent it, never computed here).
    final commission = o.onDailyFee
        ? null
        : (o.commissionAmount != null
              ? '\u2212${o.commissionAmount}'
              : widget.commissionRate);
    // Under a daily fee plan the trip's earning is the whole fare; the card says
    // what today's platform fee stands at instead of a commission.
    final feeLine = !o.onDailyFee
        ? null
        : (o.platformFeeCap != null
              ? l.offerPlatformFeeToday(
                  o.platformFeeToday ?? '0',
                  o.platformFeeCap!,
                )
              : l.offerPlatformFeeTodayNoCap(o.platformFeeToday ?? '0'));
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.offerNewRequest.toUpperCase(),
                    style: SgText.eyebrow.copyWith(color: SgColors.inkMuted),
                  ),
                  const SizedBox(height: 2),
                  if (headline.isNotEmpty)
                    Text(
                      headline,
                      key: const Key('offer_headline'),
                      style: SgText.title,
                    ),
                ],
              ),
            ),
            _CountdownRing(remaining: _remaining, total: _total),
          ],
        ),
        RidingLine(o.passengerName),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: SgColors.bg000,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _PlaceLine(
                drop: false,
                text: place(l.offerPickup, o.pickupAddress, null),
              ),
              const SizedBox(height: SgSpace.s2),
              _PlaceLine(
                drop: true,
                text: place(l.offerDrop, o.destinationAddress, tripDistance),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (o.fare != null)
          _FareRow(
            key: const Key('offer_fare_row'),
            label: l.offerTripFare,
            value: o.fare!,
            valueKey: o.earning == null ? const Key('offer_amount') : null,
          ),
        // 19 Nov (owner): "commission" only where a plan takes one. A zero commission under a fee
        // plan says nothing here (the plan's fee line below does); with no plan, "No platform fee".
        if (commission != null &&
            isZeroAmount(commission) &&
            feeLine == null) ...[
          const SizedBox(height: 6),
          Text(
            l.offerNoCommission,
            key: const Key('offer_no_commission'),
            style: SgText.small.copyWith(color: SgColors.inkMuted),
          ),
        ] else if (commission != null && !isZeroAmount(commission)) ...[
          const SizedBox(height: 6),
          _FareRow(
            key: const Key('offer_commission_row'),
            label: l.homeCommission,
            value: commission,
            valueColor: SgColors.danger,
          ),
        ],
        if (feeLine != null) ...[
          const SizedBox(height: 6),
          Text(
            feeLine,
            key: const Key('offer_platform_fee_today'),
            style: SgText.small.copyWith(color: SgColors.inkMuted),
          ),
        ],
        // Step 3 (29 Nov): each toll and fee, and that it is paid back. The fare
        // above includes them; the earning below does not.
        for (var i = 0; i < o.extras.length; i++) ...[
          const SizedBox(height: 6),
          _ExtraRow(key: Key('offer_extra_$i'), extra: o.extras[i]),
        ],
        if (o.earning != null) ...[
          const SizedBox(height: 6),
          Container(
            key: const Key('offer_earn_row'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: SgStatus.okBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l.offerYouEarn,
                    style: SgText.body.copyWith(
                      fontWeight: FontWeight.w600,
                      color: SgStatus.okInk,
                    ),
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      o.earning!,
                      key: const Key('offer_amount'),
                      style: SgText.title.copyWith(color: SgStatus.okInk),
                    ),
                    if (o.paidBack != null)
                      Text(
                        l.offerPaidBack(o.paidBack!),
                        key: const Key('offer_paid_back'),
                        style: SgText.small.copyWith(color: SgStatus.okInk),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: Semantics(
                button: true,
                label: l.offerDecline,
                excludeSemantics: true,
                child: Material(
                  color: SgColors.bg100,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    key: const Key('offer_decline'),
                    onTap: () {
                      _stopRinging();
                      widget.onDecline();
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      height: 64,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: SgColors.line),
                      ),
                      child: Text(
                        l.offerDecline,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: SgText.button.copyWith(color: SgColors.ink),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: Semantics(
                button: true,
                label: l.offerAccept,
                excludeSemantics: true,
                child: Material(
                  color: SgColors.gold500,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    key: const Key('offer_accept'),
                    onTap: () {
                      _stopRinging();
                      widget.onAccept();
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: SgLayout.current.primaryAction,
                      ),
                      child: Center(
                        child: Text(
                          l.offerAccept,
                          style: SgText.title.copyWith(color: SgColors.onGold),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// The pickup and drop on the map behind the sheet; plain ground when there
/// is no pickup point.
class _MiniMap extends StatelessWidget {
  const _MiniMap({required this.offer, this.provider});

  final OfferData offer;
  final MapsProvider? provider;

  @override
  Widget build(BuildContext context) {
    final pickup = offer.pickup;
    if (pickup == null) return ColoredBox(color: SgColors.bg200);
    final drop = offer.destination;
    return SgMap(
      provider: provider,
      initialCenter: pickup,
      initialZoom: 13,
      interactive: false,
      markers: [
        SgMarker(
          id: 'pickup',
          point: pickup,
          icon: SgJourneyMarker.pickup(SgColors.pickup, size: 20),
          anchor: const Offset(0.5, 0.5),
          label: sgL10n(context).offerPickup,
        ),
        if (drop != null)
          SgMarker(
            id: 'drop',
            point: drop,
            icon: sgDropMarker(size: 20),
            anchor: const Offset(0.5, 0.5),
            label: sgL10n(context).offerDrop,
          ),
      ],
      // Keep the pins clear of the sheet that covers the lower half.
      padding: const EdgeInsets.fromLTRB(32, 96, 32, 420),
    );
  }
}

/// 56px ring: amber for the time left, the seconds inside.
class _CountdownRing extends StatelessWidget {
  const _CountdownRing({required this.remaining, required this.total});

  final int remaining;
  final int total;

  @override
  Widget build(BuildContext context) {
    final l = sgL10n(context);
    return Semantics(
      liveRegion: true,
      label: l.offerSecondsLeft(remaining),
      excludeSemantics: true,
      child: SizedBox(
        key: const Key('offer_countdown_ring'),
        width: 56,
        height: 56,
        child: Stack(
          fit: StackFit.expand,
          children: [
            CircularProgressIndicator(
              value: (remaining / total).clamp(0.0, 1.0),
              strokeWidth: 5,
              backgroundColor: SgColors.bg200,
              color: remaining <= 5 ? SgColors.danger : SgColors.gold500,
            ),
            Center(
              child: Text(
                '${remaining}s',
                key: const Key('offer_seconds'),
                style: SgText.body.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlaceLine extends StatelessWidget {
  const _PlaceLine({required this.drop, required this.text});

  final bool drop;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: drop ? 10 : 10,
        height: 10,
        decoration: BoxDecoration(
          color: drop ? SgColors.ink : SgColors.pickup,
          shape: drop ? BoxShape.rectangle : BoxShape.circle,
          borderRadius: drop ? BorderRadius.circular(2) : null,
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: SgText.body,
        ),
      ),
    ],
  );
}

class _ExtraRow extends StatelessWidget {
  const _ExtraRow({super.key, required this.extra});
  final OfferExtra extra;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: SgStatus.rowFill,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                extra.label,
                style: SgText.small.copyWith(color: SgColors.ink),
              ),
            ),
            Text(
              extra.amount,
              style: SgText.small.copyWith(
                fontWeight: FontWeight.w600,
                color: SgColors.ink,
              ),
            ),
          ],
        ),
        if (extra.words.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              extra.words,
              style: SgText.small.copyWith(
                color: extra.youPay ? SgStatus.okInk : SgColors.inkMuted,
              ),
            ),
          ),
      ],
    ),
  );
}

class _FareRow extends StatelessWidget {
  const _FareRow({
    super.key,
    required this.label,
    required this.value,
    this.valueKey,
    this.valueColor,
  });

  final String label;
  final String value;
  final Key? valueKey;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: SgStatus.rowFill,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      children: [
        Expanded(
          child: Text(label, style: SgText.small.copyWith(color: SgColors.ink)),
        ),
        Text(
          value,
          key: valueKey,
          style: SgText.small.copyWith(
            fontWeight: FontWeight.w600,
            color: valueColor ?? SgColors.ink,
          ),
        ),
      ],
    ),
  );
}

/// True when a formatted amount or rate ("₹0", "$0.00", "0%") is zero in any
/// currency: it has digits and none of them is non-zero.
bool isZeroAmount(String text) =>
    RegExp(r'\d').hasMatch(text) && !RegExp(r'[1-9]').hasMatch(text);

/// The ride class in the driver's language, named as the rider app names it.
String? _className(OfferData o) =>
    vehicleClassLabel(o.classCode ?? o.className);
