import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/design_system/components/components.dart';
import '../../../core/design_system/tokens/design_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../teachers/teacher_models.dart';
import '../teacher_access_admin_models.dart';
import '../teacher_access_admin_providers.dart';

/// Opens a URL externally (the CV signed URL). Injectable so widget tests
/// can record calls without a platform channel.
typedef TeacherAccessCvOpener = Future<bool> Function(Uri uri);

Future<bool> _defaultCvOpener(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

/// Single-application review screen for the Become a Teacher queue.
///
/// Displays the applicant, their education scope (country, system,
/// curriculum, level, optional grade/school), selected subjects (up to
/// two), the attached CV (private signed-URL access only — never a public
/// URL), previous decisions and the immutable audit history.
///
/// Decisions call the existing `review_teacher_access_application` RPC
/// only (`under_review` / `returned_for_correction` / `approved` /
/// `rejected`); returned/approved/rejected require a non-blank reason and
/// an explicit confirmation. Approval provisions an UNVERIFIED teacher
/// profile (teacher access only) — it does not mark the teacher
/// professionally verified. The server re-validates country scope and
/// rejects self-review; a self-review attempt surfaces the blocked message.
class TeacherAccessReviewScreen extends ConsumerStatefulWidget {
  const TeacherAccessReviewScreen({
    required this.applicationId,
    this.onOpenCv = _defaultCvOpener,
    super.key,
  });

  final String applicationId;
  final TeacherAccessCvOpener onOpenCv;

  @override
  ConsumerState<TeacherAccessReviewScreen> createState() =>
      _TeacherAccessReviewScreenState();
}

class _TeacherAccessReviewScreenState
    extends ConsumerState<TeacherAccessReviewScreen> {
  final _reasonController = TextEditingController();
  String? _reasonError;
  String? _statusMessage;
  bool _isError = false;
  bool _isSubmitting = false;
  bool _isOpeningCv = false;

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  bool get _isSelfReview {
    final detail = ref.read(teacherAccessDetailProvider(widget.applicationId));
    final applicantId = detail.asData?.value.application.applicantUserId;
    final currentUserId = ref
        .read(teacherAccessAdminRepositoryProvider)
        ?.currentUserId;
    return applicantId != null &&
        currentUserId != null &&
        currentUserId == applicantId;
  }

  void _refreshAll() {
    ref.invalidate(teacherAccessDetailProvider(widget.applicationId));
    ref.invalidate(teacherAccessAuditProvider(widget.applicationId));
    // A decision must also refresh the dashboard underneath: invalidating
    // the whole list/stats families covers every filter/country instance
    // (the previous stats-only invalidate left cached rows showing the
    // pre-decision status, e.g. "Pending" after a rejection).
    ref.invalidate(teacherAccessApplicationsProvider);
    ref.invalidate(teacherAccessStatsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final detail = ref.watch(teacherAccessDetailProvider(widget.applicationId));

    return Scaffold(
      backgroundColor: LearnTzColors.background,
      appBar: AppBar(
        title: Text(l10n.adminTeacherAccessDetailTitle),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.pop(),
        ),
        actions: [
          IconButton(
            key: const ValueKey('admin-teacher-access-detail-refresh'),
            icon: const Icon(Icons.refresh),
            tooltip: l10n.adminRefreshAction,
            onPressed: _refreshAll,
          ),
        ],
      ),
      body: detail.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(LearnTzSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off_outlined, size: 40),
                const SizedBox(height: LearnTzSpacing.sm),
                Text(
                  l10n.adminVerificationLoadFailedDetailBody,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: LearnTzSpacing.md),
                FilledButton.icon(
                  onPressed: _refreshAll,
                  icon: const Icon(Icons.refresh),
                  label: Text(l10n.teacherRetryAction),
                ),
              ],
            ),
          ),
        ),
        data: (value) => _buildContent(value),
      ),
    );
  }

  Widget _buildContent(AdminTeacherAccessApplicationDetail detail) {
    final l10n = AppLocalizations.of(context)!;
    final isSelf = _isSelfReview;
    final actionable = detail.application.isActionable && !isSelf;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(LearnTzSpacing.lg),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_statusMessage != null) ...[
                _inlineMessage(_statusMessage!, _isError),
                const SizedBox(height: LearnTzSpacing.md),
              ],
              _buildApplicantCard(detail),
              const SizedBox(height: LearnTzSpacing.md),
              _buildScopeCard(detail),
              const SizedBox(height: LearnTzSpacing.md),
              _buildCvCard(detail),
              const SizedBox(height: LearnTzSpacing.md),
              if (detail.previousDecisions.isNotEmpty) ...[
                _buildPreviousDecisionsCard(detail),
                const SizedBox(height: LearnTzSpacing.md),
              ],
              _buildAuditCard(),
              const SizedBox(height: LearnTzSpacing.md),
              if (isSelf)
                _inlineMessage(l10n.adminVerificationSelfReviewBlocked, true)
              else
                _buildDecisionCard(actionable),
            ],
          ),
        ),
      ),
    );
  }

  Widget _inlineMessage(String message, bool isError) {
    final color = isError ? LearnTzColors.error : LearnTzColors.secondary;
    final bg = isError ? LearnTzColors.errorBg : LearnTzColors.secondary50;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: LearnTzSpacing.sm,
        vertical: LearnTzSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(
            isError ? Icons.error_outline : Icons.check_circle_outline,
            size: 18,
            color: color,
          ),
          const SizedBox(width: LearnTzSpacing.xs),
          Expanded(child: Text(message)),
        ],
      ),
    );
  }

  Widget _buildApplicantCard(AdminTeacherAccessApplicationDetail detail) {
    final l10n = AppLocalizations.of(context)!;
    final app = detail.application;
    final name = app.applicantFullName.trim().isEmpty
        ? app.applicantUserId
        : app.applicantFullName;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: LearnTzColors.primary50,
                child: Text(
                  name.isNotEmpty ? name[0].toUpperCase() : '?',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: LearnTzColors.primary,
                  ),
                ),
              ),
              const SizedBox(width: LearnTzSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: Theme.of(context).textTheme.titleMedium),
                    Text(
                      [
                        if ((app.educationSystemName ?? '').trim().isNotEmpty)
                          app.educationSystemName!,
                        app.countryCode,
                        if ((app.professionalTitle ?? '').trim().isNotEmpty)
                          app.professionalTitle!,
                      ].join(' • '),
                    ),
                  ],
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
          _kv(
            l10n.adminVerificationSubmittedLabel,
            _formatDateTime(app.createdAt),
          ),
          if (app.reviewedAt != null)
            _kv(
              l10n.adminVerificationDecidedLabel,
              _formatDateTime(app.reviewedAt!),
            ),
          if ((app.reviewReason ?? '').trim().isNotEmpty)
            _kv(
              l10n.adminVerificationDecisionReasonLabel,
              app.reviewReason!.trim(),
            ),
          if (app.reviewedBy != null)
            _kv(l10n.adminVerificationReviewedByLabel, app.reviewedBy!),
          if (detail.hasTeacherProfile) ...[
            const SizedBox(height: LearnTzSpacing.xs),
            _kv(
              l10n.adminTeacherAccessProfileLabel,
              l10n.adminTeacherAccessProfileExisting,
            ),
          ],
          if ((app.qualificationSummary ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: LearnTzSpacing.sm),
            Text(
              app.qualificationSummary!,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
          if ((app.statement ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: LearnTzSpacing.sm),
            _kv(l10n.becomeTeacherStatementLabel, app.statement!.trim()),
          ],
        ],
      ),
    );
  }

  Widget _buildScopeCard(AdminTeacherAccessApplicationDetail detail) {
    final l10n = AppLocalizations.of(context)!;
    final app = detail.application;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.adminTeacherAccessScopeTitle,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: LearnTzSpacing.sm),
          if ((app.educationSystemName ?? '').trim().isNotEmpty)
            _kv(l10n.educationSystemLabel, app.educationSystemName!),
          _kv(l10n.countryLabel, app.countryCode),
          if ((app.curriculumName ?? '').trim().isNotEmpty)
            _kv(l10n.curriculumLabel, app.curriculumName!),
          if ((app.educationLevelName ?? '').trim().isNotEmpty)
            _kv(l10n.educationLevelLabel, app.educationLevelName!),
          if ((app.gradeName ?? '').trim().isNotEmpty)
            _kv(l10n.gradeLabel, app.gradeName!),
          if ((app.schoolName ?? '').trim().isNotEmpty)
            _kv(l10n.schoolLabel, app.schoolName!),
          const SizedBox(height: LearnTzSpacing.xs),
          _kv(
            l10n.subjectLabel,
            app.subjectsSummary.isNotEmpty
                ? app.subjectsSummary
                : app.subjectId,
          ),
          if ((app.secondSubjectName ?? '').trim().isNotEmpty)
            _kv(l10n.becomeTeacherSecondSubjectLabel, app.secondSubjectName!),
        ],
      ),
    );
  }

  Widget _buildCvCard(AdminTeacherAccessApplicationDetail detail) {
    final l10n = AppLocalizations.of(context)!;
    final app = detail.application;
    final displayName = app.cvDisplayName;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.becomeTeacherCvLabel,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: LearnTzSpacing.sm),
          if (displayName == null)
            Text(l10n.adminTeacherAccessNoCv)
          else
            Row(
              children: [
                const Icon(Icons.picture_as_pdf_outlined, size: 20),
                const SizedBox(width: LearnTzSpacing.xs),
                Expanded(child: Text(displayName)),
                FilledButton.tonalIcon(
                  key: const ValueKey('admin-teacher-access-open-cv'),
                  onPressed: _isOpeningCv ? null : _openCv,
                  icon: _isOpeningCv
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.open_in_new, size: 18),
                  label: Text(l10n.adminVerificationOpenAction),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Future<void> _openCv() async {
    final detail = ref.read(teacherAccessDetailProvider(widget.applicationId));
    final path = detail.asData?.value.application.cvStoragePath;
    if (path == null || path.trim().isEmpty) return;
    final repo = ref.read(teacherAccessAdminRepositoryProvider);
    if (repo == null) return;
    final l10n = AppLocalizations.of(context)!;

    setState(() => _isOpeningCv = true);
    try {
      final signed = await repo.createCvSignedUrl(path);
      final uri = Uri.tryParse(signed);
      var opened = false;
      if (uri != null) {
        opened = await widget.onOpenCv(uri);
      }
      if (!mounted) return;
      if (!opened) {
        setState(() {
          _statusMessage = l10n.adminTeacherAccessCvOpenFailed;
          _isError = true;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _statusMessage = l10n.adminTeacherAccessCvOpenFailed;
        _isError = true;
      });
    } finally {
      if (mounted) setState(() => _isOpeningCv = false);
    }
  }

  Widget _kv(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: LearnTzSpacing.xs),
      child: RichText(
        text: TextSpan(
          style: Theme.of(context).textTheme.bodyMedium,
          children: [
            TextSpan(
              text: '$label: ',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            TextSpan(text: value),
          ],
        ),
      ),
    );
  }

  Widget _buildPreviousDecisionsCard(
    AdminTeacherAccessApplicationDetail detail,
  ) {
    final l10n = AppLocalizations.of(context)!;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.adminVerificationPreviousDecisionsTitle,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: LearnTzSpacing.sm),
          for (final prev in detail.previousDecisions)
            Padding(
              padding: const EdgeInsets.only(bottom: LearnTzSpacing.xs),
              child: Row(
                children: [
                  AppBadge(
                    label: _statusLabel(l10n, prev.status),
                    variant: _statusVariant(prev.status),
                    size: AppBadgeSize.sm,
                  ),
                  const SizedBox(width: LearnTzSpacing.xs),
                  Expanded(
                    child: Text(
                      [
                        _formatDateTime(prev.createdAt),
                        if (prev.subjectsSummary.isNotEmpty)
                          prev.subjectsSummary,
                        if ((prev.reviewReason ?? '').trim().isNotEmpty)
                          prev.reviewReason!.trim(),
                      ].join(' • '),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildAuditCard() {
    final l10n = AppLocalizations.of(context)!;
    final audit = ref.watch(teacherAccessAuditProvider(widget.applicationId));
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.adminVerificationAuditTitle,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: LearnTzSpacing.sm),
          audit.when(
            loading: () => const LinearProgressIndicator(),
            error: (_, _) => Text(l10n.adminVerificationAuditEmptyBody),
            data: (entries) {
              if (entries.isEmpty) {
                return Text(l10n.adminVerificationAuditEmptyBody);
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final entry in entries)
                    Padding(
                      padding: const EdgeInsets.only(bottom: LearnTzSpacing.xs),
                      child: Text(
                        [
                          _auditLabel(l10n, entry.action),
                          if ((entry.actorFullName ?? '').trim().isNotEmpty)
                            entry.actorFullName!,
                          if ((entry.decisionReason ?? '').trim().isNotEmpty)
                            entry.decisionReason!.trim(),
                          _formatDateTime(entry.createdAt),
                        ].join(' • '),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildDecisionCard(bool actionable) {
    final l10n = AppLocalizations.of(context)!;
    final detail = ref.watch(teacherAccessDetailProvider(widget.applicationId));
    final status = detail.asData?.value.application.status;
    final canMarkUnderReview =
        actionable && status == TeacherAccessApplicationStatus.submitted;
    final canRequestChanges =
        actionable &&
        (status == TeacherAccessApplicationStatus.submitted ||
            status == TeacherAccessApplicationStatus.underReview);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.adminVerificationReviewActionsTitle,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: LearnTzSpacing.sm),
          AppTextField(
            key: const ValueKey('admin-teacher-access-decision-reason'),
            label: l10n.adminVerificationDecisionReasonLabel,
            hint: l10n.adminTeacherAccessDecisionReasonHint,
            controller: _reasonController,
            maxLines: 3,
            enabled: !_isSubmitting,
            onChanged: (_) {
              if (_reasonError != null) setState(() => _reasonError = null);
            },
          ),
          if (_reasonError != null) ...[
            const SizedBox(height: LearnTzSpacing.xs),
            Text(
              _reasonError!,
              style: const TextStyle(color: LearnTzColors.error),
            ),
          ],
          const SizedBox(height: LearnTzSpacing.md),
          if (canMarkUnderReview)
            OutlinedButton.icon(
              key: const ValueKey('admin-teacher-access-under-review'),
              onPressed: _isSubmitting
                  ? null
                  : () => _submitDecision('under_review', confirm: false),
              icon: const Icon(Icons.fact_check_outlined),
              label: Text(l10n.adminVerificationMarkUnderReviewAction),
            ),
          if (canMarkUnderReview) const SizedBox(height: LearnTzSpacing.sm),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  key: const ValueKey('admin-teacher-access-approve'),
                  onPressed: _isSubmitting || !actionable
                      ? null
                      : () => _submitDecision('approved'),
                  icon: _isSubmitting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check_circle_outline),
                  label: Text(l10n.adminVerificationApproveAction),
                  style: FilledButton.styleFrom(
                    backgroundColor: LearnTzColors.secondary,
                  ),
                ),
              ),
              const SizedBox(width: LearnTzSpacing.sm),
              Expanded(
                child: FilledButton.icon(
                  key: const ValueKey('admin-teacher-access-reject'),
                  onPressed: _isSubmitting || !actionable
                      ? null
                      : () => _submitDecision('rejected'),
                  icon: const Icon(Icons.cancel_outlined),
                  label: Text(l10n.adminVerificationRejectAction),
                  style: FilledButton.styleFrom(
                    backgroundColor: LearnTzColors.error,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: LearnTzSpacing.sm),
          OutlinedButton.icon(
            key: const ValueKey('admin-teacher-access-request-changes'),
            onPressed: _isSubmitting || !canRequestChanges
                ? null
                : () => _submitDecision('returned_for_correction'),
            icon: const Icon(Icons.assignment_return_outlined),
            label: Text(l10n.adminTeacherAccessRequestChangesAction),
          ),
          const SizedBox(height: LearnTzSpacing.xs),
          Text(
            l10n.adminTeacherAccessApprovalNote,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Future<void> _submitDecision(String decision, {bool confirm = true}) async {
    final l10n = AppLocalizations.of(context)!;
    final reason = _reasonController.text.trim();
    final needsReason =
        decision == 'approved' ||
        decision == 'rejected' ||
        decision == 'returned_for_correction';

    if (needsReason && reason.isEmpty) {
      setState(
        () => _reasonError = l10n.adminVerificationDecisionReasonRequired,
      );
      return;
    }

    if (confirm) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(l10n.adminTeacherAccessConfirmTitle),
          content: Text(_confirmBody(l10n, decision)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(l10n.cancelAction),
            ),
            FilledButton(
              key: const ValueKey('admin-teacher-access-confirm-decision'),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(_decisionActionLabel(l10n, decision)),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    final repo = ref.read(teacherAccessAdminRepositoryProvider);
    if (repo == null) return;

    setState(() {
      _isSubmitting = true;
      _statusMessage = null;
      _isError = false;
    });

    try {
      await repo.reviewApplication(
        applicationId: widget.applicationId,
        decision: decision,
        reason: reason.isEmpty ? null : reason,
      );
      _refreshAll();
      if (!mounted) return;
      setState(() {
        _statusMessage = l10n.adminVerificationDecisionSuccess;
        _isError = false;
        _reasonController.clear();
        _isSubmitting = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _statusMessage = _friendlyError(error, l10n);
        _isError = true;
        _isSubmitting = false;
      });
    }
  }

  String _confirmBody(AppLocalizations l10n, String decision) {
    return switch (decision) {
      'approved' => l10n.adminTeacherAccessConfirmApproveBody,
      'returned_for_correction' => l10n.adminTeacherAccessConfirmReturnBody,
      _ => l10n.adminTeacherAccessConfirmRejectBody,
    };
  }

  String _decisionActionLabel(AppLocalizations l10n, String decision) {
    return switch (decision) {
      'approved' => l10n.adminVerificationApproveAction,
      'returned_for_correction' => l10n.adminTeacherAccessRequestChangesAction,
      _ => l10n.adminVerificationRejectAction,
    };
  }

  String _friendlyError(Object error, AppLocalizations l10n) {
    final message = error.toString().toLowerCase();
    if (message.contains('own application') ||
        message.contains('cannot review') ||
        message.contains('self')) {
      return l10n.adminVerificationSelfReviewBlocked;
    }
    return l10n.adminVerificationDecisionFailed;
  }

  String _auditLabel(AppLocalizations l10n, String action) {
    return switch (action) {
      'teacher.access_application_submitted' =>
        l10n.adminTeacherAccessAuditSubmitted,
      'teacher.access_application_updated' =>
        l10n.adminTeacherAccessAuditUpdated,
      'teacher.access_application_resubmitted' =>
        l10n.adminTeacherAccessAuditResubmitted,
      'teacher.access_application_withdrawn' =>
        l10n.adminTeacherAccessAuditWithdrawn,
      'teacher.access_application_under_review' =>
        l10n.adminTeacherAccessAuditUnderReview,
      'teacher.access_application_returned_for_correction' =>
        l10n.adminTeacherAccessAuditReturned,
      'teacher.access_application_approved' =>
        l10n.adminTeacherAccessAuditApproved,
      'teacher.access_application_rejected' =>
        l10n.adminTeacherAccessAuditRejected,
      _ => action,
    };
  }

  String _statusLabel(
    AppLocalizations l10n,
    TeacherAccessApplicationStatus status,
  ) {
    return switch (status) {
      TeacherAccessApplicationStatus.submitted =>
        l10n.adminTeacherAccessPendingAction,
      TeacherAccessApplicationStatus.underReview =>
        l10n.adminVerificationUnderReviewAction,
      TeacherAccessApplicationStatus.returnedForCorrection =>
        l10n.adminTeacherAccessReturnedAction,
      TeacherAccessApplicationStatus.approved =>
        l10n.adminVerificationApprovedAction,
      TeacherAccessApplicationStatus.rejected =>
        l10n.adminVerificationRejectedAction,
      TeacherAccessApplicationStatus.withdrawn =>
        l10n.adminVerificationWithdrawnAction,
    };
  }

  AppBadgeVariant _statusVariant(TeacherAccessApplicationStatus status) {
    return switch (status) {
      TeacherAccessApplicationStatus.submitted => AppBadgeVariant.warning,
      TeacherAccessApplicationStatus.underReview => AppBadgeVariant.primary,
      TeacherAccessApplicationStatus.returnedForCorrection =>
        AppBadgeVariant.error,
      TeacherAccessApplicationStatus.approved => AppBadgeVariant.success,
      TeacherAccessApplicationStatus.rejected => AppBadgeVariant.error,
      TeacherAccessApplicationStatus.withdrawn => AppBadgeVariant.neutral,
    };
  }

  String _formatDateTime(DateTime date) {
    final local = date.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm';
  }
}
