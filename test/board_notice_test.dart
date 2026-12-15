import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:saaradhigo_driver/features/board_notice/board_notice_api.dart';
import 'package:saaradhigo_driver/features/board_notice/board_notice_screen.dart';
import 'package:saaradhigo_driver/domain/models/trip_model.dart';
import 'package:saaradhigo_driver/features/dashboard/presentation/providers/availability_notifier.dart';
import 'package:saaradhigo_driver/features/dashboard/presentation/providers/dashboard_providers.dart';
import 'package:saaradhigo_driver/features/trip/presentation/providers/trip_providers.dart';
import 'package:saaradhigo_driver/features/trip/presentation/providers/trip_session_notifier.dart';
import 'package:saaradhigo_driver/l10n/app_localizations.dart';

/// Welfare Board notice (14 Dec): screen states against a mocked API.

Json _body({
  bool pending = true,
  String version = 'v1',
  bool translationPending = false,
  String title = 'Sharing your details',
}) => {
  'required': true,
  'pending': pending,
  'version': version,
  'language': 'en',
  'requested_language': translationPending ? 'te' : 'en',
  'translation_pending': translationPending,
  'title': title,
  'paragraphs': ['First paragraph.', 'Second paragraph.'],
  'accept_label': 'I have read this notice',
  'accepted': pending ? null : {'version': version, 'language': 'en'},
};

class _FakeApi extends BoardNoticeApi {
  _FakeApi(this.gets, {this.posts = const [], this.getError}) : super(Dio());
  final List<Json> gets;
  final List<Object> posts; // Json or an exception
  final Object? getError;
  int getCount = 0, postCount = 0;
  String? lastLang;
  Completer<void>? gate;

  @override
  Future<BoardNotice> fetch(String lang) async {
    lastLang = lang;
    if (gate != null) await gate!.future;
    if (getError != null && getCount++ == 0) throw getError!;
    final i = getError != null ? getCount - 2 : getCount++;
    return BoardNotice.fromJson(gets[i.clamp(0, gets.length - 1)]);
  }

  @override
  Future<BoardNotice> accept(BoardNotice n) async {
    final r = posts[postCount++];
    if (r is Exception) throw r;
    return BoardNotice.fromJson(r as Json);
  }
}

Widget _app(_FakeApi api, {Locale locale = const Locale('en')}) =>
    ProviderScope(
      overrides: [boardNoticeApiProvider.overrideWithValue(api)],
      child: MaterialApp.router(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: GoRouter(
          routes: [
            GoRoute(path: '/', builder: (_, _) => const BoardNoticeScreen()),
          ],
        ),
      ),
    );

