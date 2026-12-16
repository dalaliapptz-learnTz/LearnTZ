import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:learntz/features/social/screens/community_feed_screen.dart';
import 'package:learntz/features/social/social_models.dart';
import 'package:learntz/features/social/social_providers.dart';
import 'package:learntz/features/social/social_repository.dart';
import 'package:learntz/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _learnerId = 'learner-1';
const _storagePath = 'learners/learner-1/abc.jpg';
const _parentStoragePath = 'parents/parent-1/abc.jpg';

// 1x1 transparent PNG.
final _pngBytes = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, //
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, //
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, //
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41, //
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00, //
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, //
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, //
  0x42, 0x60, 0x82,
]);

class _FakePickerPlatform extends ImagePickerPlatform {
  List<XFile> picked = const [];
  XFile? cameraImage;
  Object? cameraImageError;
  XFile? video;
  final List<ImageSource> imageSources = [];
  final List<ImageSource> videoSources = [];

  @override
  Future<List<XFile>> getMultiImageWithOptions({
    MultiImagePickerOptions options = const MultiImagePickerOptions(),
  }) async => picked;

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async {
    imageSources.add(source);
    final error = cameraImageError;
    if (error != null) throw error;
    return cameraImage;
  }

  @override
  Future<XFile?> getVideo({
    required ImageSource source,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    Duration? maxDuration,
  }) async {
    videoSources.add(source);
    return video;
  }
}

/// Repository double recording the media pipeline call order.
class _ComposerStubRepository extends SocialRepository {
  _ComposerStubRepository() : super.uninitialized();

  final List<String> calls = [];
  bool verifyFails = false;
  bool attachFailsFirstTime = false;
  bool _attachAttempted = false;

  @override
  Future<String> uploadSocialMediaBytes({
    required String learnerId,
    required List<int> bytes,
    required String declaredMime,
    String? sessionToken,
  }) async {
    calls.add('upload');
    return _storagePath;
  }

  @override
  Future<String> uploadParentSocialMediaBytes({
    required List<int> bytes,
    required String declaredMime,
  }) async {
    calls.add('parentUpload');
    return _parentStoragePath;
  }

  @override
  Future<Map<String, dynamic>> verifyUploadedSocialMedia({
    required String storagePath,
    required String declaredMime,
    String? sessionToken,
    String? thumbnailStoragePath,
  }) async {
    calls.add('verify:$storagePath');
    if (verifyFails) {
      throw const PostgrestException(
        message: 'Learner media verification unauthorized',
        code: '42501',
      );
    }
    return {'status': 'approved', 'media_id': 'media-1'};
  }

  @override
  Future<SocialPost> createPost({
    required String authorLearnerId,
    required String postType,
    required String title,
    required String content,
    String? subjectId,
    String? topicId,
    List<String> tags = const [],
    String? communityId,
    String? sessionToken,
  }) async {
    calls.add('createPost');
    return SocialPost(
      id: 'post-1',
      authorLearnerId: authorLearnerId,
      authorDisplayName: 'Learner',
      authorAvatarPreset: 'owl_scholar',
      postType: postType,
      title: title,
      content: content,
      createdAt: DateTime.utc(2026, 12, 11),
    );
  }

  @override
  Future<SocialPost> publishParentSocialPost({
    required String postType,
    required String title,
    required String content,
    String visibility = 'public',
  }) async {
    calls.add('parentPublish:$visibility');
    return SocialPost(
      id: 'parent-post-1',
      authorLearnerId: '',
      authorParentUserId: 'parent-1',
      authorKind: 'parent',
      authorDisplayName: 'Parent',
      authorAvatarPreset: 'owl_scholar',
      postType: postType,
      title: title,
      content: content,
      createdAt: DateTime.utc(2026, 12, 11),
    );
  }

  @override
  Future<bool> attachMediaToPost({
    required String postId,
    required String learnerId,
    required String mediaId,
    String? sessionToken,
  }) async {
    calls.add('attach:$postId:$mediaId');
    if (attachFailsFirstTime && !_attachAttempted) {
      _attachAttempted = true;
      throw StateError('attach boom');
    }
    return true;
  }

  @override
  Future<bool> attachParentSocialMedia({
    required String postId,
    required String mediaId,
  }) async {
    calls.add('parentAttach:$postId:$mediaId');
    return true;
  }

  @override
  Future<SocialFeedPage> getSocialFeedPage({
    required String viewerLearnerId,
    String scope = 'for_you',
    String? postType,
    String? subjectId,
    String? communityId,
    SocialFeedCursor? cursor,
    int limit = 20,
    String? sessionToken,
    String? authorKind,
    bool includeDemo = true,
  }) async => const SocialFeedPage(posts: [], hasMore: false);
}

