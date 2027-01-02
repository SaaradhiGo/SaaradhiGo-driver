import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/market/market_providers.dart';
import '../../ui/sg_format.dart';
import '../../ui/sg_l10n.dart';
import '../../ui/sg_text.dart';
import '../../ui/sg_tokens.dart';
import '../../ui/sg_widgets.dart';
import '../profile/presentation/providers/profile_providers.dart';
import '../requirements/requirements_api.dart' show requirementsProvider;
import 'fleet_api.dart';
import '../../ui/sg_banner.dart';

/// Takes one photo with the camera; null when the driver backs out.
typedef PhotoPicker = Future<ShiftPhoto?> Function();

Future<ShiftPhoto?> cameraPhoto() async {
  final f = await ImagePicker().pickImage(
    source: ImageSource.camera,
    imageQuality: 80,
    maxWidth: 1600,
  );
  if (f == null) return null;
  return ShiftPhoto(await f.readAsBytes(), 'image/jpeg');
}

String _sideLabel(AppLocalizations l, String side) => switch (side) {
  'front' => l.shiftPhotoFront,
  'back' => l.shiftPhotoBack,
  'left' => l.shiftPhotoLeft,
  'right' => l.shiftPhotoRight,
  'interior' => l.shiftPhotoInterior,
  _ => l.shiftPhotoDashboard,
};

List<String> _checkLabels(AppLocalizations l) => [
  l.shiftCheck1,
  l.shiftCheck2,
  l.shiftCheck3,
  l.shiftCheck4,
  l.shiftCheck5,
];

String _problemText(AppLocalizations l, String key) => switch (key) {
  'odometer' => l.shiftFixOdometer,
  'fuel' => l.shiftFixFuel,
  'range' => l.shiftFixRange,
  'photos' => l.shiftFixPhotos,
  'cash' => l.shiftFixCash,
  _ => l.shiftFixChecklist,
};

/// Start shift (check-out) or End shift (check-in): checklist, odometer, fuel
/// or battery, six photos, and at the end new damage and the cash hand-over.
class ShiftFormScreen extends ConsumerStatefulWidget {
  const ShiftFormScreen({super.key, required this.end, this.pickPhoto});

  final bool end;
  final PhotoPicker? pickPhoto;

  @override
  ConsumerState<ShiftFormScreen> createState() => _ShiftFormScreenState();
}

class _ShiftFormScreenState extends ConsumerState<ShiftFormScreen> {
  final _odometer = TextEditingController();
  final _fuel = TextEditingController();
  final _range = TextEditingController();
  final _cash = TextEditingController();
  final _checks = List<bool>.filled(defaultChecklist.length, true);
  final _photos = <String, ShiftPhoto>{};
  final _damage = <TextEditingController>[];
  String? _error;
  bool _busy = false;
  FleetShift? _shift;

  @override
  void dispose() {
    for (final c in [_odometer, _fuel, _range, _cash, ..._damage]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _take(String key) async {
    final p = await (widget.pickPhoto ?? cameraPhoto)();
    if (p != null && mounted) setState(() => _photos[key] = p);
  }

  Future<void> _submit(FleetShift shift) async {
    final l = sgL10n(context);
    final electric = shift.vehicle.electric;
    final damage = <Json>[];
    for (var i = 0; i < _damage.length; i++) {
      if (_damage[i].text.trim().isNotEmpty) {
        damage.add({'ref': 'd${i + 1}', 'notes': _damage[i].text.trim()});
      }
    }
    final entry = ShiftEntry(
      shiftId: shift.id,
      odometer: _odometer.text,
      fuel: _fuel.text,
      range: _range.text,
      cashHanded: _cash.text,
      electric: electric,
      miles: ref.read(marketConfigProvider).distanceUnit == 'mi',
      checks: {
        for (var i = 0; i < defaultChecklist.length; i++)
          defaultChecklist[i]: _checks[i],
      },
      damage: damage,
    );
    final problem = entry.problem(
      checkIn: widget.end,
      photoKeys: _photos.keys.toSet(),
    );
    if (problem != null) {
      setState(() => _error = _problemText(l, problem));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(fleetApiProvider)
          .send(
            checkIn: widget.end,
            entry: entry,
            photos: {
              for (final e in _photos.entries)
                if (!e.key.startsWith('damage_') ||
                    damage.any((d) => 'damage_${d['ref']}' == e.key))
                  e.key: e.value,
            },
          );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = fleetRefusalMessage(l, fleetErrorCode(e));
      });
      return;
    }
    if (!mounted) return;
    // Leave first, then refresh: the shift in the list changes state here.
    final container = ProviderScope.containerOf(context);
    final router = GoRouter.maybeOf(context);
    showSgBanner(context, widget.end ? l.shiftEnded : l.shiftStarted);
    if (router != null && router.canPop()) {
      router.pop(true);
    } else {
      Navigator.of(context).maybePop(true);
    }
    container.invalidate(fleetShiftProvider);
    container.invalidate(requirementsProvider);
    container.read(driverProfileNotifierProvider.notifier).fetchProfile();
  }

  Widget _section(String text) => Padding(
    padding: const EdgeInsets.only(top: SgSpace.s5, bottom: SgSpace.s2),
    child: Text(text, style: SgText.title),
  );

  Widget _field(
    Key key,
    TextEditingController c,
    String label, {
    bool number = true,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: SgSpace.s3),
    child: TextField(
      key: key,
      controller: c,
      keyboardType: number
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      decoration: InputDecoration(labelText: label),
    ),
  );

