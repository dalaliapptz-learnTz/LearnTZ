import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/auth/auth_repository.dart';
import 'teacher_models.dart';

/// Private bucket holding teacher verification evidence (PDF/PNG/JPEG,
/// 10 MB per object — see the teacher identity migration). Objects live
/// under `teachers/<uid>/...` so the storage policies can scope every
/// operation to the owner's own folder.
const teacherVerificationBucket = 'teacher-verification-documents';

/// Builds the storage path for one verification-evidence upload.
///
/// The shape is fixed: `teachers/<uid>/<timestamp>-<sequence>-<name>`,
/// where `<name>` is the original file name with every character outside
/// `[A-Za-z0-9._-]` replaced by `_` (and truncated so the whole path
/// stays well under the RPC's 500-character limit). The timestamp plus
/// caller-supplied sequence keep paths unique across rapid picks.
String buildTeacherVerificationEvidencePath({
  required String userId,
  required String fileName,
  required int timestampMillis,
  required int sequence,
}) {
  final sanitized = fileName.trim().replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  final safeName = sanitized.isEmpty ? 'evidence' : sanitized;
  final prefix = '$timestampMillis-$sequence-';
  final maxNameLength = 500 - 'teachers/$userId/'.length - prefix.length;
  final clipped = safeName.length > maxNameLength
      ? safeName.substring(0, maxNameLength)
      : safeName;
  return 'teachers/$userId/$prefix$clipped';
}

/// One evidence file to upload before submitting a verification
/// application (see
/// [TeacherRepository.submitVerificationApplicationWithUploads]).
typedef TeacherVerificationEvidenceFile = ({
  Uint8List bytes,
  String fileName,
  String contentType,
});

/// Own-row teacher data access. Every query is scoped to the signed-in
/// user's own rows; RLS is authoritative and the client never trusts a
/// caller-supplied teacher id or country.
class TeacherRepository {
  const TeacherRepository(this._client);

  final SupabaseClient _client;

  String get _currentUserId {
    final user = _client.auth.currentUser;
    if (user == null) throw const NotSignedInException();
    return user.id;
  }

  /// Returns the signed-in user's teacher profile, or null when the user
  /// has not been provisioned as a teacher (no `teacher_profiles` row).
  /// Display name comes from the canonical `profiles` source.
  Future<TeacherProfile?> getMyTeacherProfile() async {
    final userId = _currentUserId;
    final teacherRow = await _client
        .from('teacher_profiles')
        .select(
          'user_id, country_code, education_system_id, school_id, '
          'administrative_area_id, professional_title, biography, '
          'qualification_summary, verification_status',
        )
        .eq('user_id', userId)
        .maybeSingle();
    if (teacherRow == null) return null;

    final profileRow = await _client
        .from('profiles')
        .select('full_name')
        .eq('id', userId)
        .maybeSingle();

    return TeacherProfile.fromJson({
      ...teacherRow,
      'user_id': userId,
      'full_name': (profileRow?['full_name'] as String?) ?? '',
    });
  }

  /// All of the signed-in teacher's specialisations (active first).
  Future<List<TeacherSpecialisation>> getMySpecialisations() async {
    final userId = _currentUserId;
    final rows = await _client
        .from('teacher_specialisations')
        .select(
          'id, country_code, education_system_id, curriculum_id, '
          'education_level_id, grade_id, subject_id, is_active',
        )
        .eq('teacher_user_id', userId)
        .order('is_active', ascending: false)
        .order('created_at');
    return rows
        .map((row) => TeacherSpecialisation.fromJson(row))
        .toList(growable: false);
  }

  /// Latest verification application (status display only), or null when
  /// none has ever been submitted. Evidence paths are never selected.
  Future<TeacherVerificationApplication?> getMyLatestApplication() async {
    final userId = _currentUserId;
    final row = await _client
        .from('teacher_verification_applications')
        .select('id, status, decision_reason, decided_at, created_at')
        .eq('teacher_user_id', userId)
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();
    if (row == null) return null;
    return TeacherVerificationApplication.fromJson(row);
  }

