import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/design_system/components/components.dart';
import '../../../core/design_system/tokens/design_tokens.dart';
import '../../../core/routing/app_router.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../content_studio/lesson_authoring_models.dart';
import '../../content_studio/lesson_authoring_providers.dart';
import '../teacher_lesson_launch.dart';
import '../teacher_models.dart';
import '../teacher_providers.dart';
import '../widgets/teacher_workspace_state_widgets.dart';

enum _TeacherLessonStatusFilter { all, drafts, revisionRequested }

/// Teacher lessons (Increment 3A.4, workflow clarity in Increment 3C.2):
/// only RLS-visible own drafts / revision-requested lessons. Search,
/// filtering and sorting are purely client-side derivations over data that
/// has already been loaded and authorized for the signed-in teacher; they
/// never trigger additional backend requests. Create re-reads capabilities
/// fresh at tap time and resolves specialisation scope (Increment 3C.3),
/// while lesson actions re-read capabilities fresh (Increment 3C.1) so
/// revoked permission is honoured gracefully; the server is authoritative.
class TeacherLessonsScreen extends ConsumerStatefulWidget {
  const TeacherLessonsScreen({super.key});

  @override
  ConsumerState<TeacherLessonsScreen> createState() =>
      _TeacherLessonsScreenState();
}

class _TeacherLessonsScreenState extends ConsumerState<TeacherLessonsScreen> {
  final TextEditingController _searchController = TextEditingController();
  _TeacherLessonStatusFilter _statusFilter = _TeacherLessonStatusFilter.all;
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _clearSearchAndFilters() {
    setState(() {
      _searchController.clear();
      _searchQuery = '';
      _statusFilter = _TeacherLessonStatusFilter.all;
    });
  }

