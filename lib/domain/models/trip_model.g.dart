// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'trip_model.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_TripModel _$TripModelFromJson(Map<String, dynamic> json) => _TripModel(
  id: (_readId(json, 'id') as num).toInt(),
  status:
      $enumDecodeNullable(_$TripStatusEnumMap, _readStatus(json, 'status')) ??
      TripStatus.requested,
  riderId: (_readRiderId(json, 'rider_id') as num?)?.toInt(),
  riderName: _readRiderName(json, 'riderName') as String?,
  passengerName: _readPassengerName(json, 'passengerName') as String?,
  driverId: (_readDriverId(json, 'driver_id') as num?)?.toInt(),
  driverName: json['driver_name'] as String?,
  pickupLat: (_readPickupLat(json, 'pickup_lat') as num?)?.toDouble(),
  pickupLng: (_readPickupLng(json, 'pickupLng') as num?)?.toDouble(),
  destinationLat: (_readDestinationLat(json, 'destination_lat') as num?)
      ?.toDouble(),
  destinationLng: (_readDestinationLng(json, 'destinationLng') as num?)
      ?.toDouble(),
  pickupAddress: json['pickup_address'] as String?,
  destinationAddress: json['destination_address'] as String?,
  estimatedFare: _readEstimatedFare(json, 'estimatedFare') as String?,
  driverEarning: _readDriverEarning(json, 'driverEarning') as String?,
  finalFare: _readFinalFare(json, 'finalFare') as String?,
  paymentMethod: json['payment_method'] as String?,
  paymentStatus: json['payment_status'] as String?,
  paidWith: json['paid_with'] as String?,
  plannedRoutePolyline: json['planned_route_polyline'] as String?,
  vehicleType: json['vehicle_type'] as String?,
  otp: json['otp'] as String?,
  distanceKm: (_readDistanceKm(json, 'distanceKm') as num?)?.toDouble(),
  durationMin: (_readDurationMin(json, 'durationMin') as num?)?.toDouble(),
  createdAt: _readCreatedAt(json, 'createdAt') as String?,
  riderRating: (_readRiderRating(json, 'riderRating') as num?)?.toDouble(),
  riderPhoto: json['rider_photo'] as String?,
  driverRating: (_readDriverRating(json, 'driverRating') as num?)?.toDouble(),
  fareBreakdown:
      _readFareBreakdown(json, 'fare_breakdown') as Map<String, dynamic>?,
  cancellationReason:
      _readCancellationReason(json, 'cancellationReason') as String?,
  cancelledAt: json['cancelled_at'] as String?,
  cancelledBy: json['cancelled_by'] as String?,
  serverActive: json['is_active'] as bool?,
  recovery: json['recovery'] as String?,
  surgeMultiplier: _readSurgeMultiplier(json, 'surgeMultiplier') as String?,
  promoDiscount: _readPromoDiscount(json, 'promo_discount') as String?,
  riderPayable: _readRiderPayable(json, 'rider_payable') as String?,
  waitingAmount: _readWaitingAmount(json, 'waitingAmount') as String?,
  waitingMinutes: (_readWaitingMinutes(json, 'waitingMinutes') as num?)
      ?.toInt(),
  currency: json['currency'] as String?,
  timezone: json['timezone'] as String?,
);

Map<String, dynamic> _$TripModelToJson(_TripModel instance) =>
    <String, dynamic>{
      'id': instance.id,
      'status': _$TripStatusEnumMap[instance.status]!,
      'rider_id': instance.riderId,
      'riderName': instance.riderName,
      'passengerName': instance.passengerName,
      'driver_id': instance.driverId,
      'driver_name': instance.driverName,
      'pickup_lat': instance.pickupLat,
      'pickupLng': instance.pickupLng,
      'destination_lat': instance.destinationLat,
      'destinationLng': instance.destinationLng,
      'pickup_address': instance.pickupAddress,
      'destination_address': instance.destinationAddress,
      'estimatedFare': instance.estimatedFare,
      'driverEarning': instance.driverEarning,
      'finalFare': instance.finalFare,
      'payment_method': instance.paymentMethod,
      'payment_status': instance.paymentStatus,
      'paid_with': instance.paidWith,
      'planned_route_polyline': instance.plannedRoutePolyline,
      'vehicle_type': instance.vehicleType,
      'otp': instance.otp,
      'distanceKm': instance.distanceKm,
      'durationMin': instance.durationMin,
      'createdAt': instance.createdAt,
      'riderRating': instance.riderRating,
      'rider_photo': instance.riderPhoto,
      'driverRating': instance.driverRating,
      'fare_breakdown': instance.fareBreakdown,
      'cancellationReason': instance.cancellationReason,
      'cancelled_at': instance.cancelledAt,
      'cancelled_by': instance.cancelledBy,
      'is_active': instance.serverActive,
      'recovery': instance.recovery,
      'surgeMultiplier': instance.surgeMultiplier,
      'promo_discount': instance.promoDiscount,
      'rider_payable': instance.riderPayable,
      'waitingAmount': instance.waitingAmount,
      'waitingMinutes': instance.waitingMinutes,
      'currency': instance.currency,
      'timezone': instance.timezone,
    };

const _$TripStatusEnumMap = {
  TripStatus.requested: 'requested',
  TripStatus.accepted: 'accepted',
  TripStatus.reached: 'reached',
  TripStatus.inProgress: 'in_progress',
  TripStatus.completed: 'completed',
  TripStatus.cancelled: 'cancelled',
};