  /// Uploads one verification-evidence file to the signed-in teacher's
  /// own folder in the private verification bucket and returns its
  /// storage path. The caller passes the uploaded paths to
  /// [submitVerificationApplication]; the server re-validates ownership,
  /// count and path shape before recording the application.
  ///
  /// [contentType] must be one of the bucket's allowed MIME types
  /// (application/pdf, image/png, image/jpeg).
  Future<String> uploadVerificationEvidence({
    required Uint8List bytes,
    required String fileName,
    required String contentType,
    DateTime? now,
    int sequence = 0,
  }) async {
    final userId = _currentUserId;
    final path = buildTeacherVerificationEvidencePath(
      userId: userId,
      fileName: fileName,
      timestampMillis: (now ?? DateTime.now()).millisecondsSinceEpoch,
      sequence: sequence,
    );
    await _client.storage
        .from(teacherVerificationBucket)
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: contentType, upsert: false),
        );
    return path;
  }

  /// Submits a verification application referencing already-uploaded
  /// evidence objects via the server RPC. The RPC enforces the eligible
  /// profile states (unverified/rejected; the backend also tolerates
  /// suspended — the client never offers submission while suspended),
  /// the 1–20 document bound, own-folder paths and the single
  /// in-progress application rule; it also flips the profile to
  /// `pending` atomically.
  Future<TeacherVerificationApplication> submitVerificationApplication({
    required List<String> evidenceStoragePaths,
    String? evidenceNotes,
  }) async {
    final trimmedNotes = evidenceNotes?.trim();
    final row = await _client.rpc(
      'submit_teacher_verification_application',
      params: {
        'p_evidence_storage_paths': evidenceStoragePaths,
        'p_evidence_notes': trimmedNotes == null || trimmedNotes.isEmpty
            ? null
            : trimmedNotes,
      },
    );
    return TeacherVerificationApplication.fromJson(row as Map<String, dynamic>);
  }

  /// Deletes verification evidence objects from the private bucket.
  ///
  /// Used only to clean up *unreferenced* objects (an upload sequence
  /// that failed partway, or an RPC that rejected an application after
  /// uploads succeeded) — never for evidence referenced by a submitted
  /// application. Storage policies scope deletion to the owner's own
  /// folder. Failures are swallowed: cleanup is best-effort and an
  /// orphaned object must never mask the original error.
  Future<void> deleteVerificationEvidence(List<String> paths) async {
    if (paths.isEmpty) return;
    try {
      await _client.storage.from(teacherVerificationBucket).remove(paths);
    } catch (_) {
      // Best-effort cleanup only — see above.
    }
  }

  /// Uploads [evidence] sequentially, then submits the verification
  /// application via [submitVerificationApplication]. If any upload
  /// fails partway, the already-uploaded objects are deleted
  /// (best-effort) and the RPC is never called; if the RPC rejects the
  /// application, the uploaded objects are likewise deleted so no
  /// orphaned evidence is left behind. The original error is always
  /// rethrown. Sequential uploads avoid racing the bucket's per-object
  /// constraints and let cleanup know exactly what exists.
  Future<TeacherVerificationApplication>
  submitVerificationApplicationWithUploads({
    required List<TeacherVerificationEvidenceFile> evidence,
    String? evidenceNotes,
  }) async {
    final uploadedPaths = <String>[];
    try {
      for (var i = 0; i < evidence.length; i++) {
        final file = evidence[i];
        uploadedPaths.add(
          await uploadVerificationEvidence(
            bytes: file.bytes,
            fileName: file.fileName,
            contentType: file.contentType,
            sequence: i,
          ),
        );
      }
    } catch (_) {
      await deleteVerificationEvidence(uploadedPaths);
      rethrow;
    }
    try {
      return await submitVerificationApplication(
        evidenceStoragePaths: uploadedPaths,
        evidenceNotes: evidenceNotes,
      );
    } catch (_) {
      await deleteVerificationEvidence(uploadedPaths);
      rethrow;
    }
  }

  /// Updates only teacher-editable profile fields. Country, verification
  /// status and identity columns are never sent (server triggers also
  /// reject them — defence in depth).
  Future<void> updateMyProfile({
    required String? professionalTitle,
    required String? biography,
    required String? qualificationSummary,
    required String? administrativeAreaId,
  }) async {
    final userId = _currentUserId;
    await _client
        .from('teacher_profiles')
        .update({
          'professional_title': _emptyToNull(professionalTitle),
          'biography': _emptyToNull(biography),
          'qualification_summary': _emptyToNull(qualificationSummary),
          'administrative_area_id': administrativeAreaId,
        })
        .eq('user_id', userId);
  }

  /// Deactivates (never hard-deletes) one of the teacher's own
  /// specialisations. Scope validity remains server-enforced.
  Future<void> deactivateMySpecialisation(String specialisationId) async {
    await _client
        .from('teacher_specialisations')
        .update({'is_active': false})
        .eq('id', specialisationId)
        .eq('teacher_user_id', _currentUserId);
  }

  /// Own lessons readable under current RLS: drafts and
  /// revision-requested lessons authored by the signed-in teacher.
  /// Submitted/published lessons are intentionally not queried here —
  /// they are not teacher-readable under existing policies.
  /// The nested topic/subject join resolves the subject name for display
  /// only; no new schema objects or permissions are required.
  Future<List<TeacherLessonSummary>> getMyDraftLessons() async {
    final userId = _currentUserId;
    final rows = await _client
        .from('lessons')
        .select('''
          id,
          title,
          status,
          updated_at,
          topics(subject_id, subjects(name))
        ''')
        .eq('author_id', userId)
        .inFilter('status', const ['draft', 'revision_requested'])
        .eq('is_published', false)
        .order('updated_at', ascending: false);
    return rows
        .map((row) => TeacherLessonSummary.fromJson(row))
        .toList(growable: false);
  }

  /// Display-only subject names for the given subject ids, read under the
  /// existing published-subjects RLS policy (Increment 3C.3 scope picker).
  /// Names are never used for authorisation; a missing/unpublished subject
  /// simply resolves to no entry and the picker falls back gracefully.
  Future<Map<String, String>> getPublishedSubjectNames(
    Set<String> subjectIds,
  ) async {
    if (subjectIds.isEmpty) return const {};
    final rows = await _client
        .from('subjects')
        .select('id, name')
        .eq('is_published', true)
        .inFilter('id', subjectIds.toList(growable: false));
    return {for (final row in rows) row['id'] as String: row['name'] as String};
  }

  String? _emptyToNull(String? value) {
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }
}
