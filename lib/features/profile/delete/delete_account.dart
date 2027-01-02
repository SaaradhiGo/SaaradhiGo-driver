import 'package:saaradhigo_driver/ui/sg_l10n.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/network/dio_client.dart';
import '../../../ui/sg_format.dart';
import '../../../ui/sg_text.dart';
import '../../../ui/sg_tokens.dart';
import '../../../ui/sg_widgets.dart';
import '../../about/about_screen.dart';
import '../../auth/presentation/providers/auth_notifier.dart';

/// Profile > Delete account (Play Store policy). The server says what is
/// deleted and what it must keep; the app shows those sentences as written.
/// While the server has not shipped the endpoint (404) fixed text stands in.

typedef Json = Map<String, dynamic>;

/// The word the driver types and the value the server expects, in every
/// language. Only the instruction around it is translated.
const kDeleteWord = 'DELETE';

List<String> get kFallbackDeleted => [
  sgStrings().txYourProfilePhotoAnd,
  sgIsUsTrip(null)
      ? sgStrings().txYourDocumentsAndBankUs
      : sgStrings().txYourDocumentsAndBank,
  sgStrings().txYourSignInOn,
];
List<String> get kFallbackKept => [sgStrings().delKeptFallback];

class PendingPayouts {
  PendingPayouts.fromJson(Json j)
    : balance = '${j['balance'] ?? '0'}',
      currency = (j['currency'] as String?) ?? 'INR',
      inFlight = (j['in_flight'] as num?)?.toInt() ?? 0;
  final String balance, currency;
  final int inFlight;

  /// Anything still owed to the driver, or on its way to them.
  bool get owed => (double.tryParse(balance) ?? 0) > 0 || inFlight > 0;
}

class DeleteInfo {
  const DeleteInfo({
    required List<String> deleted,
    required List<String> kept,
    this.pending,
    this.closing = false,
    this.closureStatus,
    this.owedMessage,
    this.webUrl,
  }) : _deleted = deleted,
       _kept = kept;

  final List<String> _deleted, _kept;

  /// The server's lines, or the fixed text in the language shown right now
  /// (looked up on read, so a language switch is picked up).
  List<String> get deleted => _deleted.isEmpty ? kFallbackDeleted : _deleted;
  List<String> get kept => _kept.isEmpty ? kFallbackKept : _kept;

  factory DeleteInfo.fallback() => const DeleteInfo(deleted: [], kept: []);

  factory DeleteInfo.fromJson(Json j) {
    List<String> strings(Object? v) {
      final l = [
        if (v is List)
          for (final s in v)
            if ('$s'.trim().isNotEmpty) '$s',
      ];
      return l;
    }

    final p = j['pending_payouts'];
    final c = j['closure'];
    // PR #226 fields: read defensively, they may not be on the server yet.
    final owe = j['owed_to_saaradhigo'];
    final oweMsg = owe is Map ? (owe['message'] as String?)?.trim() : null;
    return DeleteInfo(
      deleted: strings(j['deleted']),
      kept: strings(j['kept']),
      pending: p is Map ? PendingPayouts.fromJson(Json.from(p)) : null,
      closing: c is Map,
      closureStatus: c is Map ? c['status'] as String? : null,
      owedMessage: oweMsg == null || oweMsg.isEmpty ? null : oweMsg,
      webUrl: j['web_url'] as String?,
    );
  }

  final PendingPayouts? pending;

  /// The server's closure is set: waiting for earnings to be paid.
  final bool closing;

  /// `closure.status`: waiting_payouts, or waiting_settlement (owes SaaradhiGo).
  final String? closureStatus;

  /// `owed_to_saaradhigo.message`: shown above the confirm field.
  final String? owedMessage;
  final String? webUrl;
}

class DeleteResult {
  const DeleteResult({required this.closed, required this.message});
  final bool closed;
  final String message;
}

class DeleteAccountApi {
  DeleteAccountApi(this.dio);
  final Dio dio;

  static Json _data(Response<dynamic> r) {
    final body = r.data;
    if (body is Map && body['data'] is Map) {
      return Json.from(body['data'] as Map);
    }
    return body is Map ? Json.from(body) : <String, dynamic>{};
  }

  Future<DeleteInfo> info() async {
    try {
      return DeleteInfo.fromJson(_data(await dio.get('/auth/me/delete/')));
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return DeleteInfo.fallback();
      rethrow;
    }
  }

  /// 200 closed, 202 waiting for payouts; anything else throws.
  Future<DeleteResult> delete(String reason) async {
    final r = await dio.post(
      '/auth/me/delete/',
      data: {'confirm': kDeleteWord, 'reason': reason},
      options: Options(validateStatus: (s) => s != null && s < 300),
    );
    final d = _data(r);
    return DeleteResult(
      closed:
          r.statusCode == 200 &&
          d['status'] != 'waiting_payouts' &&
          d['status'] != 'waiting_settlement',
      message: (d['message'] as String?) ?? '',
    );
  }
}

final deleteAccountApiProvider = Provider<DeleteAccountApi>(
  (ref) => DeleteAccountApi(ref.watch(dioClientProvider).dio),
);

final deleteInfoProvider = FutureProvider.autoDispose<DeleteInfo>(
  (ref) => ref.watch(deleteAccountApiProvider).info(),
);

