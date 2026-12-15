import 'package:material_ui/material_ui.dart';

import '../../../core/design_system/components/components.dart';
import '../../../core/design_system/tokens/design_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../teacher_models.dart';

/// Calm verification-state presentation. Status is server-controlled;
/// this widget only explains it — it never offers a status change.
/// The latest application refines the message (e.g. under review,
/// rejected with the staff decision reason shown to the owner only).
class TeacherVerificationStatusCard extends StatelessWidget {
  const TeacherVerificationStatusCard({
    required this.status,
    required this.latestApplication,
    this.onSubmitVerification,
    super.key,
  });

  final TeacherVerificationStatus status;
  final TeacherVerificationApplication? latestApplication;

  /// Optional submission entry point. The button is rendered only when
  /// this is non-null and [canSubmitTeacherVerification] passes, so
  /// onboarding's status step (which already shows the submission form
  /// inline) simply omits the callback.
  final VoidCallback? onSubmitVerification;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final app = latestApplication;

    final (
      String title,
      String body,
      AppBadgeVariant variant,
      IconData icon,
    ) = switch (status) {
      TeacherVerificationStatus.verified => (
        l10n.teacherStatusVerified,
        l10n.teacherStatusVerifiedBody,
        AppBadgeVariant.success,
        Icons.verified_outlined,
      ),
      TeacherVerificationStatus.suspended => (
        l10n.teacherStatusSuspended,
        l10n.teacherStatusSuspendedBody,
        AppBadgeVariant.error,
        Icons.pause_circle_outline,
      ),
      TeacherVerificationStatus.rejected => (
        l10n.teacherStatusRejected,
        app?.decisionReason?.trim().isNotEmpty == true
            ? app!.decisionReason!.trim()
            : l10n.teacherStatusRejectedBody,
        AppBadgeVariant.warning,
        Icons.info_outline,
      ),
      TeacherVerificationStatus.pending => (
        l10n.teacherStatusPending,
        l10n.teacherStatusPendingBody,
        AppBadgeVariant.primary,
        Icons.hourglass_empty,
      ),
      TeacherVerificationStatus.unverified =>
        app != null && app.status.isActive
            ? (
                l10n.teacherStatusPending,
                l10n.teacherStatusPendingBody,
                AppBadgeVariant.primary,
                Icons.hourglass_empty,
              )
            : (
                l10n.teacherStatusUnverified,
                l10n.teacherStatusUnverifiedBody,
                AppBadgeVariant.neutral,
                Icons.shield_outlined,
              ),
    };

    final showSubmitDocuments =
        onSubmitVerification != null &&
        canSubmitTeacherVerification(status: status, latestApplication: app);

    return AppCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: LearnTzColors.primary50,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: LearnTzColors.primary700, size: 22),
          ),
          const SizedBox(width: LearnTzSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Stacked on narrow screens: the badge label alone can
                // exceed the text column width (e.g. Kiswahili at 320px).
                LayoutBuilder(
                  builder: (context, constraints) {
                    final heading = Text(
                      l10n.teacherVerificationTitle,
                      style: LearnTzTypography.bodyRegular.copyWith(
                        fontWeight: FontWeight.w700,
                        color: LearnTzColors.textPrimary,
                      ),
                    );
                    final badge = AppBadge(
                      label: title,
                      variant: variant,
                      size: AppBadgeSize.sm,
                    );
                    if (constraints.maxWidth < 420) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          heading,
                          const SizedBox(height: LearnTzSpacing.xs),
                          badge,
                        ],
                      );
                    }
                    return Wrap(
                      spacing: LearnTzSpacing.sm,
                      runSpacing: LearnTzSpacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [heading, badge],
                    );
                  },
                ),
                const SizedBox(height: LearnTzSpacing.xs),
                Text(
                  body,
                  style: LearnTzTypography.bodyRegular.copyWith(
                    color: LearnTzColors.textSecondary,
                  ),
                ),
                if (showSubmitDocuments) ...[
                  const SizedBox(height: LearnTzSpacing.md),
                  AppButton(
                    key: const ValueKey(
                      'teacher-verification-submit-documents',
                    ),
                    label: l10n.teacherVerificationSubmitDocumentsAction,
                    icon: Icons.upload_file_outlined,
                    isFullWidth: true,
                    onPressed: onSubmitVerification,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
