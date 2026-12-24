import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../utils/app_logger.dart';
import 'location_providers.dart';
import 'location_service.dart';

/// App-wide GPS state machine.
///
/// Lives in `core/` rather than a feature because the same stream is consumed by
/// the dashboard now and by active-trip navigation later. Mirrors the placement
/// of `core/uploads/presigned_upload_providers.dart`.
class LocationNotifier extends Notifier<LocationState> {
  LocationService? _service;
  LocationService get _locationService {
    final s = _service;
    if (s != null) return s;
    final resolved = ref.read(locationServiceProvider);
    _service = resolved;
    return resolved;
  }

  StreamSubscription<Position>? _subscription;

  /// Bounds how long the driver may sit on "Getting your location…".
  ///
  /// THE FAILURE THIS CLOSES
  /// `acquiring` had no timeout. If the platform never produced a first fix
  /// -- a cold GPS indoors, a provider that silently never fires -- the duty
  /// screen showed "Getting your location…" forever, with no error, no retry
  /// and no way to go online. The state machine already knew how to say
  /// "service disabled", "permission denied" and "error"; nothing ever moved
  /// it out of `acquiring`.
  Timer? _acquireTimeout;

  /// Long enough for a genuine cold start, short enough not to strand anyone.
  static const Duration _acquireLimit = Duration(seconds: 25);
  StreamSubscription<ServiceStatus>? _serviceStatusSubscription;
  LocationTrackingMode _mode = LocationTrackingMode.idleOnline;
  bool _hasBackgroundAccess = false;
  bool _enableForegroundService = false;
  String? _notificationTitle;
  String? _notificationSubtitle;
  Future<void>? _startFuture;

  @override
  LocationState build() {
    _service = ref.watch(locationServiceProvider);
    ref.onDispose(_teardown);
    return const LocationState.initial();
  }

  LocationTrackingMode get mode => _mode;
  bool get enableForegroundService => _enableForegroundService;
  bool get hasBackgroundAccess => _hasBackgroundAccess;

  /// Runs the permission/service pre-flight and starts streaming.
  ///
  /// Safe to call repeatedly — a no-op while already tracking in [mode] unless
  /// [force] is set.
  Future<void> start({
    LocationTrackingMode mode = LocationTrackingMode.idleOnline,
    bool requestPermission = true,
    bool force = false,
    bool enableForegroundService = false,
    String? notificationTitle,
    String? notificationSubtitle,
  }) async {
    _enableForegroundService = enableForegroundService;
    if (notificationTitle != null) _notificationTitle = notificationTitle;
    if (notificationSubtitle != null) {
      _notificationSubtitle = notificationSubtitle;
    }

    final inFlight = _startFuture;
    if (inFlight != null) {
      await inFlight;
      if (!force && state.isTracking && _mode == mode) return;
    }
    if (!force && state.isTracking && _mode == mode) return;

    final future = _startInternal(
      mode: mode,
      requestPermission: requestPermission,
    );
    _startFuture = future;
    try {
      await future;
    } finally {
      if (identical(_startFuture, future)) _startFuture = null;
    }
  }

  Future<void> _startInternal({
    required LocationTrackingMode mode,
    required bool requestPermission,
  }) async {
    final previous = state.positionOrNull;
    _mode = mode;

    if (!state.isTracking) {
      state = const LocationState.requesting();
    }

    late final LocationAvailabilityResult result;
    try {
      result = await _locationService.ensureAvailable(
        requestIfNeeded: requestPermission,
      );
    } catch (error, stackTrace) {
      AppLogger.e('Location pre-flight failed', error, stackTrace);
      if (!ref.mounted) return;
      await _stopStream();
      state = const LocationState.error(
        'Unable to check location access. Please try again.',
      );
      return;
    }

    if (!ref.mounted) return;

    switch (result.availability) {
      case LocationAvailability.serviceDisabled:
        await _stopStream();
        state = const LocationState.serviceDisabled();
        return;
      case LocationAvailability.permissionDenied:
        await _stopStream();
        state = const LocationState.permissionDenied(permanent: false);
        return;
      case LocationAvailability.permissionDeniedForever:
        await _stopStream();
        state = const LocationState.permissionDenied(permanent: true);
        return;
      case LocationAvailability.ready:
        break;
    }

    _hasBackgroundAccess = result.hasBackgroundAccess;
    if (!_hasBackgroundAccess) {
      AppLogger.w(
        'Location granted as whileInUse only — dispatch while minimised '
        'will not work until background access is granted.',
      );
    }

    if (previous == null) {
      state = const LocationState.acquiring();
      _armAcquireTimeout();
      // Seed the map immediately if the platform has a cached fix, so the user
      // is not staring at a spinner while the first stream event lands.
      await _seedFromLastKnown();
    }

    if (!ref.mounted) return;
    await _restartStream();
  }

