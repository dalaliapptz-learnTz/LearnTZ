import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../../../core/design_system/components/components.dart';
import '../../../core/design_system/tokens/design_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../teacher_dashboard.dart';
import '../teacher_models.dart';

/// Actionable dashboard sections for Teacher Home (Increment 3C.4).
///
/// Calm, neutral-first presentation over already-authorised data: the
/// [TeacherDashboardSummary] is built locally in
/// `buildTeacherDashboardSummary` from the teacher's own RLS-visible
/// drafts/revision-requested lessons. These widgets never fetch, never
/// infer permission, and never invent submitted/published progress —
/// opening a lesson is delegated to the caller, which revalidates
/// capabilities fresh at tap time (Increment 3C.1) before pushing the
/// studio.

/// "What needs my attention?" — revision-requested lessons first (they
/// block review), then the profile-completion prompt. Omitted entirely
/// when nothing needs attention; the caller decides the all-clear copy.
class TeacherDashboardAttentionSection extends StatelessWidget {
  const TeacherDashboardAttentionSection({
    required this.summary,
    required this.isSuspended,
    required this.onOpenLesson,
    required this.onCompleteProfile,
    required this.onViewAllLessons,
    super.key,
  });

  final TeacherDashboardSummary summary;
  final bool isSuspended;

  /// Opens one lesson (revision row); the caller revalidates capabilities
  /// fresh before navigating. Row actions are disabled when suspended.
  final ValueChanged<TeacherLessonSummary> onOpenLesson;

  /// Routes to teacher onboarding to complete the professional profile.
  final VoidCallback onCompleteProfile;

  /// Routes to My Lessons (revision-requested preview cap reached).
  final VoidCallback onViewAllLessons;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final showAllRevisions =
        summary.revisionCount > summary.attentionLessons.length;

    return Column(
      key: const Key('teacher-dashboard-attention'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _DashboardSectionHeader(
          title: l10n.teacherDashboardAttentionTitle,
          semanticLabel: summary.revisionCount > 0
              ? '${l10n.teacherDashboardAttentionTitle}: '
                    '${l10n.teacherHomeRevisionsTitle} ${summary.revisionCount}'
              : l10n.teacherDashboardAttentionTitle,
        ),
        const SizedBox(height: LearnTzSpacing.xs),
        Text(
          l10n.teacherDashboardAttentionBody,
          style: LearnTzTypography.bodySmall.copyWith(
            color: LearnTzColors.textSecondary,
          ),
        ),
        const SizedBox(height: LearnTzSpacing.sm),
        for (final lesson in summary.attentionLessons) ...[
          TeacherDashboardLessonRow(
            lesson: lesson,
            isSuspended: isSuspended,
            onOpen: () => onOpenLesson(lesson),
          ),
          const SizedBox(height: LearnTzSpacing.sm),
        ],
        if (showAllRevisions)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: isSuspended ? null : onViewAllLessons,
              icon: const Icon(Icons.fact_check_outlined, size: 18),
              label: Text(l10n.teacherDashboardAttentionViewAllAction),
            ),
          ),
        if (summary.isProfileIncomplete) ...[
          AppCard(
            padding: LearnTzSpacing.cardPaddingDense,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.badge_outlined, size: 22),
                const SizedBox(width: LearnTzSpacing.sm),
                Expanded(
                  child: Text(
                    l10n.teacherHomeProfilePendingBody,
                    style: LearnTzTypography.bodyRegular.copyWith(
                      color: LearnTzColors.textSecondary,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: onCompleteProfile,
                  child: Text(l10n.teacherStartOnboardingAction),
                ),
              ],
            ),
          ),
          const SizedBox(height: LearnTzSpacing.sm),
        ],
      ],
    );
  }
}

/// "Which lesson should I continue?" — the most recently updated drafts
/// (preview-capped). Suspended teachers see the same rows read-only with
/// locked, non-navigating actions.
class TeacherDashboardContinueSection extends StatelessWidget {
  const TeacherDashboardContinueSection({
    required this.summary,
    required this.isSuspended,
    required this.onOpenLesson,
    super.key,
  });

  final TeacherDashboardSummary summary;
  final bool isSuspended;
  final ValueChanged<TeacherLessonSummary> onOpenLesson;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Column(
      key: const Key('teacher-dashboard-continue'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _DashboardSectionHeader(
          title: l10n.teacherDashboardContinueTitle,
          semanticLabel: summary.draftCount > 0
              ? '${l10n.teacherDashboardContinueTitle}: '
                    '${l10n.teacherHomeDraftsTitle} ${summary.draftCount}'
              : l10n.teacherDashboardContinueTitle,
        ),
        const SizedBox(height: LearnTzSpacing.sm),
        if (summary.continueLessons.isEmpty)
          _DashboardEmptyNote(
            icon: Icons.drafts_outlined,
            message: l10n.teacherDashboardContinueEmptyBody,
          )
        else
          for (final lesson in summary.continueLessons) ...[
            TeacherDashboardLessonRow(
              lesson: lesson,
              isSuspended: isSuspended,
              onOpen: () => onOpenLesson(lesson),
            ),
            const SizedBox(height: LearnTzSpacing.sm),
          ],
      ],
    );
  }
}

