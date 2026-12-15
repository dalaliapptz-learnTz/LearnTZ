import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:learntz/core/auth/auth_repository.dart';
import 'package:learntz/features/admin/teacher_access_admin_repository.dart';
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
    TeacherAccessAdminRepository repository,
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
    repository: TeacherAccessAdminRepository(client),
    httpClient: httpClient,
  );
}

Map<String, dynamic> _listRow() => {
  'id': 'app-1',
  'applicant_user_id': 'applicant-1',
  'applicant_full_name': 'Amina Juma',
  'country_code': 'TZ',
  'education_system_id': 'sys-1',
  'education_system_name': 'Tanzania System',
  'curriculum_id': 'cur-1',
  'curriculum_name': 'National Curriculum',
  'education_level_id': 'lvl-1',
  'education_level_name': 'Primary',
  'grade_id': null,
  'grade_name': null,
  'subject_id': 'sub-1',
  'subject_name': 'Mathematics',
  'second_subject_id': 'sub-2',
  'second_subject_name': 'Science',
  'school_id': 'sch-1',
  'school_name': 'Azania Primary',
  'professional_title': 'Mathematics Teacher',
  'qualification_summary': 'BEd Mathematics',
  'statement': 'I teach mathematics.',
  'cv_storage_path': 'teachers/applicant-1/1710000000000-0-amina-cv.pdf',
  'cv_file_name': 'amina-cv.pdf',
  'status': 'submitted',
  'reviewed_by': null,
  'review_reason': null,
  'reviewed_at': null,
  'created_at': '2026-06-01T10:00:00.000Z',
  'updated_at': '2026-06-01T10:00:00.000Z',
};

Map<String, dynamic> _reviewRow() => {
  'id': 'app-1',
  'applicant_user_id': 'applicant-1',
  'country_code': 'TZ',
  'education_system_id': 'sys-1',
  'curriculum_id': 'cur-1',
  'education_level_id': 'lvl-1',
  'grade_id': null,
  'subject_id': 'sub-1',
  'second_subject_id': null,
  'school_id': null,
  'professional_title': null,
  'qualification_summary': null,
  'statement': null,
  'cv_storage_path': null,
  'status': 'approved',
  'reviewed_by': _adminId,
  'review_reason': 'Complete application',
  'reviewed_at': '2026-06-02T09:00:00.000Z',
  'created_at': '2026-06-01T10:00:00.000Z',
  'updated_at': '2026-06-02T09:00:00.000Z',
};

