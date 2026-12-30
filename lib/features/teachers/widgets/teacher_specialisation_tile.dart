import 'package:material_ui/material_ui.dart';

import '../../../core/design_system/components/components.dart';
import '../../../core/design_system/tokens/design_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../teacher_models.dart';

/// Display (and deactivate) tile for one own specialisation. EDU-3A
/// scope is display/deactivate only — no add-new workflow.
class TeacherSpecialisationTile extends StatelessWidget {
  const TeacherSpecialisationTile({
    required this.specialisation,
    required this.levelName,
    required this.gradeName,
    this.onDeactivate,
    this.isBusy = false,
    super.key,
  });

  final TeacherSpecialisation specialisation;

  /// Resolved display names from the curriculum catalogue (nullable —
  /// ids render as a safe fallback when the catalogue is unavailable).
  final String? levelName;
  final String? gradeName;
  final VoidCallback? onDeactivate;
  final bool isBusy;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isActive = specialisation.isActive;
    final scopeText = gradeName?.trim().isNotEmpty == true
        ? '${levelName ?? ''} • ${gradeName!.trim()}'
        : (levelName?.trim().isNotEmpty == true
              ? levelName!.trim()
              : l10n.teacherSpecialisationLevelWide);

    return AppCard(
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: isActive
                  ? LearnTzColors.primary50
                  : LearnTzColors.neutral100,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.menu_book_outlined,
              color: isActive
                  ? LearnTzColors.primary700
                  : LearnTzColors.neutral500,
              size: 22,
            ),
          ),
          const SizedBox(width: LearnTzSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  scopeText,
                  style: LearnTzTypography.bodyRegular.copyWith(
                    fontWeight: FontWeight.w600,
                    color: LearnTzColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                AppBadge(
                  label: isActive
                      ? l10n.teacherSpecialisationActive
                      : l10n.teacherSpecialisationInactive,
                  variant: isActive
                      ? AppBadgeVariant.success
                      : AppBadgeVariant.neutral,
                  size: AppBadgeSize.sm,
                ),
              ],
            ),
          ),
          if (isActive && onDeactivate != null)
            if (isBusy)
              Semantics(
                label: l10n.teacherDeactivateSpecialisation,
                child: const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else
              TextButton(
                onPressed: onDeactivate,
                child: Text(l10n.teacherDeactivateSpecialisation),
              ),
        ],
      ),
    );
  }
}
