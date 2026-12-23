import 'lesson_builder_content_fixtures.dart';

/// Deterministic publication-lifecycle fixtures matching LearnTZ workflow
/// statuses and backend governance rules.
abstract final class LessonBuilderWorkflowFixtures {
  static Map<String, dynamic> emptyLesson() => {
        'id': 'lesson-empty-1',
        'title': '',
        'summary': '',
        'workflow_status': 'draft',
        'is_published': false,
        'version_number': 1,
        'estimated_minutes': 20,
        'content_blocks': <Map<String, dynamic>>[],
      };

  static Map<String, dynamic> partiallyCompletedLesson() => {
        'id': 'lesson-partial-1',
        'title': 'Finding Main Ideas',
        'summary': 'Draft in progress',
        'workflow_status': 'draft',
        'is_published': false,
        'version_number': 1,
        'estimated_minutes': 25,
        'content_blocks': <Map<String, dynamic>>[],
      };

  static Map<String, dynamic> validDraftLesson() => {
        'id': 'lesson-valid-1',
        'title': 'Finding Main Ideas in Short Passages',
        'summary': 'Learn to identify topic sentences and key clues.',
        'workflow_status': 'draft',
        'is_published': false,
        'version_number': 1,
        'estimated_minutes': 25,
        'content_blocks': LessonBuilderContentFixtures.mixedContentBlocks()
            .map((b) => b.toJson())
            .toList(),
      };

  static Map<String, dynamic> submittedLesson() => {
        ...validDraftLesson(),
        'id': 'lesson-submitted-1',
        'workflow_status': 'in_review',
        'is_published': false,
      };

  static Map<String, dynamic> changesRequestedLesson() => {
        ...validDraftLesson(),
        'id': 'lesson-changes-1',
        'workflow_status': 'changes_requested',
        'is_published': false,
      };

  static Map<String, dynamic> approvedLesson() => {
        ...validDraftLesson(),
        'id': 'lesson-approved-1',
        'workflow_status': 'approved',
        'is_published': false,
      };

  static Map<String, dynamic> publishedLesson() => {
        ...validDraftLesson(),
        'id': 'lesson-published-1',
        'workflow_status': 'published',
        'is_published': true,
      };

  static Map<String, dynamic> invalidPublicationLesson() => {
        'id': 'lesson-invalid-pub-1',
        'title': 'Unaligned Draft',
        'summary': '',
        'workflow_status': 'draft',
        'is_published': false,
        'version_number': 1,
        'estimated_minutes': 20,
        'specific_competence_id': null,
        'content_blocks': <Map<String, dynamic>>[],
      };
}
