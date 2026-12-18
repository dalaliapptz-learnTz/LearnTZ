import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalCupertinoLocalizations, GlobalMaterialLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:learntz/core/design_system/components/app_button.dart';
import 'package:learntz/features/teachers/teacher_dashboard.dart';
import 'package:learntz/features/teachers/teacher_models.dart';
import 'package:learntz/features/teachers/widgets/teacher_specialisation_tile.dart';
import 'package:learntz/features/teachers/widgets/teacher_verification_status_card.dart';
import 'package:learntz/l10n/generated/app_localizations.dart';

const _spec = TeacherSpecialisation(
  id: 'spec-1',
  countryCode: 'TZ',
  educationSystemId: 'sys-1',
  curriculumId: 'cur-1',
  educationLevelId: 'lvl-1',
  gradeId: 'grd-3',
  subjectId: 'sub-1',
  isActive: true,
);

Widget _harness(Widget child) => MaterialApp(
  localizationsDelegates: const [
    AppLocalizations.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ],
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: child),
);
const _dashboardProfile = TeacherProfile(
  userId: 'teacher-1',
  fullName: 'Amina Juma',
  countryCode: 'TZ',
  verificationStatus: TeacherVerificationStatus.verified,
  professionalTitle: 'Mathematics Teacher',
);

const _dashboardBareProfile = TeacherProfile(
  userId: 'teacher-1',
  fullName: 'Amina Juma',
  countryCode: 'TZ',
  verificationStatus: TeacherVerificationStatus.verified,
);

