import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/design_system/components/components.dart';
import '../../../core/design_system/tokens/design_tokens.dart';
import '../../../core/routing/app_router.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../learners/learner_models.dart';
import '../../learners/learner_providers.dart';
import '../teacher_models.dart';
import '../teacher_providers.dart';
import '../widgets/teacher_specialisation_tile.dart';
import '../widgets/teacher_verification_status_card.dart';
import '../widgets/teacher_workspace_state_widgets.dart';

/// Teacher onboarding wizard (Increment 3A.2): welcome -> profile ->
/// education context (read-only) -> specialisations (display) ->
/// verification/status. Profile save reuses the editable-only update.
/// The status step also submits verification evidence (upload to the
/// private bucket + `submit_teacher_verification_application` RPC)
/// when the profile is in an eligible state.
class TeacherOnboardingScreen extends ConsumerStatefulWidget {
  const TeacherOnboardingScreen({
    this.startAtVerificationStep = false,
    super.key,
  });

  /// When true (deep link from Teacher Home/Profile), the wizard opens
  /// directly on the final status/verification step instead of welcome.
  final bool startAtVerificationStep;

  @override
  ConsumerState<TeacherOnboardingScreen> createState() =>
      _TeacherOnboardingScreenState();
}

/// One picked verification-evidence file awaiting upload/submission.
class _PickedEvidenceDocument {
  const _PickedEvidenceDocument({
    required this.fileName,
    required this.contentType,
    required this.bytes,
  });

  final String fileName;
  final String contentType;
  final Uint8List bytes;
}

