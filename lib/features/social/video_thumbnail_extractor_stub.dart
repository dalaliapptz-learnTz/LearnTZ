import 'dart:typed_data';

/// Fallback for platforms with neither a native extractor nor web interop.
Future<Uint8List?> extractVideoThumbnail(String source) async => null;
