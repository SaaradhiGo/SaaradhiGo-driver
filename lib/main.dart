import 'dart:async';

import 'package:saaradhigo_driver/ui/sg_l10n.dart';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/network/environment_config.dart';
import 'core/market/market_config_store.dart';
import 'core/market/market_hosts.dart';
import 'core/market/market_providers.dart';
import 'features/dashboard/presentation/providers/dashboard_providers.dart';
import 'core/notifications/push_providers.dart';
import 'core/notifications/push_registrar.dart';
import 'core/utils/app_logger.dart';
import 'core/maps/map_style.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/appearance_controller.dart';
import 'core/theme/locale_controller.dart';
import 'l10n/app_localizations.dart';
import 'ui/sg_text.dart';
import 'features/auth/presentation/providers/auth_notifier.dart';
import 'features/auth/presentation/providers/auth_state.dart';
import 'core/session/session_root.dart';
import 'features/notifications/presentation/notification_host.dart';
import 'routing/app_router.dart';
import 'shared/widgets/app_connectivity_host.dart';
import 'shared/widgets/market_overlays.dart';
import 'ui/sg_layout.dart';
import 'ui/sg_tokens.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Load a local .env if the developer has one. This no longer throws when
  // there is none -- `.env` is not a bundled asset any more, so on a device
  // and in CI there is nothing to load and --dart-define supplies the values.
  await EnvironmentConfig.init();

  // Lock to portrait mode for mobile driver app
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  // Appearance (automatic / dark / light) and language, read before the
  // first frame so the app opens in the right theme and language. The system
  // bars follow the theme from SaaradhiGoDriverApp.build.
  await AppearanceController.restore();
  await LocaleController.restore();
  await loadSgMapStyles();

  // A release build that cannot say which server it talks to must not pretend
  // to work. EnvironmentConfig.misconfiguration is null for every debug build
  // and for a deliberate QA build (ALLOW_NON_PRODUCTION_HOST); it is non-null
  // only for a release binary compiled without a server, or one pointed at a
  // non-production host without that flag.
  //
  // Before this check existed the misconfiguration getter was dead code: a
  // store build with no --dart-define silently fell back to the dev API and
  // showed a driver a working app full of test data.
  final problem = EnvironmentConfig.misconfiguration;
  if (problem != null) {
    runApp(MisconfiguredApp(message: problem));
    return;
  }

  // Market config: the cached copy is read before the first frame (local,
  // fast); the fresh fetch is NOT awaited, so a slow or failed fetch never
  // delays start-up. Built-in defaults equal today's India behaviour.
  await MarketHosts.instance.restore();
  unawaited(MarketHosts.instance.fetch());
  await MarketConfigStore.instance.restoreCached();
  unawaited(MarketConfigStore.instance.refresh());

  // One container, so the push stack started here is the same one the widget
  // tree uses. Starting it before runApp matters for exactly one case: the
  // app launched by a notification tap from terminated. `getInitialMessage()`
  // hands that message over once, and it has to be read before the first
  // frame or it is lost -- the coordinator retains the offer until a screen
  // exists to show it.
  final container = ProviderContainer();
  await _startPushStack(container);

  runApp(
    SessionRoot<AuthState>(
      initial: container,
      create: () async {
        final fresh = ProviderContainer();
        await _startPushStack(fresh);
        return fresh;
      },
      session: authNotifierProvider,
      resetWhen: sessionEnded,
      child: const SaaradhiGoDriverApp(),
    ),
  );
}

/// A signed-in session ended (sign-out, or the server ended it): the next
/// session must start from an empty provider container.
@visibleForTesting
bool sessionEnded(AuthState? previous, AuthState next) =>
    previous is AuthAuthenticated && next is AuthUnauthenticated;

