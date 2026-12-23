import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/features/content_studio/lesson_authoring_models.dart';
import 'package:learntz/features/content_studio/lesson_authoring_repository.dart';
import 'package:learntz/features/content_studio/widgets/lesson_preview_pane.dart';
import 'package:learntz/features/content_studio/widgets/simple_lesson_builder_widgets.dart';
import 'package:material_ui/material_ui.dart';

import 'fixtures/lesson_builder_test_factory.dart';

void main() {
  group('User & authorization fixtures', () {
    test('verifiedTeacher has teacher_author mode without staff publish rights', () {
      final caps = LessonBuilderUserFixtures.verifiedTeacher();
      expect(caps.authenticated, isTrue);
      expect(caps.isTeacherAuthor, isTrue);
      expect(caps.canAuthorContent, isTrue);
      expect(caps.isStaffAuthor, isFalse);
      expect(caps.canPublish, isFalse);
    });

    test('pending, rejected, no-authoring, unauthorized, and learner cannot author', () {
      final blocked = [
        LessonBuilderUserFixtures.pendingTeacher(),
        LessonBuilderUserFixtures.rejectedTeacher(),
        LessonBuilderUserFixtures.verifiedTeacherNoAuthoring(),
        LessonBuilderUserFixtures.unauthorizedUser(),
        LessonBuilderUserFixtures.learner(),
      ];
      for (final caps in blocked) {
        expect(caps.canAuthorContent, isFalse);
        expect(caps.canPublish, isFalse);
      }
    });

    test('staffAdmin preserves full studio authoring & publish rights', () {
      final caps = LessonBuilderUserFixtures.staffAdmin();
      expect(caps.isStaffAuthor, isTrue);
      expect(caps.canAuthorContent, isTrue);
      expect(caps.canReview, isTrue);
      expect(caps.canApprove, isTrue);
      expect(caps.canPublish, isTrue);
    });
  });

  group('Curriculum & content fixtures', () {
    test('valid, alternative, missing-competence, and incompatible chains behave as expected', () {
      final valid = LessonBuilderCurriculumFixtures.validCurriculumChain();
      expect(valid.countryCode, 'TZ');
      expect(valid.curriculumName, 'TIE');
      expect(valid.specificCompetenceId, isNotNull);

      final altSub = LessonBuilderCurriculumFixtures.alternativeSubjectChain();
      expect(altSub.subjectId, isNot(valid.subjectId));

      final altClass = LessonBuilderCurriculumFixtures.alternativeClassChain();
      expect(altClass.gradeId, isNot(valid.gradeId));

      final missing = LessonBuilderCurriculumFixtures.missingSpecificCompetence();
      expect(missing.specificCompetenceId, isNull);

      final bad = LessonBuilderCurriculumFixtures.incompatibleCurriculumChain();
      expect(bad.educationLevelId, 'lvl-ke-secondary');
      expect(bad.curriculumId, 'curr-tz-tie');
    });

    test('presentation PDF, PPT, and PPTX blocks round-trip through JSON', () {
      for (final block in [
        LessonBuilderContentFixtures.presentationPdfBlock(),
        LessonBuilderContentFixtures.presentationPptBlock(),
        LessonBuilderContentFixtures.presentationPptxBlock(),
      ]) {
        final json = block.toJson();
        expect(json['type'], 'presentation');
        final decoded = LessonContentBlock.fromJson(json);
        expect(decoded.type, LessonContentBlockType.presentation);
        expect(decoded.mediaUrl, block.mediaUrl);
      }
    });

    test('allowedExtensions accepts video, presentations, images and rejects invalid files', () {
      expect(
        LessonAuthoringRepository.allowedExtensions,
        containsAll(['mp4', 'webm', 'ppt', 'pptx', 'pdf', 'png', 'jpg', 'jpeg', 'webp']),
      );
      for (final ext in LessonBuilderContentFixtures.unsupportedExtensions) {
        expect(LessonAuthoringRepository.allowedExtensions.contains(ext), isFalse);
      }
      expect(
        LessonBuilderContentFixtures.oversizedFileBytes,
        greaterThan(LessonAuthoringRepository.maxMediaFileSizeBytes),
      );
    });

    test('legacy blocks remain readable alongside mixed-content blocks', () {
      final legacy = LessonBuilderContentFixtures.legacyContentBlocks();
      expect(legacy.map((b) => b.type), containsAll([
        LessonContentBlockType.workedExample,
        LessonContentBlockType.keyVocabulary,
        LessonContentBlockType.summary,
      ]));
      final mixed = LessonBuilderContentFixtures.mixedContentBlocks();
      final reordered = LessonBuilderContentFixtures.reorderedMixedContentBlocks();
      expect(mixed.map((b) => b.type).toList(), [
        LessonContentBlockType.video,
        LessonContentBlockType.presentation,
        LessonContentBlockType.image,
        LessonContentBlockType.textExplanation,
      ]);
      expect(reordered.map((b) => b.type).toList(), [
        LessonContentBlockType.textExplanation,
        LessonContentBlockType.video,
        LessonContentBlockType.presentation,
        LessonContentBlockType.image,
      ]);
    });
  });

  group('FakeLessonBuilderRepository workflow & error scenarios', () {
    late FakeLessonBuilderRepository repo;

    setUp(() {
      repo = FakeLessonBuilderRepository();
    });

    test('saves mixed content in exact display order and transitions to in_review', () async {
      final blocks = LessonBuilderContentFixtures.reorderedMixedContentBlocks();
      final saved = await repo.saveDraft(
        countryCode: 'TZ',
        curriculumId: 'curr-tz-tie',
        educationLevelId: 'lvl-tz-primary',
        gradeId: 'grd-tz-std4',
        subjectId: 'sub-tz-eng-std4',
        mainCompetenceId: 'mc-tz-eng-read',
        specificCompetenceId: 'sc-tz-eng-main-idea',
        topicId: 'top-tz-eng-comprehension',
        title: 'Finding Main Ideas',
        bodyMarkdown: '',
        contentBlocks: blocks,
      );
      expect(saved['workflow_status'], 'draft');
      expect(repo.lastSavedBlocks.map((b) => b.id).toList(), blocks.map((b) => b.id).toList());

      final submitted = await repo.transitionWorkflow(
        lessonId: saved['id'] as String,
        action: 'submit_for_review',
      );
      expect(submitted['workflow_status'], 'in_review');
      expect(submitted['is_published'], isFalse);
    });

    test('propagates permission denial and validation errors', () async {
      repo.throwOnSave = StateError('Permission denied');
      expect(
        () => repo.saveDraft(
          countryCode: 'TZ',
          curriculumId: 'curr-tz-tie',
          educationLevelId: 'lvl-tz-primary',
          gradeId: 'grd-tz-std4',
          subjectId: 'sub-tz-eng-std4',
          mainCompetenceId: 'mc-tz-eng-read',
          specificCompetenceId: 'sc-tz-eng-main-idea',
          topicId: 'top-tz-eng-comprehension',
          title: 'Blocked Draft',
          bodyMarkdown: '',
        ),
        throwsA(isA<StateError>()),
      );
      repo.resetCounters();
      expect(repo.saveCalls, 0);
      expect(repo.throwOnSave, isNull);
    });

    test('workflow fixtures expose all lifecycle statuses', () {
      expect(LessonBuilderWorkflowFixtures.emptyLesson()['workflow_status'], 'draft');
      expect(LessonBuilderWorkflowFixtures.partiallyCompletedLesson()['workflow_status'], 'draft');
      expect(LessonBuilderWorkflowFixtures.validDraftLesson()['workflow_status'], 'draft');
      expect(LessonBuilderWorkflowFixtures.submittedLesson()['workflow_status'], 'in_review');
      expect(LessonBuilderWorkflowFixtures.changesRequestedLesson()['workflow_status'], 'changes_requested');
      expect(LessonBuilderWorkflowFixtures.approvedLesson()['workflow_status'], 'approved');
      expect(LessonBuilderWorkflowFixtures.publishedLesson()['is_published'], isTrue);
      expect(LessonBuilderWorkflowFixtures.invalidPublicationLesson()['specific_competence_id'], isNull);
    });
  });

  group('Simple Lesson Builder widgets', () {
    testWidgets('SimpleLessonStepHeader renders 3 steps and handles tap', (tester) async {
      int? tapped;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SimpleLessonStepHeader(
              currentStep: 0,
              canOpenStep2: true,
              canOpenStep3: true,
              onStepSelected: (i) => tapped = i,
            ),
          ),
        ),
      );
      expect(find.byKey(const Key('simple-builder-step-0')), findsOneWidget);
      expect(find.byKey(const Key('simple-builder-step-1')), findsOneWidget);
      expect(find.byKey(const Key('simple-builder-step-2')), findsOneWidget);
      await tester.tap(find.byKey(const Key('simple-builder-step-1')));
      expect(tapped, 1);
    });

    testWidgets('SimpleBlockAddBar exposes exactly the 4 primary content types', (tester) async {
      final added = <LessonContentBlockType>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SimpleBlockAddBar(onAddBlock: added.add),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('simple-add-video-block')));
      await tester.tap(find.byKey(const Key('simple-add-presentation-block')));
      await tester.tap(find.byKey(const Key('simple-add-image-block')));
      await tester.tap(find.byKey(const Key('simple-add-text-block')));
      expect(added, [
        LessonContentBlockType.video,
        LessonContentBlockType.presentation,
        LessonContentBlockType.image,
        LessonContentBlockType.textExplanation,
      ]);
    });

    testWidgets('SimpleLessonContentBlockCard triggers move up, move down, edit, and delete', (tester) async {
      final events = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SimpleLessonContentBlockCard(
              block: LessonBuilderContentFixtures.presentationPptxBlock(),
              index: 1,
              totalCount: 3,
              onMoveUp: () => events.add('up'),
              onMoveDown: () => events.add('down'),
              onEdit: () => events.add('edit'),
              onDelete: () => events.add('delete'),
            ),
          ),
        ),
      );
      await tester.tap(find.byTooltip('Move up'));
      await tester.tap(find.byTooltip('Move down'));
      await tester.tap(find.byTooltip('Edit'));
      await tester.tap(find.byTooltip('Remove'));
      expect(events, ['up', 'down', 'edit', 'delete']);
    });

    testWidgets('SimpleTextFormattingToolbar inserts markdown snippets', (tester) async {
      final inserted = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SimpleTextFormattingToolbar(onInsert: inserted.add),
          ),
        ),
      );
      await tester.tap(find.text('H1'));
      await tester.tap(find.text('B'));
      await tester.tap(find.text('• List'));
      expect(inserted, containsAll(['\n# Heading\n', '**bold text**', '\n- Point 1\n- Point 2\n']));
    });

    testWidgets('SimpleLessonValidationSummary shows checklist and status', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SimpleLessonValidationSummary(
              hasCurriculum: true,
              hasTitle: true,
              hasContent: false,
              workflowStatus: 'draft',
              isPublished: false,
            ),
          ),
        ),
      );
      expect(find.text('Draft'), findsOneWidget);
      expect(find.text('Curriculum & competence selected'), findsOneWidget);
      expect(find.text('Lesson title provided'), findsOneWidget);
      expect(find.text('At least one content block added'), findsOneWidget);
    });

    testWidgets('LessonPreviewPane renders presentation and mixed blocks cleanly', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: LessonPreviewPane(
                title: 'Finding Main Ideas',
                shortDescription: 'Learn halves and quarters.',
                breadcrumb: 'TZ > Primary > Std 4 > English',
                estimatedMinutes: 25,
                languageCode: 'en',
                difficultyLevel: 'standard',
                lessonType: 'core_instruction',
                learningObjectives: const [],
                learningOutcomes: const [],
                contentBlocks: LessonBuilderContentFixtures.mixedContentBlocks(),
                activities: const [],
                questions: const [],
              ),
            ),
          ),
        ),
      );
      expect(find.text('Reading Comprehension Video'), findsOneWidget);
      expect(find.text('Main Ideas Deck (PPTX)'), findsOneWidget);
      expect(find.text('Story Map Diagram'), findsOneWidget);
      expect(find.text('Understanding Main Ideas'), findsOneWidget);
      expect(find.byIcon(Icons.slideshow_outlined), findsOneWidget);
    });
  });
}
