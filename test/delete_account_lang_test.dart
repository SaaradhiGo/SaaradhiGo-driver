import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saaradhigo_driver/features/profile/delete/delete_account.dart';
import 'package:saaradhigo_driver/l10n/app_localizations.dart';
import 'package:saaradhigo_driver/ui/sg_text.dart';

/// Answers every request and keeps the last body, so a test can read what was sent.
class _Capture extends Interceptor {
  Object? body;
  @override
  void onRequest(RequestOptions o, RequestInterceptorHandler h) {
    body = o.data;
    h.resolve(
      Response(
        requestOptions: o,
        statusCode: 200,
        data: {
          'data': {'status': 'closed', 'message': 'ok'},
        },
      ),
    );
  }
}

void main() {
  for (final lang in ['en', 'te', 'hi']) {
    testWidgets(
      '$lang: typing DELETE enables the button; the wire value is DELETE',
      (t) async {
        SgText.useLanguage(lang);
        addTearDown(() => SgText.useLanguage('en'));
        final cap = _Capture();
        final dio = Dio()..interceptors.add(cap);
        final api = DeleteAccountApi(dio);
        await t.pumpWidget(
          ProviderScope(
            overrides: [deleteAccountApiProvider.overrideWithValue(api)],
            child: MaterialApp(
              locale: Locale(lang),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: const DeleteAccountScreen(),
            ),
          ),
        );
        await t.pumpAndSettle();
        await t.enterText(
          find.byKey(const Key('delete_confirm_field')),
          'DELETE',
        );
        await t.pump();
        await t.ensureVisible(find.byKey(const Key('delete_submit')));
        await t.tap(find.byKey(const Key('delete_submit')));
        await t.pumpAndSettle();
        expect((cap.body as Map)['confirm'], 'DELETE');
      },
    );
  }

  test('the fixed text follows the language at read time', () {
    final info = DeleteInfo.fallback();
    SgText.useLanguage('en');
    final en = info.kept.first;
    SgText.useLanguage('te');
    addTearDown(() => SgText.useLanguage('en'));
    expect(info.kept.first, isNot(en));
  });
}
