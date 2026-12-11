import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../social_models.dart';
import '../social_providers.dart';

/// Feed/saved-post media for one [SocialPost]:
/// - a single item renders full-width (images tap through to the full-screen
///   viewer; videos play inline),
/// - multiple items render as a swipeable carousel (peek + position dots)
///   with the same full-screen viewer for images and inline playback for
///   the (single) video.
///
/// Every URL is minted on demand via the visibility-gated
/// `sign-social-media` edge function; nothing here assumes a public URL.
class SocialMediaGallery extends ConsumerStatefulWidget {
  final List<SocialPostMedia> media;
  final String viewerLearnerId;
  final String? sessionToken;

  const SocialMediaGallery({
    super.key,
    required this.media,
    required this.viewerLearnerId,
    this.sessionToken,
  });

  @override
  ConsumerState<SocialMediaGallery> createState() => _SocialMediaGalleryState();
}

class _SocialMediaGalleryState extends ConsumerState<SocialMediaGallery> {
  final Map<String, Future<String?>> _signedFutures = {};
  final PageController _pageController = PageController(viewportFraction: 0.92);
  int _page = 0;

  Future<String?> _signedUrl(String path) {
    return _signedFutures.putIfAbsent(
      path,
      () => ref
          .read(socialRepositoryProvider)
          .getSignedMediaUrl(
            storagePath: path,
            viewerLearnerId: widget.viewerLearnerId,
            sessionToken: widget.sessionToken,
          ),
    );
  }

  void _retry(String path) {
    setState(() => _signedFutures.remove(path));
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.media;
    if (items.isEmpty) return const SizedBox.shrink();
    if (items.length == 1) {
      return _GalleryTile(
        key: ValueKey('media-${items.first.storagePath}'),
        media: items.single,
        viewerLearnerId: widget.viewerLearnerId,
        sessionToken: widget.sessionToken,
        signedUrl: _signedUrl(items.single.storagePath),
        thumbnailSignedUrl: items.single.thumbnailStoragePath == null
            ? null
            : _signedUrl(items.single.thumbnailStoragePath!),
        onRetry: () => _retry(items.single.storagePath),
        onOpenViewer: () => _openViewer(0),
      );
    }
    return Column(
      children: [
        SizedBox(
          height: 220,
          child: PageView.builder(
            controller: _pageController,
            itemCount: items.length,
            onPageChanged: (i) => setState(() => _page = i),
            itemBuilder: (context, index) {
              final item = items[index];
              return Padding(
                padding: EdgeInsets.only(
                  right: index == items.length - 1 ? 0 : 8,
                ),
                child: _GalleryTile(
                  key: ValueKey('media-${item.storagePath}'),
                  media: item,
                  viewerLearnerId: widget.viewerLearnerId,
                  sessionToken: widget.sessionToken,
                  signedUrl: _signedUrl(item.storagePath),
                  thumbnailSignedUrl: item.thumbnailStoragePath == null
                      ? null
                      : _signedUrl(item.thumbnailStoragePath!),
                  onRetry: () => _retry(item.storagePath),
                  onOpenViewer: () => _openViewer(index),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < items.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: i == _page ? 18 : 7,
                height: 7,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                decoration: BoxDecoration(
                  color: i == _page
                      ? Theme.of(context).colorScheme.primary
                      : Colors.grey.shade400,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
          ],
        ),
      ],
    );
  }

  void _openViewer(int initialIndex) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _SocialMediaViewer(
          media: widget.media,
          initialIndex: initialIndex,
          viewerLearnerId: widget.viewerLearnerId,
          sessionToken: widget.sessionToken,
          signedUrlFor: _signedUrl,
        ),
      ),
    );
  }
}

/// One media tile: resolves its signed URL with loading/error/retry states,
/// then renders the image (tap → viewer) or the inline video player.
class _GalleryTile extends ConsumerStatefulWidget {
  final SocialPostMedia media;
  final String viewerLearnerId;
  final String? sessionToken;
  final Future<String?> signedUrl;
  final Future<String?>? thumbnailSignedUrl;
  final VoidCallback onRetry;
  final VoidCallback onOpenViewer;

