import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:learntz/core/auth/auth_repository.dart';
import 'package:learntz/features/admin/teacher_verification_admin_repository.dart';
import 'package:learntz/features/teachers/teacher_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _baseUrl = 'http://127.0.0.1:9';
const _anonKey = 'test-anon-key';
const _adminId = '00000000-0000-4000-8000-0000000000a1';
const _accessToken =
    'eyJhbGciOiJub25lIiwidHlwIjoiSldUIn0.'
    'eyJzdWIiOiIwMDAwMDAwMC0wMDAwLTQwMDAtODAwMC0wMDAwMDAwMDAwYTEiLCJhdWQiOiJhdXRoZW50aWNhdGVkIiwicm9sZSI6ImF1dGhlbnRpY2F0ZWQiLCJleHAiOjQxMDI0NDQ4MDAsImlhdCI6MTcwNDA2NzIwMH0.'
    'testsignature';

typedef _Responder =
    FutureOr<http.StreamedResponse> Function(_RecordedRequest request);

class _RecordedRequest {
  const _RecordedRequest({
    required this.method,
    required this.url,
    required this.bodyBytes,
  });

  final String method;
  final Uri url;
  final Uint8List bodyBytes;

  Map<String, dynamic> get jsonBody =>
      jsonDecode(utf8.decode(bodyBytes)) as Map<String, dynamic>;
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
      bodyBytes: Uint8List.fromList(bytes),
    );
    requests.add(recorded);
    final response = await responder(recorded);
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

http.StreamedResponse _jsonResponse(int statusCode, Object? body) {
  final encoded = body == null ? '' : jsonEncode(body);
  return http.StreamedResponse(
    Stream.value(utf8.encode(encoded)),
    statusCode,
    headers: {'content-type': 'application/json'},
  );
}

Future<
  ({
    SupabaseClient client,
    TeacherVerificationAdminRepository repository,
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
        'id': _adminId,
        'aud': 'authenticated',
        'role': 'authenticated',
        'email': 'admin@example.com',
        'app_metadata': {'provider': 'email'},
        'user_metadata': <String, dynamic>{},
        'created_at': '2026-01-01T00:00:00.000Z',
        'updated_at': '2026-01-01T00:00:00.000Z',
      },
    }),
  );
  return (
    client: client,
    repository: TeacherVerificationAdminRepository(client),
    httpClient: httpClient,
  );
}

Map<String, dynamic> _listRow() => {
  'id': 'app-1',
  'teacher_user_id': 'teacher-1',
  'teacher_full_name': 'Amina Juma',
  'country_code': 'TZ',
  'status': 'submitted',
  'prior_verification_status': 'unverified',
  'evidence_storage_paths': ['teachers/teacher-1/a.pdf'],
  'evidence_document_count': 1,
  'evidence_notes': null,
  'reviewed_by': null,
  'decision_reason': null,
  'decided_at': null,
  'created_at': '2026-06-01T10:00:00.000Z',
  'updated_at': '2026-06-01T10:00:00.000Z',
};