void main() {
  group('TeacherAccessAdminRepository', () {
    test('listApplications posts filters to the list RPC', () async {
      final created = await _createSignedInRepository(
        (_) => _jsonResponse(200, [_listRow()]),
      );
      addTearDown(created.client.dispose);

      final items = await created.repository.listApplications(
        countryCode: 'tz',
        status: TeacherAccessApplicationStatus.submitted,
        search: '  amina ',
        limit: 20,
        offset: 40,
      );

      expect(items, hasLength(1));
      expect(items.single.applicantFullName, 'Amina Juma');
      expect(items.single.subjectsSummary, 'Mathematics · Science');
      expect(items.single.cvDisplayName, 'amina-cv.pdf');
      expect(items.single.hasCv, isTrue);
      final request = created.httpClient.requests.single;
      expect(request.url.path, '/rest/v1/rpc/list_teacher_access_applications');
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
          'returned_for_correction': 1,
          'approved': 5,
          'rejected': 1,
          'withdrawn': 0,
          'pending_review': 5,
        }),
      );
      addTearDown(created.client.dispose);

      final stats = await created.repository.getStats(countryCode: 'KE');
      expect(stats['submitted'], 3);
      expect(stats['returned_for_correction'], 1);
      expect(stats['pending_review'], 5);
      final params = created.httpClient.requests.single.jsonBody;
      expect(params['p_country_code'], 'KE');
      expect(
        created.httpClient.requests.single.url.path,
        '/rest/v1/rpc/get_teacher_access_stats',
      );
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
            decision: 'submitted',
          ),
          throwsA(isA<ArgumentError>()),
        );
        await expectLater(
          created.repository.reviewApplication(
            applicationId: 'app-1',
            decision: 'withdrawn',
          ),
          throwsA(isA<ArgumentError>()),
        );
        expect(created.httpClient.requests, isEmpty);
      },
    );

    test('reviewApplication trims reason and posts decision', () async {
      final created = await _createSignedInRepository(
        (_) => _jsonResponse(200, _reviewRow()),
      );
      addTearDown(created.client.dispose);

      final result = await created.repository.reviewApplication(
        applicationId: 'app-1',
        decision: 'approved',
        reason: '  Complete application  ',
      );

      expect(result, isNotNull);
      expect(result!.status, TeacherAccessApplicationStatus.approved);
      expect(result.reviewReason, 'Complete application');
      final request = created.httpClient.requests.single;
      expect(
        request.url.path,
        '/rest/v1/rpc/review_teacher_access_application',
      );
      final params = request.jsonBody;
      expect(params['p_application_id'], 'app-1');
      expect(params['p_decision'], 'approved');
      expect(params['p_review_reason'], 'Complete application');
    });

    test('reviewApplication allows returned_for_correction', () async {
      final created = await _createSignedInRepository(
        (_) => _jsonResponse(200, {
          ..._reviewRow(),
          'status': 'returned_for_correction',
          'review_reason': 'Please attach your transcript',
        }),
      );
      addTearDown(created.client.dispose);

      final result = await created.repository.reviewApplication(
        applicationId: 'app-1',
        decision: 'returned_for_correction',
        reason: 'Please attach your transcript',
      );

      expect(
        result!.status,
        TeacherAccessApplicationStatus.returnedForCorrection,
      );
      expect(
        created.httpClient.requests.single.jsonBody['p_decision'],
        'returned_for_correction',
      );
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
        TeacherAccessAdminRepository(client).listApplications(),
        throwsA(isA<NotSignedInException>()),
      );
      expect(httpClient.requests, isEmpty);
    });
    test('getDetail maps nested payload', () async {
      final created = await _createSignedInRepository(
        (_) => _jsonResponse(200, {
          'application': {..._listRow(), 'country_name': 'Tanzania'},
          'has_teacher_profile': false,
          'previous_decisions': [
            {
              'id': 'app-0',
              'applicant_user_id': 'applicant-1',
              'status': 'rejected',
              'subject_id': 'sub-9',
              'subject_name': 'English',
              'second_subject_id': null,
              'second_subject_name': null,
              'review_reason': 'CV missing',
              'reviewed_by': 'admin-9',
              'reviewed_at': '2026-05-01T09:00:00.000Z',
              'created_at': '2026-04-28T10:00:00.000Z',
              'updated_at': '2026-05-01T09:00:00.000Z',
              'cv_storage_path': null,
            },
          ],
        }),
      );
      addTearDown(created.client.dispose);

      final detail = await created.repository.getDetail('app-1');
      expect(detail.application.applicantFullName, 'Amina Juma');
      expect(detail.application.scopeSummary, contains('Primary'));
      expect(detail.application.subjectsSummary, 'Mathematics · Science');
      expect(detail.hasTeacherProfile, isFalse);
      expect(detail.previousDecisions, hasLength(1));
      expect(detail.previousDecisions.single.subjectsSummary, 'English');
      expect(detail.previousDecisions.single.reviewReason, 'CV missing');
      expect(
        created.httpClient.requests.single.url.path,
        '/rest/v1/rpc/get_teacher_access_application_detail',
      );
    });

    test('listAudit parses entries', () async {
      final created = await _createSignedInRepository(
        (_) => _jsonResponse(200, [
          {
            'id': '00000000-0000-0000-0000-0000000007a1',
            'actor_user_id': 'admin-1',
            'actor_full_name': 'Jane Reviewer',
            'target_user_id': 'applicant-1',
            'action': 'teacher.access_application_approved',
            'details': {
              'from_status': 'under_review',
              'to_status': 'approved',
              'reason': 'Complete documents',
            },
            'created_at': '2026-06-03T08:30:00.000Z',
          },
        ]),
      );
      addTearDown(created.client.dispose);

      final entries = await created.repository.listAudit('app-1');
      expect(entries, hasLength(1));
      expect(entries.single.actorFullName, 'Jane Reviewer');
      expect(entries.single.decisionReason, 'Complete documents');
      expect(entries.single.fromStatus, 'under_review');
      expect(entries.single.toStatus, 'approved');
    });

    test('createCvSignedUrl hits the teacher-cvs sign endpoint', () async {
      final created = await _createSignedInRepository(
        (_) => _jsonResponse(200, {
          'signedURL':
              '/storage/v1/object/sign/teacher-cvs/teachers/applicant-1/cv.pdf?token=x',
        }),
      );
      addTearDown(created.client.dispose);

      final url = await created.repository.createCvSignedUrl(
        'teachers/applicant-1/cv.pdf',
      );
      expect(url, contains('/object/sign/teacher-cvs/'));
      expect(
        created.httpClient.requests.single.url.path,
        contains('/storage/v1/object/sign/teacher-cvs/'),
      );
    });
  });
}
