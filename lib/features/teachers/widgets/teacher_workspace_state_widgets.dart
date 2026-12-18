import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../core/design_system/components/components.dart';
import '../../../core/design_system/tokens/design_tokens.dart';
import '../../../core/routing/app_router.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Shared loading/error/empty presentation for the teacher workspace
/// (Increment 3B). The critical invariant: a provider error is NEVER
/// presented as "not provisioned", a zero count, or an empty list. Only a
/// successfully loaded null profile may show the not-provisioned state.

/// Centered loading indicator with an accessible label.
class TeacherLoadingState extends StatelessWidget {
  const TeacherLoadingState({super.key, this.message});

  final String? message;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(LearnTzSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              label: message ?? l10n.teacherWorkspaceTitle,
              child: const CircularProgressIndicator(),
            ),
            if (message != null) ...[
              const SizedBox(height: LearnTzSpacing.md),
              Text(
                message!,
                style: LearnTzTypography.bodyRegular.copyWith(
                  color: LearnTzColors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Full-screen load failure with retry. Used when the primary profile
/// (or lessons) provider fails — distinct from a loaded empty/null state.
class TeacherErrorState extends StatelessWidget {
  const TeacherErrorState({
    required this.onRetry,
    super.key,
    this.body,
    this.title,
  });

  final VoidCallback onRetry;
  final String? title;
  final String? body;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AppEmptyState(
      icon: Icons.cloud_off_outlined,
      iconColor: LearnTzColors.errorText,
      iconBackgroundColor: LearnTzColors.errorBg,
      title: title ?? l10n.teacherLoadFailedTitle,
      message: body ?? l10n.teacherLoadFailedBody,
      actionLabel: l10n.teacherRetryAction,
      onAction: onRetry,
    );
  }
}

/// Compact inline error with retry, for nested sections (specialisations,
/// latest application, catalogue, capabilities, lesson counts) whose
/// failure must not be masked as an empty/zero state.
class TeacherSectionError extends StatelessWidget {
  const TeacherSectionError({
    required this.body,
    required this.onRetry,
    super.key,
  });

  final String body;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AppCard(
      padding: LearnTzSpacing.cardPaddingDense,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.error_outline,
            color: LearnTzColors.errorText,
            size: 22,
          ),
          const SizedBox(width: LearnTzSpacing.sm),
          Expanded(
            child: Text(
              body,
              style: LearnTzTypography.bodyRegular.copyWith(
                color: LearnTzColors.textPrimary,
              ),
            ),
          ),
          TextButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh, size: 18),
            label: Text(l10n.teacherRetryAction),
          ),
        ],
      ),
    );
  }
}

/// Shown ONLY for a successfully loaded null teacher profile (the signed-in
/// user has no `teacher_profiles` row). Provider errors must use
/// [TeacherErrorState] instead.
class TeacherNotProvisionedState extends StatelessWidget {
  const TeacherNotProvisionedState({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AppEmptyState(
      icon: Icons.school_outlined,
      title: l10n.teacherNotProvisionedTitle,
      message: l10n.teacherNotProvisionedBody,
      actionLabel: l10n.teacherBackToAccountAction,
      onAction: () => context.go(AppRoutes.account),
    );
  }
}

/// Read-only notice for suspended teachers. Presentation only — backend
/// authorization (verification status + authoring capabilities RPC) stays
/// authoritative; suspended teachers keep read-only workspace access.
class TeacherSuspendedBanner extends StatelessWidget {
  const TeacherSuspendedBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Semantics(
      container: true,
      label:
          '${l10n.teacherStatusSuspended}. ${l10n.teacherSuspendedReadOnlyBody}',
      child: AppCard(
        padding: LearnTzSpacing.cardPaddingDense,
        backgroundColor: LearnTzColors.errorBg,
        borderColor: LearnTzColors.errorBorder,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              Icons.pause_circle_outline,
              color: LearnTzColors.errorText,
              size: 24,
            ),
            const SizedBox(width: LearnTzSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.teacherStatusSuspended,
                    style: LearnTzTypography.bodyRegular.copyWith(
                      fontWeight: FontWeight.w700,
                      color: LearnTzColors.errorText,
                    ),
                  ),
                  const SizedBox(height: LearnTzSpacing.xxs),
                  Text(
                    l10n.teacherSuspendedReadOnlyBody,
                    style: LearnTzTypography.bodyRegular.copyWith(
                      color: LearnTzColors.textPrimary,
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