class _EmptyFeedNotifier extends SocialFeedNotifier {
  _EmptyFeedNotifier()
    : super((
        viewerId: _learnerId,
        surface: SocialDiscoverySurface.trendingPosts,
        subjectId: null,
        communityId: null,
        sessionToken: null,
        includeDemo: true,
      ));

  @override
  Future<SocialFeedState> build() async => const SocialFeedState();
}

Widget _buildFeed(_ComposerStubRepository repo) {
  return ProviderScope(
    overrides: [
      socialRepositoryProvider.overrideWithValue(repo),
      activeSocialLearnerIdentityProvider.overrideWithValue((
        learnerId: _learnerId,
        sessionToken: null,
        isSessionBased: false,
      )),
      socialFeedV2Provider((
        viewerId: _learnerId,
        surface: SocialDiscoverySurface.trendingPosts,
        subjectId: null,
        communityId: null,
        sessionToken: null,
        includeDemo: true,
      )).overrideWith(() => _EmptyFeedNotifier()),
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const CommunityFeedScreen(),
    ),
  );
}

Widget _buildParentComposer(_ComposerStubRepository repo) => ProviderScope(
  overrides: [socialRepositoryProvider.overrideWithValue(repo)],
  child: MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () => showModalBottomSheet<void>(
            context: context,
            isScrollControlled: true,
            builder: (_) => CreateSocialPostSheet(
              parentUserId: 'parent-1',
              onCreated: () {},
            ),
          ),
          child: const Text('Open Parent Composer'),
        ),
      ),
    ),
  ),
);

Future<void> _openComposer(WidgetTester tester) async {
  await tester.tap(find.text('Ask / Share'));
  await tester.pumpAndSettle();
  expect(find.text('Share with Educational Community'), findsOneWidget);
}

Future<void> _fillForm(WidgetTester tester) async {
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Title / Subject of Discussion'),
    'How do plants make food?',
  );
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Explanation / Question Details'),
    'Photosynthesis converts light energy into food inside leaves.',
  );
  await tester.pump();
}

Future<void> _pickOneImage(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Add photo'));
  await tester.tap(find.text('Add photo'));
  await tester.pumpAndSettle();
  expect(find.text('Photo ready'), findsOneWidget);
}

