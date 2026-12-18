import 'package:material_ui/material_ui.dart';

import '../../../core/design_system/components/components.dart';
import '../../../core/design_system/tokens/design_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../teacher_models.dart';

/// Scope-selection sheet for teachers with more than one eligible active
/// specialisation (Increment 3C.3). Nothing is pre-selected: the teacher
/// must explicitly choose an option, then confirm. Cancel (button, close
/// icon, barrier tap or back) returns null and never launches the studio.
///
/// Options are radio-style semantics (selected state announced, ≥48dp
/// touch targets, keyboard focusable) with long names wrapping inside a
/// scrollable, width-capped sheet that works at 320px and on tablet/
/// desktop.
class TeacherScopePicker extends StatefulWidget {
  const TeacherScopePicker({super.key, required this.scopes});

  final List<TeacherAuthoringScope> scopes;

  @override
  State<TeacherScopePicker> createState() => _TeacherScopePickerState();
}

class _TeacherScopePickerState extends State<TeacherScopePicker> {
  String? _selectedId;

  void _confirm() {
    final id = _selectedId;
    if (id == null) return;
    final match = widget.scopes.where((s) => s.specialisation.id == id);
    if (match.isEmpty) return;
    Navigator.of(context).pop(match.first);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final media = MediaQuery.of(context);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 640,
            maxHeight: media.size.height * 0.85,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: LearnTzColors.neutral200,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: LearnTzSpacing.md),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        l10n.teacherScopePickerTitle,
                        style: LearnTzTypography.h3.copyWith(
                          color: LearnTzColors.textPrimary,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: l10n.teacherCancelAction,
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: LearnTzSpacing.xs),
                Text(
                  l10n.teacherScopePickerBody,
                  style: LearnTzTypography.bodyRegular.copyWith(
                    color: LearnTzColors.textSecondary,
                  ),
                ),
                const SizedBox(height: LearnTzSpacing.md),
                for (final scope in widget.scopes) ...[
                  _ScopeOption(
                    scope: scope,
                    selected: _selectedId == scope.specialisation.id,
                    onTap: () =>
                        setState(() => _selectedId = scope.specialisation.id),
                  ),
                  const SizedBox(height: LearnTzSpacing.sm),
                ],
                const SizedBox(height: LearnTzSpacing.xs),
                Row(
                  children: [
                    Expanded(
                      child: AppButton(
                        label: l10n.teacherCancelAction,
                        variant: AppButtonVariant.outlined,
                        isFullWidth: true,
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ),
                    const SizedBox(width: LearnTzSpacing.md),
                    Expanded(
                      child: AppButton(
                        key: const Key('teacher-scope-confirm'),
                        label: l10n.teacherCreateLessonAction,
                        icon: Icons.arrow_forward,
                        isFullWidth: true,
                        onPressed: _selectedId == null ? null : _confirm,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ScopeOption extends StatelessWidget {
  const _ScopeOption({
    required this.scope,
    required this.selected,
    required this.onTap,
  });

  final TeacherAuthoringScope scope;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final spec = scope.specialisation;
    String display(String? name, String fallbackId) {
      final trimmed = name?.trim() ?? '';
      return trimmed.isNotEmpty ? trimmed : fallbackId;
    }

    final rows = <(String, String)>[
      (
        l10n.teacherScopeCurriculumLabel,
        display(scope.curriculumName, spec.curriculumId),
      ),
      (
        l10n.teacherScopeLevelLabel,
        spec.gradeId == null
            ? '${display(scope.educationLevelName, spec.educationLevelId)} (${l10n.teacherSpecialisationLevelWide})'
            : display(scope.educationLevelName, spec.educationLevelId),
      ),
      if (spec.gradeId != null)
        (l10n.teacherScopeGradeLabel, display(scope.gradeName, spec.gradeId!)),
      (
        l10n.teacherScopeSubjectLabel,
        display(scope.subjectName, spec.subjectId),
      ),
      (l10n.teacherCountryLabel, display(scope.countryName, spec.countryCode)),
    ];
    final semanticsLabel =
        '${rows.map((r) => '${r.$1}: ${r.$2}').join('. ')}'
        '${selected ? '. ${l10n.teacherScopeSelectedLabel}' : ''}';

    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: semanticsLabel,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: LearnTzRadii.borderLg,
          child: Container(
            constraints: const BoxConstraints(
              minHeight: LearnTzSpacing.mobileMinTouchTarget,
            ),
            padding: LearnTzSpacing.cardPaddingDense,
            decoration: BoxDecoration(
              color: selected ? LearnTzColors.primary50 : Colors.white,
              borderRadius: LearnTzRadii.borderLg,
              border: Border.all(
                color: selected ? LearnTzColors.primary : LearnTzColors.border,
                width: selected ? 2 : 1,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  color: selected
                      ? LearnTzColors.primary
                      : LearnTzColors.textSecondary,
                  size: 22,
                ),
                const SizedBox(width: LearnTzSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final (label, value) in rows)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Text(
                            '$label: $value',
                            style: LearnTzTypography.bodyRegular.copyWith(
                              fontWeight: selected
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              color: LearnTzColors.textPrimary,
                            ),
                          ),
                        ),
                      if (selected) ...[
                        const SizedBox(height: LearnTzSpacing.xxs),
                        AppBadge(
                          label: l10n.teacherScopeSelectedLabel,
                          variant: AppBadgeVariant.info,
                          size: AppBadgeSize.sm,
                          icon: Icons.check,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows the picker and resolves to the explicitly confirmed scope, or
/// null when cancelled/dismissed. Barrier dismissal counts as cancel.
Future<TeacherAuthoringScope?> showTeacherScopePicker(
  BuildContext context,
  List<TeacherAuthoringScope> scopes,
) {
  return showModalBottomSheet<TeacherAuthoringScope>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => TeacherScopePicker(scopes: scopes),
  );
}