class _TeacherOnboardingScreenState
    extends ConsumerState<TeacherOnboardingScreen> {
  static const _stepCount = 5;

  /// Mirrors the server bounds: 1–20 documents per application and the
  /// bucket's 10 MB per-object limit (PDF/PNG/JPEG only).
  static const _maxEvidenceDocuments = 20;
  static const _maxEvidenceBytes = 10 * 1024 * 1024;
  static const _evidenceContentTypesByExtension = <String, String>{
    'pdf': 'application/pdf',
    'png': 'image/png',
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
  };

  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _bioController = TextEditingController();
  final _qualController = TextEditingController();
  final _notesController = TextEditingController();
  final List<_PickedEvidenceDocument> _evidenceDocuments = [];
  late int _step;
  bool _isSaving = false;
  bool _isSubmittingVerification = false;
  String? _verificationError;
  bool _seeded = false;
  bool get _isDirty =>
      _titleController.text != (_savedTitle ?? '') ||
      _bioController.text != (_savedBio ?? '') ||
      _qualController.text != (_savedQual ?? '');
  String? _savedTitle;
  String? _savedBio;
  String? _savedQual;

  @override
  void initState() {
    super.initState();
    _step = widget.startAtVerificationStep ? _stepCount - 1 : 0;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _bioController.dispose();
    _qualController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _seedOnce(TeacherProfile profile) {
    if (_seeded) return;
    _seeded = true;
    _savedTitle = profile.professionalTitle ?? '';
    _savedBio = profile.biography ?? '';
    _savedQual = profile.qualificationSummary ?? '';
    _titleController.text = _savedTitle!;
    _bioController.text = _savedBio!;
    _qualController.text = _savedQual!;
  }

  Future<bool> _confirmDiscardIfDirty() async {
    if (!_isDirty) return true;
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await AppDialog.show<bool>(
      context: context,
      title: l10n.teacherDiscardChangesTitle,
      description: l10n.teacherDiscardChangesBody,
      confirmLabel: l10n.teacherDiscardAction,
      cancelLabel: l10n.teacherCancelAction,
      isDestructive: true,
    );
    return confirmed == true;
  }

  String? _validateLen(String? value, int max) {
    final l10n = AppLocalizations.of(context)!;
    if (value != null && value.trim().length > max) {
      return l10n.teacherFieldTooLongMessage;
    }
    return null;
  }

  Future<void> _saveProfileStep(TeacherProfile profile) async {
    if (!_formKey.currentState!.validate() || _isSaving) return;
    if (profile.verificationStatus == TeacherVerificationStatus.suspended) {
      setState(() => _step++);
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    setState(() => _isSaving = true);
    try {
      final repository = ref.read(teacherRepositoryProvider);
      if (repository == null) throw StateError('not-configured');
      await repository.updateMyProfile(
        professionalTitle: _titleController.text,
        biography: _bioController.text,
        qualificationSummary: _qualController.text,
        administrativeAreaId: profile.administrativeAreaId,
      );
      _savedTitle = _titleController.text;
      _savedBio = _bioController.text;
      _savedQual = _qualController.text;
      ref.invalidate(myTeacherProfileProvider);
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _step++;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.teacherSaveFailedMessage)));
    }
  }

  void _back() {
    if (_step > 0) setState(() => _step--);
  }

  /// Product policy: suspended teachers are read-only — they cannot
  /// submit verification applications either (a suspension appeal or
  /// reinstatement flow would be a separate, explicitly designed
  /// process). The backend RPC still tolerates suspended by itself;
  /// this client gate is what withholds the submission UI, and the RPC
  /// remains authoritative for every other rule (server rechecks
  /// eligibility, document bounds, own-folder paths and the single
  /// in-progress application rule).
  bool _canSubmitVerification(
    TeacherProfile profile,
    TeacherVerificationApplication? latestApp,
  ) {
    return canSubmitTeacherVerification(
      status: profile.verificationStatus,
      latestApplication: latestApp,
    );
  }

  String? _contentTypeForEvidence(String fileName) {
    final dot = fileName.lastIndexOf('.');
    if (dot < 0 || dot == fileName.length - 1) return null;
    return _evidenceContentTypesByExtension[fileName
        .substring(dot + 1)
        .toLowerCase()];
  }

  Future<void> _addEvidenceDocuments() async {
    if (_isSubmittingVerification) return;
    final l10n = AppLocalizations.of(context)!;
    final picked = await openFiles(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'Verification documents',
          extensions: ['pdf', 'png', 'jpg', 'jpeg'],
          mimeTypes: ['application/pdf', 'image/png', 'image/jpeg'],
        ),
      ],
    );
    if (picked.isEmpty || !mounted) return;

    String? error;
    final additions = <_PickedEvidenceDocument>[];
    for (final file in picked) {
      final contentType = _contentTypeForEvidence(file.name);
      if (contentType == null) {
        error = l10n.teacherVerificationUnsupportedTypeMessage;
        continue;
      }
      final bytes = await file.readAsBytes();
      if (bytes.length > _maxEvidenceBytes) {
        error = l10n.teacherVerificationDocumentTooLargeMessage;
        continue;
      }
      additions.add(
        _PickedEvidenceDocument(
          fileName: file.name,
          contentType: contentType,
          bytes: bytes,
        ),
      );
    }
    if (!mounted) return;

    setState(() {
      _verificationError = error;
      if (_evidenceDocuments.length + additions.length >
          _maxEvidenceDocuments) {
        _verificationError = l10n.teacherVerificationTooManyDocumentsMessage;
        return;
      }
      _evidenceDocuments.addAll(additions);
    });
  }

  void _removeEvidenceDocument(int index) {
    if (_isSubmittingVerification) return;
    setState(() {
      if (index >= 0 && index < _evidenceDocuments.length) {
        _evidenceDocuments.removeAt(index);
      }
      _verificationError = null;
    });
  }

  Future<void> _submitVerificationApplication() async {
    if (_isSubmittingVerification) return;
    final l10n = AppLocalizations.of(context)!;
    if (_evidenceDocuments.isEmpty) {
      setState(
        () => _verificationError = l10n.teacherVerificationNoDocumentsMessage,
      );
      return;
    }
    final repository = ref.read(teacherRepositoryProvider);
    if (repository == null) {
      setState(
        () => _verificationError = l10n.teacherVerificationSubmitFailedMessage,
      );
      return;
    }

    setState(() {
      _isSubmittingVerification = true;
      _verificationError = null;
    });
    try {
      // The repository uploads sequentially, calls the RPC only after
      // every upload succeeds, and deletes any just-uploaded objects
      // if a later upload or the RPC fails (no application recorded
      // with missing evidence, no orphaned objects left behind).
      await repository.submitVerificationApplicationWithUploads(
        evidence: [
          for (final document in _evidenceDocuments)
            (
              bytes: document.bytes,
              fileName: document.fileName,
              contentType: document.contentType,
            ),
        ],
        evidenceNotes: _notesController.text,
      );
      ref.invalidate(myTeacherProfileProvider);
      ref.invalidate(myLatestVerificationApplicationProvider);
      if (!mounted) return;
      setState(() {
        _isSubmittingVerification = false;
        _evidenceDocuments.clear();
        _notesController.clear();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.teacherVerificationSubmittedMessage)),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmittingVerification = false;
        _verificationError = l10n.teacherVerificationSubmitFailedMessage;
      });
    }
  }

  String _stepName(AppLocalizations l10n) => switch (_step) {
    0 => l10n.teacherOnboardingStepWelcome,
    1 => l10n.teacherOnboardingStepProfile,
    2 => l10n.teacherOnboardingStepContext,
    3 => l10n.teacherOnboardingStepSpecialisations,
    _ => l10n.teacherOnboardingStepStatus,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final profileAsync = ref.watch(myTeacherProfileProvider);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || !mounted) return;
        final shouldLeave = await _confirmDiscardIfDirty();
        if (!shouldLeave || !context.mounted) return;
        context.go(AppRoutes.teacher);
      },
      child: Container(
        color: LearnTzColors.background,
        child: profileAsync.when(
          loading: () => const TeacherLoadingState(),
          error: (_, _) => TeacherErrorState(
            onRetry: () => ref.invalidate(myTeacherProfileProvider),
          ),
          data: (profile) {
            if (profile == null) return const TeacherNotProvisionedState();
            _seedOnce(profile);
            return _buildBody(l10n, profile);
          },
        ),
      ),
    );
  }

  Widget _buildBody(AppLocalizations l10n, TeacherProfile profile) {
    final catalogueAsync = ref.watch(educationCatalogProvider);
    final latestAppAsync = ref.watch(myLatestVerificationApplicationProvider);
    final isSuspended =
        profile.verificationStatus == TeacherVerificationStatus.suspended;
    final progressLabel = l10n.teacherOnboardingProgress(
      _step + 1,
      _stepCount,
      _stepName(l10n),
    );
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                container: true,
                label: progressLabel,
                value: '${((_step + 1) / _stepCount * 100).round()}%',
                child: ExcludeSemantics(
                  child: AppProgressBar(
                    value: (_step + 1) / _stepCount,
                    label: progressLabel,
                    showPercentage: true,
                  ),
                ),
              ),
              const SizedBox(height: LearnTzSpacing.lg),
              if (isSuspended) ...[
                const TeacherSuspendedBanner(),
                const SizedBox(height: LearnTzSpacing.md),
              ],
              _buildStep(
                l10n,
                profile,
                catalogueAsync: catalogueAsync,
                latestAppAsync: latestAppAsync,
                isSuspended: isSuspended,
              ),
              const SizedBox(height: LearnTzSpacing.xl),
              _buildNav(l10n, profile),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStep(
    AppLocalizations l10n,
    TeacherProfile profile, {
    required AsyncValue<EducationCatalog> catalogueAsync,
    required AsyncValue<TeacherVerificationApplication?> latestAppAsync,
    bool isSuspended = false,
  }) {
    switch (_step) {
      case 0:
        return _stepShell(
          l10n.teacherOnboardingWelcomeTitle,
          l10n.teacherOnboardingWelcomeBody,
        );
      case 1:
        return _buildProfileStep(l10n, isSuspended: isSuspended);
      case 2:
        return _buildContextStep(l10n, profile, catalogueAsync);
      case 3:
        return _buildSpecialisationsStep(l10n, catalogueAsync);
      default:
        return _buildStatusStep(l10n, profile, latestAppAsync);
    }
  }

  Widget _stepShell(String title, String body) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.school_outlined, size: 40),
          const SizedBox(height: LearnTzSpacing.md),
          Text(
            title,
            style: LearnTzTypography.h3.copyWith(
              color: LearnTzColors.textPrimary,
            ),
          ),
          const SizedBox(height: LearnTzSpacing.sm),
          Text(
            body,
            style: LearnTzTypography.bodyRegular.copyWith(
              color: LearnTzColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileStep(AppLocalizations l10n, {bool isSuspended = false}) {
    return AppCard(
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.teacherOnboardingProfileTitle,
              style: LearnTzTypography.h3.copyWith(
                color: LearnTzColors.textPrimary,
              ),
            ),
            const SizedBox(height: LearnTzSpacing.xs),
            Text(
              l10n.teacherOnboardingProfileBody,
              style: LearnTzTypography.bodyRegular.copyWith(
                color: LearnTzColors.textSecondary,
              ),
            ),
            const SizedBox(height: LearnTzSpacing.lg),
            if (isSuspended) ...[
              Semantics(
                container: true,
                label: l10n.teacherSuspendedReadOnlyBody,
                child: Text(
                  l10n.teacherSuspendedReadOnlyBody,
                  style: LearnTzTypography.bodyRegular.copyWith(
                    color: LearnTzColors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(height: LearnTzSpacing.md),
            ],
            AppTextField(
              label: l10n.teacherProfessionalTitleLabel,
              hint: l10n.teacherProfessionalTitleHint,
              controller: _titleController,
              validator: (v) => _validateLen(v, 80),
              helperText: l10n.teacherFieldLengthCounter(
                _titleController.text.trim().length,
                80,
              ),
              enabled: !isSuspended,
              maxLines: 1,
            ),
            const SizedBox(height: LearnTzSpacing.md),
            AppTextField(
              label: l10n.teacherBiographyLabel,
              hint: l10n.teacherBiographyHint,
              controller: _bioController,
              validator: (v) => _validateLen(v, 1000),
              helperText: l10n.teacherFieldLengthCounter(
                _bioController.text.trim().length,
                1000,
              ),
              enabled: !isSuspended,
              maxLines: 4,
            ),
            const SizedBox(height: LearnTzSpacing.md),
            AppTextField(
              label: l10n.teacherQualificationsLabel,
              hint: l10n.teacherQualificationsHint,
              controller: _qualController,
              validator: (v) => _validateLen(v, 2000),
              helperText: l10n.teacherFieldLengthCounter(
                _qualController.text.trim().length,
                2000,
              ),
              enabled: !isSuspended,
              maxLines: 5,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContextStep(
    AppLocalizations l10n,
    TeacherProfile profile,
    AsyncValue<EducationCatalog> catalogueAsync,
  ) {
    final catalogue = catalogueAsync.asData?.value;
    final countryName =
        catalogue?.country(profile.countryCode)?.name ??
        (catalogueAsync.hasError
            ? l10n.teacherUnknownValue
            : profile.countryCode);
    final systemName =
        catalogue?.system(profile.educationSystemId)?.name ??
        (profile.educationSystemId == null
            ? l10n.teacherNotSet
            : l10n.teacherUnknownValue);
    final schoolName =
        catalogue?.school(profile.schoolId)?.name ??
        (profile.schoolId == null
            ? l10n.teacherNotSet
            : l10n.teacherUnknownValue);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.teacherOnboardingContextTitle,
            style: LearnTzTypography.h3.copyWith(
              color: LearnTzColors.textPrimary,
            ),
          ),
          const SizedBox(height: LearnTzSpacing.xs),
          Text(
            l10n.teacherOnboardingContextBody,
            style: LearnTzTypography.bodyRegular.copyWith(
              color: LearnTzColors.textSecondary,
            ),
          ),
          const SizedBox(height: LearnTzSpacing.lg),
          if (catalogueAsync.hasError) ...[
            Text(
              l10n.teacherCatalogueUnavailableBody,
              style: LearnTzTypography.bodySmall.copyWith(
                color: LearnTzColors.textSecondary,
              ),
            ),
            const SizedBox(height: LearnTzSpacing.sm),
          ],
          _ReadOnlyRow(label: l10n.teacherCountryLabel, value: countryName),
          _ReadOnlyRow(
            label: l10n.teacherEducationSystemLabel,
            value: systemName,
          ),
          _ReadOnlyRow(label: l10n.teacherSchoolLabel, value: schoolName),
          _ReadOnlyRow(
            label: l10n.teacherAdministrativeAreaLabel,
            value: profile.administrativeAreaId ?? l10n.teacherNotSet,
          ),
        ],
      ),
    );
  }

  Widget _buildSpecialisationsStep(
    AppLocalizations l10n,
    AsyncValue<EducationCatalog> catalogueAsync,
  ) {
    final catalogue = catalogueAsync.asData?.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.teacherOnboardingSpecialisationsTitle,
          style: LearnTzTypography.h3.copyWith(
            color: LearnTzColors.textPrimary,
          ),
        ),
        const SizedBox(height: LearnTzSpacing.xs),
        Text(
          l10n.teacherOnboardingSpecialisationsBody,
          style: LearnTzTypography.bodyRegular.copyWith(
            color: LearnTzColors.textSecondary,
          ),
        ),
        const SizedBox(height: LearnTzSpacing.lg),
        ref
            .watch(myTeacherSpecialisationsProvider)
            .when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (_, _) => TeacherSectionError(
                body: l10n.teacherSpecialisationsLoadFailedBody,
                onRetry: () => ref.invalidate(myTeacherSpecialisationsProvider),
              ),
              data: (items) {
                if (items.isEmpty) {
                  return Text(
                    l10n.teacherSpecialisationsEmpty,
                    style: LearnTzTypography.bodyRegular.copyWith(
                      color: LearnTzColors.textSecondary,
                    ),
                  );
                }
                return Column(
                  children: [
                    for (final spec in items) ...[
                      TeacherSpecialisationTile(
                        specialisation: spec,
                        levelName: catalogue
                            ?.level(spec.educationLevelId)
                            ?.name,
                        gradeName: spec.gradeId == null
                            ? null
                            : catalogue?.grade(spec.gradeId)?.name,
                      ),
                      const SizedBox(height: LearnTzSpacing.sm),
                    ],
                  ],
                );
              },
            ),
      ],
    );
  }

  Widget _buildStatusStep(
    AppLocalizations l10n,
    TeacherProfile profile,
    AsyncValue<TeacherVerificationApplication?> latestAppAsync,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.teacherOnboardingStatusTitle,
          style: LearnTzTypography.h3.copyWith(
            color: LearnTzColors.textPrimary,
          ),
        ),
        const SizedBox(height: LearnTzSpacing.xs),
        Text(
          l10n.teacherOnboardingStatusBody,
          style: LearnTzTypography.bodyRegular.copyWith(
            color: LearnTzColors.textSecondary,
          ),
        ),
        const SizedBox(height: LearnTzSpacing.md),
        Text(
          l10n.teacherOnboardingVerificationBody,
          style: LearnTzTypography.bodyRegular.copyWith(
            color: LearnTzColors.textSecondary,
          ),
        ),
        const SizedBox(height: LearnTzSpacing.lg),
        latestAppAsync.when(
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (_, _) => TeacherSectionError(
            body: l10n.teacherLatestApplicationLoadFailedBody,
            onRetry: () =>
                ref.invalidate(myLatestVerificationApplicationProvider),
          ),
          data: (latestApp) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TeacherVerificationStatusCard(
                status: profile.verificationStatus,
                latestApplication: latestApp,
              ),
              if (profile.verificationStatus ==
                  TeacherVerificationStatus.suspended) ...[
                const SizedBox(height: LearnTzSpacing.lg),
                Semantics(
                  container: true,
                  label: l10n.teacherVerificationSuspendedBody,
                  child: Text(
                    l10n.teacherVerificationSuspendedBody,
                    style: LearnTzTypography.bodyRegular.copyWith(
                      color: LearnTzColors.textSecondary,
                    ),
                  ),
                ),
              ] else if (_canSubmitVerification(profile, latestApp)) ...[
                const SizedBox(height: LearnTzSpacing.lg),
                _buildVerificationSubmission(l10n),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// Verification-evidence submission (status step only): document
  /// picker + picked-file list, optional reviewer notes, and the
  /// submit action. Rendered only when [_canSubmitVerification]
  /// passes; the RPC remains authoritative.
  Widget _buildVerificationSubmission(AppLocalizations l10n) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.teacherVerificationSubmitTitle,
            style: LearnTzTypography.h3.copyWith(
              color: LearnTzColors.textPrimary,
            ),
          ),
          const SizedBox(height: LearnTzSpacing.xs),
          Text(
            l10n.teacherVerificationSubmitBody,
            style: LearnTzTypography.bodyRegular.copyWith(
              color: LearnTzColors.textSecondary,
            ),
          ),
          const SizedBox(height: LearnTzSpacing.md),
          if (_verificationError != null) ...[
            Text(
              _verificationError!,
              style: LearnTzTypography.bodyRegular.copyWith(
                color: LearnTzColors.error,
              ),
            ),
            const SizedBox(height: LearnTzSpacing.sm),
          ],
          for (var i = 0; i < _evidenceDocuments.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: LearnTzSpacing.xs),
              child: Row(
                children: [
                  const Icon(Icons.description_outlined, size: 20),
                  const SizedBox(width: LearnTzSpacing.xs),
                  Expanded(
                    child: Text(
                      _evidenceDocuments[i].fileName,
                      style: LearnTzTypography.bodyRegular.copyWith(
                        color: LearnTzColors.textPrimary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.teacherVerificationRemoveDocumentAction,
                    onPressed: _isSubmittingVerification
                        ? null
                        : () => _removeEvidenceDocument(i),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
          AppButton(
            label: l10n.teacherVerificationAddDocumentsAction,
            variant: AppButtonVariant.outlined,
            icon: Icons.upload_file_outlined,
            isFullWidth: true,
            onPressed: _isSubmittingVerification ? null : _addEvidenceDocuments,
          ),
          const SizedBox(height: LearnTzSpacing.md),
          AppTextField(
            label: l10n.teacherVerificationNotesLabel,
            hint: l10n.teacherVerificationNotesHint,
            controller: _notesController,
            enabled: !_isSubmittingVerification,
            maxLines: 3,
          ),
          const SizedBox(height: LearnTzSpacing.md),
          AppButton(
            label: l10n.teacherVerificationSubmitAction,
            icon: Icons.send_outlined,
            isFullWidth: true,
            isLoading: _isSubmittingVerification,
            onPressed: _isSubmittingVerification
                ? null
                : _submitVerificationApplication,
          ),
        ],
      ),
    );
  }

  Widget _buildNav(AppLocalizations l10n, TeacherProfile profile) {
    final isLast = _step == _stepCount - 1;
    return Row(
      children: [
        if (_step > 0) ...[
          Expanded(
            child: AppButton(
              label: l10n.teacherBackAction,
              variant: AppButtonVariant.outlined,
              isFullWidth: true,
              onPressed: _isSaving ? null : _back,
            ),
          ),
          const SizedBox(width: LearnTzSpacing.md),
        ],
        Expanded(
          child: AppButton(
            label: isLast
                ? l10n.teacherFinishAction
                : l10n.teacherContinueAction,
            isFullWidth: true,
            isLoading: _isSaving,
            onPressed: isLast
                ? () => context.go(AppRoutes.teacher)
                : _step == 1
                ? () => _saveProfileStep(profile)
                : () => setState(() => _step++),
          ),
        ),
      ],
    );
  }
}

class _ReadOnlyRow extends StatelessWidget {
  const _ReadOnlyRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final labelStyle = LearnTzTypography.caption.copyWith(
      color: LearnTzColors.textSecondary,
      fontWeight: FontWeight.w600,
    );
    final valueStyle = LearnTzTypography.bodyRegular.copyWith(
      color: LearnTzColors.textPrimary,
    );
    return Semantics(
      container: true,
      label: '$label: $value',
      child: Padding(
        padding: const EdgeInsets.only(bottom: LearnTzSpacing.sm),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final narrow = constraints.maxWidth < 520 || label.length > 24;
            if (narrow) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: labelStyle),
                  const SizedBox(height: 2),
                  Text(value, style: valueStyle),
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 170, child: Text(label, style: labelStyle)),
                Expanded(child: Text(value, style: valueStyle)),
              ],
            );
          },
        ),
      ),
    );
  }
}
