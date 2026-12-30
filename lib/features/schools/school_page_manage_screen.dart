import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/routing/app_router.dart';
import '../../core/utils/user_friendly_error.dart';
import '../../core/widgets/post_timestamp.dart';
import '../../l10n/generated/app_localizations.dart';
import '../calendar/widgets/school_events_manage_tab.dart';
import '../social/social_models.dart';
import '../social/social_providers.dart';
import '../social/social_repository.dart';
import '../social/widgets/social_author_avatar.dart';
import '../social/widgets/social_media_gallery.dart';
import '../social/widgets/social_post_widgets.dart';

/// Complete School Page Owner & Staff Management Dashboard.
///
/// Independent of institutional verification/approval status: an authorized
/// owner/administrator/editor/moderator can manage their page regardless of
/// whether verification is unverified, pending, verified, or rejected.
class SchoolPageManageScreen extends ConsumerStatefulWidget {
  const SchoolPageManageScreen({super.key, required this.schoolPageId});

  final String schoolPageId;

  @override
  ConsumerState<SchoolPageManageScreen> createState() =>
      _SchoolPageManageScreenState();
}

class _SchoolPageManageScreenState extends ConsumerState<SchoolPageManageScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  // Profile & Settings controllers
  final _displayName = TextEditingController();
  final _description = TextEditingController();
  final _motto = TextEditingController();
  final _history = TextEditingController();
  final _mission = TextEditingController();
  final _vision = TextEditingController();
  final _address = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _website = TextEditingController();
  final _regNumber = TextEditingController();
  final _verExplanation = TextEditingController();

  // Post composer
  final _postTitle = TextEditingController();
  final _postContent = TextEditingController();

  // Staff invite
  final _staffEmail = TextEditingController();
  String _staffRole = 'editor';

  Map<String, dynamic>? _profile;
  List<Map<String, dynamic>> _posts = const [];
  List<Map<String, dynamic>> _pendingPostMedia = const [];
  List<Map<String, dynamic>> _media = const [];
  List<Map<String, dynamic>> _comments = const [];
  List<Map<String, dynamic>> _staff = const [];
  List<Map<String, dynamic>> _teacherAssociations = const [];
  Map<String, dynamic> _analytics = const {};
  SocialFeedPage? _globalFeed;
  bool _globalFeedLoading = false;

  bool _loading = true;
  bool _busy = false;
  String? _error;

  SocialRepository get _repo => ref.read(socialRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 8, vsync: this);
    _loadAll();
    _loadGlobalFeed();
  }

  @override
  void dispose() {
    _tabs.dispose();
    _displayName.dispose();
    _description.dispose();
    _motto.dispose();
    _history.dispose();
    _mission.dispose();
    _vision.dispose();
    _address.dispose();
    _email.dispose();
    _phone.dispose();
    _website.dispose();
    _regNumber.dispose();
    _verExplanation.dispose();
    _postTitle.dispose();
    _postContent.dispose();
    _staffEmail.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final profile = await _repo.getSchoolPagePublicProfile(widget.schoolPageId);
      if (profile == null) {
        if (!mounted) return;
        setState(() {
          _error = 'School page not found or access denied.';
          _loading = false;
        });
        return;
      }
      final results = await Future.wait([
        _repo.getSchoolPageManagePosts(widget.schoolPageId).catchError(
              (_) => _repo.getSchoolPagePosts(widget.schoolPageId),
            ),
        _repo.getSchoolPageMedia(widget.schoolPageId),
        _repo.getSchoolPageStaff(widget.schoolPageId).catchError((_) => <Map<String, dynamic>>[]),
        _repo.getSchoolPageComments(widget.schoolPageId).catchError((_) => <Map<String, dynamic>>[]),
        _repo.getSchoolPageAnalytics(widget.schoolPageId).catchError((_) => <String, dynamic>{}),
        if (profile['school_id'] != null)
          _repo
              .getSchoolTeacherAssociations(profile['school_id'].toString())
              .catchError((_) => <Map<String, dynamic>>[])
        else
          Future.value(<Map<String, dynamic>>[]),
      ]);
      if (!mounted) return;
      _displayName.text = profile['display_name']?.toString() ?? '';
      _description.text = profile['description']?.toString() ?? '';
      _motto.text = profile['motto']?.toString() ?? '';
      _history.text = profile['history']?.toString() ?? '';
      _mission.text = profile['mission']?.toString() ?? '';
      _vision.text = profile['vision']?.toString() ?? '';
      _address.text = profile['physical_address']?.toString() ?? '';
      _email.text = profile['official_email']?.toString() ?? '';
      _phone.text = profile['official_phone']?.toString() ?? '';
      _website.text = profile['website']?.toString() ?? '';
      _regNumber.text = profile['registration_number']?.toString() ?? '';

      setState(() {
        _profile = profile;
        _posts = results[0] as List<Map<String, dynamic>>;
        _media = results[1] as List<Map<String, dynamic>>;
        _staff = results[2] as List<Map<String, dynamic>>;
        _comments = results[3] as List<Map<String, dynamic>>;
        _analytics = results[4] as Map<String, dynamic>;
        _teacherAssociations = results[5] as List<Map<String, dynamic>>;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = formatUserFriendlyError(e);
        _loading = false;
      });
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _attachPostMedia(String mediaKind) async {
    final allowed = mediaKind == 'video'
        ? ['mp4', 'mov', 'webm']
        : ['jpg', 'jpeg', 'png', 'webp'];
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: allowed,
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final file = result.files.first;
    final bytes = file.bytes;
    if (bytes == null) {
      _snack('Unable to read selected file.');
      return;
    }
    final mime = _inferMime(file.extension ?? allowed.first, mediaKind);
    setState(() => _busy = true);
    try {
      final uploaded = await _repo.uploadSchoolPagePostMedia(
        schoolPageId: widget.schoolPageId,
        bytes: bytes,
        filename: file.name,
        mimeType: mime,
        mediaKind: mediaKind,
      );
      if (!mounted) return;
      setState(() {
        _pendingPostMedia = [
          ..._pendingPostMedia,
          {...uploaded, 'title': file.name},
        ];
      });
      _snack('${mediaKind == 'video' ? 'Video' : 'Image'} attached.');
    } catch (e) {
      _snack(formatUserFriendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _publishPost({String status = 'published', DateTime? scheduledFor}) async {
    if (_postTitle.text.trim().length < 4 || _postContent.text.trim().length < 10) {
      _snack('Enter a title (4+ chars) and content (10+ chars).');
      return;
    }
    setState(() => _busy = true);
    try {
      await _repo.createSchoolPagePost(
        schoolPageId: widget.schoolPageId,
        title: _postTitle.text.trim(),
        content: _postContent.text.trim(),
        status: status,
        scheduledFor: scheduledFor,
        media: _pendingPostMedia,
      );
      _postTitle.clear();
      _postContent.clear();
      setState(() => _pendingPostMedia = const []);
      _snack(status == 'draft' ? 'Draft saved!' : 'Post published!');
      await _loadAll();
    } catch (e) {
      _snack(formatUserFriendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editPost(Map<String, dynamic> post) async {
    final titleCtrl = TextEditingController(text: post['title']?.toString() ?? '');
    final bodyCtrl = TextEditingController(text: post['content']?.toString() ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Post'),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Title')),
              const SizedBox(height: 12),
              TextField(controller: bodyCtrl, maxLines: 4, decoration: const InputDecoration(labelText: 'Content')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    final t = titleCtrl.text.trim();
    final c = bodyCtrl.text.trim();
    titleCtrl.dispose();
    bodyCtrl.dispose();
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await _repo.updateSchoolPagePost(postId: post['id'].toString(), title: t, content: c);
      _snack('Post updated.');
      await _loadAll();
    } catch (e) {
      _snack(formatUserFriendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deletePost(String postId) async {
    setState(() => _busy = true);
    try {
      await _repo.deleteSchoolPagePost(postId);
      _snack('Post removed.');
      await _loadAll();
    } catch (e) {
      _snack(formatUserFriendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _inferMime(String ext, String mediaKind) {
    final lower = ext.toLowerCase();
    if (lower == 'png') return 'image/png';
    if (lower == 'webp') return 'image/webp';
    if (lower == 'mp4') return 'video/mp4';
    if (lower == 'mov') return 'video/quicktime';
    if (lower == 'webm') return 'video/webm';
    if (lower == 'pdf') return 'application/pdf';
    if (mediaKind == 'video') return 'video/mp4';
    if (mediaKind == 'document') return 'application/pdf';
    return 'image/jpeg';
  }

  Future<void> _pickAndUploadMedia(String mediaKind) async {
    final allowed = switch (mediaKind) {
      'video' => ['mp4', 'mov', 'webm'],
      'document' => ['pdf'],
      _ => ['jpg', 'jpeg', 'png', 'webp'],
    };
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: allowed,
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final file = result.files.first;
    final Uint8List? bytes = file.bytes;
    if (bytes == null) {
      _snack('Unable to read selected file bytes.');
      return;
    }
    final ext = file.extension ?? allowed.first;
    final mime = _inferMime(ext, mediaKind);
    setState(() => _busy = true);
    try {
      await _repo.uploadAndRegisterSchoolPageMedia(
        schoolPageId: widget.schoolPageId,
        mediaKind: mediaKind,
        bytes: bytes,
        filename: file.name,
        mimeType: mime,
        title: file.name,
      );
      _snack('${mediaKind.toUpperCase()} uploaded!');
      await _loadAll();
    } catch (e) {
      _snack(formatUserFriendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveProfile() async {
    setState(() => _busy = true);
    try {
      await _repo.updateSchoolPageProfile(widget.schoolPageId, {
        'display_name': _displayName.text.trim(),
        'description': _description.text.trim(),
        'motto': _motto.text.trim(),
        'history': _history.text.trim(),
        'mission': _mission.text.trim(),
        'vision': _vision.text.trim(),
        'physical_address': _address.text.trim(),
        'official_email': _email.text.trim(),
        'official_phone': _phone.text.trim(),
        'website': _website.text.trim(),
      });
      _snack('School profile updated.');
      await _loadAll();
    } catch (e) {
      _snack(formatUserFriendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _changePublicationStatus(String nextStatus) async {
    setState(() => _busy = true);
    try {
      await _repo.setSchoolPagePublicationStatus(widget.schoolPageId, nextStatus);
      _snack('Publication status updated to $nextStatus.');
      await _loadAll();
    } catch (e) {
      _snack(formatUserFriendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submitVerification() async {
    setState(() => _busy = true);
    try {
      final res = await _repo.submitSchoolInstitutionalVerification(
        widget.schoolPageId,
        {
          'registration_number': _regNumber.text.trim(),
          'explanation': _verExplanation.text.trim(),
        },
      );
      _snack('Verification submitted (${res['application_reference']}).');
      await _loadAll();
    } catch (e) {
      _snack(formatUserFriendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _inviteStaff() async {
    final target = _staffEmail.text.trim();
    if (target.isEmpty) {
      _snack('Enter staff member email or user ID.');
      return;
    }
    setState(() => _busy = true);
    try {
      await _repo.manageSchoolPageStaff(
        schoolPageId: widget.schoolPageId,
        targetEmailOrId: target,
        managerRole: _staffRole,
        grant: true,
      );
      _staffEmail.clear();
      _snack('Staff role $_staffRole assigned.');
      await _loadAll();
    } catch (e) {
      _snack(formatUserFriendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _revokeStaff(Map<String, dynamic> member) async {
    setState(() => _busy = true);
    try {
      await _repo.manageSchoolPageStaff(
        schoolPageId: widget.schoolPageId,
        targetEmailOrId: member['user_id'].toString(),
        managerRole: member['manager_role'].toString(),
        grant: false,
      );
      _snack('Staff access revoked.');
      await _loadAll();
    } catch (e) {
      _snack(formatUserFriendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Manage School Page')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final p = _profile;
    if (_error != null || p == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Manage School Page')),
        body: Center(child: Text(_error ?? 'School page not found')),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('Manage · ${p['display_name']}'),
        actions: [
          TextButton.icon(
            onPressed: () => context.push('/schools/${widget.schoolPageId}'),
            icon: const Icon(Icons.public),
            label: const Text('Public View'),
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          tabs: [
            const Tab(text: 'Posts'),
            const Tab(text: 'Global Feed'),
            const Tab(text: 'Media & Docs'),
            const Tab(text: 'Profile & Settings'),
            const Tab(text: 'Comments'),
            const Tab(text: 'Staff'),
            Tab(
              text:
                  AppLocalizations.of(context)?.schoolEventsTabTitle ??
                  'Calendar & Events',
            ),
            const Tab(text: 'Analytics'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _buildPostsTab(p),
          _buildGlobalFeedTab(),
          _buildMediaTab(p),
          _buildProfileSettingsTab(p),
          _buildCommentsTab(),
          _buildStaffTab(),
          SchoolEventsManageTab(
            schoolPageId: widget.schoolPageId,
            isSuspended: p['moderation_status'] == 'suspended',
          ),
          _buildAnalyticsTab(),
        ],
      ),
    );
  }

  Widget _buildPostsTab(Map<String, dynamic> p) {
    final suspended = p['moderation_status'] == 'suspended';
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (suspended)
          const Card(
            color: Color(0xFFFEF2F2),
            child: ListTile(
              leading: Icon(Icons.block, color: Color(0xFFB91C1C)),
              title: Text('Page Suspended'),
              subtitle: Text('New posts cannot be published while moderation status is suspended.'),
            ),
          ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Create School Post', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                TextField(
                  controller: _postTitle,
                  decoration: const InputDecoration(
                    labelText: 'Post Title',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _postContent,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Announcement or update',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                if (_pendingPostMedia.isNotEmpty) ...[
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: _pendingPostMedia
                        .map(
                          (m) => InputChip(
                            avatar: Icon(
                              m['media_kind'] == 'video'
                                  ? Icons.videocam_outlined
                                  : Icons.image_outlined,
                              size: 16,
                            ),
                            label: Text(m['title']?.toString() ?? m['media_kind'].toString()),
                            onDeleted: _busy
                                ? null
                                : () => setState(() {
                                    _pendingPostMedia = _pendingPostMedia
                                        .where((x) => x['storage_path'] != m['storage_path'])
                                        .toList();
                                  }),
                          ),
                        )
                        .toList(),
                  ),
                  const SizedBox(height: 12),
                ],
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: (_busy || suspended) ? null : () => _attachPostMedia('image'),
                      icon: const Icon(Icons.add_photo_alternate_outlined),
                      label: const Text('Attach Photo'),
                    ),
                    OutlinedButton.icon(
                      onPressed: (_busy || suspended) ? null : () => _attachPostMedia('video'),
                      icon: const Icon(Icons.video_call_outlined),
                      label: const Text('Attach Video'),
                    ),
                    OutlinedButton.icon(
                      onPressed: (_busy || suspended) ? null : () => _publishPost(status: 'draft'),
                      icon: const Icon(Icons.save_outlined),
                      label: const Text('Save Draft'),
                    ),
                    FilledButton.icon(
                      onPressed: (_busy || suspended) ? null : () => _publishPost(status: 'published'),
                      icon: const Icon(Icons.send),
                      label: const Text('Publish Post'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text('Published Posts (${_posts.length})', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        if (_posts.isEmpty)
          const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('No posts published yet.')))
        else
          ..._posts.map(
            (post) {
              final isDraft = post['status'] == 'draft';
              final mediaCount = (post['media'] as List?)?.length ?? 0;
              return Card(
                child: ListTile(
                  title: Row(
                    children: [
                      Expanded(child: Text(post['title']?.toString() ?? '')),
                      if (isDraft) const Chip(label: Text('Draft')),
                    ],
                  ),
                  subtitle: Text(
                    '${post['content'] ?? ''}\nBy ${post['author_name'] ?? 'Staff'}'
                    '${mediaCount > 0 ? ' • $mediaCount media' : ''}',
                  ),
                  isThreeLine: true,
                  trailing: Wrap(
                    spacing: 4,
                    children: [
                      if (isDraft)
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () async {
                                  setState(() => _busy = true);
                                  try {
                                    await _repo.publishSchoolPageDraft(post['id'].toString());
                                    _snack('Draft published!');
                                    await _loadAll();
                                  } catch (e) {
                                    _snack(formatUserFriendlyError(e));
                                  } finally {
                                    if (mounted) setState(() => _busy = false);
                                  }
                                },
                          child: const Text('Publish'),
                        ),
                      IconButton(
                        tooltip: 'Edit Post',
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: _busy ? null : () => _editPost(post),
                      ),
                      IconButton(
                        tooltip: 'Delete Post',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: _busy ? null : () => _deletePost(post['id'].toString()),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _buildMediaTab(Map<String, dynamic> p) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Upload Page Media & Documents', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: _busy ? null : () => _pickAndUploadMedia('logo'),
                    icon: const Icon(Icons.account_circle_outlined),
                    label: const Text('Change Profile Logo'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: _busy ? null : () => _pickAndUploadMedia('cover'),
                    icon: const Icon(Icons.panorama_outlined),
                    label: const Text('Change Cover Image'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => _pickAndUploadMedia('photo'),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Upload Photo'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => _pickAndUploadMedia('video'),
                    icon: const Icon(Icons.video_library_outlined),
                    label: const Text('Upload Video'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => _pickAndUploadMedia('document'),
                    icon: const Icon(Icons.picture_as_pdf_outlined),
                    label: const Text('Upload Document (PDF)'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 16),
      Text('Media Library (${_media.length})', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      if (_media.isEmpty)
        const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('No photos, videos, or documents uploaded yet.')))
      else
        ..._media.map(
          (item) => Card(
            child: ListTile(
              leading: Icon(switch (item['media_kind']) {
                'video' => Icons.videocam_outlined,
                'document' => Icons.picture_as_pdf_outlined,
                _ => Icons.image_outlined,
              }),
              title: Text(item['title']?.toString() ?? item['media_kind'].toString()),
              subtitle: Text('${item['media_kind']} • ${item['mime_type']}'),
              trailing: Wrap(
                children: [
                  IconButton(
                    tooltip: 'Open',
                    icon: const Icon(Icons.open_in_new),
                    onPressed: () async {
                      final url = await _repo.createSchoolPageMediaSignedUrl(
                        item['storage_path'].toString(),
                      );
                      await launchUrl(Uri.parse(url));
                    },
                  ),
                  IconButton(
                    tooltip: 'Delete',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: _busy
                        ? null
                        : () async {
                            setState(() => _busy = true);
                            try {
                              await _repo.deleteSchoolPageMedia(item['id'].toString());
                              _snack('Media deleted.');
                              await _loadAll();
                            } catch (e) {
                              _snack(formatUserFriendlyError(e));
                            } finally {
                              if (mounted) setState(() => _busy = false);
                            }
                          },
                  ),
                ],
              ),
            ),
          ),
        ),
    ],
  );

  Widget _buildProfileSettingsTab(Map<String, dynamic> p) {
    final pubStatus = p['publication_status']?.toString() ?? 'published';
    final verStatus = p['verification_status']?.toString() ?? 'unverified';
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Edit School Profile', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                TextField(controller: _displayName, decoration: const InputDecoration(labelText: 'Display Name', border: OutlineInputBorder())),
                const SizedBox(height: 12),
                TextField(controller: _description, maxLines: 3, decoration: const InputDecoration(labelText: 'Description', border: OutlineInputBorder())),
                const SizedBox(height: 12),
                TextField(controller: _motto, decoration: const InputDecoration(labelText: 'Motto', border: OutlineInputBorder())),
                const SizedBox(height: 12),
                TextField(controller: _mission, maxLines: 2, decoration: const InputDecoration(labelText: 'Mission', border: OutlineInputBorder())),
                const SizedBox(height: 12),
                TextField(controller: _vision, maxLines: 2, decoration: const InputDecoration(labelText: 'Vision', border: OutlineInputBorder())),
                const SizedBox(height: 12),
                TextField(controller: _history, maxLines: 2, decoration: const InputDecoration(labelText: 'History', border: OutlineInputBorder())),
                const SizedBox(height: 12),
                TextField(controller: _address, decoration: const InputDecoration(labelText: 'Physical Address', border: OutlineInputBorder())),
                const SizedBox(height: 12),
                TextField(controller: _email, decoration: const InputDecoration(labelText: 'Official Email', border: OutlineInputBorder())),
                const SizedBox(height: 12),
                TextField(controller: _phone, decoration: const InputDecoration(labelText: 'Official Phone', border: OutlineInputBorder())),
                const SizedBox(height: 12),
                TextField(controller: _website, decoration: const InputDecoration(labelText: 'Website', border: OutlineInputBorder())),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _busy ? null : _saveProfile,
                  child: const Text('Save Profile'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Page Settings & Publication', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                Text('Current publication status: $pubStatus'),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    if (pubStatus != 'published')
                      FilledButton(
                        onPressed: _busy ? null : () => _changePublicationStatus('published'),
                        child: const Text('Publish Page'),
                      ),
                    if (pubStatus == 'published')
                      OutlinedButton(
                        onPressed: _busy ? null : () => _changePublicationStatus('archived'),
                        child: const Text('Archive Page'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Institutional Verification ($verStatus)', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                if (verStatus == 'verified')
                  const Text('This School Page holds the official LearnTZ verification badge.')
                else ...[
                  const Text('Verification is optional and independent of page publication.'),
                  const SizedBox(height: 12),
                  TextField(controller: _regNumber, decoration: const InputDecoration(labelText: 'Official Registration Number', border: OutlineInputBorder())),
                  const SizedBox(height: 12),
                  TextField(controller: _verExplanation, maxLines: 2, decoration: const InputDecoration(labelText: 'Verification Notes', border: OutlineInputBorder())),
                  const SizedBox(height: 12),
                  FilledButton.tonal(
                    onPressed: (_busy || verStatus == 'pending') ? null : _submitVerification,
                    child: Text(verStatus == 'pending' ? 'Verification Pending Review' : 'Submit Institutional Verification'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCommentsTab() => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      Text('Post Comments (${_comments.length})', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      if (_comments.isEmpty)
        const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('No comments to moderate yet.')))
      else
        ..._comments.map(
          (c) => Card(
            child: ListTile(
              title: Text(c['content']?.toString() ?? ''),
              subtitle: Text('Post: ${c['post_title'] ?? ''} • Status: ${c['status']}'),
              trailing: TextButton(
                onPressed: _busy
                    ? null
                    : () async {
                        final next = c['status'] == 'hidden' ? 'published' : 'hidden';
                        setState(() => _busy = true);
                        try {
                          await _repo.moderateSchoolPageComment(
                            commentId: c['id'].toString(),
                            status: next,
                          );
                          await _loadAll();
                        } catch (e) {
                          _snack(formatUserFriendlyError(e));
                        } finally {
                          if (mounted) setState(() => _busy = false);
                        }
                      },
                child: Text(c['status'] == 'hidden' ? 'Restore' : 'Hide'),
              ),
            ),
          ),
        ),
    ],
  );

  Widget _buildStaffTab() => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Invite / Assign Authorised Staff', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 12),
              TextField(
                controller: _staffEmail,
                decoration: const InputDecoration(
                  labelText: 'User Email or UUID',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _staffRole,
                decoration: const InputDecoration(labelText: 'Role', border: OutlineInputBorder()),
                items: const [
                  DropdownMenuItem(value: 'administrator', child: Text('Administrator')),
                  DropdownMenuItem(value: 'editor', child: Text('Editor')),
                  DropdownMenuItem(value: 'moderator', child: Text('Moderator')),
                  DropdownMenuItem(
                    value: 'communications_manager',
                    child: Text('Communications Manager'),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _staffRole = v);
                },
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _busy ? null : _inviteStaff,
                child: const Text('Assign Staff Role'),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 16),
      Text('Active Staff (${_staff.length})', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      ..._staff.map(
        (m) => Card(
          child: ListTile(
            title: Text(m['full_name']?.toString() ?? 'Staff'),
            subtitle: Text('${m['email'] ?? ''} • Role: ${m['manager_role']}'),
            trailing: m['manager_role'] == 'owner'
                ? const Chip(label: Text('Owner'))
                : TextButton(
                    onPressed: _busy ? null : () => _revokeStaff(m),
                    child: const Text('Remove'),
                  ),
          ),
        ),
      ),
      const SizedBox(height: 20),
      Text(
        'Associated Teachers (${_teacherAssociations.length})',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const SizedBox(height: 8),
      if (_teacherAssociations.isEmpty)
        const Card(
          child: ListTile(
            title: Text('No teacher association requests yet.'),
          ),
        )
      else
        ..._teacherAssociations.map((assoc) {
          final status = assoc['status']?.toString() ?? 'pending';
          final assocId = assoc['id']?.toString() ?? '';
          return Card(
            child: ListTile(
              title: Text('Teacher ${assoc['teacher_user_id'] ?? ''}'),
              subtitle: Text('Status: $status'),
              trailing: status == 'pending'
                  ? Wrap(
                      spacing: 4,
                      children: [
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () async {
                                  await _repo.reviewSchoolTeacherAssociation(
                                    assocId,
                                    approve: true,
                                  );
                                  await _loadAll();
                                },
                          child: const Text('Approve'),
                        ),
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () async {
                                  await _repo.reviewSchoolTeacherAssociation(
                                    assocId,
                                    approve: false,
                                    reason: 'Declined by school manager',
                                  );
                                  await _loadAll();
                                },
                          child: const Text('Reject'),
                        ),
                      ],
                    )
                  : status == 'active'
                      ? TextButton(
                          onPressed: _busy
                              ? null
                              : () async {
                                  await _repo.terminateSchoolTeacherAssociation(
                                    assocId,
                                    'Terminated by school manager',
                                  );
                                  await _loadAll();
                                },
                          child: const Text('Terminate'),
                        )
                      : Chip(label: Text(status)),
            ),
          );
        }),
    ],
  );

  Widget _buildAnalyticsTab() {
    final items = [
      ('Followers', _analytics['followers_count'] ?? 0, Icons.people_outline),
      ('Published Posts', _analytics['posts_count'] ?? 0, Icons.article_outlined),
      ('Total Likes', _analytics['total_likes'] ?? 0, Icons.favorite_outline),
      ('Total Comments', _analytics['total_comments'] ?? 0, Icons.comment_outlined),
      ('Photos', _analytics['photos_count'] ?? 0, Icons.photo_outlined),
      ('Videos', _analytics['videos_count'] ?? 0, Icons.videocam_outlined),
      ('Documents', _analytics['documents_count'] ?? 0, Icons.description_outlined),
      ('Active Staff', _analytics['staff_count'] ?? 0, Icons.badge_outlined),
    ];
    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 220,
        childAspectRatio: 1.5,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount: items.length,
      itemBuilder: (context, i) {
        final (label, val, icon) = items[i];
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(icon, size: 20, color: const Color(0xFF0F4C81)),
                    const SizedBox(width: 8),
                    Expanded(child: Text(label, overflow: TextOverflow.ellipsis)),
                  ],
                ),
                Text(
                  '$val',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _loadGlobalFeed() async {
    setState(() => _globalFeedLoading = true);
    try {
      final page = await _repo.getSchoolPageGlobalFeed(
        schoolPageId: widget.schoolPageId,
      );
      if (!mounted) return;
      setState(() {
        _globalFeed = page;
        _globalFeedLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _globalFeedLoading = false);
    }
  }

  Future<void> _toggleGlobalFeedReaction(SocialPost post) async {
    try {
      final res = await _repo.toggleSchoolPagePostReaction(
        schoolPageId: widget.schoolPageId,
        postId: post.id,
      );
      final reacted = res['reacted'] as bool? ?? (res['action'] == 'added');
      final likes = (res['likes_count'] as num?)?.toInt() ??
          (reacted
              ? post.likesCount + 1
              : (post.likesCount > 0 ? post.likesCount - 1 : 0));
      if (!mounted || _globalFeed == null) return;
      setState(() {
        _globalFeed = SocialFeedPage(
          posts: _globalFeed!.posts
              .map(
                (item) => item.id == post.id
                    ? item.copyWith(
                        viewerHasReacted: reacted,
                        likesCount: likes,
                      )
                    : item,
              )
              .toList(),
          hasMore: _globalFeed!.hasMore,
          nextCursor: _globalFeed!.nextCursor,
        );
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(formatUserFriendlyError(e))));
    }
  }

  Future<void> _commentAsSchoolPage(SocialPost post) async {
    final controller = TextEditingController();
    final submitted = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Comment as School Page'),
        content: TextField(
          controller: controller,
          maxLines: 3,
          decoration: const InputDecoration(
            hintText: 'Write an institutional comment...',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            child: const Text('Post Comment'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (submitted == null || submitted.isEmpty) return;
    try {
      await _repo.addSchoolPageComment(
        schoolPageId: widget.schoolPageId,
        postId: post.id,
        content: submitted,
      );
      if (!mounted || _globalFeed == null) return;
      setState(() {
        _globalFeed = SocialFeedPage(
          posts: _globalFeed!.posts
              .map(
                (item) => item.id == post.id
                    ? item.copyWith(commentsCount: item.commentsCount + 1)
                    : item,
              )
              .toList(),
          hasMore: _globalFeed!.hasMore,
          nextCursor: _globalFeed!.nextCursor,
        );
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(formatUserFriendlyError(e))));
    }
  }

  Widget _buildGlobalFeedTab() {
    if (_globalFeedLoading && _globalFeed == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final posts = _globalFeed?.posts ?? const <SocialPost>[];
    return RefreshIndicator(
      onRefresh: _loadGlobalFeed,
      child: posts.isEmpty
          ? ListView(
              padding: const EdgeInsets.all(24),
              children: const [
                Center(
                  child: Text(
                    'No public global posts yet. Pull to refresh.',
                  ),
                ),
              ],
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: posts.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final post = posts[index];
                final authorRoute = post.schoolPageId != null
                    ? '${AppRoutes.schoolPageDirectory}/${post.schoolPageId}'
                    : '${AppRoutes.parentSocialProfile}?kind=${post.authorKind}&userId=${post.authorParentUserId ?? post.authorTeacherUserId ?? post.authorLearnerId}';
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        InkWell(
                          onTap: () => context.push(authorRoute),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              SocialAuthorAvatar(
                                authorId:
                                    post.schoolPageId ??
                                    post.authorParentUserId ??
                                    post.authorTeacherUserId ??
                                    post.authorLearnerId,
                                authorKind: post.authorKind,
                                viewerKind: 'school',
                                preset: post.authorAvatarPreset,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        Flexible(
                                          child: Text(
                                            post.authorDisplayName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleSmall
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                          ),
                                        ),
                                        if (post.authorIsVerified) ...[
                                          const SizedBox(width: 3),
                                          const Icon(
                                            Icons.verified,
                                            size: 14,
                                            color: Color(0xFF0F4C81),
                                          ),
                                        ],
                                        Flexible(
                                          child: Text(
                                            ' · ${socialAccountTypeLabel(post.authorKind)}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(fontSize: 12),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    PostTimestamp(createdAt: post.createdAt),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (post.title.trim().isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            post.title,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ],
                        if (post.content.trim().isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(post.content),
                        ],
                        if (post.effectiveMedia.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          FeedVideoAutoplayGate(
                            postId: post.id,
                            hasVideo: post.hasVideoMedia,
                            builder: (autoplayAllowed) => SocialMediaGallery(
                              media: post.effectiveMedia,
                              viewerLearnerId: '',
                              isParentViewer: true,
                              autoplay: autoplayAllowed,
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            TextButton.icon(
                              onPressed: () => _toggleGlobalFeedReaction(post),
                              icon: Icon(
                                post.viewerHasReacted
                                    ? Icons.thumb_up
                                    : Icons.thumb_up_outlined,
                                size: 18,
                              ),
                              label: Text('${post.likesCount}'),
                            ),
                            TextButton.icon(
                              onPressed: () => _commentAsSchoolPage(post),
                              icon: const Icon(
                                Icons.comment_outlined,
                                size: 18,
                              ),
                              label: Text('${post.commentsCount}'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
