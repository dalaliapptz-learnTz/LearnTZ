import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:learntz/features/schools/school_page_manage_screen.dart';
import 'package:learntz/features/social/social_providers.dart';
import 'package:learntz/features/social/social_repository.dart';
import 'package:learntz/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _ManageSchoolRepo extends SocialRepository {
  _ManageSchoolRepo({this.isManager = true}) : super.uninitialized();

  final bool isManager;
  final List<Map<String, dynamic>> associations = [
    {
      'id': 'assoc-pending',
      'school_id': 'school-1',
      'teacher_user_id': 'teacher-pending',
      'status': 'pending',
    },
    {
      'id': 'assoc-active',
      'school_id': 'school-1',
      'teacher_user_id': 'teacher-active',
      'status': 'active',
    },
  ];
  final List<String> actions = [];

  @override
  Future<Map<String, dynamic>?> getSchoolPagePublicProfile(
    String schoolPageId,
  ) async {
    if (!isManager) return null;
    return {
      'id': schoolPageId,
      'school_id': 'school-1',
      'display_name': 'Kibosho Secondary',
      'viewer_is_manager': true,
      'verification_status': 'verified',
      'publication_status': 'published',
    };
  }

  @override
  Future<List<Map<String, dynamic>>> getSchoolPageManagePosts(
    String schoolPageId, {
    int limit = 20,
    int offset = 0,
  }) async => const [];

  @override
  Future<List<Map<String, dynamic>>> getSchoolPageMedia(
    String schoolPageId, {
    String? mediaKind,
  }) async => const [];

  @override
  Future<List<Map<String, dynamic>>> getSchoolPageStaff(
    String schoolPageId,
  ) async => const [];

  @override
  Future<List<Map<String, dynamic>>> getSchoolPageComments(
    String schoolPageId, {
    int limit = 50,
  }) async => const [];

  @override
  Future<Map<String, dynamic>> getSchoolPageAnalytics(
    String schoolPageId,
  ) async => const {};

  @override
  Future<List<Map<String, dynamic>>> getSchoolTeacherAssociations(
    String schoolId,
  ) async => List.of(associations);

  @override
  Future<void> reviewSchoolTeacherAssociation(
    String associationId, {
    required bool approve,
    String? reason,
  }) async {
    actions.add('${approve ? 'approve' : 'reject'}:$associationId');
    final idx = associations.indexWhere((a) => a['id'] == associationId);
    if (idx >= 0) {
      associations[idx] = {
        ...associations[idx],
        'status': approve ? 'active' : 'rejected',
      };
    }
  }

  @override
  Future<void> terminateSchoolTeacherAssociation(
    String associationId,
    String reason,
  ) async {
    actions.add('terminate:$associationId:$reason');
    final idx = associations.indexWhere((a) => a['id'] == associationId);
    if (idx >= 0) {
      associations[idx] = {
        ...associations[idx],
        'status': 'terminated',
      };
    }
  }
}

