import 'package:material_ui/material_ui.dart';

class LearnTZImagePlaceholder extends StatelessWidget {
  final double? width;
  final double? height;
  final double? aspectRatio;
  final BorderRadius? borderRadius;
  final Color? backgroundColor;

  const LearnTZImagePlaceholder({
    super.key,
    this.width,
    this.height,
    this.aspectRatio,
    this.borderRadius,
    this.backgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    final color =
        backgroundColor ??
        Theme.of(context).colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.45,
        );
    Widget box = Container(
      width: width,
      height: height ?? (aspectRatio == null ? 180 : null),
      decoration: BoxDecoration(
        color: color,
        borderRadius: borderRadius,
      ),
      child: const Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
    );
    if (aspectRatio != null && aspectRatio! > 0) {
      box = AspectRatio(aspectRatio: aspectRatio!, child: box);
    }
    return box;
  }
}

class LearnTZImageError extends StatelessWidget {
  final double? width;
  final double? height;
  final double? aspectRatio;
  final BorderRadius? borderRadius;
  final Color? backgroundColor;
  final VoidCallback? onRetry;
  final String? semanticLabel;

  const LearnTZImageError({
    super.key,
    this.width,
    this.height,
    this.aspectRatio,
    this.borderRadius,
    this.backgroundColor,
    this.onRetry,
    this.semanticLabel,
  });

  @override
  Widget build(BuildContext context) {
    final color =
        backgroundColor ??
        Theme.of(context).colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.55,
        );
    Widget box = Semantics(
      label: semanticLabel ?? 'Image failed to load',
      child: Container(
        width: width,
        height: height ?? (aspectRatio == null ? 180 : null),
        decoration: BoxDecoration(
          color: color,
          borderRadius: borderRadius,
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.broken_image_outlined,
                size: 32,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              if (onRetry != null) ...[
                const SizedBox(height: 6),
                TextButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('Retry'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    if (aspectRatio != null && aspectRatio! > 0) {
      box = AspectRatio(aspectRatio: aspectRatio!, child: box);
    }
    return box;
  }
}
