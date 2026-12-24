import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdfx/pdfx.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../ui/sg_banner.dart';
import '../../../../ui/sg_l10n.dart';
import '../../data/trip_receipt_api.dart';
import '../receipt_actions.dart';

/// Draws the PDF. A seam: pdfrx needs its native engine, which widget tests
/// do not have.
typedef ReceiptPdfBuilder = Widget Function(File file);

final receiptPdfBuilderProvider = Provider<ReceiptPdfBuilder>(
  (ref) =>
      (file) => _PdfPages(file: file),
);

/// Pinch-to-zoom pages of a local PDF (pdfx: Android's own PdfRenderer).
class _PdfPages extends StatefulWidget {
  const _PdfPages({required this.file});

  final File file;

  @override
  State<_PdfPages> createState() => _PdfPagesState();
}

class _PdfPagesState extends State<_PdfPages> {
  late final PdfControllerPinch _controller = PdfControllerPinch(
    document: PdfDocument.openFile(widget.file.path),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PdfViewPinch(
    controller: _controller,
    builders: PdfViewPinchBuilders<DefaultBuilderOptions>(
      options: const DefaultBuilderOptions(),
      documentLoaderBuilder: (_) => Center(
        child: CircularProgressIndicator(color: AppColors.primaryText),
      ),
      pageLoaderBuilder: (_) => Center(
        child: CircularProgressIndicator(color: AppColors.primaryText),
      ),
      errorBuilder: (_, _) => Center(
        child: Text(
          sgL10n(context).receiptFailed,
          style: AppTypography.bodyLg.copyWith(color: AppColors.onBackground),
          textAlign: TextAlign.center,
        ),
      ),
    ),
  );
}

/// The trip receipt inside the app: fetched through our API, shown here, with
/// Share and Download. The cache copy is deleted when the screen closes.
class ReceiptViewerScreen extends ConsumerStatefulWidget {
  const ReceiptViewerScreen({super.key, required this.tripId});

  final int tripId;

  @override
  ConsumerState<ReceiptViewerScreen> createState() =>
      _ReceiptViewerScreenState();
}

class _ReceiptViewerScreenState extends ConsumerState<ReceiptViewerScreen> {
  late final ReceiptActions _actions = ref.read(receiptActionsProvider);
  ReceiptFile? _receipt;
  File? _file;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final receipt = await ref
          .read(tripReceiptApiProvider)
          .fetch(widget.tripId);
      final file = await _actions.stash(receipt.fileName, receipt.bytes);
      if (!mounted) {
        await _actions.deleteQuietly(file);
        return;
      }
      setState(() {
        _receipt = receipt;
        _file = file;
        _loading = false;
      });
    } on ReceiptException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message ?? sgL10n(context).receiptFailed;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = sgL10n(context).receiptFailed;
        _loading = false;
      });
    }
  }

  @override
  void dispose() {
    final file = _file;
    if (file != null) _actions.deleteQuietly(file);
    super.dispose();
  }

  Future<void> _share() async {
    final file = _file;
    final receipt = _receipt;
    if (file == null || receipt == null) return;
    try {
      await _actions.share(file, receipt.fileName);
    } catch (_) {
      if (mounted) sgBannerOf(context)(sgL10n(context).receiptFailed);
    }
  }

  Future<void> _download() async {
    final receipt = _receipt;
    if (receipt == null) return;
    final l = sgL10n(context);
    final banner = sgBannerOf(context);
    try {
      final saved = await _actions.save(receipt.fileName, receipt.bytes);
      if (saved) banner(l.receiptSaved);
    } catch (_) {
      banner(l.receiptSaveFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = sgL10n(context);
    final ready = _file != null && _error == null;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        elevation: 0,
        title: Text(
          l.receiptTitle,
          style: AppTypography.headlineSm.copyWith(
            color: AppColors.primaryText,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            key: const Key('receipt_share'),
            tooltip: l.receiptShare,
            icon: const Icon(Icons.share_outlined),
            onPressed: ready ? _share : null,
          ),
          IconButton(
            key: const Key('receipt_download'),
            tooltip: l.receiptDownload,
            icon: const Icon(Icons.download_outlined),
            onPressed: ready ? _download : null,
          ),
        ],
      ),
      body: SafeArea(child: _body(l)),
    );
  }

  Widget _body(AppLocalizations l) {
    if (_loading) {
      return Center(
        child: CircularProgressIndicator(color: AppColors.primaryText),
      );
    }
    final error = _error;
    if (error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.margin),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline, size: 48, color: AppColors.error),
              const SizedBox(height: AppSpacing.md),
              Text(
                error,
                key: const Key('receipt_error'),
                style: AppTypography.bodyLg.copyWith(
                  color: AppColors.onBackground,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.md),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: AppColors.darkText,
                ),
                onPressed: _load,
                child: Text(l.cmRetry),
              ),
            ],
          ),
        ),
      );
    }
    return ref.read(receiptPdfBuilderProvider)(_file!);
  }
}
