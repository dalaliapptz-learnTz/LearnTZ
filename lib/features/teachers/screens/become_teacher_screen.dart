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
import '../widgets/teacher_workspace_state_widgets.dart';

/// "Become a Teacher" (Increment A1): self-service application for teacher
/// access. The signed-in user picks an education scope (country → system →
/// curriculum → level → optional grade → published subject, optional
/// school) plus optional free text, and submits via the server RPCs.
///
/// Authority boundary: submitting NEVER creates a `teacher_profiles` row.
/// Approval provisions one server-side via `provision_teacher_profile` as
/// `unverified`; verification (documents) stays a separate step in the
/// teacher workspace. The server re-validates the full scope tuple on
/// every submit/update; the cascade here is presentation only.
class BecomeTeacherScreen extends ConsumerStatefulWidget {
  const BecomeTeacherScreen({super.key});

  @override
  ConsumerState<BecomeTeacherScreen> createState() =>
      _BecomeTeacherScreenState();
}

class _BecomeTeacherScreenState extends ConsumerState<BecomeTeacherScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _qualificationController = TextEditingController();
  final _statementController = TextEditingController();

  String? _countryCode;
  String? _educationSystemId;
  String? _curriculumId;
  String? _educationLevelId;

  /// Null means level-wide (no specific grade). [_gradeTouched] separates
  /// "not chosen yet" from an explicit level-wide choice once a level is
  /// selected: until the user interacts, the grade field stays unset and
  /// the subject scope uses the level-wide tuple only after explicit
  /// choice (or when seeding an existing application).
  String? _gradeId;
  bool _gradeTouched = false;

  String? _subjectId;
  String? _schoolId;

  bool _isBusy = false;

  /// Application id the form was last seeded from; reseeding happens only
  /// when the server row changes identity, never on rebuilds (dirty edits
  /// are preserved), mirroring `TeacherProfileScreen` seeding.
  String? _seededApplicationId;

  @override
  void dispose() {
    _titleController.dispose();
    _qualificationController.dispose();
    _statementController.dispose();
    super.dispose();
  }

  void _seedFromApplication(TeacherAccessApplication? application) {
    if (application == null) {
      if (_seededApplicationId != null) {
        _seededApplicationId = null;
        _resetForm();
      }
      return;
    }
    if (_seededApplicationId == application.id) return;
    _seededApplicationId = application.id;
    _countryCode = application.countryCode;
    _educationSystemId = application.educationSystemId;
    _curriculumId = application.curriculumId;
    _educationLevelId = application.educationLevelId;
    _gradeId = application.gradeId;
    _gradeTouched = true;
    _subjectId = application.subjectId;
    _schoolId = application.schoolId;
    _titleController.text = application.professionalTitle ?? '';
    _qualificationController.text = application.qualificationSummary ?? '';
    _statementController.text = application.statement ?? '';
  }

  void _resetForm() {
    _countryCode = null;
    _educationSystemId = null;
    _curriculumId = null;
    _educationLevelId = null;
    _gradeId = null;
    _gradeTouched = false;
    _subjectId = null;
    _schoolId = null;
    _titleController.clear();
    _qualificationController.clear();
    _statementController.clear();
  }

  bool get _scopeComplete =>
      _countryCode != null &&
      _educationSystemId != null &&
      _curriculumId != null &&
      _educationLevelId != null &&
      _gradeTouched &&
      _subjectId != null;

  ({
    String countryCode,
    String curriculumId,
    String educationLevelId,
    String? gradeId,
  })?
  get _subjectScope {
    if (_countryCode == null ||
        _curriculumId == null ||
        _educationLevelId == null) {
      return null;
    }
    if (!_gradeTouched) return null;
    return (
      countryCode: _countryCode!,
      curriculumId: _curriculumId!,
      educationLevelId: _educationLevelId!,
      gradeId: _gradeId,
    );
  }

  String? _validateLen(String? value, int max) {
    final l10n = AppLocalizations.of(context)!;
    if (value != null && value.trim().length > max) {
      return l10n.teacherFieldTooLongMessage;
    }
    return null;
  }

  Future<void> _submit({required bool isUpdate}) async {
    if (_isBusy) return;
    final l10n = AppLocalizations.of(context)!;
    if (!_scopeComplete) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.becomeTeacherNoInvalidScopeMessage)),
      );
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isBusy = true);
    try {
      final repository = ref.read(teacherRepositoryProvider);
      if (repository == null) throw StateError('not-configured');
      if (isUpdate) {
        await repository.updateTeacherAccessApplication(
          countryCode: _countryCode!,
          educationSystemId: _educationSystemId!,
          curriculumId: _curriculumId!,
          educationLevelId: _educationLevelId!,
          gradeId: _gradeId,
          subjectId: _subjectId!,
          schoolId: _schoolId,
          professionalTitle: _titleController.text,
          qualificationSummary: _qualificationController.text,
          statement: _statementController.text,
        );
      } else {
        await repository.submitTeacherAccessApplication(
          countryCode: _countryCode!,
          educationSystemId: _educationSystemId!,
          curriculumId: _curriculumId!,
          educationLevelId: _educationLevelId!,
          gradeId: _gradeId,
          subjectId: _subjectId!,
          schoolId: _schoolId,
          professionalTitle: _titleController.text,
          qualificationSummary: _qualificationController.text,
          statement: _statementController.text,
        );
      }
      ref.invalidate(myTeacherAccessApplicationProvider);
      if (!mounted) return;
      setState(() => _isBusy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isUpdate
                ? l10n.becomeTeacherSavedMessage
                : l10n.becomeTeacherSubmittedMessage,
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.becomeTeacherSubmitFailedMessage)),
      );
    }
  }

  Future<void> _resubmit() async {
    if (_isBusy) return;
    final l10n = AppLocalizations.of(context)!;
    setState(() => _isBusy = true);
    try {
      final repository = ref.read(teacherRepositoryProvider);
      if (repository == null) throw StateError('not-configured');
      await repository.resubmitTeacherAccessApplication();
      ref.invalidate(myTeacherAccessApplicationProvider);
      if (!mounted) return;
      setState(() => _isBusy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.becomeTeacherResubmittedMessage)),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.becomeTeacherSubmitFailedMessage)),
      );
    }
  }

  Future<void> _withdraw() async {
    if (_isBusy) return;
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await AppDialog.show<bool>(
      context: context,
      title: l10n.becomeTeacherWithdrawConfirmTitle,
      description: l10n.becomeTeacherWithdrawConfirmBody,
      confirmLabel: l10n.becomeTeacherWithdrawAction,
      cancelLabel: l10n.teacherCancelAction,
      isDestructive: true,
    );
    if (confirmed != true || !mounted) return;
    setState(() => _isBusy = true);
    try {
      final repository = ref.read(teacherRepositoryProvider);
      if (repository == null) throw StateError('not-configured');
      await repository.withdrawTeacherAccessApplication();
      ref.invalidate(myTeacherAccessApplicationProvider);
      if (!mounted) return;
      setState(() => _isBusy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.becomeTeacherWithdrawnMessage)),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.becomeTeacherSubmitFailedMessage)),
      );
    }
  }

  String _statusLabel(
    AppLocalizations l10n,
    TeacherAccessApplicationStatus s,
  ) => switch (s) {
    TeacherAccessApplicationStatus.submitted =>
      l10n.becomeTeacherStatusSubmitted,
    TeacherAccessApplicationStatus.underReview =>
      l10n.becomeTeacherStatusUnderReview,
    TeacherAccessApplicationStatus.returnedForCorrection =>
      l10n.becomeTeacherStatusReturned,
    TeacherAccessApplicationStatus.approved => l10n.becomeTeacherStatusApproved,
    TeacherAccessApplicationStatus.rejected => l10n.becomeTeacherStatusRejected,
    TeacherAccessApplicationStatus.withdrawn =>
      l10n.becomeTeacherStatusWithdrawn,
  };

  AppBadgeVariant _statusVariant(TeacherAccessApplicationStatus s) =>
      switch (s) {
        TeacherAccessApplicationStatus.submitted => AppBadgeVariant.info,
        TeacherAccessApplicationStatus.underReview => AppBadgeVariant.info,
        TeacherAccessApplicationStatus.returnedForCorrection =>
          AppBadgeVariant.warning,
        TeacherAccessApplicationStatus.approved => AppBadgeVariant.success,
        TeacherAccessApplicationStatus.rejected => AppBadgeVariant.error,
        TeacherAccessApplicationStatus.withdrawn => AppBadgeVariant.neutral,
      };

  String _reviewerReason(AppLocalizations l10n, String? reason) {
    final trimmed = (reason ?? '').trim();
    return trimmed.isEmpty ? l10n.becomeTeacherNoReviewerNote : trimmed;
  }

  String _statusBody(AppLocalizations l10n, TeacherAccessApplication app) =>
      switch (app.status) {
        TeacherAccessApplicationStatus.submitted =>
          l10n.becomeTeacherStatusSubmittedBody,
        TeacherAccessApplicationStatus.underReview =>
          l10n.becomeTeacherStatusUnderReviewBody,
        TeacherAccessApplicationStatus.returnedForCorrection =>
          l10n.becomeTeacherStatusReturnedBody(
            _reviewerReason(l10n, app.reviewReason),
          ),
        TeacherAccessApplicationStatus.approved =>
          l10n.becomeTeacherStatusApprovedBody,
        TeacherAccessApplicationStatus.rejected =>
          l10n.becomeTeacherStatusRejectedBody(
            _reviewerReason(l10n, app.reviewReason),
          ),
        TeacherAccessApplicationStatus.withdrawn =>
          l10n.becomeTeacherStatusWithdrawnBody,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final applicationAsync = ref.watch(myTeacherAccessApplicationProvider);
    final profileAsync = ref.watch(myTeacherProfileProvider);
    final catalogueAsync = ref.watch(educationCatalogProvider);

    return Container(
      color: LearnTzColors.background,
      child: applicationAsync.when(
        loading: () => const TeacherLoadingState(),
        // A load failure is NOT "never applied": retryable error instead.
        error: (_, _) => TeacherErrorState(
          title: l10n.becomeTeacherLoadFailedTitle,
          body: l10n.becomeTeacherLoadFailedBody,
          onRetry: () => ref.invalidate(myTeacherAccessApplicationProvider),
        ),
        data: (application) {
          _seedFromApplication(application);
          // Already provisioned (e.g. approved earlier by an admin): the
          // workspace entry is the truth, regardless of application state.
          final profile = profileAsync.asData?.value;
          if (profile != null) {
            return _buildProvisionedBody(l10n, profile);
          }
          return catalogueAsync.when(
            loading: () => const TeacherLoadingState(),
            error: (_, _) => TeacherErrorState(
              onRetry: () => ref.invalidate(educationCatalogProvider),
            ),
            data: (catalogue) => _buildBody(l10n, catalogue, application),
          );
        },
      ),
    );
  }

  Widget _buildProvisionedBody(AppLocalizations l10n, TeacherProfile profile) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(l10n),
              const SizedBox(height: 14),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.check_circle_outline,
                          color: LearnTzColors.secondary,
                          size: 24,
                        ),
                        const SizedBox(width: LearnTzSpacing.sm),
                        Expanded(
                          child: Text(
                            l10n.becomeTeacherStatusApproved,
                            style: LearnTzTypography.h4.copyWith(
                              color: LearnTzColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: LearnTzSpacing.sm),
                    Text(
                      l10n.becomeTeacherStatusApprovedBody,
                      style: LearnTzTypography.bodyRegular.copyWith(
                        color: LearnTzColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: LearnTzSpacing.md),
                    AppButton(
                      label: l10n.becomeTeacherOpenWorkspaceAction,
                      icon: Icons.school_outlined,
                      onPressed: () => context.push(AppRoutes.teacher),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(AppLocalizations l10n) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.becomeTeacherTitle,
            style: LearnTzTypography.h3.copyWith(
              color: LearnTzColors.textPrimary,
            ),
          ),
          const SizedBox(height: LearnTzSpacing.xs),
          Text(
            l10n.becomeTeacherBody,
            style: LearnTzTypography.bodyRegular.copyWith(
              color: LearnTzColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(
    AppLocalizations l10n,
    EducationCatalog catalogue,
    TeacherAccessApplication? application,
  ) {
    final status = application?.status;
    final showForm =
        application == null ||
        status == TeacherAccessApplicationStatus.returnedForCorrection ||
        status == TeacherAccessApplicationStatus.rejected ||
        status == TeacherAccessApplicationStatus.withdrawn ||
        // Editable while submitted (server accepts update from submitted);
        // under_review stays read-only until the reviewer decides.
        status == TeacherAccessApplicationStatus.submitted;
    final isUpdate =
        application != null &&
        (status == TeacherAccessApplicationStatus.submitted ||
            status == TeacherAccessApplicationStatus.returnedForCorrection);

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(l10n),
              if (application != null) ...[
                const SizedBox(height: 14),
                _buildStatusCard(l10n, application),
              ],
              if (showForm) ...[
                const SizedBox(height: 14),
                _buildFormCard(
                  l10n,
                  catalogue,
                  isUpdate: isUpdate,
                  application: application,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusCard(AppLocalizations l10n, TeacherAccessApplication app) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.becomeTeacherApplyTitle,
                  style: LearnTzTypography.h4.copyWith(
                    color: LearnTzColors.textPrimary,
                  ),
                ),
              ),
              AppBadge(
                label: _statusLabel(l10n, app.status),
                variant: _statusVariant(app.status),
                size: AppBadgeSize.sm,
              ),
            ],
          ),
          const SizedBox(height: LearnTzSpacing.sm),
          Text(
            _statusBody(l10n, app),
            style: LearnTzTypography.bodyRegular.copyWith(
              color: LearnTzColors.textSecondary,
            ),
          ),
          if (app.status.isActive) ...[
            const SizedBox(height: LearnTzSpacing.md),
            Wrap(
              spacing: LearnTzSpacing.sm,
              runSpacing: LearnTzSpacing.sm,
              children: [
                if (app.status ==
                    TeacherAccessApplicationStatus.returnedForCorrection)
                  AppButton(
                    label: l10n.becomeTeacherResubmitAction,
                    size: AppButtonSize.md,
                    icon: Icons.send_outlined,
                    isLoading: _isBusy,
                    onPressed: _isBusy ? null : _resubmit,
                  ),
                AppButton(
                  label: l10n.becomeTeacherWithdrawAction,
                  size: AppButtonSize.md,
                  variant: AppButtonVariant.outlined,
                  icon: Icons.undo_outlined,
                  onPressed: _isBusy ? null : _withdraw,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFormCard(
    AppLocalizations l10n,
    EducationCatalog catalogue, {
    required bool isUpdate,
    required TeacherAccessApplication? application,
  }) {
    final systems = catalogue.systemsForCountry(_countryCode);
    final curricula = catalogue.curriculaForSystem(_educationSystemId);
    final levels = catalogue.levelsForCurriculum(_curriculumId);
    final grades = catalogue.gradesForLevel(_educationLevelId);
    final schools = catalogue.schoolsForSystem(
      _countryCode,
      _educationSystemId,
    );
    final subjectScope = _subjectScope;

    return AppCard(
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.becomeTeacherApplyTitle,
              style: LearnTzTypography.h4.copyWith(
                color: LearnTzColors.textPrimary,
              ),
            ),
            const SizedBox(height: LearnTzSpacing.xs),
            Text(
              l10n.becomeTeacherApplyIntro,
              style: LearnTzTypography.bodySmall.copyWith(
                color: LearnTzColors.textSecondary,
              ),
            ),
            const SizedBox(height: LearnTzSpacing.md),
            _dropdown(
              keyPrefix: 'country',
              label: l10n.teacherCountryLabel,
              value: _countryCode,
              items: [for (final c in catalogue.countries) (c.code, c.name)],
              seeded: application?.countryCode,
              seededLabel: catalogue.country(application?.countryCode)?.name,
              onChanged: (v) => setState(() {
                _countryCode = v;
                _educationSystemId = null;
                _curriculumId = null;
                _educationLevelId = null;
                _gradeId = null;
                _gradeTouched = false;
                _subjectId = null;
                _schoolId = null;
              }),
            ),
            _dropdown(
              keyPrefix: 'system',
              label: l10n.teacherEducationSystemLabel,
              value: _educationSystemId,
              items: [for (final s in systems) (s.id, s.name)],
              seeded: application?.educationSystemId,
              seededLabel: catalogue
                  .system(application?.educationSystemId)
                  ?.name,
              onChanged: _countryCode == null
                  ? null
                  : (v) => setState(() {
                      _educationSystemId = v;
                      _curriculumId = null;
                      _educationLevelId = null;
                      _gradeId = null;
                      _gradeTouched = false;
                      _subjectId = null;
                      _schoolId = null;
                    }),
            ),
            _dropdown(
              keyPrefix: 'curriculum',
              label: l10n.teacherScopeCurriculumLabel,
              value: _curriculumId,
              items: [for (final c in curricula) (c.id, c.name)],
              seeded: application?.curriculumId,
              seededLabel: catalogue
                  .curriculum(application?.curriculumId)
                  ?.name,
              onChanged: _educationSystemId == null
                  ? null
                  : (v) => setState(() {
                      _curriculumId = v;
                      _educationLevelId = null;
                      _gradeId = null;
                      _gradeTouched = false;
                      _subjectId = null;
                    }),
            ),
            _dropdown(
              keyPrefix: 'level',
              label: l10n.becomeTeacherDegreeLabel,
              value: _educationLevelId,
              items: [for (final l in levels) (l.id, l.name)],
              seeded: application?.educationLevelId,
              seededLabel: catalogue.level(application?.educationLevelId)?.name,
              onChanged: _curriculumId == null
                  ? null
                  : (v) => setState(() {
                      _educationLevelId = v;
                      _gradeId = null;
                      _gradeTouched = false;
                      _subjectId = null;
                    }),
            ),
            _dropdown(
              keyPrefix: 'grade',
              label: l10n.teacherScopeGradeLabel,
              value: _gradeTouched ? (_gradeId ?? '') : null,
              items: [
                ('', l10n.becomeTeacherLevelWideHint),
                for (final g in grades) (g.id, g.name),
              ],
              seeded: null,
              seededLabel: null,
              onChanged: _educationLevelId == null
                  ? null
                  : (v) => setState(() {
                      _gradeTouched = true;
                      _gradeId = (v == null || v.isEmpty) ? null : v;
                      _subjectId = null;
                    }),
            ),
            if (subjectScope != null)
              _buildSubjectsSection(l10n, subjectScope, application)
            else
              _dropdown(
                keyPrefix: 'subject',
                label: l10n.teacherScopeSubjectLabel,
                value: null,
                items: const [],
                seeded: null,
                seededLabel: null,
                onChanged: null,
              ),
            _dropdown(
              keyPrefix: 'school',
              label: l10n.teacherSchoolLabel,
              value: _schoolId ?? '',
              items: [
                ('', l10n.becomeTeacherSchoolNone),
                for (final s in schools) (s.id, s.name),
              ],
              seeded: application?.schoolId,
              seededLabel: catalogue.school(application?.schoolId)?.name,
              onChanged: _educationSystemId == null
                  ? null
                  : (v) => setState(() {
                      _schoolId = (v == null || v.isEmpty) ? null : v;
                    }),
            ),
            const SizedBox(height: LearnTzSpacing.md),
            AppTextField(
              label: l10n.becomeTeacherProfessionalTitleLabel,
              hint: l10n.becomeTeacherProfessionalTitleHint,
              controller: _titleController,
              validator: (v) => _validateLen(v, 80),
              helperText: l10n.teacherFieldLengthCounter(
                _titleController.text.trim().length,
                80,
              ),
            ),
            const SizedBox(height: LearnTzSpacing.md),
            AppTextField(
              label: l10n.becomeTeacherQualificationLabel,
              hint: l10n.becomeTeacherQualificationHint,
              controller: _qualificationController,
              validator: (v) => _validateLen(v, 2000),
              helperText: l10n.teacherFieldLengthCounter(
                _qualificationController.text.trim().length,
                2000,
              ),
              maxLines: 4,
            ),
            const SizedBox(height: LearnTzSpacing.md),
            AppTextField(
              label: l10n.becomeTeacherStatementLabel,
              hint: l10n.becomeTeacherStatementHint,
              controller: _statementController,
              validator: (v) => _validateLen(v, 1000),
              helperText: l10n.teacherFieldLengthCounter(
                _statementController.text.trim().length,
                1000,
              ),
              maxLines: 3,
            ),
            const SizedBox(height: LearnTzSpacing.lg),
            AppButton(
              label: isUpdate
                  ? l10n.becomeTeacherSaveAction
                  : l10n.becomeTeacherSubmitAction,
              icon: Icons.send_outlined,
              isFullWidth: true,
              isLoading: _isBusy,
              onPressed: _isBusy ? null : () => _submit(isUpdate: isUpdate),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSubjectsSection(
    AppLocalizations l10n,
    ({
      String countryCode,
      String curriculumId,
      String educationLevelId,
      String? gradeId,
    })
    scope,
    TeacherAccessApplication? application,
  ) {
    final subjectsAsync = ref.watch(teacherAccessSubjectsProvider(scope));
    return subjectsAsync.when(
      loading: () => _dropdown(
        keyPrefix: 'subject',
        label: l10n.teacherScopeSubjectLabel,
        value: null,
        items: const [],
        seeded: null,
        seededLabel: null,
        onChanged: null,
      ),
      error: (_, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TeacherSectionError(
            body: l10n.becomeTeacherSubjectsLoadFailedBody,
            onRetry: () => ref.invalidate(teacherAccessSubjectsProvider(scope)),
          ),
          const SizedBox(height: LearnTzSpacing.sm),
        ],
      ),
      data: (subjects) {
        if (subjects.isEmpty) {
          return Padding(
            padding: const EdgeInsets.only(bottom: LearnTzSpacing.md),
            child: Text(
              l10n.becomeTeacherNoMatchingSubjectBody,
              style: LearnTzTypography.bodySmall.copyWith(
                color: LearnTzColors.textSecondary,
              ),
            ),
          );
        }
        // Keep a seeded subject visible/selectable even if it no longer
        // appears in the published list (e.g. unpublished since): the
        // server re-validates on save; silently dropping it would lose
        // the application's identity.
        final seededId = application?.subjectId;
        final seededMissing =
            seededId != null &&
            _subjectId == seededId &&
            !subjects.any((s) => s.id == seededId);
        return _dropdown(
          keyPrefix: 'subject',
          label: l10n.teacherScopeSubjectLabel,
          value: _subjectId,
          items: [
            for (final s in subjects) (s.id, s.name),
            if (seededMissing) (seededId, seededId),
          ],
          seeded: seededMissing ? seededId : null,
          seededLabel: seededMissing ? seededId : null,
          onChanged: _isBusy ? null : (v) => setState(() => _subjectId = v),
        );
      },
    );
  }

  /// One cascade dropdown with a visible label (≥48dp touch target via
  /// [LearnTzSpacing.mobileMinTouchTarget]) and a seeded-value fallback:
  /// when the current value is absent from [items] (stale catalogue or a
  /// not-yet-loaded list), a synthetic `(seeded, seededLabel)` item keeps
  /// the selection intact instead of crashing the dropdown invariant.
  Widget _dropdown({
    required String keyPrefix,
    required String label,
    required String? value,
    required List<(String, String)> items,
    required String? seeded,
    required String? seededLabel,
    required ValueChanged<String?>? onChanged,
  }) {
    final hasSeededValue =
        seeded != null &&
        value == seeded &&
        !items.any((item) => item.$1 == seeded);
    final effectiveItems = hasSeededValue
        ? [
            ...items,
            (
              seeded,
              (seededLabel ?? '').trim().isEmpty ? seeded : seededLabel!,
            ),
          ]
        : items;
    final hint = value == null ? label : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: LearnTzSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: LearnTzTypography.bodyRegular.copyWith(
              fontWeight: FontWeight.w600,
              color: LearnTzColors.textPrimary,
            ),
          ),
          const SizedBox(height: LearnTzSpacing.xs),
          ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: LearnTzSpacing.mobileMinTouchTarget,
            ),
            child: DropdownButtonFormField<String>(
              key: ValueKey('$keyPrefix-$value'),
              isExpanded: true,
              initialValue: value,
              hint: hint == null ? null : Text(hint),
              decoration: InputDecoration(
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                border: OutlineInputBorder(
                  borderRadius: LearnTzRadii.borderMd,
                  borderSide: const BorderSide(color: LearnTzColors.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: LearnTzRadii.borderMd,
                  borderSide: const BorderSide(color: LearnTzColors.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: LearnTzRadii.borderMd,
                  borderSide: const BorderSide(
                    color: LearnTzColors.primary,
                    width: 2,
                  ),
                ),
              ),
              items: [
                for (final (itemValue, itemLabel) in effectiveItems)
                  DropdownMenuItem(
                    value: itemValue,
                    child: Text(itemLabel, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}
