import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learntz/core/config/app_environment.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design_system/tokens/design_tokens.dart';
import '../../../core/routing/app_navigator.dart';
import '../../../core/routing/app_router.dart';
import '../social_models.dart';
import '../social_providers.dart';
import '../widgets/social_comments_sheet.dart';
import '../widgets/social_post_widgets.dart';
import '../widgets/social_saved_widgets.dart';
import '../widgets/social_sheet_chrome.dart';

/// DS3 saved (bookmarked) posts: preset-avatar cards grouped by post type
/// with a client-side type filter, open-original via the comments sheet,
/// share via the DS3 share sheet, and unsave via `toggle_save_post`.
class SavedPostsScreen extends ConsumerStatefulWidget {
  const SavedPostsScreen({super.key});

  static SocialFeedArgs argsFor(SocialLearnerIdentity identity) => (
    viewerId: identity.learnerId,
    surface: SocialDiscoverySurface.trendingPosts,
    subjectId: null,
    communityId: null,
    sessionToken: identity.sessionToken,
    includeDemo: AppEnvironment.includeDemoInFeed,
  );

  @override
  ConsumerState<SavedPostsScreen> createState() => _SavedPostsScreenState();
}

class _SavedPostsScreenState extends ConsumerState<SavedPostsScreen> {
  String? _selectedType;
  final Set<String> _removing = {};

  /// Author-keyed follow overrides: `savedPostsProvider` is a plain
  /// `FutureProvider.family` (no local state), so a follow toggle records
  /// the new state here and the list maps it onto every loaded saved post
  /// by that author until the next server refetch. Keys are the post's
  /// (authorLearnerId, authorTeacherUserId) pair (XOR, mirroring the
  /// server rows).
  final Map<String, bool> _followOverrides = {};

  void _openPost(SocialLearnerIdentity identity, SocialPost post) {
    showSocialSheet<void>(
      context: context,
      title: 'Academic Discussion & Answers',
      builder: (_) => SocialCommentsSheet(
        postId: post.id,
        viewerLearnerId: identity.learnerId,
        sessionToken: identity.sessionToken,
        // Read-only follows the parent-managed rule used across social:
        // session learners comment with their token; parent-supervised
        // learners browse this sheet without posting (server still
        // authorizes every mutation).
        isReadOnly: !identity.isSessionBased,
        onCommentAdded: () => ref.invalidate(
          savedPostsProvider(SavedPostsScreen.argsFor(identity)),
        ),
      ),
    );
  }

  void _sharePost(SocialLearnerIdentity identity, SocialPost post) {
    showSocialSheet<void>(
      context: context,
      title: 'Share post',
      subtitle: post.title,
      builder: (_) => SocialShareSheet(
        postId: post.id,
        postTitle: post.title,
        viewerLearnerId: identity.learnerId,
        sessionToken: identity.sessionToken,
        onShared: () => ref.invalidate(
          savedPostsProvider(SavedPostsScreen.argsFor(identity)),
        ),
      ),
    );
  }

  String _authorKey(SocialPost post) => post.authorTeacherUserId != null
      ? 'teacher:${post.authorTeacherUserId}'
      : 'learner:${post.authorLearnerId}';

  /// Applies local follow overrides onto a server post so every saved card
  /// by the same author flips together (follower count moves with the
  /// flip, clamped; mirrors `applyAuthorFollowState` in the feed
  /// notifiers).
  SocialPost _withFollowOverride(SocialPost post) {
    final following = _followOverrides[_authorKey(post)];
    if (following == null || following == post.viewerIsFollowingAuthor) {
      return post;
    }
    final delta = following ? 1 : -1;
    return post.copyWith(
      viewerIsFollowingAuthor: following,
      authorFollowersCount: (post.authorFollowersCount + delta).clamp(
        0,
        1 << 30,
      ),
    );
  }