void main() {
  group('TeacherVerificationAdminRepository', () {
    test('listApplications posts filters to the list RPC', () async {
      final created = await _createSignedInRepository(
        (_) => _jsonResponse(200, [_listRow()]),
      );
      addTearDown(created.client.dispose);

      final items = await created.repository.listApplications(
        countryCode: 'tz',
        status: TeacherApplicationStatus.submitted,
        search: '  amina ',
        limit: 20,
        offset: 40,
      );

      expect(items, hasLength(1));
      expect(items.single.teacherFullName, 'Amina Juma');
      expect(items.single.evidenceDocumentCount, 1);
      final request = created.httpClient.requests.single;
      expect(
        request.url.path,
        '/rest/v1/rpc/list_teacher_verification_applications',
      );
      final params = request.jsonBody;
      expect(params['p_country_code'], 'TZ');
      expect(params['p_status'], 'submitted');
      expect(params['p_search'], 'amina');
      expect(params['p_limit'], 20);
      expect(params['p_offset'], 40);
    });

    test('listApplications blanks become null filters', () async {
      final created = await _createSignedInRepository(
        (_) => _jsonResponse(200, const <dynamic>[]),
      );
      addTearDown(created.client.dispose);

      await created.repository.listApplications(countryCode: '  ', search: '');
      final params = created.httpClient.requests.single.jsonBody;
      expect(params['p_country_code'], isNull);
      expect(params['p_status'], isNull);
      expect(params['p_search'], isNull);
    });

    test('getStats parses counters', () async {
      final created = await _createSignedInRepository(
        (_) => _jsonResponse(200, {
          'total': 12,
          'submitted': 3,
          'under_review': 2,
          'approved': 5,
          'rejected': 1,
          'withdrawn': 1,
          'pending_review': 5,
        }),
      );
      addTearDown(created.client.dispose);

      final stats = await created.repository.getStats(countryCode: 'KE');
      expect(stats['submitted'], 3);
      expect(stats['under_review'], 2);
      expect(stats['approved'], 5);
      final params = created.httpClient.requests.single.jsonBody;
      expect(params['p_country_code'], 'KE');
    });

    test(
      'reviewApplication rejects unsupported decisions client-side',
      () async {
        final created = await _createSignedInRepository(
          (_) => throw StateError('must not be called'),
        );
        addTearDown(created.client.dispose);

        await expectLater(
          created.repository.reviewApplication(
            applicationId: 'app-1',
            decision: 'returned_for_correction',
          ),
          throwsA(isA<ArgumentError>()),
        );
        expect(created.httpClient.requests, isEmpty);
      },
    );

    test('reviewApplication trims reason and posts decision', () async {
      final created = await _createSignedInRepository(
        (_) => _jsonResponse(200, {
          ..._listRow(),
          'status': 'approved',
          'decision_reason': 'Verified documents',
          'decided_at': '2026-06-02T09:00:00.000Z',
          'reviewed_by': _adminId,
        }),
      );
      addTearDown(created.client.dispose);

      final result = await created.repository.reviewApplication(
        applicationId: 'app-1',
        decision: 'approved',
        reason: '  Verified documents  ',
      );

      expect(result.status, TeacherApplicationStatus.approved);
      expect(result.decisionReason, 'Verified documents');
      final request = created.httpClient.requests.single;
      expect(
        request.url.path,
        '/rest/v1/rpc/review_teacher_verification_application',
      );
      final params = request.jsonBody;
      expect(params['p_application_id'], 'app-1');
      expect(params['p_decision'], 'approved');
      expect(params['p_decision_reason'], 'Verified documents');
    });

    test('signed-out repository throws before HTTP', () async {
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
        TeacherVerificationAdminRepository(client).listApplications(),
        throwsA(isA<NotSignedInException>()),
      );
      expect(httpClient.requests, isEmpty);
    });

    test('getDetail maps nested payload', () async {
      final created = await _createSignedInRepository(
        (_) => _jsonResponse(200, {
          'application': {
            'id': 'app-1',
            'teacher_user_id': 'teacher-1',
            'status': 'submitted',
            'prior_verification_status': 'unverified',
            'evidence_storage_paths': ['teachers/teacher-1/cert.pdf'],
            'evidence_notes': 'Degree enclosed',
            'reviewed_by': null,
            'decision_reason': null,
            'decided_at': null,
            'created_at': '2026-06-01T10:00:00.000Z',
            'updated_at': '2026-06-01T10:00:00.000Z',
          },
          'teacher': {
            'user_id': 'teacher-1',
            'full_name': 'Amina Juma',
            'country_code': 'TZ',
            'country_name': 'Tanzania',
            'education_system_id': 'sys1',
            'education_system_name': 'Tanzania System',
            'school_id': 'sch1',
            'school_name': 'Azania Secondary',
            'professional_title': 'Mathematics Teacher',
            'qualification_summary': 'BSc Mathematics',
            'verification_status': 'pending',
          },
          'evidence_documents': ['teachers/teacher-1/cert.pdf'],
          'evidence_notes': 'Degree enclosed',
          'specialisations': [
            {
              'id': 's1',
              'teacher_user_id': 'teacher-1',
              'country_code': 'TZ',
              'education_system_id': 'sys1',
              'curriculum_id': 'c1',
              'curriculum_name': 'NECTA',
              'education_level_id': 'l1',
              'education_level_name': 'Secondary',
              'grade_id': 'g1',
              'grade_name': 'Form 2',
              'subject_id': 'sub1',
              'subject_name': 'Mathematics',
              'is_active': true,
            },
          ],
          'previous_decisions': [
            {
              'id': 'app-0',
              'teacher_user_id': 'teacher-1',
              'status': 'rejected',
              'prior_verification_status': 'unverified',
              'decision_reason': 'Blurry scan',
              'decided_at': '2026-05-01T09:00:00.000Z',
              'created_at': '2026-04-28T10:00:00.000Z',
              'evidence_storage_paths': <String>[],
            },
          ],
        }),
      );
      addTearDown(created.client.dispose);

      final detail = await created.repository.getDetail('app-1');
      expect(detail.teacher.fullName, 'Amina Juma');
      expect(detail.teacher.countryName, 'Tanzania');
      expect(detail.teacher.schoolName, 'Azania Secondary');
      expect(detail.evidenceDocuments, hasLength(1));
      expect(detail.evidenceDocuments.single.fileName, 'cert.pdf');
      expect(
        detail.specialisations.single.summary,
        'NECTA · Secondary · Form 2 · Mathematics',
      );
      expect(detail.previousDecisions, hasLength(1));
      expect(detail.previousDecisions.single.decisionReason, 'Blurry scan');
      expect(detail.evidenceNotes, 'Degree enclosed');
    });

    test('listAudit parses entries', () async {
      final created = await _createSignedInRepository(
        (_) => _jsonResponse(200, [
          {
            'id': '00000000-0000-0000-0000-0000000007a1',
            'actor_user_id': 'admin-1',
            'actor_full_name': 'Jane Reviewer',
            'target_user_id': 'teacher-1',
            'action': 'teacher.verification_approved',
            'details': {'decision_reason': 'Complete documents'},
            'created_at': '2026-06-03T08:30:00.000Z',
          },
        ]),
      );
      addTearDown(created.client.dispose);

      final entries = await created.repository.listAudit('app-1');
      expect(entries, hasLength(1));
      expect(entries.single.actorFullName, 'Jane Reviewer');
      expect(entries.single.decisionReason, 'Complete documents');
    });

    test('createEvidenceSignedUrl hits the sign endpoint', () async {
      final created = await _createSignedInRepository(
        (_) => _jsonResponse(200, {
          'signedURL':
              '/storage/v1/object/sign/bucket/teachers/t1/a.pdf?token=x',
        }),
      );
      addTearDown(created.client.dispose);

      final url = await created.repository.createEvidenceSignedUrl(
        'teachers/teacher-1/a.pdf',
      );
      expect(url, contains('/object/sign/'));
      expect(
        created.httpClient.requests.single.url.path,
        contains('/storage/v1/object/sign/'),
      );
    });
  });
}
