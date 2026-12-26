import 'package:material_ui/material_ui.dart';

import 'learntz_image.dart';
import 'learntz_media_item.dart';

/// Full-screen image (and mixed-media) viewer with pinch-to-zoom,
/// double-tap zoom, panning, gallery swipe, and close navigation.
class LearnTZImageViewer extends StatefulWidget {
  final List<LearnTZMediaItem> items;
  final int initialIndex;
  final bool enableZoom;
  final Color backgroundColor;

  const LearnTZImageViewer({
    super.key,
    required this.items,
    this.initialIndex = 0,
    this.enableZoom = true,
    this.backgroundColor = Colors.black,
  });

  static Future<void> open(
    BuildContext context, {
    required List<LearnTZMediaItem> items,
    int initialIndex = 0,
    bool enableZoom = true,
  }) {
    if (items.isEmpty) return Future.value();
    return Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => LearnTZImageViewer(
          items: items,
          initialIndex: initialIndex.clamp(0, items.length - 1),
          enableZoom: enableZoom,
        ),
      ),
    );
  }

  @override
  State<LearnTZImageViewer> createState() => _LearnTZImageViewerState();
}

class _LearnTZImageViewerState extends State<LearnTZImageViewer> {
  late final PageController _pageController;
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(
      0,
      widget.items.isEmpty ? 0 : widget.items.length - 1,
    );
    _pageController = PageController(initialPage: _currentIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: widget.backgroundColor,
      body: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            PageView.builder(
              controller: _pageController,
              itemCount: widget.items.length,
              onPageChanged: (idx) => setState(() => _currentIndex = idx),
              itemBuilder: (context, index) {
                final item = widget.items[index];
                return _ZoomableMediaPage(
                  item: item,
                  enableZoom: widget.enableZoom,
                );
              },
            ),
            Positioned(
              top: 8,
              left: 8,
              right: 8,
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Close',
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.black54,
                    ),
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const Spacer(),
                  if (widget.items.length > 1)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        '${_currentIndex + 1}/${widget.items.length}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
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

class _ZoomableMediaPage extends StatefulWidget {
  final LearnTZMediaItem item;
  final bool enableZoom;

  const _ZoomableMediaPage({required this.item, required this.enableZoom});

  @override
  State<_ZoomableMediaPage> createState() => _ZoomableMediaPageState();
}

class _ZoomableMediaPageState extends State<_ZoomableMediaPage> {
  final TransformationController _transform = TransformationController();
  bool _zoomed = false;

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  void _toggleDoubleTapZoom() {
    if (!widget.enableZoom) return;
    setState(() {
      _zoomed = !_zoomed;
      _transform.value = _zoomed
          ? (Matrix4.identity()..scaleByDouble(2.2, 2.2, 1.0, 1.0))
          : Matrix4.identity();
    });
  }

  @override
  Widget build(BuildContext context) {
    final image = LearnTZImage(
      imageUrl: widget.item.effectiveImageUrl,
      memoryBytes: widget.item.bytes,
      filePath: widget.item.filePath,
      sourceType: widget.item.sourceType,
      signedUrlLoader: widget.item.signedUrlResolver,
      fit: BoxFit.contain,
      enableFullScreen: false,
      enableZoom: false,
      semanticLabel: widget.item.semanticLabel,
      backgroundColor: Colors.transparent,
    );

    if (!widget.enableZoom) {
      return Center(child: image);
    }

    return GestureDetector(
      onDoubleTap: _toggleDoubleTapZoom,
      child: InteractiveViewer(
        transformationController: _transform,
        minScale: 0.8,
        maxScale: 4.0,
        panEnabled: true,
        scaleEnabled: true,
        child: SizedBox.expand(child: Center(child: image)),
      ),
    );
  }
}