Future<void> _publish(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Publish to Community'));
  await tester.tap(find.text('Publish to Community'));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakePickerPlatform picker;

  setUp(() {
    picker = _FakePickerPlatform();
    ImagePickerPlatform.instance = picker;
  });

  testWidgets(
    'media failure blocks publish: no post created, composer stays open',
    (tester) async {
      final repo = _ComposerStubRepository()..verifyFails = true;
      picker.picked = [
        XFile.fromData(_pngBytes, name: 'photo.png', mimeType: 'image/png'),
      ];

      await tester.pumpWidget(_buildFeed(repo));
      await tester.pumpAndSettle();
      await _openComposer(tester);
      await _fillForm(tester);
      await _pickOneImage(tester);
      await _publish(tester);

      // Regression: previously the post was created first and published
      // text-only even though verification threw a 401.
      expect(repo.calls.where((c) => c == 'createPost'), isEmpty);
      expect(repo.calls, contains('upload'));
      expect(find.textContaining('nothing was posted'), findsOneWidget);
      expect(find.text('Share with Educational Community'), findsOneWidget);
      // Regression: `$_shortError(e)` interpolated the function tear-off,
      // rendering "(Closure: (Object) => String …(e))" and hiding the real
      // failure. The tile must show the unwrapped server message instead.
      expect(
        find.textContaining('Learner media verification unauthorized'),
        findsWidgets,
      );
      expect(find.textContaining('Closure:'), findsNothing);
      expect(find.textContaining('(e))'), findsNothing);
    },
  );

  testWidgets('media success publishes once and attaches approved media', (
    tester,
  ) async {
    final repo = _ComposerStubRepository();
    picker.picked = [
      XFile.fromData(_pngBytes, name: 'photo.png', mimeType: 'image/png'),
    ];

    await tester.pumpWidget(_buildFeed(repo));
    await tester.pumpAndSettle();
    await _openComposer(tester);
    await _fillForm(tester);
    await _pickOneImage(tester);
    await _publish(tester);

    expect(repo.calls, [
      'upload',
      'verify:$_storagePath',
      'createPost',
      'attach:post-1:media-1',
    ]);
    expect(find.text('Share with Educational Community'), findsNothing);
  });

  testWidgets('Parent image post uses Parent identity and Parent media RPCs', (
    tester,
  ) async {
    final repo = _ComposerStubRepository();
    picker.picked = [
      XFile.fromData(_pngBytes, name: 'photo.png', mimeType: 'image/png'),
    ];
    await tester.pumpWidget(_buildParentComposer(repo));
    await tester.tap(find.text('Open Parent Composer'));
    await tester.pumpAndSettle();
    await _fillForm(tester);
    await _pickOneImage(tester);
    await tester.ensureVisible(find.text('Publish to Parent Social'));
    await tester.tap(find.text('Publish to Parent Social'));
    await tester.pumpAndSettle();
    expect(repo.calls, [
      'parentUpload',
      'verify:$_parentStoragePath',
      'parentPublish:public',
      'parentAttach:parent-post-1:media-1',
    ]);
    expect(find.text('Create a Parent post'), findsNothing);
  });

  testWidgets('attach failure retry reuses the created post (no duplicate)', (
    tester,
  ) async {
    final repo = _ComposerStubRepository()..attachFailsFirstTime = true;
    picker.picked = [
      XFile.fromData(_pngBytes, name: 'photo.png', mimeType: 'image/png'),
    ];

    await tester.pumpWidget(_buildFeed(repo));
    await tester.pumpAndSettle();
    await _openComposer(tester);
    await _fillForm(tester);
    await _pickOneImage(tester);
    await _publish(tester);

    expect(repo.calls.where((c) => c == 'createPost').length, 1);
    expect(find.textContaining('Tap Publish again'), findsOneWidget);

    await _publish(tester);

    // Still one post; second attach succeeds and the sheet closes.
    expect(repo.calls.where((c) => c == 'createPost').length, 1);
    expect(repo.calls.where((c) => c == 'attach:post-1:media-1').length, 2);
    expect(find.text('Share with Educational Community'), findsNothing);
  });

  testWidgets('text-only post still publishes', (tester) async {
    final repo = _ComposerStubRepository();

    await tester.pumpWidget(_buildFeed(repo));
    await tester.pumpAndSettle();
    await _openComposer(tester);
    await _fillForm(tester);
    await _publish(tester);

    expect(repo.calls, ['createPost']);
    expect(find.text('Share with Educational Community'), findsNothing);
  });

  testWidgets('camera photo is enqueued after capture and publishes', (
    tester,
  ) async {
    final repo = _ComposerStubRepository();
    picker.cameraImage = XFile.fromData(
      _pngBytes,
      name: 'capture.png',
      mimeType: 'image/png',
    );

    await tester.pumpWidget(_buildFeed(repo));
    await tester.pumpAndSettle();
    await _openComposer(tester);
    await _fillForm(tester);

    await tester.ensureVisible(find.text('Take photo'));
    await tester.tap(find.text('Take photo'));
    await tester.pumpAndSettle();

    expect(picker.imageSources, [ImageSource.camera]);
    expect(find.text('Photo ready'), findsOneWidget);

    await _publish(tester);
    expect(repo.calls, [
      'upload',
      'verify:$_storagePath',
      'createPost',
      'attach:post-1:media-1',
    ]);
  });

  testWidgets('unavailable camera shows fallback error, composer stays open', (
    tester,
  ) async {
    final repo = _ComposerStubRepository();
    picker.cameraImageError = StateError('no camera');

    await tester.pumpWidget(_buildFeed(repo));
    await tester.pumpAndSettle();
    await _openComposer(tester);
    await _fillForm(tester);

    await tester.ensureVisible(find.text('Take photo'));
    await tester.tap(find.text('Take photo'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Camera is not available'), findsOneWidget);
    expect(find.text('Photo ready'), findsNothing);
    expect(repo.calls, isEmpty);
  });

  testWidgets('record video uses the camera source', (tester) async {
    final repo = _ComposerStubRepository();
    picker.video = XFile.fromData(
      Uint8List.fromList(const [0, 0, 0, 24]),
      name: 'clip.mp4',
      mimeType: 'video/mp4',
    );

    await tester.pumpWidget(_buildFeed(repo));
    await tester.pumpAndSettle();
    await _openComposer(tester);
    await _fillForm(tester);

    await tester.ensureVisible(find.text('Record video'));
    await tester.tap(find.text('Record video'));
    await tester.pumpAndSettle();

    expect(picker.videoSources, [ImageSource.camera]);
    expect(find.text('Video ready'), findsOneWidget);
  });
}
