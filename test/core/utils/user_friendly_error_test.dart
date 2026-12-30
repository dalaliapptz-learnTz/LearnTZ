import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/core/utils/user_friendly_error.dart';

void main() {
  group('formatUserFriendlyError', () {
    test('maps network/socket failures to connection guidance', () {
      expect(
        formatUserFriendlyError(
          'ClientException with SocketException: Failed host lookup',
        ),
        'Unable to connect. Please check your internet connection and try again.',
      );
      expect(
        formatUserFriendlyError('Request timeout after 30s'),
        'Unable to connect. Please check your internet connection and try again.',
      );
    });

    test('maps expired sessions and permission errors cleanly', () {
      expect(
        formatUserFriendlyError('JWT expired'),
        'Your session has expired. Please sign in again.',
      );
      expect(
        formatUserFriendlyError(
          'PostgrestException(message: permission denied for table lessons, code: 42501)',
        ),
        'You do not have permission to perform this action.',
      );
    });

    test('extracts safe PostgrestException message or falls back', () {
      expect(
        formatUserFriendlyError(
          'PostgrestException(message: Complete previous lesson first, code: P0001)',
        ),
        'Complete previous lesson first',
      );
      expect(
        formatUserFriendlyError('PostgrestException(message: relation "foo" missing, code: 42P01)'),
        'Something went wrong. Please try again.',
      );
    });
  });
}
