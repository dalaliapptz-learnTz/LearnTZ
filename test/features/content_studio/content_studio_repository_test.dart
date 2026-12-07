import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:learntz/features/content_studio/content_studio_repository.dart';

void main() {
  test('read operations surface missing backend configuration', () async {
    final repository = ContentStudioRepository();

    await expectLater(
      repository.getContentStudioMetrics(),
      throwsA(isA<StateError>()),
    );
    await expectLater(
      repository.getContentStudioCatalog(),
      throwsA(isA<StateError>()),
    );
    await expectLater(
      repository.getContentStudioHierarchy(),
      throwsA(isA<StateError>()),
    );
    await expectLater(
      repository.getSubjectWorkspaceDetail('subject-id'),
      throwsA(isA<StateError>()),
    );
    await expectLater(
      repository.listContentMediaAssets(),
      throwsA(isA<StateError>()),
    );
    await expectLater(
      repository.getLessonDetail('lesson-id'),
      throwsA(isA<StateError>()),
    );
  });

  test('RPC authorization errors are not converted to empty metrics', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      await request.drain<void>();
      request.response
        ..statusCode = HttpStatus.forbidden
        ..headers.contentType = ContentType.json
        ..write(
          jsonEncode({
            'code': '42501',
            'message': 'Content Studio access is not authorized',
            'details': null,
            'hint': null,
          }),
        );
      await request.response.close();
    });

    final client = SupabaseClient(
      'http://127.0.0.1:${server.port}',
      'test-anon-key',
    );
    addTearDown(() async {
      await client.dispose();
      await server.close(force: true);
    });

    final repository = ContentStudioRepository(client);
    await expectLater(
      repository.getContentStudioMetrics(countryCode: 'TZ'),
      throwsA(
        isA<PostgrestException>()
            .having((error) => error.code, 'code', '42501')
            .having(
              (error) => error.message,
              'message',
              'Content Studio access is not authorized',
            ),
      ),
    );
  });
}
