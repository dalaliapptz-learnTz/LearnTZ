/// Maps raw exceptions (PostgREST, Auth, network, or Dart errors) into calm,
/// readable user-facing messages without exposing stack traces or SQL details.
String formatUserFriendlyError(
  Object error, {
  String fallback = 'Something went wrong. Please try again.',
}) {
  final raw = error.toString().trim();
  if (raw.isEmpty) return fallback;
  final lower = raw.toLowerCase();

  if (lower.contains('socketexception') ||
      lower.contains('clientexception') ||
      lower.contains('failed host lookup') ||
      lower.contains('connection refused') ||
      lower.contains('network is unreachable') ||
      lower.contains('timed out') ||
      lower.contains('timeout')) {
    return 'Unable to connect. Please check your internet connection and try again.';
  }

  if (lower.contains('jwt expired') ||
      lower.contains('authentication required') ||
      lower.contains('not authenticated') ||
      lower.contains('invalid refresh token') ||
      lower.contains('session expired')) {
    return 'Your session has expired. Please sign in again.';
  }

  if (lower.contains('42501') ||
      lower.contains('permission denied') ||
      lower.contains('row-level security') ||
      lower.contains('unauthorized') ||
      lower.contains('not authorized')) {
    return 'You do not have permission to perform this action.';
  }

  if (lower.contains('23505') ||
      lower.contains('already exists') ||
      lower.contains('duplicate key')) {
    return 'This record already exists.';
  }

  // Extract PostgrestException message if it is safe and readable.
  final pgMatch = RegExp(
    r'PostgrestException\(message:\s*([^,)]+)',
    caseSensitive: false,
  ).firstMatch(raw);
  if (pgMatch != null) {
    final msg = pgMatch.group(1)?.trim() ?? '';
    if (msg.isNotEmpty && !msg.contains('SQLSTATE') && !msg.contains('relation "')) {
      return msg;
    }
    return fallback;
  }

  // Strip common Dart exception prefixes for concise domain errors.
  final stripped = raw
      .replaceFirst(RegExp(r'^(Bad state:\s*|Invalid argument\(s\):\s*|Exception:\s*)'), '')
      .trim();
  if (stripped.isEmpty ||
      stripped.contains('Instance of ') ||
      stripped.contains('package:') ||
      stripped.length > 160) {
    return fallback;
  }
  return stripped;
}
