// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'trip_model.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$TripModel {

@JsonKey(readValue: _readId) int get id;@JsonKey(defaultValue: TripStatus.requested, readValue: _readStatus) TripStatus get status;@JsonKey(name: 'rider_id', readValue: _readRiderId) int? get riderId;@JsonKey(readValue: _readRiderName) String? get riderName;@JsonKey(readValue: _readPassengerName) String? get passengerName;@JsonKey(name: 'driver_id', readValue: _readDriverId) int? get driverId;@JsonKey(name: 'driver_name') String? get driverName;@JsonKey(name: 'pickup_lat', readValue: _readPickupLat) double? get pickupLat;@JsonKey(readValue: _readPickupLng) double? get pickupLng;@JsonKey(name: 'destination_lat', readValue: _readDestinationLat) double? get destinationLat;@JsonKey(readValue: _readDestinationLng) double? get destinationLng;@JsonKey(name: 'pickup_address') String? get pickupAddress;@JsonKey(name: 'destination_address') String? get destinationAddress;@JsonKey(readValue: _readEstimatedFare) String? get estimatedFare;@JsonKey(readValue: _readDriverEarning) String? get driverEarning;@JsonKey(readValue: _readFinalFare) String? get finalFare;@JsonKey(name: 'payment_method') String? get paymentMethod;@JsonKey(name: 'payment_status') String? get paymentStatus;@JsonKey(name: 'paid_with') String? get paidWith;@JsonKey(name: 'planned_route_polyline') String? get plannedRoutePolyline;@JsonKey(name: 'vehicle_type') String? get vehicleType; String? get otp;@JsonKey(readValue: _readDistanceKm) double? get distanceKm;@JsonKey(readValue: _readDurationMin) double? get durationMin;@JsonKey(readValue: _readCreatedAt) String? get createdAt;@JsonKey(readValue: _readRiderRating) double? get riderRating;@JsonKey(name: 'rider_photo') String? get riderPhoto;@JsonKey(readValue: _readDriverRating) double? get driverRating;@JsonKey(name: 'fare_breakdown', readValue: _readFareBreakdown) Map<String, dynamic>? get fareBreakdown;@JsonKey(readValue: _readCancellationReason) String? get cancellationReason;@JsonKey(name: 'cancelled_at') String? get cancelledAt;@JsonKey(name: 'cancelled_by') String? get cancelledBy;@JsonKey(name: 'is_active') bool? get serverActive; String? get recovery;@JsonKey(readValue: _readSurgeMultiplier) String? get surgeMultiplier;@JsonKey(name: 'promo_discount', readValue: _readPromoDiscount) String? get promoDiscount;@JsonKey(name: 'rider_payable', readValue: _readRiderPayable) String? get riderPayable;@JsonKey(readValue: _readWaitingAmount) String? get waitingAmount;@JsonKey(readValue: _readWaitingMinutes) int? get waitingMinutes; String? get currency; String? get timezone;
/// Create a copy of TripModel
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TripModelCopyWith<TripModel> get copyWith => _$TripModelCopyWithImpl<TripModel>(this as TripModel, _$identity);

  /// Serializes this TripModel to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TripModel&&(identical(other.id, id) || other.id == id)&&(identical(other.status, status) || other.status == status)&&(identical(other.riderId, riderId) || other.riderId == riderId)&&(identical(other.riderName, riderName) || other.riderName == riderName)&&(identical(other.passengerName, passengerName) || other.passengerName == passengerName)&&(identical(other.driverId, driverId) || other.driverId == driverId)&&(identical(other.driverName, driverName) || other.driverName == driverName)&&(identical(other.pickupLat, pickupLat) || other.pickupLat == pickupLat)&&(identical(other.pickupLng, pickupLng) || other.pickupLng == pickupLng)&&(identical(other.destinationLat, destinationLat) || other.destinationLat == destinationLat)&&(identical(other.destinationLng, destinationLng) || other.destinationLng == destinationLng)&&(identical(other.pickupAddress, pickupAddress) || other.pickupAddress == pickupAddress)&&(identical(other.destinationAddress, destinationAddress) || other.destinationAddress == destinationAddress)&&(identical(other.estimatedFare, estimatedFare) || other.estimatedFare == estimatedFare)&&(identical(other.driverEarning, driverEarning) || other.driverEarning == driverEarning)&&(identical(other.finalFare, finalFare) || other.finalFare == finalFare)&&(identical(other.paymentMethod, paymentMethod) || other.paymentMethod == paymentMethod)&&(identical(other.paymentStatus, paymentStatus) || other.paymentStatus == paymentStatus)&&(identical(other.paidWith, paidWith) || other.paidWith == paidWith)&&(identical(other.plannedRoutePolyline, plannedRoutePolyline) || other.plannedRoutePolyline == plannedRoutePolyline)&&(identical(other.vehicleType, vehicleType) || other.vehicleType == vehicleType)&&(identical(other.otp, otp) || other.otp == otp)&&(identical(other.distanceKm, distanceKm) || other.distanceKm == distanceKm)&&(identical(other.durationMin, durationMin) || other.durationMin == durationMin)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt)&&(identical(other.riderRating, riderRating) || other.riderRating == riderRating)&&(identical(other.riderPhoto, riderPhoto) || other.riderPhoto == riderPhoto)&&(identical(other.driverRating, driverRating) || other.driverRating == driverRating)&&const DeepCollectionEquality().equals(other.fareBreakdown, fareBreakdown)&&(identical(other.cancellationReason, cancellationReason) || other.cancellationReason == cancellationReason)&&(identical(other.cancelledAt, cancelledAt) || other.cancelledAt == cancelledAt)&&(identical(other.cancelledBy, cancelledBy) || other.cancelledBy == cancelledBy)&&(identical(other.serverActive, serverActive) || other.serverActive == serverActive)&&(identical(other.recovery, recovery) || other.recovery == recovery)&&(identical(other.surgeMultiplier, surgeMultiplier) || other.surgeMultiplier == surgeMultiplier)&&(identical(other.promoDiscount, promoDiscount) || other.promoDiscount == promoDiscount)&&(identical(other.riderPayable, riderPayable) || other.riderPayable == riderPayable)&&(identical(other.waitingAmount, waitingAmount) || other.waitingAmount == waitingAmount)&&(identical(other.waitingMinutes, waitingMinutes) || other.waitingMinutes == waitingMinutes)&&(identical(other.currency, currency) || other.currency == currency)&&(identical(other.timezone, timezone) || other.timezone == timezone));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hashAll([runtimeType,id,status,riderId,riderName,passengerName,driverId,driverName,pickupLat,pickupLng,destinationLat,destinationLng,pickupAddress,destinationAddress,estimatedFare,driverEarning,finalFare,paymentMethod,paymentStatus,paidWith,plannedRoutePolyline,vehicleType,otp,distanceKm,durationMin,createdAt,riderRating,riderPhoto,driverRating,const DeepCollectionEquality().hash(fareBreakdown),cancellationReason,cancelledAt,cancelledBy,serverActive,recovery,surgeMultiplier,promoDiscount,riderPayable,waitingAmount,waitingMinutes,currency,timezone]);

