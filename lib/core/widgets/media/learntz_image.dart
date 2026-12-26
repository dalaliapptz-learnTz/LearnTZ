import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import 'learntz_file_image_stub.dart'
    if (dart.library.io) 'learntz_file_image_io.dart';
import 'learntz_image_states.dart';
import 'learntz_image_viewer.dart';
import 'learntz_media_item.dart';

/// Centralized, reusable LearnTZ image widget.
///
/// Enforces [BoxFit.contain] by default so user-uploaded images are never
/// stretched, distorted, or unintentionally cropped.
class LearnTZImage extends StatefulWidget {
  final String imageUrl;
  final Uint8List? memoryBytes;
  final String? filePath;
  final LearnTZMediaSourceType sourceType;
  final Future<String?> Function()? signedUrlLoader;
  final double? width;
  final double? height;
  final double? aspectRatio;
  final BoxFit fit;
  final Alignment alignment;
  final BorderRadius? borderRadius;
  final Color? backgroundColor;
  final Widget? placeholder;
  final Widget? errorWidget;
  final bool enableFullScreen;
  final bool enableZoom;
  final bool enableCaching;
  final BoxConstraints? constraints;
  final VoidCallback? onTap;
  final String? semanticLabel;
  final ValueChanged<double>? onAspectRatioResolved;

  const LearnTZImage({
    super.key,
    required this.imageUrl,
    this.memoryBytes,
    this.filePath,
    this.sourceType = LearnTZMediaSourceType.network,
    this.signedUrlLoader,
    this.width,
    this.height,
    this.aspectRatio,
    this.fit = BoxFit.contain,
    this.alignment = Alignment.center,
    this.borderRadius,
    this.backgroundColor,
    this.placeholder,
    this.errorWidget,
    this.enableFullScreen = true,
    this.enableZoom = true,
    this.enableCaching = true,
    this.constraints,
    this.onTap,
    this.semanticLabel,
    this.onAspectRatioResolved,
  });

  @override
  State<LearnTZImage> createState() => _LearnTZImageState();
}

class _LearnTZImageState extends State<LearnTZImage> {
  Future<String?>? _resolvedUrlFuture;
  int _retryCount = 0;
  String? _lastNotifiedRatioUrl;

