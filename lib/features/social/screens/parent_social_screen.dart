import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../../core/design_system/tokens/design_tokens.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/utils/user_friendly_error.dart';
import '../../../core/widgets/post_timestamp.dart';

import '../social_models.dart';
import '../social_repository.dart';
import '../social_providers.dart';
import '../../comments/comment_models.dart';
import '../../comments/widgets/comments_section.dart';
import '../widgets/social_author_avatar.dart';
import '../widgets/social_post_widgets.dart';
import 'community_feed_screen.dart' show CreateSocialPostSheet;
import '../widgets/social_media_gallery.dart';

/// Global social surface for an authenticated Parent account. It deliberately
/// does not read or activate learner identity state.
class ParentSocialScreen extends ConsumerStatefulWidget {
  const ParentSocialScreen({super.key});

  @override
  ConsumerState<ParentSocialScreen> createState() => _ParentSocialScreenState();
}

class _ParentSocialScreenState extends ConsumerState<ParentSocialScreen> {
  SocialRepository get _repo => ref.read(socialRepositoryProvider);
  String? get _currentUserId {
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }
  final _scroll = ScrollController();
  SocialFeedPage? _page;
  List<SocialPost> _pendingNewPosts = const [];
  bool _busy = true;
  bool _isRefreshing = false;
  bool _loadingMore = false;
  int _selectedTab = 0;
  String? _error;
  RealtimeChannel? _realtimeChannel;
  Timer? _realtimeDebounce;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _subscribeRealtime();
    _load();
  }

  void _subscribeRealtime() {
    try {
      final client = Supabase.instance.client;
      _realtimeChannel = client
          .channel('parent-global-social-feed')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'social_posts',
            callback: (_) {
              _realtimeDebounce?.cancel();
              _realtimeDebounce = Timer(const Duration(milliseconds: 500), () {
                if (mounted) _refreshHeadSilent();
              });
            },
          )
          .subscribe();
    } catch (_) {
      // Ignore in test environments where Supabase.instance is not initialized.
    }
  }

  Future<void> _refreshHeadSilent() async {
    if (_isRefreshing) return;
    try {
      final head = await _repo.getParentSocialFeed(cursor: null);
      if (!mounted) return;
      final existing = _page;
      if (existing == null) {
        setState(() => _page = head);
        return;
      }
      final existingIds = existing.posts.map((p) => p.id).toSet();
      final incoming = head.posts
          .where((p) => !existingIds.contains(p.id))
          .toList();
      if (incoming.isEmpty) return;

      final scrolledDown = _scroll.hasClients && _scroll.offset > 120;
      if (scrolledDown) {
        final seenPending = <String>{};
        final mergedPending = <SocialPost>[
          for (final p in incoming)
            if (seenPending.add(p.id)) p,
          for (final p in _pendingNewPosts)
            if (seenPending.add(p.id)) p,
        ];
        setState(() => _pendingNewPosts = mergedPending);
      } else {
        final seen = <String>{};
        final merged = <SocialPost>[
          for (final p in head.posts)
            if (seen.add(p.id)) p,
          for (final p in existing.posts)
            if (seen.add(p.id)) p,
        ];
        setState(() {
          _pendingNewPosts = const [];
          _page = SocialFeedPage(
            posts: merged,
            hasMore: existing.hasMore || head.hasMore,
            nextCursor: existing.nextCursor ?? head.nextCursor,
          );
        });
      }
    } catch (_) {
      // Ignore transient realtime refresh errors.
    }
  }

  Future<void> _pullRefresh() async {
    if (_isRefreshing) return;
    setState(() => _isRefreshing = true);
    try {
      final head = await _repo.getParentSocialFeed(cursor: null);
      if (!mounted) return;
      final existing = _page;
      if (existing == null) {
        setState(() {
          _page = head;
          _pendingNewPosts = const [];
          _isRefreshing = false;
        });
        return;
      }
      final seen = <String>{};
      final merged = <SocialPost>[
        for (final p in head.posts)
          if (seen.add(p.id)) p,
        for (final p in existing.posts)
          if (seen.add(p.id)) p,
      ];
      setState(() {
        _pendingNewPosts = const [];
        _page = SocialFeedPage(
          posts: merged,
          hasMore: existing.hasMore || head.hasMore,
          nextCursor: existing.nextCursor ?? head.nextCursor,
        );
        _isRefreshing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isRefreshing = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not refresh feed: $e')));
    }
  }

  void _applyPendingNewPosts() {
    if (_pendingNewPosts.isEmpty || _page == null) return;
    final seen = <String>{};
    final merged = <SocialPost>[
      for (final p in _pendingNewPosts)
        if (seen.add(p.id)) p,
      for (final p in _page!.posts)
        if (seen.add(p.id)) p,
    ];
    setState(() {
      _pendingNewPosts = const [];
      _page = SocialFeedPage(
        posts: merged,
        hasMore: _page!.hasMore,
        nextCursor: _page!.nextCursor,
      );
    });
    if (_scroll.hasClients) {
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  void dispose() {
    _realtimeDebounce?.cancel();
    final channel = _realtimeChannel;
    if (channel != null) {
      Supabase.instance.client.removeChannel(channel);
    }
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 300) {
      _loadMore();
    }
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // Also provisions the independent social profile. Server authenticates
      // auth.uid() and verifies the account is a Parent.
      await _repo.getMyParentSocialProfile();
      final scope = _selectedTab == 1 ? 'shorts' : 'trending_posts';
      SocialFeedPage page;
      if (scope == 'trending_posts') {
        ref.invalidate(parentSocialFeedProvider(null));
        page = await ref.read(parentSocialFeedProvider(null).future);
      } else {
        page = await _repo.getParentSocialFeed(scope: scope);
      }
      if (mounted) {
        setState(() {
          _page = page;
          _busy = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = formatUserFriendlyError(e);
          _busy = false;
        });
      }
    }
  }

  Future<void> _loadMore() async {
    final page = _page;
    if (_loadingMore ||
        page == null ||
        !page.hasMore ||
        page.nextCursor == null) {
      return;
    }
    setState(() => _loadingMore = true);
    try {
      final scope = _selectedTab == 1 ? 'shorts' : 'trending_posts';
      final next = await _repo.getParentSocialFeed(
        cursor: page.nextCursor,
        scope: scope,
      );
      if (mounted) {
        final seen = {for (final p in page.posts) p.id};
        final deduped = [
          ...page.posts,
          for (final p in next.posts)
            if (seen.add(p.id)) p,
        ];
        setState(() {
          _page = SocialFeedPage(
            posts: deduped,
            hasMore: next.hasMore,
            nextCursor: next.nextCursor,
          );
          _loadingMore = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loadingMore = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(formatUserFriendlyError(e))),
        );
      }
    }
  }

  Future<void> _createPost() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) =>
          CreateSocialPostSheet(parentUserId: userId, onCreated: _load),
    );
  }

  Future<void> _discoverPeople() async {
    try {
      final people = await _repo.getParentSocialPeople();
      if (!mounted) return;
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (context) => SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * .72,
            child: ListView(
              children: [
                ListTile(
                  title: Text(
                    AppLocalizations.of(context)!.parentSocialDiscover,
                  ),
                ),
                ...people.map(
                  (p) => ListTile(
                    onTap:
                        const {
                          'parent',
                          'teacher',
                          'learner',
                        }.contains(p['account_kind'])
                        ? () => context.push(
                            '${AppRoutes.parentSocialProfile}?kind=${p['account_kind']}&userId=${p['id']}',
                          )
                        : null,
                    leading: SocialAuthorAvatar(
                      authorId: p['id'].toString(),
                      authorKind: p['account_kind'].toString(),
                      viewerKind: 'parent',
                      preset: p['avatar_preset']?.toString() ?? 'owl_scholar',
                    ),
                    title: Text(
                      p['display_name']?.toString() ?? 'LearnTZ member',
                    ),
                    subtitle: Text(
                      (p['account_kind']?.toString() ?? 'learner')
                          .toUpperCase(),
                    ),
                    trailing: IconButton(
                      icon: Icon(
                        p['viewer_is_following'] == true
                            ? Icons.person_remove
                            : Icons.person_add_alt_1,
                      ),
                      onPressed: () async {
                        await _repo.toggleParentSocialFollow(
                          targetKind: p['account_kind'].toString(),
                          targetId: p['id'].toString(),
                        );
                        if (context.mounted) Navigator.pop(context);
                        _discoverPeople();
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not load people: $e')));
      }
    }
  }

  Future<void> _comments(SocialPost post) async {
    final currentUid = Supabase.instance.client.auth.currentUser?.id;
    final isOwn =
        post.authorParentUserId != null && post.authorParentUserId == currentUid;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.78,
        child: CommentsSection(
          target: CommentTarget(
            type: CommentTargetType.socialPost,
            id: post.id,
          ),
          actorRole: 'parent',
          canModerateTarget: isOwn,
          onCommentCountChanged: _pullRefresh,
        ),
      ),
    );
  }

  List<SocialPost> _visiblePosts(List<SocialPost> posts) {
    if (_selectedTab != 1) return posts;
    return posts
        .where(
          (p) => p.media.any(
            (m) =>
                m.isVideo &&
                m.durationSeconds != null &&
                m.durationSeconds! > 0 &&
                m.durationSeconds! <= 60,
          ),
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final allPosts = _page?.posts ?? const <SocialPost>[];
    final posts = _visiblePosts(allPosts);
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 44,
        title: Text(
          l10n.parentSocialTitle,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        actions: [
          IconButton(
            tooltip: l10n.parentSocialDiscover,
            onPressed: _discoverPeople,
            icon: const Icon(Icons.explore_outlined),
          ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _createPost,
        icon: const Icon(Icons.add),
        label: Text(l10n.parentSocialCreatePost),
      ),
      body: Column(
        children: [
          _ParentDiscoveryTabs(
            selectedIndex: _selectedTab,
            onSelect: (index) {
              if (index == _selectedTab) return;
              setState(() => _selectedTab = index);
              _load();
            },
          ),
          const Divider(height: 1),
          Expanded(
            child: _busy
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.error_outline,
                            size: 48,
                            color: LearnTzColors.error,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _error!,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: _load,
                            icon: const Icon(Icons.refresh, size: 16),
                            label: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  )
                : Stack(
                    children: [
                      RefreshIndicator(
                        onRefresh: _pullRefresh,
                        child: posts.isEmpty
                            ? ListView(
                                children: [
                                  const SizedBox(height: 120),
                                  if (_selectedTab == 1)
                                    Column(
                                      key: const Key('parent-shorts-empty'),
                                      children: [
                                        const Icon(
                                          Icons.play_circle_outline,
                                          size: 48,
                                          color: LearnTzColors.primary,
                                        ),
                                        const SizedBox(height: 12),
                                        const Text(
                                          'No Shorts yet',
                                          style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        const Padding(
                                          padding: EdgeInsets.symmetric(
                                            horizontal: 32,
                                          ),
                                          child: Text(
                                            'Short educational videos (60s or less) will appear here.',
                                            textAlign: TextAlign.center,
                                          ),
                                        ),
                                        const SizedBox(height: 12),
                                        OutlinedButton(
                                          onPressed: () =>
                                              setState(() => _selectedTab = 0),
                                          child: const Text('Back to Trending'),
                                        ),
                                      ],
                                    )
                                  else
                                    Center(child: Text(l10n.parentSocialEmpty)),
                                ],
                              )
                            : ListView.builder(
                          controller: _scroll,
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 84),
                          itemCount: posts.length + (_loadingMore ? 1 : 0),
                          itemBuilder: (context, index) {
                        if (index == posts.length) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }
                        final post = posts[index];
                        return Card(
                          margin: const EdgeInsets.only(bottom: 12),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Builder(
                                      builder: (context) {
                                        final profileRoute =
                                            socialAuthorProfileRoute(post);
                                        final followersRoute =
                                            socialAuthorFollowersRoute(post);
                                        final currentUserId = _currentUserId;
                                        final tKind =
                                            GlobalFollowState.targetKindForPost(
                                              post,
                                            );
                                        final tId =
                                            GlobalFollowState.targetIdForPost(
                                              post,
                                            );
                                        final isOwn =
                                            post.authorParentUserId != null &&
                                            post.authorParentUserId ==
                                                currentUserId;
                                        final followState = ref.watch(
                                          globalFollowStateProvider,
                                        );
                                        final isFollowing =
                                            tKind != null && tId != null
                                            ? followState.isFollowing(
                                                tKind,
                                                tId,
                                                fallback: post
                                                    .viewerIsFollowingAuthor,
                                              )
                                            : post.viewerIsFollowingAuthor;
                                        final displayFollowers =
                                            post.authorFollowersCount +
                                            (isFollowing &&
                                                    !post
                                                        .viewerIsFollowingAuthor
                                                ? 1
                                                : 0) -
                                            (!isFollowing &&
                                                    post.viewerIsFollowingAuthor
                                                ? 1
                                                : 0);
                                        final accountTypeLabel =
                                            socialAccountTypeLabel(
                                              post.authorKind,
                                            );
                                        final postTypeLabel =
                                            post.postType.isEmpty
                                            ? 'Post'
                                            : '${post.postType[0].toUpperCase()}${post.postType.substring(1).replaceAll('_', ' ')}';

                                        return Expanded(
                                          child: Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.center,
                                            children: [
                                              InkWell(
                                                key: const Key(
                                                  'parent-post-header-avatar',
                                                ),
                                                onTap: profileRoute != null
                                                    ? () => context.push(
                                                        profileRoute,
                                                      )
                                                    : null,
                                                borderRadius:
                                                    BorderRadius.circular(24),
                                                child: SocialAuthorAvatar(
                                                  authorId:
                                                      post.schoolPageId ??
                                                      post.authorParentUserId ??
                                                      post
                                                          .authorTeacherUserId ??
                                                      post.authorLearnerId,
                                                  authorKind: post.authorKind,
                                                  viewerKind: 'parent',
                                                  preset:
                                                      post.authorAvatarPreset,
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    // Line 1: Username · AccountType [+ Follow] ... [PostType right-aligned]
                                                    Row(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .center,
                                                      children: [
                                                        Expanded(
                                                          child: Row(
                                                            crossAxisAlignment:
                                                                CrossAxisAlignment
                                                                    .center,
                                                            children: [
                                                              Flexible(
                                                                child: InkWell(
                                                                  key: const Key(
                                                                    'parent-post-header-username',
                                                                  ),
                                                                  onTap:
                                                                      profileRoute !=
                                                                          null
                                                                      ? () => context
                                                                            .push(
                                                                              profileRoute,
                                                                            )
                                                                      : null,
                                                                  borderRadius:
                                                                      BorderRadius.circular(
                                                                        4,
                                                                      ),
                                                                  child: Text(
                                                                    post
                                                                        .authorDisplayName,
                                                                    maxLines: 1,
                                                                    overflow:
                                                                        TextOverflow
                                                                            .ellipsis,
                                                                    style: const TextStyle(
                                                                      fontWeight:
                                                                          FontWeight
                                                                              .w700,
                                                                    ),
                                                                  ),
                                                                ),
                                                              ),
                                                              if (post
                                                                  .authorIsVerified) ...[
                                                                const SizedBox(
                                                                  width: 3,
                                                                ),
                                                                const Icon(
                                                                  Icons
                                                                      .verified,
                                                                  size: 14,
                                                                  color: Color(
                                                                    0xFF0F4C81,
                                                                  ),
                                                                ),
                                                              ],
                                                              Flexible(
                                                                child: Text(
                                                                  ' · $accountTypeLabel',
                                                                  maxLines: 1,
                                                                  overflow:
                                                                      TextOverflow
                                                                          .ellipsis,
                                                                  style: Theme.of(context)
                                                                      .textTheme
                                                                      .bodySmall
                                                                      ?.copyWith(
                                                                        fontSize:
                                                                            12,
                                                                      ),
                                                                ),
                                                              ),
                                                              if (!isOwn &&
                                                                  tKind !=
                                                                      null &&
                                                                  tId != null &&
                                                                  !isFollowing) ...[
                                                                const SizedBox(
                                                                  width: 6,
                                                                ),
                                                                SocialPostFollowButton(
                                                                  isFollowing:
                                                                      isFollowing,
                                                                  onPressed: () async {
                                                                    try {
                                                                      await ref
                                                                          .read(
                                                                            globalFollowStateProvider.notifier,
                                                                          )
                                                                          .toggleFollow(
                                                                            viewerRole:
                                                                                'parent',
                                                                            targetKind:
                                                                                tKind,
                                                                            targetId:
                                                                                tId,
                                                                            currentFollowing:
                                                                                isFollowing,
                                                                          );
                                                                    } catch (e) {
                                                                      if (context
                                                                          .mounted) {
                                                                        ScaffoldMessenger.of(
                                                                          context,
                                                                        ).showSnackBar(
                                                                          SnackBar(
                                                                            content: Text(
                                                                              socialFollowErrorMessage(
                                                                                e,
                                                                                authorName: post.authorDisplayName,
                                                                              ),
                                                                            ),
                                                                          ),
                                                                        );
                                                                      }
                                                                    }
                                                                  },
                                                                ),
                                                              ],
                                                            ],
                                                          ),
                                                        ),
                                                        if (post.visibility ==
                                                            'private') ...[
                                                          const SizedBox(
                                                            width: 4,
                                                          ),
                                                          const Icon(
                                                            Icons.lock_outline,
                                                            size: 14,
                                                          ),
                                                        ],
                                                        const SizedBox(
                                                          width: 8,
                                                        ),
                                                        Text(
                                                          postTypeLabel,
                                                          key: const Key(
                                                            'parent-post-header-type',
                                                          ),
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          textAlign:
                                                              TextAlign.right,
                                                          style: const TextStyle(
                                                            color: Color(
                                                              0xFF0F4C81,
                                                            ),
                                                            fontSize: 11,
                                                            fontWeight:
                                                                FontWeight.w600,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                    const SizedBox(height: 2),
                                                    // Line 2: Followers count · PostTimestamp
                                                    Row(
                                                      children: [
                                                        InkWell(
                                                          key: const Key(
                                                            'parent-post-header-followers',
                                                          ),
                                                          onTap:
                                                              followersRoute !=
                                                                  null
                                                              ? () => context
                                                                    .push(
                                                                      followersRoute,
                                                                    )
                                                              : null,
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                4,
                                                              ),
                                                          child: Text(
                                                            formatSocialFollowerCount(
                                                              displayFollowers,
                                                            ),
                                                            maxLines: 1,
                                                            overflow:
                                                                TextOverflow
                                                                    .ellipsis,
                                                            style: Theme.of(
                                                              context,
                                                            ).textTheme.bodySmall,
                                                          ),
                                                        ),
                                                        Text(
                                                          ' · ',
                                                          style: Theme.of(
                                                            context,
                                                          ).textTheme.bodySmall,
                                                        ),
                                                        PostTimestamp(
                                                          createdAt:
                                                              post.createdAt,
                                                          style: Theme.of(
                                                            context,
                                                          ).textTheme.bodySmall,
                                                        ),
                                                      ],
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        );
                                      },
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                if (post.title.isNotEmpty)
                                  Text(
                                    post.title,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleMedium,
                                  ),
                                Text(post.content),
                                if (post.effectiveMedia.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 10),
                                    child: FeedVideoAutoplayGate(
                                      postId: post.id,
                                      hasVideo: post.effectiveMedia.any(
                                        (m) => m.isVideo,
                                      ),
                                      builder: (autoplay) => SocialMediaGallery(
                                        media: post.effectiveMedia,
                                        viewerLearnerId: '',
                                        isParentViewer: true,
                                        autoplay: autoplay,
                                      ),
                                    ),
                                  ),
                                const Divider(),
                                Row(
                                  children: [
                                    TextButton.icon(
                                      onPressed: () async {
                                        final wasReacted = post.viewerHasReacted;
                                        setState(() {
                                          final cur = _page;
                                          if (cur == null) return;
                                          _page = SocialFeedPage(
                                            posts: [
                                              for (final p in cur.posts)
                                                if (p.id == post.id)
                                                  p.copyWith(
                                                    viewerHasReacted:
                                                        !wasReacted,
                                                    likesCount:
                                                        (p.likesCount +
                                                                (wasReacted
                                                                    ? -1
                                                                    : 1))
                                                            .clamp(0, 1 << 30),
                                                  )
                                                else
                                                  p,
                                            ],
                                            hasMore: cur.hasMore,
                                            nextCursor: cur.nextCursor,
                                          );
                                        });
                                        try {
                                          await _repo.toggleParentReaction(
                                            postId: post.id,
                                            reactionType: 'helpful',
                                          );
                                        } catch (e) {
                                          if (!mounted) return;
                                          await _load();
                                        }
                                      },
                                      icon: Icon(
                                        post.viewerHasReacted
                                            ? Icons.favorite
                                            : Icons.favorite_border,
                                      ),
                                      label: Text('${post.likesCount}'),
                                    ),
                                    TextButton.icon(
                                      onPressed: () => _comments(post),
                                      icon: const Icon(
                                        Icons.mode_comment_outlined,
                                      ),
                                      label: Text('${post.commentsCount}'),
                                    ),
                                    TextButton.icon(
                                      onPressed: () async {
                                        final wasShared = post.viewerHasShared;
                                        setState(() {
                                          final cur = _page;
                                          if (cur == null) return;
                                          _page = SocialFeedPage(
                                            posts: [
                                              for (final p in cur.posts)
                                                if (p.id == post.id)
                                                  p.copyWith(
                                                    viewerHasShared:
                                                        !wasShared,
                                                    sharesCount:
                                                        (p.sharesCount +
                                                                (wasShared
                                                                    ? -1
                                                                    : 1))
                                                            .clamp(0, 1 << 30),
                                                  )
                                                else
                                                  p,
                                            ],
                                            hasMore: cur.hasMore,
                                            nextCursor: cur.nextCursor,
                                          );
                                        });
                                        try {
                                          await _repo.toggleParentSocialShare(
                                            post.id,
                                          );
                                        } catch (e) {
                                          if (!mounted) return;
                                          await _load();
                                        }
                                      },
                                      icon: const Icon(Icons.share_outlined),
                                      label: Text('${post.sharesCount}'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                ),
                if (_pendingNewPosts.isNotEmpty)
                  Positioned(
                    top: 8,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: FilledButton.tonalIcon(
                        onPressed: _applyPendingNewPosts,
                        icon: const Icon(Icons.arrow_upward, size: 16),
                        label: Text(
                          'New posts (${_pendingNewPosts.length}) ↑',
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ParentDiscoveryTabs extends StatelessWidget {
  const _ParentDiscoveryTabs({
    required this.selectedIndex,
    required this.onSelect,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selectedColor = theme.colorScheme.primary;
    Widget segment({
      required int index,
      required Key key,
      required IconData icon,
      required String label,
    }) {
      final selected = selectedIndex == index;
      return Expanded(
        child: InkWell(
          key: key,
          onTap: () => onSelect(index),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: selected ? selectedColor : Colors.transparent,
                  width: 3,
                ),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 20,
                  color: selected ? selectedColor : LearnTzColors.textSecondary,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: selected ? FontWeight.bold : FontWeight.w600,
                      color:
                          selected ? selectedColor : LearnTzColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        segment(
          index: 0,
          key: const Key('discovery-tab-trending'),
          icon: Icons.trending_up,
          label: 'Trending',
        ),
        segment(
          index: 1,
          key: const Key('discovery-tab-shorts'),
          icon: Icons.play_circle_outline,
          label: 'Shorts',
        ),
        Expanded(
          child: InkWell(
            key: const Key('discovery-tab-pages'),
            onTap: () => context.push(AppRoutes.schoolPageDirectory),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: const BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: Colors.transparent, width: 3),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.layers_outlined,
                    size: 20,
                    color: LearnTzColors.textSecondary,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'Pages',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: LearnTzColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
