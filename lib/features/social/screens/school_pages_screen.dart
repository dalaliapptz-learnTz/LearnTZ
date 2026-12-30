import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../../core/state/app_providers.dart';
import '../../../core/utils/user_friendly_error.dart';
import '../../comments/comment_models.dart';
import '../../comments/widgets/comments_section.dart';
import '../../../core/widgets/media/learntz_media.dart';
import '../social_repository.dart';
import '../social_providers.dart';

class SchoolPageDirectoryScreen extends ConsumerStatefulWidget {
  const SchoolPageDirectoryScreen({super.key});

  @override
  ConsumerState<SchoolPageDirectoryScreen> createState() =>
      _SchoolPageDirectoryScreenState();
}

class _SchoolPageDirectoryScreenState
    extends ConsumerState<SchoolPageDirectoryScreen> {
  final _search = TextEditingController();
  final _country = TextEditingController();
  final _region = TextEditingController();
  final _district = TextEditingController();
  List<Map<String, dynamic>> _pages = const [];
  bool _loading = true;
  String? _error;
  int _page = 0;
  bool _hasMore = false;

  SocialRepository get _repository => ref.read(socialRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  @override
  void dispose() {
    _search.dispose();
    _country.dispose();
    _region.dispose();
    _district.dispose();
    super.dispose();
  }

  Future<void> _load({required bool reset}) async {
    if (reset) {
      setState(() {
        _loading = true;
        _error = null;
        _page = 0;
      });
    }
    try {
      final rows = await _repository.searchSchoolPages(
        search: _search.text.trim().isEmpty ? null : _search.text.trim(),
        countryCode: _country.text.trim().isEmpty ? null : _country.text.trim(),
        region: _region.text.trim().isEmpty ? null : _region.text.trim(),
        district: _district.text.trim().isEmpty ? null : _district.text.trim(),
        page: reset ? 0 : _page + 1,
      );
      if (!mounted) return;
      setState(() {
        _pages = reset ? rows : [..._pages, ...rows];
        _page = reset ? 0 : _page + 1;
        _hasMore = rows.length == 20;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = formatUserFriendlyError(error);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final session = ref.watch(supabaseClientProvider)?.auth.currentSession;
    final accountRole =
        (session?.user.userMetadata?['account_role'] as String?)
            ?.trim()
            .toLowerCase();
    final canCreateSchoolPage = accountRole == 'teacher';
    final canViewApplications =
        accountRole == 'teacher' || accountRole == 'school';
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.schoolPagesTitle),
        actions: [
          if (canCreateSchoolPage)
            IconButton(
              tooltip: 'Create School Page',
              onPressed: () => context.push('/schools/create'),
              icon: const Icon(Icons.add_business_outlined),
            ),
          if (canViewApplications)
            IconButton(
              tooltip: l10n.schoolPagesApplications,
              onPressed: () => context.push('/schools/applications'),
              icon: const Icon(Icons.assignment_outlined),
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              children: [
                TextField(
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _load(reset: true),
                  decoration: InputDecoration(
                    labelText: l10n.schoolPagesSearchName,
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: IconButton(
                      onPressed: () => _load(reset: true),
                      icon: const Icon(Icons.arrow_forward),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _country,
                        textCapitalization: TextCapitalization.characters,
                        onSubmitted: (_) => _load(reset: true),
                        decoration: InputDecoration(
                          labelText: l10n.schoolPagesCountryCode,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _region,
                        onSubmitted: (_) => _load(reset: true),
                        decoration: InputDecoration(
                          labelText: l10n.schoolPagesRegion,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _district,
                        onSubmitted: (_) => _load(reset: true),
                        decoration: InputDecoration(
                          labelText: l10n.schoolPagesDistrict,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(l10n.schoolPagesLoadError),
                        TextButton(
                          onPressed: () => _load(reset: true),
                          child: Text(l10n.socialProfileRetry),
                        ),
                      ],
                    ),
                  )
                : _pages.isEmpty
                ? Center(child: Text(l10n.schoolPagesEmpty))
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                    itemCount: _pages.length + (_hasMore ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (index == _pages.length) {
                        return Center(
                          child: TextButton(
                            onPressed: () => _load(reset: false),
                            child: Text(l10n.schoolPagesLoadMore),
                          ),
                        );
                      }
                      final page = _pages[index];
                      final location =
                          [
                                page['locality'],
                                page['district'],
                                page['region'],
                                page['country_name'],
                              ]
                              .whereType<String>()
                              .where((part) => part.isNotEmpty)
                              .join(', ');
                      final isVerified = page['is_verified'] == true;
                      return Card(
                        child: ListTile(
                          leading: const CircleAvatar(
                            child: Icon(Icons.account_balance),
                          ),
                          title: Text(page['display_name']?.toString() ?? ''),
                          subtitle: Text(location),
                          trailing: isVerified
                              ? const Tooltip(
                                  message: 'Verified school',
                                  child: Icon(
                                    Icons.verified,
                                    color: Color(0xff0f4c81),
                                  ),
                                )
                              : Chip(
                                  label: Text(
                                    switch (page['verification_status']
                                        ?.toString()) {
                                      'pending' => 'Pending verification',
                                      'rejected' => 'Verification rejected',
                                      'revoked' => 'Verification revoked',
                                      _ => 'Unverified',
                                    },
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  visualDensity: VisualDensity.compact,
                                ),
                          onTap: () => context.push('/schools/${page['id']}'),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class SchoolPublicPageScreen extends ConsumerStatefulWidget {
  const SchoolPublicPageScreen({super.key, required this.schoolPageId});

  final String schoolPageId;

  @override
  ConsumerState<SchoolPublicPageScreen> createState() =>
      _SchoolPublicPageScreenState();
}

class _SchoolPublicPageScreenState
    extends ConsumerState<SchoolPublicPageScreen> {
  late Future<Map<String, dynamic>?> _page;
  late Future<List<Map<String, dynamic>>> _posts;
  late Future<List<Map<String, dynamic>>> _media;

  @override
  void initState() {
    super.initState();
    final repo = ref.read(socialRepositoryProvider);
    _page = repo.getSchoolPagePublicProfile(widget.schoolPageId);
    _posts = repo.getSchoolPagePosts(widget.schoolPageId);
    _media = repo.getSchoolPageMedia(widget.schoolPageId);
  }

  Future<void> _reportSchoolPage(BuildContext context) async {
    String reason = 'inappropriate_content';
    final detailsController = TextEditingController();
    final submitted = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Report School Page'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: reason,
                decoration: const InputDecoration(
                  labelText: 'Reason',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(
                    value: 'inappropriate_content',
                    child: Text('Inappropriate content'),
                  ),
                  DropdownMenuItem(
                    value: 'misinformation',
                    child: Text('Misinformation'),
                  ),
                  DropdownMenuItem(
                    value: 'impersonation',
                    child: Text('Impersonation'),
                  ),
                  DropdownMenuItem(value: 'spam', child: Text('Spam')),
                  DropdownMenuItem(
                    value: 'safety_concern',
                    child: Text('Safety concern'),
                  ),
                  DropdownMenuItem(value: 'other', child: Text('Other')),
                ],
                onChanged: (v) {
                  if (v != null) setDialogState(() => reason = v);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: detailsController,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Additional details (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogCtx, true),
              child: const Text('Submit Report'),
            ),
          ],
        ),
      ),
    );
    final details = detailsController.text.trim();
    detailsController.dispose();
    if (submitted != true || !mounted) return;
    try {
      await ref.read(socialRepositoryProvider).reportSchoolContentOrPage(
            targetType: 'school_page',
            targetId: widget.schoolPageId,
            reasonCategory: reason,
            details: details.isEmpty ? null : details,
          );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Report submitted for review.')),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatUserFriendlyError(error))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      body: FutureBuilder<Map<String, dynamic>?>(
        future: _page,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final school = snapshot.data;
          if (school == null) {
            return Center(child: Text(l10n.schoolPagesNotFound));
          }
          final levels =
              (school['education_levels'] as List<dynamic>? ?? const [])
                  .map((value) => value.toString())
                  .join(', ');
          final coverPath = school['cover_storage_path']?.toString();
          final logoPath = school['logo_storage_path']?.toString();
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              if (coverPath != null && coverPath.isNotEmpty) ...[
                Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.bottomCenter,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: SizedBox(
                        width: double.infinity,
                        height: 200,
                        child: _SchoolSignedMediaView(
                          storagePath: coverPath,
                          mediaKind: 'image',
                          height: 200,
                          fit: BoxFit.cover,
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: -44,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        child: logoPath != null && logoPath.isNotEmpty
                            ? ClipOval(
                                child: SizedBox(
                                  width: 84,
                                  height: 84,
                                  child: _SchoolSignedMediaView(
                                    storagePath: logoPath,
                                    mediaKind: 'image',
                                    height: 84,
                                    fit: BoxFit.cover,
                                    borderRadius: BorderRadius.circular(42),
                                  ),
                                ),
                              )
                            : const CircleAvatar(
                                radius: 42,
                                child: Icon(Icons.account_balance, size: 42),
                              ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 52),
              ] else if (logoPath != null && logoPath.isNotEmpty) ...[
                Center(
                  child: ClipOval(
                    child: SizedBox(
                      width: 84,
                      height: 84,
                      child: _SchoolSignedMediaView(
                        storagePath: logoPath,
                        mediaKind: 'image',
                        height: 84,
                        fit: BoxFit.cover,
                        borderRadius: BorderRadius.circular(42),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ] else ...[
                const CircleAvatar(
                  radius: 42,
                  child: Icon(Icons.account_balance, size: 42),
                ),
                const SizedBox(height: 12),
              ],
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      school['display_name']?.toString() ?? '',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ),
                  if (school['is_verified'] == true) ...[
                    const SizedBox(width: 8),
                    const Tooltip(
                      message: 'Verified school',
                      child: Icon(
                        Icons.verified,
                        color: Color(0xff0f4c81),
                        size: 24,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 6),
              Center(
                child: Chip(
                  avatar: Icon(
                    school['is_verified'] == true
                        ? Icons.verified_outlined
                        : Icons.hourglass_top_rounded,
                    size: 16,
                    color: school['is_verified'] == true
                        ? const Color(0xff0f4c81)
                        : const Color(0xffb45309),
                  ),
                  label: Text(
                    school['is_verified'] == true
                        ? 'Verified Official School'
                        : (school['verification_status'] == 'pending'
                            ? 'Unverified School Page · Pending Verification'
                            : 'Unverified School Page'),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: school['is_verified'] == true
                          ? const Color(0xff0f4c81)
                          : const Color(0xffb45309),
                    ),
                  ),
                  backgroundColor: school['is_verified'] == true
                      ? const Color(0xffeff6ff)
                      : const Color(0xfffffbeb),
                  side: BorderSide(
                    color: school['is_verified'] == true
                        ? const Color(0xffbfdbfe)
                        : const Color(0xfffde68a),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                [
                      school['locality'],
                      school['district'],
                      school['region'],
                      school['country_name'],
                    ]
                    .whereType<String>()
                    .where((part) => part.isNotEmpty)
                    .join(', '),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (ref.watch(supabaseClientProvider)?.auth.currentSession !=
                      null)
                    Builder(
                      builder: (context) {
                        final session = ref
                            .watch(supabaseClientProvider)
                            ?.auth
                            .currentSession;
                        final accountRole =
                            (session?.user.userMetadata?['account_role']
                                    as String?)
                                ?.trim()
                                .toLowerCase();
                        final viewerRole = accountRole == 'teacher'
                            ? 'teacher'
                            : accountRole == 'learner'
                                ? 'learner'
                                : 'parent';
                        final followState = ref.watch(
                          globalFollowStateProvider,
                        );
                        final isFollowing = followState.isFollowing(
                          'school',
                          widget.schoolPageId,
                          fallback: school['viewer_is_following'] == true,
                        );
                        return FilledButton.tonalIcon(
                          onPressed: () async {
                            try {
                              await ref
                                  .read(globalFollowStateProvider.notifier)
                                  .toggleFollow(
                                    viewerRole: viewerRole,
                                    targetKind: 'school',
                                    targetId: widget.schoolPageId,
                                    currentFollowing: isFollowing,
                                  );
                              if (!context.mounted) return;
                              setState(() {
                                _page = ref
                                    .read(socialRepositoryProvider)
                                    .getSchoolPagePublicProfile(
                                      widget.schoolPageId,
                                    );
                              });
                            } catch (error) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      formatUserFriendlyError(error),
                                    ),
                                  ),
                                );
                              }
                            }
                          },
                          icon: Icon(
                            isFollowing
                                ? Icons.check
                                : Icons.add,
                          ),
                          label: Text(
                            '${isFollowing ? l10n.parentSocialUnfollow : l10n.schoolPagesFollow} · ${followState.effectiveFollowersCount('school', widget.schoolPageId, serverCount: (school['followers_count'] as num?)?.toInt() ?? 0, serverFollowing: school['viewer_is_following'] == true)}',
                          ),
                        );
                      },
                    ),
                  OutlinedButton.icon(
                    key: const Key('school_page_public_calendar_button'),
                    onPressed: () {
                      final rawCountry =
                          (school['country_code']?.toString() ?? '')
                              .trim()
                              .toUpperCase();
                      context.push(
                        Uri(
                          path: '/calendar',
                          queryParameters: {
                            'schoolPageId': widget.schoolPageId,
                            if (rawCountry.isNotEmpty) 'country': rawCountry,
                          },
                        ).toString(),
                      );
                    },
                    icon: const Icon(Icons.calendar_month_outlined),
                    label: Text(l10n.schoolPagesViewCalendar),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      Clipboard.setData(
                        ClipboardData(text: '/schools/${widget.schoolPageId}'),
                      );
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('School Page link copied')),
                      );
                    },
                    icon: const Icon(Icons.share_outlined),
                    label: const Text('Share'),
                  ),
                  if (school['viewer_is_manager'] == true)
                    FilledButton.icon(
                      onPressed: () => context.push(
                        '/schools/${widget.schoolPageId}/manage',
                      ),
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('Manage'),
                    ),
                  if (ref.watch(supabaseClientProvider)?.auth.currentSession !=
                          null &&
                      school['viewer_is_manager'] != true)
                    OutlinedButton.icon(
                      onPressed: () => _reportSchoolPage(context),
                      icon: const Icon(Icons.flag_outlined),
                      label: const Text('Report'),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              _SchoolSection(
                title: l10n.schoolPagesAbout,
                body: school['description']?.toString() ?? '',
              ),
              _SchoolSection(title: l10n.schoolPagesAcademics, body: levels),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.schoolPagesPosts,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      FutureBuilder<List<Map<String, dynamic>>>(
                        future: _posts,
                        builder: (context, postSnap) {
                          if (postSnap.connectionState !=
                              ConnectionState.done) {
                            return const Padding(
                              padding: EdgeInsets.all(8),
                              child: CircularProgressIndicator(),
                            );
                          }
                          if (postSnap.hasError) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(formatUserFriendlyError(postSnap.error!)),
                                const SizedBox(height: 8),
                                OutlinedButton.icon(
                                  onPressed: () => setState(() {
                                    _posts = ref
                                        .read(socialRepositoryProvider)
                                        .getSchoolPagePosts(widget.schoolPageId);
                                  }),
                                  icon: const Icon(Icons.refresh, size: 16),
                                  label: const Text('Retry'),
                                ),
                              ],
                            );
                          }
                          final posts = postSnap.data ?? const [];
                          if (posts.isEmpty) {
                            return const Text('No school posts yet.');
                          }
                          return Column(
                            children: posts
                                .map(
                                  (post) {
                                    final media = (post['media'] as List?) ?? const [];
                                    return Padding(
                                      padding: const EdgeInsets.only(bottom: 16),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            post['title']?.toString() ?? '',
                                            style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            post['author_name']?.toString() ?? 'School Staff',
                                            style: Theme.of(context).textTheme.bodySmall,
                                          ),
                                          const SizedBox(height: 6),
                                          Text(post['content']?.toString() ?? ''),
                                          if (media.isNotEmpty) ...[
                                            const SizedBox(height: 10),
                                            _SchoolPostMediaCarousel(media: media),
                                          ],
                                          const SizedBox(height: 6),
                                          Text(
                                            '👍 ${post['likes_count'] ?? 0} · 💬 ${post['comments_count'] ?? 0} · ↗ ${post['shares_count'] ?? 0}',
                                            style: Theme.of(context).textTheme.bodySmall,
                                          ),
                                          const Divider(height: 20),
                                        ],
                                      ),
                                    );
                                  },
                                )
                                .toList(),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Photos, Videos & Documents',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      FutureBuilder<List<Map<String, dynamic>>>(
                        future: _media,
                        builder: (context, mediaSnap) {
                          if (mediaSnap.connectionState !=
                              ConnectionState.done) {
                            return const Padding(
                              padding: EdgeInsets.all(8),
                              child: CircularProgressIndicator(),
                            );
                          }
                          if (mediaSnap.hasError) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(formatUserFriendlyError(mediaSnap.error!)),
                                const SizedBox(height: 8),
                                OutlinedButton.icon(
                                  onPressed: () => setState(() {
                                    _media = ref
                                        .read(socialRepositoryProvider)
                                        .getSchoolPageMedia(widget.schoolPageId);
                                  }),
                                  icon: const Icon(Icons.refresh, size: 16),
                                  label: const Text('Retry'),
                                ),
                              ],
                            );
                          }
                          final items = mediaSnap.data ?? const [];
                          if (items.isEmpty) {
                            return const Text('No public media uploaded yet.');
                          }
                          return GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 3,
                                  crossAxisSpacing: 8,
                                  mainAxisSpacing: 8,
                                ),
                            itemCount: items.length,
                            itemBuilder: (context, index) {
                              final m = items[index];
                              final path = m['storage_path']?.toString() ?? '';
                              final kind = m['media_kind']?.toString() ?? 'image';
                              return ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: _SchoolSignedMediaView(
                                  key: ValueKey('grid-$path'),
                                  storagePath: path,
                                  mediaKind: kind,
                                  height: 110,
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
              if (ref.watch(supabaseClientProvider)?.auth.currentSession != null)
                Card(
                  margin: const EdgeInsets.only(top: 12),
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Builder(
                      builder: (context) {
                        final session = ref
                            .watch(supabaseClientProvider)
                            ?.auth
                            .currentSession;
                        final accountRole =
                            (session?.user.userMetadata?['account_role']
                                    as String?)
                                ?.trim()
                                .toLowerCase();
                        final actorRole = accountRole == 'teacher'
                            ? 'teacher'
                            : accountRole == 'learner'
                                ? 'learner'
                                : 'parent';
                        return CommentsSection(
                          target: CommentTarget(
                            type: school['is_official_platform_page'] == true
                                ? CommentTargetType.countryPage
                                : CommentTargetType.schoolPage,
                            id: widget.schoolPageId,
                          ),
                          actorRole: actorRole,
                          canModerateTarget:
                              school['viewer_is_manager'] == true,
                          shrinkWrap: true,
                        );
                      },
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _SchoolPostMediaCarousel extends StatefulWidget {
  const _SchoolPostMediaCarousel({required this.media});

  final List<dynamic> media;

  @override
  State<_SchoolPostMediaCarousel> createState() =>
      _SchoolPostMediaCarouselState();
}

class _SchoolPostMediaCarouselState extends State<_SchoolPostMediaCarousel> {
  final PageController _controller = PageController();
  int _index = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final seen = <String>{};
    final items = <Map<String, dynamic>>[];
    for (final raw in widget.media) {
      if (raw is! Map) continue;
      final m = Map<String, dynamic>.from(raw);
      final path = m['storage_path']?.toString().trim() ?? '';
      if (path.isNotEmpty && seen.add(path)) {
        items.add(m);
      }
    }
    if (items.isEmpty) return const SizedBox.shrink();
    final safeIndex = _index.clamp(0, items.length - 1);

    return Column(
      children: [
        LayoutBuilder(
          builder: (context, constraints) => SizedBox(
            height: constraints.maxWidth.clamp(220.0, 420.0),
            child: Stack(
            children: [
              ScrollConfiguration(
                behavior: ScrollConfiguration.of(context).copyWith(
                  dragDevices: {
                    PointerDeviceKind.touch,
                    PointerDeviceKind.mouse,
                    PointerDeviceKind.trackpad,
                  },
                ),
                child: PageView.builder(
                  controller: _controller,
                  itemCount: items.length,
                  onPageChanged: (i) => setState(() => _index = i),
                  itemBuilder: (context, i) {
                    final m = items[i];
                    final path = m['storage_path'].toString();
                    return ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: _SchoolSignedMediaView(
                        key: ValueKey('post-$path'),
                        storagePath: path,
                        mediaKind: m['media_kind']?.toString() ?? 'image',
                      ),
                    );
                  },
                ),
              ),
              if (items.length > 1)
                Positioned(
                  top: 10,
                  right: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${safeIndex + 1}/${items.length}',
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ),
                ),
            ],
          ),
          ),
        ),
        if (items.length > 1) ...[
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
              items.length,
              (i) => Container(
                width: safeIndex == i ? 16 : 6,
                height: 6,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                decoration: BoxDecoration(
                  color: _index == i
                      ? const Color(0xFF0F4C81)
                      : const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _SchoolSignedMediaView extends ConsumerStatefulWidget {
  const _SchoolSignedMediaView({
    super.key,
    required this.storagePath,
    required this.mediaKind,
    this.height,
    this.fit = BoxFit.contain,
    this.borderRadius,
  });

  final String storagePath;
  final String mediaKind;
  final double? height;
  final BoxFit fit;
  final BorderRadius? borderRadius;

  @override
  ConsumerState<_SchoolSignedMediaView> createState() =>
      _SchoolSignedMediaViewState();
}

class _SchoolSignedMediaViewState
    extends ConsumerState<_SchoolSignedMediaView> {
  late Future<String> _urlFuture;

  @override
  void initState() {
    super.initState();
    _loadUrl();
  }

  @override
  void didUpdateWidget(covariant _SchoolSignedMediaView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.storagePath != widget.storagePath) {
      _loadUrl();
    }
  }

  void _loadUrl() {
    _urlFuture = ref
        .read(socialRepositoryProvider)
        .createSchoolPageMediaSignedUrl(widget.storagePath);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
    future: _urlFuture,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return SizedBox(
          height: widget.height,
          child: const Center(child: CircularProgressIndicator()),
        );
      }
      final url = snapshot.data;
      if (url == null || url.isEmpty || snapshot.hasError) {
        return Container(
          height: widget.height,
          color: const Color(0xFFF1F5F9),
          alignment: Alignment.center,
          child: const Icon(Icons.broken_image_outlined, color: Color(0xFF64748B)),
        );
      }
      if (widget.mediaKind == 'video' || widget.mediaKind == 'document') {
        final isVideo = widget.mediaKind == 'video';
        return InkWell(
          onTap: () => launchUrl(Uri.parse(url)),
          child: Container(
            height: widget.height,
            width: double.infinity,
            color: const Color(0xFFF1F5F9),
            alignment: Alignment.center,
            child: Icon(
              isVideo ? Icons.play_circle_fill : Icons.picture_as_pdf_outlined,
              size: 40,
              color: const Color(0xFF0F4C81),
            ),
          ),
        );
      }
      return LearnTZImage(
        imageUrl: url,
        height: widget.height,
        width: double.infinity,
        fit: widget.fit,
        borderRadius: widget.borderRadius ?? BorderRadius.circular(12),
        enableFullScreen: true,
      );
    },
  );
}

class _SchoolSection extends StatelessWidget {
  const _SchoolSection({required this.title, required this.body});
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(body),
        ],
      ),
    ),
  );
}