void main() {
  testWidgets('loading, then the required notice with one accept button', (
    t,
  ) async {
    final api = _FakeApi([_body()])..gate = Completer();
    await t.pumpWidget(_app(api));
    await t.pump();
    expect(find.byKey(const Key('board_notice_loading')), findsOneWidget);
    api.gate!.complete();
    await t.pumpAndSettle();
    expect(find.text('Sharing your details'), findsOneWidget);
    expect(find.text('First paragraph.'), findsOneWidget);
    expect(find.text('I have read this notice'), findsOneWidget);
    expect(
      find.byKey(const Key('board_notice_translation_pending')),
      findsNothing,
    );
    expect(api.lastLang, 'en');
  });

  testWidgets('accepting shows the accepted state and no button', (t) async {
    final api = _FakeApi([_body()], posts: [_body(pending: false)]);
    await t.pumpWidget(_app(api));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('board_notice_accept')));
    await t.pumpAndSettle();
    expect(api.postCount, 1);
    expect(find.byKey(const Key('board_notice_accepted')), findsOneWidget);
    expect(find.byKey(const Key('board_notice_accept')), findsNothing);
  });

  testWidgets('translation pending shows the English text and the line', (
    t,
  ) async {
    final api = _FakeApi([_body(translationPending: true)]);
    await t.pumpWidget(_app(api, locale: const Locale('te')));
    await t.pumpAndSettle();
    expect(api.lastLang, 'te');
    expect(find.text('First paragraph.'), findsOneWidget);
    expect(
      find.byKey(const Key('board_notice_translation_pending')),
      findsOneWidget,
    );
    expect(find.textContaining('అనువాదం'), findsOneWidget);
  });

  testWidgets('409 refetches and shows the new text', (t) async {
    final api = _FakeApi(
      [_body(), _body(version: 'v2', title: 'New title')],
      posts: [const BoardNoticeVersionChanged()],
    );
    await t.pumpWidget(_app(api));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('board_notice_accept')));
    await t.pumpAndSettle();
    expect(api.getCount, 2);
    expect(find.text('New title'), findsOneWidget);
    expect(find.byKey(const Key('board_notice_changed')), findsOneWidget);
    expect(find.byKey(const Key('board_notice_accept')), findsOneWidget);
  });

  testWidgets('a failed load shows the error with a retry that recovers', (
    t,
  ) async {
    final api = _FakeApi([
      _body(),
    ], getError: DioException(requestOptions: RequestOptions(path: '/')));
    await t.pumpWidget(_app(api));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('board_notice_error')), findsOneWidget);
    await t.tap(find.byKey(const Key('board_notice_retry')));
    await t.pumpAndSettle();
    expect(find.text('First paragraph.'), findsOneWidget);
  });

  testWidgets('a failed accept keeps the notice and says it did not save', (
    t,
  ) async {
    final api = _FakeApi(
      [_body()],
      posts: [DioException(requestOptions: RequestOptions(path: '/'))],
    );
    await t.pumpWidget(_app(api));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('board_notice_accept')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('board_notice_save_failed')), findsOneWidget);
    expect(find.byKey(const Key('board_notice_accept')), findsOneWidget);
  });

  testWidgets('the prompt shows once when pending, Later dismisses it', (
    t,
  ) async {
    final api = _FakeApi([_body()]);
    late WidgetRef captured;
    await t.pumpWidget(
      ProviderScope(
        overrides: [boardNoticeApiProvider.overrideWithValue(api)],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Consumer(
            builder: (c, ref, _) {
              captured = ref;
              return Builder(
                builder: (c) => TextButton(
                  key: const Key('go'),
                  onPressed: () => maybeShowBoardNoticePrompt(c, captured),
                  child: const Text('go'),
                ),
              );
            },
          ),
        ),
      ),
    );
    await t.tap(find.byKey(const Key('go')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('board_notice_prompt')), findsOneWidget);
    await t.tap(find.byKey(const Key('board_notice_prompt_later')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('board_notice_prompt')), findsNothing);
    // Same app start: not asked again.
    await t.tap(find.byKey(const Key('go')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('board_notice_prompt')), findsNothing);
    expect(api.getCount, 1);
  });

  testWidgets('no prompt when nothing is pending', (t) async {
    final api = _FakeApi([_body(pending: false)]);
    await t.pumpWidget(
      ProviderScope(
        overrides: [boardNoticeApiProvider.overrideWithValue(api)],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Consumer(
            builder: (c, ref, _) => TextButton(
              key: const Key('go'),
              onPressed: () => maybeShowBoardNoticePrompt(c, ref),
              child: const Text('go'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.byKey(const Key('go')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('board_notice_prompt')), findsNothing);
  });

  test('the real api turns a 409 into BoardNoticeVersionChanged', () async {
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) => h.reject(
          DioException(
            requestOptions: o,
            response: Response(
              requestOptions: o,
              statusCode: 409,
              data: {
                'error': {'code': 'NOTICE_VERSION_CHANGED'},
              },
            ),
          ),
        ),
      ),
    );
    final n = BoardNotice.fromJson(_body());
    expect(
      BoardNoticeApi(dio).accept(n),
      throwsA(isA<BoardNoticeVersionChanged>()),
    );
  });

  testWidgets(
    'the Personal-step tile reads Read until accepted, then Approved',
    (t) async {
      for (final done in [false, true]) {
        await t.pumpWidget(
          ProviderScope(
            child: MaterialApp.router(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              routerConfig: GoRouter(
                routes: [
                  GoRoute(
                    path: '/',
                    builder: (_, _) =>
                        Scaffold(body: BoardNoticeTile(done: done)),
                  ),
                  GoRoute(
                    path: '/onboarding/board-notice',
                    builder: (_, _) => const Text('notice opened'),
                  ),
                ],
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(find.text('Welfare Board notice'), findsOneWidget);
        expect(
          find.byKey(Key('board_notice_tile_${done ? 'done' : 'todo'}')),
          findsOneWidget,
        );
        expect(find.text(done ? 'Approved' : 'Read notice'), findsOneWidget);
      }
      await t.tap(find.byKey(const Key('board_notice_tile')));
      await t.pumpAndSettle();
      expect(find.text('notice opened'), findsOneWidget);
    },
  );

  group('the prompt never covers live work', () {
    Future<void> press(
      WidgetTester t,
      _FakeApi api, {
      AvailabilityState avail = const AvailabilityState.offline(),
      TripSessionState? trip,
      bool Function()? busy,
      int presses = 1,
    }) async {
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            boardNoticeApiProvider.overrideWithValue(api),
            availabilityNotifierProvider.overrideWith(
              () => _FakeAvailability(avail),
            ),
            if (trip != null)
              tripSessionNotifierProvider.overrideWith(() => _FakeTrip(trip)),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Consumer(
              builder: (c, ref, _) => TextButton(
                key: const Key('go'),
                onPressed: () => maybeShowBoardNoticePrompt(c, ref, busy: busy),
                child: const Text('go'),
              ),
            ),
          ),
        ),
      );
      for (var i = 0; i < presses; i++) {
        await t.tap(find.byKey(const Key('go')));
        await t.pumpAndSettle();
      }
    }

    testWidgets('one fetch per app start even when nothing is pending', (
      t,
    ) async {
      final api = _FakeApi([_body(pending: false)]);
      await press(t, api, presses: 3);
      expect(api.getCount, 1);
      expect(find.byKey(const Key('board_notice_prompt')), findsNothing);
    });

    testWidgets('online: no fetch, no sheet', (t) async {
      final api = _FakeApi([_body()]);
      await press(
        t,
        api,
        avail: AvailabilityState.online(since: DateTime(2026)),
      );
      expect(api.getCount, 0);
      expect(find.byKey(const Key('board_notice_prompt')), findsNothing);
    });

    testWidgets('on a trip: no fetch, no sheet', (t) async {
      final api = _FakeApi([_body()]);
      await press(
        t,
        api,
        trip: const TripSessionState(
          trip: TripModel(id: 7, status: TripStatus.accepted),
          status: TripStatus.accepted,
        ),
      );
      expect(api.getCount, 0);
      expect(find.byKey(const Key('board_notice_prompt')), findsNothing);
    });

    testWidgets('an offer up while fetching: checked, but no sheet', (t) async {
      final api = _FakeApi([_body()]);
      var offer = false;
      api.gate = Completer();
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            boardNoticeApiProvider.overrideWithValue(api),
            availabilityNotifierProvider.overrideWith(
              () => _FakeAvailability(const AvailabilityState.offline()),
            ),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Consumer(
              builder: (c, ref, _) => TextButton(
                key: const Key('go'),
                onPressed: () =>
                    maybeShowBoardNoticePrompt(c, ref, busy: () => offer),
                child: const Text('go'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.byKey(const Key('go')));
      await t.pump();
      offer = true;
      api.gate!.complete();
      await t.pumpAndSettle();
      expect(api.getCount, 1);
      expect(find.byKey(const Key('board_notice_prompt')), findsNothing);
    });
  });
}

class _FakeAvailability extends AvailabilityNotifier {
  _FakeAvailability(this.s);
  final AvailabilityState s;
  @override
  AvailabilityState build() => s;
}

class _FakeTrip extends TripSessionNotifier {
  _FakeTrip(this.s);
  final TripSessionState s;
  @override
  TripSessionState build() => s;
}
