import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/features/social/social_models.dart';
import 'package:learntz/features/social/social_providers.dart';
import 'package:learntz/features/social/social_repository.dart';
import 'package:learntz/features/social/widgets/social_media_gallery.dart';

class _FakeSocialRepo extends SocialRepository {
  bool shouldFail = false;
  bool nextResult = true;
  int calls = 0;

  @override
  Future<Map<String, dynamic>> toggleSchoolPageFollow(
    String schoolPageId,
  ) async {
    calls++;
    if (shouldFail) throw Exception('network error');
    return {'action': nextResult ? 'followed' : 'unfollowed'};
  }

  @override
  Future<Map<String, dynamic>> toggleParentSocialFollow({
    required String targetKind,
    required String targetId,
  }) async {
    calls++;
    if (shouldFail) throw Exception('network error');
    return {'is_following': nextResult};
  }
}

void main() {
  test(
    'GlobalFollowNotifier normalizes learnea->school, syncs globally, and keeps teacher independent',
    () async {
      final repo = _FakeSocialRepo();
      final container = ProviderContainer(
        overrides: [socialRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);

      // Follow LearnEA via 'learnea' kind
      final confirmed = await container
          .read(globalFollowStateProvider.notifier)
          .toggleFollow(
            viewerRole: 'parent',
            targetKind: 'learnea',
            targetId: 'page-ea',
            currentFollowing: false,
          );
      expect(confirmed, isTrue);

      final state = container.read(globalFollowStateProvider);
      expect(state.isFollowing('school', 'page-ea', fallback: false), isTrue);
      expect(state.isFollowing('learnea', 'page-ea', fallback: false), isTrue);

      // School Page follow does NOT follow a teacher ID
      expect(
        state.isFollowing('teacher', 'teacher-1', fallback: false),
        isFalse,
      );

      // Rollback on failure
      repo.shouldFail = true;
      await expectLater(
        () => container.read(globalFollowStateProvider.notifier).toggleFollow(
          viewerRole: 'parent',
          targetKind: 'parent',
          targetId: 'parent-1',
          currentFollowing: false,
        ),
        throwsException,
      );
      expect(
        container
            .read(globalFollowStateProvider)
            .isFollowing('parent', 'parent-1', fallback: false),
        isFalse,
      );
    },
  );

  test('SocialPost effectivePublishedAt falls back to createdAt cleanly', () {
    final created = DateTime.utc(2026, 12, 18, 10, 0);
    final published = DateTime.utc(2026, 12, 18, 12, 30);
    final post = SocialPost(
      id: 'p1',
      authorLearnerId: '',
      authorDisplayName: 'LearnEA',
      authorAvatarPreset: 'school',
      postType: 'resource_share',
      title: 'Update',
      content: 'Body',
      createdAt: created,
      publishedAt: published,
      authorKind: 'learnea',
    );
    expect(post.effectivePublishedAt, published);

    final legacy = SocialPost(
      id: 'p2',
      authorLearnerId: 'l1',
      authorDisplayName: 'Learner',
      authorAvatarPreset: 'owl_scholar',
      postType: 'study_tip',
      title: 'Tip',
      content: 'Body',
      createdAt: created,
    );
    expect(legacy.effectivePublishedAt, created);
  });

  testWidgets('FullscreenVideoPlayerScreen renders close button safely', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: FullscreenVideoPlayerScreen(
          url: 'https://example.com/sample.mp4',
          aspectRatio: 16 / 9,
        ),
      ),
    );
    expect(find.byIcon(Icons.close), findsOneWidget);
  });
}
