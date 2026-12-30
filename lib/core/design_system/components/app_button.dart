import 'package:material_ui/material_ui.dart';

import '../tokens/design_tokens.dart';

enum AppButtonVariant { primary, secondary, outlined, ghost, destructive }

enum AppButtonSize { sm, md, lg }

/// LearnTZ Design System 2.0 — Canonical Button Component
class AppButton extends StatelessWidget {
  const AppButton({
    required this.label,
    required this.onPressed,
    super.key,
    this.variant = AppButtonVariant.primary,
    this.size = AppButtonSize.lg,
    this.icon,
    this.trailingIcon,
    this.isLoading = false,
    this.isFullWidth = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final AppButtonSize size;
  final IconData? icon;
  final IconData? trailingIcon;
  final bool isLoading;
  final bool isFullWidth;

  @override
  Widget build(BuildContext context) {
    final (height, horizontalPadding, fontSize) = switch (size) {
      AppButtonSize.sm => (LearnTzSpacing.buttonHeightSm, 12.0, 13.0),
      AppButtonSize.md => (LearnTzSpacing.buttonHeightMd, 16.0, 14.0),
      AppButtonSize.lg => (LearnTzSpacing.buttonHeightLg, 24.0, 15.0),
    };

    final isEnabled = onPressed != null && !isLoading;

    // WCAG 2.5.8 target size (AA): sm/md visual heights (36/44dp) are
    // below the 48dp minimum, so expand the HIT area to 48dp while
    // keeping the visual box at the token height. Previously the
    // wrapper only enforced minHeight on the layout (tap area stayed
    // 36/44dp tall) — 3C.5 fix. Buttons at lg (52dp) are unaffected.
    final needsExpandedHitArea =
        height < LearnTzSpacing.mobileMinTouchTarget;
    final hitHeight = needsExpandedHitArea
        ? LearnTzSpacing.mobileMinTouchTarget
        : height;

    final (bgColor, fgColor, borderColor) = switch (variant) {
      AppButtonVariant.primary => (
        isEnabled ? LearnTzColors.primary : LearnTzColors.neutral200,
        isEnabled ? Colors.white : LearnTzColors.neutral400,
        Colors.transparent,
      ),
      AppButtonVariant.secondary => (
        isEnabled ? LearnTzColors.secondary : LearnTzColors.neutral200,
        isEnabled ? Colors.white : LearnTzColors.neutral400,
        Colors.transparent,
      ),
      AppButtonVariant.outlined => (
        Colors.white,
        isEnabled ? LearnTzColors.textPrimary : LearnTzColors.neutral400,
        isEnabled ? LearnTzColors.border : LearnTzColors.neutral200,
      ),
      AppButtonVariant.ghost => (
        Colors.transparent,
        isEnabled ? LearnTzColors.textPrimary : LearnTzColors.neutral400,
        Colors.transparent,
      ),
      AppButtonVariant.destructive => (
        isEnabled ? LearnTzColors.error : LearnTzColors.neutral200,
        isEnabled ? Colors.white : LearnTzColors.neutral400,
        Colors.transparent,
      ),
    };

    Widget content;
    if (isLoading) {
      content = SizedBox(
        width: height * 0.4,
        height: height * 0.4,
        child: CircularProgressIndicator(
          strokeWidth: 2.2,
          valueColor: AlwaysStoppedAnimation<Color>(fgColor),
        ),
      );
    } else {
      // FittedBox (scaleDown only): a long label in a width-bounded parent
      // (e.g. AppEmptyState on a narrow screen) shrinks slightly instead of
      // overflowing the Row. In unbounded parents (Wrap/Row) it sizes to
      // the intrinsic label width unchanged — unlike Flexible, which would
      // throw on unbounded main-axis constraints.
      content = FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: isFullWidth ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: fontSize + 4, color: fgColor),
              SizedBox(width: size == AppButtonSize.sm ? 6 : 8),
            ],
            Text(
              label,
              maxLines: 1,
              softWrap: false,
              style: LearnTzTypography.button.copyWith(
                color: fgColor,
                fontSize: fontSize,
              ),
            ),
            if (trailingIcon != null) ...[
              SizedBox(width: size == AppButtonSize.sm ? 6 : 8),
              Icon(trailingIcon, size: fontSize + 4, color: fgColor),
            ],
          ],
        ),
      );
    }

    // Visual box: paints bg/border at the token height. The outer
    // AnimatedContainer is transparent and (for sm/md) 48dp tall so the
    // InkWell hit area meets WCAG 2.5.8 while the visual box stays 36/44dp.
    final visualBox = Container(
      height: height,
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: LearnTzRadii.borderMd,
        border: Border.all(color: borderColor, width: 1.2),
      ),
      child: Center(child: content),
    );

    final buttonWidget = AnimatedContainer(
      duration: LearnTzMotion.durationFast,
      height: hitHeight,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: isEnabled ? onPressed : null,
          borderRadius: LearnTzRadii.borderMd,
          child: Center(child: visualBox),
        ),
      ),
    );

    return isFullWidth
        ? SizedBox(width: double.infinity, child: buttonWidget)
        : buttonWidget;
  }
}
