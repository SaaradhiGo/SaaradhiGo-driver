import '../features/board_notice/board_notice_screen.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/presentation/login_mobile_screen.dart';
import '../features/auth/presentation/otp_verification_screen.dart';
import '../features/auth/presentation/providers/auth_notifier.dart';
import '../features/auth/presentation/providers/auth_state.dart';
import '../features/auth/presentation/signup_details_screen.dart';
import '../features/dashboard/presentation/driver_dashboard_screen.dart';
import '../features/earnings/presentation/screens/driver_earnings_tab.dart';
import '../features/earnings/presentation/screens/earnings_dashboard_screen.dart';
import '../features/earnings/presentation/screens/earnings_history_screen.dart';
import '../features/earnings/presentation/screens/toll_claim_screen.dart';
import '../features/dashboard/presentation/screens/trip_history_screen.dart';
import '../features/trip_history/presentation/screens/trip_details_screen.dart';
import '../features/onboarding/presentation/screens/onboarding_licence_screen.dart';
import '../features/onboarding/presentation/screens/onboarding_personal_screen.dart';
import '../features/onboarding/presentation/screens/onboarding_photo_bank_screen.dart';
import '../features/onboarding/presentation/screens/onboarding_vehicle_screen.dart';
import '../features/onboarding/presentation/screens/verification_status_screen.dart';
import '../features/documents/presentation/screens/documents_screen.dart';
import '../features/incentives/presentation/screens/elite_partner_screen.dart';
import '../features/incentives/presentation/screens/incentives_rewards_screen.dart';
import '../features/referrals/presentation/screens/referral_screen.dart';
import '../features/notifications/presentation/screens/notification_preferences_screen.dart';
import '../features/notifications/presentation/screens/notifications_screen.dart';
import '../features/profile/presentation/providers/profile_providers.dart';
import '../features/profile/presentation/screens/driver_profile_screen.dart';
import '../features/splash/presentation/splash_screen.dart';
import '../features/fleet/shift_form_screen.dart';
import '../features/fleet/shift_screen.dart';
import '../features/vehicle/presentation/screens/vehicle_info_screen.dart';
import '../features/support/presentation/screens/emergency_contacts_screen.dart';
import '../features/support/presentation/screens/help_support_screen.dart';
import '../features/support/presentation/screens/report_incident_screen.dart';
import '../features/support/presentation/screens/safety_center_screen.dart';
import '../features/support/presentation/screens/support_ticket_detail_screen.dart';
import '../features/support/presentation/screens/trip_chat_screen.dart';
import '../features/trip/presentation/providers/trip_providers.dart';
import '../features/trip/presentation/screens/trip_flow_screen.dart';
import '../features/requirements/get_ready_screen.dart';
import '../features/requirements/requirement_forms.dart';
import '../features/about/about_screen.dart';
import '../features/profile/delete/delete_account.dart';
import '../features/requirements/paused_screen.dart';
import '../features/requirements/requirements_api.dart';
import '../features/requirements/setup_steps.dart';
import '../shared/widgets/main_shell_screen.dart';
import 'page_not_found_screen.dart';

enum AppRoute { splash, login, otp, home, ride }

/// Onboarding pages an approved driver may still open: one setup step from
/// Profile > Edit, and the Telangana Board notice (the Home prompt and the
/// Profile row both push it). Every other onboarding page sends them Home.
bool isOnboardingPageForApprovedDriver(String path) =>
    path.startsWith('/onboarding/step/') || path == '/onboarding/board-notice';

