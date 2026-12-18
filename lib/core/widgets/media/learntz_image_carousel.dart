import 'package:material_ui/material_ui.dart';

import 'learntz_image.dart';
import 'learntz_image_viewer.dart';
import 'learntz_media_item.dart';

/// Responsive, swipeable multi-image & mixed-media carousel.
///
/// Preserves every item's natural proportions with [BoxFit.contain] by default.
class LearnTZImageCarousel extends StatefulWidget {
  final List<LearnTZMediaItem> items;
  final double? height;
  final double? aspectRatio;
  final BoxFit fit;
  final BorderRadius? borderRadius;
  final Color? backgroundColor;
  final bool enableFullScreen;
  final bool enableZoom;
  final bool showIndicators;
  final bool showNavigationArrows;
  final bool enableSwipe;
  final bool loop;
  final int initialIndex;
  final ValueChanged<int>? onPageChanged;
  final EdgeInsetsGeometry? padding;
  final Widget Function(BuildContext context, LearnTZMediaItem item, int index)?
  videoItemBuilder;

  const LearnTZImageCarousel({
    super.key,
    required this.items,
    this.height,
    this.aspectRatio,
    this.fit = BoxFit.contain,
    this.borderRadius,
    this.backgroundColor,
    this.enableFullScreen = true,
    this.enableZoom = true,
    this.showIndicators = true,
    this.showNavigationArrows = true,
    this.enableSwipe = true,
    this.loop = false,
    this.initialIndex = 0,
    this.onPageChanged,
    this.padding,
    this.videoItemBuilder,
  });

  @override
  State<LearnTZImageCarousel> createState() => _LearnTZImageCarouselState();
}

class _LearnTZImageCarouselState extends State<LearnTZImageCarousel> {
  late final PageController _pageController;
  late int _currentIndex;
  final Map<int, double> _resolvedRatios = {};

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.items.isEmpty
        ? 0
        : widget.initialIndex.clamp(0, widget.items.length - 1);
    _pageController = PageController(initialPage: _currentIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _goTo(int index) {
    if (widget.items.isEmpty) return;
    int target = index;
    if (widget.loop) {
      target = (index + widget.items.length) % widget.items.length;
    } else {
      target = index.clamp(0, widget.items.length - 1);
    }
    _pageController.animateToPage(
      target,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOut,
    );
  }

  Widget _buildItem(BuildContext context, LearnTZMediaItem item, int index) {
    if (item.isVideo && widget.videoItemBuilder != null) {
      return widget.videoItemBuilder!(context, item, index);
    }
    return LearnTZImage(
      imageUrl: item.effectiveImageUrl,
      memoryBytes: item.bytes,
      filePath: item.filePath,
      sourceType: item.sourceType,
      signedUrlLoader: item.signedUrlResolver,
      aspectRatio: item.aspectRatio ?? widget.aspectRatio,
      fit: widget.fit,
      borderRadius: widget.borderRadius,
      backgroundColor: widget.backgroundColor,
      enableFullScreen: false,
      enableZoom: widget.enableZoom,
      semanticLabel: item.semanticLabel,
      onAspectRatioResolved: (ratio) {
        if (mounted && _resolvedRatios[index] != ratio) {
          setState(() => _resolvedRatios[index] = ratio);
        }
      },
      onTap: widget.enableFullScreen
          ? () => LearnTZImageViewer.open(
              context,
              items: widget.items,
              initialIndex: index,
              enableZoom: widget.enableZoom,
            )
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();

    Widget content;
    if (widget.items.length == 1) {
      content = _buildItem(context, widget.items.first, 0);
      if (widget.height != null) {
        content = SizedBox(height: widget.height, child: content);
      }
    } else {
      content = LayoutBuilder(
        builder: (context, constraints) {
          final activeItem = widget.items[_currentIndex];
          final activeRatio =
              activeItem.aspectRatio ??
              widget.aspectRatio ??
              _resolvedRatios[_currentIndex] ??
              1.0;
          final carouselHeight =
              widget.height ??
              (constraints.maxWidth / activeRatio).clamp(180.0, 560.0);
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                height: carouselHeight,
                child: Stack(
              fit: StackFit.expand,
              children: [
                PageView.builder(
                  controller: _pageController,
                  physics: widget.enableSwipe
                      ? const PageScrollPhysics()
                      : const NeverScrollableScrollPhysics(),
                  itemCount: widget.items.length,
                  onPageChanged: (idx) {
                    setState(() => _currentIndex = idx);
                    widget.onPageChanged?.call(idx);
                  },
                  itemBuilder: (ctx, idx) =>
                      _buildItem(ctx, widget.items[idx], idx),
                ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      '${_currentIndex + 1}/${widget.items.length}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                if (widget.showNavigationArrows &&
                    (widget.loop || _currentIndex > 0))
                  Positioned(
                    left: 6,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: IconButton.filledTonal(
                        tooltip: 'Previous image',
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.black45,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () => _goTo(_currentIndex - 1),
                        icon: const Icon(Icons.chevron_left),
                      ),
                    ),
                  ),
                if (widget.showNavigationArrows &&
                    (widget.loop || _currentIndex < widget.items.length - 1))
                  Positioned(
                    right: 6,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: IconButton.filledTonal(
                        tooltip: 'Next image',
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.black45,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () => _goTo(_currentIndex + 1),
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (widget.showIndicators) ...[
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < widget.items.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: _currentIndex == i ? 16 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: _currentIndex == i
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(
                              context,
                            ).colorScheme.outlineVariant,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
              ],
            ),
          ],
        ],
      );
        },
      );
    }

    if (widget.padding != null) {
      content = Padding(padding: widget.padding!, child: content);
    }
    return content;
  }
}