/// "What progress have I made?" — honest totals over the teacher-readable
/// workspace only (drafts + revision-requested). The pluralised line is
/// rendered in a live region so count changes are announced politely.
class TeacherDashboardProgressSection extends StatelessWidget {
  const TeacherDashboardProgressSection({
    required this.summary,
    required this.onViewDrafts,
    required this.onViewRevisions,
    super.key,
  });

  final TeacherDashboardSummary summary;
  final VoidCallback onViewDrafts;
  final VoidCallback onViewRevisions;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final progress = l10n.teacherDashboardProgressBody(
      summary.draftCount,
      summary.revisionCount,
    );

    return Column(
      key: const Key('teacher-dashboard-progress'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _DashboardSectionHeader(
          title: l10n.teacherDashboardProgressTitle,
          semanticLabel: '${l10n.teacherDashboardProgressTitle}: $progress',
        ),
        const SizedBox(height: LearnTzSpacing.xs),
        Semantics(
          container: true,
          liveRegion: true,
          label: progress,
          child: Text(
            progress,
            style: LearnTzTypography.bodySmall.copyWith(
              color: LearnTzColors.textSecondary,
            ),
          ),
        ),
        const SizedBox(height: LearnTzSpacing.sm),
        Row(
          children: [
            Expanded(
              child: AppStatCard(
                label: l10n.teacherHomeDraftsTitle,
                value: '${summary.draftCount}',
                icon: Icons.drafts_outlined,
                onTap: onViewDrafts,
              ),
            ),
            const SizedBox(width: LearnTzSpacing.md),
            Expanded(
              child: AppStatCard(
                label: l10n.teacherHomeRevisionsTitle,
                value: '${summary.revisionCount}',
                icon: Icons.fact_check_outlined,
                onTap: onViewRevisions,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// "What should I do next?" — a single calm recommendation card derived
/// from the summary priority. It navigates nowhere by itself; the
/// existing Create/View-all actions below it remain the real controls,
/// so no behaviour changes with this guidance.
class TeacherDashboardNextStepSection extends StatelessWidget {
  const TeacherDashboardNextStepSection({required this.summary, super.key});

  final TeacherDashboardSummary summary;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final (message, icon) = switch (summary.nextAction) {
      TeacherDashboardNextAction.revisitRevision => (
        l10n.teacherDashboardNextStepRevisions,
        Icons.fact_check_outlined,
      ),
      TeacherDashboardNextAction.completeProfile => (
        l10n.teacherDashboardNextStepProfile,
        Icons.badge_outlined,
      ),
      TeacherDashboardNextAction.continueDraft => (
        l10n.teacherDashboardNextStepContinue,
        Icons.play_circle_outline,
      ),
      TeacherDashboardNextAction.createFirstLesson => (
        l10n.teacherDashboardNextStepCreate,
        Icons.add_circle_outline,
      ),
      TeacherDashboardNextAction.lessonsInProgress => (
        l10n.teacherDashboardNextStepInProgress,
        Icons.hourglass_empty,
      ),
      TeacherDashboardNextAction.authoringUnavailable => (
        l10n.teacherDashboardNextStepAuthoringLocked,
        Icons.lock_outline,
      ),
      TeacherDashboardNextAction.suspendedReadOnly => (
        l10n.teacherDashboardNextStepSuspended,
        Icons.pause_circle_outline,
      ),
    };

    return Semantics(
      container: true,
      liveRegion: true,
      label: '${l10n.teacherDashboardNextStepTitle}: $message',
      child: AppCard(
        key: const Key('teacher-dashboard-next-step'),
        padding: LearnTzSpacing.cardPaddingDense,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: LearnTzColors.primary, size: 22),
            const SizedBox(width: LearnTzSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.teacherDashboardNextStepTitle,
                    style: LearnTzTypography.bodyRegular.copyWith(
                      fontWeight: FontWeight.w600,
                      color: LearnTzColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: LearnTzSpacing.xxs),
                  Text(
                    message,
                    style: LearnTzTypography.bodySmall.copyWith(
                      color: LearnTzColors.textSecondary,
                    ),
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

/// Calm all-clear note shown when nothing needs attention (rendered only
/// after lessons loaded successfully — never during loading/error, so a
/// failure can never masquerade as "all clear").
class TeacherDashboardAllClearNote extends StatelessWidget {
  const TeacherDashboardAllClearNote({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return _DashboardEmptyNote(
      key: const Key('teacher-dashboard-all-clear'),
      icon: Icons.check_circle_outline,
      message: l10n.teacherDashboardAllClearBody,
    );
  }
}

class _DashboardSectionHeader extends StatelessWidget {
  const _DashboardSectionHeader({
    required this.title,
    required this.semanticLabel,
  });

  final String title;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      header: true,
      label: semanticLabel,
      child: Text(
        title,
        style: LearnTzTypography.h4.copyWith(color: LearnTzColors.textPrimary),
      ),
    );
  }
}

class _DashboardEmptyNote extends StatelessWidget {
  const _DashboardEmptyNote({
    required this.icon,
    required this.message,
    super.key,
  });

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: LearnTzSpacing.cardPaddingDense,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              color: LearnTzColors.primary50,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 22, color: LearnTzColors.primary),
          ),
          const SizedBox(width: LearnTzSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: LearnTzTypography.bodySmall.copyWith(
                color: LearnTzColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One dashboard lesson row, mirroring the My Lessons card contract
/// (Increment 3C.2): safe-title fallback, status badge, subject and
/// updated-date meta, and a status-specific action label. At <560px the
/// action stacks below the details so long titles/labels never overflow;
/// suspended teachers get a locked, announcement-only action and a
/// non-tappable card.
class TeacherDashboardLessonRow extends StatelessWidget {
  const TeacherDashboardLessonRow({
    required this.lesson,
    required this.isSuspended,
    required this.onOpen,
    super.key,
  });

  final TeacherLessonSummary lesson;
  final bool isSuspended;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isRevision = lesson.isRevisionRequested;
    final statusLabel = isRevision
        ? l10n.teacherLessonsRevisionRequested
        : l10n.teacherLessonsDraft;
    final actionLabel = isRevision
        ? l10n.teacherMyLessonsReopenRevisionAction
        : l10n.teacherMyLessonsContinueEditingAction;
    final safeTitle = lesson.title.trim().isEmpty
        ? l10n.teacherOpenLessonAction
        : lesson.title.trim();
    final subjectName = lesson.subjectName?.trim();
    final updatedLabel = lesson.updatedAt == null
        ? l10n.teacherMyLessonsUpdatedUnknown
        : l10n.teacherLessonsUpdatedAt(
            _formatUpdatedDate(context, lesson.updatedAt!),
          );
    final metaLabels = <String>[updatedLabel];
    if (subjectName != null && subjectName.isNotEmpty) {
      metaLabels.add(l10n.teacherMyLessonsSubjectLabel(subjectName));
    }

    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          safeTitle,
          style: LearnTzTypography.bodyRegular.copyWith(
            fontWeight: FontWeight.w600,
            color: LearnTzColors.textPrimary,
          ),
        ),
        const SizedBox(height: LearnTzSpacing.xs),
        Wrap(
          spacing: LearnTzSpacing.sm,
          runSpacing: LearnTzSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Semantics(
              container: true,
              label: l10n.teacherMyLessonsStatusLabel(statusLabel),
              child: AppBadge(
                label: statusLabel,
                variant: isRevision
                    ? AppBadgeVariant.warning
                    : AppBadgeVariant.info,
                size: AppBadgeSize.sm,
                icon: isRevision
                    ? Icons.fact_check_outlined
                    : Icons.drafts_outlined,
              ),
            ),
            for (final metaLabel in metaLabels)
              Text(
                metaLabel,
                style: LearnTzTypography.caption.copyWith(
                  color: LearnTzColors.textSecondary,
                ),
              ),
          ],
        ),
      ],
    );

    final action = isSuspended
        ? Semantics(
            button: true,
            enabled: false,
            label: '$actionLabel. ${l10n.teacherSuspendedReadOnlyBody}',
            child: TextButton.icon(
              onPressed: null,
              icon: const Icon(Icons.lock_outline, size: 18),
              label: Text(actionLabel),
            ),
          )
        : Semantics(
            button: true,
            label: '$actionLabel: $safeTitle',
            child: TextButton.icon(
              onPressed: onOpen,
              icon: Icon(
                isRevision ? Icons.fact_check_outlined : Icons.open_in_new,
                size: 18,
              ),
              label: Text(actionLabel),
            ),
          );

    return AppCard(
      onTap: isSuspended ? null : onOpen,
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 560) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                details,
                const SizedBox(height: LearnTzSpacing.xs),
                Align(alignment: Alignment.centerLeft, child: action),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: details),
              const SizedBox(width: LearnTzSpacing.sm),
              action,
            ],
          );
        },
      ),
    );
  }

  /// Locale-aware "last updated" date (3C.5): `yMMMd` uses the active
  /// app locale (`en` → "Mar 5, 2026"; `sw` → "5 Mac 2026") instead of
  /// always rendering English month abbreviations.
  String _formatUpdatedDate(BuildContext context, DateTime value) {
    final locale = Localizations.localeOf(context).toLanguageTag();
    try {
      return DateFormat.yMMMd(locale).format(value.toLocal());
    } catch (_) {
      // intl ships en/sw data by default; fall back defensively so a
      // missing locale bundle can never crash the dashboard.
      return DateFormat.yMMMd('en').format(value.toLocal());
    }
  }
}
