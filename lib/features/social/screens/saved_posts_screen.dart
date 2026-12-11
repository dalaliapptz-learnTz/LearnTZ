import 'package:learntz/core/config/app_environment.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../social_models.dart';
import '../social_providers.dart';
import '../widgets/social_media_gallery.dart';
import '../widgets/social_post_widgets.dart';

/// Saved (bookmarked) posts, newest first.
class SavedPostsScreen extends ConsumerWidget {
  const SavedPostsScreen({super.key});

  static SocialFeedArgs argsFor(SocialLearnerIdentity identity) => (
    viewerId: identity.learnerId,
    scope: 'for_you',
    postType: null,
    subjectId: null,
    communityId: null,
    sessionToken: identity.sessionToken,
    authorKind: null,
    includeDemo: AppEnvironment.includeDemoInFeed,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final identity = ref.watch(activeSocialLearnerIdentityProvider);
    if (identity == null) {
      return const Scaffold(
        body: Center(child: Text('No active learner selected.')),
      );
    }
    final args = argsFor(identity);
    final savedAsync = ref.watch(savedPostsProvider(args));
    return Scaffold(
      appBar: AppBar(title: const Text('Saved Posts')),
      body: savedAsync.when(
        loading: () => ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: 3,
          separatorBuilder: (_, _) => const SizedBox(height: 16),
          itemBuilder: (_, _) => const SocialPostSkeleton(),
        ),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, size: 48, color: Colors.red),
                const SizedBox(height: 12),
                Text('Could not load saved posts: $err'),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: () => ref.invalidate(savedPostsProvider(args)),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
        data: (posts) {
          if (posts.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.bookmark_border, size: 56, color: Colors.grey),
                    SizedBox(height: 16),
                    Text(
                      'No saved posts yet.',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 8),
                    Text(
                      'Tap the bookmark on any post to keep it here for revision.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(savedPostsProvider(args)),
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: posts.length,
              separatorBuilder: (_, _) => const SizedBox(height: 16),
              itemBuilder: (context, index) =>
                  _SavedPostCard(post: posts[index], identity: identity),
            ),
          );
        },
      ),
    );
  }
}

class _SavedPostCard extends ConsumerWidget {
  final SocialPost post;
  final SocialLearnerIdentity identity;

  const _SavedPostCard({required this.post, required this.identity});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const CircleAvatar(
                  radius: 18,
                  child: Icon(Icons.person, size: 18),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        post.authorDisplayName,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      AuthorKindChip(
                        kind: post.authorKind,
                        isDemo: post.authorIsDemo,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Remove from saved',
                  icon: Icon(Icons.bookmark, color: Colors.amber.shade800),
                  onPressed: () async {
                    try {
                      await ref
                          .read(socialRepositoryProvider)
                          .toggleSavePost(
                            postId: post.id,
                            learnerId: identity.learnerId,
                            sessionToken: identity.sessionToken,
                          );
                      ref.invalidate(
                        savedPostsProvider(SavedPostsScreen.argsFor(identity)),
                      );
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Could not unsave: $e')),
                        );
                      }
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              post.title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Text(post.content),
            if (post.effectiveMedia.isNotEmpty) ...[
              const SizedBox(height: 10),
              SocialMediaGallery(
                media: post.effectiveMedia,
                viewerLearnerId: identity.learnerId,
                sessionToken: identity.sessionToken,
              ),
            ],
            const SizedBox(height: 10),
            Text(
              '${post.likesCount} helpful · ${post.commentsCount} comments · ${post.sharesCount} shares',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
          ],
        ),
      ),
    );
  }
}
