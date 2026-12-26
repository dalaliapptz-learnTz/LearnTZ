import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../../core/utils/user_friendly_error.dart';
import '../../social/social_providers.dart';
import '../../social/social_repository.dart';

/// Super Admin Schools & Institutions Management Centre:
/// Overview analytics, All School Pages directory (suspend/restore/revoke),
/// Institutional Verification Queue (evidence viewer, approve/reject/info),
/// and Audit History.
class SchoolVerificationAdminScreen extends ConsumerStatefulWidget {
  const SchoolVerificationAdminScreen({super.key});

  @override
  ConsumerState<SchoolVerificationAdminScreen> createState() =>
      _SchoolVerificationAdminScreenState();
}

class _SchoolVerificationAdminScreenState
    extends ConsumerState<SchoolVerificationAdminScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  // Overview state
  late Future<Map<String, dynamic>> _overview;
  String? _countryFilter;

  // Directory state
  late Future<List<Map<String, dynamic>>> _directory;
  final _dirSearch = TextEditingController();
  String? _dirPubFilter;
  String? _dirVerFilter;

  // Queue state
  late Future<List<Map<String, dynamic>>> _queue;
  final _search = TextEditingController();
  String? _status;

  // Audit logs & Reports state
  late Future<List<Map<String, dynamic>>> _auditLogs;
  late Future<List<Map<String, dynamic>>> _reports;

  SocialRepository get _repository => ref.read(socialRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _refreshAll();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _dirSearch.dispose();
    _search.dispose();
    super.dispose();
  }

  void _refreshAll() {
    setState(() {
      _overview = _repository.getAdminSchoolPagesOverview(
        countryCode: _countryFilter,
      );
      _directory = _repository.getAdminSchoolPagesDirectory(
        countryCode: _countryFilter,
        publicationStatus: _dirPubFilter,
        verificationStatus: _dirVerFilter,
        search: _dirSearch.text.trim().isEmpty ? null : _dirSearch.text.trim(),
      );
      _queue = _repository.getSchoolVerificationQueue(
        status: _status,
        search: _search.text.trim(),
      );
      _auditLogs = _repository.getAdminSchoolPageAuditLogs();
      _reports = _repository.getAdminSchoolPageReports(
        countryCode: _countryFilter,
      );
    });
  }

  Future<String?> _promptReason({
    required String title,
    required String label,
  }) async {
    final controller = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          maxLines: 3,
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    final text = controller.text.trim();
    controller.dispose();
    if (confirmed != true || text.length < 5) return null;
    return text;
  }

  Future<void> _revokeVerification(Map<String, dynamic> page) async {
    final reason = await _promptReason(
      title: 'Revoke Verification · ${page['display_name']}',
      label: 'Revocation reason (min 5 characters)',
    );
    if (reason == null) return;
    try {
      await _repository.revokeSchoolVerification(
        page['id'].toString(),
        reason,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Verification revoked. Page remains published.')),
      );
      _refreshAll();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  Future<void> _moderatePage(
    Map<String, dynamic> page,
    String targetModerationStatus,
  ) async {
    final reason = await _promptReason(
      title: '${targetModerationStatus == 'suspended' ? 'Suspend' : 'Restore'} Page · ${page['display_name']}',
      label: 'Moderation reason (min 5 characters)',
    );
    if (reason == null) return;
    try {
      await _repository.setSchoolPageModerationStatus(
        page['id'].toString(),
        targetModerationStatus,
        reason,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Page moderation updated to $targetModerationStatus.')),
      );
      _refreshAll();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  Future<void> _review(
    Map<String, dynamic> application,
    String decision,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final reason = TextEditingController();
    List<Map<String, dynamic>> systems = const [];
    String? selectedSystem;
    if (decision == 'approved' && application['school_id'] == null) {
      systems = await _repository.getSchoolEducationSystems(
        application['country_code'].toString(),
      );
      selectedSystem = systems.isEmpty ? null : systems.first['id'].toString();
    }
    if (!mounted) return;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(l10n.schoolPagesReviewApplication),
          content: SizedBox(
            width: 480,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(application['official_school_name']?.toString() ?? ''),
                if (decision == 'approved' && application['school_id'] == null)
                  DropdownButtonFormField<String>(
                    initialValue: selectedSystem,
                    decoration: InputDecoration(
                      labelText: l10n.schoolPagesEducationSystem,
                    ),
                    items: systems
                        .map(
                          (system) => DropdownMenuItem(
                            value: system['id'].toString(),
                            child: Text(system['name'].toString()),
                          ),
                        )
                        .toList(),
                    onChanged: (value) =>
                        setDialogState(() => selectedSystem = value),
                  ),
                if (decision != 'approved')
                  TextField(
                    controller: reason,
                    maxLines: 3,
                    decoration: InputDecoration(
                      labelText: l10n.schoolPagesDecisionReason,
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(l10n.cancelAction),
            ),
            FilledButton(
              onPressed:
                  decision == 'approved' &&
                      application['school_id'] == null &&
                      selectedSystem == null
                  ? null
                  : () => Navigator.pop(dialogContext, true),
              child: Text(l10n.confirmAction),
            ),
          ],
        ),
      ),
    );
    final reasonText = reason.text;
    reason.dispose();
    if (accepted != true) return;
    try {
      await _repository.reviewSchoolApplication(
        applicationId: application['id'].toString(),
        decision: decision,
        reason: reasonText,
        educationSystemId: selectedSystem,
        initialOwnerUserId: application['applicant_user_id'].toString(),
      );
      if (!mounted) return;
      _refreshAll();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> _showDetails(Map<String, dynamic> application) async {
    final l10n = AppLocalizations.of(context)!;
    final publicDetails = Map<String, dynamic>.from(
      application['public_details'] as Map? ?? const {},
    );
    final applicantDetails = Map<String, dynamic>.from(
      application['applicant_details'] as Map? ?? const {},
    );
    final documentsFuture = _repository.getSchoolApplicationDocuments(
      application['id'].toString(),
    );
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(application['official_school_name']?.toString() ?? ''),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${l10n.schoolPagesDisplayName}: ${application['display_name']}'),
                Text('${l10n.schoolPagesCountryCode}: ${application['country_code']}'),
                Text(
                  '${l10n.schoolPagesLocationDetails}: ${publicDetails['region'] ?? ''}, ${publicDetails['district'] ?? ''}, ${publicDetails['locality'] ?? ''}',
                ),
                Text(
                  '${l10n.schoolPagesApplicantDetails}: ${applicantDetails['full_name'] ?? ''} (${applicantDetails['designation'] ?? ''})',
                ),
                const SizedBox(height: 12),
                FutureBuilder<List<Map<String, dynamic>>>(
                  future: documentsFuture,
                  builder: (context, snapshot) => Column(
                    children: (snapshot.data ?? const [])
                        .map(
                          (document) => TextButton.icon(
                            onPressed: () async {
                              try {
                                final url = await _repository
                                    .createSchoolEvidenceSignedUrl(
                                      document['storage_path'].toString(),
                                    );
                                if (!context.mounted) return;
                                if (document['storage_path']
                                    .toString()
                                    .toLowerCase()
                                    .endsWith('.pdf')) {
                                  await launchUrl(Uri.parse(url));
                                  return;
                                }
                                await showDialog<void>(
                                  context: context,
                                  builder: (_) => Dialog(
                                    child: InteractiveViewer(
                                      child: Image.network(url),
                                    ),
                                  ),
                                );
                              } catch (e) {
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(formatUserFriendlyError(e)),
                                  ),
                                );
                              }
                            },
                            icon: const Icon(Icons.visibility_outlined),
                            label: Text(
                              '${l10n.schoolPagesEvidence}: ${document['document_kind']}',
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(l10n.closeAction),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.schoolPagesVerificationCentre),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabs: const [
            Tab(text: 'Overview'),
            Tab(text: 'All School Pages'),
            Tab(text: 'Verification Queue'),
            Tab(text: 'Reports & Moderation'),
            Tab(text: 'Audit History'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Manage LearnEA Official Page',
            icon: const Icon(Icons.public),
            onPressed: () async {
              try {
                final page = await _repository.getLearnEAProfile();
                if (!context.mounted) return;
                final id = page?['id']?.toString();
                if (id != null && id.isNotEmpty) {
                  context.push('/schools/$id/manage');
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('LearnEA Official Page not found.')),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(formatUserFriendlyError(e))),
                  );
                }
              }
            },
          ),
          DropdownButtonHideUnderline(
            child: DropdownButton<String?>(
              value: _countryFilter,
              hint: const Text('All Countries'),
              items: const [
                DropdownMenuItem(value: null, child: Text('All Countries')),
                DropdownMenuItem(value: 'TZ', child: Text('Tanzania (TZ)')),
                DropdownMenuItem(value: 'KE', child: Text('Kenya (KE)')),
                DropdownMenuItem(value: 'UG', child: Text('Uganda (UG)')),
                DropdownMenuItem(value: 'RW', child: Text('Rwanda (RW)')),
              ],
              onChanged: (v) {
                _countryFilter = v;
                _refreshAll();
              },
            ),
          ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: _refreshAll,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildOverviewTab(),
          _buildDirectoryTab(),
          _buildQueueTab(l10n),
          _buildReportsTab(),
          _buildAuditTab(),
        ],
      ),
    );
  }

  Widget _buildOverviewTab() => FutureBuilder<Map<String, dynamic>>(
    future: _overview,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  formatUserFriendlyError(snapshot.error!),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _refreshAll,
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ),
        );
      }
      final data = snapshot.data ?? const {};
      final metrics = [
        ('Total Schools', data['total_schools'] ?? 0, Icons.account_balance),
        ('School Pages', data['total_school_pages'] ?? 0, Icons.pages),
        ('Published Pages', data['published_pages'] ?? 0, Icons.public),
        ('Verified Schools', data['verified_schools'] ?? 0, Icons.verified),
        ('Unverified Schools', data['unverified_schools'] ?? 0, Icons.pending_outlined),
        ('Pending Apps', data['pending_applications'] ?? 0, Icons.hourglass_top),
        ('Under Review', data['under_review_applications'] ?? 0, Icons.rate_review),
        ('Rejected Apps', data['rejected_applications'] ?? 0, Icons.cancel_outlined),
        ('Revoked Badges', data['revoked_verifications'] ?? 0, Icons.gpp_bad_outlined),
        ('Suspended Pages', data['suspended_pages'] ?? 0, Icons.block),
        ('Total Followers', data['total_followers'] ?? 0, Icons.people),
        ('School Posts', data['total_posts'] ?? 0, Icons.article_outlined),
      ];
      return GridView.builder(
        padding: const EdgeInsets.all(16),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 240,
          childAspectRatio: 1.55,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
        ),
        itemCount: metrics.length,
        itemBuilder: (context, index) {
          final (label, val, icon) = metrics[index];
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
                      Expanded(
                        child: Text(
                          label,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    '$val',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );

  Widget _buildDirectoryTab() => Column(
    children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 260,
              child: TextField(
                controller: _dirSearch,
                onSubmitted: (_) => _refreshAll(),
                decoration: const InputDecoration(
                  labelText: 'Search school or reg #',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
            ),
            DropdownButton<String?>(
              value: _dirPubFilter,
              hint: const Text('Publication'),
              items: const [
                DropdownMenuItem(value: null, child: Text('All Publication')),
                DropdownMenuItem(value: 'published', child: Text('Published')),
                DropdownMenuItem(value: 'draft', child: Text('Draft')),
                DropdownMenuItem(value: 'suspended', child: Text('Suspended')),
                DropdownMenuItem(value: 'archived', child: Text('Archived')),
              ],
              onChanged: (v) {
                _dirPubFilter = v;
                _refreshAll();
              },
            ),
            DropdownButton<String?>(
              value: _dirVerFilter,
              hint: const Text('Verification'),
              items: const [
                DropdownMenuItem(value: null, child: Text('All Verification')),
                DropdownMenuItem(value: 'verified', child: Text('Verified')),
                DropdownMenuItem(value: 'unverified', child: Text('Unverified')),
                DropdownMenuItem(value: 'pending', child: Text('Pending')),
                DropdownMenuItem(value: 'rejected', child: Text('Rejected')),
                DropdownMenuItem(value: 'revoked', child: Text('Revoked')),
              ],
              onChanged: (v) {
                _dirVerFilter = v;
                _refreshAll();
              },
            ),
            FilledButton.tonal(
              onPressed: _refreshAll,
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
      Expanded(
        child: FutureBuilder<List<Map<String, dynamic>>>(
          future: _directory,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        formatUserFriendlyError(snapshot.error!),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _refreshAll,
                        icon: const Icon(Icons.refresh, size: 16),
                        label: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              );
            }
            final rows = snapshot.data ?? const [];
            if (rows.isEmpty) {
              return const Center(child: Text('No school pages found.'));
            }
            return ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: rows.length,
              itemBuilder: (context, i) {
                final page = rows[i];
                final isVerified = page['verification_status'] == 'verified';
                final isSuspended = page['moderation_status'] == 'suspended';
                return Card(
                  child: ListTile(
                    title: Row(
                      children: [
                        Expanded(
                          child: Text(page['display_name']?.toString() ?? ''),
                        ),
                        if (isVerified)
                          const Icon(Icons.verified, color: Color(0xFF0F4C81), size: 18),
                      ],
                    ),
                    subtitle: Text(
                      '${page['country_code']} • Pub: ${page['publication_status']} • '
                      'Ver: ${page['verification_status']} • Mod: ${page['moderation_status']} • '
                      'Followers: ${page['followers_count'] ?? 0}',
                    ),
                    trailing: Wrap(
                      spacing: 4,
                      children: [
                        IconButton(
                          tooltip: 'View Public Page',
                          icon: const Icon(Icons.open_in_new),
                          onPressed: () => context.push('/schools/${page['id']}'),
                        ),
                        if (isVerified)
                          TextButton(
                            onPressed: () => _revokeVerification(page),
                            child: const Text('Revoke'),
                          ),
                        if (!isSuspended)
                          TextButton(
                            onPressed: () => _moderatePage(page, 'suspended'),
                            child: const Text('Suspend'),
                          )
                        else
                          TextButton(
                            onPressed: () => _moderatePage(page, 'normal'),
                            child: const Text('Restore'),
                          ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    ],
  );

  Widget _buildQueueTab(AppLocalizations l10n) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _search,
                onSubmitted: (_) => _refreshAll(),
                decoration: InputDecoration(
                  labelText: l10n.schoolPagesSearchName,
                  prefixIcon: const Icon(Icons.search),
                ),
              ),
            ),
            const SizedBox(width: 8),
            DropdownButton<String?>(
              value: _status,
              hint: Text(l10n.schoolPagesAllStatuses),
              items: [
                DropdownMenuItem<String?>(
                  value: null,
                  child: Text(l10n.schoolPagesAllStatuses),
                ),
                for (final status in [
                  'submitted',
                  'under_review',
                  'information_requested',
                ])
                  DropdownMenuItem<String?>(
                    value: status,
                    child: Text(status.replaceAll('_', ' ')),
                  ),
              ],
              onChanged: (value) {
                _status = value;
                _refreshAll();
              },
            ),
          ],
        ),
      ),
      Expanded(
        child: FutureBuilder<List<Map<String, dynamic>>>(
          future: _queue,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(child: Text(l10n.schoolPagesApplicationLoadError));
            }
            final rows = snapshot.data ?? const [];
            if (rows.isEmpty) {
              return Center(child: Text(l10n.schoolPagesNoApplications));
            }
            return ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: rows.length,
              itemBuilder: (context, index) {
                final application = rows[index];
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            application['official_school_name']?.toString() ?? '',
                          ),
                          subtitle: Text(
                            '${application['country_code']} · ${application['status']}',
                          ),
                          trailing: TextButton(
                            onPressed: () => _showDetails(application),
                            child: const Text('View details'),
                          ),
                        ),
                        Wrap(
                          spacing: 8,
                          children: [
                            OutlinedButton(
                              onPressed: () =>
                                  _review(application, 'under_review'),
                              child: Text(l10n.schoolPagesMarkUnderReview),
                            ),
                            OutlinedButton(
                              onPressed: () =>
                                  _review(application, 'information_requested'),
                              child: Text(l10n.schoolPagesRequestInformation),
                            ),
                            FilledButton(
                              onPressed: () => _review(application, 'approved'),
                              child: Text(l10n.schoolPagesApprove),
                            ),
                            TextButton(
                              onPressed: () => _review(application, 'rejected'),
                              child: Text(l10n.schoolPagesReject),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    ],
  );

  Widget _buildReportsTab() => FutureBuilder<List<Map<String, dynamic>>>(
    future: _reports,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  formatUserFriendlyError(snapshot.error!),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _refreshAll,
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ),
        );
      }
      final rows = snapshot.data ?? const [];
      if (rows.isEmpty) {
        return const Center(child: Text('No reported school pages or posts.'));
      }
      return ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: rows.length,
        itemBuilder: (context, i) {
          final report = rows[i];
          final isPost = report['target_type'] == 'post';
          return Card(
            child: ListTile(
              title: Text(
                '${report['school_page_name'] ?? 'School Page'} · ${report['reason'] ?? ''}',
              ),
              subtitle: Text(
                '${report['country_code'] ?? ''} • Status: ${report['status']}'
                '${isPost ? '\nPost: ${report['post_title'] ?? ''}' : ''}',
              ),
              isThreeLine: isPost,
              trailing: isPost
                  ? TextButton(
                      onPressed: () async {
                        final reason = await _promptReason(
                          title: 'Hide Reported Post',
                          label: 'Moderation reason (min 5 chars)',
                        );
                        if (reason == null) return;
                        try {
                          await _repository.moderateSchoolPagePostAdmin(
                            postId: report['target_id'].toString(),
                            status: 'hidden',
                            reason: reason,
                          );
                          _refreshAll();
                        } catch (e) {
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(formatUserFriendlyError(e)),
                            ),
                          );
                        }
                      },
                      child: const Text('Hide Post'),
                    )
                  : IconButton(
                      icon: const Icon(Icons.open_in_new),
                      onPressed: () =>
                          context.push('/schools/${report['school_page_id']}'),
                    ),
            ),
          );
        },
      );
    },
  );

  Widget _buildAuditTab() => FutureBuilder<List<Map<String, dynamic>>>(
    future: _auditLogs,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  formatUserFriendlyError(snapshot.error!),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _refreshAll,
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ),
        );
      }
      final logs = snapshot.data ?? const [];
      if (logs.isEmpty) {
        return const Center(child: Text('No audit entries yet.'));
      }
      return ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: logs.length,
        itemBuilder: (context, i) {
          final log = logs[i];
          return Card(
            child: ListTile(
              title: Text(
                '${log['action']} · ${log['school_page_name'] ?? 'Application'}',
              ),
              subtitle: Text(
                'By: ${log['actor_name']} • ${log['previous_status'] ?? '-'} → ${log['new_status'] ?? '-'}\n'
                '${log['reason'] ?? ''}',
              ),
              isThreeLine: true,
            ),
          );
        },
      );
    },
  );
}