/// A signed-in driver whose account has no usable name or email yet.
bool _owesDetails(AuthAuthenticated s) {
  final u = s.user;
  return u == null ? s.created : owesSignupDetails(u.fullName, u.email);
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: '/splash',
    debugLogDiagnostics: true,
    redirect: (context, state) {
      // We read the auth state synchronously here.
      // We do NOT use ref.watch inside this provider because we don't want to recreate GoRouter.
      // Instead, we use a refreshListenable or ref.listen (see below).
      final authState = ref.read(authNotifierProvider);

      final isGoingToLogin = state.uri.path == '/login';
      final isGoingToSplash = state.uri.path == '/splash';
      final isGoingToOtp = state.uri.path == '/otp';
      final isGoingToVerificationStatus =
          state.uri.path == '/verification-status';
      final isOnboarding = state.uri.path.startsWith('/onboarding');
      final isGoingToDetails = state.uri.path == '/signup-details';

      if (authState is AuthUnknown) {
        return !isGoingToSplash ? '/splash' : null;
      } else if (authState is AuthUnauthenticated ||
          authState is AuthRequestingOtp) {
        return !isGoingToLogin ? '/login' : null;
      } else if (authState is AuthOtpSent) {
        return !isGoingToOtp
            ? Uri(
                path: '/otp',
                queryParameters: {
                  'phone': authState.phoneNumber,
                  if (authState.signUp) 'signup': '1',
                },
              ).toString()
            : null;
      } else if (authState is AuthAccountNotFound) {
        // Stay on the code screen, which asks whether to sign up.
        return !isGoingToOtp
            ? Uri(
                path: '/otp',
                queryParameters: {'phone': authState.phoneNumber},
              ).toString()
            : null;
      } else if (authState is AuthVerifyingOtp) {
        return !isGoingToOtp
            ? Uri(
                path: '/otp',
                queryParameters: {'phone': authState.phoneNumber},
              ).toString()
            : null;
      } else if (authState is AuthAuthenticated) {
        // ActiveRideGuard: if an active non-terminal trip is underway, lock navigation
        // to the ride lifecycle, allowing only permitted in-ride flows (chat, safety, SOS, support).
        final tripSession = ref.read(tripSessionNotifierProvider);
        if (tripSession.isActive) {
          final currentPath = state.uri.path;
          final isAllowedUnderRide =
              currentPath == '/ride' ||
              currentPath.startsWith('/trip-chat') ||
              currentPath.startsWith('/safety') ||
              currentPath.startsWith('/emergency-contacts') ||
              currentPath.startsWith('/report-incident') ||
              currentPath.startsWith('/support');
          if (!isAllowedUnderRide) {
            return '/ride';
          }
        }

        final profileState = ref.read(driverProfileNotifierProvider);
        return profileState.maybeMap(
          initial: (_) {
            Future.microtask(
              () => ref
                  .read(driverProfileNotifierProvider.notifier)
                  .fetchProfile(),
            );
            return !isGoingToSplash ? '/splash' : null;
          },
          loading: (_) => null,
          error: (err) {
            debugPrint('Router Profile Error: ${err.message}');
            // A driver the login just created owes the sign-up details, then
            // starts at onboarding step 1.
            final owes = authState.created && _owesDetails(authState);
            if (owes) return isGoingToDetails ? null : '/signup-details';
            if (isGoingToDetails) return '/onboarding/ready';
            return authState.created && !isOnboarding
                ? '/onboarding/ready'
                : null;
          },
          loaded: (s) {
            final profile = s.profile;
            final path = state.uri.path;
            // 15 Nov: the old India-only wizard is retired; its links land on
            // the server checklist, which asks each market for its own items.
            if (path == '/onboarding/photo-bank') {
              return '/onboarding/step/payouts';
            }
            // A paused driver never reaches Home (where Go online lives).
            final paused = ref.read(driverPausedProvider) != null;
            if (paused && (path == '/' || path == '/onboarding/ready')) {
              return '/paused';
            }
            if (!paused && path == '/paused') return '/';

            // 1. If the backend says this driver may operate, they belong on
            // the home screen.
            //
            // `dispatchEligible` rather than `approved`: the server decides
            // eligibility at its dispatch gates, and for a QA test driver
            // with simulated eligibility those gates say yes while `approved`
            // correctly stays false. Reading `approved` here sent such a
            // driver to the onboarding wizard the server had already let
            // past. `approved` is still honoured on its own so a backend
            // that does not send the new field behaves exactly as before.
            if (profile.approved || profile.dispatchEligible) {
              // 13 Nov: Profile > Edit opens one setup step (/onboarding/step/<key>) for an
              // approved driver too; only the rest of the wizard sends them home.
              if (isGoingToDetails) return '/';
              final editingAStep = isOnboardingPageForApprovedDriver(
                state.uri.path,
              );
              return (isGoingToLogin ||
                      isGoingToSplash ||
                      isGoingToOtp ||
                      isGoingToVerificationStatus ||
                      (isOnboarding && !editingAStep))
                  ? '/'
                  : null;
            }

            // 1b. Signed up but the name or email was never saved (the app was
            // closed after the code): ask for them before onboarding.
            if (_owesDetails(authState)) {
              return isGoingToDetails ? null : '/signup-details';
            }

            // 2. Not approved yet: the server's checklist (/onboarding/ready)
            // for every market; the old wizard's screens send there too.
            const legacy = {
              '/onboarding/personal',
              '/onboarding/vehicle',
              '/onboarding/licence',
              '/verification-status',
            };
            if (legacy.contains(path)) return '/onboarding/ready';
            if (isOnboarding ||
                path == '/profile/delete' ||
                path == '/paused' ||
                path.startsWith('/support')) {
              return null;
            }
            return '/onboarding/ready';
          },
          orElse: () => null,
        );
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        name: AppRoute.splash.name,
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: '/login',
        name: AppRoute.login.name,
        builder: (context, state) => const LoginMobileScreen(),
      ),
      GoRoute(
        path: '/signup-details',
        builder: (context, state) => const SignupDetailsScreen(),
      ),
      GoRoute(
        path: '/otp',
        name: AppRoute.otp.name,
        builder: (context, state) {
          final phone = state.uri.queryParameters['phone'] ?? '';
          return OtpVerificationScreen(
            phoneNumber: phone,
            signUp: state.uri.queryParameters['signup'] == '1',
          );
        },
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return MainShellScreen(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/',
                name: AppRoute.home.name,
                builder: (context, state) => const DriverDashboardScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/earnings',
                builder: (context, state) => const DriverEarningsTab(),
                routes: [
                  // The full earnings screen: settlements, payouts and the
                  // existing withdrawal flow.
                  GoRoute(
                    path: 'history',
                    builder: (context, state) => const EarningsHistoryScreen(),
                  ),
                  GoRoute(
                    path: 'all',
                    builder: (context, state) =>
                        const EarningsDashboardScreen(),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/history',
                builder: (context, state) => const TripHistoryScreen(),
                routes: [
                  GoRoute(
                    path: 'trip/:id',
                    builder: (context, state) {
                      final tripId =
                          int.tryParse(state.pathParameters['id'] ?? '') ?? 0;
                      return TripDetailsScreen(tripId: tripId);
                    },
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/documents',
                builder: (context, state) => const DocumentsScreen(),
              ),
            ],
          ),
        ],
      ),
      // Step 3 (29 Nov): a toll not in the fare, claimed within 48 h. Outside
      // the tab shell: Trips pushes it too, and a tab route pushed from
      // another tab is a blank page.
      GoRoute(
        path: '/earnings/toll-claim',
        builder: (context, state) => TollClaimScreen(
          tripId: int.tryParse(state.uri.queryParameters['trip'] ?? '') ?? 0,
          tripRef: state.uri.queryParameters['ref'],
        ),
      ),
      GoRoute(
        path: '/onboarding/personal',
        builder: (context, state) => const OnboardingPersonalScreen(),
      ),
      GoRoute(
        path: '/onboarding/photo-bank',
        builder: (context, state) => const OnboardingPhotoBankScreen(),
      ),
      GoRoute(
        path: '/onboarding/vehicle',
        builder: (context, state) => const OnboardingVehicleScreen(),
      ),
      GoRoute(
        path: '/onboarding/licence',
        builder: (context, state) => const OnboardingLicenceScreen(),
      ),
      GoRoute(
        path: '/verification-status',
        builder: (context, state) => const VerificationStatusScreen(),
      ),
      // What the driver's market asks for (10 Nov), and one screen per section.
      GoRoute(
        path: '/onboarding/ready',
        builder: (context, state) => const GetReadyScreen(),
      ),
      GoRoute(
        path: '/paused',
        builder: (context, state) => const PausedScreen(),
      ),
      GoRoute(
        path: '/onboarding/board-notice',
        builder: (context, state) => const BoardNoticeScreen(),
      ),
      GoRoute(
        path: '/onboarding/step/:key',
        builder: (context, state) =>
            SetupStepScreen(stepKey: state.pathParameters['key'] ?? ''),
      ),
      GoRoute(
        path: '/onboarding/req/personal',
        builder: (context, state) => const PersonalReqScreen(),
      ),
      GoRoute(
        path: '/onboarding/req/identity',
        builder: (context, state) => const IdentityReqScreen(),
      ),
      GoRoute(
        path: '/onboarding/req/vehicle',
        builder: (context, state) => const VehicleReqScreen(),
      ),
      GoRoute(
        path: '/onboarding/req/payouts',
        builder: (context, state) => const PayoutsReqScreen(),
      ),
      // Full-screen ride lifecycle, deliberately OUTSIDE the tab shell: an
      // active trip owns the whole screen. A single route renders the correct
      // state screen from TripSessionState (see TripFlowScreen).
      GoRoute(
        path: '/ride',
        name: AppRoute.ride.name,
        builder: (context, state) => const TripFlowScreen(),
      ),
      // Support, Safety & Comms — also OUTSIDE the tab shell so these flows
      // open over the shell (and over the active trip) as full screens.
      GoRoute(
        path: '/trip-chat/:tripId',
        builder: (context, state) {
          final tripId =
              int.tryParse(state.pathParameters['tripId'] ?? '') ?? 0;
          // Read-only unless this is the trip being driven now.
          return Consumer(
            builder: (context, ref, _) {
              final session = ref.watch(tripSessionNotifierProvider);
              return TripChatScreen(
                tripId: tripId,
                riderName: state.uri.queryParameters['riderName'],
                booker: state.uri.queryParameters['booker'] == '1',
                readOnly: !(session.isActive && session.trip?.id == tripId),
              );
            },
          );
        },
      ),
      GoRoute(
        path: '/safety',
        builder: (context, state) => const SafetyCenterScreen(),
      ),
      GoRoute(
        path: '/emergency-contacts',
        builder: (context, state) => const EmergencyContactsScreen(),
      ),
      GoRoute(
        path: '/report-incident',
        builder: (context, state) => const ReportIncidentScreen(),
      ),
      GoRoute(
        path: '/support',
        builder: (context, state) => const HelpSupportScreen(),
      ),
      GoRoute(
        path: '/support/ticket/:ticketId',
        builder: (context, state) {
          final ticketId =
              int.tryParse(state.pathParameters['ticketId'] ?? '') ?? 0;
          return SupportTicketDetailScreen(ticketId: ticketId);
        },
      ),
      // Profile left the tab bar (Documents took its place); the menu opens it.
      GoRoute(
        path: '/profile',
        builder: (context, state) => const DriverProfileScreen(),
      ),
      GoRoute(
        path: '/vehicle',
        builder: (context, state) => const VehicleInfoScreen(),
      ),
      GoRoute(
        path: '/vehicle/add',
        builder: (context, state) => const AddVehicleGate(),
      ),
      GoRoute(path: '/shift', builder: (context, state) => const ShiftScreen()),
      GoRoute(
        path: '/shift/start',
        builder: (context, state) => const ShiftFormScreen(end: false),
      ),
      GoRoute(
        path: '/shift/end',
        builder: (context, state) => const ShiftFormScreen(end: true),
      ),
      GoRoute(
        path: '/notifications',
        builder: (context, state) => const NotificationsScreen(),
      ),
      GoRoute(
        path: '/notification-preferences',
        builder: (context, state) => const NotificationPreferencesScreen(),
      ),
      GoRoute(
        path: '/incentives',
        builder: (context, state) => const IncentivesRewardsScreen(),
      ),
      GoRoute(
        path: '/refer',
        builder: (context, state) => const DriverReferralScreen(),
      ),
      GoRoute(path: '/about', builder: (context, state) => const AboutScreen()),
      GoRoute(
        path: '/profile/delete',
        builder: (context, state) => const DeleteAccountScreen(),
      ),
      GoRoute(
        path: '/elite',
        builder: (context, state) => const ElitePartnerScreen(),
      ),
    ],
    errorBuilder: (context, state) =>
        PageNotFoundScreen(errorMessage: state.error?.toString()),
  );

  // When auth state changes, tell the router to re-evaluate the redirect logic.
  ref.listen(authNotifierProvider, (previous, next) {
    if (next is! AuthAuthenticated) {
      ref.read(driverPausedProvider.notifier).set(null);
    }
    router.refresh();
  });

  ref.listen(driverPausedProvider, (previous, next) {
    if ((previous == null) != (next == null)) router.refresh();
  });

  ref.listen(driverProfileNotifierProvider, (previous, next) {
    router.refresh();
  });

  ref.listen(tripSessionNotifierProvider, (previous, next) {
    if (previous?.isActive != next.isActive ||
        previous?.status != next.status) {
      router.refresh();
    }
  });

  return router;
});
