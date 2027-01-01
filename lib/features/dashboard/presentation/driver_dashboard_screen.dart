import 'on_screen_offer_accept.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart' show LocationPermission;
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/location/location_providers.dart';
import '../../../domain/models/earnings_summary_model.dart';
import '../../../core/maps/sg_map.dart';
import '../../../core/network/connectivity_provider.dart';
import '../../../core/notifications/push_providers.dart';
import '../../../core/notifications/ride_offer_coordinator.dart';
import '../../../core/storage/local_storage_service.dart';
import '../../../core/utils/app_logger.dart';
import '../../../ui/driver_home_view.dart';
import '../../../ui/driver_shell.dart' show MapFirstStatusBar;
import '../../../ui/incoming_offer_card.dart';
import '../../../ui/sg_format.dart';
import '../../../ui/sg_l10n.dart';
import '../../../ui/sg_text.dart';
import '../../../ui/sg_tokens.dart';
import '../../../ui/sg_widgets.dart';
import '../../earnings/presentation/earnings_display.dart';
import '../../board_notice/board_notice_screen.dart';
import '../../fleet/fleet_api.dart';
import '../../fleet/shift_card.dart';
import '../../earnings/presentation/providers/earnings_providers.dart';
import '../../earnings/presentation/screens/driver_earnings_tab.dart'
    show driverEarningsPeriodProvider;
import '../../support/presentation/widgets/sos_widgets.dart';
import '../../notifications/presentation/providers/notifications_providers.dart';
import '../../profile/presentation/providers/profile_providers.dart';
import '../../requirements/requirements_api.dart';
import '../../trip/presentation/providers/trip_providers.dart';
import '../data/data_sources/driver_location_consumer.dart';
import 'providers/dashboard_providers.dart';
import 'widgets/driver_map.dart';
import 'widgets/payout_setup_banner.dart';
import 'widgets/background_location_disclosure_screen.dart';
import 'widgets/limited_background_banner.dart';
import 'widgets/offer_permission_prompt.dart';
import '../../../ui/sg_banner.dart';
import '../../../ui/close_own_route.dart';

/// Home's "Today you earned": the Earnings tab's figure (tips included); the
/// summary's only when there is no period answer. Null while loading.
@visibleForTesting
Object? homeTodayFigure(
  AsyncValue<Map<String, dynamic>?> period,
  EarningsSummaryModel? summary,
) {
  final earned = period.value?['earned'] ?? period.value?['net'];
  if (earned != null) return earned;
  if (summary == null || (period.isLoading && !period.hasValue)) return null;
  return (summary.todayCommission == null ? null : summary.todayNet) ??
      summary.todayEarned;
}

/// True while "Go online" cannot act yet: the profile or the location is still
/// loading, or a tap is still being checked.
@visibleForTesting
bool goOnlineGettingReady(
  ProfileState profile,
  LocationState location, {
  required bool preflight,
}) =>
    preflight ||
    profile is ProfileStateInitial ||
    profile is ProfileStateLoading ||
    location is LocationStateInitial ||
    location is LocationStateRequesting ||
    location is LocationStateAcquiring;

/// `/` -- the driver home: a map, the online status, today's earnings and the
/// one control that goes online or offline. An incoming offer opens as a
/// full-height card over it.
class DriverDashboardScreen extends ConsumerStatefulWidget {
  const DriverDashboardScreen({super.key});

  @override
  ConsumerState<DriverDashboardScreen> createState() =>
      _DriverDashboardScreenState();
}

