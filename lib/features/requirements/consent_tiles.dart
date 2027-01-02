import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/app_localizations.dart';
import '../../ui/sg_format.dart';
import '../../ui/sg_text.dart';
import '../../ui/sg_tokens.dart';
import '../../ui/sg_widgets.dart';
import 'requirements_api.dart';
import 'setup_steps.dart';

/// The US items that are not files (round 22): background check consent, the
/// accessibility acknowledgement and the expiry dates of the dated papers. The
/// server decides who is asked; these only render what it lists.

Widget _card({required Key key, required List<Widget> children}) => Container(
  key: key,
  margin: const EdgeInsets.only(bottom: SgSpace.s2),
  padding: const EdgeInsets.all(SgSpace.s3),
  decoration: BoxDecoration(
    color: SgColors.bg100,
    borderRadius: BorderRadius.circular(SgRadius.md),
    border: Border.all(color: SgColors.line),
  ),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: children,
  ),
);

Widget _heading(ChecklistItem item, String title) => Wrap(
  spacing: SgSpace.s2,
  runSpacing: SgSpace.s1,
  crossAxisAlignment: WrapCrossAlignment.center,
  children: [
    Text(title, style: SgText.body.copyWith(fontWeight: FontWeight.w600)),
    SetupPill(
      key: Key('setup_pill_${item.key}_${item.status}'),
      status: item.status,
    ),
  ],
);

class BackgroundConsentTile extends ConsumerWidget {
  const BackgroundConsentTile({super.key, required this.item});
  final ChecklistItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    return _card(
      key: const Key('setup_background_consent'),
      children: [
        _heading(item, l.docNameBackgroundConsent),
        const SizedBox(height: SgSpace.s2),
        if (item.isDone)
          Text(l.reqBgAuthorised, style: SgText.small)
        else
          SgPrimaryButton(
            key: const Key('background_read'),
            label: l.reqBgRead,
            height: kSgTouch,
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const BackgroundConsentScreen(),
                ),
              );
              ref.invalidate(requirementsProvider);
            },
          ),
      ],
    );
  }
}

/// The disclosure on a page of its own (FCRA), then the driver's authorisation.
class BackgroundConsentScreen extends ConsumerStatefulWidget {
  const BackgroundConsentScreen({super.key});

  @override
  ConsumerState<BackgroundConsentScreen> createState() => _ConsentState();
}

class _ConsentState extends ConsumerState<BackgroundConsentScreen> {
  late Future<Json> _load = ref
      .read(requirementsApiProvider)
      .backgroundDisclosure();
  bool _agree = false, _busy = false;
  String? _error;

