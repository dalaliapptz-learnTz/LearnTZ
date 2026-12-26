import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/features/content_studio/lesson_authoring_models.dart'
    as authoring;
import 'package:learntz/features/learning/learning_models.dart';

void main() {
  group('Learner LessonContentBlock presentation deserialization', () {
    test('preserves authoring-created presentation fields across JSON', () {
      const authored = authoring.LessonContentBlock(
        id: 'pres-1',
        type: authoring.LessonContentBlockType.presentation,
        title: 'Fractions Slides',
        content: 'Step-by-step visual explanation of fractions.',
        mediaAssetId: '11111111-1111-1111-1111-111111111111',
        mediaUrl: 'lesson-media/teachers/u1/fractions.pptx',
        caption: '12 slides · PPTX',
        altText: 'Fractions deck',
      );

      final learnerBlock = LessonContentBlock.fromJson(authored.toJson());
      expect(learnerBlock.type, 'presentation');
      expect(learnerBlock.title, 'Fractions Slides');
      expect(
        learnerBlock.content,
        'Step-by-step visual explanation of fractions.',
      );
      expect(learnerBlock.mediaAssetId, '11111111-1111-1111-1111-111111111111');
      expect(learnerBlock.mediaUrl, 'lesson-media/teachers/u1/fractions.pptx');
      expect(learnerBlock.caption, '12 slides · PPTX');
      expect(learnerBlock.altText, 'Fractions deck');
    });

    test('handles PDF, PPT, and PPTX with missing optional fields safely', () {
      for (final path in [
        'lesson-media/teachers/u1/slides.pdf',
        'lesson-media/teachers/u1/slides.ppt',
        'lesson-media/teachers/u1/slides.pptx',
      ]) {
        final block = LessonContentBlock.fromJson({
          'type': 'presentation',
          'title': 'Deck',
          'media_url': path,
        });
        expect(block.mediaUrl, path);
        expect(block.mediaAssetId, isNull);
        expect(block.content, isNull);
        expect(block.caption, isNull);
      }
    });

    test('preserves legacy body and existing block types', () {
      final legacy = LessonContentBlock.fromJson({
        'type': 'markdown',
        'body': 'Legacy markdown body',
      });
      expect(legacy.type, 'markdown');
      expect(legacy.body, 'Legacy markdown body');
      expect(legacy.mediaUrl, isNull);
    });
  });

  group('classifyPresentationMediaRef HTTPS hardening', () {
    test('treats internal lesson-media and relative paths as storage paths', () {
      expect(
        classifyPresentationMediaRef('lesson-media/teachers/u1/deck.pdf'),
        isNull,
      );
      expect(classifyPresentationMediaRef('teachers/u1/deck.pptx'), isNull);
      expect(classifyPresentationMediaRef('tz/std4/slides.ppt'), isNull);
    });

    test('accepts valid HTTPS external URLs', () {
      final uri = classifyPresentationMediaRef(
        'https://cdn.example.org/lessons/fractions.pdf',
      );
      expect(uri, isNotNull);
      expect(uri!.scheme, 'https');
      expect(uri.host, 'cdn.example.org');
    });

    test('rejects HTTP, unsupported schemes, empty, and malformed URLs', () {
      for (final bad in [
        'http://cdn.example.org/fractions.pdf',
        'javascript:alert(1)',
        'file:///etc/passwd',
        'ftp://example.org/deck.pptx',
        'data:text/html,<script>alert(1)</script>',
        'https://',
        '',
        '   ',
      ]) {
        expect(
          () => classifyPresentationMediaRef(bad),
          throwsA(isA<FormatException>()),
          reason: 'Expected FormatException for "$bad"',
        );
      }
    });
  });
}
