import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:learntz/core/auth/auth_repository.dart';
import 'package:learntz/features/teachers/teacher_models.dart';
import 'package:learntz/features/teachers/teacher_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _baseUrl = 'http://127.0.0.1:9';
const _anonKey = 'test-anon-key';
const _userId = '00000000-0000-4000-8000-000000000001';
const _bucket = teacherVerificationBucket;
const _accessToken =
    'eyJhbGciOiJub25lIiwidHlwIjoiSldUIn0.'
    'eyJzdWIiOiIwMDAwMDAwMC0wMDAwLTQwMDAtODAwMC0wMDAwMDAwMDAwMDEiLCJhdWQiOiJhdXRoZW50aWNhdGVkIiwicm9sZSI6ImF1dGhlbnRpY2F0ZWQiLCJleHAiOjQxMDI0NDQ4MDAsImlhdCI6MTcwNDA2NzIwMH0.'
    'testsignature';

typedef _Responder =
    FutureOr<http.StreamedResponse> Function(_RecordedRequest request);

class _RecordedRequest {
  const _RecordedRequest({
    required this.method,
    required this.url,
    required this.headers,
    required this.bodyBytes,
  });

  final String method;
  final Uri url;
  final Map<String, String> headers;
  final Uint8List bodyBytes;

  String get body => utf8.decode(bodyBytes, allowMalformed: true);
  Map<String, dynamic> get jsonBody => jsonDecode(body) as Map<String, dynamic>;
}

class _RecordingHttpClient extends http.BaseClient {
  _RecordingHttpClient(this.responder);

  final _Responder responder;
  final List<_RecordedRequest> requests = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final bytes = Uint8List.fromList(
      await request.finalize().expand((chunk) => chunk).toList(),
    );
    final recorded = _RecordedRequest(
      method: request.method,
      url: request.url,
      headers: {
        for (final entry in request.headers.entries)
          entry.key.toLowerCase(): entry.value,
      },
      bodyBytes: Uint8List.fromList(bytes),
    );
    requests.add(recorded);
    final response = await responder(recorded);
    // PostgREST dereferences response.request; attach the originating
    // request when the responder did not already provide one.
    return response.request == null
        ? http.StreamedResponse(
            response.stream,
            response.statusCode,
            contentLength: response.contentLength,
            request: request,
            headers: response.headers,
            reasonPhrase: response.reasonPhrase,
          )
        : response;
  }
}

http.StreamedResponse _jsonResponse(
  int statusCode,
  Object? body, {
  Map<String, String> headers = const {},
  http.BaseRequest? request,
}) {
  // A pre-encoded string body is sent verbatim (e.g. the literal `null`
  // PostgREST returns for an SQL NULL RPC result); anything else is encoded.
  final encoded = body is String ? body : jsonEncode(body);
  return http.StreamedResponse(
    Stream<List<int>>.value(utf8.encode(encoded)),
    statusCode,
    headers: {'content-type': 'application/json', ...headers},
    request: request,
  );
}

Map<String, dynamic> _rpcSuccessBody() => {
  'id': 'app-1',
  'status': 'submitted',
  'decision_reason': null,
  'decided_at': null,
  'created_at': '2026-05-01T00:00:00.000Z',
};

Future<
  ({
    SupabaseClient client,
    TeacherRepository repository,
    _RecordingHttpClient httpClient,
  })
