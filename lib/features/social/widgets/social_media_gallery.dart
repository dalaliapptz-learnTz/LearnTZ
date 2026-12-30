import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../../core/widgets/media/learntz_media.dart';
import '../social_models.dart';
import '../social_providers.dart';

/// Feed/saved-post media for one [SocialPost]:
/// - a single item renders full-width (images tap through to the full-screen
///   viewer; videos autoplay muted/inline),
/// - multiple items render as a swipeable carousel (peek + position dots)
///   with the same full-screen viewer for images and inline playback for
///   the (single) video — the video autoplays only on the current page.
///
/// Every URL is minted on demand via the visibility-gated
/// `sign-social-media` edge function; nothing here assumes a public URL.
class SocialMediaGallery extends ConsumerStatefulWidget {
  final List<SocialPostMedia> media;
  final String viewerLearnerId;
  final String? sessionToken;

  /// B2: when true, the viewer is the signed-in teacher and URLs are minted
  /// through the teacher signed-read gate (`viewer_kind: 'teacher'`) instead
  /// of the learner session/parent path. [viewerLearnerId] is then unused.
  final bool isTeacherViewer;
  final bool isParentViewer;

  /// Shorts mode: videos fill the available box (cover) instead of keeping
  /// their natural aspect ratio, so a vertical short covers a full-screen
  /// page. Only meaningful for single-video galleries.
  final bool fillCover;

  /// Whether a single-video gallery should autoplay. Shorts pagers pass
  /// the current-page state here so prebuilt adjacent pages remain paused
  /// until they become visible. Defaults to true for ordinary post cards.
  final bool autoplay;

  const SocialMediaGallery({
    super.key,
    required this.media,
    required this.viewerLearnerId,
    this.sessionToken,
    this.isTeacherViewer = false,
    this.isParentViewer = false,
    this.fillCover = false,
    this.autoplay = true,
  });

  @override
  ConsumerState<SocialMediaGallery> createState() => _SocialMediaGalleryState();
}

class _SocialMediaGalleryState extends ConsumerState<SocialMediaGallery> {
  final Map<String, Future<String?>> _signedFutures = {};
  final Map<int, double> _resolvedRatios = {};
  final PageController _pageController = PageController(viewportFraction: 1.0);
  int _page = 0;

