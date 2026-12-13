import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalCupertinoLocalizations, GlobalMaterialLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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
    expect(find.text('Deactivate'), findsOneWidget);
    await tester.tap(find.text('Deactivate'));
    expect(tapped, isTrue);
  });
}