  Future<void> _authorise() async {
    final l = AppLocalizations.of(context);
    final api = ref.read(requirementsApiProvider);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await api.recordDisclosure();
      final form = await api.authoriseBackground();
      if (form.isNotEmpty) {
        await launchUrl(Uri.parse(form), mode: LaunchMode.externalApplication);
      }
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = serverMessage(e) ?? l.reqSaveFailed;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: SgColors.bg000,
      appBar: AppBar(title: Text(l.docNameBackgroundConsent)),
      body: SafeArea(
        child: FutureBuilder<Json>(
          future: _load,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return Center(
                child: CircularProgressIndicator(color: SgColors.gold500),
              );
            }
            final d = snap.data?['disclosure'];
            if (d is! Map) {
              return ListView(
                padding: const EdgeInsets.all(SgSpace.s5),
                children: [
                  Text(l.reqLoadFailed, style: SgText.title),
                  const SizedBox(height: SgSpace.s4),
                  SgPrimaryButton(
                    label: l.earnRetry,
                    height: kSgTouch,
                    onPressed: () => setState(() {
                      _load = ref
                          .read(requirementsApiProvider)
                          .backgroundDisclosure();
                    }),
                  ),
                ],
              );
            }
            return ListView(
              key: const Key('background_disclosure'),
              padding: const EdgeInsets.all(SgSpace.s4),
              children: [
                Text('${d['title']}', style: SgText.title),
                const SizedBox(height: SgSpace.s3),
                for (final p in d['paragraphs'] as List) ...[
                  Text('$p', style: SgText.body),
                  const SizedBox(height: SgSpace.s3),
                ],
                CheckboxListTile(
                  key: const Key('background_agree'),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _agree,
                  title: Text(l.reqBgAuthoriseBox, style: SgText.body),
                  onChanged: (v) => setState(() => _agree = v ?? false),
                ),
                if (_error != null)
                  Text(
                    _error!,
                    style: SgText.small.copyWith(color: SgColors.danger),
                  ),
                const SizedBox(height: SgSpace.s3),
                SgPrimaryButton(
                  key: const Key('background_authorise'),
                  label: l.reqBgAuthorise,
                  onPressed: _agree && !_busy ? _authorise : null,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class AccessibilityAckTile extends ConsumerStatefulWidget {
  const AccessibilityAckTile({super.key, required this.item});
  final ChecklistItem item;

  @override
  ConsumerState<AccessibilityAckTile> createState() => _AckState();
}

class _AckState extends ConsumerState<AccessibilityAckTile> {
  bool _busy = false;
  String? _error;

  Future<void> _agree() async {
    final l = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(requirementsApiProvider).acknowledgeAccessibility();
      ref.invalidate(requirementsProvider);
    } catch (e) {
      if (mounted) setState(() => _error = serverMessage(e) ?? l.reqSaveFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final item = widget.item;
    return _card(
      key: const Key('setup_accessibility'),
      children: [
        _heading(item, l.docNameAccessibility),
        const SizedBox(height: SgSpace.s1),
        Text(l.reqAccessBody, style: SgText.body),
        const SizedBox(height: SgSpace.s2),
        if (item.isDone)
          Text(l.reqAccessDone, style: SgText.small)
        else
          SgPrimaryButton(
            key: const Key('accessibility_agree'),
            label: l.reqAccessAgree,
            height: kSgTouch,
            onPressed: _busy ? null : _agree,
          ),
        if (_error != null)
          Text(_error!, style: SgText.small.copyWith(color: SgColors.danger)),
      ],
    );
  }
}

/// The expiry date shown on the insurance or registration; saved when picked.
class SetupExpiryRow extends ConsumerStatefulWidget {
  const SetupExpiryRow({
    super.key,
    required this.item,
    required this.vehicleId,
  });
  final ChecklistItem item;
  final int vehicleId;

  @override
  ConsumerState<SetupExpiryRow> createState() => _ExpiryState();
}

class _ExpiryState extends ConsumerState<SetupExpiryRow> {
  String? _picked, _error;

  Future<void> _pick() async {
    final l = AppLocalizations.of(context);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final last = DateTime(now.year + 10, now.month, now.day);
    final saved = DateTime.tryParse(_picked ?? widget.item.expires ?? '');
    final date = await showDatePicker(
      context: context,
      initialDate: saved == null || saved.isBefore(today) || saved.isAfter(last)
          ? today
          : saved,
      firstDate: today,
      lastDate: last,
    );
    if (date == null || !mounted) return;
    final iso = date.toIso8601String().substring(0, 10);
    setState(() => _error = null);
    try {
      await ref.read(requirementsApiProvider).saveVehicle(widget.vehicleId, {
        '${widget.item.key}_expiry': iso,
      });
      if (mounted) setState(() => _picked = iso);
      ref.invalidate(requirementsProvider);
    } catch (e) {
      if (mounted) setState(() => _error = serverMessage(e) ?? l.reqSaveFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final iso = _picked ?? widget.item.expires;
    final date = iso == null ? null : DateTime.tryParse(iso);
    return Padding(
      padding: const EdgeInsets.only(bottom: SgSpace.s3),
      child: InkWell(
        key: Key('setup_expiry_${widget.item.key}'),
        onTap: _pick,
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: widget.item.key == 'insurance'
                ? l.reqInsuranceExpiry
                : l.reqRegistrationExpiry,
            errorText: _error,
            suffixIcon: const Icon(Icons.calendar_today_rounded),
          ),
          child: Text(
            date == null ? sgDateHint('US') : sgMarketDate(date, 'US'),
          ),
        ),
      ),
    );
  }
}
