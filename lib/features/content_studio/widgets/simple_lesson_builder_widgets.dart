import 'package:material_ui/material_ui.dart';

import '../../../core/design_system/tokens/design_tokens.dart';
import '../lesson_authoring_models.dart';

/// Clean 3-step progress header for the Simple Lesson Builder.
/// Uses LearnTZ DS 3.0 Calm & Modern Light Blue styling (`#0F4C81`).
class SimpleLessonStepHeader extends StatelessWidget {
  const SimpleLessonStepHeader({
    super.key,
    required this.currentStep,
    required this.onStepSelected,
    this.canOpenStep2 = true,
    this.canOpenStep3 = true,
  });

  /// 0 = Select Curriculum, 1 = Create Lesson, 2 = Preview & Submit
  final int currentStep;
  final ValueChanged<int> onStepSelected;
  final bool canOpenStep2;
  final bool canOpenStep3;

  static const _steps = [
    (label: '1. Select Curriculum', shortLabel: 'Curriculum', icon: Icons.account_tree_outlined),
    (label: '2. Create Lesson', shortLabel: 'Create Lesson', icon: Icons.edit_note_outlined),
    (label: '3. Preview & Submit', shortLabel: 'Preview & Submit', icon: Icons.visibility_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    final isCompact = MediaQuery.sizeOf(context).width < 600;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: LearnTzColors.surface,
        borderRadius: BorderRadius.circular(LearnTzRadii.md),
        border: Border.all(color: LearnTzColors.border),
      ),
      child: Row(
        children: [
          for (var i = 0; i < _steps.length; i++) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: i <= currentStep
                      ? LearnTzColors.deepBlue
                      : LearnTzColors.neutral400,
                ),
              ),
            Expanded(
              child: _StepButton(
                key: Key('simple-builder-step-$i'),
                label: isCompact ? _steps[i].shortLabel : _steps[i].label,
                icon: _steps[i].icon,
                isActive: currentStep == i,
                isCompleted: i < currentStep,
                enabled: i == 0 || (i == 1 ? canOpenStep2 : canOpenStep3),
                onTap: () => onStepSelected(i),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    super.key,
    required this.label,
    required this.icon,
    required this.isActive,
    required this.isCompleted,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool isActive;
  final bool isCompleted;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = isActive
        ? LearnTzColors.surface
        : isCompleted
            ? LearnTzColors.deepBlue
            : enabled
                ? LearnTzColors.textSecondary
                : LearnTzColors.neutral400;
    final bg = isActive
        ? LearnTzColors.deepBlue
        : isCompleted
            ? LearnTzColors.deepBlue.withValues(alpha: 0.08)
            : Colors.transparent;

    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(LearnTzRadii.sm),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(LearnTzRadii.sm),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isCompleted ? Icons.check_circle_rounded : icon,
              size: 16,
              color: fg,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: LearnTzTypography.caption.copyWith(
                  fontWeight: isActive || isCompleted
                      ? FontWeight.w700
                      : FontWeight.w600,
                  color: fg,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Large, friendly 4-type content picker for teachers:
/// Video, Presentation (PPT/PPTX/PDF), Images, and Text.
class SimpleBlockAddBar extends StatelessWidget {
  const SimpleBlockAddBar({
    super.key,
    required this.onAddBlock,
    this.isBusy = false,
  });

  final ValueChanged<LessonContentBlockType> onAddBlock;
  final bool isBusy;

  @override
  Widget build(BuildContext context) {
    final options = [
      (
        type: LessonContentBlockType.video,
        title: 'Video',
        subtitle: 'Upload MP4/WebM or link',
        icon: Icons.videocam_outlined,
        key: const Key('simple-add-video-block'),
      ),
      (
        type: LessonContentBlockType.presentation,
        title: 'Presentation',
        subtitle: 'PPT, PPTX or PDF slides',
        icon: Icons.slideshow_outlined,
        key: const Key('simple-add-presentation-block'),
      ),
      (
        type: LessonContentBlockType.image,
        title: 'Images',
        subtitle: 'Add photos & captions',
        icon: Icons.photo_library_outlined,
        key: const Key('simple-add-image-block'),
      ),
      (
        type: LessonContentBlockType.textExplanation,
        title: 'Text',
        subtitle: 'Write formatted notes',
        icon: Icons.article_outlined,
        key: const Key('simple-add-text-block'),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = constraints.maxWidth >= 700
            ? 4
            : constraints.maxWidth >= 380
                ? 2
                : 1;
        final spacing = 10.0;
        final itemWidth =
            (constraints.maxWidth - spacing * (crossAxisCount - 1)) /
                crossAxisCount;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final opt in options)
              SizedBox(
                width: itemWidth,
                child: Material(
                  color: LearnTzColors.surface,
                  borderRadius: BorderRadius.circular(LearnTzRadii.md),
                  child: InkWell(
                    key: opt.key,
                    onTap: isBusy ? null : () => onAddBlock(opt.type),
                    borderRadius: BorderRadius.circular(LearnTzRadii.md),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(LearnTzRadii.md),
                        border: Border.all(color: LearnTzColors.border),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: LearnTzColors.deepBlue.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              opt.icon,
                              size: 20,
                              color: LearnTzColors.deepBlue,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  opt.title,
                                  style: LearnTzTypography.bodySmall.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: LearnTzColors.textPrimary,
                                  ),
                                ),
                                Text(
                                  opt.subtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: LearnTzTypography.caption.copyWith(
                                    color: LearnTzColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Clean white DS 3.0 card representing one content block in the lesson.
class SimpleLessonContentBlockCard extends StatelessWidget {
  const SimpleLessonContentBlockCard({
    super.key,
    required this.block,
    required this.index,
    required this.totalCount,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onEdit,
    required this.onDelete,
  });

  final LessonContentBlock block;
  final int index;
  final int totalCount;
  final VoidCallback onMoveUp;
  final VoidCallback onMoveDown;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  IconData get _icon => switch (block.type) {
        LessonContentBlockType.video => Icons.videocam_outlined,
        LessonContentBlockType.presentation => Icons.slideshow_outlined,
        LessonContentBlockType.image ||
        LessonContentBlockType.diagram =>
          Icons.image_outlined,
        LessonContentBlockType.audio => Icons.audiotrack_outlined,
        _ => Icons.article_outlined,
      };

  @override
  Widget build(BuildContext context) {
    final hasMedia = block.mediaUrl != null && block.mediaUrl!.trim().isNotEmpty;
    final bodyPreview = block.content.trim().isNotEmpty
        ? block.content.trim()
        : (block.caption?.trim() ?? '');

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: LearnTzColors.surface,
        borderRadius: BorderRadius.circular(LearnTzRadii.md),
        border: Border.all(color: LearnTzColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: LearnTzColors.deepBlue.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(_icon, size: 18, color: LearnTzColors.deepBlue),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      block.title.trim().isNotEmpty
                          ? block.title.trim()
                          : block.type.label,
                      style: LearnTzTypography.bodyRegular.copyWith(
                        fontWeight: FontWeight.w700,
                        color: LearnTzColors.textPrimary,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: LearnTzColors.neutral100,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        block.type.label,
                        style: LearnTzTypography.caption.copyWith(
                          color: LearnTzColors.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                if (bodyPreview.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    bodyPreview,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: LearnTzTypography.bodySmall.copyWith(
                      color: LearnTzColors.textSecondary,
                    ),
                  ),
                ],
                if (hasMedia) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(
                        Icons.attach_file_rounded,
                        size: 14,
                        color: LearnTzColors.deepBlue,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          block.mediaUrl!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: LearnTzTypography.caption.copyWith(
                            color: LearnTzColors.deepBlue,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Move up',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                onPressed: index > 0 ? onMoveUp : null,
              ),
              IconButton(
                tooltip: 'Move down',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.arrow_downward_rounded, size: 18),
                onPressed: index < totalCount - 1 ? onMoveDown : null,
              ),
              IconButton(
                tooltip: 'Edit',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.edit_outlined, size: 18),
                onPressed: onEdit,
              ),
              IconButton(
                tooltip: 'Remove',
                visualDensity: VisualDensity.compact,
                icon: const Icon(
                  Icons.delete_outline,
                  size: 18,
                  color: LearnTzColors.errorText,
                ),
                onPressed: onDelete,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Plain-language readiness checklist shown in Step 3 (Preview & Submit).
class SimpleLessonValidationSummary extends StatelessWidget {
  const SimpleLessonValidationSummary({
    super.key,
    required this.hasCurriculum,
    required this.hasTitle,
    required this.hasContent,
    required this.workflowStatus,
    required this.isPublished,
  });

  final bool hasCurriculum;
  final bool hasTitle;
  final bool hasContent;
  final String workflowStatus;
  final bool isPublished;

  String get _statusLabel => isPublished
      ? 'Published'
      : switch (workflowStatus) {
          'in_review' || 'pending_review' => 'Pending Review',
          'changes_requested' => 'Changes Requested',
          'approved' => 'Approved',
          _ => 'Draft',
        };

  @override
  Widget build(BuildContext context) {
    final checks = [
      (label: 'Curriculum & competence selected', passed: hasCurriculum),
      (label: 'Lesson title provided', passed: hasTitle),
      (label: 'At least one content block added', passed: hasContent),
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: LearnTzColors.surface,
        borderRadius: BorderRadius.circular(LearnTzRadii.md),
        border: Border.all(color: LearnTzColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.fact_check_outlined,
                size: 18,
                color: LearnTzColors.deepBlue,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Lesson Readiness',
                  style: LearnTzTypography.bodyRegular.copyWith(
                    fontWeight: FontWeight.w700,
                    color: LearnTzColors.textPrimary,
                  ),
                ),
              ),
              Container(
                key: const Key('simple-builder-status-badge'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: LearnTzColors.deepBlue.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: LearnTzColors.deepBlue.withValues(alpha: 0.25),
                  ),
                ),
                child: Text(
                  _statusLabel,
                  style: LearnTzTypography.caption.copyWith(
                    color: LearnTzColors.deepBlue,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final item in checks)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Icon(
                    item.passed
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 16,
                    color: item.passed
                        ? LearnTzColors.successText
                        : LearnTzColors.neutral400,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      item.label,
                      style: LearnTzTypography.bodySmall.copyWith(
                        color: item.passed
                            ? LearnTzColors.textPrimary
                            : LearnTzColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Simple formatting toolbar for Text lesson blocks.
class SimpleTextFormattingToolbar extends StatelessWidget {
  const SimpleTextFormattingToolbar({
    super.key,
    required this.onInsert,
  });

  final ValueChanged<String> onInsert;

  @override
  Widget build(BuildContext context) {
    final actions = [
      (label: 'H1', tooltip: 'Heading', snippet: '\n# Heading\n'),
      (label: 'H2', tooltip: 'Subheading', snippet: '\n## Subheading\n'),
      (label: 'B', tooltip: 'Bold', snippet: '**bold text**'),
      (label: 'I', tooltip: 'Italic', snippet: '*italic text*'),
      (label: '• List', tooltip: 'Bullet list', snippet: '\n- Point 1\n- Point 2\n'),
      (label: '1. List', tooltip: 'Numbered list', snippet: '\n1. First\n2. Second\n'),
    ];
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        for (final a in actions)
          ActionChip(
            tooltip: a.tooltip,
            visualDensity: VisualDensity.compact,
            label: Text(
              a.label,
              style: LearnTzTypography.caption.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            onPressed: () => onInsert(a.snippet),
          ),
      ],
    );
  }
}