  Future<void> _seedFromLastKnown() async {
    try {
      final cached = await _locationService.lastKnown();
      if (cached != null && state is! LocationStateTracking) {
        _emitFix(cached, weakSignal: isWeakFix(cached));
      }
    } catch (e) {
      // A missing cached fix is not an error worth surfacing.
      AppLogger.d('No cached location available: $e');
    }
  }

  /// A fix is trustworthy when it is recent and reasonably accurate. Judging
  /// by age and accuracy (not by "did the stream emit") keeps a parked driver
  /// from seeing "weak GPS": a stationary phone never passes the stream's
  /// distance filter, so its fix is old only because nothing moved.
  static const Duration maxFixAge = Duration(minutes: 2);
  static const double maxFixAccuracyMeters = 100;

  /// How often a still-online driver's position is re-read when the stream is
  /// quiet. One read a minute is cheap on battery.
  static const Duration refreshInterval = Duration(seconds: 60);

  static bool isWeakFix(Position p, {DateTime? now}) {
    final age = (now ?? DateTime.now()).difference(p.timestamp);
    if (age > maxFixAge) return true;
    if (!p.hasAccuracy || p.accuracy > maxFixAccuracyMeters) return true;
    return false;
  }

  Timer? _refreshTimer;

  void _startRefresh() {
    _refreshTimer?.cancel();
    _refreshTimer = Timer.periodic(refreshInterval, (_) {
      unawaited(_refreshFix());
    });
  }

  Future<void> _refreshFix() async {
    if (!ref.mounted || state is! LocationStateTracking) return;
    final cur = state as LocationStateTracking;
    // The stream is alive and fresh: nothing to do.
    if (!cur.weakSignal &&
        DateTime.now().difference(cur.timestamp) < refreshInterval) {
      return;
    }
    try {
      final p = await _locationService.current(_mode);
      if (!ref.mounted) return;
      _emitFix(p, weakSignal: isWeakFix(p));
    } catch (e) {
      AppLogger.d('Periodic location refresh failed: $e');
      if (!ref.mounted) return;
      final now = state;
      if (now is LocationStateTracking &&
          DateTime.now().difference(now.timestamp) > maxFixAge &&
          !now.weakSignal) {
        state = now.copyWith(weakSignal: true);
      }
    }
  }

  Future<void> _restartStream() async {
    await _stopStream();
    if (!ref.mounted) return;
    _startRefresh();

    try {
      _subscription = _locationService
          .watch(
            _mode,
            enableForegroundNotification: _enableForegroundService,
            notificationTitle: _notificationTitle,
            notificationSubtitle: _notificationSubtitle,
          )
          .listen(
            (position) => _emitFix(position),
            onError: (Object error) {
              AppLogger.e('Location stream error', error);
              _retainFixOrShowError();
            },
            cancelOnError: false,
          );
      _serviceStatusSubscription = _locationService.watchServiceStatus().listen(
        (status) {
          if (status == ServiceStatus.disabled) {
            unawaited(_handleServiceDisabled());
          } else if (state is LocationStateServiceDisabled) {
            unawaited(retry());
          }
        },
        onError: (Object error) {
          AppLogger.w('Location service status stream failed', error);
        },
      );
    } catch (error, stackTrace) {
      AppLogger.e('Location stream setup failed', error, stackTrace);
      _retainFixOrShowError();
    }
  }

