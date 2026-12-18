import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/core/widgets/media/learntz_media.dart';
import 'package:material_ui/material_ui.dart';

// 1x1 transparent PNG bytes for deterministic offline/memory rendering tests.
final _kPng1x1 = Uint8List.fromList(<int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

void main() {
  testWidgets('LearnTZImage defaults to BoxFit.contain and opens LearnTZImageViewer', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LearnTZImage(
            imageUrl: '',
            memoryBytes: _kPng1x1,
            aspectRatio: 9 / 16,
            semanticLabel: 'Portrait study diagram',
          ),
        ),
      ),
    );

    final imageWidget = tester.widget<Image>(find.byType(Image));
    expect(imageWidget.fit, BoxFit.contain);

    await tester.tap(find.byType(LearnTZImage));
    await tester.pumpAndSettle();
    expect(find.byType(LearnTZImageViewer), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.byType(LearnTZImageViewer), findsNothing);
  });

  testWidgets('LearnTZImage shows LearnTZImageError for invalid URL', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: LearnTZImage(imageUrl: 'not-a-valid-url'),
        ),
      ),
    );
    expect(find.byType(LearnTZImageError), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets(
    'LearnTZImageCarousel handles empty, single-image, and multi-image navigation',
    (tester) async {
      // Empty
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: LearnTZImageCarousel(items: [])),
        ),
      );
      expect(find.byType(PageView), findsNothing);

      // Single item -> no arrows or counter
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LearnTZImageCarousel(
              items: [
                LearnTZMediaItem(
                  bytes: _kPng1x1,
                  sourceType: LearnTZMediaSourceType.memory,
                ),
              ],
            ),
          ),
        ),
      );
      expect(find.byType(PageView), findsNothing);
      expect(find.byIcon(Icons.chevron_right), findsNothing);

      // Multi-item -> counter, arrows, onPageChanged
      int lastPage = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LearnTZImageCarousel(
              items: [
                LearnTZMediaItem(
                  bytes: _kPng1x1,
                  sourceType: LearnTZMediaSourceType.memory,
                  aspectRatio: 16 / 9,
                ),
                LearnTZMediaItem(
                  bytes: _kPng1x1,
                  sourceType: LearnTZMediaSourceType.memory,
                  aspectRatio: 9 / 16,
                ),
                LearnTZMediaItem(
                  bytes: _kPng1x1,
                  sourceType: LearnTZMediaSourceType.memory,
                  aspectRatio: 1,
                ),
              ],
              onPageChanged: (i) => lastPage = i,
            ),
          ),
        ),
      );
      expect(find.text('1/3'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.chevron_right));
      await tester.pumpAndSettle();
      expect(lastPage, 1);
      expect(find.text('2/3'), findsOneWidget);
    },
  );

  testWidgets('LearnTZAvatarImage renders fallback initials when URL is empty', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: LearnTZAvatarImage(fallbackText: 'Amina'),
        ),
      ),
    );
    expect(find.text('A'), findsOneWidget);
  });
}