/// Ask for the notification permission (and register the token) on the
/// transition into a signed-in session, and at no other moment. A stored
/// session found at start-up is never prompted, but its current token is sent
/// (round 20: offers stopped reaching a phone whose token the server lacked).
@visibleForTesting
Future<void> askPushAfterSignIn(
  AuthState? previous,
  AuthState next,
  PushRegistrar registrar,
) async {
  // A real sign-in comes from a sign-in state. Unknown to authenticated is
  // the start-up check finding a stored session: no prompt then.
  final fromSignIn =
      previous != null &&
      previous is! AuthUnknown &&
      previous is! AuthAuthenticated;
  if (next is AuthAuthenticated && fromSignIn) {
    await registrar.askAfterSignIn();
  } else if (next is AuthAuthenticated && previous is! AuthAuthenticated) {
    await registrar.syncStoredSession();
  }
}

/// Bring up FCM, if this build has it. Never throws.
///
/// Push is the fallback channel for a ride offer -- the dispatch WebSocket
/// only reaches a running, connected app. A build without
/// `android/app/google-services.json` reports itself unavailable and the app
/// runs exactly as before, on the socket alone.
Future<void> _startPushStack(ProviderContainer container) async {
  try {
    final availability = await container
        .read(pushRegistrarProvider)
        .initialize();
    if (!availability.isAvailable) return;
    await container.read(rideOfferCoordinatorProvider).start();
  } catch (e) {
    // A driver must be able to start the app on a phone with broken or
    // absent Play Services.
    AppLogger.w('Push stack did not start: $e');
  }
}

class SaaradhiGoDriverApp extends ConsumerWidget {
  const SaaradhiGoDriverApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    final appearance = ref.watch(appearanceControllerProvider);
    final locale = ref.watch(localeControllerProvider);

    // Tokens and type are static getters (lib/ui/sg_tokens.dart, sg_text.dart):
    // point them at the active palette and language before anything below
    // builds. When either changes, every element is marked dirty so widgets
    // that read a token without depending on Theme repaint too -- without
    // losing any state (a trip in progress keeps its screen).
    SgColors.use(appearance.palette);
    SgText.useLanguage(locale.languageCode);
    // The size class and layout tokens follow the window on every change:
    // SgLayoutScope (below, in the MaterialApp builder) recomputes them.
    ref.listen(appearanceControllerProvider, (previous, next) {
      if (previous?.brightness != next.brightness) _rebuildAll(context);
    });
    ref.listen(localeControllerProvider, (previous, next) {
      if (previous != next) _rebuildAll(context);
      // So does the "you are online" notification, if the driver is on.
      if (previous != next && ref.exists(availabilityNotifierProvider)) {
        ref
            .read(availabilityNotifierProvider.notifier)
            .translateNotification(next);
      }
      // The account's language follows the app's (pushes, server texts).
      if (previous != next &&
          ref.read(authNotifierProvider) is AuthAuthenticated) {
        unawaited(ref.read(localeControllerProvider.notifier).syncToAccount());
      }
    });
    _applySystemBars(appearance.palette);

    // After sign-in, ask app-config about the signed-in driver's country.
    ref.listen(authNotifierProvider, (previous, next) {
      if (next is AuthAuthenticated && previous is! AuthAuthenticated) {
        unawaited(
          MarketConfigStore.instance.refreshForPhone(next.user?.phoneNumber),
        );
        // The notification permission is asked here, once the sign-in has
        // succeeded, and only then is the push token registered.
        unawaited(
          askPushAfterSignIn(previous, next, ref.read(pushRegistrarProvider)),
        );
        unawaited(ref.read(localeControllerProvider.notifier).syncToAccount());
      }
    });