  void _armAcquireTimeout() {
    _cancelAcquireTimeout();
    _acquireTimeout = Timer(_acquireLimit, () {
      _acquireTimeout = null;
      if (!ref.mounted) return;
      // Only act if we are STILL waiting. A fix, a permission refusal or a
      // disabled-service result all move the state on and cancel this.
      if (state is! LocationStateAcquiring) return;
      AppLogger.w(
        'No location fix within ${_acquireLimit.inSeconds}s; surfacing a '
        'recoverable error instead of waiting forever',
      );
      state = const LocationState.error(
        'We could not get your location. Move somewhere with a clearer view '
        'of the sky, check that GPS is on, then try again.',
      );
    });
  }

  void _cancelAcquireTimeout() {
    _acquireTimeout?.cancel();
    _acquireTimeout = null;
  }

  void _retainFixOrShowError() {
    _cancelAcquireTimeout();
    if (!ref.mounted) return;
    final retained = state.positionOrNull;
    if (retained != null) {
      state = LocationState.tracking(
        position: retained,
        timestamp: DateTime.now(),
        weakSignal: true,
        hasBackgroundAccess: _hasBackgroundAccess,
      );
    } else {
      state = const LocationState.error(
        'Unable to read your location. Check that GPS is enabled.',
      );
    }
  }

  Future<void> _handleServiceDisabled() async {
    await _stopStream();
    if (ref.mounted) state = const LocationState.serviceDisabled();
  }

  void _emitFix(Position position, {bool weakSignal = false}) {
    if (!ref.mounted) return;
    // A fix arrived, so the acquisition is no longer in doubt. This also
    // covers the cached-fix seed, which is a real position.
    _cancelAcquireTimeout();
    state = LocationState.tracking(
      position: LatLng(position.latitude, position.longitude),
      timestamp: position.timestamp,
      heading: position.hasHeading ? position.heading : null,
      accuracy: position.hasAccuracy ? position.accuracy : null,
      weakSignal: weakSignal,
      hasBackgroundAccess: _hasBackgroundAccess,
    );
  }

  /// Switches accuracy profile (medium while idle-online, high during a trip).
  Future<void> setMode(LocationTrackingMode mode) async {
    if (_mode == mode) return;
    _mode = mode;
    if (state.isTracking) {
      await _restartStream();
    }
  }

  /// Configures foreground notification presence and restarts stream if tracking.
  Future<void> setForegroundNotification({
    required bool enabled,
    String? title,
    String? subtitle,
  }) async {
    if (_enableForegroundService == enabled &&
        _notificationTitle == title &&
        _notificationSubtitle == subtitle) {
      return;
    }
    _enableForegroundService = enabled;
    if (title != null) _notificationTitle = title;
    if (subtitle != null) _notificationSubtitle = subtitle;
    if (state.isTracking) {
      await _restartStream();
    }
  }

  /// Dynamically updates the notification text (e.g. "Reconnecting to dispatch...")
  Future<void> updateNotificationText({String? title, String? subtitle}) async {
    if (_notificationTitle == title && _notificationSubtitle == subtitle) {
      return;
    }
    if (title != null) _notificationTitle = title;
    if (subtitle != null) _notificationSubtitle = subtitle;
    if (state.isTracking && _enableForegroundService) {
      await _restartStream();
    }
  }

  /// Explicitly requests background location ("Always").
  Future<LocationAvailabilityResult> requestBackgroundPermission() async {
    final result = await _locationService.requestBackgroundPermission();
    _hasBackgroundAccess = result.hasBackgroundAccess;
    if (state is LocationStateTracking && ref.mounted) {
      final cur = state as LocationStateTracking;
      state = cur.copyWith(hasBackgroundAccess: _hasBackgroundAccess);
    }
    return result;
  }

