/// Round 5: a ride request must reach a locked phone and ring like a call.
/// After sign-in the driver is told why, then asked: notifications (Android
/// 13+) and, on Android 14+, the full-screen switch that only Settings can set.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:saaradhigo_driver/core/notifications/offer_alert.dart';
import 'package:saaradhigo_driver/core/storage/local_storage_service.dart';
import 'package:saaradhigo_driver/features/dashboard/presentation/widgets/offer_permission_prompt.dart';

import '../../support/driver_ui_fixtures.dart';

void main() {
  const channel = MethodChannel('saaradhigo/alert');
  late List<String> calls;
  late Map<String, bool> state;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await LocalStorageService.init();
    calls = [];
    state = {'notifications': false, 'fullScreen': false};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (c) async {
          calls.add(c.method);
          if (c.method == 'offerPermissions') return Map.of(state);
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
  });

  Future<void> pumpPrompt(
    WidgetTester tester, {
    required Future<void> Function() requestNotifications,
  }) async {
    await tester.pumpWidget(
      sgApp(
        Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => askOfferPermissions(
                context,
                requestNotifications: requestNotifications,
              ),
              child: const Text('go'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
  }

  testWidgets('explains first, then asks for notifications and full screen', (
    tester,
  ) async {
    var asked = 0;
    await pumpPrompt(
      tester,
      requestNotifications: () async {
        asked++;
        state['notifications'] = true;
      },
    );
    expect(find.text('Hear ride requests like a call'), findsOneWidget);
    expect(asked, 0, reason: 'nothing is requested before the explanation');

    await tester.tap(find.byKey(const Key('offer_permission_allow')));
    await tester.pumpAndSettle();

    expect(asked, 1);
    expect(calls, contains('openFullScreenSettings'));
    expect(calls, isNot(contains('openNotificationSettings')));
    expect(LocalStorageService.offerPermissionsExplained(), isTrue);
  });

  testWidgets('"Not now" asks for nothing and is not asked again', (
    tester,
  ) async {
    var asked = 0;
    await pumpPrompt(tester, requestNotifications: () async => asked++);
    await tester.tap(find.byKey(const Key('offer_permission_later')));
    await tester.pumpAndSettle();

    expect(asked, 0);
    expect(calls, ['offerPermissions']);
    expect(LocalStorageService.offerPermissionsExplained(), isTrue);

    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('offer_permission_dialog')), findsNothing);
  });

  testWidgets(
    'notifications refused for good: the driver is sent to Settings',
    (tester) async {
      state = {'notifications': false, 'fullScreen': true};
      await pumpPrompt(tester, requestNotifications: () async {});
      await tester.tap(find.byKey(const Key('offer_permission_allow')));
      await tester.pumpAndSettle();

      expect(calls, contains('openNotificationSettings'));
      expect(calls, isNot(contains('openFullScreenSettings')));
    },
  );

  testWidgets('everything already allowed: no dialog at all', (tester) async {
    state = {'notifications': true, 'fullScreen': true};
    await pumpPrompt(tester, requestNotifications: () async {});
    expect(find.byKey(const Key('offer_permission_dialog')), findsNothing);
  });

  testWidgets('a phone that cannot say (no platform side) asks nothing', (
    tester,
  ) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    await pumpPrompt(tester, requestNotifications: () async {});
    expect(find.byKey(const Key('offer_permission_dialog')), findsNothing);
  });

  test('the offer ring starts, and stops when it is answered', () async {
    await const OfferAlert().play();
    await const OfferAlert().stop();
    expect(calls, ['offer', 'stopOffer']);
  });

  test('permissions read back what the platform says', () async {
    state = {'notifications': true, 'fullScreen': false};
    final s = await const OfferAlert().permissions();
    expect(s.notifications, isTrue);
    expect(s.fullScreen, isFalse);
    expect(s.allGranted, isFalse);
  });
}
