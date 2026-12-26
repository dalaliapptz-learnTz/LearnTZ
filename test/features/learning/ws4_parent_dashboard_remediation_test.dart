import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:learntz/features/gamification/gamification_providers.dart';
import 'package:learntz/features/learning/learning_models.dart';
import 'package:learntz/features/learning/learning_providers.dart';
import 'package:learntz/features/learning/learning_repository.dart';
import 'package:learntz/features/learning/parent_dashboard_screen.dart';
import 'package:learntz/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _Ws4FakeLearningRepo extends LearningRepository {
  _Ws4FakeLearningRepo()
    : super(
        SupabaseClient(
          'https://example.supabase.co',
          'anon-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );

  bool allowSharing = false;
  bool markedRead = false;
  String? sharedTitle;
  final List<Map<String, dynamic>> reminders = [
    {
      'id': 'rem-1',
      'learner_id': 'learner-1',
      'title': 'Afternoon Reading',
      'reminder_time': '16:00',
    },
  ];
  final List<Map<String, dynamic>> notifications = [
    {
      'id': 'n-1',
      'title': 'Lesson Milestone',
      'body': 'Amina completed Fractions Stage 1',
      'is_read': false,
    },
  ];

  @override
  Future<List<Map<String, dynamic>>> listParentNotifications({
    bool unreadOnly = false,
  }) async => List.of(notifications);

  @override
  Future<void> markParentNotificationsRead({
    List<String>? notificationIds,
  }) async {
    markedRead = true;
    for (var i = 0; i < notifications.length; i++) {
      notifications[i] = {...notifications[i], 'is_read': true};
    }
  }

  @override
  Future<List<Map<String, dynamic>>> listLearnerStudyReminders({
    String? learnerId,
  }) async => List.of(reminders);

  @override
  Future<Map<String, dynamic>> upsertLearnerStudyReminder({
    required String learnerId,
    required String title,
    required String reminderTime,
    List<String> daysOfWeek = const ['mon', 'tue', 'wed', 'thu', 'fri'],
    bool isEnabled = true,
    String? reminderId,
  }) async {
    final row = {
      'id': reminderId ?? 'rem-${reminders.length + 1}',
      'learner_id': learnerId,
      'title': title,
      'reminder_time': reminderTime,
    };
    reminders.add(row);
    return row;
  }

  @override
  Future<void> deleteLearnerStudyReminder(String reminderId) async {
    reminders.removeWhere((r) => r['id'] == reminderId);
  }

  @override
  Future<bool> setLearnerAchievementSharing({
    required String learnerId,
    required bool allow,
  }) async {
    allowSharing = allow;
    return allowSharing;
  }

  @override
  Future<Map<String, dynamic>> shareAchievementToCommunity({
    required String learnerId,
    required String achievementTitle,
    String? subjectName,
  }) async {
    if (!allowSharing) {
      throw const PostgrestException(
        message: 'Guardian achievement sharing is disabled for this learner',
        code: '42501',
      );
    }
    sharedTitle = achievementTitle.replaceAll(RegExp(r'\d+\s*%'), '').trim();
    return {
      'shared': true,
      'title': 'Achievement: $sharedTitle',
      'content': 'Amina unlocked "$sharedTitle"!',
    };
  }

  @override
  Future<Map<String, dynamic>> getParentLearnerAcademicDetails(
    String learnerId,
  ) async => {
    'allow_classmate_achievement_sharing': allowSharing,
    'recent_assessments': [
      {
        'id': 'a-1',
        'topic_title': 'Fractions',
        'score_percent': 85,
        'passed': true,
      },
    ],
    'pending_lessons': [
      {
        'lesson_id': 'l-2',
        'lesson_title': 'Equivalent Fractions',
        'topic_title': 'Fractions',
        'reading_progress_percent': 40,
      },
    ],
  };
}

void main() {
  group('WS4 LearningRepository RPC contracts', () {
    test(
      'notifications, reminders, and privacy RPCs enforce expected parameters & denials',
      () async {
        bool sharingEnabled = false;
        final calls = <String>[];
        final client = SupabaseClient(
          'https://example.supabase.co',
          'anon-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
          httpClient: MockClient((request) async {
            final rpc = request.url.path.split('/').last;
            calls.add(rpc);
            final body = request.body.isEmpty
                ? <String, dynamic>{}
                : Map<String, dynamic>.from(jsonDecode(request.body) as Map);

            if (rpc == 'get_parent_learner_academic_details' &&
                body['p_learner_id'] == 'other-family-child') {
              return http.Response(
                jsonEncode({
                  'code': '42501',
                  'message': 'Authorized parent access is required',
                }),
                403,
                request: request,
                headers: {'content-type': 'application/json'},
              );
            }
            if (rpc == 'share_achievement_to_community') {
              if (!sharingEnabled) {
                return http.Response(
                  jsonEncode({
                    'code': '42501',
                    'message': 'Guardian achievement sharing is disabled',
                  }),
                  403,
                  request: request,
                  headers: {'content-type': 'application/json'},
                );
              }
              final clean = body['p_achievement_title']
                  .toString()
                  .replaceAll(RegExp(r'\d+\s*%'), '')
                  .trim();
              return http.Response(
                jsonEncode({
                  'shared': true,
                  'title': 'Achievement: $clean',
                  'content': 'Amina unlocked "$clean"!',
                }),
                200,
                request: request,
                headers: {'content-type': 'application/json'},
              );
            }
            if (rpc == 'set_learner_achievement_sharing') {
              sharingEnabled = body['p_allow'] == true;
              return http.Response(
                jsonEncode(sharingEnabled),
                200,
                request: request,
                headers: {'content-type': 'application/json'},
              );
            }
            if (rpc == 'list_parent_notifications' ||
                rpc == 'list_learner_study_reminders') {
              return http.Response(
                jsonEncode([]),
                200,
                request: request,
                headers: {'content-type': 'application/json'},
              );
            }
            if (rpc == 'mark_parent_notifications_read') {
              return http.Response(
                jsonEncode(1),
                200,
                request: request,
                headers: {'content-type': 'application/json'},
              );
            }
            return http.Response(
              jsonEncode({'id': 'ok'}),
              200,
              request: request,
              headers: {'content-type': 'application/json'},
            );
          }),
        );
        // Sign in a mock session so _requireUser() succeeds.
        await client.auth.recoverSession(
          jsonEncode({
            'access_token': 'header.payload.sig',
            'token_type': 'bearer',
            'expires_in': 3600,
            'refresh_token': 'refresh',
            'user': {
              'id': 'parent-a',
              'aud': 'authenticated',
              'role': 'authenticated',
              'email': 'p@learntz.test',
              'app_metadata': {},
              'user_metadata': {},
              'created_at': '2026-01-01T00:00:00Z',
            },
          }),
        ).catchError((_) => AuthResponse());

        final repo = LearningRepository(client);

        // Cross-family denial
        await expectLater(
          () => repo.getParentLearnerAcademicDetails('other-family-child'),
          throwsA(isA<PostgrestException>()),
        );
        // Sharing denied by default
        await expectLater(
          () => repo.shareAchievementToCommunity(
            learnerId: 'child-a',
            achievementTitle: 'Scored 98%',
          ),
          throwsA(isA<PostgrestException>()),
        );
        // Enable sharing -> score-free content
        expect(
          await repo.setLearnerAchievementSharing(
            learnerId: 'child-a',
            allow: true,
          ),
          isTrue,
        );
        final shared = await repo.shareAchievementToCommunity(
          learnerId: 'child-a',
          achievementTitle: 'Scored 98% in Math',
        );
        expect(shared['content'].toString(), isNot(contains('98%')));
      },
    );
  });

  group('WS4 ParentDashboardScreen alerts, reminders & privacy UI', () {
    testWidgets(
      'displays Family Alerts, Academic & Privacy sheet, reminders, and guardian toggle',
      (tester) async {
        final repo = _Ws4FakeLearningRepo();
        final overview = ParentLearnerOverview(
          learnerId: 'learner-1',
          firstName: 'Amina',
          lastName: 'Juma',
          fullName: 'Amina Juma',
          countryCode: 'TZ',
          status: 'active',
          gradeName: 'Standard 4',
          levelName: 'Primary',
          curriculumName: 'TZ National',
          systemName: 'NECTA',
          schoolName: 'Kibosho Primary',
          totalLessons: 10,
          completedLessons: 3,
          inProgressLessons: 1,
          averageQuizScorePercent: 85,
          masteryPercent: 30,
          streakDays: 4,
          subjectsOverview: const [],
          educationSystemId: 'sys-tz',
          curriculumId: 'curr-tz',
          educationLevelId: 'level-tz',
          gradeId: 'grade-tz',
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              learningRepositoryProvider.overrideWithValue(repo),
              parentDashboardOverviewProvider.overrideWith(
                (ref) async => [overview],
              ),
              parentChildrenGamificationSummaryProvider.overrideWith(
                (ref) async => const [],
              ),
            ],
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const Scaffold(body: ParentDashboardScreen()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Family Alerts
        await tester.tap(find.text('Family Alerts'));
        await tester.pumpAndSettle();
        expect(find.text('Lesson Milestone'), findsOneWidget);
        await tester.tap(find.text('Mark All Read'));
        await tester.pumpAndSettle();
        expect(repo.markedRead, isTrue);
        Navigator.of(tester.element(find.text('Mark All Read'))).pop();
        await tester.pumpAndSettle();

        // 2. Academic & Privacy sheet
        await tester.ensureVisible(find.text('Academic & Privacy'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Academic & Privacy'));
        await tester.pumpAndSettle();

        expect(find.text('Recent Assessments (1)'), findsOneWidget);
        expect(find.text('Fractions'), findsWidgets);
        expect(find.text('Pending Lessons (1)'), findsOneWidget);
        expect(find.text('Equivalent Fractions'), findsOneWidget);

        // Toggle guardian privacy ON -> Share Milestone appears.
        await tester.tap(find.byType(Switch));
        await tester.pumpAndSettle();
        expect(repo.allowSharing, isTrue);
        expect(find.text('Share Milestone (Score-Free)'), findsOneWidget);

        // Scroll sheet down to see Study Reminders & delete button.
        await tester.drag(find.byType(ListView).last, const Offset(0, -300));
        await tester.pumpAndSettle();
        expect(find.text('Afternoon Reading'), findsOneWidget);

        // Delete study reminder
        await tester.tap(find.byIcon(Icons.delete_outline));
        await tester.pumpAndSettle();
        expect(repo.reminders, isEmpty);
      },
    );
  });
}