>
_createSignedInRepository(_Responder responder) async {
  final httpClient = _RecordingHttpClient(responder);
  final client = SupabaseClient(
    _baseUrl,
    _anonKey,
    authOptions: const AuthClientOptions(autoRefreshToken: false),
    postgrestOptions: const PostgrestClientOptions(retryEnabled: false),
    storageOptions: const StorageClientOptions(retryAttempts: 0),
    httpClient: httpClient,
  );
  await client.auth.setInitialSession(
    jsonEncode({
      'access_token': _accessToken,
      'token_type': 'bearer',
      'expires_in': 3600,
      'refresh_token': 'test-refresh-token',
      'user': {
        'id': _userId,
        'aud': 'authenticated',
        'role': 'authenticated',
        'email': 'teacher@example.com',
        'app_metadata': {'provider': 'email'},
        'user_metadata': <String, dynamic>{},
        'created_at': '2026-01-01T00:00:00.000Z',
        'updated_at': '2026-01-01T00:00:00.000Z',
      },
    }),
  );
  return (
    client: client,
    repository: TeacherRepository(client),
    httpClient: httpClient,
  );
}

void main() {
  group('TeacherRepository verification evidence', () {
    test('upload posts bytes to the signed-in teacher folder', () async {
      final created = await _createSignedInRepository((request) {
        return _jsonResponse(200, {
          'Key': request.url.path.replaceFirst('/storage/v1/object/', ''),
        });
      });
      final httpClient = created.httpClient;
      addTearDown(created.client.dispose);

      final path = await created.repository.uploadVerificationEvidence(
        bytes: Uint8List.fromList([10, 20, 30]),
        fileName: 'My Certificate.pdf',
        contentType: 'application/pdf',
        now: DateTime.fromMillisecondsSinceEpoch(1700000000000, isUtc: true),
        sequence: 2,
      );

      const expectedPath =
          'teachers/$_userId/1700000000000-2-My_Certificate.pdf';
      expect(path, expectedPath);
      expect(httpClient.requests, hasLength(1));
      final request = httpClient.requests.single;
      expect(request.method, 'POST');
      expect(request.url.path, '/storage/v1/object/$_bucket/$expectedPath');
      expect(request.headers['x-upsert'], 'false');
      expect(request.headers['apikey'], _anonKey);
      expect(
        request.headers['authorization'],
        anyOf('Bearer $_anonKey', 'Bearer $_accessToken'),
      );
      expect(request.body, contains('application/pdf'));
      expect(request.bodyBytes, containsAll(<int>[10, 20, 30]));
    });

    test(
      'composed submit uploads sequentially, trims notes, calls RPC once',
      () async {
        final created = await _createSignedInRepository((request) {
          if (request.url.path.contains('/storage/v1/object/')) {
            return _jsonResponse(200, {
              'Key': request.url.path.replaceFirst(
                '/storage/v1/object/$_bucket/',
                '',
              ),
            });
          }
          if (request.url.path.endsWith(
            '/rest/v1/rpc/submit_teacher_verification_application',
          )) {
            return _jsonResponse(201, _rpcSuccessBody());
          }
          throw StateError('Unexpected request: ${request.url}');
        });
        final httpClient = created.httpClient;
        addTearDown(created.client.dispose);

        final application = await created.repository
            .submitVerificationApplicationWithUploads(
              evidence: [
                (
                  bytes: Uint8List.fromList([1, 2, 3]),
                  fileName: 'certificate.pdf',
                  contentType: 'application/pdf',
                ),
                (
                  bytes: Uint8List.fromList([4, 5, 6]),
                  fileName: 'photo.jpg',
                  contentType: 'image/jpeg',
                ),
              ],
              evidenceNotes: '  Please review my documents.  ',
            );

        expect(application.id, 'app-1');
        expect(application.status, TeacherApplicationStatus.submitted);
        expect(httpClient.requests, hasLength(3));
        expect(
          httpClient.requests[0].url.path,
          contains('/storage/v1/object/$_bucket/teachers/$_userId/'),
        );
        expect(httpClient.requests[0].url.path, endsWith('-0-certificate.pdf'));
        expect(httpClient.requests[1].url.path, endsWith('-1-photo.jpg'));
        final rpc = httpClient.requests[2];
        expect(rpc.method, 'POST');
        expect(rpc.headers['authorization'], 'Bearer $_accessToken');
        expect(
          rpc.url.path,
          '/rest/v1/rpc/submit_teacher_verification_application',
        );
        final params = rpc.jsonBody;
        expect(params['p_evidence_notes'], 'Please review my documents.');
        final paths = params['p_evidence_storage_paths'] as List<dynamic>;
        expect(paths, hasLength(2));
        expect(paths[0], contains('/$_userId/'));
        expect(paths[0], contains('-0-certificate.pdf'));
        expect(paths[1], contains('-1-photo.jpg'));
        expect(httpClient.requests.where((r) => r.method == 'DELETE'), isEmpty);
      },
    );

    test(
      'RPC failure deletes uploads and rethrows PostgrestException',
      () async {
        final created = await _createSignedInRepository((request) {
          if (request.method == 'DELETE') {
            return _jsonResponse(200, <dynamic>[]);
          }
          if (request.url.path.contains('/storage/v1/object/')) {
            return _jsonResponse(200, {
              'Key': request.url.path.replaceFirst(
                '/storage/v1/object/$_bucket/',
                '',
              ),
            });
          }
          return _jsonResponse(400, {
            'code': '42501',
            'message': 'RPC rejected the application',
            'details': null,
            'hint': null,
          });
        });
        addTearDown(created.client.dispose);

        await expectLater(
          created.repository.submitVerificationApplicationWithUploads(
            evidence: [
              (
                bytes: Uint8List.fromList([1]),
                fileName: 'certificate.pdf',
                contentType: 'application/pdf',
              ),
              (
                bytes: Uint8List.fromList([2]),
                fileName: 'photo.jpg',
                contentType: 'image/jpeg',
              ),
            ],
          ),
          throwsA(
            isA<PostgrestException>().having(
              (e) => e.message,
              'message',
              contains('RPC rejected'),
            ),
          ),
        );

        final httpClient = created.httpClient;
        expect(httpClient.requests, hasLength(4));
        expect(httpClient.requests[2].method, 'POST');
        expect(
          httpClient.requests[2].url.path,
          '/rest/v1/rpc/submit_teacher_verification_application',
        );
        final submittedPaths =
            httpClient.requests[2].jsonBody['p_evidence_storage_paths']
                as List<dynamic>;
        final delete = httpClient.requests[3];
        expect(delete.method, 'DELETE');
        expect(delete.url.path, '/storage/v1/object/$_bucket');
        expect(delete.jsonBody['prefixes'], submittedPaths);
      },
    );

    test('second upload failure cleans first upload and skips RPC', () async {
      var uploadAttempts = 0;
      final created = await _createSignedInRepository((request) {
        if (request.method == 'DELETE') {
          return _jsonResponse(200, <dynamic>[]);
        }
        uploadAttempts++;
        if (uploadAttempts == 1) {
          return _jsonResponse(200, {
            'Key': request.url.path.replaceFirst(
              '/storage/v1/object/$_bucket/',
              '',
            ),
          });
        }
        return _jsonResponse(500, {
          'message': 'storage unavailable',
          'error': 'InternalError',
          'statusCode': '500',
        });
      });
      addTearDown(created.client.dispose);

      await expectLater(
        created.repository.submitVerificationApplicationWithUploads(
          evidence: [
            (
              bytes: Uint8List.fromList([1]),
              fileName: 'certificate.pdf',
              contentType: 'application/pdf',
            ),
            (
              bytes: Uint8List.fromList([2]),
              fileName: 'photo.jpg',
              contentType: 'image/jpeg',
            ),
          ],
        ),
        throwsA(isA<StorageException>()),
      );

      final httpClient = created.httpClient;
      expect(httpClient.requests, hasLength(3));
      expect(
        httpClient.requests.where((r) => r.url.path.contains('/rpc/')),
        isEmpty,
      );
      final firstPath = httpClient.requests[0].url.path.replaceFirst(
        '/storage/v1/object/$_bucket/',
        '',
      );
      final delete = httpClient.requests[2];
      expect(delete.method, 'DELETE');
      expect(delete.jsonBody['prefixes'], [firstPath]);
    });

    test('deleteVerificationEvidence swallows storage failures', () async {
      final created = await _createSignedInRepository(
        (_) => _jsonResponse(500, {'message': 'delete failed'}),
      );
      addTearDown(created.client.dispose);

      await expectLater(
        created.repository.deleteVerificationEvidence(['teachers/x/y.pdf']),
        completes,
      );
      expect(created.httpClient.requests.single.method, 'DELETE');
      expect(created.httpClient.requests.single.jsonBody['prefixes'], [
        'teachers/x/y.pdf',
      ]);
    });

    test(
      'getMyTeacherAccessApplication maps JSON null to null (never applied)',
      () async {
        final created = await _createSignedInRepository((request) {
          expect(
            request.url.path,
            '/rest/v1/rpc/get_my_teacher_access_application',
          );
          return _jsonResponse(200, 'null');
        });
        addTearDown(created.client.dispose);
        await expectLater(
          created.repository.getMyTeacherAccessApplication(),
          completion(isNull),
        );
      },
    );

    test(
      'getMyTeacherAccessApplication maps an all-null composite to null',
      () async {
        // Older servers returned an all-null composite object instead of
        // SQL NULL for "never applied"; it must not crash the parse.
        final created = await _createSignedInRepository((request) {
          return _jsonResponse(200, {
            'id': null,
            'applicant_user_id': null,
            'country_code': null,
            'education_system_id': null,
            'curriculum_id': null,
            'education_level_id': null,
            'grade_id': null,
            'subject_id': null,
            'school_id': null,
            'professional_title': null,
            'qualification_summary': null,
            'statement': null,
            'status': null,
            'reviewed_by': null,
            'review_reason': null,
            'reviewed_at': null,
            'created_at': null,
            'updated_at': null,
          });
        });
        addTearDown(created.client.dispose);
        await expectLater(
          created.repository.getMyTeacherAccessApplication(),
          completion(isNull),
        );
      },
    );

    test('getMyTeacherAccessApplication parses a full row', () async {
      final created = await _createSignedInRepository((request) {
        return _jsonResponse(200, {
          'id': 'app-9',
          'applicant_user_id': _userId,
          'country_code': 'TZ',
          'education_system_id': 'sys-1',
          'curriculum_id': 'cur-1',
          'education_level_id': 'lvl-1',
          'grade_id': null,
          'subject_id': 'sub-2',
          'school_id': null,
          'professional_title': 'English Teacher',
          'qualification_summary': null,
          'statement': 'I teach.',
          'status': 'under_review',
          'reviewed_by': null,
          'review_reason': null,
          'reviewed_at': null,
          'created_at': '2026-12-01T08:00:00.000Z',
          'updated_at': '2026-12-02T08:00:00.000Z',
        });
      });
      addTearDown(created.client.dispose);
      final app = await created.repository.getMyTeacherAccessApplication();
      expect(app, isNotNull);
      expect(app!.id, 'app-9');
      expect(app.status, TeacherAccessApplicationStatus.underReview);
      expect(app.subjectId, 'sub-2');
    });

    test('upload without a signed-in user throws before HTTP', () async {
      final httpClient = _RecordingHttpClient(
        (_) => throw StateError('must not be called'),
      );
      final client = SupabaseClient(
        _baseUrl,
        _anonKey,
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        postgrestOptions: const PostgrestClientOptions(retryEnabled: false),
        storageOptions: const StorageClientOptions(retryAttempts: 0),
        httpClient: httpClient,
      );
      addTearDown(client.dispose);

      await expectLater(
        TeacherRepository(client).uploadVerificationEvidence(
          bytes: Uint8List.fromList([1]),
          fileName: 'certificate.pdf',
          contentType: 'application/pdf',
        ),
        throwsA(isA<NotSignedInException>()),
      );
      expect(httpClient.requests, isEmpty);
    });
  });
}
