import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/auth/auth_repository.dart';
import 'teacher_models.dart';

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