void main() {
  group('WS1 School Pages repository RPC contracts', () {
    test(
      'request, review, and terminate association RPCs send exact payloads',
      () async {
        final calls = <(String path, Map<String, dynamic> body)>[];
        final client = SupabaseClient(
          'https://example.supabase.co',
          'anon-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
          httpClient: MockClient((request) async {
            final body = request.body.isEmpty
                ? <String, dynamic>{}
                : Map<String, dynamic>.from(jsonDecode(request.body) as Map);
            calls.add((request.url.path, body));
            if (request.url.path.endsWith('request_school_teacher_association')) {
              return http.Response(
                jsonEncode('assoc-1'),
                200,
                request: request,
                headers: {'content-type': 'application/json'},
              );
            }
            return http.Response(
              'null',
              200,
              request: request,
              headers: {'content-type': 'application/json'},
            );
          }),
        );
        final repo = SocialRepository(supabase: client);

        final id = await repo.requestSchoolTeacherAssociation('school-1');
        await repo.reviewSchoolTeacherAssociation(
          'assoc-1',
          approve: true,
        );
        await repo.reviewSchoolTeacherAssociation(
          'assoc-2',
          approve: false,
          reason: 'Not on staff',
        );
        await repo.terminateSchoolTeacherAssociation(
          'assoc-1',
          'Transferred to another school',
        );

        expect(id, 'assoc-1');
        expect(calls[0].$1, '/rest/v1/rpc/request_school_teacher_association');
        expect(calls[0].$2['p_school_id'], 'school-1');
        expect(calls[1].$1, '/rest/v1/rpc/review_school_teacher_association');
        expect(calls[1].$2, {
          'p_association_id': 'assoc-1',
          'p_approve': true,
          'p_reason': null,
        });
        expect(calls[2].$2, {
          'p_association_id': 'assoc-2',
          'p_approve': false,
          'p_reason': 'Not on staff',
        });
        expect(
          calls[3].$1,
          '/rest/v1/rpc/terminate_school_teacher_association',
        );
        expect(calls[3].$2, {
          'p_association_id': 'assoc-1',
          'p_reason': 'Transferred to another school',
        });
      },
    );

    test(
      'reportSchoolContentOrPage submits every supported reason and rejects invalid input',
      () async {
        const supported = [
          'inappropriate_content',
          'impersonation',
          'spam',
          'safety_concern',
          'misinformation',
          'other',
        ];
        final submittedReasons = <String>[];
        final client = SupabaseClient(
          'https://example.supabase.co',
          'anon-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
          httpClient: MockClient((request) async {
            final body = Map<String, dynamic>.from(
              jsonDecode(request.body) as Map,
            );
            final reason = body['p_reason_category']?.toString() ?? '';
            if (!supported.contains(reason)) {
              return http.Response(
                jsonEncode({
                  'code': '22023',
                  'message': 'Invalid report reason category',
                }),
                400,
                request: request,
                headers: {'content-type': 'application/json'},
              );
            }
            submittedReasons.add(reason);
            return http.Response(
              jsonEncode({'report_id': 'rep-1', 'status': 'pending'}),
              200,
              request: request,
              headers: {'content-type': 'application/json'},
            );
          }),
        );
        final repo = SocialRepository(supabase: client);

        for (final reason in supported) {
          final res = await repo.reportSchoolContentOrPage(
            targetType: 'school_page',
            targetId: 'page-1',
            reasonCategory: reason,
            details: 'Audit check',
          );
          expect(res['status'], 'pending');
        }
        expect(submittedReasons, supported);

        await expectLater(
          () => repo.reportSchoolContentOrPage(
            targetType: 'school_page',
            targetId: 'page-1',
            reasonCategory: 'unsupported_reason',
          ),
          throwsA(isA<PostgrestException>()),
        );
      },
    );
  });

  group('WS1 SchoolPageManageScreen association & authorization UI', () {
    testWidgets(
      'authorized manager can approve, reject, and terminate teacher associations',
      (tester) async {
        final repo = _ManageSchoolRepo(isManager: true);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [socialRepositoryProvider.overrideWithValue(repo)],
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const SchoolPageManageScreen(schoolPageId: 'page-1'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Staff'));
        await tester.tap(find.text('Staff'));
        await tester.pumpAndSettle();

        expect(find.text('Teacher teacher-pending'), findsOneWidget);
        expect(find.text('Teacher teacher-active'), findsOneWidget);

        await tester.tap(find.text('Approve'));
        await tester.pumpAndSettle();
        expect(repo.actions, contains('approve:assoc-pending'));

        await tester.tap(find.text('Terminate').first);
        await tester.pumpAndSettle();
        expect(
          repo.actions,
          contains('terminate:assoc-pending:Terminated by school manager'),
        );
      },
    );

    testWidgets(
      'unauthorized user cannot access manager actions',
      (tester) async {
        final repo = _ManageSchoolRepo(isManager: false);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [socialRepositoryProvider.overrideWithValue(repo)],
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const SchoolPageManageScreen(schoolPageId: 'page-1'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('School page not found or access denied.'),
          findsOneWidget,
        );
        expect(find.text('Staff'), findsNothing);
      },
    );
  });
}
