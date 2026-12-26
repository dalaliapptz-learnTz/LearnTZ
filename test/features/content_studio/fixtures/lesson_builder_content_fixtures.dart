import 'package:learntz/features/content_studio/lesson_authoring_models.dart';

/// Deterministic content-block fixtures for the 4 Simple Lesson Builder types,
/// mixed content, legacy blocks, and invalid file/media scenarios.
///
/// Every method returns fresh mutable lists/instances for strict test isolation.
abstract final class LessonBuilderContentFixtures {
  static LessonContentBlock videoBlock({String id = 'blk-video-1'}) =>
      LessonContentBlock(
        id: id,
        type: LessonContentBlockType.video,
        title: 'Reading Comprehension Video',
        content: 'Short guided introduction to finding the main idea.',
        mediaAssetId: 'asset-video-1',
        mediaUrl: 'lesson-media/teachers/u1/reading_intro.mp4',
        caption: 'Duration: 4 min',
      );

  static LessonContentBlock presentationPdfBlock({String id = 'blk-pres-pdf'}) =>
      LessonContentBlock(
        id: id,
        type: LessonContentBlockType.presentation,
        title: 'Main Ideas Slides (PDF)',
        content: 'Structured classroom slides covering key clues.',
        mediaAssetId: 'asset-pres-pdf',
        mediaUrl: 'lesson-media/teachers/u1/main_ideas.pdf',
        caption: '10 slides · PDF',
      );

  static LessonContentBlock presentationPptBlock({String id = 'blk-pres-ppt'}) =>
      LessonContentBlock(
        id: id,
        type: LessonContentBlockType.presentation,
        title: 'Main Ideas Deck (PPT)',
        content: 'Legacy PowerPoint slides.',
        mediaAssetId: 'asset-pres-ppt',
        mediaUrl: 'lesson-media/teachers/u1/main_ideas.ppt',
        caption: '8 slides · PPT',
      );

  static LessonContentBlock presentationPptxBlock({
    String id = 'blk-pres-pptx',
  }) =>
      LessonContentBlock(
        id: id,
        type: LessonContentBlockType.presentation,
        title: 'Main Ideas Deck (PPTX)',
        content: 'Modern PowerPoint slides with examples.',
        mediaAssetId: 'asset-pres-pptx',
        mediaUrl: 'lesson-media/teachers/u1/main_ideas.pptx',
        caption: '12 slides · PPTX',
      );

  static LessonContentBlock imageBlock({
    String id = 'blk-img-1',
    String title = 'Story Map Diagram',
    String caption = 'Visual guide to topic sentence and details',
  }) =>
      LessonContentBlock(
        id: id,
        type: LessonContentBlockType.image,
        title: title,
        content: 'Use this visual to spot the main idea.',
        mediaAssetId: 'asset-$id',
        mediaUrl: 'lesson-media/teachers/u1/$id.png',
        caption: caption,
        altText: caption,
      );

  static List<LessonContentBlock> multipleImagesBlock() => [
        imageBlock(
          id: 'blk-img-1',
          title: 'Step 1: Read the Title',
          caption: 'First clue to the main idea',
        ),
        imageBlock(
          id: 'blk-img-2',
          title: 'Step 2: Find Repeated Words',
          caption: 'Highlight repeated key words',
        ),
      ];

  static LessonContentBlock textBlock({String id = 'blk-text-1'}) =>
      LessonContentBlock(
        id: id,
        type: LessonContentBlockType.textExplanation,
        title: 'Understanding Main Ideas',
        content:
            '# Main Idea\n\nThe main idea tells what a passage is mostly about.\n\n- Look at the title\n- Read the first and last sentences',
      );

  /// Ordered mixed lesson: 1. Video, 2. Presentation, 3. Image, 4. Text.
  static List<LessonContentBlock> mixedContentBlocks() => [
        videoBlock(),
        presentationPptxBlock(),
        imageBlock(),
        textBlock(),
      ];

  /// Reordered mixed lesson: 1. Text, 2. Video, 3. Presentation, 4. Image.
  static List<LessonContentBlock> reorderedMixedContentBlocks() => [
        textBlock(),
        videoBlock(),
        presentationPptxBlock(),
        imageBlock(),
      ];

  /// Legacy blocks from the previous 12-type authoring studio.
  static List<LessonContentBlock> legacyContentBlocks() => const [
        LessonContentBlock(
          id: 'blk-leg-1',
          type: LessonContentBlockType.workedExample,
          title: 'Worked Example',
          content: 'Sample paragraph analysed sentence by sentence.',
        ),
        LessonContentBlock(
          id: 'blk-leg-2',
          type: LessonContentBlockType.keyVocabulary,
          title: 'Key Vocabulary',
          content: 'Main idea, supporting detail, summary.',
        ),
        LessonContentBlock(
          id: 'blk-leg-3',
          type: LessonContentBlockType.summary,
          title: 'Lesson Summary',
          content: 'Combine the title and repeated clues to state the main idea.',
        ),
      ];

  /// Invalid fixtures for negative validation tests.
  static const List<String> unsupportedExtensions = [
    'exe',
    'zip',
    'bat',
    'docx',
    'key',
  ];

  static const int oversizedFileBytes = 26214401; // 25 MB + 1 byte

  static LessonContentBlock emptyTextBlock() => const LessonContentBlock(
        id: 'blk-invalid-empty',
        type: LessonContentBlockType.textExplanation,
        title: 'Empty Notes',
        content: '   ',
      );

  static LessonContentBlock missingMediaUrlBlock() => const LessonContentBlock(
        id: 'blk-invalid-media',
        type: LessonContentBlockType.video,
        title: 'Video Without URL',
        content: 'Missing file reference.',
        mediaUrl: '',
      );
}
