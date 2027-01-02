import 'package:saaradhigo_driver/ui/sg_l10n.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/errors/user_error.dart';
import '../../../../core/market/market_config_store.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../shared/widgets/buttons.dart';
import '../../../../shared/widgets/glass_panel.dart';
import '../../../../shared/widgets/upload_progress_bar.dart';
import '../../../onboarding/data/models/picked_document.dart';
import '../../../onboarding/data/models/vehicle_request_dto.dart';
import '../../../profile/presentation/providers/profile_providers.dart';
import '../../../requirements/display_names.dart';
import '../../../requirements/requirements_api.dart';
import '../../../../core/utils/app_logger.dart';
import '../../domain/vehicle_form_rules.dart';
import '../providers/add_vehicle_options.dart';
import '../providers/vehicle_info_providers.dart';
import 'package:saaradhigo_driver/ui/sg_text.dart';
import '../../../../ui/sg_banner.dart';

class AddVehicleScreen extends ConsumerStatefulWidget {
  const AddVehicleScreen({super.key});

  /// "7ABC123" for a US driver, an Indian plate otherwise.
  static String plateHint(String? country) =>
      country == 'US' ? '7ABC123' : 'TS09AB1234';

  @override
  ConsumerState<AddVehicleScreen> createState() => _AddVehicleScreenState();
}

class _AddVehicleScreenState extends ConsumerState<AddVehicleScreen> {
  final _formKey = GlobalKey<FormState>();
  final _scroll = ScrollController();

  final _makeController = TextEditingController();
  final _modelController = TextEditingController();
  final _plateController = TextEditingController();
  final _yearController = TextEditingController();
  final _colorController = TextEditingController();

  /// The class the driver picked; the server's first class until they do.
  String? _selectedVehicleType;

  /// The make/model catalogue for the picked class (the same list onboarding's
  /// "Your vehicle" step uses), and what is picked from it. "Other" opens a
  /// free-text field, exactly as onboarding does.
  static const _other = 'other';
  Map<String, dynamic>? _catalogue;
  String? _catalogueFor;
  String? _make;
  String? _model;

  Future<void> _loadCatalogue(String type) async {
    if (_catalogueFor == type) return;
    // Nothing of the class just left stays on screen while this one loads.
    if (_catalogueFor != null) {
      setState(() {
        _catalogue = null;
        _make = null;
        _model = null;
        _makeController.clear();
        _modelController.clear();
      });
    }
    _catalogueFor = type;
    try {
      final got = await ref.read(requirementsApiProvider).catalogue(type);
      if (!mounted || _catalogueFor != type) return;
      setState(() {
        _catalogue = got;
        _make = null;
        _model = null;
        _makeController.clear();
        _modelController.clear();
      });
    } on Object {
      // No catalogue: the driver can still pick Other and type the make.
      if (mounted && _catalogueFor == type) {
        setState(() => _catalogue = const {'makes': []});
      }
    }
  }

  /// Server refusals pinned to the field they are about, cleared when that
  /// field is edited.
  final Map<VehicleField, String> _fieldErrors = {};

  PickedDocument? _rcDocument;
  PickedDocument? _vehiclePicDocument;
  final ImagePicker _picker = ImagePicker();

  bool _isSubmitting = false;
  double _uploadProgress = 0.0;
  String? _uploadStageMessage;
  String? _errorMessage;

  bool get _isDirty =>
      _makeController.text.trim().isNotEmpty ||
      _modelController.text.trim().isNotEmpty ||
      _plateController.text.trim().isNotEmpty ||
      _yearController.text.trim().isNotEmpty ||
      _colorController.text.trim().isNotEmpty ||
      _rcDocument != null ||
      _vehiclePicDocument != null;

