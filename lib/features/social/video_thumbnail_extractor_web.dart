import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Extracts a JPEG poster frame from a picked video on web.
///
/// `video_thumbnail` has no web implementation (MethodChannel only) and
/// throws on web, so posters for web uploads are grabbed with browser
/// APIs instead: load the picked file (an object URL created by
/// image_picker) into a detached `<video>`, seek slightly into the
/// stream, draw the frame to a `<canvas>`, and encode it as JPEG.
/// Returns null on any failure; callers degrade to no thumbnail.
Future<Uint8List?> extractVideoThumbnail(String source) async {
  if (source.isEmpty) return null;
  final video = web.HTMLVideoElement();
  try {
    video.muted = true;
    video.preload = 'auto';

    final loaded = Completer<void>();
    video.onloadeddata = ((JSAny? _) {
      if (!loaded.isCompleted) loaded.complete();
    }).toJS;
    video.onerror = ((JSAny? _) {
      if (!loaded.isCompleted) {
        loaded.completeError(StateError('video failed to load'));
      }
    }).toJS;
    video.src = source;
    await loaded.future.timeout(const Duration(seconds: 15));

    if (video.videoWidth <= 0 || video.videoHeight <= 0) return null;

    // Seek a touch into the video so the poster is not a black first
    // frame; capture whatever frame is current if the seek stalls.
    final seeked = Completer<void>();
    video.onseeked = ((JSAny? _) {
      if (!seeked.isCompleted) seeked.complete();
    }).toJS;
    final duration = video.duration;
    if (duration.isFinite && duration > 0.2) {
      video.currentTime = 0.1;
      await seeked.future.timeout(
        const Duration(seconds: 5),
        onTimeout: () {},
      );
    }

    const maxWidth = 640;
    final scale = video.videoWidth > maxWidth
        ? maxWidth / video.videoWidth
        : 1.0;
    final width = (video.videoWidth * scale).round();
    final height = (video.videoHeight * scale).round();
    if (width <= 0 || height <= 0) return null;

    final canvas = web.HTMLCanvasElement()
      ..width = width
      ..height = height;
    final ctx = canvas.getContext('2d') as web.CanvasRenderingContext2D;
    ctx.drawImage(video, 0, 0, width, height);

    final dataUrl = canvas.toDataURL('image/jpeg', 0.6.toJS);
    final comma = dataUrl.indexOf(',');
    if (comma < 0) return null;
    return base64Decode(dataUrl.substring(comma + 1));
  } catch (_) {
    return null;
  } finally {
    try {
      video.pause();
      video.removeAttribute('src');
      video.load();
    } catch (_) {
      video.onloadeddata = null;
      video.onseeked = null;
    }
  }
}
