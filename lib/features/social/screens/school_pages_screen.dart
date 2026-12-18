import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../../core/state/app_providers.dart';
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
        _error = error.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.schoolPagesTitle),
        actions: [
          IconButton(
            tooltip: 'Create School Page',
            onPressed: () => context.push('/schools/create'),
            icon: const Icon(Icons.add_business_outlined),
          ),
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
                              : const Chip(
                                  label: Text(
                                    'Pending verification',
                                    style: TextStyle(fontSize: 11),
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
    _media = repo.getSchoolPageMedia(widget.schoolPageId).catchError((_) => <Map<String, dynamic>>[]);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.schoolPagesTitle)),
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
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              CircleAvatar(
                radius: 42,
                child: const Icon(Icons.account_balance, size: 42),
              ),
              const SizedBox(height: 12),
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
                    FilledButton.tonalIcon(
                      onPressed: () async {
                        try {
                          await ref
                              .read(socialRepositoryProvider)
                              .toggleSchoolPageFollow(widget.schoolPageId);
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
                              SnackBar(content: Text(error.toString())),
                            );
                          }
                        }
                      },
                      icon: Icon(
                        school['viewer_is_following'] == true
                            ? Icons.check
                            : Icons.add,
                      ),
                      label: Text(
                        '${school['viewer_is_following'] == true ? l10n.parentSocialUnfollow : l10n.schoolPagesFollow} · ${school['followers_count'] ?? 0}',
                      ),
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
                          final posts = postSnap.data ?? const [];
                          if (posts.isEmpty) {
                            return const Text('No school posts yet.');
                          }
                          return Column(
                            children: posts
                                .map(
                                  (post) {
                                    final media = (post['media'] as List?) ?? const [];
                                    return ListTile(
                                      contentPadding: EdgeInsets.zero,
                                      title: Text(
                                        post['title']?.toString() ?? '',
                                      ),
                                      subtitle: Text(
                                        '${post['author_name'] ?? 'School Staff'}\n${post['content'] ?? ''}\n'
                                        '👍 ${post['likes_count'] ?? 0} · 💬 ${post['comments_count'] ?? 0} · ↗ ${post['shares_count'] ?? 0}'
                                        '${media.isNotEmpty ? ' · 📎 ${media.length} media' : ''}',
                                      ),
                                      isThreeLine: true,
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
                          final items = mediaSnap.data ?? const [];
                          if (items.isEmpty) {
                            return const Text('No public media uploaded yet.');
                          }
                          return Column(
                            children: items
                                .map(
                                  (m) => ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading: Icon(switch (m['media_kind']) {
                                      'video' => Icons.videocam_outlined,
                                      'document' => Icons.picture_as_pdf_outlined,
                                      _ => Icons.image_outlined,
                                    }),
                                    title: Text(
                                      m['title']?.toString() ?? m['media_kind'].toString(),
                                    ),
                                    subtitle: Text('${m['media_kind']} • ${m['mime_type']}'),
                                  ),
                                )
                                .toList(),
                          );
                        },
                      ),
                    ],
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
