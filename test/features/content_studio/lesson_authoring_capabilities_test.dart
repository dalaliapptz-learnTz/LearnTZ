import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:learntz/features/content_studio/lesson_authoring_models.dart';
import 'package:learntz/features/content_studio/lesson_authoring_repository.dart';

Map<String, dynamic> _sessionPayload() => {
  'access_token': 'header.payload.signature',
  'token_type': 'bearer',
  'expires_in': 3600,
  'refresh_token': 'fake-refresh-token',
  'user': {
    'id': '00000000-0000-0000-0000-000000000701',
    'aud': 'authenticated',
    'role': 'authenticated',
    'email': 'teacher@example.com',
    'created_at': '2026-11-12T00:00:00Z',
    'app_metadata': {'provider': 'email'},
    'user_metadata': {'full_name': 'Teacher User', 'country_code': 'TZ'},
  },
};

void main() {
  group('LessonAuthoringCapabilities.fromJson (Increment 2B)', () {
    test('staff author payload preserves existing staff fields', () {
      final caps = LessonAuthoringCapabilities.fromJson({
        'authenticated': true,
        'can_author': true,
        'can_review': true,
        'can_approve': false,
        'can_publish': true,
        'is_super_admin': false,
        'is_teacher': false,
        'is_verified_teacher': false,
        'teacher_verification_status': null,
        'can_teacher_author': false,
        'teacher_authoring_scopes': [],
        'authoring_mode': 'staff_author',
        'roles': ['content_author'],
      });
      expect(caps.authoringMode, LessonAuthoringMode.staffAuthor);
      expect(caps.isStaffAuthor, isTrue);
      expect(caps.canAuthor, isTrue);
      expect(caps.canReview, isTrue);
      expect(caps.canApprove, isFalse);
      expect(caps.canPublish, isTrue);
      expect(caps.canTeacherAuthor, isFalse);
      expect(caps.canAuthorContent, isTrue);
      expect(caps.hasAnyAccess, isTrue);
    });

    test('verified teacher payload resolves teacher_author mode', () {
      final caps = LessonAuthoringCapabilities.fromJson({
        'authenticated': true,
        'can_author': false,
        'can_review': false,
        'can_approve': false,
        'can_publish': false,
        'is_super_admin': false,
        'is_teacher': true,
        'is_verified_teacher': true,
        'teacher_verification_status': 'verified',
        'can_teacher_author': true,
        'teacher_authoring_scopes': [
          {
            'country_code': 'TZ',
            'curriculum_id': 'cur-1',
            'education_level_id': 'lvl-1',
            'grade_id': 'grd-3',
            'subject_id': 'sub-1',
          },
        ],
        'authoring_mode': 'teacher_author',
        'roles': [],
      });
      expect(caps.authoringMode, LessonAuthoringMode.teacherAuthor);
      expect(caps.isTeacherAuthor, isTrue);
      expect(caps.isTeacher, isTrue);
      expect(caps.teacherVerified, isTrue);
      expect(caps.teacherVerificationStatus, 'verified');
      expect(caps.canTeacherAuthor, isTrue);
      expect(caps.canAuthorContent, isTrue);
      expect(caps.hasAnyAccess, isTrue);
      expect(caps.canReview, isFalse);
      expect(caps.canApprove, isFalse);
      expect(caps.canPublish, isFalse);
      expect(caps.teacherAuthoringScopes.length, 1);
    });

    test('out-of-scope verified teacher gets none mode', () {
      final caps = LessonAuthoringCapabilities.fromJson({
        'authenticated': true,
        'can_author': false,
        'is_teacher': true,
        'is_verified_teacher': true,
        'teacher_verification_status': 'verified',
        'can_teacher_author': false,
        'teacher_authoring_scopes': [],
        'authoring_mode': 'none',
        'roles': [],
      });
      expect(caps.authoringMode, LessonAuthoringMode.none);
      expect(caps.canTeacherAuthor, isFalse);
      expect(caps.canAuthorContent, isFalse);
      expect(caps.hasAnyAccess, isFalse);
    });

    test('suspended/pending/rejected teachers never get an authoring mode', () {
      for (final status in ['suspended', 'pending', 'rejected']) {
        final caps = LessonAuthoringCapabilities.fromJson({
          'authenticated': true,
          'can_author': false,
          'is_teacher': true,
          'is_verified_teacher': false,
          'teacher_verification_status': status,
          'can_teacher_author': false,
          'teacher_authoring_scopes': [],
          'authoring_mode': 'none',
          'roles': [],
        });
        expect(caps.authoringMode, LessonAuthoringMode.none, reason: status);
        expect(caps.teacherVerificationStatus, status);
        expect(caps.canAuthorContent, isFalse, reason: status);
      }
    });

    test('teacher-ness alone never grants authoring (no inference)', () {
      final caps = LessonAuthoringCapabilities.fromJson({
        'authenticated': true,
        'can_author': false,
        'is_teacher': true,
        'is_verified_teacher': true,
        'teacher_verification_status': 'verified',
        'can_teacher_author': false,
        'authoring_mode': 'none',
        'roles': ['teacher'],
      });
      expect(caps.isTeacher, isTrue);
      expect(caps.authoringMode, LessonAuthoringMode.none);
      expect(caps.canAuthorContent, isFalse);
    });

    test('anonymous payload defaults safely', () {
      final caps = LessonAuthoringCapabilities.fromJson({
        'authenticated': false,
        'can_author': false,
        'can_review': false,
        'can_approve': false,
        'can_publish': false,
        'is_super_admin': false,
        'is_teacher': false,
        'is_verified_teacher': false,
        'teacher_verification_status': null,
        'can_teacher_author': false,
        'teacher_authoring_scopes': [],
        'authoring_mode': 'none',
        'roles': [],
      });
      expect(caps.authenticated, isFalse);
      expect(caps.authoringMode, LessonAuthoringMode.none);
      expect(caps.hasAnyAccess, isFalse);
    });

    test('missing/legacy fields parse safely (backward compatibility)', () {
      final empty = LessonAuthoringCapabilities.fromJson(const {});
      expect(empty.authenticated, isFalse);
      expect(empty.authoringMode, LessonAuthoringMode.none);
      expect(empty.teacherVerificationStatus, isNull);
      expect(empty.teacherAuthoringScopes, isEmpty);

      final legacyStaff = LessonAuthoringCapabilities.fromJson({
        'authenticated': true,
        'can_author': true,
        'roles': ['content_author'],
      });
      expect(legacyStaff.authoringMode, LessonAuthoringMode.staffAuthor);
      expect(legacyStaff.canAuthorContent, isTrue);

      // Increment 2C (D1): teacher authoring is NEVER inferred from a
      // missing mode — a legacy payload without explicit `authoring_mode`
      // fails closed for teachers.
      final legacyTeacher = LessonAuthoringCapabilities.fromJson({
        'authenticated': true,
        'is_teacher': true,
        'can_teacher_author': true,
      });
      expect(legacyTeacher.authoringMode, LessonAuthoringMode.none);
      expect(legacyTeacher.isTeacherAuthor, isFalse);
      expect(legacyTeacher.canAuthorContent, isFalse);
      expect(legacyTeacher.hasAnyAccess, isFalse);
    });

    test('unknown mode strings fall back to none', () {
      final caps = LessonAuthoringCapabilities.fromJson({
        'authenticated': true,
        'can_author': false,
        'can_teacher_author': false,
        'authoring_mode': 'super_teacher',
        'roles': [],
      });
      expect(caps.authoringMode, LessonAuthoringMode.none);
      expect(caps.canAuthorContent, isFalse);
    });
  });

  group(
    'LessonAuthoringCapabilities fail-closed parsing (Increment 2C, D1)',
    () {
      test(
        'explicit none + can_teacher_author=true yields no teacher authoring',
        () {
          final caps = LessonAuthoringCapabilities.fromJson({
            'authenticated': true,
            'can_author': false,
            'is_teacher': true,
            'is_verified_teacher': true,
            'teacher_verification_status': 'verified',
            'can_teacher_author': true,
            'authoring_mode': 'none',
            'teacher_authoring_scopes': [
              {'country_code': 'TZ', 'subject_id': 'sub-1'},
            ],
            'roles': ['teacher'],
          });
          expect(caps.authoringMode, LessonAuthoringMode.none);
          expect(caps.isTeacherAuthor, isFalse);
          expect(caps.canAuthorContent, isFalse);
          expect(caps.hasAnyAccess, isFalse);
        },
      );

      test('unknown mode + teacher flag yields no teacher authoring', () {
        final caps = LessonAuthoringCapabilities.fromJson({
          'authenticated': true,
          'can_author': false,
          'is_teacher': true,
          'is_verified_teacher': true,
          'can_teacher_author': true,
          'authoring_mode': 'super_teacher',
          'roles': [],
        });
        expect(caps.authoringMode, LessonAuthoringMode.none);
        expect(caps.canAuthorContent, isFalse);
        expect(caps.hasAnyAccess, isFalse);
      });

      test(
        'missing mode + verified teacher identity yields no teacher authoring',
        () {
          final caps = LessonAuthoringCapabilities.fromJson({
            'authenticated': true,
            'is_teacher': true,
            'is_verified_teacher': true,
            'teacher_verification_status': 'verified',
            'can_teacher_author': false,
            'roles': ['teacher'],
          });
          expect(caps.authoringMode, LessonAuthoringMode.none);
          expect(caps.canAuthorContent, isFalse);
          expect(caps.hasAnyAccess, isFalse);
        },
      );

      test(
        'teacher_author mode + can_teacher_author=false yields no authoring',
        () {
          final caps = LessonAuthoringCapabilities.fromJson({
            'authenticated': true,
            'can_author': false,
            'is_teacher': true,
            'is_verified_teacher': true,
            'teacher_verification_status': 'verified',
            'can_teacher_author': false,
            'authoring_mode': 'teacher_author',
            'roles': [],
          });
          expect(caps.authoringMode, LessonAuthoringMode.teacherAuthor);
          expect(caps.isTeacherAuthor, isTrue);
          expect(caps.canAuthorContent, isFalse);
          expect(caps.hasAnyAccess, isFalse);
        },
      );

      test(
        'teacher_author mode + can_teacher_author=true yields authoring',
        () {
          final caps = LessonAuthoringCapabilities.fromJson({
            'authenticated': true,
            'can_author': false,
            'is_teacher': true,
            'is_verified_teacher': true,
            'teacher_verification_status': 'verified',
            'can_teacher_author': true,
            'authoring_mode': 'teacher_author',
            'roles': [],
          });
          expect(caps.authoringMode, LessonAuthoringMode.teacherAuthor);
          expect(caps.canAuthorContent, isTrue);
          expect(caps.hasAnyAccess, isTrue);
        },
      );

      test(
        'legacy staff payload without mode still resolves staff authoring',
        () {
          final caps = LessonAuthoringCapabilities.fromJson({
            'authenticated': true,
            'can_author': true,
            'roles': ['content_author'],
          });
          expect(caps.authoringMode, LessonAuthoringMode.staffAuthor);
          expect(caps.canAuthorContent, isTrue);
          expect(caps.hasAnyAccess, isTrue);
        },
      );

      test(
        'explicit none + can_author=true stays none (mode is authoritative)',
        () {
          final caps = LessonAuthoringCapabilities.fromJson({
            'authenticated': true,
            'can_author': true,
            'can_teacher_author': true,
            'authoring_mode': 'none',
            'roles': ['content_author'],
          });
          expect(caps.authoringMode, LessonAuthoringMode.none);
          expect(caps.isStaffAuthor, isFalse);
          expect(caps.isTeacherAuthor, isFalse);
        },
      );
    },
  );

  group('LessonAuthoringRepository media path (Increment 2B)', () {
    test('teacher uploads use teachers/<session-uid>/ prefix', () {
      final path = LessonAuthoringRepository.buildMediaStoragePath(
        countryCode: 'TZ',
        mediaType: 'image',
        fileName: 'diagram.png',
        timestampMillis: 1700000000000,
        ownerUserId: 'uid-123',
        isTeacherAuthor: true,
      );
      expect(path, 'teachers/uid-123/1700000000000_diagram.png');
    });

    test('staff uploads keep the existing country/mediaType layout', () {
      final path = LessonAuthoringRepository.buildMediaStoragePath(
        countryCode: 'tz',
        mediaType: 'image',
        fileName: 'diagram.png',
        timestampMillis: 1700000000000,
        ownerUserId: 'uid-123',
        isTeacherAuthor: false,
      );
      expect(path, 'TZ/image/1700000000000_diagram.png');
    });

    test('teacher mode without a session uid falls back to staff layout', () {
      final path = LessonAuthoringRepository.buildMediaStoragePath(
        countryCode: 'TZ',
        mediaType: 'audio',
        fileName: 'clip.mp3',
        timestampMillis: 42,
        ownerUserId: null,
        isTeacherAuthor: true,
      );
      expect(path, 'TZ/audio/42_clip.mp3');
    });

    test('file names are sanitised in both layouts', () {
      final path = LessonAuthoringRepository.buildMediaStoragePath(
        countryCode: 'TZ',
        mediaType: 'image',
        fileName: 'my diagram (1).png',
        timestampMillis: 7,
        ownerUserId: 'uid-9',
        isTeacherAuthor: true,
      );
      expect(path, 'teachers/uid-9/7_my_diagram__1_.png');
    });
  });

  group('LessonAuthoringRepository upload/registration errors', () {
    HttpServer? server;
    SupabaseClient? client;
    final requests = <String>[];

    setUp(() async {
      requests.clear();
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server!.listen((request) async {
        final body = await utf8.decoder.bind(request).join();
        requests.add(
          '${request.method} ${request.uri.path}'
          '${request.uri.hasQuery ? '?${request.uri.query}' : ''} $body',
        );
        if (request.uri.path.contains('register_lesson_media_asset')) {
          request.response
            ..statusCode = HttpStatus.forbidden
            ..headers.contentType = ContentType.json
            ..write(
              jsonEncode({
                'code': '42501',
                'message': 'Lesson media registration is not authorized',
                'details': null,
                'hint': null,
              }),
            );
        } else if (request.method == 'POST' &&
            request.uri.path.contains('/object/')) {
          // Valid storage upload response: the client requires 'Key'.
          request.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..write(jsonEncode({'Key': 'lesson-media/TZ/image/test.png'}));
        } else if (request.method == 'DELETE') {
          request.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..write(jsonEncode({'deleted': []}));
        } else {
          request.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..write('{}');
        }
        await request.response.close();
      });
      client = SupabaseClient(
        'http://127.0.0.1:${server!.port}',
        'test-anon-key',
      );
    });

    tearDown(() async {
      client?.dispose();
      await server?.close(force: true);
    });

    test('registration failure propagates the original error and removes the '
        'exact uploaded object via signed DELETE', () async {
      final repo = LessonAuthoringRepository(client);
      await expectLater(
        repo.uploadAndRegisterMediaAsset(
          title: 'Test Image',
          countryCode: 'TZ',
          mediaType: 'image',
          fileBytes: Uint8List.fromList([1, 2, 3]),
          fileName: 'test.png',
        ),
        // The ORIGINAL registration error (42501 Postgrest) must surface —
        // cleanup must never mask it.
        throwsA(
          isA<PostgrestException>().having((e) => e.code, 'code', '42501'),
        ),
      );
      expect(
        requests.any((r) => r.contains('register_lesson_media_asset')),
        isTrue,
      );
      // Exact cleanup verification (Increment 2C): the failed-registration
      // cleanup must issue an HTTP DELETE against the SAME bucket and the
      // EXACT object path that was uploaded (staff layout
      // <country>/image/<timestamp>_<fileName>), carrying the signed token.
      final deleteRequests = requests
          .where((r) => r.startsWith('DELETE '))
          .toList();
      expect(
        deleteRequests.length,
        1,
        reason: 'exactly one cleanup DELETE expected: $requests',
      );
      final deleteRequest = deleteRequests.single;
      // Supabase Storage remove = DELETE /storage/v1/object/<bucket>
      // with body {"prefixes": ["<exact object path>"]}.
      expect(
        deleteRequest,
        startsWith('DELETE /storage/v1/object/lesson-media '),
        reason: 'cleanup must DELETE from the lesson-media bucket',
      );
      expect(
        deleteRequest,
        matches(RegExp(r'\{"prefixes":\["TZ/image/\d+_test\.png"\]\}')),
        reason: 'cleanup must remove the exact uploaded object path',
      );
      // The upload itself is a POST to a lesson-media object path.
      expect(
        requests.any(
          (r) =>
              r.startsWith('POST ') &&
              r.contains('/storage/v1/object/lesson-media/TZ/image/'),
        ),
        isTrue,
        reason: 'storage upload POST expected: $requests',
      );
    });

    test('unsupported extension is rejected before any network call', () async {
      final repo = LessonAuthoringRepository(client);
      await expectLater(
        repo.uploadAndRegisterMediaAsset(
          title: 'Bad File',
          countryCode: 'TZ',
          mediaType: 'image',
          fileBytes: Uint8List.fromList([1]),
          fileName: 'evil.exe',
        ),
        throwsA(isA<ArgumentError>()),
      );
      expect(requests, isEmpty);
    });

    test('missing client throws StateError (session/config guard)', () async {
      final repo = LessonAuthoringRepository(null);
      await expectLater(
        repo.uploadAndRegisterMediaAsset(
          title: 'No Client',
          countryCode: 'TZ',
          mediaType: 'image',
          externalFileUrl: 'lesson-media/TZ/image/x.png',
        ),
        throwsA(isA<StateError>()),
      );
    });
  });

  group('LessonAuthoringRepository.getCapabilities (Increment 3C.1)', () {
    HttpServer? server;
    SupabaseClient? client;
    final requests = <String>[];
    var rpcMode = 'ok'; // ok | error500 | array

    setUp(() async {
      requests.clear();
      rpcMode = 'ok';
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server!.listen((request) async {
        final body = await utf8.decoder.bind(request).join();
        requests.add('${request.method} ${request.uri.path} $body');
        if (request.uri.path == '/auth/v1/token') {
          request.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..write(jsonEncode(_sessionPayload()));
        } else if (request.uri.path ==
            '/rest/v1/rpc/get_lesson_authoring_capabilities') {
          if (rpcMode == 'error500') {
            request.response
              ..statusCode = HttpStatus.internalServerError
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode({
                  'code': 'PGRST000',
                  'message': 'capabilities rpc boom',
                  'details': null,
                  'hint': null,
                }),
              );
          } else if (rpcMode == 'array') {
            request.response
              ..statusCode = HttpStatus.ok
              ..headers.contentType = ContentType.json
              ..write(jsonEncode(<dynamic>[]));
          } else {
            request.response
              ..statusCode = HttpStatus.ok
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode({
                  'authenticated': true,
                  'can_author': false,
                  'is_teacher': true,
                  'is_verified_teacher': true,
                  'teacher_verification_status': 'verified',
                  'can_teacher_author': true,
                  'authoring_mode': 'teacher_author',
                  'teacher_authoring_scopes': [
                    {'country_code': 'TZ', 'subject_id': 'sub-1'},
                  ],
                  'roles': <String>[],
                }),
              );
          }
        } else {
          request.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..write('{}');
        }
        await request.response.close();
      });
      client = SupabaseClient(
        'http://127.0.0.1:${server!.port}',
        'test-anon-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
    });

    tearDown(() async {
      client?.dispose();
      await server?.close(force: true);
    });

    test(
      'missing client throws StateError (fail-closed, not a silent denial)',
      () async {
        final repo = LessonAuthoringRepository(null);
        await expectLater(
          repo.getCapabilities(countryCode: 'TZ'),
          throwsA(isA<StateError>()),
        );
      },
    );

    test(
      'signed out returns empty capabilities without issuing the RPC',
      () async {
        final repo = LessonAuthoringRepository(client);
        final caps = await repo.getCapabilities(countryCode: 'TZ');
        expect(caps.authenticated, isFalse);
        expect(caps.hasAnyAccess, isFalse);
        expect(
          requests.where((r) => r.contains('get_authoring_capabilities')),
          isEmpty,
        );
      },
    );

    test(
      'signed in + RPC 500 propagates the error (not converted to denial)',
      () async {
        rpcMode = 'error500';
        await client!.auth.signInWithPassword(
          email: 'teacher@example.com',
          password: 'Password123!',
        );
        final repo = LessonAuthoringRepository(client);
        await expectLater(
          repo.getCapabilities(countryCode: 'TZ'),
          throwsA(isA<PostgrestException>()),
        );
      },
    );

    test('signed in + non-map JSON throws StateError', () async {
      rpcMode = 'array';
      await client!.auth.signInWithPassword(
        email: 'teacher@example.com',
        password: 'Password123!',
      );
      final repo = LessonAuthoringRepository(client);
      await expectLater(
        repo.getCapabilities(countryCode: 'TZ'),
        throwsA(isA<StateError>()),
      );
    });

    test('signed in + valid payload parses teacher capabilities', () async {
      await client!.auth.signInWithPassword(
        email: 'teacher@example.com',
        password: 'Password123!',
      );
      final repo = LessonAuthoringRepository(client);
      final caps = await repo.getCapabilities(countryCode: 'TZ');
      expect(caps.authenticated, isTrue);
      expect(caps.teacherVerified, isTrue);
      expect(caps.canTeacherAuthor, isTrue);
      expect(caps.authoringMode, LessonAuthoringMode.teacherAuthor);
      expect(caps.canAuthorContent, isTrue);
    });
  });

  group(
    'LessonAuthoringRepository local recovery drafts (Increment 3C.1)',
    () {
      late Map<String, String> backingStore;
      String? currentUserId;

      LessonAuthoringRepository repo() => LessonAuthoringRepository(
        null,
        recoveryStore: _InMemoryRecoveryStore(backingStore),
        currentUserIdProvider: () => currentUserId,
      );

      setUp(() {
        backingStore = <String, String>{};
        currentUserId = 'user-a';
      });

      test('draft is stored under a key scoped to the session user', () async {
        await repo().saveLocalRecoveryDraft('lesson-1', {'title': 'Draft A'});
        expect(backingStore.keys, hasLength(1));
        expect(
          backingStore.keys.single,
          'learntz_lesson_draft_user-a_lesson-1',
        );
        expect(await repo().loadLocalRecoveryDraft('lesson-1'), {
          'title': 'Draft A',
        });
      });

      test('a different user cannot read the saved draft', () async {
        await repo().saveLocalRecoveryDraft('lesson-1', {'title': 'Draft A'});
        currentUserId = 'user-b';
        expect(await repo().loadLocalRecoveryDraft('lesson-1'), isNull);
      });

      test('signed-out save is a no-op and load returns null', () async {
        currentUserId = null;
        await repo().saveLocalRecoveryDraft('lesson-1', {'title': 'Draft'});
        expect(backingStore, isEmpty);
        expect(await repo().loadLocalRecoveryDraft('lesson-1'), isNull);
      });

      test('clear removes only the current user draft', () async {
        await repo().saveLocalRecoveryDraft('lesson-1', {'title': 'Draft A'});
        // Another user's draft under the same logical key must survive.
        backingStore['learntz_lesson_draft_user-b_lesson-1'] = jsonEncode({
          'title': 'Draft B',
        });

        await repo().clearLocalRecoveryDraft('lesson-1');

        expect(backingStore.keys, hasLength(1));
        expect(
          backingStore.keys.single,
          'learntz_lesson_draft_user-b_lesson-1',
        );
        currentUserId = 'user-b';
        expect(await repo().loadLocalRecoveryDraft('lesson-1'), {
          'title': 'Draft B',
        });
        currentUserId = 'user-a';
        expect(await repo().loadLocalRecoveryDraft('lesson-1'), isNull);
      });
    },
  );
}

/// In-memory [LocalRecoveryStore] fake keyed by raw storage keys, so tests
/// can verify the repository's per-user key scoping directly.
class _InMemoryRecoveryStore implements LocalRecoveryStore {
  _InMemoryRecoveryStore(this._backing);

  final Map<String, String> _backing;

  @override
  Future<void> save(String key, String value) async {
    _backing[key] = value;
  }

  @override
  Future<String?> load(String key) async => _backing[key];

  @override
  Future<void> delete(String key) async {
    _backing.remove(key);
  }
}
