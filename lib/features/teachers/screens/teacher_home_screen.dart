import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/design_system/components/components.dart';
import '../../../core/design_system/tokens/design_tokens.dart';
import '../../../core/routing/app_router.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../content_studio/lesson_authoring_models.dart';
import '../../content_studio/lesson_authoring_providers.dart';
import '../teacher_dashboard.dart';
import '../teacher_lesson_launch.dart';
import '../teacher_models.dart';
import '../teacher_providers.dart';
import '../widgets/teacher_dashboard_sections.dart';
import '../widgets/teacher_verification_status_card.dart';
import '../widgets/teacher_workspace_state_widgets.dart';

/// Teacher home (Increment 3A.4) and actionable dashboard (Increment
/// 3C.4): answers what needs attention, which lesson to continue, which
/// lessons need revision, what progress has been made, and what to do
/// next — using only already-authorised data (own drafts /
/// revision-requested lessons, profile, fresh capabilities). Create
/// Lesson reuses the Increment 2 backend capability (`canTeacherAuthor`
/// for the teacher's own country) and the Increment 3C.3 scope launch;
/// permission is never inferred from profile completeness alone.
class TeacherHomeScreen extends ConsumerWidget {
  const TeacherHomeScreen({super.key});

  bool _isProfileIncomplete(TeacherProfile profile) =>
      (profile.professionalTitle ?? '').trim().isEmpty &&
      (profile.biography ?? '').trim().isEmpty &&
      (profile.qualificationSummary ?? '').trim().isEmpty;

  /// Launches the shared Content Studio for a new lesson (Increment
  /// 3C.1/3C.3): capabilities are re-read fresh at tap time, then the
  /// eligible active specialisation scope is resolved (picker when more
  /// than one) and carried into the launch context. The server remains
  /// authoritative; nothing is inferred locally.
  Future<void> _launchNewLesson(
    BuildContext context,
    WidgetRef ref,
    TeacherProfile profile,
  ) => launchNewTeacherLesson(context: context, ref: ref, profile: profile);

  /// Opens an existing lesson in the studio (Increment 3C.1/3C.4):
  /// capabilities are re-read fresh at tap time (invalidate before
  /// `.future`, so a server-side revocation is honoured) and denial vs
  /// RPC failure stay distinct — both block navigation gracefully and
  /// leave the dashboard intact. The server remains authoritative.
  Future<void> _openLesson(
    BuildContext context,
    WidgetRef ref,
    TeacherProfile profile,
    TeacherLessonSummary lesson, {
    required bool isSuspended,
  }) async {
    if (isSuspended) return;
    final l10n = AppLocalizations.of(context)!;
    try {
      ref.invalidate(lessonAuthoringCapabilitiesProvider(profile.countryCode));
      final caps = await ref.read(
        lessonAuthoringCapabilitiesProvider(profile.countryCode).future,
      );
      if (!context.mounted) return;
      if (!profileIsAuthorable(caps, isSuspended: false)) {
        ref.invalidate(
          lessonAuthoringCapabilitiesProvider(profile.countryCode),
        );
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.teacherAuthoringLockedBody)),
        );
        return;
      }
      if (!context.mounted) return;
      await context.push(
        AppRoutes.authorNewLesson,
        extra: AuthorLessonLaunchContext(
          lessonId: lesson.id,
          sourceEntry: 'teacher_workspace',
        ),
      );
    } catch (_) {
      if (!context.mounted) return;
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
    // Dashboard summary (Increment 3C.4): null while lessons are
    // loading/errored so no section can masquerade as empty/all-clear.
    final dashboard = lessons == null
        ? null
        : buildTeacherDashboardSummary(
            lessons: lessons,
            profile: profile,
            canAuthor: canAuthor,
          );
    final showProfilePrompt = _isProfileIncomplete(profile);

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
                  onSubmitVerification: () =>
                      context.push(AppRoutes.teacherOnboardingVerification),
                ),
              ),
              if (showProfilePrompt && dashboard?.needsAttention != true) ...[
                const SizedBox(height: LearnTzSpacing.md),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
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
                        ],
                      ),
                      const SizedBox(height: LearnTzSpacing.xs),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: () =>
                              context.push(AppRoutes.teacherOnboarding),
                          child: Text(l10n.teacherStartOnboardingAction),
                        ),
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
                data: (_) {
                  final summary = dashboard!;
                  void openLesson(TeacherLessonSummary lesson) => _openLesson(
                    context,
                    ref,
                    profile,
                    lesson,
                    isSuspended: isSuspended,
                  );
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (summary.needsAttention) ...[
                        TeacherDashboardAttentionSection(
                          summary: summary,
                          isSuspended: isSuspended,
                          onOpenLesson: openLesson,
                          onCompleteProfile: () =>
                              context.push(AppRoutes.teacherOnboarding),
                          onViewAllLessons: () =>
                              context.push(AppRoutes.teacherLessons),
                        ),
                        const SizedBox(height: LearnTzSpacing.lg),
                      ] else ...[
                        const TeacherDashboardAllClearNote(),
                        const SizedBox(height: LearnTzSpacing.lg),
                      ],
                      TeacherDashboardContinueSection(
                        summary: summary,
                        isSuspended: isSuspended,
                        onOpenLesson: openLesson,
                      ),
                      const SizedBox(height: LearnTzSpacing.lg),
                      TeacherDashboardProgressSection(
                        summary: summary,
                        onViewDrafts: () =>
                            context.push(AppRoutes.teacherLessons),
                        onViewRevisions: () =>
                            context.push(AppRoutes.teacherLessons),
                      ),
                      const SizedBox(height: LearnTzSpacing.lg),
                      TeacherDashboardNextStepSection(summary: summary),
                    ],
                  );
                },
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
              const SizedBox(height: LearnTzSpacing.md),
              AppButton(
                label: 'Teacher Economy, Wallet & Referrals',
                icon: Icons.account_balance_wallet_outlined,
                variant: AppButtonVariant.outlined,
                isFullWidth: true,
                onPressed: () => context.push(AppRoutes.teacherEconomy),
              ),
              const SizedBox(height: LearnTzSpacing.lg),
              // Workstream B (Increment 2): teacher community feed. Always
              // shown (suspended teachers get the read-only banner there);
              // the B1 RPCs remain the authority at tap time.
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.forum_outlined,
                          color: LearnTzColors.primary,
                        ),
                        const SizedBox(width: LearnTzSpacing.sm),
                        Flexible(
                          child: Text(
                            l10n.teacherSocialHomeCardTitle,
                            style: LearnTzTypography.h4.copyWith(
                              color: LearnTzColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: LearnTzSpacing.xs),
                    Text(
                      l10n.teacherSocialHomeCardBody,
                      style: LearnTzTypography.bodyRegular.copyWith(
                        color: LearnTzColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: LearnTzSpacing.md),
                    AppButton(
                      label: l10n.teacherSocialOpenAction,
                      variant: AppButtonVariant.outlined,
                      isFullWidth: true,
                      onPressed: () => context.push(AppRoutes.teacherSocial),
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
}
