import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:learntz/features/social/social_repository.dart';

/// Workstream B2 contract tests: every teacher media / resource / relation
/// repository method must hit the exact RPC or edge-function argument set the
/// server defines (PostgREST matches by argument NAME; null-aware entries
/// are omitted from the JSON body). Mirrors the fake-server pattern in
/// `social_repository_test.dart`.
class _FakeSupabaseServer {
  _FakeSupabaseServer._(this._server, this._handler) {
    _server.listen((request) async {
      final rawBody = await utf8.decoder.bind(request).join();
      final decodedBody = rawBody.isEmpty ? null : jsonDecode(rawBody);
      await _handler(request, decodedBody);
    });
  }

  final HttpServer _server;
  final Future<void> Function(HttpRequest request, dynamic body) _handler;

  String get baseUrl => 'http://127.0.0.1:${_server.port}';

  static Future<_FakeSupabaseServer> start(
    Future<void> Function(HttpRequest request, dynamic body) handler,
  ) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    return _FakeSupabaseServer._(server, handler);
  }

  Future<void> close() => _server.close(force: true);
}

void _writeJson(HttpRequest request, int statusCode, Object body) {
  request.response
    ..statusCode = statusCode
    ..headers.contentType = ContentType.json
    ..write(jsonEncode(body));
  request.response.close();
}

