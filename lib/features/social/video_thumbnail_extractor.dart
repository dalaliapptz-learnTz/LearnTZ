// Platform-dispatched video poster extraction.
//
// `video_thumbnail` is a MethodChannel plugin with no web implementation,
// so web needs a browser-native frame grab. Consumers import
// [extractVideoThumbnail] from here; the implementation is selected
// conditionally (native plugin / web canvas / null fallback).
export 'video_thumbnail_extractor_stub.dart'
    if (dart.library.io) 'video_thumbnail_extractor_native.dart'
    if (dart.library.js_interop) 'video_thumbnail_extractor_web.dart';
