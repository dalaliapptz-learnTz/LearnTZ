import 'package:material_ui/material_ui.dart';

import '../../../core/design_system/tokens/design_tokens.dart';

/// Shared modal sheet chrome for social surfaces (comments, reactions,
/// share). Provides drag handle, header (title + subtitle + close),
/// DS surface, rounded top corners, and safe-area insets while keeping
/// [showModalBottomSheet] behaviour on mobile/tablet and centering in a
/// fixed-width dialog on desktop.
class SocialSheet extends StatelessWidget {
  const SocialSheet({
    super.key,
    required this.child,
    this.title,
    this.subtitle,
    this.leading,
    this.maxHeightFactor = 0.85,
    this.maxWidth = 520,
    this.padding,
  });

  final Widget child;
  final String? title;
  final String? subtitle;
  final Widget? leading;
  final double maxHeightFactor;
  final double maxWidth;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final isDesktop = LearnTzBreakpoints.isDesktop(context) ||
        LearnTzBreakpoints.isWideDesktop(context);
    final screenWidth = MediaQuery.widthOf(context);
    final screenHeight = MediaQuery.heightOf(context);
    final sheetWidth = isDesktop ? maxWidth.clamp(0.0, screenWidth) : screenWidth;
    final sheetHeight = (screenHeight * maxHeightFactor).clamp(0.0, screenHeight);

    return Material(
      color: LearnTzColors.surface,
      borderRadius: LearnTzRadii.topXxl,
      child: SafeArea(
        top: false,
        child: Container(
          width: sheetWidth,
          constraints: BoxConstraints(maxHeight: sheetHeight),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const _DragHandle(),
              if (title != null)
                _SheetHeader(
                  title: title!,
                  subtitle: subtitle,
                  leading: leading,
                ),
              Flexible(
                child: Padding(
                  padding: padding ??
                      const EdgeInsets.fromLTRB(
                        LearnTzSpacing.md,
                        0,
                        LearnTzSpacing.md,
                        LearnTzSpacing.md,
                      ),
                  child: child,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DragHandle extends StatelessWidget {
  const _DragHandle();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: LearnTzSpacing.xs),
        width: 40,
        height: 4,
        decoration: BoxDecoration(
          color: LearnTzColors.neutral300,
          borderRadius: BorderRadius.circular(LearnTzRadii.xs),
        ),
      ),
    );
  }
}

class _SheetHeader extends StatelessWidget {
  const _SheetHeader({
    required this.title,
    this.subtitle,
    this.leading,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        LearnTzSpacing.md,
        0,
        LearnTzSpacing.xs,
        LearnTzSpacing.xs,
      ),
      child: Row(
        children: [
          if (leading != null) ...[
            leading!,
            const SizedBox(width: LearnTzSpacing.xs),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: LearnTzTypography.h4.copyWith(
                    color: LearnTzColors.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: LearnTzTypography.bodySmall.copyWith(
                      color: LearnTzColors.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.of(context).maybePop(),
            tooltip: 'Close',
            color: LearnTzColors.textSecondary,
          ),
        ],
      ),
    );
  }
}

/// Shows a [SocialSheet] as a modal bottom sheet (mobile/tablet) or a
/// centered dialog (desktop/wide) while keeping the same DS-aligned
/// chrome. [builder] builds the inner content; [title]/[subtitle] are
/// rendered by the sheet header.
Future<T?> showSocialSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  String? title,
  String? subtitle,
  Widget? leading,
  double maxHeightFactor = 0.85,
  double maxWidth = 520,
  EdgeInsetsGeometry? padding,
}) {
  final isDesktop = LearnTzBreakpoints.isDesktop(context) ||
      LearnTzBreakpoints.isWideDesktop(context);

  Widget sheet(BuildContext ctx) => SocialSheet(
        title: title,
        subtitle: subtitle,
        leading: leading,
        maxHeightFactor: maxHeightFactor,
        maxWidth: maxWidth,
        padding: padding,
        child: builder(ctx),
      );

  if (isDesktop) {
    return showDialog<T>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding:
            const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: sheet(ctx),
      ),
    );
  }

  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: Colors.transparent,
    builder: sheet,
  );
}