  const _GalleryTile({
    super.key,
    required this.media,
    required this.viewerLearnerId,
    this.sessionToken,
    required this.signedUrl,
    this.thumbnailSignedUrl,
    required this.onRetry,
    required this.onOpenViewer,
  });

  @override
  ConsumerState<_GalleryTile> createState() => _GalleryTileState();
}

class _GalleryTileState extends ConsumerState<_GalleryTile> {
  bool _playing = false;

  double get _aspectRatio {
    final ar = widget.media.aspectRatio;
    if (ar != null && ar > 0) return ar.clamp(0.5, 2.5);
    return widget.media.isVideo ? 16 / 9 : 4 / 3;
  }

  Widget _placeholderBox(Widget child) {
    return AspectRatio(
      aspectRatio: _aspectRatio,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.grey.shade200,
          borderRadius: BorderRadius.circular(12),
        ),
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: widget.signedUrl,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return _placeholderBox(
            const Center(child: CircularProgressIndicator()),
          );
        }
        final url = snapshot.data;
        if (snapshot.hasError || url == null) {
          return _placeholderBox(
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  widget.media.isVideo
                      ? Icons.videocam_off_outlined
                      : Icons.broken_image_outlined,
                  size: 36,
                  color: Colors.grey.shade600,
                ),
                const SizedBox(height: 8),
                Text(
                  widget.media.isVideo
                      ? 'Video unavailable'
                      : 'Image unavailable',
                  style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: widget.onRetry,
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('Retry'),
                ),
              ],
            ),
          );
        }
        if (widget.media.isImage) {
          return AspectRatio(
            aspectRatio: _aspectRatio,
            child: GestureDetector(
              onTap: widget.onOpenViewer,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(
                  url,
                  fit: BoxFit.cover,
                  width: double.infinity,
                  errorBuilder: (_, _, _) => Container(
                    color: Colors.grey.shade200,
                    child: const Center(
                      child: Icon(Icons.broken_image_outlined, size: 36),
                    ),
                  ),
                ),
              ),
            ),
          );
        }
        return _videoTile(url);
      },
    );
  }

  Widget _videoTile(String url) {
    if (!_playing) {
      return AspectRatio(
        aspectRatio: _aspectRatio,
        child: GestureDetector(
          onTap: () => setState(() => _playing = true),
          child: Stack(
            fit: StackFit.expand,
            children: [
              _VideoPoster(
                thumbnailSignedUrl: widget.thumbnailSignedUrl,
                videoUrl: url,
              ),
              Container(color: Colors.black.withValues(alpha: 0.25)),
              const Center(
                child: Icon(
                  Icons.play_circle_fill,
                  size: 64,
                  color: Colors.white,
                ),
              ),
              if (widget.media.durationSeconds != null)
                Positioned(
                  right: 10,
                  bottom: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.play_arrow,
                          size: 14,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          formatSocialMediaDuration(
                            widget.media.durationSeconds,
                          ),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }
    return _InlineVideoPlayer(
      key: ValueKey('video-${widget.media.storagePath}'),
      url: url,
      aspectRatio: _aspectRatio,
    );
  }
}

/// Poster layer for a video tile: the server-approved thumbnail when one
/// exists. Videos posted before thumbnail capture (or uploaded where poster
/// extraction failed, e.g. web) have no stored thumbnail, so fall back to
/// the video's own first frame: a muted, paused player seeked to ~100 ms.
class _VideoPoster extends StatefulWidget {
  final Future<String?>? thumbnailSignedUrl;
  final String? videoUrl;

  const _VideoPoster({this.thumbnailSignedUrl, this.videoUrl});

  @override
  State<_VideoPoster> createState() => _VideoPosterState();
}

class _VideoPosterState extends State<_VideoPoster> {
  VideoPlayerController? _controller;
  int _initToken = 0;

  @override
  void initState() {
    super.initState();
    if (widget.thumbnailSignedUrl == null) _initFirstFrame();
  }

  Future<void> _initFirstFrame() async {
    final url = widget.videoUrl;
    if (url == null) return;
    final token = ++_initToken;
    final controller = VideoPlayerController.networkUrl(Uri.parse(url));
    if (!mounted) {
      await controller.dispose();
      return;
    }
    setState(() => _controller = controller);
    try {
      await controller.initialize();
      if (!mounted || token != _initToken) return;
      await controller.setVolume(0);
      await controller.seekTo(const Duration(milliseconds: 100));
      if (mounted && token == _initToken) setState(() {});
    } catch (_) {
      // No usable first frame (codec/init failure): keep placeholder.
    }
  }

  @override
  void didUpdateWidget(covariant _VideoPoster oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoUrl != widget.videoUrl ||
        (oldWidget.thumbnailSignedUrl == null &&
            widget.thumbnailSignedUrl != null)) {
      _controller?.dispose();
      _controller = null;
      _initToken++;
      if (widget.thumbnailSignedUrl == null) _initFirstFrame();
    }
  }

  @override
  void dispose() {
    _initToken++;
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      color: Colors.grey.shade800,
      child: const Center(
        child: Icon(Icons.videocam_outlined, size: 48, color: Colors.white70),
      ),
    );
    final future = widget.thumbnailSignedUrl;
    if (future != null) {
      return FutureBuilder<String?>(
        future: future,
        builder: (context, snapshot) {
          final url = snapshot.data;
          if (url == null) return placeholder;
          return Image.network(
            url,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => placeholder,
          );
        },
      );
    }
    final controller = _controller;
    if (controller == null) return placeholder;
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        if (!value.isInitialized || value.hasError) return placeholder;
        return FittedBox(
          fit: BoxFit.cover,
          child: SizedBox(
            width: value.size.width,
            height: value.size.height,
            child: VideoPlayer(controller),
          ),
        );
      },
    );
  }
}

