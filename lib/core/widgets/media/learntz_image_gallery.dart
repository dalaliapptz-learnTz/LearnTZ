import 'package:material_ui/material_ui.dart';

import 'learntz_image.dart';
import 'learntz_image_carousel.dart';
import 'learntz_image_viewer.dart';
import 'learntz_media_item.dart';

/// Responsive multi-image gallery delegating to [LearnTZImage] and
/// [LearnTZImageCarousel] with [BoxFit.contain] by default.
class LearnTZImageGallery extends StatelessWidget {
  final List<LearnTZMediaItem> items;
  final bool useCarousel;
  final double? itemHeight;
  final BorderRadius? borderRadius;
  final Color? backgroundColor;
  final bool enableFullScreen;
  final bool enableZoom;

  const LearnTZImageGallery({
    super.key,
    required this.items,
    this.useCarousel = true,
    this.itemHeight,
    this.borderRadius,
    this.backgroundColor,
    this.enableFullScreen = true,
    this.enableZoom = true,
  });

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    if (items.length == 1 || useCarousel) {
      return LearnTZImageCarousel(
        items: items,
        height: itemHeight,
        borderRadius: borderRadius ?? BorderRadius.circular(12),
        backgroundColor: backgroundColor,
        enableFullScreen: enableFullScreen,
        enableZoom: enableZoom,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 700 ? 3 : 2;
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: items.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
            childAspectRatio: 1.1,
          ),
          itemBuilder: (ctx, index) {
            final item = items[index];
            return LearnTZImage(
              imageUrl: item.effectiveImageUrl,
              memoryBytes: item.bytes,
              filePath: item.filePath,
              sourceType: item.sourceType,
              signedUrlLoader: item.signedUrlResolver,
              fit: BoxFit.contain,
              borderRadius: borderRadius ?? BorderRadius.circular(10),
              backgroundColor: backgroundColor,
              enableFullScreen: false,
              semanticLabel: item.semanticLabel,
              onTap: enableFullScreen
                  ? () => LearnTZImageViewer.open(
                      ctx,
                      items: items,
                      initialIndex: index,
                      enableZoom: enableZoom,
                    )
                  : null,
            );
          },
        );
      },
    );
  }
}

/// Circular avatar image delegating to [LearnTZImage] with fallback initials/icon.
class LearnTZAvatarImage extends StatelessWidget {
  final String? imageUrl;
  final double radius;
  final String? fallbackText;
  final IconData fallbackIcon;
  final Color? backgroundColor;
  final String? semanticLabel;

  const LearnTZAvatarImage({
    super.key,
    this.imageUrl,
    this.radius = 20,
    this.fallbackText,
    this.fallbackIcon = Icons.person,
    this.backgroundColor,
    this.semanticLabel,
  });

  @override
  Widget build(BuildContext context) {
    final trimmed = imageUrl?.trim() ?? '';
    final size = radius * 2;
    if (trimmed.isEmpty) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: backgroundColor,
        child: fallbackText != null && fallbackText!.trim().isNotEmpty
            ? Text(
                fallbackText!.trim().characters.first.toUpperCase(),
                style: const TextStyle(fontWeight: FontWeight.bold),
              )
            : Icon(fallbackIcon, size: radius),
      );
    }

    return ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: LearnTZImage(
          imageUrl: trimmed,
          width: size,
          height: size,
          fit: BoxFit.cover,
          enableFullScreen: false,
          semanticLabel: semanticLabel ?? fallbackText,
          errorWidget: CircleAvatar(
            radius: radius,
            backgroundColor: backgroundColor,
            child: Icon(fallbackIcon, size: radius),
          ),
        ),
      ),
    );
  }
}