  /// Silently re-evaluates OS permission without tearing down the position stream.
  ///
  /// Updates [hasBackgroundAccess] if the driver granted "Allow all the time"
  /// in system settings, and halts tracking if permission was revoked.
  Future<void> refreshPermissions() async {
    try {
      final permission = await _locationService.checkPermission();
      if (!ref.mounted) return;

      switch (permission) {
        case LocationPermission.always:
          _hasBackgroundAccess = true;
          if (state is LocationStateTracking) {
            state = (state as LocationStateTracking).copyWith(
              hasBackgroundAccess: true,
            );
          }
          break;
        case LocationPermission.whileInUse:
          _hasBackgroundAccess = false;
          if (state is LocationStateTracking) {
            state = (state as LocationStateTracking).copyWith(
              hasBackgroundAccess: false,
            );
          }
          break;
        case LocationPermission.denied:
        case LocationPermission.deniedForever:
          _hasBackgroundAccess = false;
          await _stopStream();
          state = LocationState.permissionDenied(
            permanent: permission == LocationPermission.deniedForever,
          );
          break;
        case LocationPermission.unableToDetermine:
          break;
      }
    } catch (e, st) {
      AppLogger.w('Failed to silently refresh location permissions: $e\n$st');
    }
  }

  /// Makes sure the app has location permission, asking the driver when it
  /// does not. Called when Home opens and when the locate button or Go online
  /// is tapped: a phone that was never asked (fresh install) must get the
  /// system prompt, and a refusal must turn into the "Allow location" message,
  /// never "Finding your location" for ever.
  ///
  /// Returns the permission after the check (and prompt, when one was due).
  /// Granted -> tracking is started if it is not already running. Denied ->
  /// state is permission-denied (retry asks again). Denied for ever -> state is
  /// permission-denied with `permanent`, so the screen offers app settings.
  Future<LocationPermission> ensurePermission() async {
    LocationPermission permission;
    try {
      permission = await _locationService.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await _locationService.requestPermission();
      }
    } catch (e, st) {
      AppLogger.e('Location permission check failed', e, st);
      return LocationPermission.unableToDetermine;
    }
    if (!ref.mounted) return permission;
    switch (permission) {
      case LocationPermission.denied:
      case LocationPermission.deniedForever:
        await _stopStream();
        if (!ref.mounted) return permission;
        state = LocationState.permissionDenied(
          permanent: permission == LocationPermission.deniedForever,
        );
      case LocationPermission.always:
      case LocationPermission.whileInUse:
      case LocationPermission.unableToDetermine:
        if (state is! LocationStateTracking &&
            state is! LocationStateAcquiring) {
          await start(mode: _mode, force: true);
        }
    }
    return permission;
  }

  /// Re-runs the pre-flight after the user returns from system settings.
  Future<void> retry() =>
      start(mode: _mode, requestPermission: true, force: true);

  Future<bool> openAppSettings() => _locationService.openAppSettings();

  Future<bool> openLocationSettings() =>
      _locationService.openLocationSettings();

  Future<bool> openBatteryOptimizationSettings() =>
      _locationService.openBatteryOptimizationSettings();

  /// Stops streaming and resets to [LocationState.initial].
  Future<void> stop() async {
    _cancelAcquireTimeout();
    _enableForegroundService = false;
    await _stopStream();
    state = const LocationState.initial();
  }

  Future<void> _stopStream() async {
    // NB: the acquisition timeout is deliberately NOT cancelled here.
    // `_restartStream()` calls this immediately after the timeout is armed,
    // so cancelling here disarmed it every time and the bound never fired.
    _refreshTimer?.cancel();
    _refreshTimer = null;
    final sub = _subscription;
    _subscription = null;
    final serviceStatusSub = _serviceStatusSubscription;
    _serviceStatusSubscription = null;
    await sub?.cancel();
    await serviceStatusSub?.cancel();
  }

  void _teardown() {
    _refreshTimer?.cancel();
    _refreshTimer = null;
    _subscription?.cancel();
    _subscription = null;
    _serviceStatusSubscription?.cancel();
    _serviceStatusSubscription = null;
  }
}