  /// Re-reads capabilities at launch time; returns the payload when the
  /// teacher may author, otherwise shows the locked/failed message,
  /// refreshes the capability provider, and returns null.
  Future<LessonAuthoringCapabilities?> _authorableCaps(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    TeacherProfile profile,
  ) async {
    try {
      // Invalidate before reading so `.future` performs a genuine
      // refetch: `ref.read(...).future` alone would return the cached
      // value and a server-side revocation would go unnoticed.
      ref.invalidate(lessonAuthoringCapabilitiesProvider(profile.countryCode));
      final caps = await ref.read(
        lessonAuthoringCapabilitiesProvider(profile.countryCode).future,
      );
      if (!context.mounted) return null;
      if (!profileIsAuthorable(caps, isSuspended: false)) {
        ref.invalidate(
          lessonAuthoringCapabilitiesProvider(profile.countryCode),
        );
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.teacherAuthoringLockedBody)),
        );
        return null;
      }
      return caps;
    } catch (_) {
      if (!context.mounted) return null;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.teacherCapabilitiesLoadFailedBody)),
      );
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final profileAsync = ref.watch(myTeacherProfileProvider);
    final lessonsAsync = ref.watch(myDraftLessonsProvider);

    return Container(
      color: LearnTzColors.background,
      child: profileAsync.when(
        loading: () => const TeacherLoadingState(),
        // A profile failure must never masquerade as "no lessons".
        error: (_, _) => TeacherErrorState(
          onRetry: () => ref.invalidate(myTeacherProfileProvider),
        ),
        data: (profile) {
          if (profile == null) return const TeacherNotProvisionedState();
          final isSuspended =
              profile.verificationStatus == TeacherVerificationStatus.suspended;
          final capsAsync = ref.watch(
            lessonAuthoringCapabilitiesProvider(profile.countryCode),
          );
          final canAuthor = profileIsAuthorable(
            capsAsync.asData?.value,
            isSuspended: isSuspended,
          );
          return lessonsAsync.when(
            loading: () => const TeacherLoadingState(),
            error: (_, _) => TeacherErrorState(
              body: l10n.teacherLessonsLoadFailedBody,
              onRetry: () => ref.invalidate(myDraftLessonsProvider),
            ),
            data: (lessons) => _buildContent(
              context,
              ref,
              l10n,
              profile: profile,
              lessons: lessons,
              isSuspended: isSuspended,
              canAuthor: canAuthor,
              capsAsync: capsAsync,
            ),
          );
        },
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n, {
    required TeacherProfile profile,
    required List<TeacherLessonSummary> lessons,
    required bool isSuspended,
    required bool canAuthor,
    required AsyncValue<LessonAuthoringCapabilities> capsAsync,
  }) {
    // Defence in depth: the repository/RLS contract already returns only
    // the signed-in teacher's draft and revision-requested lessons, but the
    // screen must never render any other workflow status if a caller ever
    // supplies a broader list.
    final workflowLessons = lessons
        .where(
          (lesson) =>
              lesson.status == 'draft' || lesson.status == 'revision_requested',
        )
        .toList(growable: false);
    if (workflowLessons.isEmpty) {
      return Column(
        children: [
          if (isSuspended)
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: TeacherSuspendedBanner(),
            ),
          Expanded(
            child: AppEmptyState(
              icon: Icons.menu_book_outlined,
              title: l10n.teacherMyLessonsEmptyTitle,
              message: l10n.teacherMyLessonsEmptyBody,
              actionLabel: isSuspended
                  ? null
                  : l10n.teacherBackToTeacherHomeAction,
              onAction: isSuspended
                  ? null
                  : () => context.go(AppRoutes.teacher),
            ),
          ),
          if (!isSuspended)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: _buildCreateAction(
                context,
                ref,
                l10n,
                profile,
                canAuthor,
                capsAsync,
              ),
            ),
        ],
      );
    }
    return _buildList(
      context,
      ref,
      l10n,
      workflowLessons,
      profile: profile,
      isSuspended: isSuspended,
      canAuthor: canAuthor,
      capsAsync: capsAsync,
    );
  }

  static int _compareByMostRecentlyUpdated(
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

  static bool _matchesSearch(TeacherLessonSummary lesson, String query) {
    final normalizedQuery = query.trim().toLowerCase();
    if (normalizedQuery.isEmpty) return true;
    return lesson.title.trim().toLowerCase().contains(normalizedQuery);
  }

  static bool _matchesStatus(
    TeacherLessonSummary lesson,
    _TeacherLessonStatusFilter filter,
  ) {
    return switch (filter) {
      _TeacherLessonStatusFilter.all => true,
      _TeacherLessonStatusFilter.drafts => !lesson.isRevisionRequested,
      _TeacherLessonStatusFilter.revisionRequested =>
        lesson.isRevisionRequested,
    };
  }

  String _statusFilterLabel(
    AppLocalizations l10n,
    _TeacherLessonStatusFilter filter,
  ) {
    return switch (filter) {
      _TeacherLessonStatusFilter.all => l10n.teacherMyLessonsFilterAll,
      _TeacherLessonStatusFilter.drafts => l10n.teacherMyLessonsFilterDrafts,
      _TeacherLessonStatusFilter.revisionRequested =>
        l10n.teacherMyLessonsFilterRevisions,
    };
  }

  Widget _buildSearchAndFilterControls(
    BuildContext context,
    AppLocalizations l10n, {
    required bool hasActiveFilters,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          label: l10n.teacherMyLessonsSearchLabel,
          child: AppTextField(
            label: l10n.teacherMyLessonsSearchLabel,
            hint: l10n.teacherMyLessonsSearchHint,
            controller: _searchController,
            prefixIcon: Icons.search,
            suffixIcon: _searchQuery.trim().isEmpty
                ? null
                : IconButton(
                    tooltip: l10n.teacherMyLessonsClearSearchAction,
                    icon: const Icon(Icons.clear, size: 20),
                    onPressed: () => setState(() {
                      _searchController.clear();
                      _searchQuery = '';
                    }),
                  ),
            onChanged: (value) => setState(() => _searchQuery = value),
            textInputAction: TextInputAction.search,
          ),
        ),
        const SizedBox(height: LearnTzSpacing.md),
        Semantics(
          container: true,
          label: l10n.teacherMyLessonsFilterLabel,
          child: Wrap(
            spacing: LearnTzSpacing.sm,
            runSpacing: LearnTzSpacing.xs,
            children: [
              for (final filter in _TeacherLessonStatusFilter.values)
                Semantics(
                  selected: _statusFilter == filter,
                  label:
                      '${l10n.teacherMyLessonsFilterLabel}: '
                      '${_statusFilterLabel(l10n, filter)}',
                  child: AppButton(
                    label: _statusFilterLabel(l10n, filter),
                    size: AppButtonSize.sm,
                    variant: _statusFilter == filter
                        ? AppButtonVariant.primary
                        : AppButtonVariant.outlined,
                    onPressed: () => setState(() => _statusFilter = filter),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: LearnTzSpacing.sm),
        Row(
          children: [
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Text(
                  l10n.teacherMyLessonsSortLabel,
                  style: LearnTzTypography.caption.copyWith(
                    color: LearnTzColors.textSecondary,
                  ),
                ),
              ),
            ),
            if (hasActiveFilters)
              TextButton.icon(
                onPressed: _clearSearchAndFilters,
                icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
                label: Text(l10n.teacherMyLessonsClearFiltersAction),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildSectionEmptyState(
    BuildContext context,
    AppLocalizations l10n, {
    required IconData icon,
    required String title,
    required String message,
  }) {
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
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
    );
  }

  Widget _buildSectionHeader(
    AppLocalizations l10n, {
    required String title,
    required int count,
  }) {
    return Semantics(
      container: true,
      label: '$title: $count',
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: LearnTzTypography.h4.copyWith(
                color: LearnTzColors.textPrimary,
              ),
            ),
          ),
          AppBadge(
            label: '$count',
            variant: AppBadgeVariant.neutral,
            size: AppBadgeSize.sm,
            icon: Icons.inbox_outlined,
          ),
        ],
      ),
    );
  }

  Widget _buildCreateAction(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    TeacherProfile profile,
    bool canAuthor,
    AsyncValue<LessonAuthoringCapabilities> capsAsync,
  ) {
    if (canAuthor) {
      return AppButton(
        label: l10n.teacherCreateLessonAction,
        icon: Icons.add,
        isFullWidth: true,
        // Increment 3C.3: fresh capability revalidation, then eligible
        // specialisation scope selection (see teacher_lesson_launch.dart).
        onPressed: () => launchNewTeacherLesson(
          context: context,
          ref: ref,
          profile: profile,
        ),
      );
    }
    if (capsAsync.isLoading) {
      return AppButton(
        label: l10n.teacherCreateLessonAction,
        icon: Icons.lock_outline,
        isFullWidth: true,
        isLoading: true,
        onPressed: null,
      );
    }
    if (capsAsync.hasError) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppButton(
            label: l10n.teacherCreateLessonAction,
            icon: Icons.lock_outline,
            isFullWidth: true,
            onPressed: null,
          ),
          const SizedBox(height: LearnTzSpacing.sm),
          TeacherSectionError(
            body: l10n.teacherCapabilitiesLoadFailedBody,
            onRetry: () => ref.invalidate(
              lessonAuthoringCapabilitiesProvider(profile.countryCode),
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppButton(
          label: l10n.teacherCreateLessonAction,
          icon: Icons.lock_outline,
          isFullWidth: true,
          onPressed: null,
        ),
        const SizedBox(height: LearnTzSpacing.sm),
        Text(
          l10n.teacherAuthoringLockedBody,
          style: LearnTzTypography.bodySmall.copyWith(
            color: LearnTzColors.textSecondary,
          ),
        ),
      ],
    );
  }

  Widget _buildList(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    List<TeacherLessonSummary> lessons, {
    required TeacherProfile profile,
    bool isSuspended = false,
    required bool canAuthor,
    required AsyncValue<LessonAuthoringCapabilities> capsAsync,
  }) {
    Future<void> openLesson(TeacherLessonSummary lesson) async {
      if (isSuspended) return;
      if (await _authorableCaps(context, ref, l10n, profile) == null) return;
      if (!context.mounted) return;
      await context.push(
        AppRoutes.authorNewLesson,
        extra: AuthorLessonLaunchContext(
          lessonId: lesson.id,
          sourceEntry: 'teacher_workspace',
        ),
      );
    }

    final isFiltering =
        _statusFilter != _TeacherLessonStatusFilter.all ||
        _searchQuery.trim().isNotEmpty;
    final visibleLessons =
        lessons
            .where((lesson) => _matchesStatus(lesson, _statusFilter))
            .where((lesson) => _matchesSearch(lesson, _searchQuery))
            .toList(growable: false)
          ..sort(_compareByMostRecentlyUpdated);
    final visibleDrafts = visibleLessons
        .where((lesson) => !lesson.isRevisionRequested)
        .toList(growable: false);
    final visibleRevisions = visibleLessons
        .where((lesson) => lesson.isRevisionRequested)
        .toList(growable: false);
    final showDrafts =
        _statusFilter != _TeacherLessonStatusFilter.revisionRequested;
    final showRevisions = _statusFilter != _TeacherLessonStatusFilter.drafts;

    Widget buildLessonSection({
      required String title,
      required List<TeacherLessonSummary> sectionLessons,
      required IconData emptyIcon,
      required String emptyTitle,
      required String emptyBody,
    }) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildSectionHeader(l10n, title: title, count: sectionLessons.length),
          const SizedBox(height: LearnTzSpacing.sm),
          if (sectionLessons.isEmpty)
            _buildSectionEmptyState(
              context,
              l10n,
              icon: emptyIcon,
              title: emptyTitle,
              message: emptyBody,
            )
          else
            for (final lesson in sectionLessons) ...[
              _buildLessonCard(
                context,
                l10n,
                lesson,
                isSuspended: isSuspended,
                onOpen: () => openLesson(lesson),
              ),
              const SizedBox(height: LearnTzSpacing.sm),
            ],
        ],
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.teacherMyLessonsTitle,
                style: LearnTzTypography.h2.copyWith(
                  color: LearnTzColors.textPrimary,
                ),
              ),
              if (isSuspended) ...[
                const SizedBox(height: LearnTzSpacing.md),
                const TeacherSuspendedBanner(),
              ],
              const SizedBox(height: LearnTzSpacing.lg),
              _buildSearchAndFilterControls(
                context,
                l10n,
                hasActiveFilters: isFiltering,
              ),
              const SizedBox(height: LearnTzSpacing.lg),
              if (visibleLessons.isEmpty)
                _buildSectionEmptyState(
                  context,
                  l10n,
                  icon: Icons.search_off_outlined,
                  title: l10n.teacherMyLessonsNoResultsTitle,
                  message: l10n.teacherMyLessonsNoResultsBody,
                )
              else ...[
                if (showDrafts)
                  buildLessonSection(
                    title: l10n.teacherMyLessonsDraftsTitle,
                    sectionLessons: visibleDrafts,
                    emptyIcon: Icons.drafts_outlined,
                    emptyTitle: l10n.teacherMyLessonsDraftsEmptyTitle,
                    emptyBody: l10n.teacherMyLessonsDraftsEmptyBody,
                  ),
                if (showDrafts && showRevisions)
                  const SizedBox(height: LearnTzSpacing.lg),
                if (showRevisions)
                  buildLessonSection(
                    title: l10n.teacherMyLessonsRevisionsTitle,
                    sectionLessons: visibleRevisions,
                    emptyIcon: Icons.fact_check_outlined,
                    emptyTitle: l10n.teacherMyLessonsRevisionsEmptyTitle,
                    emptyBody: l10n.teacherMyLessonsRevisionsEmptyBody,
                  ),
              ],
              if (!isSuspended) ...[
                const SizedBox(height: LearnTzSpacing.lg),
                _buildCreateAction(
                  context,
                  ref,
                  l10n,
                  profile,
                  canAuthor,
                  capsAsync,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLessonCard(
    BuildContext context,
    AppLocalizations l10n,
    TeacherLessonSummary lesson, {
    required bool isSuspended,
    required VoidCallback onOpen,
  }) {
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
      // missing locale bundle can never crash the lessons list.
      return DateFormat.yMMMd('en').format(value.toLocal());
    }
  }
}