  Widget _photoTile(AppLocalizations l, String key, String label) {
    final done = _photos.containsKey(key);
    return Padding(
      padding: const EdgeInsets.only(bottom: SgSpace.s2),
      child: Row(
        children: [
          SizedBox(
            width: 56,
            height: 56,
            child: done
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(SgRadius.sm),
                    child: Image.memory(_photos[key]!.bytes, fit: BoxFit.cover),
                  )
                : DecoratedBox(
                    decoration: BoxDecoration(
                      color: SgColors.bg100,
                      borderRadius: BorderRadius.circular(SgRadius.sm),
                      border: Border.all(color: SgColors.line),
                    ),
                  ),
          ),
          const SizedBox(width: SgSpace.s3),
          Expanded(child: Text(label, style: SgText.body)),
          TextButton(
            key: Key('shift_photo_$key'),
            onPressed: _busy ? null : () => _take(key),
            child: Text(done ? l.shiftPhotoRetake : l.shiftPhotoTake),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = sgL10n(context);
    final state = ref.watch(fleetShiftProvider);
    final fresh = state.asData?.value.let(
      (s) => widget.end ? s.activeShift : s.plannedShift,
    );
    // Keep the form on screen once loaded, even if the refresh drops the shift.
    final shift = _shift = fresh ?? _shift;
    return Scaffold(
      backgroundColor: SgColors.bg000,
      appBar: AppBar(
        title: Text(widget.end ? l.shiftEndTitle : l.shiftStartTitle),
      ),
      body: shift == null
          ? Center(
              child: state.isLoading
                  ? CircularProgressIndicator(color: SgColors.gold500)
                  : Padding(
                      padding: const EdgeInsets.all(SgSpace.s5),
                      child: Text(
                        widget.end ? l.shiftErrNoOpen : l.shiftErrNoPlanned,
                        textAlign: TextAlign.center,
                        style: SgText.body,
                      ),
                    ),
            )
          : _form(l, shift),
    );
  }

  Widget _form(AppLocalizations l, FleetShift shift) {
    final miles = ref.watch(marketConfigProvider).distanceUnit == 'mi';
    final electric = shift.vehicle.electric;
    final labels = _checkLabels(l);
    return ListView(
      padding: const EdgeInsets.all(SgSpace.s4),
      children: [
        Text(
          [
            shift.vehicle.title,
            shift.vehicle.plate,
            fuelTypeLabel(l, shift.vehicle.fuelType, us: miles),
          ].where((s) => s.isNotEmpty).join(' · '),
          style: SgText.small.copyWith(color: SgColors.inkMuted),
        ),
        _section(l.shiftCheckTitle),
        for (var i = 0; i < labels.length; i++)
          CheckboxListTile(
            key: Key('shift_check_$i'),
            contentPadding: EdgeInsets.zero,
            value: _checks[i],
            onChanged: (v) => setState(() => _checks[i] = v ?? false),
            title: Text(labels[i], style: SgText.body),
          ),
        const SizedBox(height: SgSpace.s3),
        _field(
          const Key('shift_odometer'),
          _odometer,
          miles ? l.shiftOdometerMi : l.shiftOdometer,
        ),
        _field(
          const Key('shift_fuel'),
          _fuel,
          electric ? l.shiftBattery : l.shiftFuel,
        ),
        if (electric)
          _field(
            const Key('shift_range'),
            _range,
            miles ? l.shiftRangeMi : l.shiftRange,
          ),
        _section(l.shiftPhotosTitle),
        for (final side in photoSides) _photoTile(l, side, _sideLabel(l, side)),
        if (widget.end) ..._endExtras(l, shift),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: SgSpace.s3),
            child: Text(
              _error!,
              key: const Key('shift_error'),
              style: SgText.body.copyWith(color: SgColors.danger),
            ),
          ),
        const SizedBox(height: SgSpace.s4),
        SgPrimaryButton(
          key: const Key('shift_submit'),
          label: _busy
              ? l.commonPleaseWait
              : (widget.end ? l.shiftEnd : l.shiftStart),
          onPressed: _busy ? null : () => _submit(shift),
        ),
        const SizedBox(height: SgSpace.s6),
      ],
    );
  }

  List<Widget> _endExtras(AppLocalizations l, FleetShift shift) => [
    _section(l.shiftDamageTitle),
    for (var i = 0; i < _damage.length; i++) ...[
      _field(
        Key('shift_damage_$i'),
        _damage[i],
        l.shiftDamageNotes,
        number: false,
      ),
      _photoTile(l, 'damage_d${i + 1}', l.shiftDamageTitle),
    ],
    TextButton(
      key: const Key('shift_add_damage'),
      onPressed: () => setState(() => _damage.add(TextEditingController())),
      child: Text(l.shiftDamageAdd),
    ),
    _section(l.shiftCashTitle),
    Text(
      l.shiftCashToHand(
        sgMoney(
              shift.cashCollectedMinor / 100,
              currency: shift.currency.isEmpty ? null : shift.currency,
            ) ??
            '${shift.cashCollectedMinor / 100}',
      ),
      key: const Key('shift_cash_due'),
      style: SgText.body,
    ),
    const SizedBox(height: SgSpace.s3),
    _field(const Key('shift_cash'), _cash, l.shiftCashHanded),
    Text(
      l.shiftCashNote,
      key: const Key('shift_cash_note'),
      style: SgText.small.copyWith(color: SgColors.inkMuted),
    ),
  ];
}

extension _Let<T> on T {
  R let<R>(R Function(T) f) => f(this);
}
