import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/design_system/components/components.dart';
import '../../../core/design_system/tokens/design_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../teachers/teacher_models.dart';
import '../teacher_verification_admin_models.dart';
import '../teacher_verification_admin_providers.dart';

/// Opens a URL externally (an evidence signed URL). Injectable so widget
/// tests can record calls without a platform channel.
typedef TeacherVerificationEvidenceOpener = Future<bool> Function(Uri uri);

Future<bool> _defaultEvidenceOpener(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

/// Single-application review screen (Increment 3A, Phase 2–5).
///
/// Displays teacher identity/profile, country & curriculum, education
/// level & subjects, specialisations, application date, evidence
/// documents (private signed-URL access only — never public URLs),
/// previous decisions and the immutable audit history.
///
/// Decisions call the existing `review_teacher_verification_application`
/// RPC only (`under_review` / `approved` / `rejected`); approve/reject
/// require a non-blank reason and an explicit confirmation. The server
/// re-validates country scope and rejects self-review; a self-review
/// attempt surfaces the localized blocked message.
class TeacherVerificationReviewScreen extends ConsumerStatefulWidget {
  const TeacherVerificationReviewScreen({
    required this.applicationId,
    this.onOpenEvidence = _defaultEvidenceOpener,
    super.key,
  });

  final String applicationId;

  /// Opens a minted evidence signed URL externally. Defaults to
  /// `url_launcher` in external-application mode.
  final TeacherVerificationEvidenceOpener onOpenEvidence;

  @override
  ConsumerState<TeacherVerificationReviewScreen> createState() =>
      _TeacherVerificationReviewScreenState();
}

class _TeacherVerificationReviewScreenState
    extends ConsumerState<TeacherVerificationReviewScreen> {
  final _reasonController = TextEditingController();
  String? _reasonError;
  String? _statusMessage;
  bool _isError = false;
  bool _isSubmitting = false;
  final Map<String, Future<Uint8List>> _evidenceBytes = {};
  final Set<String> _openingEvidencePaths = {};

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  bool get _isSelfReview {
    final detail = ref.read(
      teacherVerificationDetailProvider(widget.applicationId),
    );
    final teacherId = detail.asData?.value.teacher.userId;
    final currentUserId = ref
        .read(teacherVerificationAdminRepositoryProvider)
        ?.currentUserId;
    return teacherId != null &&
        currentUserId != null &&
        currentUserId == teacherId;
  }

  void _refreshAll() {
    ref.invalidate(teacherVerificationDetailProvider(widget.applicationId));
    ref.invalidate(teacherVerificationAuditProvider(widget.applicationId));
    // A decision must also refresh the dashboard underneath: invalidating
    // the whole list/stats families covers every filter/country instance
    // (the previous stats-only invalidate left cached rows showing the
    // pre-decision status, e.g. "Pending" after a rejection).
    ref.invalidate(teacherVerificationApplicationsProvider);
    ref.invalidate(teacherVerificationStatsProvider);
  }

  Future<Uint8List> _loadEvidence(String path) {
    return _evidenceBytes.putIfAbsent(path, () {
      final repo = ref.read(teacherVerificationAdminRepositoryProvider);
      if (repo == null) {
        return Future.error(StateError('Repository unavailable'));
      }
      return repo.downloadEvidence(path);
    });
  }

  void _retryEvidence(String path) {
    setState(() {
      _evidenceBytes.remove(path);
    });
  }

  /// Mints a short-lived signed URL for [doc] and opens it externally.
  /// Signing is authorized server-side by the private-storage read policy,
  /// so this never constructs a public URL. Any failure (signing error,
  /// unparseable URL, or the platform refusing to open it) surfaces the
  /// localized inline error instead of failing silently.
  Future<void> _openEvidence(AdminVerificationEvidenceDocument doc) async {
    if (_openingEvidencePaths.contains(doc.storagePath)) return;
    final repo = ref.read(teacherVerificationAdminRepositoryProvider);
    if (repo == null) return;
    final l10n = AppLocalizations.of(context)!;

    setState(() => _openingEvidencePaths.add(doc.storagePath));
    try {
      final signed = await repo.createEvidenceSignedUrl(doc.storagePath);
      final uri = Uri.tryParse(signed);
      var opened = false;
      if (uri != null) {
        opened = await widget.onOpenEvidence(uri);
      }
      if (!mounted) return;
      if (!opened) {
        setState(() {
          _statusMessage = l10n.adminVerificationEvidenceOpenFailed;
          _isError = true;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _statusMessage = l10n.adminVerificationEvidenceOpenFailed;
        _isError = true;
      });
    } finally {
      if (mounted) {
        setState(() => _openingEvidencePaths.remove(doc.storagePath));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final detail = ref.watch(
      teacherVerificationDetailProvider(widget.applicationId),
    );

    return Scaffold(
      backgroundColor: LearnTzColors.background,
      appBar: AppBar(
        title: Text(l10n.adminVerificationDetailTitle),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.pop(),
        ),
        actions: [
          IconButton(
            key: const ValueKey('admin-verification-detail-refresh'),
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

  Widget _buildContent(AdminVerificationApplicationDetail detail) {
    final l10n = AppLocalizations.of(context)!;
    final isSelf = _isSelfReview;
    final actionable = detail.summary.isActionable && !isSelf;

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
              _buildTeacherCard(detail),
              const SizedBox(height: LearnTzSpacing.md),
              _buildApplicationCard(detail),
              const SizedBox(height: LearnTzSpacing.md),
              _buildSpecialisationsCard(detail),
              const SizedBox(height: LearnTzSpacing.md),
              _buildEvidenceCard(detail),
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

  Widget _buildTeacherCard(AdminVerificationApplicationDetail detail) {
    final l10n = AppLocalizations.of(context)!;
    final teacher = detail.teacher;
    final name = teacher.fullName.trim().isEmpty
        ? teacher.userId
        : teacher.fullName;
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
                        if (teacher.countryName != null) teacher.countryName!,
                        teacher.countryCode,
                        if (teacher.professionalTitle != null &&
                            teacher.professionalTitle!.trim().isNotEmpty)
                          teacher.professionalTitle!,
                      ].join(' • '),
                    ),
                  ],
                ),
              ),
              AppBadge(
                label: _statusLabel(l10n, detail.summary.status),
                variant: _statusVariant(detail.summary.status),
                size: AppBadgeSize.sm,
              ),
            ],
          ),
          if (teacher.educationSystemName != null &&
              teacher.educationSystemName!.trim().isNotEmpty) ...[
            const SizedBox(height: LearnTzSpacing.sm),
            Text(
              '${l10n.educationSystemLabel}: ${teacher.educationSystemName}',
            ),
          ],
          if (teacher.schoolName != null &&
              teacher.schoolName!.trim().isNotEmpty) ...[
            const SizedBox(height: LearnTzSpacing.xs),
            Text(teacher.schoolName!),
          ],
          if (teacher.qualificationSummary != null &&
              teacher.qualificationSummary!.trim().isNotEmpty) ...[
            const SizedBox(height: LearnTzSpacing.sm),
            Text(
              teacher.qualificationSummary!,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
          if (teacher.biography != null &&
              teacher.biography!.trim().isNotEmpty) ...[
            const SizedBox(height: LearnTzSpacing.xs),
            Text(
              teacher.biography!,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildApplicationCard(AdminVerificationApplicationDetail detail) {
    final l10n = AppLocalizations.of(context)!;
    final summary = detail.summary;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.adminVerificationApplicationDateLabel,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: LearnTzSpacing.sm),
          _kv(
            l10n.adminVerificationSubmittedLabel,
            _formatDateTime(summary.createdAt),
          ),
          if (summary.priorVerificationStatus != null)
            _kv(
              l10n.adminVerificationPriorStatusLabel,
              summary.priorVerificationStatus!,
            ),
          if (summary.decidedAt != null)
            _kv(
              l10n.adminVerificationDecidedLabel,
              _formatDateTime(summary.decidedAt!),
            ),
          if (summary.decisionReason != null &&
              summary.decisionReason!.trim().isNotEmpty)
            _kv(
              l10n.adminVerificationDecisionReasonLabel,
              summary.decisionReason!.trim(),
            ),
          if (summary.reviewedBy != null)
            _kv(l10n.adminVerificationReviewedByLabel, summary.reviewedBy!),
        ],
      ),
    );
  }

  Widget _buildSpecialisationsCard(AdminVerificationApplicationDetail detail) {
    final l10n = AppLocalizations.of(context)!;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.adminVerificationSpecialisationsTitle,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: LearnTzSpacing.sm),
          if (detail.specialisations.isEmpty)
            Text(l10n.adminVerificationNoSpecialisationsBody)
          else
            for (final spec in detail.specialisations)
              Padding(
                padding: const EdgeInsets.only(bottom: LearnTzSpacing.xs),
                child: Row(
                  children: [
                    Expanded(child: Text(spec.summary)),
                    if (!spec.isActive)
                      AppBadge(
                        label: l10n.adminVerificationSpecialisationInactive,
                        variant: AppBadgeVariant.neutral,
                        size: AppBadgeSize.sm,
                      ),
                  ],
                ),
              ),
        ],
      ),
    );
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

  Widget _buildEvidenceCard(AdminVerificationApplicationDetail detail) {
    final l10n = AppLocalizations.of(context)!;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.adminVerificationEvidenceTitle,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: LearnTzSpacing.sm),
          for (final doc in detail.evidenceDocuments) _buildEvidenceTile(doc),
          if (detail.evidenceNotes != null &&
              detail.evidenceNotes!.trim().isNotEmpty) ...[
            const SizedBox(height: LearnTzSpacing.sm),
            _kv(
              l10n.adminVerificationEvidenceNotesLabel,
              detail.evidenceNotes!,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildOpenEvidenceButton(AdminVerificationEvidenceDocument doc) {
    final l10n = AppLocalizations.of(context)!;
    final isOpening = _openingEvidencePaths.contains(doc.storagePath);
    return FilledButton.tonalIcon(
      key: ValueKey('admin-verification-open-evidence-${doc.storagePath}'),
      onPressed: isOpening ? null : () => _openEvidence(doc),
      icon: isOpening
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(
              doc.isImage ? Icons.visibility_outlined : Icons.open_in_new,
              size: 18,
            ),
      label: Text(l10n.adminVerificationOpenAction),
    );
  }

  Widget _buildEvidenceTile(AdminVerificationEvidenceDocument doc) {
    final l10n = AppLocalizations.of(context)!;
    if (doc.isImage) {
      return Padding(
        padding: const EdgeInsets.only(bottom: LearnTzSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.image_outlined, size: 20),
                const SizedBox(width: LearnTzSpacing.xs),
                Expanded(child: Text(doc.fileName)),
                Semantics(
                  label: l10n.adminVerificationEvidencePreviewLabel,
                  child: _buildOpenEvidenceButton(doc),
                ),
              ],
            ),
            const SizedBox(height: LearnTzSpacing.xs),
            FutureBuilder<Uint8List>(
              future: _loadEvidence(doc.storagePath),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const SizedBox(
                    height: 120,
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snapshot.hasError || !snapshot.hasData) {
                  return _evidenceError(doc.storagePath);
                }
                return ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.memory(
                    snapshot.data!,
                    height: 160,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => _evidenceError(doc.storagePath),
                  ),
                );
              },
            ),
          ],
        ),
      );
    }
    final isOpening = _openingEvidencePaths.contains(doc.storagePath);
    return Padding(
      padding: const EdgeInsets.only(bottom: LearnTzSpacing.xs),
      child: InkWell(
        key: ValueKey('admin-verification-evidence-${doc.storagePath}'),
        onTap: isOpening ? null : () => _openEvidence(doc),
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: LearnTzSpacing.xs),
          child: Row(
            children: [
              Icon(
                doc.isPdf
                    ? Icons.picture_as_pdf_outlined
                    : Icons.insert_drive_file_outlined,
                size: 20,
              ),
              const SizedBox(width: LearnTzSpacing.xs),
              Expanded(child: Text(doc.fileName)),
              if (isOpening)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                const Icon(Icons.open_in_new, size: 18),
            ],
          ),
        ),
      ),
    );
  }

  Widget _evidenceError(String path) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: LearnTzSpacing.xs),
      child: Row(
        children: [
          const Icon(Icons.error_outline, size: 18),
          const SizedBox(width: LearnTzSpacing.xs),
          Expanded(child: Text(l10n.requestFailed)),
          TextButton(
            onPressed: () => _retryEvidence(path),
            child: Text(l10n.teacherRetryAction),
          ),
        ],
      ),
    );
  }

  Widget _buildPreviousDecisionsCard(
    AdminVerificationApplicationDetail detail,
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
                        if (prev.decisionReason != null &&
                            prev.decisionReason!.trim().isNotEmpty)
                          prev.decisionReason!.trim(),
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
    final audit = ref.watch(
      teacherVerificationAuditProvider(widget.applicationId),
    );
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
                          if (entry.actorFullName != null &&
                              entry.actorFullName!.trim().isNotEmpty)
                            entry.actorFullName!,
                          if (entry.decisionReason != null &&
                              entry.decisionReason!.trim().isNotEmpty)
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
    final detail = ref.watch(
      teacherVerificationDetailProvider(widget.applicationId),
    );
    final status = detail.asData?.value.summary.status;
    final canMarkUnderReview =
        actionable && status == TeacherApplicationStatus.submitted;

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
            key: const ValueKey('admin-verification-decision-reason'),
            label: l10n.adminVerificationDecisionReasonLabel,
            hint: l10n.adminVerificationDecisionReasonHint,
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
              key: const ValueKey('admin-verification-under-review'),
              onPressed: _isSubmitting
                  ? null
                  : () => _submitDecision('under_review', confirm: false),
              icon: const Icon(Icons.fact_check_outlined),
              label: Text(l10n.adminVerificationMarkUnderReviewAction),
            ),
          const SizedBox(height: LearnTzSpacing.sm),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  key: const ValueKey('admin-verification-approve'),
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
                  key: const ValueKey('admin-verification-reject'),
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
        ],
      ),
    );
  }

  Future<void> _submitDecision(String decision, {bool confirm = true}) async {
    final l10n = AppLocalizations.of(context)!;
    final reason = _reasonController.text.trim();
    final needsReason = decision == 'approved' || decision == 'rejected';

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
          title: Text(l10n.adminVerificationConfirmTitle),
          content: Text(
            decision == 'approved'
                ? l10n.adminVerificationConfirmApproveBody
                : l10n.adminVerificationConfirmRejectBody,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(l10n.cancelAction),
            ),
            FilledButton(
              key: const ValueKey('admin-verification-confirm-decision'),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(
                decision == 'approved'
                    ? l10n.adminVerificationApproveAction
                    : l10n.adminVerificationRejectAction,
              ),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    final repo = ref.read(teacherVerificationAdminRepositoryProvider);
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

  String _friendlyError(Object error, AppLocalizations l10n) {
    final message = error.toString().toLowerCase();
    if (message.contains('own verification') ||
        message.contains('cannot review') ||
        message.contains('self')) {
      return l10n.adminVerificationSelfReviewBlocked;
    }
    return l10n.adminVerificationDecisionFailed;
  }

  String _auditLabel(AppLocalizations l10n, String action) {
    return switch (action) {
      'teacher.verification_submitted' => l10n.adminVerificationAuditSubmitted,
      'teacher.verification_under_review' =>
        l10n.adminVerificationAuditUnderReview,
      'teacher.verification_approved' => l10n.adminVerificationAuditApproved,
      'teacher.verification_rejected' => l10n.adminVerificationAuditRejected,
      'teacher.verification_withdrawn' => l10n.adminVerificationAuditWithdrawn,
      _ => action,
    };
  }

  String _statusLabel(AppLocalizations l10n, TeacherApplicationStatus status) {
    return switch (status) {
      TeacherApplicationStatus.submitted => l10n.adminVerificationPendingAction,
      TeacherApplicationStatus.underReview =>
        l10n.adminVerificationUnderReviewAction,
      TeacherApplicationStatus.approved => l10n.adminVerificationApprovedAction,
      TeacherApplicationStatus.rejected => l10n.adminVerificationRejectedAction,
      TeacherApplicationStatus.withdrawn =>
        l10n.adminVerificationWithdrawnAction,
    };
  }

  AppBadgeVariant _statusVariant(TeacherApplicationStatus status) {
    return switch (status) {
      TeacherApplicationStatus.submitted => AppBadgeVariant.warning,
      TeacherApplicationStatus.underReview => AppBadgeVariant.primary,
      TeacherApplicationStatus.approved => AppBadgeVariant.success,
      TeacherApplicationStatus.rejected => AppBadgeVariant.error,
      TeacherApplicationStatus.withdrawn => AppBadgeVariant.neutral,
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
