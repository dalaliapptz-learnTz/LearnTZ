import 'dart:typed_data';

enum LearnTZMediaSourceType {
  network,
  supabasePublic,
  supabaseSigned,
  file,
  memory,
  videoThumbnail,
}

enum LearnTZMediaKind { image, video }

/// Extensible media item model for [LearnTZImageCarousel],
/// [LearnTZImageGallery], and [LearnTZImageViewer].
class LearnTZMediaItem {
  final String? id;
  final String? url;
  final Uint8List? bytes;
  final String? filePath;
  final String? storagePath;
  final String? bucket;
  final LearnTZMediaSourceType sourceType;
  final LearnTZMediaKind mediaKind;
  final double? aspectRatio;
  final String? thumbnailUrl;
  final String? semanticLabel;
  final Future<String?> Function()? signedUrlResolver;

  const LearnTZMediaItem({
    this.id,
    this.url,
    this.bytes,
    this.filePath,
    this.storagePath,
    this.bucket,
    this.sourceType = LearnTZMediaSourceType.network,
    this.mediaKind = LearnTZMediaKind.image,
    this.aspectRatio,
    this.thumbnailUrl,
    this.semanticLabel,
    this.signedUrlResolver,
  });

  bool get isVideo => mediaKind == LearnTZMediaKind.video;

  String get effectiveImageUrl =>
      isVideo ? (thumbnailUrl ?? url ?? '') : (url ?? '');
}