@override
String toString() {
  return 'TripModel(id: $id, status: $status, riderId: $riderId, riderName: $riderName, passengerName: $passengerName, driverId: $driverId, driverName: $driverName, pickupLat: $pickupLat, pickupLng: $pickupLng, destinationLat: $destinationLat, destinationLng: $destinationLng, pickupAddress: $pickupAddress, destinationAddress: $destinationAddress, estimatedFare: $estimatedFare, driverEarning: $driverEarning, finalFare: $finalFare, paymentMethod: $paymentMethod, paymentStatus: $paymentStatus, paidWith: $paidWith, plannedRoutePolyline: $plannedRoutePolyline, vehicleType: $vehicleType, otp: $otp, distanceKm: $distanceKm, durationMin: $durationMin, createdAt: $createdAt, riderRating: $riderRating, riderPhoto: $riderPhoto, driverRating: $driverRating, fareBreakdown: $fareBreakdown, cancellationReason: $cancellationReason, cancelledAt: $cancelledAt, cancelledBy: $cancelledBy, serverActive: $serverActive, recovery: $recovery, surgeMultiplier: $surgeMultiplier, promoDiscount: $promoDiscount, riderPayable: $riderPayable, waitingAmount: $waitingAmount, waitingMinutes: $waitingMinutes, currency: $currency, timezone: $timezone)';
}


}