  @override
  void dispose() {
    _makeController.dispose();
    _modelController.dispose();
    _plateController.dispose();
    _yearController.dispose();
    _colorController.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<bool> _onWillPop() async {
    if (_isSubmitting) return false;
    if (!_isDirty) return true;

    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceContainer,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
          side: BorderSide(
            color: AppColors.outlineVariant.withValues(alpha: 0.3),
          ),
        ),
        title: Text(
          sgStrings().txDiscardChanges,
          style: AppTypography.headlineSm.copyWith(
            color: AppColors.onBackground,
          ),
        ),
        content: Text(
          sgStrings().txYouHaveUnsavedVehicle,
          style: AppTypography.bodyMd.copyWith(
            color: AppColors.onSurfaceVariant,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              sgStrings().txKeepEditing,
              style: AppTypography.bodyMd.copyWith(
                color: AppColors.primaryText,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              'Discard',
              style: AppTypography.bodyMd.copyWith(
                color: AppColors.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );

    return discard ?? false;
  }

  Future<void> _handlePop() async {
    final shouldPop = await _onWillPop();
    if (!mounted) return;
    if (shouldPop) {
      context.pop();
    }
  }

  Future<void> _pickRcDoc() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
        withData: kIsWeb,
      );

      if (!mounted || result == null || result.files.isEmpty) return;
      final file = result.files.single;
      final String? filePath = kIsWeb ? null : file.path;
      final fileBytes = file.bytes;

      if (!kIsWeb && filePath == null) return;
      if (kIsWeb && (fileBytes == null || fileBytes.isEmpty)) return;

      setState(() {
        _rcDocument = PickedDocument(
          path: filePath,
          bytes: fileBytes,
          name: file.name,
        );
        _errorMessage = null;
      });
    } catch (e) {
      if (mounted) {
        showSgBanner(
          context,
          sgStrings().vehPickRcFailed(userMessageOf(e)),
          error: true,
        );
      }
    }
  }

  Future<void> _pickVehiclePic() async {
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 85,
      );

