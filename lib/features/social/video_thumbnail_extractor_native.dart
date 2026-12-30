import 'dart:typed_data';

import 'package:video_thumbnail/video_thumbnail.dart';

/// Native poster extraction via the `video_thumbnail` platform plugin.
/// [source] is a filesystem path to the picked video.
Future<Uint8List?> extractVideoThumbnail(String source) async {
  return VideoThumbnail.thumbnailData(
    video: source,
    imageFormat: ImageFormat.JPEG,
    maxWidth: 640,
    quality: 60,
  );
}
