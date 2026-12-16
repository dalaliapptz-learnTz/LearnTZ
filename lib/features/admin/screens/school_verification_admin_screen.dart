import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../social/social_providers.dart';
import '../../social/social_repository.dart';

class SchoolVerificationAdminScreen extends ConsumerStatefulWidget {
  const SchoolVerificationAdminScreen({super.key});

  @override
  ConsumerState<SchoolVerificationAdminScreen> createState() =>
      _SchoolVerificationAdminScreenState();
}

class _SchoolVerificationAdminScreenState
    extends ConsumerState<SchoolVerificationAdminScreen> {
  late Future<List<Map<String, dynamic>>> _queue;
  final _search = TextEditingController();
  String? _status;

  SocialRepository get _repository => ref.read(socialRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _refresh() {
    setState(() {
      _queue = _repository.getSchoolVerificationQueue(
        status: _status,
        search: _search.text.trim(),
      );
    });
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
      if (mounted) _refresh();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }

  Future<void> _showDetails(Map<String, dynamic> application) async {
    final l10n = AppLocalizations.of(context)!;
    final publicDetails =
        application['public_details'] as Map<String, dynamic>? ?? const {};
    final applicantDetails =
        application['applicant_details'] as Map<String, dynamic>? ?? const {};
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(application['official_school_name']?.toString() ?? ''),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${application['country_code']} · ${application['status']}',
                ),
                const SizedBox(height: 8),
                Text(publicDetails['description']?.toString() ?? ''),
                const Divider(),
                Text(l10n.schoolPagesApplicantDetails),
                Text(applicantDetails['full_name']?.toString() ?? ''),
                Text(applicantDetails['designation']?.toString() ?? ''),
                Text(applicantDetails['relationship']?.toString() ?? ''),
                Text(applicantDetails['contact_email']?.toString() ?? ''),
                Text(applicantDetails['contact_phone']?.toString() ?? ''),
                const Divider(),
                FutureBuilder<List<Map<String, dynamic>>>(
                  future: _repository.getSchoolApplicationDocuments(
                    application['id'].toString(),
                  ),
                  builder: (context, snapshot) => Column(
                    children: (snapshot.data ?? const [])
                        .map(
                          (document) => TextButton.icon(
                            onPressed: () async {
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
      appBar: AppBar(title: Text(l10n.schoolPagesVerificationCentre)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _search,
                    onSubmitted: (_) => _refresh(),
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
                    _refresh();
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
                  return Center(child: Text(l10n.schoolPagesAdminLoadError));
                }
                final applications = snapshot.data ?? const [];
                if (applications.isEmpty) {
                  return Center(
                    child: Text(l10n.schoolPagesNoPendingApplications),
                  );
                }
                return ListView.builder(
                  itemCount: applications.length,
                  itemBuilder: (context, index) {
                    final application = applications[index];
                    return Card(
                      margin: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      child: ListTile(
                        onTap: () => _showDetails(application),
                        leading: const Icon(Icons.account_balance_outlined),
                        title: Text(
                          application['official_school_name'].toString(),
                        ),
                        subtitle: Text(
                          '${application['country_code']} · ${application['status']}',
                        ),
                        trailing: Wrap(
                          spacing: 4,
                          children: [
                            IconButton(
                              tooltip: l10n.schoolPagesApprove,
                              onPressed: () => _review(application, 'approved'),
                              icon: const Icon(Icons.verified_outlined),
                            ),
                            PopupMenuButton<String>(
                              onSelected: (value) =>
                                  _review(application, value),
                              itemBuilder: (_) => [
                                PopupMenuItem(
                                  value: 'under_review',
                                  child: Text(l10n.schoolPagesMarkUnderReview),
                                ),
                                PopupMenuItem(
                                  value: 'information_requested',
                                  child: Text(
                                    l10n.schoolPagesRequestInformation,
                                  ),
                                ),
                                PopupMenuItem(
                                  value: 'rejected',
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
      ),
    );
  }
}