      if (image != null && mounted) {
        setState(() {
          _vehiclePicDocument = PickedDocument(
            path: kIsWeb ? null : image.path,
            name: image.name,
            loadBytes: image.readAsBytes,
          );
          _errorMessage = null;
        });
      }
    } catch (e) {
      if (mounted) {
        showSgBanner(
          context,
          sgStrings().vehPickPhotoFailed(userMessageOf(e)),
          error: true,
        );
      }
    }
  }

  /// Shows [message] in the banner at the top and brings it into view: the
  /// Register button is at the bottom, so an error set up there would
  /// otherwise look like nothing happened.
  void _showBannerError(String message) {
    setState(() => _errorMessage = message);
    _scrollToBanner();
  }

  void _scrollToBanner() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;

    final options = ref.read(addVehicleOptionsProvider).asData?.value;
    final vehicleType =
        _selectedVehicleType ??
        (options != null && options.types.isNotEmpty
            ? options.types.first
            : null);
    if (options == null || vehicleType == null) {
      _showBannerError(sgStrings().vehTypesLoadFailed);
      return;
    }
    _fieldErrors.clear();
    if (!_formKey.currentState!.validate()) return;

    if (_rcDocument == null) {
      _showBannerError(sgStrings().txRegistrationCertificateRcDocument);
      return;
    }

    setState(() {
      _isSubmitting = true;
      _uploadProgress = 0.05;
      _uploadStageMessage = sgStrings().txPreparingVehicleDocuments;
      _errorMessage = null;
    });

    try {
      final dto = VehicleRequestDto(
        registrationNumber: _plateController.text.trim().toUpperCase(),
        vehicleType: vehicleType,
        make: _makeController.text.trim(),
        model: _modelController.text.trim(),
        year: int.parse(_yearController.text.trim()),
        color: _colorController.text.trim(),
        rcDocument: _rcDocument,
        vehiclePicDocument: _vehiclePicDocument,
        setAsActive: true,
      );

      final repo = ref.read(vehiclesRepositoryProvider);

      setState(() {
        _uploadStageMessage = 'Uploading documents to secure S3 vault...';
      });

      await repo.addVehicle(
        dto,
        onProgress: (sent, total) {
          if (mounted && total > 0) {
            setState(() {
              _uploadProgress = 0.1 + (sent / total) * 0.7;
            });
          }
        },
      );

      if (!mounted) return;

      setState(() {
        _uploadProgress = 0.9;
        _uploadStageMessage = sgStrings().txSynchronizingDriverProfileFleet;
      });

      // Synchronize profile and fleet state across app
      await Future.wait([
        ref.read(driverProfileNotifierProvider.notifier).fetchProfile(),
        ref
            .read(vehicleInfoNotifierProvider.notifier)
            .fetchVehicleInfo(refresh: true),
      ]);

      if (!mounted) return;

      showSgBanner(context, sgStrings().txVehicleSuccessfullyRegisteredAnd);

      context.pop();
    } catch (e) {
      if (!mounted) return;
      final problem = userErrorOf(e);
      // Only the inputs can carry a message; a class or document problem
      // shows in the banner.
      var field = vehicleFieldFor(problem.field);
      if (field == VehicleField.type || field == VehicleField.document) {
        field = null;
      }
      AppLogger.w(
        'Add vehicle refused (field: ${problem.field}): ${problem.message}',
      );
      setState(() {
        _isSubmitting = false;
        _uploadProgress = 0.0;
        _uploadStageMessage = null;
        if (field != null) {
          // The server named the field: show it there, under the input.
          _fieldErrors[field] = problem.message;
          _errorMessage = null;
        } else {
          _errorMessage = problem.message;
        }
      });
      if (field != null) {
        _formKey.currentState?.validate();
      } else {
        _scrollToBanner();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final options = ref.watch(addVehicleOptionsProvider);
    final o = options.asData?.value;
    final selectedType =
        _selectedVehicleType ??
        (o != null && o.types.isNotEmpty ? o.types.first : null);
    return PopScope(
      canPop: !_isDirty && !_isSubmitting,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        await _handlePop();
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          elevation: 0,
          leading: IconButton(
            icon: Icon(Icons.arrow_back_rounded, color: AppColors.onBackground),
            onPressed: _handlePop,
          ),
          title: Text(
            sgStrings().cmAddNewVehicle,
            style: AppTypography.headlineSm.copyWith(
              color: AppColors.onBackground,
            ),
          ),
          centerTitle: false,
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            controller: _scroll,
            padding: const EdgeInsets.all(AppSpacing.margin),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Headline & Description
                  Text(
                    sgStrings().txVehicleDetails,
                    style: AppTypography.headlineSm.copyWith(
                      color: AppColors.primaryText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    sgStrings().txAddANewVehicle,
                    style: AppTypography.bodyMd.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  // Error Banner if present
                  if (_errorMessage != null) ...[
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        color: AppColors.errorContainer.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(
                          AppSpacing.radiusMd,
                        ),
                        border: Border.all(color: AppColors.error),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.error_outline_rounded,
                            color: AppColors.error,
                            size: 20,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: AppTypography.bodyMd.copyWith(
                                color: AppColors.error,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                  ],

                  // Vehicle Type Selector: the server's classes for this market.
                  Text(
                    sgStrings().txCategoryType,
                    style: AppTypography.labelCaps.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  options.when(
                    loading: () => const Padding(
                      padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
                      child: LinearProgressIndicator(),
                    ),
                    error: (e, _) => Row(
                      children: [
                        Expanded(
                          child: Text(
                            sgStrings().vehTypesLoadFailed,
                            style: AppTypography.bodyMd.copyWith(
                              color: AppColors.error,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () =>
                              ref.invalidate(addVehicleOptionsProvider),
                          child: Text(sgStrings().cmRetry),
                        ),
                      ],
                    ),
                    data: (o) => Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: o.types.map((type) {
                        final isSelected = selectedType == type;
                        return ChoiceChip(
                          label: Text(
                            (vehicleClassLabel(type) ?? type),
                            style: SgText.small.copyWith(
                              color: isSelected
                                  ? AppColors.primaryText
                                  : AppColors.onSurfaceVariant,
                              fontWeight: isSelected
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                          selected: isSelected,
                          selectedColor: AppColors.primaryContainer.withValues(
                            alpha: 0.2,
                          ),
                          backgroundColor: AppColors.surfaceContainerHigh,
                          side: BorderSide(
                            color: isSelected
                                ? AppColors.primaryText
                                : AppColors.outlineVariant.withValues(
                                    alpha: 0.2,
                                  ),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              AppSpacing.radiusPill,
                            ),
                          ),
                          onSelected: _isSubmitting
                              ? null
                              : (selected) {
                                  if (selected) {
                                    setState(() => _selectedVehicleType = type);
                                    _loadCatalogue(type);
                                  }
                                },
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  // Inputs Section: make and model come from the catalogue.
                  ..._makeModelPickers(selectedType),
                  const SizedBox(height: AppSpacing.md),

                  _buildInputField(
                    label: sgStrings().vehPlateReg,
                    hint: AddVehicleScreen.plateHint(
                      MarketConfigStore.instance.current.countryCode,
                    ),
                    controller: _plateController,
                    isMono: true,
                    textCapitalization: TextCapitalization.characters,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9]')),
                    ],
                    field: VehicleField.plate,
                    validator: (v) => plateProblem(v, sgStrings()),
                  ),
                  const SizedBox(height: AppSpacing.md),

                  Row(
                    children: [
                      Expanded(
                        child: _buildInputField(
                          label: sgStrings().vehYear,
                          hint: '2023',
                          controller: _yearController,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(4),
                          ],
                          field: VehicleField.year,
                          validator: (v) => o == null
                              ? null
                              : yearProblem(
                                  v,
                                  o.minYear,
                                  o.maxYear,
                                  sgStrings(),
                                ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: _buildInputField(
                          label: sgStrings().vehColor,
                          hint: sgStrings().vehColorHint,
                          controller: _colorController,
                          field: VehicleField.color,
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'Required'
                              : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xl),

                  // Documents Section
                  Text(
                    sgStrings().txVehicleDocuments,
                    style: AppTypography.labelCaps.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),

                  // RC Document Uploader
                  _buildDocumentCard(
                    title: sgStrings().vehRcTitle,
                    subtitle: 'PDF or clear image of original RC booklet/card',
                    isRequired: true,
                    document: _rcDocument,
                    onPick: _pickRcDoc,
                    onClear: () => setState(() => _rcDocument = null),
                  ),
                  const SizedBox(height: AppSpacing.md),

                  // Vehicle Photo Uploader
                  _buildDocumentCard(
                    title: sgStrings().vehPhotoTitle,
                    subtitle: sgStrings().vehPhotoSub,
                    isRequired: false,
                    document: _vehiclePicDocument,
                    onPick: _pickVehiclePic,
                    onClear: () => setState(() => _vehiclePicDocument = null),
                  ),
                  const SizedBox(height: AppSpacing.xl),

                  // Submission Progress Bar if submitting
                  if (_isSubmitting) ...[
                    UploadProgressBar(
                      progress: _uploadProgress,
                      label: _uploadStageMessage,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                  ],

                  // Action Buttons
                  PrimaryButton(
                    text: sgStrings().vehRegister,
                    isLoading: _isSubmitting,
                    onPressed: _isSubmitting ? null : _submit,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  SecondaryButton(
                    text: sgStrings().cmCancel,
                    onPressed: _isSubmitting ? null : _handlePop,
                  ),
                  const SizedBox(height: AppSpacing.xl),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Make and model pickers over the class's catalogue, "Other" last with a
  /// free-text field. They fill the same controllers the form already sends.
  List<Widget> _makeModelPickers(String? type) {
    if (type != null && _catalogueFor != type) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => mounted ? _loadCatalogue(type) : null,
      );
    }
    final l = sgStrings();
    final makes = [
      for (final m in (_catalogue?['makes'] as List? ?? const []))
        m as Map<String, dynamic>,
    ];
    final models = [
      for (final m in makes.where((m) => m['make'] == _make))
        for (final x in m['models'] as List) x as Map<String, dynamic>,
    ];
    Widget pick({
      required Key key,
      required String label,
      required String? value,
      required List<(String, String)> items,
      required ValueChanged<String?> onChanged,
      required String requiredMessage,
    }) => DropdownButtonFormField<String>(
      key: key,
      initialValue: items.any((i) => i.$1 == value) ? value : null,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final (v, t) in items) DropdownMenuItem(value: v, child: Text(t)),
      ],
      onChanged: _isSubmitting ? null : onChanged,
      validator: (v) => v == null ? requiredMessage : null,
    );
    return [
      pick(
        key: const Key('add_make'),
        requiredMessage: l.txBrandIsRequired,
        label: l.vehBrand,
        value: _make,
        items: [
          for (final m in makes) (m['make'] as String, m['make'] as String),
          (_other, l.reqOther),
        ],
        onChanged: (v) => setState(() {
          _make = v;
          _model = null;
          _modelController.clear();
          _makeController.text = v == _other || v == null ? '' : v;
        }),
      ),
      if (_make == _other) ...[
        const SizedBox(height: AppSpacing.md),
        _buildInputField(
          label: l.vehBrand,
          hint: '',
          controller: _makeController,
          field: VehicleField.brand,
          validator: (v) =>
              (v == null || v.trim().isEmpty) ? l.txBrandIsRequired : null,
        ),
      ],
      const SizedBox(height: AppSpacing.md),
      if (_make == _other)
        _buildInputField(
          label: l.vehModelName,
          hint: '',
          controller: _modelController,
          field: VehicleField.model,
          validator: (v) =>
              (v == null || v.trim().isEmpty) ? l.txModelIsRequired : null,
        )
      else ...[
        pick(
          key: const Key('add_model'),
          requiredMessage: l.txModelIsRequired,
          label: l.vehModelName,
          value: _model,
          items: [
            for (final m in models)
              (m['model'] as String, m['model'] as String),
            (_other, l.reqOther),
          ],
          onChanged: (v) => setState(() {
            _model = v;
            _modelController.text = v == _other || v == null ? '' : v;
          }),
        ),
        if (_model == _other) ...[
          const SizedBox(height: AppSpacing.md),
          _buildInputField(
            label: l.vehModelName,
            hint: '',
            controller: _modelController,
            field: VehicleField.model,
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? l.txModelIsRequired : null,
          ),
        ],
      ],
    ];
  }

  Widget _buildInputField({
    required String label,
    required String hint,
    required TextEditingController controller,
    required VehicleField field,
    String? Function(String?)? validator,
    bool isMono = false,
    TextInputType keyboardType = TextInputType.text,
    TextCapitalization textCapitalization = TextCapitalization.words,
    List<TextInputFormatter>? inputFormatters,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTypography.bodyMd.copyWith(
            color: AppColors.onBackground,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        TextFormField(
          controller: controller,
          enabled: !_isSubmitting,
          // The form's own check first, then the server's word for this field.
          validator: (v) => validator?.call(v) ?? _fieldErrors[field],
          onChanged: (_) {
            if (_fieldErrors.remove(field) != null) {
              _formKey.currentState?.validate();
            }
          },
          keyboardType: keyboardType,
          textCapitalization: textCapitalization,
          inputFormatters: inputFormatters,
          style: isMono
              ? AppTypography.dataMono.copyWith(color: AppColors.onBackground)
              : AppTypography.bodyLg.copyWith(color: AppColors.onBackground),
          decoration: InputDecoration(
            // Server and form messages wrap instead of ending in an ellipsis.
            errorMaxLines: 5,
            hintText: hint,
            hintStyle: AppTypography.bodyMd.copyWith(
              color: AppColors.onSurfaceVariant.withValues(alpha: 0.6),
            ),
            filled: true,
            fillColor: AppColors.surfaceContainer,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.margin,
              vertical: AppSpacing.md,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              borderSide: BorderSide(
                color: AppColors.outlineVariant.withValues(alpha: 0.2),
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              borderSide: BorderSide(
                color: AppColors.outlineVariant.withValues(alpha: 0.3),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              borderSide: BorderSide(color: AppColors.primaryText, width: 1.5),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              borderSide: BorderSide(color: AppColors.error),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDocumentCard({
    required String title,
    required String subtitle,
    required bool isRequired,
    required PickedDocument? document,
    required VoidCallback onPick,
    required VoidCallback onClear,
  }) {
    final hasDoc = document != null;

    return GlassPanel(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                hasDoc
                    ? Icons.check_circle_rounded
                    : Icons.file_upload_outlined,
                color: hasDoc ? AppColors.success : AppColors.primaryText,
                size: 20,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  title,
                  style: AppTypography.bodyMd.copyWith(
                    color: AppColors.onBackground,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: isRequired
                      ? AppColors.pendingContainer.withValues(alpha: 0.2)
                      : AppColors.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                  border: Border.all(
                    color: isRequired
                        ? AppColors.primary.withValues(alpha: 0.5)
                        : AppColors.outlineVariant.withValues(alpha: 0.2),
                  ),
                ),
                child: Text(
                  isRequired ? 'Required' : 'Optional',
                  style: AppTypography.labelCaps.copyWith(
                    color: isRequired
                        ? AppColors.primaryText
                        : AppColors.onSurfaceVariant,
                    fontSize: SgText.sizeSmall,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: AppTypography.bodyMd.copyWith(
              color: AppColors.onSurfaceVariant,
              fontSize: SgText.sizeSmall,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          if (hasDoc) ...[
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              decoration: BoxDecoration(
                color: AppColors.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                border: Border.all(
                  color: AppColors.outlineVariant.withValues(alpha: 0.2),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.attachment_rounded,
                    color: AppColors.primaryText,
                    size: 18,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      document.name ?? 'Document',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.bodyMd.copyWith(
                        color: AppColors.onBackground,
                      ),
                    ),
                  ),
                  if (!_isSubmitting)
                    IconButton(
                      icon: Icon(
                        Icons.close_rounded,
                        color: AppColors.error,
                        size: 18,
                      ),
                      onPressed: onClear,
                      tooltip: sgStrings().vehRemoveFile,
                    ),
                ],
              ),
            ),
          ] else ...[
            OutlinedButton.icon(
              icon: const Icon(Icons.upload_file_rounded, size: 18),
              label: Text(
                isRequired
                    ? sgStrings().txUploadDocument
                    : sgStrings().txUploadPhoto,
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primaryText,
                side: BorderSide(
                  color: AppColors.primary.withValues(alpha: 0.6),
                ),
                minimumSize: const Size.fromHeight(44),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                ),
              ),
              onPressed: _isSubmitting ? null : onPick,
            ),
          ],
        ],
      ),
    );
  }
}