  Future<String?> _signedUrl(String path) {
    return _signedFutures.putIfAbsent(
      path,
      () => path.startsWith('school-pages/')
          ? ref
                .read(socialRepositoryProvider)
                .createSchoolPageMediaSignedUrl(path)
          : widget.isParentViewer
          ? ref
                .read(socialRepositoryProvider)
                .getSignedParentMediaUrl(storagePath: path)
          : widget.isTeacherViewer
          ? ref
                .read(socialRepositoryProvider)
                .getSignedTeacherMediaUrl(storagePath: path)
          : ref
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
  void didUpdateWidget(covariant SocialMediaGallery oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.media != widget.media) {
      _resolvedRatios.clear();
      if (_page >= widget.media.length && widget.media.isNotEmpty) {
        _page = widget.media.length - 1;
      } else if (widget.media.isEmpty) {
        _page = 0;
      }
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final seen = <String>{};
    final items = [
      for (final m in widget.media)
        if (m.storagePath.trim().isNotEmpty && seen.add(m.storagePath.trim()))
          m,
    ];
    if (items.isEmpty) return const SizedBox.shrink();
    final safePage = _page.clamp(0, items.length - 1);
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
        autoplay: widget.autoplay,
        fillCover: widget.fillCover,
        onRetry: () => _retry(items.single.storagePath),
        onOpenViewer: () => _openViewer(0),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final activeItem = items[safePage];
        final activeRatio =
            activeItem.aspectRatio ?? _resolvedRatios[safePage] ?? 1.0;
        final targetHeight = (constraints.maxWidth / activeRatio).clamp(
          180.0,
          560.0,
        );
        return Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              height: targetHeight,
              child: PageView.builder(
                controller: _pageController,
                itemCount: items.length,
                onPageChanged: (i) =>
                    setState(() => _page = i.clamp(0, items.length - 1)),
                itemBuilder: (context, index) {
                  final item = items[index];
                  return _GalleryTile(
                    key: ValueKey('media-${item.storagePath}'),
                    media: item,
                    viewerLearnerId: widget.viewerLearnerId,
                    sessionToken: widget.sessionToken,
                    signedUrl: _signedUrl(item.storagePath),
                    thumbnailSignedUrl: item.thumbnailStoragePath == null
                        ? null
                        : _signedUrl(item.thumbnailStoragePath!),
                    // Only the visible carousel page autoplays (when feed gate allows), so
                    // off-screen videos don't stream or play silently.
                    autoplay: widget.autoplay && index == safePage,
                    onRetry: () => _retry(item.storagePath),
                    onOpenViewer: () => _openViewer(index),
                    onAspectRatioResolved: (ratio) {
                      if (mounted && _resolvedRatios[index] != ratio) {
                        setState(() => _resolvedRatios[index] = ratio);
                      }
                    },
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
                    width: i == safePage ? 18 : 7,
                    height: 7,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      color: i == safePage
                          ? Theme.of(context).colorScheme.primary
                          : Colors.grey.shade400,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
              ],
            ),
          ],
        );
      },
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
/// Videos use the stored thumbnail (or first-frame poster) as the
/// pre-play backdrop; when [autoplay] is on they start muted playback
/// immediately, otherwise the backdrop gets a play button instead.
class _GalleryTile extends ConsumerStatefulWidget {
  final SocialPostMedia media;
  final String viewerLearnerId;
  final String? sessionToken;
  final Future<String?> signedUrl;
  final Future<String?>? thumbnailSignedUrl;

  /// Muted-playback request for videos. True for single-item posts and
  /// the full-screen viewer; for carousels only the current page.
  final bool autoplay;

  /// Shorts mode: the video tile fills the available box (cover) instead
  /// of hugging its natural aspect ratio.
  final bool fillCover;
  final VoidCallback onRetry;
  final VoidCallback onOpenViewer;
  final ValueChanged<double>? onAspectRatioResolved;

  const _GalleryTile({
    super.key,
    required this.media,
    required this.viewerLearnerId,
    this.sessionToken,
    required this.signedUrl,
    this.thumbnailSignedUrl,
    this.autoplay = false,
    this.fillCover = false,
    required this.onRetry,
    required this.onOpenViewer,
    this.onAspectRatioResolved,
  });

  @override
  ConsumerState<_GalleryTile> createState() => _GalleryTileState();
}

class _GalleryTileState extends ConsumerState<_GalleryTile> {
  /// Once playback starts (autoplay or tap) it stays mounted; a later
  /// autoplay=false (carousel page change) only pauses it instead of
  /// swapping back to the poster, avoiding a fresh player init.
  bool _playing = false;

  @override
  void didUpdateWidget(covariant _GalleryTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoplay != widget.autoplay && widget.autoplay) {
      setState(() => _playing = true);
    }
  }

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
          final ar = widget.media.aspectRatio;
          final img = LearnTZImage(
            imageUrl: url,
            fit: BoxFit.contain,
            width: double.infinity,
            borderRadius: BorderRadius.circular(12),
            enableFullScreen: false,
            onTap: widget.onOpenViewer,
            onAspectRatioResolved: widget.onAspectRatioResolved,
          );
          if (ar != null && ar > 0) {
            return AspectRatio(aspectRatio: ar, child: img);
          }
          return img;
        }
        return _videoTile(url);
      },
    );
  }

  /// Video tile frame: natural aspect-ratio box, or — in Shorts cover
  /// mode — the full available box (the player/poster cover-crops).
  Widget _videoFrame(Widget child) {
    if (widget.fillCover) {
      return SizedBox.expand(child: child);
    }
    return AspectRatio(aspectRatio: _aspectRatio, child: child);
  }

  Widget _videoTile(String url) {
    if (!_playing && !widget.autoplay) {
      return _videoFrame(
        GestureDetector(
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
    return _videoFrame(
      _InlineVideoPlayer(
        key: ValueKey('video-${widget.media.storagePath}'),
        url: url,
        aspectRatio: _aspectRatio,
        autoplay: widget.autoplay,
        fillCover: widget.fillCover,
        backdrop: _VideoPoster(
          thumbnailSignedUrl: widget.thumbnailSignedUrl,
          videoUrl: url,
        ),
      ),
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

/// Inline video playback: loading backdrop (poster/first frame) → player
/// with play/pause toggle, progress bar, mute toggle, and a retry state
/// on init/stream errors. With [autoplay], playback starts muted right
/// after init (browsers allow muted autoplay without a user gesture);
/// [autoplay] flipping off pauses, flipping on resumes once initialized.
class _InlineVideoPlayer extends StatefulWidget {
  final String url;
  final double aspectRatio;

  /// Start (and keep) playing muted as soon as the stream initializes.
  final bool autoplay;

  /// Shorts mode: the video surface cover-crops to the available box
  /// instead of letterboxing at its natural aspect ratio.
  final bool fillCover;

  /// Shown behind the player while the stream initializes, so the tile
  /// never flashes black when autoplay is on.
  final Widget? backdrop;

  const _InlineVideoPlayer({
    super.key,
    required this.url,
    required this.aspectRatio,
    this.autoplay = false,
    this.fillCover = false,
    this.backdrop,
  });

  @override
  State<_InlineVideoPlayer> createState() => _InlineVideoPlayerState();
}

class _InlineVideoPlayerState extends State<_InlineVideoPlayer> {
  VideoPlayerController? _controller;
  int _initToken = 0;

  /// Latest requested autoplay state. A carousel/viewer page can flip
  /// this while initialization is in flight; applying it again after
  /// init prevents a page that became invisible during loading from
  /// starting playback when it finishes.
  bool _autoplayRequested = false;

  @override
  void initState() {
    super.initState();
    _autoplayRequested = widget.autoplay;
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
      if (!mounted || token != _initToken) return;
      if (_autoplayRequested) {
        // Muted autoplay (autoplay policies permit muted playback
        // without a user gesture); the volume button unmutes.
        await controller.setVolume(0);
        if (!mounted || token != _initToken || !_autoplayRequested) return;
        await controller.play();
      }
      if (mounted && token == _initToken) setState(() {});
    } catch (_) {
      if (mounted && token == _initToken) setState(() {});
    }
  }

  @override
  void didUpdateWidget(covariant _InlineVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _autoplayRequested = widget.autoplay;
      _controller?.dispose();
      _init();
      return;
    }
    // Carousel/viewer page changes flip autoplay: resume when this tile
    // becomes visible, pause when it leaves (player stays mounted).
    if (oldWidget.autoplay != widget.autoplay) {
      _autoplayRequested = widget.autoplay;
      final controller = _controller;
      if (controller == null || !controller.value.isInitialized) return;
      if (widget.autoplay) {
        controller.play();
      } else {
        controller.pause();
      }
    }
  }

  @override
  void dispose() {
    _initToken++;
    _controller?.dispose();
    super.dispose();
  }

  /// Player frame: natural aspect-ratio box, or the full available box in
  /// Shorts cover mode (the video surface then cover-crops inside it).
  Widget _frame({double? aspectRatio, required Widget child}) {
    if (widget.fillCover) return SizedBox.expand(child: child);
    return AspectRatio(
      aspectRatio: aspectRatio ?? widget.aspectRatio,
      child: child,
    );
  }

  Widget _videoSurface(
    VideoPlayerController controller,
    VideoPlayerValue value,
  ) {
    if (!widget.fillCover) return VideoPlayer(controller);
    return FittedBox(
      fit: BoxFit.cover,
      child: SizedBox(
        width: value.size.width,
        height: value.size.height,
        child: VideoPlayer(controller),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) {
      final backdrop = widget.backdrop;
      return _frame(
        child: Stack(
          fit: StackFit.expand,
          children: [
            ?backdrop,
            const Center(child: CircularProgressIndicator(color: Colors.white)),
          ],
        ),
      );
    }
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        if (value.hasError) {
          return _frame(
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
          final backdrop = widget.backdrop;
          return _frame(
            child: Stack(
              fit: StackFit.expand,
              children: [
                ?backdrop,
                const Center(
                  child: CircularProgressIndicator(color: Colors.white),
                ),
              ],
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
        Future<void> openFullscreen() async {
          final resumePos = controller.value.position;
          if (controller.value.isPlaying) {
            await controller.pause();
          }
          if (!context.mounted) return;
          await Navigator.of(context, rootNavigator: true).push<void>(
            MaterialPageRoute<void>(
              fullscreenDialog: true,
              builder: (_) => FullscreenVideoPlayerScreen(
                url: widget.url,
                aspectRatio: value.aspectRatio > 0
                    ? value.aspectRatio
                    : widget.aspectRatio,
                initialPosition: resumePos,
              ),
            ),
          );
        }

        void toggle() {
          if (value.isPlaying) {
            controller.pause();
          } else {
            controller.play();
          }
        }

        return _frame(
          aspectRatio: value.aspectRatio > 0
              ? value.aspectRatio
              : widget.aspectRatio,
          child: Stack(
            fit: StackFit.expand,
            children: [
              GestureDetector(
                onTap: openFullscreen,
                child: _videoSurface(controller, value),
              ),
              if (!value.isPlaying)
                IgnorePointer(
                  child: Center(
                    child: Icon(
                      Icons.play_circle_fill,
                      size: 64,
                      color: Colors.white.withValues(alpha: 0.9),
                    ),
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
                              tooltip: value.volume == 0 ? 'Unmute' : 'Mute',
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
                            IconButton(
                              tooltip: 'Full screen',
                              icon: const Icon(
                                Icons.fullscreen,
                                color: Colors.white,
                              ),
                              onPressed: openFullscreen,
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

/// Dedicated full-screen video player preserving aspect ratio (portrait and
/// landscape) with play/pause, mute/unmute, seek bar, time display, and
/// close/back navigation that preserves the caller's feed scroll position.
class FullscreenVideoPlayerScreen extends StatefulWidget {
  final String url;
  final double aspectRatio;
  final Duration initialPosition;

  const FullscreenVideoPlayerScreen({
    super.key,
    required this.url,
    this.aspectRatio = 16 / 9,
    this.initialPosition = Duration.zero,
  });

  @override
  State<FullscreenVideoPlayerScreen> createState() =>
      _FullscreenVideoPlayerScreenState();
}

class _FullscreenVideoPlayerScreenState
    extends State<FullscreenVideoPlayerScreen> {
  VideoPlayerController? _controller;
  bool _controlsVisible = true;
  bool _muted = true;
  bool _initFailed = false;

  @override
  void initState() {
    super.initState();
    _initController();
  }

  Future<void> _initController() async {
    setState(() => _initFailed = false);
    final controller = VideoPlayerController.networkUrl(Uri.parse(widget.url));
    if (!mounted) {
      await controller.dispose();
      return;
    }
    setState(() => _controller = controller);
    try {
      await controller.initialize();
      if (!mounted) return;
      await controller.setLooping(true);
      await controller.setVolume(_muted ? 0 : 1);
      if (widget.initialPosition > Duration.zero &&
          widget.initialPosition < controller.value.duration) {
        await controller.seekTo(widget.initialPosition);
      }
      await controller.play();
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) setState(() => _initFailed = true);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  String _fmt(Duration d) {
    final m = d.inMinutes;
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_initFailed)
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.error_outline,
                      size: 48,
                      color: Colors.white70,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Could not play this video',
                      style: TextStyle(color: Colors.white70),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _initController,
                      icon: const Icon(Icons.refresh, color: Colors.white),
                      label: const Text(
                        'Retry',
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                  ],
                ),
              )
            else if (controller == null)
              const Center(
                child: CircularProgressIndicator(color: Colors.white),
              )
            else
              ValueListenableBuilder<VideoPlayerValue>(
                valueListenable: controller,
                builder: (context, value, _) {
                  if (value.hasError) {
                    return Center(
                      child: OutlinedButton.icon(
                        onPressed: _initController,
                        icon: const Icon(Icons.refresh, color: Colors.white),
                        label: const Text(
                          'Retry',
                          style: TextStyle(color: Colors.white),
                        ),
                      ),
                    );
                  }
                  if (!value.isInitialized) {
                    return const Center(
                      child: CircularProgressIndicator(color: Colors.white),
                    );
                  }
                  final ratio = value.aspectRatio > 0
                      ? value.aspectRatio
                      : widget.aspectRatio;
                  final durationMs = value.duration.inMilliseconds;
                  final posMs = value.position.inMilliseconds.clamp(
                    0,
                    durationMs > 0 ? durationMs : 1,
                  );
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () =>
                        setState(() => _controlsVisible = !_controlsVisible),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Center(
                          child: AspectRatio(
                            aspectRatio: ratio,
                            child: VideoPlayer(controller),
                          ),
                        ),
                        if (value.isBuffering)
                          const Center(
                            child: CircularProgressIndicator(
                              color: Colors.white,
                            ),
                          ),
                        if (_controlsVisible) ...[
                          Center(
                            child: IconButton(
                              tooltip: value.isPlaying ? 'Pause' : 'Play',
                              iconSize: 68,
                              icon: Icon(
                                value.isPlaying
                                    ? Icons.pause_circle_filled
                                    : Icons.play_circle_filled,
                                color: Colors.white.withValues(alpha: 0.92),
                              ),
                              onPressed: () => value.isPlaying
                                  ? controller.pause()
                                  : controller.play(),
                            ),
                          ),
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(
                                12,
                                16,
                                12,
                                12,
                              ),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.transparent,
                                    Colors.black.withValues(alpha: 0.78),
                                  ],
                                ),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  SliderTheme(
                                    data: SliderTheme.of(context).copyWith(
                                      thumbShape: const RoundSliderThumbShape(
                                        enabledThumbRadius: 6,
                                      ),
                                      overlayShape:
                                          const RoundSliderOverlayShape(
                                            overlayRadius: 12,
                                          ),
                                    ),
                                    child: Slider(
                                      value: durationMs > 0
                                          ? posMs / durationMs
                                          : 0.0,
                                      activeColor: Colors.white,
                                      inactiveColor: Colors.white30,
                                      onChanged: durationMs > 0
                                          ? (v) => controller.seekTo(
                                              Duration(
                                                milliseconds:
                                                    (v * durationMs).round(),
                                              ),
                                            )
                                          : null,
                                    ),
                                  ),
                                  Row(
                                    children: [
                                      IconButton(
                                        tooltip:
                                            value.isPlaying ? 'Pause' : 'Play',
                                        icon: Icon(
                                          value.isPlaying
                                              ? Icons.pause
                                              : Icons.play_arrow,
                                          color: Colors.white,
                                        ),
                                        onPressed: () => value.isPlaying
                                            ? controller.pause()
                                            : controller.play(),
                                      ),
                                      Text(
                                        '${_fmt(value.position)} / ${_fmt(value.duration)}',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                        ),
                                      ),
                                      const Spacer(),
                                      IconButton(
                                        tooltip:
                                            _muted ? 'Unmute' : 'Mute',
                                        icon: Icon(
                                          _muted
                                              ? Icons.volume_off
                                              : Icons.volume_up,
                                          color: Colors.white,
                                        ),
                                        onPressed: () {
                                          setState(() => _muted = !_muted);
                                          controller.setVolume(_muted ? 0 : 1);
                                        },
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
            Positioned(
              top: 8,
              left: 8,
              child: IconButton(
                tooltip: 'Close',
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black54,
                ),
                icon: const Icon(Icons.close, color: Colors.white),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Full-screen mixed-media viewer (PageView + counter). Images get
/// pinch-to-zoom; the current page's video autoplays muted inline with
/// the same controls as the feed (volume button unmutes), while
/// prebuilt adjacent pages stay paused.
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
  final Map<String, Future<String?>> _signedUrlFutures = {};

  @override
  void initState() {
    super.initState();
    _page = widget.initialIndex;
    _controller = PageController(initialPage: widget.initialIndex);
  }

  @override
  void didUpdateWidget(covariant _SocialMediaViewer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.signedUrlFor != widget.signedUrlFor) {
      _signedUrlFutures.clear();
    }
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
          final signedUrlFuture = _signedUrlFutures.putIfAbsent(
            item.storagePath,
            () => widget.signedUrlFor(item.storagePath),
          );
          return FutureBuilder<String?>(
            future: signedUrlFuture,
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
                    child: LearnTZImage(
                      imageUrl: url,
                      fit: BoxFit.contain,
                      enableFullScreen: false,
                      backgroundColor: Colors.transparent,
                    ),
                  ),
                );
              }
              final ar = item.aspectRatio;
              return Center(
                child: _InlineVideoPlayer(
                  key: ValueKey('viewer-video-${item.storagePath}'),
                  url: url,
                  aspectRatio: (ar != null && ar > 0)
                      ? ar.clamp(0.5, 2.5)
                      : 16 / 9,
                  // PageView may prebuild adjacent pages; only the
                  // settled current page should play.
                  autoplay: index == _page,
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// Ensures at most one feed video autoplays at a time across the social feed.
class FeedVideoPlaybackCoordinator {
  FeedVideoPlaybackCoordinator._();

  static final ValueNotifier<String?> activePostId = ValueNotifier<String?>(
    null,
  );

  static void claim(String postId) {
    if (activePostId.value != postId) {
      activePostId.value = postId;
    }
  }

  static void release(String postId) {
    if (activePostId.value == postId) {
      activePostId.value = null;
    }
  }
}

/// Tracks whether a feed post's media area is visible in the viewport and
/// coordinates single-active muted autoplay.
class FeedVideoAutoplayGate extends StatefulWidget {
  const FeedVideoAutoplayGate({
    super.key,
    required this.postId,
    required this.hasVideo,
    required this.builder,
  });

  final String postId;
  final bool hasVideo;
  final Widget Function(bool autoplay) builder;

  @override
  State<FeedVideoAutoplayGate> createState() => _FeedVideoAutoplayGateState();
}

class _FeedVideoAutoplayGateState extends State<FeedVideoAutoplayGate> {
  final GlobalKey _boxKey = GlobalKey();
  ScrollPosition? _scrollPosition;
  bool _inViewport = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!widget.hasVideo) return;
    final nextPos = Scrollable.maybeOf(context)?.position;
    if (_scrollPosition != nextPos) {
      _scrollPosition?.removeListener(_checkVisibility);
      _scrollPosition = nextPos;
      _scrollPosition?.addListener(_checkVisibility);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkVisibility());
  }

  @override
  void dispose() {
    _scrollPosition?.removeListener(_checkVisibility);
    final postId = widget.postId;
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => FeedVideoPlaybackCoordinator.release(postId),
    );
    super.dispose();
  }

  void _checkVisibility() {
    if (!mounted || !widget.hasVideo) return;
    final renderObj = _boxKey.currentContext?.findRenderObject();
    if (renderObj is! RenderBox || !renderObj.hasSize) return;
    final top = renderObj.localToGlobal(Offset.zero).dy;
    final bottom = top + renderObj.size.height;
    final screenHeight = MediaQuery.of(context).size.height;
    final visibleHeight =
        (bottom.clamp(0.0, screenHeight) - top.clamp(0.0, screenHeight));
    final ratio = renderObj.size.height > 0
        ? visibleHeight / renderObj.size.height
        : 0.0;
    final isVisible = ratio >= 0.45;
    if (isVisible != _inViewport) {
      _inViewport = isVisible;
      if (_inViewport) {
        FeedVideoPlaybackCoordinator.claim(widget.postId);
      } else {
        FeedVideoPlaybackCoordinator.release(widget.postId);
      }
    } else if (_inViewport &&
        FeedVideoPlaybackCoordinator.activePostId.value == null) {
      FeedVideoPlaybackCoordinator.claim(widget.postId);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.hasVideo) return widget.builder(false);
    return KeyedSubtree(
      key: _boxKey,
      child: ValueListenableBuilder<String?>(
        valueListenable: FeedVideoPlaybackCoordinator.activePostId,
        builder: (context, activeId, _) =>
            widget.builder(activeId == widget.postId),
      ),
    );
  }
}
