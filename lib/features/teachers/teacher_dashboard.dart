import 'package:flutter/foundation.dart';

import 'teacher_models.dart';

/// The single most useful next action for the teacher dashboard
/// (Increment 3C.4). Resolved by [buildTeacherDashboardSummary] in strict
/// priority order so the Home screen can answer "what should I do next?"
/// with one calm recommendation instead of competing prompts.
enum TeacherDashboardNextAction {
  /// Revision-requested lessons exist — update them first.
  revisitRevision,

  /// Professional profile is incomplete.
  completeProfile,

  /// A draft lesson is waiting to be continued.
  continueDraft,

  /// Nothing in progress and authoring is available: create a first lesson.
  createFirstLesson,

  /// Drafts/revisions exist but capabilities are loading/denied/error.
  lessonsInProgress,

  /// No lessons and authoring is not currently available.
  authoringUnavailable,

  /// Suspended teachers are read-only; there is no authoring next step.
  suspendedReadOnly,
}

/// Presentation summary for the actionable teacher dashboard
/// (Increment 3C.4).
///
/// Everything here is derived *locally* from data the teacher is already
/// authorised to read (`myDraftLessonsProvider`: own `draft` /
/// `revision_requested` lessons, most-recently-updated first) plus the
/// already-loaded profile and fresh authoring capabilities. Submitted,
/// in-review, approved or published lessons are intentionally **not**
/// represented: they are not teacher-readable under existing RLS, so the
/// dashboard must never invent counts or progress for them. This model
/// grants nothing — opening a lesson still revalidates capabilities at
/// tap time and the server remains authoritative.
@immutable
class TeacherDashboardSummary {
  const TeacherDashboardSummary({
    required this.draftCount,
    required this.revisionCount,
    required this.attentionLessons,
    required this.continueLessons,
    required this.nextAction,
    required this.isProfileIncomplete,
    required this.needsAttention,
  });

  /// Draft lessons currently in progress (own RLS-visible rows only).
  final int draftCount;

  /// Revision-requested lessons waiting for the teacher.
  final int revisionCount;

  /// Revision-requested lessons, most recently updated first, capped for
  /// display on Home (the full list lives on My Lessons).
  final List<TeacherLessonSummary> attentionLessons;

  /// Draft lessons, most recently updated first, capped for display.
  final List<TeacherLessonSummary> continueLessons;

  /// The single recommended next action (see [buildTeacherDashboardSummary]).
  final TeacherDashboardNextAction nextAction;

  /// Professional title, biography and qualifications are all empty.
  final bool isProfileIncomplete;

  /// True when revision-requested lessons or an incomplete profile need
  /// attention before anything else.
  final bool needsAttention;

  /// Total own in-progress lessons visible to the teacher (drafts +
  /// revision-requested). Never includes submitted/published lessons.
  int get totalInProgress => draftCount + revisionCount;
}

/// Most-recently-updated-first ordering matching My Lessons (Increment
/// 3C.2): dated lessons before undated ones, newest first; ties broken by
/// title so the dashboard order is stable and deterministic.
int compareTeacherLessonsByMostRecentlyUpdated(
  TeacherLessonSummary a,
  TeacherLessonSummary b,
) {
  final aUpdated = a.updatedAt;
  final bUpdated = b.updatedAt;
  if (aUpdated == null && bUpdated == null) {
    return a.title.toLowerCase().compareTo(b.title.toLowerCase());
  }
  if (aUpdated == null) return 1;
  if (bUpdated == null) return -1;
  final byDate = bUpdated.compareTo(aUpdated);
  if (byDate != 0) return byDate;
  return a.title.toLowerCase().compareTo(b.title.toLowerCase());
}

/// Caps how many lessons the Home dashboard previews; My Lessons remains
/// the authoritative full workspace.
const int teacherDashboardPreviewLimit = 3;

/// Builds the dashboard summary from already-authorised data.
///
/// Priority for [TeacherDashboardSummary.nextAction]:
/// suspended read-only → revision-requested → profile incomplete →
/// continue most-recent draft → (capable + no lessons) create first →
/// (locked/unknown caps + lessons) lessons in progress →
/// (locked/unknown caps + no lessons) authoring unavailable.
///
/// [canAuthor] must come from the fail-closed presentation check
/// (`profileIsAuthorable`); suspended is derived from [profile] so
/// read-only guidance is never confused with a capability denial or RPC
/// failure.
TeacherDashboardSummary buildTeacherDashboardSummary({
  required List<TeacherLessonSummary> lessons,
  required TeacherProfile profile,
  required bool canAuthor,
}) {
  // Defence in depth, mirroring My Lessons (Increment 3C.2): the
  // provider/RLS contract already returns only draft and
  // revision-requested rows, but the dashboard must never surface any
  // other workflow status if a broader list is ever supplied.
  final workflowLessons =
      lessons
          .where(
            (lesson) =>
                lesson.status == 'draft' ||
                lesson.status == 'revision_requested',
          )
          .toList(growable: false)
        ..sort(compareTeacherLessonsByMostRecentlyUpdated);

  final attention = workflowLessons
      .where((lesson) => lesson.isRevisionRequested)
      .take(teacherDashboardPreviewLimit)
      .toList(growable: false);
  final continueList = workflowLessons
      .where((lesson) => !lesson.isRevisionRequested)
      .take(teacherDashboardPreviewLimit)
      .toList(growable: false);
  final draftCount = workflowLessons
      .where((lesson) => !lesson.isRevisionRequested)
      .length;
  final revisionCount = workflowLessons
      .where((lesson) => lesson.isRevisionRequested)
      .length;
  final isProfileIncomplete =
      (profile.professionalTitle ?? '').trim().isEmpty &&
      (profile.biography ?? '').trim().isEmpty &&
      (profile.qualificationSummary ?? '').trim().isEmpty;
  final isSuspended =
      profile.verificationStatus == TeacherVerificationStatus.suspended;

  final TeacherDashboardNextAction nextAction;
  if (isSuspended) {
    nextAction = TeacherDashboardNextAction.suspendedReadOnly;
  } else if (revisionCount > 0) {
    nextAction = TeacherDashboardNextAction.revisitRevision;
  } else if (isProfileIncomplete) {
    nextAction = TeacherDashboardNextAction.completeProfile;
  } else if (draftCount > 0) {
    nextAction = TeacherDashboardNextAction.continueDraft;
  } else if (canAuthor) {
    nextAction = TeacherDashboardNextAction.createFirstLesson;
  } else if (draftCount + revisionCount > 0) {
    nextAction = TeacherDashboardNextAction.lessonsInProgress;
  } else {
    nextAction = TeacherDashboardNextAction.authoringUnavailable;
  }

  return TeacherDashboardSummary(
    draftCount: draftCount,
    revisionCount: revisionCount,
    attentionLessons: attention,
    continueLessons: continueList,
    nextAction: nextAction,
    isProfileIncomplete: isProfileIncomplete,
    needsAttention: revisionCount > 0 || isProfileIncomplete,
  );
}
