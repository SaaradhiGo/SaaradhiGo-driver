import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../ui/sg_l10n.dart';
import '../../ui/sg_load_state.dart';
import '../../ui/sg_text.dart';
import '../../ui/sg_tokens.dart';
import '../../ui/sg_widgets.dart';
import '../dashboard/presentation/providers/dashboard_providers.dart';
import '../requirements/requirements_api.dart' show requirementsProvider;
import '../trip/presentation/providers/trip_providers.dart';
import 'board_notice_api.dart';

/// `/onboarding/board-notice`: the Welfare Board notice, in the app language, with one accept
/// button. A 409 fetches the new text and says so; a language the server has not translated yet
/// arrives in English with a line saying a translation is coming.
class BoardNoticeScreen extends ConsumerStatefulWidget {
  const BoardNoticeScreen({super.key});

  @override
  ConsumerState<BoardNoticeScreen> createState() => _BoardNoticeScreenState();
}

class _BoardNoticeScreenState extends ConsumerState<BoardNoticeScreen> {
  BoardNotice? _notice;
  bool _loading = true, _failed = false, _saving = false, _changed = false;
  bool _saveFailed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load({bool changed = false}) async {
    final lang = Localizations.localeOf(context).languageCode;
    setState(() {
      _loading = true;
      _failed = false;
      _saveFailed = false;
    });
    try {
      final n = await ref.read(boardNoticeApiProvider).fetch(lang);
      if (!mounted) return;
      setState(() {
        _notice = n;
        _loading = false;
        _changed = changed;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _failed = true;
          _loading = false;
        });
      }
    }
  }

  Future<void> _accept() async {
    final n = _notice;
    if (n == null || _saving) return;
    setState(() {
      _saving = true;
      _saveFailed = false;
    });
    try {
      final done = await ref.read(boardNoticeApiProvider).accept(n);
      ref.invalidate(requirementsProvider);
      if (!mounted) return;
      setState(() {
        _notice = done;
        _saving = false;
        _changed = false;
      });
    } on BoardNoticeVersionChanged {
      if (!mounted) return;
      setState(() => _saving = false);
      await _load(changed: true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _saveFailed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = sgL10n(context);
    final n = _notice;
    return Scaffold(
      backgroundColor: SgColors.bg000,
      appBar: AppBar(
        // The bar is the page's own colour here, so the title takes the bar's
        // text colour (the light header ink vanished on it) and nothing tints
        // it when the notice scrolls under.
        scrolledUnderElevation: 0,
        title: Text(l.boardNoticeTitle),
        leading: BackButton(
          onPressed: () => context.canPop() ? context.pop() : context.go('/'),
        ),
      ),
      body: SafeArea(
        child: _loading
            ? const Center(
                key: Key('board_notice_loading'),
                child: CircularProgressIndicator(),
              )
            : (_failed || n == null)
            ? Padding(
                padding: const EdgeInsets.all(SgSpace.s4),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: SgLoadError(
                    key: const Key('board_notice_error'),
                    message: l.boardNoticeLoadFailed,
                    retryLabel: l.boardNoticeRetry,
                    retryKey: const Key('board_notice_retry'),
                    onRetry: _load,
                  ),
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: ListView(
                      key: const Key('board_notice_body'),
                      padding: const EdgeInsets.all(SgSpace.s4),
                      children: [
                        if (_changed)
                          _Line(
                            l.boardNoticeUpdated,
                            const Key('board_notice_changed'),
                          ),
                        if (n.translationPending)
                          _Line(
                            l.boardNoticeTranslationPending,
                            const Key('board_notice_translation_pending'),
                          ),
                        Text(n.title, style: SgText.heading),
                        const SizedBox(height: SgSpace.s3),
                        for (final p in n.paragraphs)
                          Padding(
                            padding: const EdgeInsets.only(bottom: SgSpace.s3),
                            child: Text(p, style: SgText.body),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(SgSpace.s4),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_saveFailed)
                          Padding(
                            padding: const EdgeInsets.only(bottom: SgSpace.s2),
                            child: Text(
                              l.boardNoticeSaveFailed,
                              key: const Key('board_notice_save_failed'),
                              style: SgText.small.copyWith(
                                color: SgColors.danger,
                              ),
                            ),
                          ),
                        if (n.accepted && !n.pending)
                          Text(
                            l.boardNoticeAccepted,
                            key: const Key('board_notice_accepted'),
                            textAlign: TextAlign.center,
                            style: SgText.body.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          )
                        else
                          SgPrimaryButton(
                            key: const Key('board_notice_accept'),
                            label: _saving ? '…' : n.acceptLabel,
                            onPressed: _saving ? null : _accept,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.text, Key key) : super(key: key);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: SgSpace.s3),
    child: Text(text, style: SgText.small.copyWith(color: SgColors.inkMuted)),
  );
}

/// The row in the Personal step: opens the notice; Done once accepted.
class BoardNoticeTile extends StatelessWidget {
  const BoardNoticeTile({super.key, required this.done});
  final bool done;

  @override
  Widget build(BuildContext context) {
    final l = sgL10n(context);
    return Material(
      color: SgColors.bg100,
      borderRadius: BorderRadius.circular(SgRadius.md),
      child: InkWell(
        key: const Key('board_notice_tile'),
        borderRadius: BorderRadius.circular(SgRadius.md),
        onTap: () => context.push('/onboarding/board-notice'),
        child: Container(
          constraints: const BoxConstraints(minHeight: kSgTouch),
          padding: const EdgeInsets.all(SgSpace.s3),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(SgRadius.md),
            border: Border.all(color: SgColors.line),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.boardNoticeTitle,
                      style: SgText.body.copyWith(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      l.boardNoticeTileHint,
                      style: SgText.small.copyWith(color: SgColors.inkMuted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: SgSpace.s2),
              Text(
                done ? l.reqStatusApproved : l.boardNoticeRead,
                key: Key('board_notice_tile_${done ? 'done' : 'todo'}'),
                style: SgText.small.copyWith(
                  fontWeight: FontWeight.w600,
                  color: done ? SgStatus.okInk : SgColors.goldText,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Existing drivers: once per app start, when the server says the notice is pending, a sheet
/// with Read and Later. Never blocks; failures are silent (the Personal step still has it).
///
/// One successful check per app start (pending or not). It never covers the driver's live
/// work: nothing is fetched or shown while online, on a trip, or while [busy] says an offer is
/// up, and that is checked again after the fetch before the sheet opens.
Future<void> maybeShowBoardNoticePrompt(
  BuildContext context,
  WidgetRef ref, {
  bool Function()? busy,
}) async {
  bool blocked() {
    final trip = ref.read(tripSessionNotifierProvider);
    final a = ref.read(availabilityNotifierProvider);
    final offline =
        a is AvailabilityStateOffline ||
        a is AvailabilityStateBlocked ||
        a is AvailabilityStateError;
    return !offline ||
        trip.isActive ||
        trip.connecting ||
        (busy?.call() ?? false);
  }

  if (ref.read(boardNoticePromptShownProvider) || blocked()) return;
  final lang = Localizations.localeOf(context).languageCode;
  BoardNotice n;
  try {
    n = await ref.read(boardNoticeApiProvider).fetch(lang);
  } catch (_) {
    return;
  }
  if (!context.mounted) return;
  ref.read(boardNoticePromptShownProvider.notifier).mark();
  if (!n.required || !n.pending || blocked()) return;
  final l = sgL10n(context);
  final read = await showModalBottomSheet<bool>(
    context: context,
    builder: (c) => SafeArea(
      child: Padding(
        key: const Key('board_notice_prompt'),
        padding: const EdgeInsets.all(SgSpace.s4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.boardNoticePromptTitle, style: SgText.heading),
            const SizedBox(height: SgSpace.s2),
            Text(l.boardNoticePromptBody, style: SgText.body),
            const SizedBox(height: SgSpace.s4),
            SgPrimaryButton(
              key: const Key('board_notice_prompt_read'),
              label: l.boardNoticeRead,
              onPressed: () => Navigator.pop(c, true),
            ),
            TextButton(
              key: const Key('board_notice_prompt_later'),
              onPressed: () => Navigator.pop(c, false),
              child: Text(
                l.boardNoticeLater,
                style: SgText.body.copyWith(
                  color: SgColors.goldText,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  if (read == true && context.mounted) {
    context.push('/onboarding/board-notice');
  }
}