    return MaterialApp.router(
      title: 'SaaradhiGo Driver',
      theme: AppTheme.of(appearance.palette),
      themeAnimationDuration: Duration.zero,
      locale: withMarketRegion(
        locale,
        ref.watch(marketConfigProvider).countryCode,
      ),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      debugShowCheckedModeBanner: false,
      routerConfig: router,
      // Global offline strip above every route (docs/14_ERROR_HANDLING.md:11),
      // and a QA corner banner when this build does not talk to production --
      // so a test build on a driver's phone can never be mistaken for the
      // real thing during an acceptance pass.
      // The root region keeps a style at the top edge on every screen, so
      // leaving the black bar (light icons) never leaves stale light icons.
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: overlayStyleFor(appearance.palette),
        child: SgLayoutScope(
          child: _withEnvironmentBanner(
            MarketOverlays(
              child: AppConnectivityHost(
                child: NotificationHost(
                  child: child ?? const SizedBox.shrink(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The app-wide system-bar style for a palette: dark icons on light, light on dark.
  @visibleForTesting
  static SystemUiOverlayStyle overlayStyleFor(SgPalette p) {
    final icons = p.isDark ? Brightness.light : Brightness.dark;
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: icons,
      statusBarBrightness: p.brightness,
      systemNavigationBarColor: p.bg000,
      systemNavigationBarIconBrightness: icons,
    );
  }

  static void _applySystemBars(SgPalette p) =>
      SystemChrome.setSystemUIOverlayStyle(overlayStyleFor(p));

  /// Mark the whole tree dirty (what hot reload does), keeping all state.
  static void _rebuildAll(BuildContext context) {
    void run() {
      if (!context.mounted) return;
      void visit(Element e) {
        e.markNeedsBuild();
        e.visitChildren(visit);
      }

      (context as Element).visitChildren(visit);
    }

    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.idle ||
        phase == SchedulerPhase.postFrameCallbacks) {
      run();
    } else {
      SchedulerBinding.instance.addPostFrameCallback((_) => run());
    }
  }

  static Widget _withEnvironmentBanner(Widget child) {
    if (EnvironmentConfig.environmentLabel != 'non-production' ||
        EnvironmentConfig.hideEnvironmentBanner) {
      return child;
    }
    return withQaBadge(child);
  }

  /// [child] with the QA tag at the bottom-left, the rider app's placement. It
  /// is 16dp tall and reserves its own strip: where the system bar is thinner
  /// than that, the strip is added to the bottom safe area, so content sits
  /// above it. It is never at the top, so it cannot cover an app-bar action
  /// (Profile's sign-out, Trips' bell), and it never takes a touch.
  @visibleForTesting
  static Widget withQaBadge(Widget child) {
    return Builder(
      builder: (context) {
        final media = MediaQuery.of(context);
        final bottomBar = media.padding.bottom > media.viewPadding.bottom
            ? media.padding.bottom
            : media.viewPadding.bottom;
        final reserve = bottomBar >= kQaBadgeHeight ? 0.0 : kQaBadgeHeight;
        final adjusted = media.copyWith(
          padding: media.padding.copyWith(
            bottom: media.padding.bottom + reserve,
          ),
          viewPadding: media.viewPadding.copyWith(
            bottom: media.viewPadding.bottom + reserve,
          ),
        );
        return Stack(
          textDirection: TextDirection.ltr,
          children: [
            Positioned.fill(
              child: MediaQuery(data: adjusted, child: child),
            ),
            Positioned(
              bottom: bottomBar >= kQaBadgeHeight ? 0 : bottomBar,
              left: 0,
              child: IgnorePointer(
                child: Container(
                  key: const Key('qa_badge'),
                  height: kQaBadgeHeight,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: SgColors.danger,
                    borderRadius: const BorderRadius.only(
                      topRight: Radius.circular(SgRadius.sm),
                    ),
                  ),
                  child: Text(
                    'QA',
                    textDirection: TextDirection.ltr,
                    maxLines: 1,
                    textScaler: TextScaler.noScaling,
                    style: SgText.label.copyWith(
                      color: SgColors.onDanger,
                      decoration: TextDecoration.none,
                      height: 1.0,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Height of the QA tag, and of the strip it reserves.
const double kQaBadgeHeight = 16;

/// Shown instead of the app when a release build has no usable server.
///
/// Deliberately not a dialog over a working UI: there is nothing behind it to
/// work with, and a driver needs to be told to stop rather than left to
/// discover that nothing loads.
class MisconfiguredApp extends StatelessWidget {
  const MisconfiguredApp({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SaaradhiGo Driver',
      theme: AppTheme.darkTheme,
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.error_outline, size: 56),
                  const SizedBox(height: 16),
                  Text(
                    sgStrings().txThisBuildCannotBe,
                    style: Theme.of(context).textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    message,
                    style: Theme.of(context).textTheme.bodyMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Please report this to the SaaradhiGo team and install a '
                    'build from the official link.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