void main() {
  late _FakeSupabaseServer server;
  late SupabaseClient client;
  late SocialRepository repository;

  final recordedCalls = <String, dynamic>{};

  setUp(() async {
    recordedCalls.clear();
    server = await _FakeSupabaseServer.start((request, body) async {
      final path = request.uri.path;

      if (path == '/rest/v1/rpc/prepare_teacher_social_media_upload') {
        recordedCalls['prepare_teacher_media'] = body;
        _writeJson(request, 200, {
          'storage_path': 'teachers/teacher-1/media-1.png',
        });
        return;
      }

      if (path == '/rest/v1/rpc/attach_teacher_media_to_post') {
        recordedCalls['attach_teacher_media'] = body;
        _writeJson(request, 200, true);
        return;
      }

      if (path == '/rest/v1/rpc/get_teacher_shareable_lessons') {
        recordedCalls['shareable_lessons'] = body;
        _writeJson(request, 200, [
          {
            'lesson_id': 'lesson-9',
            'title': 'Fractions Basics',
            'lesson_type': 'lesson',
            'subject_id': 'subject-1',
            'subject_name': 'Mathematics',
          },
        ]);
        return;
      }

      if (path == '/rest/v1/rpc/share_teacher_lesson_resource') {
        recordedCalls['share_teacher_lesson'] = body;
        _writeJson(request, 200, {
          'post_id': 'post-share',
          'lesson_id': body['p_lesson_id'],
          'post_type': 'resource_share',
        });
        return;
      }

      if (path == '/rest/v1/rpc/toggle_follow_teacher_target') {
        recordedCalls['follow_teacher'] = body;
        _writeJson(request, 200, {'action': 'followed', 'is_following': true});
        return;
      }

      if (path == '/rest/v1/rpc/block_teacher_target') {
        recordedCalls['block_teacher'] = body;
        _writeJson(request, 200, true);
        return;
      }

      if (path == '/rest/v1/rpc/mute_teacher_target') {
        recordedCalls['mute_teacher'] = body;
        _writeJson(request, 200, true);
        return;
      }

      if (path == '/functions/v1/verify-social-media') {
        recordedCalls['verify_teacher_media_fn'] = body;
        _writeJson(request, 200, {'status': 'approved', 'media_id': 'media-1'});
        return;
      }

      if (path == '/functions/v1/sign-social-media') {
        recordedCalls['sign_teacher_media_fn'] = body;
        _writeJson(request, 200, {'url': 'https://example.invalid/signed'});
        return;
      }

      _writeJson(request, 404, {'message': 'Not found: $path'});
    });

    client = SupabaseClient(
      server.baseUrl,
      'fake-anon-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    repository = SocialRepository(supabase: client);
  });

  tearDown(() async {
    client.dispose();
    await server.close();
  });

  test('prepareTeacherSocialMediaUpload sends declared mime only', () async {
    final prepared = await repository.prepareTeacherSocialMediaUpload(
      declaredMime: 'image/png',
    );
    expect(prepared['storage_path'], 'teachers/teacher-1/media-1.png');
    expect(recordedCalls['prepare_teacher_media'], {
      'p_declared_mime': 'image/png',
    });
  });

  test('getSignedTeacherMediaUrl sends viewer_kind teacher', () async {
    final url = await repository.getSignedTeacherMediaUrl(
      storagePath: 'teachers/teacher-1/media-1.png',
    );
    expect(url, 'https://example.invalid/signed');
    expect(recordedCalls['sign_teacher_media_fn'], {
      'storage_path': 'teachers/teacher-1/media-1.png',
      'viewer_kind': 'teacher',
    });
  });

  test('verifyUploadedTeacherSocialMedia omits null thumbnail', () async {
    final verified = await repository.verifyUploadedTeacherSocialMedia(
      storagePath: 'teachers/teacher-1/media-1.png',
      declaredMime: 'image/png',
    );
    expect(verified['status'], 'approved');
    expect(recordedCalls['verify_teacher_media_fn'], {
      'storage_path': 'teachers/teacher-1/media-1.png',
      'declared_mime': 'image/png',
    });
  });

  test('attachTeacherMediaToPost sends post and media ids', () async {
    final attached = await repository.attachTeacherMediaToPost(
      postId: 'post-1',
      mediaId: 'media-1',
    );
    expect(attached, isTrue);
    expect(recordedCalls['attach_teacher_media'], {
      'p_post_id': 'post-1',
      'p_media_id': 'media-1',
    });
  });

  test('getTeacherShareableLessons parses rows and sends limit', () async {
    final lessons = await repository.getTeacherShareableLessons(limit: 25);
    expect(lessons.single.lessonId, 'lesson-9');
    expect(lessons.single.title, 'Fractions Basics');
    expect(lessons.single.subjectName, 'Mathematics');
    expect(recordedCalls['shareable_lessons'], {'p_limit': 25});
  });

  test('shareTeacherLessonResource omits null community', () async {
    final shared = await repository.shareTeacherLessonResource(
      lessonId: 'lesson-9',
      title: 'Try this fractions lesson',
      content: 'My class loved this lesson.',
    );
    expect(shared['post_type'], 'resource_share');
    final body = recordedCalls['share_teacher_lesson'] as Map<String, dynamic>;
    expect(body.keys.toSet(), {'p_lesson_id', 'p_title', 'p_content'});
    expect(body['p_lesson_id'], 'lesson-9');
  });

  test('shareTeacherLessonResource sends community when provided', () async {
    await repository.shareTeacherLessonResource(
      lessonId: 'lesson-9',
      title: 'Try this fractions lesson',
      content: 'My class loved this lesson.',
      communityId: 'comm-1',
    );
    final body = recordedCalls['share_teacher_lesson'] as Map<String, dynamic>;
    expect(body.keys.toSet(), {
      'p_lesson_id',
      'p_title',
      'p_content',
      'p_community_id',
    });
    expect(body['p_community_id'], 'comm-1');
  });

  test('toggleFollowTeacherTarget omits null learner target', () async {
    final result = await repository.toggleFollowTeacherTarget(
      targetTeacherUserId: 'teacher-2',
    );
    expect(result['is_following'], isTrue);
    expect(recordedCalls['follow_teacher'], {
      'p_target_teacher_user_id': 'teacher-2',
    });
  });

  test('blockTeacherTarget sends teacher target and reason', () async {
    final blocked = await repository.blockTeacherTarget(
      blockedTeacherUserId: 'teacher-2',
      reason: 'Spam',
    );
    expect(blocked, isTrue);
    expect(recordedCalls['block_teacher'], {
      'p_blocked_teacher_user_id': 'teacher-2',
      'p_reason': 'Spam',
    });
  });

  test('muteTeacherTarget omits null reason', () async {
    final muted = await repository.muteTeacherTarget(
      mutedTeacherUserId: 'teacher-2',
    );
    expect(muted, isTrue);
    expect(recordedCalls['mute_teacher'], {
      'p_muted_teacher_user_id': 'teacher-2',
    });
  });
}
