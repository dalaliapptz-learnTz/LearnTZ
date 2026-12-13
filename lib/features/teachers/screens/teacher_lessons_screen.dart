import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/design_system/components/components.dart';
import '../../../core/design_system/tokens/design_tokens.dart';
import '../../../core/routing/app_router.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../content_studio/lesson_authoring_models.dart';
import '../../content_studio/lesson_authoring_providers.dart';
import '../teacher_models.dart';
import '../teacher_providers.dart';
import '../widgets/teacher_workspace_state_widgets.dart';

/// Teacher lessons (Increment 3A.4): only RLS-visible own drafts /
/// revision-requested lessons. Create and Open re-read capabilities
/// fresh at tap time (Increment 3C.1) so revoked permission is honoured
/// gracefully; the server remains authoritative.
class TeacherLessonsScreen extends ConsumerWidget {
  const TeacherLessonsScreen({super.key});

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
      ref.invalidate(
        lessonAuthoringCapabilitiesProvider(profile.countryCode),
      );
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
  Widget build(BuildContext context, WidgetRef ref) {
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
    if (lessons.isEmpty) {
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
      lessons,
      profile: profile,
      isSuspended: isSuspended,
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
        onPressed: () async {
          if (await _authorableCaps(context, ref, l10n, profile) == null) {
            return;
          }
          if (!context.mounted) return;
          await context.push(
            AppRoutes.authorNewLesson,
            extra: AuthorLessonLaunchContext(
              countryCode: profile.countryCode,
              sourceEntry: 'teacher_workspace',
            ),
          );
        },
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
              for (final lesson in lessons) ...[
                AppCard(
                  onTap: isSuspended ? null : () => openLesson(lesson),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final narrow = constraints.maxWidth < 560;
                      final details = Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            lesson.title,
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
                              AppBadge(
                                label: lesson.isRevisionRequested
                                    ? l10n.teacherLessonsRevisionRequested
                                    : l10n.teacherLessonsDraft,
                                variant: lesson.isRevisionRequested
                                    ? AppBadgeVariant.warning
                                    : AppBadgeVariant.info,
                                size: AppBadgeSize.sm,
                              ),
                              if (lesson.updatedAt != null)
                                Text(
                                  l10n.teacherLessonsUpdatedAt(
                                    _formatUpdatedDate(lesson.updatedAt!),
                                  ),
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
                              label:
                                  '${l10n.teacherOpenLessonAction}. ${l10n.teacherSuspendedReadOnlyBody}',
                              child: TextButton.icon(
                                onPressed: null,
                                icon: const Icon(Icons.lock_outline, size: 18),
                                label: Text(l10n.teacherOpenLessonAction),
                              ),
                            )
                          : TextButton.icon(
                              onPressed: () => openLesson(lesson),
                              icon: const Icon(Icons.open_in_new, size: 18),
                              label: Text(l10n.teacherOpenLessonAction),
                            );
                      if (narrow) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            details,
                            const SizedBox(height: LearnTzSpacing.xs),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: action,
                            ),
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
                ),
                const SizedBox(height: LearnTzSpacing.sm),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _formatUpdatedDate(DateTime value) {
    final d = value.toLocal();
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final day = d.day.toString().padLeft(2, '0');
    return '$day ${months[d.month - 1]} ${d.year}';
  }
}
