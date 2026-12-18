import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../../core/routing/app_router.dart';

import '../social_models.dart';
import '../social_repository.dart';
import '../social_providers.dart';
import '../widgets/social_author_avatar.dart';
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
  final _scroll = ScrollController();
  SocialFeedPage? _page;
  bool _busy = true;
  bool _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _load();
  }

  @override
  void dispose() {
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
      ref.invalidate(parentSocialFeedProvider(null));
      final page = await ref.read(parentSocialFeedProvider(null).future);
      if (mounted) {
        setState(() {
          _page = page;
          _busy = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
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
      final next = await _repo.getParentSocialFeed(cursor: page.nextCursor);
      if (mounted) {
        setState(() {
          _page = SocialFeedPage(
            posts: [...page.posts, ...next.posts],
            hasMore: next.hasMore,
            nextCursor: next.nextCursor,
          );
          _loadingMore = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingMore = false);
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
    final input = TextEditingController();
    String? replyToId;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * .72,
            child: Column(
              children: [
                ListTile(
                  title: Text(
                    AppLocalizations.of(context)!.parentSocialComments,
                  ),
                ),
                Expanded(
                  child: FutureBuilder<List<Map<String, dynamic>>>(
                    future: _repo.getParentSocialComments(post.id),
                    builder: (context, snapshot) {
                      if (!snapshot.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      if (snapshot.data!.isEmpty) {
                        return Center(
                          child: Text(
                            AppLocalizations.of(
                              context,
                            )!.parentSocialCommentEmpty,
                          ),
                        );
                      }
                      return ListView(
                        children: snapshot.data!
                            .map(
                              (comment) => ListTile(
                                leading: const CircleAvatar(
                                  child: Icon(Icons.person),
                                ),
                                title: Text(
                                  comment['author_display_name']?.toString() ??
                                      'Member',
                                ),
                                subtitle: Text(
                                  comment['content']?.toString() ?? '',
                                ),
                                trailing: TextButton(
                                  onPressed: () => setSheetState(
                                    () => replyToId = comment['id']?.toString(),
                                  ),
                                  child: const Text('Reply'),
                                ),
                              ),
                            )
                            .toList(),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    12,
                    8,
                    12,
                    MediaQuery.of(context).viewInsets.bottom + 8,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: input,
                          decoration: InputDecoration(
                            hintText: AppLocalizations.of(
                              context,
                            )!.parentSocialWriteComment,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.send),
                        onPressed: () async {
                          if (input.text.trim().isEmpty) return;
                          await _repo.addParentSocialComment(
                            postId: post.id,
                            content: input.text.trim(),
                            parentCommentId: replyToId,
                          );
                          input.clear();
                          setSheetState(() => replyToId = null);
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    input.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final posts = _page?.posts ?? const <SocialPost>[];
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.parentSocialTitle),
        actions: [
          IconButton(
            tooltip: l10n.schoolPagesDiscoverAction,
            onPressed: () => context.push(AppRoutes.schoolPageDirectory),
            icon: const Icon(Icons.account_balance_outlined),
          ),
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
      body: _busy
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  '${l10n.parentSocialAccountOnly}\n$_error',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: posts.isEmpty
                  ? ListView(
                      children: [
                        const SizedBox(height: 150),
                        Center(child: Text(l10n.parentSocialEmpty)),
                      ],
                    )
                  : ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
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
                                    InkWell(
                                      onTap: post.schoolPageId != null
                                          ? () => context.push(
                                              '${AppRoutes.schoolPageDirectory}/${post.schoolPageId}',
                                            )
                                          : post.authorKind == 'parent' ||
                                                post.authorKind == 'teacher' ||
                                                post.authorKind == 'learner'
                                          ? () => context.push(
                                              '${AppRoutes.parentSocialProfile}?kind=${post.authorKind}&userId=${post.authorParentUserId ?? post.authorTeacherUserId ?? post.authorLearnerId}',
                                            )
                                          : null,
                                      child: SocialAuthorAvatar(
                                        authorId:
                                            post.schoolPageId ??
                                            post.authorParentUserId ??
                                            post.authorTeacherUserId ??
                                            post.authorLearnerId,
                                        authorKind: post.authorKind,
                                        viewerKind: 'parent',
                                        preset: post.authorAvatarPreset,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: InkWell(
                                        onTap: post.schoolPageId != null
                                            ? () => context.push(
                                                '${AppRoutes.schoolPageDirectory}/${post.schoolPageId}',
                                              )
                                            : post.authorKind == 'parent' ||
                                                  post.authorKind ==
                                                      'teacher' ||
                                                  post.authorKind == 'learner'
                                            ? () => context.push(
                                                '${AppRoutes.parentSocialProfile}?kind=${post.authorKind}&userId=${post.authorParentUserId ?? post.authorTeacherUserId ?? post.authorLearnerId}',
                                              )
                                            : null,
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Flexible(
                                                  child: Text(
                                                    post.authorDisplayName,
                                                    style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                                  ),
                                                ),
                                                if (post.authorIsVerified) ...[
                                                  const SizedBox(width: 4),
                                                  const Icon(
                                                    Icons.verified,
                                                    size: 16,
                                                    color: Color(0xFF0F4C81),
                                                  ),
                                                ],
                                              ],
                                            ),
                                            Text(
                                              post.authorKind == 'school'
                                                  ? l10n.schoolPagesTitle
                                                  : post.authorKind == 'teacher'
                                                  ? l10n.parentSocialRoleTeacher
                                                  : post.authorKind == 'parent'
                                                  ? l10n.parentSocialRoleParent
                                                  : l10n
                                                        .parentSocialRoleLearner,
                                              style: Theme.of(
                                                context,
                                              ).textTheme.bodySmall,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    if (post.visibility == 'private')
                                      const Icon(Icons.lock_outline, size: 16),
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
                                        await _repo.toggleParentReaction(
                                          postId: post.id,
                                          reactionType: 'helpful',
                                        );
                                        await _load();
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
                                        await _repo.toggleParentSocialShare(
                                          post.id,
                                        );
                                        await _load();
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
    );
  }
}