/// @nodoc
abstract mixin class $TripModelCopyWith<$Res>  {
  factory $TripModelCopyWith(TripModel value, $Res Function(TripModel) _then) = _$TripModelCopyWithImpl;
@useResult
$Res call({
@JsonKey(readValue: _readId) int id,@JsonKey(defaultValue: TripStatus.requested, readValue: _readStatus) TripStatus status,@JsonKey(name: 'rider_id', readValue: _readRiderId) int? riderId,@JsonKey(readValue: _readRiderName) String? riderName,@JsonKey(readValue: _readPassengerName) String? passengerName,@JsonKey(name: 'driver_id', readValue: _readDriverId) int? driverId,@JsonKey(name: 'driver_name') String? driverName,@JsonKey(name: 'pickup_lat', readValue: _readPickupLat) double? pickupLat,@JsonKey(readValue: _readPickupLng) double? pickupLng,@JsonKey(name: 'destination_lat', readValue: _readDestinationLat) double? destinationLat,@JsonKey(readValue: _readDestinationLng) double? destinationLng,@JsonKey(name: 'pickup_address') String? pickupAddress,@JsonKey(name: 'destination_address') String? destinationAddress,@JsonKey(readValue: _readEstimatedFare) String? estimatedFare,@JsonKey(readValue: _readDriverEarning) String? driverEarning,@JsonKey(readValue: _readFinalFare) String? finalFare,@JsonKey(name: 'payment_method') String? paymentMethod,@JsonKey(name: 'payment_status') String? paymentStatus,@JsonKey(name: 'paid_with') String? paidWith,@JsonKey(name: 'planned_route_polyline') String? plannedRoutePolyline,@JsonKey(name: 'vehicle_type') String? vehicleType, String? otp,@JsonKey(readValue: _readDistanceKm) double? distanceKm,@JsonKey(readValue: _readDurationMin) double? durationMin,@JsonKey(readValue: _readCreatedAt) String? createdAt,@JsonKey(readValue: _readRiderRating) double? riderRating,@JsonKey(name: 'rider_photo') String? riderPhoto,@JsonKey(readValue: _readDriverRating) double? driverRating,@JsonKey(name: 'fare_breakdown', readValue: _readFareBreakdown) Map<String, dynamic>? fareBreakdown,@JsonKey(readValue: _readCancellationReason) String? cancellationReason,@JsonKey(name: 'cancelled_at') String? cancelledAt,@JsonKey(name: 'cancelled_by') String? cancelledBy,@JsonKey(name: 'is_active') bool? serverActive, String? recovery,@JsonKey(readValue: _readSurgeMultiplier) String? surgeMultiplier,@JsonKey(name: 'promo_discount', readValue: _readPromoDiscount) String? promoDiscount,@JsonKey(name: 'rider_payable', readValue: _readRiderPayable) String? riderPayable,@JsonKey(readValue: _readWaitingAmount) String? waitingAmount,@JsonKey(readValue: _readWaitingMinutes) int? waitingMinutes, String? currency, String? timezone
});




}
/// @nodoc
class _$TripModelCopyWithImpl<$Res>
    implements $TripModelCopyWith<$Res> {
  _$TripModelCopyWithImpl(this._self, this._then);

  final TripModel _self;
  final $Res Function(TripModel) _then;

/// Create a copy of TripModel
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? status = null,Object? riderId = freezed,Object? riderName = freezed,Object? passengerName = freezed,Object? driverId = freezed,Object? driverName = freezed,Object? pickupLat = freezed,Object? pickupLng = freezed,Object? destinationLat = freezed,Object? destinationLng = freezed,Object? pickupAddress = freezed,Object? destinationAddress = freezed,Object? estimatedFare = freezed,Object? driverEarning = freezed,Object? finalFare = freezed,Object? paymentMethod = freezed,Object? paymentStatus = freezed,Object? paidWith = freezed,Object? plannedRoutePolyline = freezed,Object? vehicleType = freezed,Object? otp = freezed,Object? distanceKm = freezed,Object? durationMin = freezed,Object? createdAt = freezed,Object? riderRating = freezed,Object? riderPhoto = freezed,Object? driverRating = freezed,Object? fareBreakdown = freezed,Object? cancellationReason = freezed,Object? cancelledAt = freezed,Object? cancelledBy = freezed,Object? serverActive = freezed,Object? recovery = freezed,Object? surgeMultiplier = freezed,Object? promoDiscount = freezed,Object? riderPayable = freezed,Object? waitingAmount = freezed,Object? waitingMinutes = freezed,Object? currency = freezed,Object? timezone = freezed,}) {
  return _then(TripModel(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as int,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as TripStatus,riderId: freezed == riderId ? _self.riderId : riderId // ignore: cast_nullable_to_non_nullable
as int?,riderName: freezed == riderName ? _self.riderName : riderName // ignore: cast_nullable_to_non_nullable
as String?,passengerName: freezed == passengerName ? _self.passengerName : passengerName // ignore: cast_nullable_to_non_nullable
as String?,driverId: freezed == driverId ? _self.driverId : driverId // ignore: cast_nullable_to_non_nullable
as int?,driverName: freezed == driverName ? _self.driverName : driverName // ignore: cast_nullable_to_non_nullable
as String?,pickupLat: freezed == pickupLat ? _self.pickupLat : pickupLat // ignore: cast_nullable_to_non_nullable
as double?,pickupLng: freezed == pickupLng ? _self.pickupLng : pickupLng // ignore: cast_nullable_to_non_nullable
as double?,destinationLat: freezed == destinationLat ? _self.destinationLat : destinationLat // ignore: cast_nullable_to_non_nullable
as double?,destinationLng: freezed == destinationLng ? _self.destinationLng : destinationLng // ignore: cast_nullable_to_non_nullable
as double?,pickupAddress: freezed == pickupAddress ? _self.pickupAddress : pickupAddress // ignore: cast_nullable_to_non_nullable
as String?,destinationAddress: freezed == destinationAddress ? _self.destinationAddress : destinationAddress // ignore: cast_nullable_to_non_nullable
as String?,estimatedFare: freezed == estimatedFare ? _self.estimatedFare : estimatedFare // ignore: cast_nullable_to_non_nullable
as String?,driverEarning: freezed == driverEarning ? _self.driverEarning : driverEarning // ignore: cast_nullable_to_non_nullable
as String?,finalFare: freezed == finalFare ? _self.finalFare : finalFare // ignore: cast_nullable_to_non_nullable
as String?,paymentMethod: freezed == paymentMethod ? _self.paymentMethod : paymentMethod // ignore: cast_nullable_to_non_nullable
as String?,paymentStatus: freezed == paymentStatus ? _self.paymentStatus : paymentStatus // ignore: cast_nullable_to_non_nullable
as String?,paidWith: freezed == paidWith ? _self.paidWith : paidWith // ignore: cast_nullable_to_non_nullable
as String?,plannedRoutePolyline: freezed == plannedRoutePolyline ? _self.plannedRoutePolyline : plannedRoutePolyline // ignore: cast_nullable_to_non_nullable
as String?,vehicleType: freezed == vehicleType ? _self.vehicleType : vehicleType // ignore: cast_nullable_to_non_nullable
as String?,otp: freezed == otp ? _self.otp : otp // ignore: cast_nullable_to_non_nullable
as String?,distanceKm: freezed == distanceKm ? _self.distanceKm : distanceKm // ignore: cast_nullable_to_non_nullable
as double?,durationMin: freezed == durationMin ? _self.durationMin : durationMin // ignore: cast_nullable_to_non_nullable
as double?,createdAt: freezed == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as String?,riderRating: freezed == riderRating ? _self.riderRating : riderRating // ignore: cast_nullable_to_non_nullable
as double?,riderPhoto: freezed == riderPhoto ? _self.riderPhoto : riderPhoto // ignore: cast_nullable_to_non_nullable
as String?,driverRating: freezed == driverRating ? _self.driverRating : driverRating // ignore: cast_nullable_to_non_nullable
as double?,fareBreakdown: freezed == fareBreakdown ? _self.fareBreakdown : fareBreakdown // ignore: cast_nullable_to_non_nullable
as Map<String, dynamic>?,cancellationReason: freezed == cancellationReason ? _self.cancellationReason : cancellationReason // ignore: cast_nullable_to_non_nullable
as String?,cancelledAt: freezed == cancelledAt ? _self.cancelledAt : cancelledAt // ignore: cast_nullable_to_non_nullable
as String?,cancelledBy: freezed == cancelledBy ? _self.cancelledBy : cancelledBy // ignore: cast_nullable_to_non_nullable
as String?,serverActive: freezed == serverActive ? _self.serverActive : serverActive // ignore: cast_nullable_to_non_nullable
as bool?,recovery: freezed == recovery ? _self.recovery : recovery // ignore: cast_nullable_to_non_nullable
as String?,surgeMultiplier: freezed == surgeMultiplier ? _self.surgeMultiplier : surgeMultiplier // ignore: cast_nullable_to_non_nullable
as String?,promoDiscount: freezed == promoDiscount ? _self.promoDiscount : promoDiscount // ignore: cast_nullable_to_non_nullable
as String?,riderPayable: freezed == riderPayable ? _self.riderPayable : riderPayable // ignore: cast_nullable_to_non_nullable
as String?,waitingAmount: freezed == waitingAmount ? _self.waitingAmount : waitingAmount // ignore: cast_nullable_to_non_nullable
as String?,waitingMinutes: freezed == waitingMinutes ? _self.waitingMinutes : waitingMinutes // ignore: cast_nullable_to_non_nullable
as int?,currency: freezed == currency ? _self.currency : currency // ignore: cast_nullable_to_non_nullable
as String?,timezone: freezed == timezone ? _self.timezone : timezone // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [TripModel].
extension TripModelPatterns on TripModel {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _TripModel value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _TripModel() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _TripModel value)  $default,){
final _that = this;
switch (_that) {
case _TripModel():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _TripModel value)?  $default,){
final _that = this;
switch (_that) {
case _TripModel() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@JsonKey(readValue: _readId)  int id, @JsonKey(defaultValue: TripStatus.requested, readValue: _readStatus)  TripStatus status, @JsonKey(name: 'rider_id', readValue: _readRiderId)  int? riderId, @JsonKey(readValue: _readRiderName)  String? riderName, @JsonKey(readValue: _readPassengerName)  String? passengerName, @JsonKey(name: 'driver_id', readValue: _readDriverId)  int? driverId, @JsonKey(name: 'driver_name')  String? driverName, @JsonKey(name: 'pickup_lat', readValue: _readPickupLat)  double? pickupLat, @JsonKey(readValue: _readPickupLng)  double? pickupLng, @JsonKey(name: 'destination_lat', readValue: _readDestinationLat)  double? destinationLat, @JsonKey(readValue: _readDestinationLng)  double? destinationLng, @JsonKey(name: 'pickup_address')  String? pickupAddress, @JsonKey(name: 'destination_address')  String? destinationAddress, @JsonKey(readValue: _readEstimatedFare)  String? estimatedFare, @JsonKey(readValue: _readDriverEarning)  String? driverEarning, @JsonKey(readValue: _readFinalFare)  String? finalFare, @JsonKey(name: 'payment_method')  String? paymentMethod, @JsonKey(name: 'payment_status')  String? paymentStatus, @JsonKey(name: 'paid_with')  String? paidWith, @JsonKey(name: 'planned_route_polyline')  String? plannedRoutePolyline, @JsonKey(name: 'vehicle_type')  String? vehicleType,  String? otp, @JsonKey(readValue: _readDistanceKm)  double? distanceKm, @JsonKey(readValue: _readDurationMin)  double? durationMin, @JsonKey(readValue: _readCreatedAt)  String? createdAt, @JsonKey(readValue: _readRiderRating)  double? riderRating, @JsonKey(name: 'rider_photo')  String? riderPhoto, @JsonKey(readValue: _readDriverRating)  double? driverRating, @JsonKey(name: 'fare_breakdown', readValue: _readFareBreakdown)  Map<String, dynamic>? fareBreakdown, @JsonKey(readValue: _readCancellationReason)  String? cancellationReason, @JsonKey(name: 'cancelled_at')  String? cancelledAt, @JsonKey(name: 'cancelled_by')  String? cancelledBy, @JsonKey(name: 'is_active')  bool? serverActive,  String? recovery, @JsonKey(readValue: _readSurgeMultiplier)  String? surgeMultiplier, @JsonKey(name: 'promo_discount', readValue: _readPromoDiscount)  String? promoDiscount, @JsonKey(name: 'rider_payable', readValue: _readRiderPayable)  String? riderPayable, @JsonKey(readValue: _readWaitingAmount)  String? waitingAmount, @JsonKey(readValue: _readWaitingMinutes)  int? waitingMinutes,  String? currency,  String? timezone)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _TripModel() when $default != null:
return $default(_that.id,_that.status,_that.riderId,_that.riderName,_that.passengerName,_that.driverId,_that.driverName,_that.pickupLat,_that.pickupLng,_that.destinationLat,_that.destinationLng,_that.pickupAddress,_that.destinationAddress,_that.estimatedFare,_that.driverEarning,_that.finalFare,_that.paymentMethod,_that.paymentStatus,_that.paidWith,_that.plannedRoutePolyline,_that.vehicleType,_that.otp,_that.distanceKm,_that.durationMin,_that.createdAt,_that.riderRating,_that.riderPhoto,_that.driverRating,_that.fareBreakdown,_that.cancellationReason,_that.cancelledAt,_that.cancelledBy,_that.serverActive,_that.recovery,_that.surgeMultiplier,_that.promoDiscount,_that.riderPayable,_that.waitingAmount,_that.waitingMinutes,_that.currency,_that.timezone);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@JsonKey(readValue: _readId)  int id, @JsonKey(defaultValue: TripStatus.requested, readValue: _readStatus)  TripStatus status, @JsonKey(name: 'rider_id', readValue: _readRiderId)  int? riderId, @JsonKey(readValue: _readRiderName)  String? riderName, @JsonKey(readValue: _readPassengerName)  String? passengerName, @JsonKey(name: 'driver_id', readValue: _readDriverId)  int? driverId, @JsonKey(name: 'driver_name')  String? driverName, @JsonKey(name: 'pickup_lat', readValue: _readPickupLat)  double? pickupLat, @JsonKey(readValue: _readPickupLng)  double? pickupLng, @JsonKey(name: 'destination_lat', readValue: _readDestinationLat)  double? destinationLat, @JsonKey(readValue: _readDestinationLng)  double? destinationLng, @JsonKey(name: 'pickup_address')  String? pickupAddress, @JsonKey(name: 'destination_address')  String? destinationAddress, @JsonKey(readValue: _readEstimatedFare)  String? estimatedFare, @JsonKey(readValue: _readDriverEarning)  String? driverEarning, @JsonKey(readValue: _readFinalFare)  String? finalFare, @JsonKey(name: 'payment_method')  String? paymentMethod, @JsonKey(name: 'payment_status')  String? paymentStatus, @JsonKey(name: 'paid_with')  String? paidWith, @JsonKey(name: 'planned_route_polyline')  String? plannedRoutePolyline, @JsonKey(name: 'vehicle_type')  String? vehicleType,  String? otp, @JsonKey(readValue: _readDistanceKm)  double? distanceKm, @JsonKey(readValue: _readDurationMin)  double? durationMin, @JsonKey(readValue: _readCreatedAt)  String? createdAt, @JsonKey(readValue: _readRiderRating)  double? riderRating, @JsonKey(name: 'rider_photo')  String? riderPhoto, @JsonKey(readValue: _readDriverRating)  double? driverRating, @JsonKey(name: 'fare_breakdown', readValue: _readFareBreakdown)  Map<String, dynamic>? fareBreakdown, @JsonKey(readValue: _readCancellationReason)  String? cancellationReason, @JsonKey(name: 'cancelled_at')  String? cancelledAt, @JsonKey(name: 'cancelled_by')  String? cancelledBy, @JsonKey(name: 'is_active')  bool? serverActive,  String? recovery, @JsonKey(readValue: _readSurgeMultiplier)  String? surgeMultiplier, @JsonKey(name: 'promo_discount', readValue: _readPromoDiscount)  String? promoDiscount, @JsonKey(name: 'rider_payable', readValue: _readRiderPayable)  String? riderPayable, @JsonKey(readValue: _readWaitingAmount)  String? waitingAmount, @JsonKey(readValue: _readWaitingMinutes)  int? waitingMinutes,  String? currency,  String? timezone)  $default,) {final _that = this;
switch (_that) {
case _TripModel():
return $default(_that.id,_that.status,_that.riderId,_that.riderName,_that.passengerName,_that.driverId,_that.driverName,_that.pickupLat,_that.pickupLng,_that.destinationLat,_that.destinationLng,_that.pickupAddress,_that.destinationAddress,_that.estimatedFare,_that.driverEarning,_that.finalFare,_that.paymentMethod,_that.paymentStatus,_that.paidWith,_that.plannedRoutePolyline,_that.vehicleType,_that.otp,_that.distanceKm,_that.durationMin,_that.createdAt,_that.riderRating,_that.riderPhoto,_that.driverRating,_that.fareBreakdown,_that.cancellationReason,_that.cancelledAt,_that.cancelledBy,_that.serverActive,_that.recovery,_that.surgeMultiplier,_that.promoDiscount,_that.riderPayable,_that.waitingAmount,_that.waitingMinutes,_that.currency,_that.timezone);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@JsonKey(readValue: _readId)  int id, @JsonKey(defaultValue: TripStatus.requested, readValue: _readStatus)  TripStatus status, @JsonKey(name: 'rider_id', readValue: _readRiderId)  int? riderId, @JsonKey(readValue: _readRiderName)  String? riderName, @JsonKey(readValue: _readPassengerName)  String? passengerName, @JsonKey(name: 'driver_id', readValue: _readDriverId)  int? driverId, @JsonKey(name: 'driver_name')  String? driverName, @JsonKey(name: 'pickup_lat', readValue: _readPickupLat)  double? pickupLat, @JsonKey(readValue: _readPickupLng)  double? pickupLng, @JsonKey(name: 'destination_lat', readValue: _readDestinationLat)  double? destinationLat, @JsonKey(readValue: _readDestinationLng)  double? destinationLng, @JsonKey(name: 'pickup_address')  String? pickupAddress, @JsonKey(name: 'destination_address')  String? destinationAddress, @JsonKey(readValue: _readEstimatedFare)  String? estimatedFare, @JsonKey(readValue: _readDriverEarning)  String? driverEarning, @JsonKey(readValue: _readFinalFare)  String? finalFare, @JsonKey(name: 'payment_method')  String? paymentMethod, @JsonKey(name: 'payment_status')  String? paymentStatus, @JsonKey(name: 'paid_with')  String? paidWith, @JsonKey(name: 'planned_route_polyline')  String? plannedRoutePolyline, @JsonKey(name: 'vehicle_type')  String? vehicleType,  String? otp, @JsonKey(readValue: _readDistanceKm)  double? distanceKm, @JsonKey(readValue: _readDurationMin)  double? durationMin, @JsonKey(readValue: _readCreatedAt)  String? createdAt, @JsonKey(readValue: _readRiderRating)  double? riderRating, @JsonKey(name: 'rider_photo')  String? riderPhoto, @JsonKey(readValue: _readDriverRating)  double? driverRating, @JsonKey(name: 'fare_breakdown', readValue: _readFareBreakdown)  Map<String, dynamic>? fareBreakdown, @JsonKey(readValue: _readCancellationReason)  String? cancellationReason, @JsonKey(name: 'cancelled_at')  String? cancelledAt, @JsonKey(name: 'cancelled_by')  String? cancelledBy, @JsonKey(name: 'is_active')  bool? serverActive,  String? recovery, @JsonKey(readValue: _readSurgeMultiplier)  String? surgeMultiplier, @JsonKey(name: 'promo_discount', readValue: _readPromoDiscount)  String? promoDiscount, @JsonKey(name: 'rider_payable', readValue: _readRiderPayable)  String? riderPayable, @JsonKey(readValue: _readWaitingAmount)  String? waitingAmount, @JsonKey(readValue: _readWaitingMinutes)  int? waitingMinutes,  String? currency,  String? timezone)?  $default,) {final _that = this;
switch (_that) {
case _TripModel() when $default != null:
return $default(_that.id,_that.status,_that.riderId,_that.riderName,_that.passengerName,_that.driverId,_that.driverName,_that.pickupLat,_that.pickupLng,_that.destinationLat,_that.destinationLng,_that.pickupAddress,_that.destinationAddress,_that.estimatedFare,_that.driverEarning,_that.finalFare,_that.paymentMethod,_that.paymentStatus,_that.paidWith,_that.plannedRoutePolyline,_that.vehicleType,_that.otp,_that.distanceKm,_that.durationMin,_that.createdAt,_that.riderRating,_that.riderPhoto,_that.driverRating,_that.fareBreakdown,_that.cancellationReason,_that.cancelledAt,_that.cancelledBy,_that.serverActive,_that.recovery,_that.surgeMultiplier,_that.promoDiscount,_that.riderPayable,_that.waitingAmount,_that.waitingMinutes,_that.currency,_that.timezone);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _TripModel implements TripModel {
  const _TripModel({@JsonKey(readValue: _readId) required this.id, @JsonKey(defaultValue: TripStatus.requested, readValue: _readStatus) required this.status, @JsonKey(name: 'rider_id', readValue: _readRiderId) this.riderId, @JsonKey(readValue: _readRiderName) this.riderName, @JsonKey(readValue: _readPassengerName) this.passengerName, @JsonKey(name: 'driver_id', readValue: _readDriverId) this.driverId, @JsonKey(name: 'driver_name') this.driverName, @JsonKey(name: 'pickup_lat', readValue: _readPickupLat) this.pickupLat, @JsonKey(readValue: _readPickupLng) this.pickupLng, @JsonKey(name: 'destination_lat', readValue: _readDestinationLat) this.destinationLat, @JsonKey(readValue: _readDestinationLng) this.destinationLng, @JsonKey(name: 'pickup_address') this.pickupAddress, @JsonKey(name: 'destination_address') this.destinationAddress, @JsonKey(readValue: _readEstimatedFare) this.estimatedFare, @JsonKey(readValue: _readDriverEarning) this.driverEarning, @JsonKey(readValue: _readFinalFare) this.finalFare, @JsonKey(name: 'payment_method') this.paymentMethod, @JsonKey(name: 'payment_status') this.paymentStatus, @JsonKey(name: 'paid_with') this.paidWith, @JsonKey(name: 'planned_route_polyline') this.plannedRoutePolyline, @JsonKey(name: 'vehicle_type') this.vehicleType, this.otp, @JsonKey(readValue: _readDistanceKm) this.distanceKm, @JsonKey(readValue: _readDurationMin) this.durationMin, @JsonKey(readValue: _readCreatedAt) this.createdAt, @JsonKey(readValue: _readRiderRating) this.riderRating, @JsonKey(name: 'rider_photo') this.riderPhoto, @JsonKey(readValue: _readDriverRating) this.driverRating, @JsonKey(name: 'fare_breakdown', readValue: _readFareBreakdown)  Map<String, dynamic>? fareBreakdown, @JsonKey(readValue: _readCancellationReason) this.cancellationReason, @JsonKey(name: 'cancelled_at') this.cancelledAt, @JsonKey(name: 'cancelled_by') this.cancelledBy, @JsonKey(name: 'is_active') this.serverActive, this.recovery, @JsonKey(readValue: _readSurgeMultiplier) this.surgeMultiplier, @JsonKey(name: 'promo_discount', readValue: _readPromoDiscount) this.promoDiscount, @JsonKey(name: 'rider_payable', readValue: _readRiderPayable) this.riderPayable, @JsonKey(readValue: _readWaitingAmount) this.waitingAmount, @JsonKey(readValue: _readWaitingMinutes) this.waitingMinutes, this.currency, this.timezone}): _fareBreakdown = fareBreakdown;
  factory _TripModel.fromJson(Map<String, dynamic> json) => _$TripModelFromJson(json);

@override@JsonKey(readValue: _readId) final  int id;
@override@JsonKey(defaultValue: TripStatus.requested, readValue: _readStatus) final  TripStatus status;
@override@JsonKey(name: 'rider_id', readValue: _readRiderId) final  int? riderId;
@override@JsonKey(readValue: _readRiderName) final  String? riderName;
@override@JsonKey(readValue: _readPassengerName) final  String? passengerName;
@override@JsonKey(name: 'driver_id', readValue: _readDriverId) final  int? driverId;
@override@JsonKey(name: 'driver_name') final  String? driverName;
@override@JsonKey(name: 'pickup_lat', readValue: _readPickupLat) final  double? pickupLat;
@override@JsonKey(readValue: _readPickupLng) final  double? pickupLng;
@override@JsonKey(name: 'destination_lat', readValue: _readDestinationLat) final  double? destinationLat;
@override@JsonKey(readValue: _readDestinationLng) final  double? destinationLng;
@override@JsonKey(name: 'pickup_address') final  String? pickupAddress;
@override@JsonKey(name: 'destination_address') final  String? destinationAddress;
@override@JsonKey(readValue: _readEstimatedFare) final  String? estimatedFare;
@override@JsonKey(readValue: _readDriverEarning) final  String? driverEarning;
@override@JsonKey(readValue: _readFinalFare) final  String? finalFare;
@override@JsonKey(name: 'payment_method') final  String? paymentMethod;
@override@JsonKey(name: 'payment_status') final  String? paymentStatus;
@override@JsonKey(name: 'paid_with') final  String? paidWith;
@override@JsonKey(name: 'planned_route_polyline') final  String? plannedRoutePolyline;
@override@JsonKey(name: 'vehicle_type') final  String? vehicleType;
@override final  String? otp;
@override@JsonKey(readValue: _readDistanceKm) final  double? distanceKm;
@override@JsonKey(readValue: _readDurationMin) final  double? durationMin;
@override@JsonKey(readValue: _readCreatedAt) final  String? createdAt;
@override@JsonKey(readValue: _readRiderRating) final  double? riderRating;
@override@JsonKey(name: 'rider_photo') final  String? riderPhoto;
@override@JsonKey(readValue: _readDriverRating) final  double? driverRating;
 final  Map<String, dynamic>? _fareBreakdown;
@override@JsonKey(name: 'fare_breakdown', readValue: _readFareBreakdown) Map<String, dynamic>? get fareBreakdown {
  final value = _fareBreakdown;
  if (value == null) return null;
  if (_fareBreakdown is EqualUnmodifiableMapView) return _fareBreakdown;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(value);
}

@override@JsonKey(readValue: _readCancellationReason) final  String? cancellationReason;
@override@JsonKey(name: 'cancelled_at') final  String? cancelledAt;
@override@JsonKey(name: 'cancelled_by') final  String? cancelledBy;
@override@JsonKey(name: 'is_active') final  bool? serverActive;
@override final  String? recovery;
@override@JsonKey(readValue: _readSurgeMultiplier) final  String? surgeMultiplier;
@override@JsonKey(name: 'promo_discount', readValue: _readPromoDiscount) final  String? promoDiscount;
@override@JsonKey(name: 'rider_payable', readValue: _readRiderPayable) final  String? riderPayable;
@override@JsonKey(readValue: _readWaitingAmount) final  String? waitingAmount;
@override@JsonKey(readValue: _readWaitingMinutes) final  int? waitingMinutes;
@override final  String? currency;
@override final  String? timezone;

/// Create a copy of TripModel
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$TripModelCopyWith<_TripModel> get copyWith => __$TripModelCopyWithImpl<_TripModel>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$TripModelToJson(this, );
}

@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _TripModel&&(identical(other.id, id) || other.id == id)&&(identical(other.status, status) || other.status == status)&&(identical(other.riderId, riderId) || other.riderId == riderId)&&(identical(other.riderName, riderName) || other.riderName == riderName)&&(identical(other.passengerName, passengerName) || other.passengerName == passengerName)&&(identical(other.driverId, driverId) || other.driverId == driverId)&&(identical(other.driverName, driverName) || other.driverName == driverName)&&(identical(other.pickupLat, pickupLat) || other.pickupLat == pickupLat)&&(identical(other.pickupLng, pickupLng) || other.pickupLng == pickupLng)&&(identical(other.destinationLat, destinationLat) || other.destinationLat == destinationLat)&&(identical(other.destinationLng, destinationLng) || other.destinationLng == destinationLng)&&(identical(other.pickupAddress, pickupAddress) || other.pickupAddress == pickupAddress)&&(identical(other.destinationAddress, destinationAddress) || other.destinationAddress == destinationAddress)&&(identical(other.estimatedFare, estimatedFare) || other.estimatedFare == estimatedFare)&&(identical(other.driverEarning, driverEarning) || other.driverEarning == driverEarning)&&(identical(other.finalFare, finalFare) || other.finalFare == finalFare)&&(identical(other.paymentMethod, paymentMethod) || other.paymentMethod == paymentMethod)&&(identical(other.paymentStatus, paymentStatus) || other.paymentStatus == paymentStatus)&&(identical(other.paidWith, paidWith) || other.paidWith == paidWith)&&(identical(other.plannedRoutePolyline, plannedRoutePolyline) || other.plannedRoutePolyline == plannedRoutePolyline)&&(identical(other.vehicleType, vehicleType) || other.vehicleType == vehicleType)&&(identical(other.otp, otp) || other.otp == otp)&&(identical(other.distanceKm, distanceKm) || other.distanceKm == distanceKm)&&(identical(other.durationMin, durationMin) || other.durationMin == durationMin)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt)&&(identical(other.riderRating, riderRating) || other.riderRating == riderRating)&&(identical(other.riderPhoto, riderPhoto) || other.riderPhoto == riderPhoto)&&(identical(other.driverRating, driverRating) || other.driverRating == driverRating)&&const DeepCollectionEquality().equals(other._fareBreakdown, _fareBreakdown)&&(identical(other.cancellationReason, cancellationReason) || other.cancellationReason == cancellationReason)&&(identical(other.cancelledAt, cancelledAt) || other.cancelledAt == cancelledAt)&&(identical(other.cancelledBy, cancelledBy) || other.cancelledBy == cancelledBy)&&(identical(other.serverActive, serverActive) || other.serverActive == serverActive)&&(identical(other.recovery, recovery) || other.recovery == recovery)&&(identical(other.surgeMultiplier, surgeMultiplier) || other.surgeMultiplier == surgeMultiplier)&&(identical(other.promoDiscount, promoDiscount) || other.promoDiscount == promoDiscount)&&(identical(other.riderPayable, riderPayable) || other.riderPayable == riderPayable)&&(identical(other.waitingAmount, waitingAmount) || other.waitingAmount == waitingAmount)&&(identical(other.waitingMinutes, waitingMinutes) || other.waitingMinutes == waitingMinutes)&&(identical(other.currency, currency) || other.currency == currency)&&(identical(other.timezone, timezone) || other.timezone == timezone));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hashAll([runtimeType,id,status,riderId,riderName,passengerName,driverId,driverName,pickupLat,pickupLng,destinationLat,destinationLng,pickupAddress,destinationAddress,estimatedFare,driverEarning,finalFare,paymentMethod,paymentStatus,paidWith,plannedRoutePolyline,vehicleType,otp,distanceKm,durationMin,createdAt,riderRating,riderPhoto,driverRating,const DeepCollectionEquality().hash(_fareBreakdown),cancellationReason,cancelledAt,cancelledBy,serverActive,recovery,surgeMultiplier,promoDiscount,riderPayable,waitingAmount,waitingMinutes,currency,timezone]);

@override
String toString() {
  return 'TripModel(id: $id, status: $status, riderId: $riderId, riderName: $riderName, passengerName: $passengerName, driverId: $driverId, driverName: $driverName, pickupLat: $pickupLat, pickupLng: $pickupLng, destinationLat: $destinationLat, destinationLng: $destinationLng, pickupAddress: $pickupAddress, destinationAddress: $destinationAddress, estimatedFare: $estimatedFare, driverEarning: $driverEarning, finalFare: $finalFare, paymentMethod: $paymentMethod, paymentStatus: $paymentStatus, paidWith: $paidWith, plannedRoutePolyline: $plannedRoutePolyline, vehicleType: $vehicleType, otp: $otp, distanceKm: $distanceKm, durationMin: $durationMin, createdAt: $createdAt, riderRating: $riderRating, riderPhoto: $riderPhoto, driverRating: $driverRating, fareBreakdown: $fareBreakdown, cancellationReason: $cancellationReason, cancelledAt: $cancelledAt, cancelledBy: $cancelledBy, serverActive: $serverActive, recovery: $recovery, surgeMultiplier: $surgeMultiplier, promoDiscount: $promoDiscount, riderPayable: $riderPayable, waitingAmount: $waitingAmount, waitingMinutes: $waitingMinutes, currency: $currency, timezone: $timezone)';
}


}