  /// Optimistically flips the follow state on every saved card by this
  /// author, then confirms with the server (reverting with a snackbar on
  /// failure) and refreshes the community feed family so its cards stay
  /// consistent.
  Future<void> _toggleAuthorFollow(
    SocialLearnerIdentity identity,
    SocialPost post,
  ) async {
    final key = _authorKey(post);
    final newFollowing = !post.viewerIsFollowingAuthor;
    setState(() => _followOverrides[key] = newFollowing);
    try {
      final result = post.authorTeacherUserId != null
          ? await ref
                .read(socialRepositoryProvider)
                .toggleFollowLearnerTeacherTarget(
                  followerLearnerId: identity.learnerId,
                  targetTeacherUserId: post.authorTeacherUserId!,
                  sessionToken: identity.sessionToken,
                )
          : await ref
                .read(socialRepositoryProvider)
                .toggleFollow(
                  followerLearnerId: identity.learnerId,
                  targetLearnerId: post.authorLearnerId,
                  sessionToken: identity.sessionToken,
                );
      final serverFollowing = result['is_following'] as bool? ?? newFollowing;
      if (mounted && serverFollowing != newFollowing) {
        setState(() => _followOverrides[key] = serverFollowing);
      }
      // Keep the community feed's cached cards honest: invalidate the
      // family so the next feed visit refetches (scoped feed args vary, so
      // a family-wide invalidate is the only correct reach).
      ref.invalidate(socialFeedV2Provider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              serverFollowing
                  ? 'Following ${post.authorDisplayName}.'
                  : 'Unfollowed ${post.authorDisplayName}. Their posts stay in your feed.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _followOverrides[key] = post.viewerIsFollowingAuthor);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              socialFollowErrorMessage(e, authorName: post.authorDisplayName),
            ),
          ),
        );
      }
    }
  }

  Future<void> _remove(SocialLearnerIdentity identity, SocialPost post) async {
    if (_removing.contains(post.id)) return;
    setState(() => _removing.add(post.id));
    try {
      await ref
          .read(socialRepositoryProvider)
          .toggleSavePost(
            postId: post.id,
            learnerId: identity.learnerId,
            sessionToken: identity.sessionToken,
          );
      ref.invalidate(savedPostsProvider(SavedPostsScreen.argsFor(identity)));
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Removed from saved posts')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not unsave: $e')));
    } finally {
      if (mounted) setState(() => _removing.remove(post.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final identity = ref.watch(activeSocialLearnerIdentityProvider);
    return Scaffold(
      backgroundColor: LearnTzColors.surface,
      appBar: AppBar(
        backgroundColor: LearnTzColors.surface,
        foregroundColor: LearnTzColors.textPrimary,
        elevation: 0,
        leading: const AppBackButton(),
        title: Text(
          'Saved Posts',
          style: LearnTzTypography.h4.copyWith(
            color: LearnTzColors.textPrimary,
          ),
        ),
      ),
      body: identity == null
          ? const Center(child: Text('No active learner selected.'))
          : _body(identity),
    );
  }

  /// Desktop keeps the feed column readable instead of stretching cards
  /// edge-to-edge (mirrors the notification centre constraint).
  Widget _constrain(Widget child) {
    final isDesktop =
        LearnTzBreakpoints.isDesktop(context) ||
        LearnTzBreakpoints.isWideDesktop(context);
    if (!isDesktop) return child;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: child,
      ),
    );
  }

  Widget _body(SocialLearnerIdentity identity) {
    final args = SavedPostsScreen.argsFor(identity);
    final savedAsync = ref.watch(savedPostsProvider(args));
    return savedAsync.when(
      loading: () => _constrain(const SocialSavedSkeleton()),
      error: (err, _) => CustomScrollView(
        slivers: [
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(LearnTzSpacing.lg),
                child: SocialSavedEmptyState.error(
                  onRetry: () => ref.invalidate(savedPostsProvider(args)),
                ),
              ),
            ),
          ),
        ],
      ),
      data: (posts) {
        final types = socialSavedPostTypes(posts);
        final visible = _selectedType == null
            ? posts
            : posts.where((p) => p.postType == _selectedType).toList();
        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(savedPostsProvider(args)),
          child: _constrain(
            CustomScrollView(
              key: const Key('saved-post-list'),
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: SocialSavedHeader(
                    totalCount: posts.length,
                    visibleCount: visible.length,
                    types: types,
                    selectedType: _selectedType,
                    onTypeSelected: (t) => setState(() => _selectedType = t),
                  ),
                ),
                if (posts.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: SocialSavedEmptyState.empty(
                        onBrowse: () =>
                            AppNavigator.push(context, AppRoutes.communityFeed),
                      ),
                    ),
                  )
                else if (visible.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: SocialSavedEmptyState.filtered(
                        typeLabel: socialSavedPostTypeLabel(_selectedType!),
                        onShowAll: () => setState(() => _selectedType = null),
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      LearnTzSpacing.md,
                      0,
                      LearnTzSpacing.md,
                      LearnTzSpacing.lg,
                    ),
                    sliver: SliverList(
                      delegate: SliverChildListDelegate(
                        _groupSlivers(identity, visible),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  List<Widget> _groupSlivers(
    SocialLearnerIdentity identity,
    List<SocialPost> posts,
  ) {
    final groups = groupSavedPostsByType(posts);
    return [
      for (final group in groups) ...[
        Padding(
          padding: const EdgeInsets.only(
            top: LearnTzSpacing.md,
            bottom: LearnTzSpacing.sm,
          ),
          child: Text(
            group.label,
            style: LearnTzTypography.bodySmall.copyWith(
              color: LearnTzColors.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        for (final rawPost in group.posts)
          Padding(
            padding: const EdgeInsets.only(bottom: LearnTzSpacing.sm),
            child: Builder(
              builder: (context) {
                final post = _withFollowOverride(rawPost);
                return SocialSavedPostCard(
                  post: post,
                  viewerLearnerId: identity.learnerId,
                  sessionToken: identity.sessionToken,
                  isRemoving: _removing.contains(post.id),
                  onOpen: () => _openPost(identity, post),
                  onShare: () => _sharePost(identity, post),
                  onRemove: () => _remove(identity, post),
                  onToggleAuthorFollow:
                      post.authorLearnerId == identity.learnerId
                      ? null
                      : () => _toggleAuthorFollow(identity, post),
                );
              },
            ),
          ),
      ],
    ];
  }
}
