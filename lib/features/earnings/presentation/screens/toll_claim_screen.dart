// Claim a toll (trip charges step 3, 29 Nov): a toll the driver paid that was
// not in the trip's fare, within 48 hours, with a photo of the receipt. Tolls in
// the fare are already paid back with the trip and are never claimed here.
import 'package:saaradhigo_driver/ui/sg_l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../ui/sg_format.dart';
import '../../../../ui/sg_text.dart';
import '../../../../ui/sg_tokens.dart';
import '../../../../ui/sg_widgets.dart';
import '../../data/toll_claims_api.dart';

/// The driver's claims, newest first.
final tollClaimsProvider = FutureProvider.autoDispose<List<TollClaim>>(
  (ref) => ref.watch(tollClaimsApiProvider).mine(),
);

class TollClaimScreen extends ConsumerStatefulWidget {
  const TollClaimScreen({super.key, required this.tripId, this.tripRef});

  final int tripId;

  /// The trip's reference as people see it (HYD-261129-K7Q4), when known.
  final String? tripRef;

  @override
  ConsumerState<TollClaimScreen> createState() => _TollClaimScreenState();
}

class _TollClaimScreenState extends ConsumerState<TollClaimScreen> {
  final _amount = TextEditingController();
  final _plaza = TextEditingController();
  final _note = TextEditingController();
  String? _receipt;
  bool _busy = false;
  String? _error;
  TollClaim? _sent;

  @override
  void dispose() {
    _amount.dispose();
    _plaza.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    final picked = await ImagePicker().pickImage(
      source: source,
      imageQuality: 80,
    );
    if (picked != null && mounted) setState(() => _receipt = picked.path);
  }

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final c = await ref
          .read(tollClaimsApiProvider)
          .file(
            tripId: widget.tripId,
            amount: _amount.text.trim(),
            plaza: _plaza.text.trim(),
            note: _note.text.trim(),
            receiptPath: _receipt!,
          );
      ref.invalidate(tollClaimsProvider);
      if (mounted) setState(() => _sent = c);
    } catch (e) {
      if (mounted) {
        setState(
          () => _error =
              claimError(e) ?? sgStrings().txWeCouldNotSend,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ready =
        !_busy &&
        _receipt != null &&
        _amount.text.trim().isNotEmpty &&
        _plaza.text.trim().isNotEmpty;
    final claims =
        ref.watch(tollClaimsProvider).asData?.value ?? const <TollClaim>[];
    final forTrip = claims.where((c) => c.tripId == widget.tripId).toList();
    return Scaffold(
      backgroundColor: SgColors.bg000,
      appBar: AppBar(title: Text(sgStrings().tollTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(SgSpace.s4),
          children: [
            Text(
              widget.tripRef == null
                  ? sgStrings().ixTripRef('${widget.tripId}')
                  : sgStrings().ixTripRef('${widget.tripRef}'),
              style: SgText.title,
            ),
            const SizedBox(height: SgSpace.s2),
            Text(
              'For a toll you paid that was not in this trip\'s fare. Tolls in the fare '
              'are already paid back with the trip. Claim within 48 hours of the trip, with '
              'a photo of the receipt. A second person approves it, then it is paid to your balance.',
              style: SgText.small.copyWith(color: SgColors.inkMuted),
            ),
            const SizedBox(height: SgSpace.s4),
            if (_sent != null)
              Container(
                key: const Key('toll_claim_sent'),
                padding: const EdgeInsets.all(SgSpace.s3),
                decoration: BoxDecoration(
                  color: SgStatus.okBg,
                  borderRadius: BorderRadius.circular(SgRadius.md),
                ),
                child: Text(
                  'Claim sent: ${_sent!.plaza}, ${_claimMoney(_sent!)}. ${_sent!.statusWords}.',
                  style: SgText.body.copyWith(color: SgStatus.okInk),
                ),
              )
            else ...[
              TextField(
                key: const Key('toll_claim_plaza'),
                controller: _plaza,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: sgStrings().tollWhere,
                ),
              ),
              const SizedBox(height: SgSpace.s3),
              TextField(
                key: const Key('toll_claim_amount'),
                controller: _amount,
                onChanged: (_) => setState(() {}),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: sgStrings().tollAmount,
                ),
              ),
              const SizedBox(height: SgSpace.s3),
              TextField(
                key: const Key('toll_claim_note'),
                controller: _note,
                decoration: InputDecoration(labelText: sgStrings().tollNote),
              ),
              const SizedBox(height: SgSpace.s3),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('toll_claim_camera'),
                      onPressed: _busy ? null : () => _pick(ImageSource.camera),
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: Text(sgStrings().tollTakePhoto),
                    ),
                  ),
                  const SizedBox(width: SgSpace.s2),
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('toll_claim_gallery'),
                      onPressed: _busy
                          ? null
                          : () => _pick(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_outlined),
                      label: Text(sgStrings().tollChoosePhoto),
                    ),
                  ),
                ],
              ),
              if (_receipt != null)
                Padding(
                  padding: const EdgeInsets.only(top: SgSpace.s2),
                  child: Text(
                    sgStrings().txReceiptAdded,
                    key: const Key('toll_claim_receipt_added'),
                    style: SgText.small.copyWith(color: SgStatus.okInk),
                  ),
                ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: SgSpace.s2),
                  child: Text(
                    _error!,
                    key: const Key('toll_claim_error'),
                    style: SgText.small.copyWith(color: SgColors.danger),
                  ),
                ),
              const SizedBox(height: SgSpace.s4),
              SgPrimaryButton(
                key: const Key('toll_claim_send'),
                label: _busy ? sgStrings().ixSending : sgStrings().txSendClaim,
                onPressed: ready ? _send : null,
              ),
            ],
            if (forTrip.isNotEmpty) ...[
              const SizedBox(height: SgSpace.s5),
              Text(sgStrings().tollClaims, style: SgText.label),
              for (final c in forTrip)
                ListTile(
                  key: Key('toll_claim_row_${c.id}'),
                  contentPadding: EdgeInsets.zero,
                  title: Text('${c.plaza} · ${_claimMoney(c)}'),
                  subtitle: Text(
                    c.reason.isEmpty
                        ? c.statusWords
                        : '${c.statusWords}: ${c.reason}',
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A claim's amount as money ("₹30"), in the claim's currency when the API
/// names one, else the market's; the API's text when it does not parse.
String _claimMoney(TollClaim c) =>
    sgMoney(c.amount, currency: c.currency.isEmpty ? null : c.currency) ?? c.amount;