void main() {
  group('TeacherVerificationStatus.fromString', () {
    test('parses canonical values', () {
      expect(
        TeacherVerificationStatus.fromString('verified'),
        TeacherVerificationStatus.verified,
      );
      expect(
        TeacherVerificationStatus.fromString('pending'),
        TeacherVerificationStatus.pending,
      );
      expect(
        TeacherVerificationStatus.fromString('suspended'),
        TeacherVerificationStatus.suspended,
      );
    });

    test('unknown/null falls back to unverified (fail-closed)', () {
      expect(
        TeacherVerificationStatus.fromString(null),
        TeacherVerificationStatus.unverified,
      );
      expect(
        TeacherVerificationStatus.fromString('bogus'),
        TeacherVerificationStatus.unverified,
      );
    });

    test('canEnterTeacherWorkspace blocks only suspended', () {
      expect(
        TeacherVerificationStatus.suspended.canEnterTeacherWorkspace,
        isFalse,
      );
      expect(
        TeacherVerificationStatus.unverified.canEnterTeacherWorkspace,
        isTrue,
      );
      expect(
        TeacherVerificationStatus.verified.canEnterTeacherWorkspace,
        isTrue,
      );
    });
  });

  group('TeacherApplicationStatus.fromString', () {
    test('parses canonical values and active flags', () {
      expect(
        TeacherApplicationStatus.fromString('submitted'),
        TeacherApplicationStatus.submitted,
      );
      expect(
        TeacherApplicationStatus.fromString('under_review'),
        TeacherApplicationStatus.underReview,
      );
      expect(TeacherApplicationStatus.submitted.isActive, isTrue);
      expect(TeacherApplicationStatus.underReview.isActive, isTrue);
      expect(TeacherApplicationStatus.approved.isActive, isFalse);
    });

    test('unknown/null falls back to submitted', () {
      expect(
        TeacherApplicationStatus.fromString(null),
        TeacherApplicationStatus.submitted,
      );
      expect(
        TeacherApplicationStatus.fromString('x'),
        TeacherApplicationStatus.submitted,
      );
    });
  });

  group('TeacherProfile.fromJson', () {
    test('parses full row including canonical full_name', () {
      final p = TeacherProfile.fromJson({
        'user_id': 'u1',
        'full_name': 'Amina Juma',
        'country_code': 'TZ',
        'education_system_id': 'sys-1',
        'school_id': 'sch-1',
        'administrative_area_id': 'area-1',
        'professional_title': 'Mathematics Teacher',
        'biography': 'Bio',
        'qualification_summary': 'Quals',
        'verification_status': 'verified',
      });
      expect(p.userId, 'u1');
      expect(p.fullName, 'Amina Juma');
      expect(p.countryCode, 'TZ');
      expect(p.verificationStatus, TeacherVerificationStatus.verified);
      expect(p.isVerified, isTrue);
    });

    test('nullable fields default to null, status to unverified', () {
      final p = TeacherProfile.fromJson({
        'user_id': 'u1',
        'full_name': 'Amina',
        'country_code': 'TZ',
        'education_system_id': null,
        'school_id': null,
        'administrative_area_id': null,
        'professional_title': null,
        'biography': null,
        'qualification_summary': null,
        'verification_status': null,
      });
      expect(p.schoolId, isNull);
      expect(p.verificationStatus, TeacherVerificationStatus.unverified);
    });
  });

  group('TeacherSpecialisation / TeacherLessonSummary parsing', () {
    test('specialisation defaults is_active to true', () {
      final s = TeacherSpecialisation.fromJson({
        'id': 'spec-1',
        'country_code': 'TZ',
        'education_system_id': 'sys-1',
        'curriculum_id': 'cur-1',
        'education_level_id': 'lvl-1',
        'grade_id': null,
        'subject_id': 'sub-1',
      });
      expect(s.isActive, isTrue);
      expect(s.gradeId, isNull);
    });

    test('lesson summary flags revision_requested only', () {
      final draft = TeacherLessonSummary.fromJson({
        'id': 'l1',
        'title': 'Fractions',
        'status': 'draft',
        'updated_at': '2026-01-01T00:00:00Z',
      });
      expect(draft.isRevisionRequested, isFalse);
      final rev = TeacherLessonSummary.fromJson({
        'id': 'l2',
        'title': 'Fractions',
        'status': 'revision_requested',
        'updated_at': null,
      });
      expect(rev.isRevisionRequested, isTrue);
      expect(rev.updatedAt, isNull);
    });

    test('lesson summary resolves subject from nested topic payload', () {
      final lesson = TeacherLessonSummary.fromJson({
        'id': 'l3',
        'title': 'Fractions',
        'status': 'draft',
        'updated_at': '2026-02-01T00:00:00Z',
        'topics': {
          'subject_id': 'sub-1',
          'subjects': {'name': 'Mathematics'},
        },
      });
      expect(lesson.subjectName, 'Mathematics');

      final withoutJoin = TeacherLessonSummary.fromJson({
        'id': 'l4',
        'title': 'Fractions',
        'status': 'draft',
        'updated_at': null,
      });
      expect(withoutJoin.subjectName, isNull);
    });
  });

  testWidgets('verification card explains server-controlled status', (
    tester,
  ) async {
    await tester.pumpWidget(
      _harness(
        const TeacherVerificationStatusCard(
          status: TeacherVerificationStatus.unverified,
          latestApplication: null,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Verification status'), findsOneWidget);
    expect(find.text('Not verified yet'), findsOneWidget);
  });

  group('canSubmitTeacherVerification', () {
    TeacherVerificationApplication application(
      TeacherApplicationStatus status,
    ) => TeacherVerificationApplication(
      id: 'app-1',
      status: status,
      createdAt: DateTime(2026, 1, 1),
    );

    test('allows unverified/rejected without an active application', () {
      expect(
        canSubmitTeacherVerification(
          status: TeacherVerificationStatus.unverified,
        ),
        isTrue,
      );
      expect(
        canSubmitTeacherVerification(
          status: TeacherVerificationStatus.unverified,
          latestApplication: application(TeacherApplicationStatus.rejected),
        ),
        isTrue,
      );
      expect(
        canSubmitTeacherVerification(
          status: TeacherVerificationStatus.rejected,
          latestApplication: application(TeacherApplicationStatus.withdrawn),
        ),
        isTrue,
      );
    });

    test('blocks pending, verified, suspended and active applications', () {
      for (final status in [
        TeacherVerificationStatus.pending,
        TeacherVerificationStatus.verified,
        TeacherVerificationStatus.suspended,
      ]) {
        expect(
          canSubmitTeacherVerification(status: status),
          isFalse,
          reason: '$status should not offer submission',
        );
      }
      expect(
        canSubmitTeacherVerification(
          status: TeacherVerificationStatus.unverified,
          latestApplication: application(TeacherApplicationStatus.submitted),
        ),
        isFalse,
      );
      expect(
        canSubmitTeacherVerification(
          status: TeacherVerificationStatus.rejected,
          latestApplication: application(TeacherApplicationStatus.underReview),
        ),
        isFalse,
      );
    });
  });

  testWidgets('eligible verification card shows submit action and taps', (
    tester,
  ) async {
    var tapped = false;
    await tester.pumpWidget(
      _harness(
        TeacherVerificationStatusCard(
          status: TeacherVerificationStatus.unverified,
          latestApplication: null,
          onSubmitVerification: () => tapped = true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final button = find.widgetWithText(
      AppButton,
      'Submit documents for verification',
    );
    expect(button, findsOneWidget);
    await tester.tap(button);
    await tester.pump();
    expect(tapped, isTrue);
  });

  testWidgets('ineligible or callback-less verification card hides action', (
    tester,
  ) async {
    await tester.pumpWidget(
      _harness(
        TeacherVerificationStatusCard(
          status: TeacherVerificationStatus.unverified,
          latestApplication: TeacherVerificationApplication(
            id: 'app-active',
            status: TeacherApplicationStatus.submitted,
            createdAt: DateTime(2026, 1, 1),
          ),
          onSubmitVerification: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.widgetWithText(AppButton, 'Submit documents for verification'),
      findsNothing,
    );

    await tester.pumpWidget(
      _harness(
        const TeacherVerificationStatusCard(
          status: TeacherVerificationStatus.unverified,
          latestApplication: null,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.widgetWithText(AppButton, 'Submit documents for verification'),
      findsNothing,
    );
  });

  testWidgets('rejected card shows decision reason to owner', (tester) async {
    final app = TeacherVerificationApplication(
      id: 'app-1',
      status: TeacherApplicationStatus.rejected,
      createdAt: DateTime(2026, 1, 1),
      decisionReason: 'Documents incomplete',
    );
    await tester.pumpWidget(
      _harness(
        TeacherVerificationStatusCard(
          status: TeacherVerificationStatus.rejected,
          latestApplication: app,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Verification not approved'), findsOneWidget);
    expect(find.text('Documents incomplete'), findsOneWidget);
  });

  group('eligibleAuthoringSpecialisations (Increment 3C.3)', () {
    Map<String, dynamic> scopeOf(TeacherSpecialisation s) => {
      'country_code': s.countryCode,
      'curriculum_id': s.curriculumId,
      'education_level_id': s.educationLevelId,
      'grade_id': s.gradeId,
      'subject_id': s.subjectId,
    };

    test('keeps only active, server-authorised, same-country rows', () {
      const inactive = TeacherSpecialisation(
        id: 'spec-inactive',
        countryCode: 'TZ',
        educationSystemId: 'sys-1',
        curriculumId: 'cur-1',
        educationLevelId: 'lvl-1',
        gradeId: 'grd-3',
        subjectId: 'sub-1',
        isActive: false,
      );
      const otherCountry = TeacherSpecialisation(
        id: 'spec-other',
        countryCode: 'KE',
        educationSystemId: 'sys-ke',
        curriculumId: 'cur-ke',
        educationLevelId: 'lvl-ke',
        subjectId: 'sub-ke',
        isActive: true,
      );
      final eligible = eligibleAuthoringSpecialisations(
        specialisations: [_spec, inactive, otherCountry],
        serverAuthorisedScopes: [scopeOf(_spec), scopeOf(inactive)],
        countryCode: 'TZ',
      );
      expect(eligible.map((s) => s.id), ['spec-1']);
    });

    test('grade null matches only grade null (level-wide stays optional)', () {
      const levelWide = TeacherSpecialisation(
        id: 'spec-lw',
        countryCode: 'TZ',
        educationSystemId: 'sys-1',
        curriculumId: 'cur-1',
        educationLevelId: 'lvl-1',
        subjectId: 'sub-1',
        isActive: true,
      );
      expect(
        eligibleAuthoringSpecialisations(
          specialisations: const [levelWide],
          serverAuthorisedScopes: [scopeOf(_spec)],
          countryCode: 'TZ',
        ),
        isEmpty,
      );
      expect(
        eligibleAuthoringSpecialisations(
          specialisations: const [levelWide],
          serverAuthorisedScopes: [scopeOf(levelWide)],
          countryCode: 'TZ',
        ).map((s) => s.id),
        ['spec-lw'],
      );
    });

    test('any tuple field mismatch excludes the scope', () {
      for (final mutated in [
        {...scopeOf(_spec), 'country_code': 'KE'},
        {...scopeOf(_spec), 'curriculum_id': 'cur-x'},
        {...scopeOf(_spec), 'education_level_id': 'lvl-x'},
        {...scopeOf(_spec), 'grade_id': 'grd-x'},
        {...scopeOf(_spec), 'grade_id': null},
        {...scopeOf(_spec), 'subject_id': 'sub-x'},
      ]) {
        expect(
          eligibleAuthoringSpecialisations(
            specialisations: const [_spec],
            serverAuthorisedScopes: [mutated],
            countryCode: 'TZ',
          ),
          isEmpty,
          reason: 'mismatch should exclude: $mutated',
        );
      }
    });
  });

  testWidgets('specialisation tile shows scope and deactivate action', (
    tester,
  ) async {
    var tapped = false;
    await tester.pumpWidget(
      _harness(
        TeacherSpecialisationTile(
          specialisation: _spec,
          levelName: 'Primary',
          gradeName: 'Grade 3',
          onDeactivate: () => tapped = true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Primary'), findsWidgets);
    expect(find.text('Active'), findsOneWidget);
    await tester.tap(find.text('Deactivate'));
    expect(tapped, isTrue);
  });

  group('Teacher dashboard summary (Increment 3C.4)', () {
    TeacherLessonSummary lesson(
      String id,
      String status,
      DateTime? updatedAt,
    ) => TeacherLessonSummary(
      id: id,
      title: id,
      status: status,
      updatedAt: updatedAt,
    );

    test('counts only draft and revision-requested workflow lessons', () {
      final summary = buildTeacherDashboardSummary(
        lessons: [
          lesson('d1', 'draft', DateTime(2026, 1, 1)),
          lesson('r1', 'revision_requested', DateTime(2026, 1, 2)),
          lesson('p1', 'published', DateTime(2026, 1, 3)),
          lesson('s1', 'submitted', DateTime(2026, 1, 4)),
          lesson('a1', 'approved', DateTime(2026, 1, 5)),
        ],
        profile: _dashboardProfile,
        canAuthor: true,
      );
      expect(summary.draftCount, 1);
      expect(summary.revisionCount, 1);
      expect(summary.totalInProgress, 2);
      expect(summary.attentionLessons.map((l) => l.id), ['r1']);
      expect(summary.continueLessons.map((l) => l.id), ['d1']);
    });

    test('previews are capped and most-recent-first, null dates last', () {
      final summary = buildTeacherDashboardSummary(
        lessons: [
          lesson('undated', 'draft', null),
          lesson('old', 'draft', DateTime(2026, 1, 1)),
          lesson('new', 'draft', DateTime(2026, 3, 1)),
          lesson('mid', 'draft', DateTime(2026, 2, 1)),
          lesson('newest', 'draft', DateTime(2026, 4, 1)),
        ],
        profile: _dashboardProfile,
        canAuthor: true,
      );
      expect(summary.draftCount, 5);
      expect(summary.continueLessons.map((l) => l.id), [
        'newest',
        'new',
        'mid',
      ]);
      expect(summary.continueLessons.length, teacherDashboardPreviewLimit);
    });

    test('revision beats profile; profile beats continueDraft', () {
      final withRevision = buildTeacherDashboardSummary(
        lessons: [lesson('r1', 'revision_requested', null)],
        profile: _dashboardBareProfile,
        canAuthor: true,
      );
      expect(
        withRevision.nextAction,
        TeacherDashboardNextAction.revisitRevision,
      );
      expect(withRevision.isProfileIncomplete, isTrue);
      expect(withRevision.needsAttention, isTrue);

      final profileOnly = buildTeacherDashboardSummary(
        lessons: [lesson('d1', 'draft', null)],
        profile: _dashboardBareProfile,
        canAuthor: true,
      );
      expect(
        profileOnly.nextAction,
        TeacherDashboardNextAction.completeProfile,
      );
    });

    test('suspended is read-only regardless of lessons or caps', () {
      const suspended = TeacherProfile(
        userId: 'teacher-1',
        fullName: 'Amina Juma',
        countryCode: 'TZ',
        verificationStatus: TeacherVerificationStatus.suspended,
      );
      final summary = buildTeacherDashboardSummary(
        lessons: [lesson('d1', 'draft', null)],
        profile: suspended,
        canAuthor: false,
      );
      expect(summary.nextAction, TeacherDashboardNextAction.suspendedReadOnly);
      expect(summary.isProfileIncomplete, isTrue);
    });

    test('authorable with no lessons recommends creating the first lesson', () {
      final summary = buildTeacherDashboardSummary(
        lessons: const [],
        profile: _dashboardProfile,
        canAuthor: true,
      );
      expect(summary.nextAction, TeacherDashboardNextAction.createFirstLesson);
      expect(summary.needsAttention, isFalse);
      expect(summary.totalInProgress, 0);
    });

    test('locked caps never recommend creating, even with drafts', () {
      final withDraft = buildTeacherDashboardSummary(
        lessons: [lesson('d1', 'draft', null)],
        profile: _dashboardProfile,
        canAuthor: false,
      );
      expect(withDraft.nextAction, TeacherDashboardNextAction.continueDraft);

      final emptyLocked = buildTeacherDashboardSummary(
        lessons: const [],
        profile: _dashboardProfile,
        canAuthor: false,
      );
      expect(
        emptyLocked.nextAction,
        TeacherDashboardNextAction.authoringUnavailable,
      );
    });

    test('empty input never throws and reports zeroed summary', () {
      final summary = buildTeacherDashboardSummary(
        lessons: const [],
        profile: _dashboardProfile,
        canAuthor: false,
      );
      expect(summary.draftCount, 0);
      expect(summary.revisionCount, 0);
      expect(summary.attentionLessons, isEmpty);
      expect(summary.continueLessons, isEmpty);
      expect(summary.isProfileIncomplete, isFalse);
    });
  });
}