/// @nodoc
abstract mixin class _$TripModelCopyWith<$Res> implements $TripModelCopyWith<$Res> {
  factory _$TripModelCopyWith(_TripModel value, $Res Function(_TripModel) _then) = __$TripModelCopyWithImpl;
@override @useResult
$Res call({
@JsonKey(readValue: _readId) int id,@JsonKey(defaultValue: TripStatus.requested, readValue: _readStatus) TripStatus status,@JsonKey(name: 'rider_id', readValue: _readRiderId) int? riderId,@JsonKey(readValue: _readRiderName) String? riderName,@JsonKey(readValue: _readPassengerName) String? passengerName,@JsonKey(name: 'driver_id', readValue: _readDriverId) int? driverId,@JsonKey(name: 'driver_name') String? driverName,@JsonKey(name: 'pickup_lat', readValue: _readPickupLat) double? pickupLat,@JsonKey(readValue: _readPickupLng) double? pickupLng,@JsonKey(name: 'destination_lat', readValue: _readDestinationLat) double? destinationLat,@JsonKey(readValue: _readDestinationLng) double? destinationLng,@JsonKey(name: 'pickup_address') String? pickupAddress,@JsonKey(name: 'destination_address') String? destinationAddress,@JsonKey(readValue: _readEstimatedFare) String? estimatedFare,@JsonKey(readValue: _readDriverEarning) String? driverEarning,@JsonKey(readValue: _readFinalFare) String? finalFare,@JsonKey(name: 'payment_method') String? paymentMethod,@JsonKey(name: 'payment_status') String? paymentStatus,@JsonKey(name: 'paid_with') String? paidWith,@JsonKey(name: 'planned_route_polyline') String? plannedRoutePolyline,@JsonKey(name: 'vehicle_type') String? vehicleType, String? otp,@JsonKey(readValue: _readDistanceKm) double? distanceKm,@JsonKey(readValue: _readDurationMin) double? durationMin,@JsonKey(readValue: _readCreatedAt) String? createdAt,@JsonKey(readValue: _readRiderRating) double? riderRating,@JsonKey(name: 'rider_photo') String? riderPhoto,@JsonKey(readValue: _readDriverRating) double? driverRating,@JsonKey(name: 'fare_breakdown', readValue: _readFareBreakdown) Map<String, dynamic>? fareBreakdown,@JsonKey(readValue: _readCancellationReason) String? cancellationReason,@JsonKey(name: 'cancelled_at') String? cancelledAt,@JsonKey(name: 'cancelled_by') String? cancelledBy,@JsonKey(name: 'is_active') bool? serverActive, String? recovery,@JsonKey(readValue: _readSurgeMultiplier) String? surgeMultiplier,@JsonKey(name: 'promo_discount', readValue: _readPromoDiscount) String? promoDiscount,@JsonKey(name: 'rider_payable', readValue: _readRiderPayable) String? riderPayable,@JsonKey(readValue: _readWaitingAmount) String? waitingAmount,@JsonKey(readValue: _readWaitingMinutes) int? waitingMinutes, String? currency, String? timezone
});




}
/// @nodoc
class __$TripModelCopyWithImpl<$Res>
    implements _$TripModelCopyWith<$Res> {
  __$TripModelCopyWithImpl(this._self, this._then);

  final _TripModel _self;
  final $Res Function(_TripModel) _then;

/// Create a copy of TripModel
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? status = null,Object? riderId = freezed,Object? riderName = freezed,Object? passengerName = freezed,Object? driverId = freezed,Object? driverName = freezed,Object? pickupLat = freezed,Object? pickupLng = freezed,Object? destinationLat = freezed,Object? destinationLng = freezed,Object? pickupAddress = freezed,Object? destinationAddress = freezed,Object? estimatedFare = freezed,Object? driverEarning = freezed,Object? finalFare = freezed,Object? paymentMethod = freezed,Object? paymentStatus = freezed,Object? paidWith = freezed,Object? plannedRoutePolyline = freezed,Object? vehicleType = freezed,Object? otp = freezed,Object? distanceKm = freezed,Object? durationMin = freezed,Object? createdAt = freezed,Object? riderRating = freezed,Object? riderPhoto = freezed,Object? driverRating = freezed,Object? fareBreakdown = freezed,Object? cancellationReason = freezed,Object? cancelledAt = freezed,Object? cancelledBy = freezed,Object? serverActive = freezed,Object? recovery = freezed,Object? surgeMultiplier = freezed,Object? promoDiscount = freezed,Object? riderPayable = freezed,Object? waitingAmount = freezed,Object? waitingMinutes = freezed,Object? currency = freezed,Object? timezone = freezed,}) {
  return _then(_TripModel(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as int,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as TripStatus,riderId: freezed == riderId ? _self.riderId : riderId // ignore: cast_nullable_to_non_nullable
as int?,riderName: freezed == riderName ? _self.riderName : riderName // ignore: cast_nullable_to_non_nullable
as String?,passengerName: freezed == passengerName ? _self.passengerName : passengerName // ignore: cast_nullable_to_non_nullable
as String?,driverId: freezed == driverId ? _self.driverId : driverId // ignore: cast_nullable_to_non_nullable
as int?,driverName: freezed == driverName ? _self.driverName : driverName // ignore: cast_nullable_to_non_nullable
as String?,pickupLat: freezed == pickupLat ? _self.pickupLat : pickupLat // ignore: cast_nullable_to_non_nullable
as double?,pickupLng: freezed == pickupLng ? _self.pickupLng : pickupLng // ignore: cast_nullable_to_non_nullable
as double?,destinationLat: freezed == destinationLat ? _self.destinationLat : destinationLat // ignore: cast_nullable_to_non_nullable
as double?,destinationLng: freezed == destinationLng ? _self.destinationLng : destinationLng // ignore: cast_nullable_to_non_nullable
as double?,pickupAddress: freezed == pickupAddress ? _self.pickupAddress : pickupAddress // ignore: cast_nullable_to_non_nullable
as String?,destinationAddress: freezed == destinationAddress ? _self.destinationAddress : destinationAddress // ignore: cast_nullable_to_non_nullable
as String?,estimatedFare: freezed == estimatedFare ? _self.estimatedFare : estimatedFare // ignore: cast_nullable_to_non_nullable
as String?,driverEarning: freezed == driverEarning ? _self.driverEarning : driverEarning // ignore: cast_nullable_to_non_nullable
as String?,finalFare: freezed == finalFare ? _self.finalFare : finalFare // ignore: cast_nullable_to_non_nullable
as String?,paymentMethod: freezed == paymentMethod ? _self.paymentMethod : paymentMethod // ignore: cast_nullable_to_non_nullable
as String?,paymentStatus: freezed == paymentStatus ? _self.paymentStatus : paymentStatus // ignore: cast_nullable_to_non_nullable
as String?,paidWith: freezed == paidWith ? _self.paidWith : paidWith // ignore: cast_nullable_to_non_nullable
as String?,plannedRoutePolyline: freezed == plannedRoutePolyline ? _self.plannedRoutePolyline : plannedRoutePolyline // ignore: cast_nullable_to_non_nullable
as String?,vehicleType: freezed == vehicleType ? _self.vehicleType : vehicleType // ignore: cast_nullable_to_non_nullable
as String?,otp: freezed == otp ? _self.otp : otp // ignore: cast_nullable_to_non_nullable
as String?,distanceKm: freezed == distanceKm ? _self.distanceKm : distanceKm // ignore: cast_nullable_to_non_nullable
as double?,durationMin: freezed == durationMin ? _self.durationMin : durationMin // ignore: cast_nullable_to_non_nullable
as double?,createdAt: freezed == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as String?,riderRating: freezed == riderRating ? _self.riderRating : riderRating // ignore: cast_nullable_to_non_nullable
as double?,riderPhoto: freezed == riderPhoto ? _self.riderPhoto : riderPhoto // ignore: cast_nullable_to_non_nullable
as String?,driverRating: freezed == driverRating ? _self.driverRating : driverRating // ignore: cast_nullable_to_non_nullable
as double?,fareBreakdown: freezed == fareBreakdown ? _self._fareBreakdown : fareBreakdown // ignore: cast_nullable_to_non_nullable
as Map<String, dynamic>?,cancellationReason: freezed == cancellationReason ? _self.cancellationReason : cancellationReason // ignore: cast_nullable_to_non_nullable
as String?,cancelledAt: freezed == cancelledAt ? _self.cancelledAt : cancelledAt // ignore: cast_nullable_to_non_nullable
as String?,cancelledBy: freezed == cancelledBy ? _self.cancelledBy : cancelledBy // ignore: cast_nullable_to_non_nullable
as String?,serverActive: freezed == serverActive ? _self.serverActive : serverActive // ignore: cast_nullable_to_non_nullable
as bool?,recovery: freezed == recovery ? _self.recovery : recovery // ignore: cast_nullable_to_non_nullable
as String?,surgeMultiplier: freezed == surgeMultiplier ? _self.surgeMultiplier : surgeMultiplier // ignore: cast_nullable_to_non_nullable
as String?,promoDiscount: freezed == promoDiscount ? _self.promoDiscount : promoDiscount // ignore: cast_nullable_to_non_nullable
as String?,riderPayable: freezed == riderPayable ? _self.riderPayable : riderPayable // ignore: cast_nullable_to_non_nullable
as String?,waitingAmount: freezed == waitingAmount ? _self.waitingAmount : waitingAmount // ignore: cast_nullable_to_non_nullable
as String?,waitingMinutes: freezed == waitingMinutes ? _self.waitingMinutes : waitingMinutes // ignore: cast_nullable_to_non_nullable
as int?,currency: freezed == currency ? _self.currency : currency // ignore: cast_nullable_to_non_nullable
as String?,timezone: freezed == timezone ? _self.timezone : timezone // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

// dart format on