class _DriverDashboardScreenState extends ConsumerState<DriverDashboardScreen>
    with WidgetsBindingObserver {
  SgMapController? _mapController;
  bool _followDriver = true;
  bool _mapReady = false;
  StreamSubscription<DriverLocationRideRequest>? _rideRequestSub;
  StreamSubscription<PresentableOffer>? _offerSub;
  StreamSubscription<int>? _acceptRequestSub;

  /// Accept pressed on the notification of the card that is up.
  final _onScreenAccept = OnScreenOfferAccept();
  StreamSubscription<int>? _expiredOfferSub;
  StreamSubscription<int>? _offerGoneSub;
  bool _showingRideModal = false;

  /// The open offer sheet, to close it when its offer is gone.
  BuildContext? _offerSheetCtx;

  /// The trip whose offer card is up, for silencing its notification when the
  /// app comes forward.
  int? _offerOnScreen;

  /// When the offer sheet last closed. Accept on the sheet and "Go offline"
  /// on Home sit at the same spot, so a tap meant for Accept that lands just
  /// after the sheet closed (it expired, or was taken) would otherwise take
  /// the driver offline.
  DateTime? _offerSheetClosedAt;
  static const Duration _offlineTapGuard = Duration(milliseconds: 1500);
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // The online-time figure only needs minute resolution.
    _clock = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && ref.read(availabilityNotifierProvider).isOnline) {
        setState(() {});
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Start GPS on entry so the map has a fix before the driver taps the
      // button. Permission prompts are driven from here, not from goOnline().
      unawaited(ref.read(locationNotifierProvider.notifier).ensurePermission());

      final profileState = ref.read(driverProfileNotifierProvider);
      if (profileState is ProfileStateInitial ||
          profileState is ProfileStateError) {
        ref.read(driverProfileNotifierProvider.notifier).fetchProfile();
      }

      // Home is rebuilt on the way back from a trip, so today's figure is
      // fetched again rather than kept from before the trip.
      ref.invalidate(driverEarningsPeriodProvider);
      final earnings = ref.read(earningsNotifierProvider.notifier);
      if (ref.read(earningsNotifierProvider).summary == null) {
        earnings.loadInitialData();
      } else {
        earnings.refresh();
      }

      maybeShowBoardNoticePrompt(
        context,
        ref,
        busy: () => !mounted || _showingRideModal,
      );
      _subscribeToRideRequests();
      _checkForActiveTrip();
      // After sign-in: why ride requests need notifications and full-screen
      // alerts, then ask (once, and only for what is missing).
      unawaited(
        askOfferPermissions(
          context,
          requestNotifications: () =>
              ref.read(pushRegistrarProvider).askAfterSignIn(),
        ),
      );
    });
  }

  /// Crash recovery: on entry, ask the backend for an in-flight trip and rejoin
  /// it. Best-effort: a failure here must not block the home.
  ///
  /// Also runs on every resume, which is exactly when a driver taps Accept
  /// on an offer that arrived in the background. The session notifier
  /// decides whether the answer still applies, so a stale "no active trip"
  /// can no longer clear an accept that started after it was asked.
  Future<void> _checkForActiveTrip() async {
    try {
      final session = ref.read(tripSessionNotifierProvider.notifier);
      final trip = await session.reconcileWithServer();
      if (!mounted) return;
      if (trip == null) {
        // A completed cash trip not yet confirmed: back to its summary.
        if (await session.recoverPendingCash() && mounted) context.go('/ride');
        return;
      }
      AppLogger.i(
        'Active trip detected: id=${trip.id}, status=${trip.status.name}. Rejoining /ride...',
      );
      session.resumeActiveTrip(trip);
      // 1 Dec: after a restart mid-trip the location socket was never reopened,
      // so the server lost the car: no live position or ETA for the rider.
      // Going online again reopens it (a no-op when it is already open).
      unawaited(ref.read(availabilityNotifierProvider.notifier).goOnline());
      context.go('/ride');
    } catch (e, st) {
      AppLogger.w('Failed checking for active trip: $e\n$st');
    }
  }

  /// Both channels go through [RideOfferCoordinator].
  ///
  /// Dispatch announces every offer twice -- a `ride_request` frame on this
  /// socket and an FCM push to the same driver -- so that a backgrounded or
  /// terminated app still hears about it. The socket is still the only
  /// channel that can PRESENT an offer: the push carries `{trip_id, type}`
  /// and `GET /ride/trip/<id>/` refuses a driver who is not yet assigned.
  void _subscribeToRideRequests() {
    _rideRequestSub?.cancel();
    _offerSub?.cancel();
    _expiredOfferSub?.cancel();

    final coordinator = ref.read(rideOfferCoordinatorProvider);
    final notifier = ref.read(availabilityNotifierProvider.notifier);

    _rideRequestSub = notifier.rideRequests.listen((event) {
      final tripId = event.tripId;
      if (tripId == null) return;
      coordinator.onSocketOffer(tripId, event.payload);
    });

    // Round 16: another driver took it, or the rider cancelled: the card
    // closes and the notification stops ringing.
    _offerGoneSub?.cancel();
    _offerGoneSub = notifier.offersGone.listen((tripId) {
      coordinator.markSettled(tripId);
      final sheet = _offerSheetCtx;
      if (!mounted || !_showingRideModal || _offerOnScreen != tripId) return;
      _onScreenAccept.cardClosed();
      _showingRideModal = false;
      if (sheet != null && sheet.mounted) closeOwnRoute(sheet);
      _snack(sgL10n(context).homeOfferGone);
    });

    _acceptRequestSub?.cancel();
    _acceptRequestSub = coordinator.acceptRequests.listen((tripId) {
      if (!mounted) return;
      if (_showingRideModal && _onScreenAccept.request(tripId)) return;
      final pending = coordinator.pendingOffer;
      if (pending != null && pending.tripId == tripId && !_showingRideModal) {
        _acceptFromNotification(pending);
      }
    });
    _offerSub = coordinator.offers.listen((offer) {
      if (!mounted || _showingRideModal) return;
      if (offer.acceptNow) {
        _acceptFromNotification(offer);
        return;
      }
      _showIncomingRideModal(offer);
    });

    _expiredOfferSub = coordinator.expiredOffers.listen((tripId) {
      if (!mounted) return;
      // A push said a ride was coming and the socket never described it: a
      // later wave took it, or the rider cancelled.
      _snack(sgL10n(context).homeOfferGone);
    });

    // The terminated-app path: main() read the launch notification before any
    // screen existed. A retained offer is shown as soon as there is
    // somewhere to show it.
    final pending = coordinator.pendingOffer;
    if (pending != null && !_showingRideModal) {
      if (pending.acceptNow) {
        _acceptFromNotification(pending);
      } else {
        _showIncomingRideModal(pending);
      }
    }
  }

  /// Accept was pressed on the notification: the same steps as the card's
  /// Accept (settle first, then hand the offer to the trip session).
  void _acceptFromNotification(PresentableOffer offer) {
    final coordinator = ref.read(rideOfferCoordinatorProvider);
    coordinator.markSettled(offer.tripId);
    _acceptRideRequest(DriverLocationRideRequest(offer.payload));
  }

  void _snack(String text) {
    showSgBanner(context, text);
  }

  void _showIncomingRideModal(PresentableOffer offer) {
    _showingRideModal = true;
    _offerOnScreen = offer.tripId;
    _onScreenAccept.cardShown(offer.tripId);
    final request = DriverLocationRideRequest(offer.payload);
    final coordinator = ref.read(rideOfferCoordinatorProvider);
    // The offer screen rings by itself; with the app in front the
    // notification's own ringing would double it.
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      coordinator.silenceNotification(offer.tripId);
    }

    // The root navigator, so the card covers the tab bar as well.
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      enableDrag: false,
      // A ride is lost only by the driver's own choice. While the sheet is
      // still sliding in -- which is what a resume looks like, because an
      // offer that arrived in the background had no frames to animate in --
      // the barrier covers the lower screen where Accept is about to be,
      // and a tap there dismissed the offer silently.
      isDismissible: false,
      // Full width on a tablet too; the offer centres its own 480 card.
      constraints: const BoxConstraints(maxWidth: double.infinity),
      backgroundColor: SgColors.bg000,
      builder: (modalCtx) {
        _offerSheetCtx = modalCtx;
        // The card's Accept steps, for Accept pressed on the notification.
        // Run after a frame: the sheet cannot be popped while it builds.
        _onScreenAccept.cardBuilt(offer.tripId, () {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!modalCtx.mounted || !_showingRideModal) return;
            _onScreenAccept.cardClosed();
            closeOwnRoute(modalCtx);
            _showingRideModal = false;
            coordinator.markSettled(offer.tripId);
            _acceptRideRequest(request);
          });
          WidgetsBinding.instance.scheduleFrame();
        });
        return MapFirstStatusBar(
          child: SizedBox(
            height: MediaQuery.sizeOf(modalCtx).height,
            child: IncomingOfferCard(
              payload: offer.payload,
              commissionRate: commissionRateLabel(
                ref.read(earningsNotifierProvider).summary?.commissionPercent,
                mixed: ref
                    .read(earningsNotifierProvider)
                    .summary
                    ?.commissionPercentMixed,
              ),
              topAction: const TripSosButton(size: 48),
              onAccept: () {
                _onScreenAccept.cardClosed();
                closeOwnRoute(modalCtx);
                _showingRideModal = false;
                // Settle BEFORE accepting. A second wave's push or socket frame
                // for this trip can land while the accept is in flight, and
                // without this the card could come back up over the ride screen.
                coordinator.markSettled(offer.tripId);
                _acceptRideRequest(request);
              },
              onDecline: () {
                closeOwnRoute(modalCtx);
                _showingRideModal = false;
                coordinator.markSettled(offer.tripId);
                _snack(sgL10n(context).homeOfferDeclined);
              },
              onExpired: () {
                closeOwnRoute(modalCtx);
                _showingRideModal = false;
                coordinator.markSettled(offer.tripId);
              },
            ),
          ),
        );
      },
    ).then((_) {
      _offerSheetCtx = null;
      _onScreenAccept.cardClosed();
      _showingRideModal = false;
      _offerSheetClosedAt = DateTime.now();
      // Home went away under the sheet (a redirect or rebuild during
      // resume): the driver did not choose anything, so the offer stays
      // pending and the next Home presents it again.
      if (!mounted) {
        if (coordinator.pendingOffer?.tripId == offer.tripId) {
          AppLogger.i(
            'Offer ${offer.tripId} closed by navigation; kept for re-display',
          );
        }
        return;
      }
      // Dismissed with the back button: the driver has seen and ignored it,
      // so it must not be re-presented by the other channel.
      coordinator.markSettled(offer.tripId);
    });
  }

  void _acceptRideRequest(DriverLocationRideRequest event) {
    // Hand the offer to the trip session (opens the trip socket + sends accept)
    // and move into the full-screen ride lifecycle.
    ref.read(tripSessionNotifierProvider.notifier).acceptFromRequest(event);
    context.go('/ride');
  }

  @override
  void dispose() {
    _clock?.cancel();
    _rideRequestSub?.cancel();
    _acceptRequestSub?.cancel();
    _offerSub?.cancel();
    _expiredOfferSub?.cancel();
    _offerGoneSub?.cancel();
    // Home is going while its offer sheet is up (a rebuild on resume). The
    // sheet goes with it; the offer stays pending, and the Home that replaces
    // this one presents it again. Left up, it was a second sheet for the same
    // offer, stranded on "Offer expired" (round 16).
    final sheet = _offerSheetCtx;
    if (sheet != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => closeOwnRoute(sheet));
    }
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Re-run the pre-flight when returning from system settings: the user may
    // have just enabled GPS or granted permission.
    if (state != AppLifecycleState.resumed || !mounted) return;
    final locationState = ref.read(locationNotifierProvider);
    if (locationState is LocationStateServiceDisabled ||
        (locationState is LocationStatePermissionDenied &&
            locationState.permanent)) {
      ref.read(locationNotifierProvider.notifier).retry();
    } else if (locationState is LocationStateTracking) {
      ref.read(locationNotifierProvider.notifier).refreshPermissions();
    }
    _checkForActiveTrip();
    ref.invalidate(driverEarningsPeriodProvider);
    // An offer that arrived while the app was away, opened from the launcher
    // rather than from its notification, is still live: show it.
    final coordinator = ref.read(rideOfferCoordinatorProvider);
    unawaited(coordinator.restoreLiveOffers());
    final onScreen = _offerOnScreen;
    if (_showingRideModal && onScreen != null) {
      coordinator.silenceNotification(onScreen);
    }
  }

  /// Going online with location only while the app is open: once, say why the
  /// app wants it in the background too (Play's prominent disclosure), so the
  /// driver's position keeps updating on a trip with the screen locked. The
  /// banner on Home stays for a driver who says "Not now".
  void _explainBackgroundLocationOnFirstOnline(
    AvailabilityState? previous,
    AvailabilityState next,
  ) {
    if (next is! AvailabilityStateOnline ||
        previous is AvailabilityStateOnline) {
      return;
    }
    if (!mounted || LocalStorageService.bgLocationExplained()) return;
    if (ref.read(locationNotifierProvider.notifier).hasBackgroundAccess) return;
    unawaited(LocalStorageService.setBgLocationExplained());
    BackgroundLocationDisclosureScreen.show(context);
  }

  void _recenter() {
    final position = ref.read(driverPositionProvider);
    if (position == null) {
      // No fix yet: the usual reason is that location was never allowed.
      unawaited(_askForLocation());
      return;
    }
    if (!_mapReady) return;
    setState(() => _followDriver = true);
    _mapController?.moveTo(position, zoom: kDefaultMapZoom);
  }

  /// Asks for location permission; when it is blocked for good, opens the app's
  /// settings page instead (the system will not show the prompt again).
  Future<void> _askForLocation() async {
    final notifier = ref.read(locationNotifierProvider.notifier);
    final permission = await notifier.ensurePermission();
    if (permission == LocationPermission.deniedForever) {
      await notifier.openAppSettings();
    }
  }

  @override
  Widget build(BuildContext context) {
    final locationState = ref.watch(locationNotifierProvider);
    final availability = ref.watch(availabilityNotifierProvider);
    final profileState = ref.watch(driverProfileNotifierProvider);
    final hasNetwork = ref.watch(isOnlineNetworkProvider);
    final position = ref.watch(driverPositionProvider);
    final earningsState = ref.watch(earningsNotifierProvider);
    final summary = earningsState.summary;
    // The summary names its currency from backend #186; until then the
    // balance does. Either way the market's is the last resort, never a dot.
    final currency =
        summary?.currency ?? earningsState.withdrawalBalance?.currency;

    final todayPeriod = ref.watch(driverEarningsPeriodProvider('today'));

    _listenForSideEffects();

    // Loading the requirements tells the router (and this screen) about a pause.
    ref.watch(requirementsProvider);
    ref.watch(driverPausedProvider);
    final engaged = availability.isEngaged;
    // Just after launch the profile and the location are still loading, and a
    // tap then did nothing: the button says so and waits.
    final gettingReady =
        !engaged &&
        goOnlineGettingReady(
          profileState,
          locationState,
          preflight: ref.watch(goOnlinePreflightProvider),
        );
    final canStart =
        hasNetwork &&
        !gettingReady &&
        availability is! AvailabilityStateGoingOffline &&
        locationState is! LocationStateServiceDisabled &&
        locationState is! LocationStatePermissionDenied;
    final fleet = ref.watch(fleetShiftProvider).asData?.value;
    final onFleet = fleet?.engaged ?? false;
    final blocker = engaged
        ? null
        : _blocker(profileState, locationState, onFleet: onFleet);
    final heading = switch (locationState) {
      LocationStateTracking(:final heading) => heading,
      _ => null,
    };
    final weakSignal = switch (locationState) {
      LocationStateTracking(:final weakSignal) => weakSignal,
      _ => false,
    };

    final l = sgL10n(context);
    return Scaffold(
      backgroundColor: SgColors.bg000,
      body: DriverHomeView(
        map: DriverMap(
          position: position,
          onMapCreated: (c) {
            _mapController = c;
            _mapReady = true;
            // A fix that landed before the map was ready never moved the
            // camera (the listener skips until ready): centre on it now.
            final here = ref.read(driverPositionProvider);
            if (here != null && _followDriver) c.moveTo(here);
          },
          onCameraMove: (camera) {
            if (camera.byGesture && _followDriver && mounted) {
              setState(() => _followDriver = false);
            }
          },
          heading: heading,
          weakSignal: weakSignal,
          pulsing: engaged,
        ),
        online: engaged,
        statusLabel: switch (availability) {
          AvailabilityStateOnline() => l.statusOnline,
          AvailabilityStateGoingOnline() => l.statusGoingOnline,
          AvailabilityStateReconnecting() => l.statusReconnecting,
          AvailabilityStateGoingOffline() => l.statusGoingOffline,
          _ => l.statusOffline,
        },
        busy: availability is AvailabilityStateGoingOffline,
        gettingReady: gettingReady,
        // Net with commission beside it; gross only from an older API.
        // The Earnings tab's own "You earned" (tips included), so the two
        // screens never disagree.
        earnings: switch (homeTodayFigure(todayPeriod, summary)) {
          null => null,
          final v => sgMoney(
            v,
            currency: todayPeriod.value?['currency']?.toString() ?? currency,
            whole: false,
          ),
        },
        commission:
            summary?.todayNet == null || summary?.todayCommission == null
            ? null
            : sgMoney(
                summary!.todayCommission,
                currency: currency,
                whole: false,
              ),
        trips: summary?.todayTrips,
        earningsFailed: summary == null && earningsState.summaryFailed,
        onRetryEarnings: () =>
            ref.read(earningsNotifierProvider.notifier).loadInitialData(),
        onlineFor: switch (availability) {
          AvailabilityStateOnline(:final since) => DateTime.now().difference(
            since,
          ),
          _ => null,
        },
        blocker: blocker,
        shiftCard: onFleet
            ? ShiftCard(
                state: fleet!,
                onStart: () => context.push('/shift/start'),
                onEnd: () => _endShift(engaged),
              )
            : null,
        notices: [
          const PayoutSetupBanner(),
          if (availability is AvailabilityStateReconnecting)
            HomeNotice(l.homeNoticeReconnecting),
          if (weakSignal) HomeNotice(l.homeNoticeWeakGps),
          if (availability.isOnline &&
              locationState is LocationStateTracking &&
              !locationState.hasBackgroundAccess)
            const LimitedBackgroundBanner(),
          if (position == null && blocker == null && !engaged)
            // Once the platform gave up (25 s with no fix, or a stream error)
            // say so and offer a retry instead of "Finding..." forever.
            locationState is LocationStateError
                ? HomeNotice(
                    l.homeNoticeLocationUnavailable,
                    actionLabel: l.homeNoticeLocationRetry,
                    onAction: () =>
                        ref.read(locationNotifierProvider.notifier).retry(),
                  )
                : HomeNotice(l.homeNoticeFindingLocation),
        ],
        onMenu: _showMenu,
        onSafety: () => context.push('/safety'),
        onInbox: () => context.push('/notifications'),
        unread: ref.watch(unreadNotificationsCountProvider),
        onEarnings: () => context.go('/earnings'),
        onGoOnline: canStart ? () => _toggle(availability) : null,
        onGoOffline: () => _toggle(availability),
        mapButton: SgMapButton(
          icon: SgIcons.pin,
          label: l.homeCentreOnMe,
          onTap: _recenter,
        ),
      ),
    );
  }

  void _toggle(AvailabilityState availability) {
    final closedAt = _offerSheetClosedAt;
    if (availability.isEngaged &&
        closedAt != null &&
        DateTime.now().difference(closedAt) < _offlineTapGuard) {
      AppLogger.i('Go offline ignored: the offer sheet has just closed');
      return;
    }
    final notifier = ref.read(availabilityNotifierProvider.notifier);
    if (availability is AvailabilityStateBlocked ||
        availability is AvailabilityStateError) {
      notifier.acknowledge();
    }
    notifier.toggle();
  }

  /// What stops the driver going online right now, with the action that
  /// fixes it. Mirrors the checks goOnline() makes, so the button never
  /// invites a tap that is certain to be refused.
  HomeBlocker? _blocker(
    ProfileState profileState,
    LocationState location, {
    bool onFleet = false,
  }) {
    final l = sgL10n(context);
    if (ref.read(driverPausedProvider) != null) {
      return HomeBlocker(
        title: l.pausedTitle,
        body: l.pausedBlockerBody,
        actionLabel: l.pausedSeeWhy,
        onAction: () => context.go('/paused'),
      );
    }
    if (profileState is ProfileStateLoaded) {
      final profile = profileState.profile;
      if (!profile.approved && !profile.dispatchEligible) {
        return HomeBlocker(
          title: l.blockerVerifyTitle,
          body: l.blockerVerifyBody,
          actionLabel: l.blockerVerifyAction,
          onAction: () => context.push('/onboarding/ready'),
        );
      }
      final hasVehicle =
          profile.activeVehicle != null || profile.activeVehicleDetails != null;
      if (!hasVehicle && onFleet) {
        // The shift card on this screen already has the Start shift button.
        final planned = ref.read(fleetShiftProvider).value?.plannedShift;
        return HomeBlocker(
          title: planned == null ? l.shiftNoneTitle : l.shiftBlockerTitle,
          body: planned == null ? l.shiftNoneBody : l.shiftBlockerBody,
        );
      }
      if (!hasVehicle) {
        return HomeBlocker(
          title: l.blockerVehicleTitle,
          body: l.blockerVehicleBody,
          actionLabel: l.blockerVehicleAction,
          onAction: () => context.push('/vehicle/add'),
        );
      }
    }
    final notifier = ref.read(locationNotifierProvider.notifier);
    return switch (location) {
      LocationStateServiceDisabled() => HomeBlocker(
        title: l.blockerLocationOffTitle,
        body: l.blockerLocationOffBody,
        actionLabel: l.blockerLocationOffAction,
        onAction: notifier.openLocationSettings,
      ),
      LocationStatePermissionDenied(:final permanent) => HomeBlocker(
        title: l.blockerLocationAccessTitle,
        body: permanent
            ? l.blockerLocationBlockedBody
            : l.blockerLocationNeededBody,
        actionLabel: permanent ? l.blockerOpenSettings : l.blockerAllowLocation,
        onAction: permanent ? notifier.openAppSettings : notifier.retry,
      ),
      _ => null,
    };
  }

  /// End shift needs the driver offline first; then the end form opens.
  void _endShift(bool online) {
    if (online) {
      showSgBanner(context, sgL10n(context).shiftGoOfflineFirst);
      return;
    }
    context.push('/shift/end');
  }

  void _showMenu() {
    // Notifications are the bell on Home now, not a menu row.
    final l = sgL10n(context);
    final unread = ref.read(unreadNotificationsCountProvider);
    final items = <(String, String, String?)>[
      (l.homeMessages, '/notifications', unread > 0 ? '$unread' : null),
      (l.menuProfile, '/profile', null),
      if (ref.read(fleetShiftProvider).asData?.value.engaged ?? false)
        (l.menuShift, '/shift', null),
      (l.menuVehicle, '/vehicle', null),
      (l.menuDocuments, '/documents', null),
      (l.menuRewards, '/incentives', null),
      (l.menuReferDriver, '/refer', null),
      (l.commonSafety, '/safety', null),
      (l.menuHelp, '/support', null),
    ];
    final profile = switch (ref.read(driverProfileNotifierProvider)) {
      ProfileStateLoaded(:final profile) => profile,
      _ => null,
    };
    final name = profile?.user?.fullName?.trim();
    final vehicle = profile?.activeVehicleDetails;
    final facts = [
      if ((profile?.ratings ?? 0) > 0) profile!.ratings!.toStringAsFixed(1),
      if (vehicle != null)
        [
          '${vehicle['brand'] ?? ''} ${vehicle['model'] ?? ''}'.trim(),
          '${vehicle['vehicle_number'] ?? ''}'.trim(),
        ].where((s) => s.isNotEmpty).join(' - '),
    ].where((s) => s.isNotEmpty).join(' \u00b7 ');
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetCtx) => SgSheetSurface(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: SgSpace.s3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name == null || name.isEmpty
                          ? l.menuDriverFallback
                          : name,
                      style: SgText.title,
                    ),
                    if (facts.isNotEmpty) Text(facts, style: SgText.caption),
                  ],
                ),
              ),
              for (final item in items)
                InkWell(
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    context.push(item.$2);
                  },
                  child: SizedBox(
                    height: 56,
                    child: Row(
                      children: [
                        Expanded(child: Text(item.$1, style: SgText.bodyLg)),
                        if (item.$3 != null)
                          Text(
                            item.$3!,
                            style: SgText.body.copyWith(
                              color: SgColors.goldText,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Keeps the camera on the driver and surfaces availability messages.
  void _listenForSideEffects() {
    ref.listen<LatLng?>(driverPositionProvider, (previous, next) {
      if (next == null || !_followDriver || !_mapReady) return;
      _mapController?.moveTo(next);
    });

    ref.listen<AvailabilityState>(availabilityNotifierProvider, (
      previous,
      next,
    ) {
      _explainBackgroundLocationOnFirstOnline(previous, next);
      final message = next.messageOrNull;
      if (message == null || !mounted) return;
      showSgBanner(context, message);
    });
  }
}
