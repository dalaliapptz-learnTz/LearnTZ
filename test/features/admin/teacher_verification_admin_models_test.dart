import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/features/admin/teacher_verification_admin_models.dart';
import 'package:learntz/features/teachers/teacher_models.dart';

void main() {
  group('AdminVerificationApplicationSummary', () {
    Map<String, dynamic> row({
      String status = 'submitted',
      String? decisionReason,
      String? decidedAt,
      String? reviewedBy,
      List<String> paths = const [],
    }) {
      return {
        'id': 'app-1',
        'teacher_user_id': 'teacher-1',
        'teacher_full_name': 'Amina Juma',
        'country_code': 'TZ',
        'status': status,
        'prior_verification_status': 'unverified',
        'evidence_storage_paths': paths,
        'evidence_document_count': paths.length,
        'evidence_notes': 'Please review',
        'reviewed_by': reviewedBy,
        'decision_reason': decisionReason,
        'decided_at': decidedAt,
        'created_at': '2026-06-01T10:00:00.000Z',
        'updated_at': '2026-06-01T10:00:00.000Z',
      };
    }

    test('parses list RPC row with name and document count', () {
      final summary = AdminVerificationApplicationSummary.fromJson(
        row(paths: const ['teachers/t1/a.pdf', 'teachers/t1/b.png']),
      );
      expect(summary.id, 'app-1');
      expect(summary.teacherUserId, 'teacher-1');
      expect(summary.teacherFullName, 'Amina Juma');
      expect(summary.countryCode, 'TZ');
      expect(summary.status, TeacherApplicationStatus.submitted);
      expect(summary.evidenceDocumentCount, 2);
      expect(summary.isActionable, isTrue);
    });

    test('decided rows expose reason and decided timestamp', () {
      final summary = AdminVerificationApplicationSummary.fromJson(
        row(
          status: 'rejected',
          decisionReason: 'Documents illegible',
          decidedAt: '2026-06-02T09:00:00.000Z',
          reviewedBy: 'admin-9',
        ),
      );
      expect(summary.status, TeacherApplicationStatus.rejected);
      expect(summary.decisionReason, 'Documents illegible');
      expect(summary.decidedAt, isNotNull);
      expect(summary.reviewedBy, 'admin-9');
      expect(summary.isActionable, isFalse);
    });

    test('under_review is actionable; withdrawn is not', () {
      expect(
        AdminVerificationApplicationSummary.fromJson(
          row(status: 'under_review'),
        ).isActionable,
        isTrue,
      );
      expect(
        AdminVerificationApplicationSummary.fromJson(
          row(status: 'withdrawn'),
        ).isActionable,
        isFalse,
      );
    });

    test('missing name falls back to empty (screen uses id)', () {
      final json = row()..['teacher_full_name'] = null;
      final summary = AdminVerificationApplicationSummary.fromJson(json);
      expect(summary.teacherFullName, '');
    });
  });

  group('AdminVerificationEvidenceDocument', () {
    test('derives file name and type from storage path', () {
      final pdf = AdminVerificationEvidenceDocument.fromPath(
        'teachers/t1/1700000000000-0-My_Certificate.pdf',
      );
      expect(pdf.fileName, 'My_Certificate.pdf');
      expect(pdf.isPdf, isTrue);
      expect(pdf.isImage, isFalse);
      expect(pdf.extension, 'pdf');

      final jpg = AdminVerificationEvidenceDocument.fromPath(
        'teachers/t1/photo.JPG',
      );
      expect(jpg.isImage, isTrue);
      expect(jpg.extension, 'jpg');

      final png = AdminVerificationEvidenceDocument.fromPath(
        'teachers/t1/scan.png',
      );
      expect(png.isImage, isTrue);
    });

    test('fromPaths tolerates blanks and non-strings', () {
      final docs = AdminVerificationEvidenceDocument.fromPaths([
        'teachers/t1/a.pdf',
        '',
        '  ',
        42,
        null,
      ]);
      expect(docs, hasLength(1));
      expect(AdminVerificationEvidenceDocument.fromPaths(null), isEmpty);
      expect(AdminVerificationEvidenceDocument.fromPaths('x'), isEmpty);
    });
  });

  _extraGroups();
}

void _extraGroups() {
  group('AdminVerificationSpecialisationView', () {
    test('joins resolved names and falls back to ids', () {
      final spec = AdminVerificationSpecialisationView.fromJson(
        {
          'id': 's1',
          'curriculum_id': 'c1',
          'education_level_id': 'l1',
          'grade_id': 'g1',
          'subject_id': 'sub1',
          'is_active': true,
        },
        curriculumNames: const {'c1': 'NECTA'},
        educationLevelNames: const {'l1': 'Secondary'},
        gradeNames: const {'g1': 'Form 2'},
        subjectNames: const {'sub1': 'Mathematics'},
      );
      expect(spec.summary, 'NECTA · Secondary · Form 2 · Mathematics');

      final bare = AdminVerificationSpecialisationView.fromJson({
        'id': 's2',
        'curriculum_id': 'c2',
        'education_level_id': 'l2',
        'grade_id': null,
        'subject_id': 'sub2',
        'is_active': false,
      });
      expect(bare.summary, 'c2 · l2 · sub2');
      expect(bare.isActive, isFalse);
    });
  });

  group('AdminTeacherProfileView', () {
    test('resolves country/system/school names', () {
      final view = AdminTeacherProfileView.fromJson(
        {
          'user_id': 't1',
          'country_code': 'tz',
          'education_system_id': 'sys1',
          'school_id': 'sch1',
          'professional_title': 'Mathematics Teacher',
          'biography': 'Bio',
          'qualification_summary': 'BSc',
          'verification_status': 'pending',
        },
        fullName: 'Amina Juma',
        countryNames: const {'TZ': 'Tanzania'},
        educationSystemNames: const {'sys1': 'Tanzania System'},
        schoolNames: const {'sch1': 'Azania Secondary'},
      );
      expect(view.fullName, 'Amina Juma');
      expect(view.countryCode, 'TZ');
      expect(view.countryName, 'Tanzania');
      expect(view.educationSystemName, 'Tanzania System');
      expect(view.schoolName, 'Azania Secondary');
      expect(view.verificationStatus, TeacherVerificationStatus.pending);
    });
  });

  group('AdminVerificationAuditEntry', () {
    test('parses actor, action and details', () {
      final entry = AdminVerificationAuditEntry.fromJson({
        'id': '00000000-0000-0000-0000-0000000007a1',
        'actor_user_id': 'admin-1',
        'actor_full_name': 'Jane Reviewer',
        'target_user_id': 'teacher-1',
        'action': 'teacher.verification_approved',
        'details': {
          'application_id': 'app-1',
          'decision_reason': 'Complete documents',
        },
        'created_at': '2026-06-03T08:30:00.000Z',
      });
      expect(entry.action, 'teacher.verification_approved');
      expect(entry.actorUserId, 'admin-1');
      expect(entry.actorFullName, 'Jane Reviewer');
      expect(entry.decisionReason, 'Complete documents');
      expect(entry.createdAt.year, 2026);
    });
  });
}
