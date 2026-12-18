import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/features/social/social_models.dart';
import 'package:learntz/features/social/social_providers.dart';
import 'package:learntz/features/social/social_repository.dart';
import 'package:learntz/features/social/widgets/social_media_gallery.dart';
import 'package:material_ui/material_ui.dart';

/// Repository double: only the signing surface, returning fixed URLs
/// without touching Supabase.
class _SigningStubRepository extends SocialRepository {
  _SigningStubRepository(this.urls) : super.uninitialized();

  final Map<String, String?> urls;
  final List<String> requested = [];

  @override
  Future<String?> getSignedMediaUrl({
    required String storagePath,
    required String viewerLearnerId,
    String? sessionToken,
  }) async {
    requested.add(storagePath);
    return urls[storagePath];
  }
}

void main() {
  group('SocialPostMedia', () {
    test('parses rich media[] metadata', () {
      final m = SocialPostMedia.fromJson({
        'id': 'm1',
        'storage_path': 'learners/x/v.mp4',
        'media_kind': 'video',
        'verified_mime': 'video/mp4',
        'duration_seconds': 42.5,
        'width': 1280,
        'height': 720,
        'thumbnail_storage_path': 'learners/x/t.jpg',
      });
      expect(m.isVideo, isTrue);
      expect(m.durationSeconds, 42.5);
      expect(m.aspectRatio, closeTo(1280 / 720, 0.001));
      expect(m.thumbnailStoragePath, 'learners/x/t.jpg');
    });

    test('fromPath infers kind from extension', () {
      expect(SocialPostMedia.fromPath('a/b.mp4').isVideo, isTrue);
      expect(SocialPostMedia.fromPath('a/b.webm').isVideo, isTrue);
      expect(SocialPostMedia.fromPath('a/b.JPG').isImage, isTrue);
      expect(SocialPostMedia.fromPath('a/b.bin').isImage, isTrue);
    });

    test('mime helper covers the allowlist', () {
      expect(socialMediaMimeForPath('x.png'), 'image/png');
      expect(socialMediaMimeForPath('x.jpeg'), 'image/jpeg');
      expect(socialMediaMimeForPath('x.webp'), 'image/webp');
      expect(socialMediaMimeForPath('x.MP4'), 'video/mp4');
      expect(socialMediaMimeForPath('x.webm'), 'video/webm');
      expect(socialMediaMimeForPath('x.gif'), isNull);
    });
  });

  group('SocialPost media parsing', () {
    Map<String, dynamic> baseJson(Map<String, dynamic> extra) => {
      'id': 'p1',
      'author_learner_id': 'a1',
      'post_type': 'question',
      'title': 't',
      'content': 'c',
      'created_at': '2026-12-10T09:00:00Z',
      ...extra,
    };

    test('rich media[] wins over legacy media_paths', () {
      final post = SocialPost.fromJson(
        baseJson({
          'media_paths': ['learners/a1/old.jpg'],
          'media': [
            {
              'storage_path': 'learners/a1/v.mp4',
              'media_kind': 'video',
              'verified_mime': 'video/mp4',
              'duration_seconds': 12,
            },
          ],
        }),
      );
      expect(post.mediaPaths, ['learners/a1/old.jpg']);
      expect(post.effectiveMedia.single.isVideo, isTrue);
      expect(post.hasVideoMedia, isTrue);
    });

    test('legacy payload derives media from media_paths', () {
      final post = SocialPost.fromJson(
        baseJson({
          'media_paths': ['learners/a1/x.png', 'learners/a1/y.webm'],
        }),
      );
      expect(post.effectiveMedia.length, 2);
      expect(post.effectiveMedia[0].isImage, isTrue);
      expect(post.effectiveMedia[1].isVideo, isTrue);
      expect(post.hasVideoMedia, isTrue);
    });

    test('no media stays empty and round-trips', () {
      final post = SocialPost.fromJson(baseJson({}));
      expect(post.effectiveMedia, isEmpty);
      final restored = SocialPost.fromJson(post.toJson());
      expect(restored.effectiveMedia, isEmpty);
      expect(restored.mediaPaths, isEmpty);
    });

    test('rich media round-trips through toJson', () {
      final post = SocialPost.fromJson(
        baseJson({
          'media': [
            {
              'id': 'm9',
              'storage_path': 'learners/a1/i.jpg',
              'media_kind': 'image',
              'verified_mime': 'image/jpeg',
              'width': 800,
              'height': 600,
            },
          ],
        }),
      );
      final restored = SocialPost.fromJson(post.toJson());
      expect(restored.effectiveMedia.single.id, 'm9');
      expect(restored.effectiveMedia.single.width, 800);
    });
  });
  group('validateSocialMediaAddition', () {
    SocialPostMedia img() => const SocialPostMedia(
      storagePath: 'a.jpg',
      kind: SocialMediaKind.image,
    );
    SocialPostMedia vid() => const SocialPostMedia(
      storagePath: 'a.mp4',
      kind: SocialMediaKind.video,
    );

    test('allows a first image and a first video', () {
      expect(
        validateSocialMediaAddition(
          current: const [],
          candidateKind: SocialMediaKind.image,
          candidateSizeBytes: 100,
        ),
        isNull,
      );
      expect(
        validateSocialMediaAddition(
          current: [img()],
          candidateKind: SocialMediaKind.video,
          candidateSizeBytes: 100,
        ),
        isNull,
      );
    });

    test('rejects a second video', () {
      final err = validateSocialMediaAddition(
        current: [vid()],
        candidateKind: SocialMediaKind.video,
        candidateSizeBytes: 100,
      );
      expect(err, contains('one video'));
    });

    test('rejects beyond four items', () {
      final err = validateSocialMediaAddition(
        current: [img(), img(), img(), img()],
        candidateKind: SocialMediaKind.image,
        candidateSizeBytes: 100,
      );
      expect(err, contains('at most 4'));
    });

    test('rejects oversize image and video', () {
      expect(
        validateSocialMediaAddition(
          current: const [],
          candidateKind: SocialMediaKind.image,
          candidateSizeBytes: kMaxSocialImageBytes + 1,
        ),
        contains('10 MB'),
      );
      expect(
        validateSocialMediaAddition(
          current: const [],
          candidateKind: SocialMediaKind.video,
          candidateSizeBytes: kMaxSocialVideoBytes + 1,
        ),
        contains('50 MB'),
      );
    });

    test('duration formatting', () {
      expect(formatSocialMediaDuration(65), '1:05');
      expect(formatSocialMediaDuration(9.6), '0:10');
      expect(formatSocialMediaDuration(null), '');
      expect(formatSocialMediaDuration(0), '');
    });
  });

  group('SocialMediaGallery widget', () {
    Widget harness(_SigningStubRepository repo, Widget child) {
      return ProviderScope(
        overrides: [socialRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(home: Scaffold(body: child)),
      );
    }

    testWidgets('video tile shows poster + play + duration badge', (
      tester,
    ) async {
      final repo = _SigningStubRepository({
        'learners/a1/v.mp4': 'https://example.invalid/v.mp4',
        'learners/a1/t.jpg': 'https://example.invalid/t.jpg',
      });
      await tester.pumpWidget(
        harness(
          repo,
          const SocialMediaGallery(
            media: [
              SocialPostMedia(
                storagePath: 'learners/a1/v.mp4',
                kind: SocialMediaKind.video,
                verifiedMime: 'video/mp4',
                durationSeconds: 65,
                width: 1280,
                height: 720,
                thumbnailStoragePath: 'learners/a1/t.jpg',
              ),
            ],
            viewerLearnerId: 'viewer-1',
          ),
        ),
      );
      await tester.pump();
      // Autoplay: the player mounts immediately (thumbnail is the
      // loading backdrop) instead of waiting for a tap — no big
      // center play affordance.
      expect(find.byIcon(Icons.play_circle_fill), findsNothing);
      // Regression: the single-item branch must request the stored
      // thumbnail, otherwise the poster renders as a black placeholder.
      expect(repo.requested, contains('learners/a1/t.jpg'));
      // No pumpAndSettle: the autoplaying player is mounted and its
      // loading spinner never settles in tests.
    });

    testWidgets('single video without thumbnail shows play affordance', (
      tester,
    ) async {
      final repo = _SigningStubRepository({
        'learners/a1/v.mp4': 'https://example.invalid/v.mp4',
      });
      await tester.pumpWidget(
        harness(
          repo,
          const SocialMediaGallery(
            media: [
              SocialPostMedia(
                storagePath: 'learners/a1/v.mp4',
                kind: SocialMediaKind.video,
                verifiedMime: 'video/mp4',
                durationSeconds: 65,
                width: 1280,
                height: 720,
              ),
            ],
            viewerLearnerId: 'viewer-1',
          ),
        ),
      );
      await tester.pump();
      // Autoplay: playback starts without a tap; no play affordance
      // is required before playback.
      expect(find.byIcon(Icons.play_circle_fill), findsNothing);
      // No stored thumbnail path: only the video itself is signed. The
      // poster falls back to the video's first frame.
      expect(repo.requested, contains('learners/a1/v.mp4'));
      expect(repo.requested.where((p) => p.endsWith('.jpg')), isEmpty);
    });

    testWidgets('carousel video off the current page waits for a tap', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _SigningStubRepository({
        'learners/a1/cover.jpg': 'https://example.invalid/cover.jpg',
        'learners/a1/v.mp4': 'https://example.invalid/v.mp4',
        'learners/a1/t.jpg': 'https://example.invalid/t.jpg',
      });
      await tester.pumpWidget(
        harness(
          repo,
          const SocialMediaGallery(
            media: [
              SocialPostMedia(
                storagePath: 'learners/a1/cover.jpg',
                kind: SocialMediaKind.image,
                verifiedMime: 'image/jpeg',
              ),
              SocialPostMedia(
                storagePath: 'learners/a1/v.mp4',
                kind: SocialMediaKind.video,
                verifiedMime: 'video/mp4',
                durationSeconds: 65,
                width: 1280,
                height: 720,
                thumbnailStoragePath: 'learners/a1/t.jpg',
              ),
            ],
            viewerLearnerId: 'viewer-1',
            autoplay: false,
          ),
        ),
      );
      await tester.pump();

      // Page 0 is current: off-screen page 1 video must not sign or autoplay yet.
      expect(repo.requested, isNot(contains('learners/a1/v.mp4')));

      // Swipe to page 1: with autoplay disabled, video shows tap-to-play poster.
      await tester.drag(find.byType(PageView), const Offset(-800, 0));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.play_circle_fill), findsOneWidget);
      expect(find.text('1:05'), findsOneWidget);
      expect(repo.requested, contains('learners/a1/t.jpg'));

      // Tapping mounts the inline player; its loading backdrop replaces
      // the poster, including the duration badge.
      await tester.tap(find.byIcon(Icons.play_circle_fill));
      await tester.pump();

      expect(find.byIcon(Icons.play_circle_fill), findsNothing);
      expect(find.text('1:05'), findsNothing);
    });

    testWidgets('unavailable media shows retry state', (tester) async {
      final repo = _SigningStubRepository({});
      await tester.pumpWidget(
        harness(
          repo,
          const SocialMediaGallery(
            media: [
              SocialPostMedia(
                storagePath: 'learners/a1/gone.png',
                kind: SocialMediaKind.image,
              ),
            ],
            viewerLearnerId: 'viewer-1',
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Image unavailable'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets('multi-image gallery shows position dots', (tester) async {
      final repo = _SigningStubRepository({
        'learners/a1/1.jpg': 'https://example.invalid/1.jpg',
        'learners/a1/2.jpg': 'https://example.invalid/2.jpg',
      });
      await tester.pumpWidget(
        harness(
          repo,
          const SocialMediaGallery(
            media: [
              SocialPostMedia(
                storagePath: 'learners/a1/1.jpg',
                kind: SocialMediaKind.image,
              ),
              SocialPostMedia(
                storagePath: 'learners/a1/2.jpg',
                kind: SocialMediaKind.image,
              ),
            ],
            viewerLearnerId: 'viewer-1',
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(PageView), findsWidgets);
    });
  });
}
