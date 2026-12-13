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
import '../widgets/teacher_verification_status_card.dart';
import '../widgets/teacher_workspace_state_widgets.dart';

/// Teacher home (Increment 3A.4). Create Lesson reuses the Increment 2
/// backend capability (`canTeacherAuthor` for the teacher's own country);
/// permission is never inferred from profile completeness alone.
class TeacherHomeScreen extends ConsumerWidget {
  const TeacherHomeScreen({super.key});

  bool _isProfileIncomplete(TeacherProfile profile) =>
      (profile.professionalTitle ?? '').trim().isEmpty &&
      (profile.biography ?? '').trim().isEmpty &&
      (profile.qualificationSummary ?? '').trim().isEmpty;

  /// Launches the shared Content Studio for a new lesson (Increment 3C.1):
  /// capabilities are re-read fresh at tap time so a revoked permission is
  /// honoured gracefully instead of opening the studio on stale state.
  /// The server remains authoritative; nothing is inferred locally.
  Future<void> _launchNewLesson(
    BuildContext context,
    WidgetRef ref,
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
      if (!context.mounted) return;
      if (!profileIsAuthorable(caps, isSuspended: false)) {
        ref.invalidate(
          lessonAuthoringCapabilitiesProvider(profile.countryCode),
        );
        final l10n = AppLocalizations.of(context)!;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.teacherAuthoringLockedBody)),
        );
        return;
      }
      await context.push(
        AppRoutes.authorNewLesson,
        extra: AuthorLessonLaunchContext(
          countryCode: profile.countryCode,
          sourceEntry: 'teacher_workspace',
        ),
      );
    } catch (_) {
      if (!context.mounted) return;
      final l10n = AppLocalizations.of(context)!;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.teacherCapabilitiesLoadFailedBody)),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final profileAsync = ref.watch(myTeacherProfileProvider);
    return Container(
      color: LearnTzColors.background,
      child: profileAsync.when(
        loading: () => const TeacherLoadingState(),
        // Provider/network/database failure is NOT "not provisioned":
        // show a retryable error so the user is never misdirected.
        error: (_, _) => TeacherErrorState(
          onRetry: () => ref.invalidate(myTeacherProfileProvider),
        ),
        data: (profile) {
          // Loaded null == successfully confirmed unprovisioned.
          if (profile == null) return const TeacherNotProvisionedState();
          return _buildBody(context, ref, l10n, profile);
        },
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    TeacherProfile profile,
  ) {
    final isSuspended =
        profile.verificationStatus == TeacherVerificationStatus.suspended;
    final latestAppAsync = ref.watch(myLatestVerificationApplicationProvider);
    final lessonsAsync = ref.watch(myDraftLessonsProvider);
    final capsAsync = ref.watch(
      lessonAuthoringCapabilitiesProvider(profile.countryCode),
    );
    // Authoring is locked while capabilities are loading/unknown and when
    // the server denies. Suspended teachers are additionally read-only.
    final canAuthor = profileIsAuthorable(
      capsAsync.asData?.value,
      isSuspended: isSuspended,
    );
    final lessons = lessonsAsync.asData?.value;
    final drafts = lessons?.where((l) => !l.isRevisionRequested).length;
    final revisions = lessons?.where((l) => l.isRevisionRequested).length;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                profile.fullName.trim().isEmpty
                    ? l10n.teacherWelcomeTitle
                    : '${l10n.teacherWelcomeTitle}, ${profile.fullName.trim()}',
                style: LearnTzTypography.h2.copyWith(
                  color: LearnTzColors.textPrimary,
                ),
              ),
              const SizedBox(height: LearnTzSpacing.xs),
              Text(
                l10n.teacherWorkspaceSubtitle,
                style: LearnTzTypography.bodyRegular.copyWith(
                  color: LearnTzColors.textSecondary,
                ),
              ),
              const SizedBox(height: LearnTzSpacing.lg),
              if (isSuspended) ...[
                const TeacherSuspendedBanner(),
                const SizedBox(height: LearnTzSpacing.md),
              ],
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
                data: (latestApp) => TeacherVerificationStatusCard(
                  status: profile.verificationStatus,
                  latestApplication: latestApp,
                ),
              ),
              if (_isProfileIncomplete(profile)) ...[
                const SizedBox(height: LearnTzSpacing.md),
                AppCard(
                  child: Row(
                    children: [
                      const Icon(Icons.edit_note_outlined),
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
                        onPressed: () =>
                            context.push(AppRoutes.teacherOnboarding),
                        child: Text(l10n.teacherStartOnboardingAction),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: LearnTzSpacing.lg),
              lessonsAsync.when(
                loading: () => const Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 88,
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    ),
                    SizedBox(width: LearnTzSpacing.md),
                    Expanded(
                      child: SizedBox(
                        height: 88,
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    ),
                  ],
                ),
                error: (_, _) => TeacherSectionError(
                  body: l10n.teacherLessonsLoadFailedBody,
                  onRetry: () => ref.invalidate(myDraftLessonsProvider),
                ),
                data: (_) => Row(
                  children: [
                    Expanded(
                      child: AppStatCard(
                        label: l10n.teacherHomeDraftsTitle,
                        value: '$drafts',
                        icon: Icons.drafts_outlined,
                        onTap: () => context.push(AppRoutes.teacherLessons),
                      ),
                    ),
                    const SizedBox(width: LearnTzSpacing.md),
                    Expanded(
                      child: AppStatCard(
                        label: l10n.teacherHomeRevisionsTitle,
                        value: '$revisions',
                        icon: Icons.fact_check_outlined,
                        onTap: () => context.push(AppRoutes.teacherLessons),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: LearnTzSpacing.lg),
              if (canAuthor)
                AppButton(
                  label: l10n.teacherCreateLessonAction,
                  icon: Icons.add,
                  isFullWidth: true,
                  onPressed: () => _launchNewLesson(context, ref, profile),
                )
              else if (isSuspended)
                Semantics(
                  label:
                      '${l10n.teacherCreateLessonAction}. ${l10n.teacherSuspendedReadOnlyBody}',
                  child: AppButton(
                    label: l10n.teacherCreateLessonAction,
                    icon: Icons.lock_outline,
                    isFullWidth: true,
                    onPressed: null,
                  ),
                )
              else if (capsAsync.isLoading)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppButton(
                      label: l10n.teacherCreateLessonAction,
                      icon: Icons.lock_outline,
                      isFullWidth: true,
                      isLoading: true,
                      onPressed: null,
                    ),
                    const SizedBox(height: LearnTzSpacing.sm),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        l10n.teacherCheckingAuthoringBody,
                        style: LearnTzTypography.bodySmall.copyWith(
                          color: LearnTzColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                )
              else if (capsAsync.hasError)
                Column(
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
                        lessonAuthoringCapabilitiesProvider(
                          profile.countryCode,
                        ),
                      ),
                    ),
                  ],
                )
              else ...[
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
              const SizedBox(height: LearnTzSpacing.md),
              AppButton(
                label: l10n.teacherHomeViewAllLessonsAction,
                variant: AppButtonVariant.outlined,
                isFullWidth: true,
                onPressed: () => context.push(AppRoutes.teacherLessons),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