/// `/profile/delete`.
class DeleteAccountScreen extends ConsumerStatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  ConsumerState<DeleteAccountScreen> createState() =>
      _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends ConsumerState<DeleteAccountScreen> {
  final _confirm = TextEditingController();
  final _reason = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _closingMessage;

  @override
  void dispose() {
    _confirm.dispose();
    _reason.dispose();
    super.dispose();
  }

  bool get _typed => _confirm.text.trim().toUpperCase() == kDeleteWord;

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final auth = ref.read(authNotifierProvider.notifier);
    auth.deletingAccount = true;
    try {
      final res = await ref
          .read(deleteAccountApiProvider)
          .delete(_reason.text.trim());
      if (!mounted) return;
      if (res.closed) {
        // Signing out sends the router to the start screen, which says the
        // account was deleted.
        await auth.logout(accountDeleted: true);
        return;
      }
      setState(() {
        _busy = false;
        _closingMessage = res.message.isEmpty
            ? sgStrings().txYourAccountClosesAfter
            : res.message;
      });
      ref.invalidate(deleteInfoProvider);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = sgStrings().txCouldNotDeleteYour;
      });
    } finally {
      auth.deletingAccount = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = ref.watch(deleteInfoProvider);
    return Scaffold(
      backgroundColor: SgColors.bg000,
      appBar: AppBar(title: Text(sgStrings().delTitle)),
      body: SafeArea(
        child: info.when(
          loading: () =>
              Center(child: CircularProgressIndicator(color: SgColors.gold500)),
          error: (_, _) => ListView(
            padding: const EdgeInsets.all(SgSpace.s5),
            children: [
              Text(
                sgStrings().txCouldNotLoadThis,
                textAlign: TextAlign.center,
                style: SgText.title,
              ),
              const SizedBox(height: SgSpace.s4),
              SgPrimaryButton(
                label: sgStrings().earnRetry,
                onPressed: () => ref.invalidate(deleteInfoProvider),
              ),
            ],
          ),
          data: _body,
        ),
      ),
    );
  }

  Widget _section(String title, List<String> lines) => Padding(
    padding: const EdgeInsets.only(bottom: SgSpace.s4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: SgText.title),
        const SizedBox(height: SgSpace.s2),
        for (final s in lines)
          Padding(
            padding: const EdgeInsets.only(bottom: SgSpace.s1),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('•  ', style: SgText.body),
                Expanded(child: Text(s, style: SgText.body)),
              ],
            ),
          ),
      ],
    ),
  );

  Widget _body(DeleteInfo info) {
    final p = info.pending;
    final closing = info.closing || _closingMessage != null;
    final webUrl = '${siteHost()}/delete-account';
    final owedAmount = p == null
        ? ''
        : (sgMoney2(p.balance, currency: p.currency) ?? p.balance).toString();
    final owedText = p == null || !p.owed
        ? null
        : p.inFlight > 0
        ? sgStrings().delOwedInFlight(owedAmount, p.inFlight)
        : sgStrings().delOwed(owedAmount);
    return ListView(
      key: const Key('delete_list'),
      padding: const EdgeInsets.all(SgSpace.s4),
      children: [
        if (info.owedMessage != null)
          Container(
            key: const Key('delete_owes_saaradhigo'),
            margin: const EdgeInsets.only(bottom: SgSpace.s4),
            padding: const EdgeInsets.all(SgSpace.s4),
            decoration: BoxDecoration(
              color: SgColors.bg100,
              borderRadius: BorderRadius.circular(SgRadius.md),
              border: Border.all(color: SgColors.gold500, width: 2),
            ),
            child: Text(
              info.owedMessage!,
              style: SgText.body.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        _section(sgStrings().txWhatIsDeleted, info.deleted),
        _section(sgStrings().txWhatWeMustKeep, info.kept),
        if (owedText != null)
          Container(
            key: const Key('delete_owed'),
            margin: const EdgeInsets.only(bottom: SgSpace.s4),
            padding: const EdgeInsets.all(SgSpace.s3),
            decoration: BoxDecoration(
              color: SgColors.bg100,
              borderRadius: BorderRadius.circular(SgRadius.md),
              border: Border.all(color: SgColors.goldLine),
            ),
            child: Text(owedText, style: SgText.body),
          ),
        if (closing)
          Container(
            key: const Key('delete_closing'),
            padding: const EdgeInsets.all(SgSpace.s3),
            decoration: BoxDecoration(
              color: SgColors.bg100,
              borderRadius: BorderRadius.circular(SgRadius.md),
              border: Border.all(color: SgColors.goldLine),
            ),
            child: Text(
              _closingMessage ??
                  (info.closureStatus == 'waiting_settlement'
                      ? 'Closing: waiting for what you owe to be settled'
                      : 'Closing: waiting for your earnings to be paid'),
              style: SgText.body.copyWith(fontWeight: FontWeight.w600),
            ),
          )
        else ...[
          TextField(
            key: const Key('delete_reason'),
            controller: _reason,
            maxLines: 2,
            decoration: InputDecoration(labelText: sgStrings().delWhy),
          ),
          const SizedBox(height: SgSpace.s3),
          TextField(
            key: const Key('delete_confirm_field'),
            controller: _confirm,
            autocorrect: false,
            textCapitalization: TextCapitalization.characters,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: sgStrings().delTypeConfirm),
          ),
          if (_error != null) ...[
            const SizedBox(height: SgSpace.s2),
            Text(_error!, style: SgText.small.copyWith(color: SgColors.danger)),
          ],
          const SizedBox(height: SgSpace.s4),
          SgPrimaryButton(
            key: const Key('delete_submit'),
            label: _busy
                ? sgStrings().commonPleaseWait
                : sgStrings().txDeleteMyAccount,
            onPressed: _typed && !_busy ? _submit : null,
          ),
        ],
        const SizedBox(height: SgSpace.s5),
        InkWell(
          key: const Key('delete_web_link'),
          onTap: () => launchUrl(
            Uri.parse(webUrl),
            mode: LaunchMode.externalApplication,
          ),
          child: Text(
            'You can also delete your account without the app: $webUrl',
            style: SgText.small.copyWith(color: SgColors.goldText),
          ),
        ),
      ],
    );
  }
}