  void _notifyIntrinsicRatio(ImageProvider provider, String key) {
    final cb = widget.onAspectRatioResolved;
    if (cb == null || _lastNotifiedRatioUrl == key) return;
    _lastNotifiedRatioUrl = key;
    final stream = provider.resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, _) {
        stream.removeListener(listener);
        final w = info.image.width.toDouble();
        final h = info.image.height.toDouble();
        if (mounted && w > 0 && h > 0) {
          cb(w / h);
        }
      },
      onError: (_, _) => stream.removeListener(listener),
    );
    stream.addListener(listener);
  }

  @override
  void initState() {
    super.initState();
    _initSignedLoader();
  }

  @override
  void didUpdateWidget(covariant LearnTZImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl ||
        oldWidget.signedUrlLoader != widget.signedUrlLoader ||
        oldWidget.sourceType != widget.sourceType) {
      _initSignedLoader();
    }
  }

  void _initSignedLoader() {
    if (widget.signedUrlLoader != null &&
        widget.imageUrl.trim().isEmpty &&
        widget.memoryBytes == null &&
        widget.filePath == null) {
      _resolvedUrlFuture = widget.signedUrlLoader!();
    } else {
      _resolvedUrlFuture = null;
    }
  }

  void _retry() {
    setState(() {
      _retryCount++;
      if (widget.signedUrlLoader != null) {
        _resolvedUrlFuture = widget.signedUrlLoader!();
      }
    });
  }

  void _handleTap(String? resolvedUrl) {
    if (widget.onTap != null) {
      widget.onTap!();
      return;
    }
    if (!widget.enableFullScreen) return;
    final item = LearnTZMediaItem(
      url: resolvedUrl ?? widget.imageUrl,
      bytes: widget.memoryBytes,
      filePath: widget.filePath,
      sourceType: widget.sourceType,
      aspectRatio: widget.aspectRatio,
      semanticLabel: widget.semanticLabel,
      signedUrlResolver: widget.signedUrlLoader,
    );
    LearnTZImageViewer.open(
      context,
      items: [item],
      initialIndex: 0,
      enableZoom: widget.enableZoom,
    );
  }

  Widget _wrapContainer(Widget child) {
    final bg = widget.backgroundColor ?? Colors.transparent;

    final resolvedWidth =
        widget.width ?? (widget.height == null ? double.infinity : null);
    Widget content = Container(
      width: resolvedWidth,
      height: widget.height,
      constraints: widget.constraints,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: widget.borderRadius,
      ),
      alignment: widget.alignment,
      child: child,
    );

    if (widget.borderRadius != null) {
      content = ClipRRect(
        borderRadius: widget.borderRadius!,
        child: content,
      );
    }

    if (widget.aspectRatio != null && widget.aspectRatio! > 0) {
      content = AspectRatio(aspectRatio: widget.aspectRatio!, child: content);
    }

    if (widget.semanticLabel != null && widget.semanticLabel!.isNotEmpty) {
      content = Semantics(
        image: true,
        label: widget.semanticLabel,
        child: content,
      );
    }
    return content;
  }

  Widget _buildError() {
    return widget.errorWidget ??
        LearnTZImageError(
          width: widget.width,
          height: widget.height,
          aspectRatio: widget.aspectRatio,
          borderRadius: widget.borderRadius,
          backgroundColor: widget.backgroundColor,
          semanticLabel: widget.semanticLabel,
          onRetry: _retry,
        );
  }

  Widget _buildPlaceholder() {
    return widget.placeholder ??
        LearnTZImagePlaceholder(
          width: widget.width,
          height: widget.height,
          aspectRatio: widget.aspectRatio,
          borderRadius: widget.borderRadius,
          backgroundColor: widget.backgroundColor,
        );
  }

  Widget _buildImageFromUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return _buildError();

    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        (!uri.hasScheme || (uri.scheme != 'http' && uri.scheme != 'https'))) {
      return _buildError();
    }

    final resolvedWidth =
        widget.width ?? (widget.height == null ? double.infinity : null);
    _notifyIntrinsicRatio(NetworkImage(trimmed), trimmed);
    final img = Image.network(
      trimmed,
      key: ValueKey('ltz_img_${trimmed}_$_retryCount'),
      width: resolvedWidth,
      height: widget.height,
      fit: widget.fit,
      alignment: widget.alignment,
      semanticLabel: widget.semanticLabel,
      gaplessPlayback: widget.enableCaching,
      loadingBuilder: (context, child, loadingProgress) {
        if (loadingProgress == null) return child;
        return _buildPlaceholder();
      },
      errorBuilder: (_, _, _) => _buildError(),
    );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: (widget.enableFullScreen || widget.onTap != null)
          ? () => _handleTap(trimmed)
          : null,
      child: _wrapContainer(img),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.memoryBytes != null) {
      final resolvedWidth =
          widget.width ?? (widget.height == null ? double.infinity : null);
      final img = Image.memory(
        widget.memoryBytes!,
        width: resolvedWidth,
        height: widget.height,
        fit: widget.fit,
        alignment: widget.alignment,
        semanticLabel: widget.semanticLabel,
        errorBuilder: (_, _, _) => _buildError(),
      );
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: (widget.enableFullScreen || widget.onTap != null)
            ? () => _handleTap(null)
            : null,
        child: _wrapContainer(img),
      );
    }

    if (widget.filePath != null && widget.filePath!.trim().isNotEmpty) {
      final img = buildPlatformFileImage(
        widget.filePath!,
        fit: widget.fit,
        alignment: widget.alignment,
        errorBuilder: (_, _, _) => _buildError(),
      );
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: (widget.enableFullScreen || widget.onTap != null)
            ? () => _handleTap(null)
            : null,
        child: _wrapContainer(img),
      );
    }

    if (_resolvedUrlFuture != null) {
      return FutureBuilder<String?>(
        future: _resolvedUrlFuture,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return _buildPlaceholder();
          }
          final url = snap.data;
          if (url == null || url.trim().isEmpty) {
            return _buildError();
          }
          return _buildImageFromUrl(url);
        },
      );
    }

    return _buildImageFromUrl(widget.imageUrl);
  }
}