/// Inline video playback: loading spinner → player with play/pause toggle,
/// progress bar, mute toggle, and a retry state on init/stream errors.
class _InlineVideoPlayer extends StatefulWidget {
  final String url;
  final double aspectRatio;

  const _InlineVideoPlayer({
    super.key,
    required this.url,
    required this.aspectRatio,
  });

  @override
  State<_InlineVideoPlayer> createState() => _InlineVideoPlayerState();
}

class _InlineVideoPlayerState extends State<_InlineVideoPlayer> {
  VideoPlayerController? _controller;
  int _initToken = 0;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final token = ++_initToken;
    final controller = VideoPlayerController.networkUrl(Uri.parse(widget.url));
    if (!mounted) {
      await controller.dispose();
      return;
    }
    setState(() => _controller = controller);
    try {
      await controller.initialize();
      if (!mounted || token != _initToken) return;
      await controller.setLooping(true);
      setState(() {});
    } catch (_) {
      if (mounted && token == _initToken) setState(() {});
    }
  }

  @override
  void didUpdateWidget(covariant _InlineVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _controller?.dispose();
      _init();
    }
  }

  @override
  void dispose() {
    _initToken++;
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) {
      return AspectRatio(
        aspectRatio: widget.aspectRatio,
        child: Container(
          color: Colors.black,
          child: const Center(
            child: CircularProgressIndicator(color: Colors.white),
          ),
        ),
      );
    }
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        if (value.hasError) {
          return AspectRatio(
            aspectRatio: widget.aspectRatio,
            child: Container(
              color: Colors.black,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.error_outline,
                    size: 36,
                    color: Colors.white70,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Could not play this video',
                    style: TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _init,
                    icon: const Icon(
                      Icons.refresh,
                      size: 16,
                      color: Colors.white,
                    ),
                    label: const Text(
                      'Retry',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        if (!value.isInitialized) {
          return AspectRatio(
            aspectRatio: widget.aspectRatio,
            child: Container(
              color: Colors.black,
              child: const Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),
            ),
          );
        }
        final position = value.position;
        final duration = value.duration;
        final progress = duration.inMilliseconds > 0
            ? (position.inMilliseconds / duration.inMilliseconds).clamp(
                0.0,
                1.0,
              )
            : 0.0;
        void toggle() {
          if (value.isPlaying) {
            controller.pause();
          } else {
            controller.play();
          }
        }

        return AspectRatio(
          aspectRatio: value.aspectRatio > 0
              ? value.aspectRatio
              : widget.aspectRatio,
          child: Stack(
            fit: StackFit.expand,
            children: [
              GestureDetector(onTap: toggle, child: VideoPlayer(controller)),
              if (!value.isPlaying)
                Center(
                  child: Icon(
                    Icons.play_circle_fill,
                    size: 64,
                    color: Colors.white.withValues(alpha: 0.9),
                  ),
                ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.55),
                      ],
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Row(
                          children: [
                            IconButton(
                              icon: Icon(
                                value.isPlaying
                                    ? Icons.pause
                                    : Icons.play_arrow,
                                color: Colors.white,
                              ),
                              onPressed: toggle,
                            ),
                            Expanded(
                              child: Text(
                                '${_fmt(position)} / ${_fmt(duration)}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            IconButton(
                              icon: Icon(
                                value.volume == 0
                                    ? Icons.volume_off
                                    : Icons.volume_up,
                                color: Colors.white,
                              ),
                              onPressed: () => controller.setVolume(
                                value.volume == 0 ? 1 : 0,
                              ),
                            ),
                          ],
                        ),
                      ),
                      LinearProgressIndicator(
                        value: progress,
                        minHeight: 3,
                        backgroundColor: Colors.white24,
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  String _fmt(Duration d) {
    final m = d.inMinutes;
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}

/// Full-screen mixed-media viewer (PageView + counter). Images get
/// pinch-to-zoom; videos play inline with the same controls as the feed.
class _SocialMediaViewer extends StatefulWidget {
  final List<SocialPostMedia> media;
  final int initialIndex;
  final String viewerLearnerId;
  final String? sessionToken;
  final Future<String?> Function(String path) signedUrlFor;

  const _SocialMediaViewer({
    required this.media,
    required this.initialIndex,
    required this.viewerLearnerId,
    this.sessionToken,
    required this.signedUrlFor,
  });

  @override
  State<_SocialMediaViewer> createState() => _SocialMediaViewerState();
}

class _SocialMediaViewerState extends State<_SocialMediaViewer> {
  late final PageController _controller;
  late int _page;

  @override
  void initState() {
    super.initState();
    _page = widget.initialIndex;
    _controller = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          widget.media.length > 1
              ? '${_page + 1} / ${widget.media.length}'
              : '',
        ),
      ),
      body: PageView.builder(
        controller: _controller,
        itemCount: widget.media.length,
        onPageChanged: (i) => setState(() => _page = i),
        itemBuilder: (context, index) {
          final item = widget.media[index];
          return FutureBuilder<String?>(
            future: widget.signedUrlFor(item.storagePath),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(
                  child: CircularProgressIndicator(color: Colors.white),
                );
              }
              final url = snapshot.data;
              if (url == null) {
                return const Center(
                  child: Icon(
                    Icons.broken_image_outlined,
                    size: 64,
                    color: Colors.white54,
                  ),
                );
              }
              if (item.isImage) {
                return Center(
                  child: InteractiveViewer(
                    minScale: 0.5,
                    maxScale: 4,
                    child: Image.network(
                      url,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => const Icon(
                        Icons.broken_image_outlined,
                        size: 64,
                        color: Colors.white,
                      ),
                    ),
                  ),
                );
              }
              final ar = item.aspectRatio;
              return Center(
                child: _InlineVideoPlayer(
                  url: url,
                  aspectRatio: (ar != null && ar > 0)
                      ? ar.clamp(0.5, 2.5)
                      : 16 / 9,
                ),
              );
            },
          );
        },
      ),
    );
  }
}
