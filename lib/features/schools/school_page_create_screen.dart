import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/geography/models/geography_selection.dart';
import '../../core/geography/widgets/geography_selector.dart';
import '../social/social_providers.dart';
import '../social/social_repository.dart';

/// Multi-step wizard allowing an eligible Teacher to create and immediately
/// publish an official School Page without waiting for Super Admin approval.
class SchoolPageCreateWizardScreen extends ConsumerStatefulWidget {
  const SchoolPageCreateWizardScreen({super.key});

  @override
  ConsumerState<SchoolPageCreateWizardScreen> createState() =>
      _SchoolPageCreateWizardScreenState();
}

class _SchoolPageCreateWizardScreenState
    extends ConsumerState<SchoolPageCreateWizardScreen> {
  static const _brandBlue = Color(0xFF0F4C81);

  int _step = 0;
  bool _loading = true;
  bool _submitting = false;
  String? _error;
  Map<String, dynamic>? _contextData;
  Map<String, dynamic>? _createdPage;

  final _displayName = TextEditingController();
  final _regNumber = TextEditingController();
  final _description = TextEditingController();
  final _motto = TextEditingController();
  final _address = TextEditingController();
  final _officialEmail = TextEditingController();
  final _officialPhone = TextEditingController();
  final _website = TextEditingController();
  final _educationLevels = TextEditingController(text: 'Primary, Secondary');
  final _languages = TextEditingController(text: 'English, Kiswahili');

  String _category = 'secondary';
  String _ownership = 'government';
  GeographySelection _geography = const GeographySelection(countryCode: 'TZ');

  SocialRepository get _repo => ref.read(socialRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _loadContext();
  }

  @override
  void dispose() {
    _displayName.dispose();
    _regNumber.dispose();
    _description.dispose();
    _motto.dispose();
    _address.dispose();
    _officialEmail.dispose();
    _officialPhone.dispose();
    _website.dispose();
    _educationLevels.dispose();
    _languages.dispose();
    super.dispose();
  }

  Future<void> _loadContext() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final ctx = await _repo.getTeacherSchoolPageContext();
      if (!mounted) return;
      final school = ctx['school'] as Map<String, dynamic>?;
      if (school != null) {
        _displayName.text = school['name']?.toString() ?? '';
        _regNumber.text = school['registration_number']?.toString() ?? '';
        _geography = GeographySelection(
          countryCode: school['country_code']?.toString() ?? 'TZ',
        );
      }
      setState(() {
        _contextData = ctx;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  List<String> _splitCsv(String raw) => raw
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();

  Future<void> _publishNow() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final result = await _repo.createAndPublishSchoolPage({
        'display_name': _displayName.text.trim(),
        'registration_number': _regNumber.text.trim(),
        'description': _description.text.trim(),
        'motto': _motto.text.trim(),
        'region': _geography.region?.name ?? '',
        'district': _geography.district?.name ?? '',
        'locality': _geography.ward?.name ?? _geography.localityName ?? '',
        'administrative_area_id': (_geography.ward ?? _geography.district ?? _geography.region)?.id,
        'physical_address': _address.text.trim(),
        'official_email': _officialEmail.text.trim(),
        'official_phone': _officialPhone.text.trim(),
        'website': _website.text.trim(),
        'school_category': _category,
        'ownership_category': _ownership,
        'education_levels': _splitCsv(_educationLevels.text),
        'instruction_languages': _splitCsv(_languages.text),
        'publication_status': 'published',
      });
      if (!mounted) return;
      setState(() {
        _createdPage = result;
        _step = 5;
        _submitting = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _submitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Create School Page')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    final ctx = _contextData ?? const {};
    final eligible = ctx['eligible'] == true;
    final existingPage = ctx['existing_page'] as Map<String, dynamic>?;

    if (!eligible) {
      final reason = ctx['reason']?.toString() ?? 'ineligible';
      return Scaffold(
        appBar: AppBar(title: const Text('Create School Page')),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Card(
              margin: const EdgeInsets.all(24),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.school_outlined, size: 48, color: _brandBlue),
                    const SizedBox(height: 12),
                    Text(
                      reason == 'no_associated_school'
                          ? 'Associate with a school first'
                          : 'Teacher account required',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _error ??
                          (reason == 'no_associated_school'
                              ? 'Your teacher profile must be linked to an enabled school before creating its official School Page.'
                              : 'Only authenticated Teacher accounts can initiate official School Page creation.'),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton(
                      onPressed: () => context.pop(),
                      child: const Text('Go Back'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    if (existingPage != null && _createdPage == null) {
      final pageId = existingPage['id']?.toString() ?? '';
      return Scaffold(
        appBar: AppBar(title: const Text('Official School Page Exists')),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
            child: Card(
              margin: const EdgeInsets.all(24),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.verified_user_outlined, size: 48, color: _brandBlue),
                    const SizedBox(height: 12),
                    Text(
                      existingPage['display_name']?.toString() ?? 'School Page',
                      style: Theme.of(context).textTheme.titleLarge,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Each institution has exactly one official School Page. '
                      'Status: ${existingPage['publication_status']} • '
                      'Verification: ${existingPage['verification_status']}.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 20),
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        FilledButton(
                          onPressed: () => context.push('/schools/$pageId'),
                          child: const Text('View Public Page'),
                        ),
                        if (existingPage['is_manager'] == true)
                          OutlinedButton(
                            onPressed: () => context.push('/schools/$pageId/manage'),
                            child: const Text('Manage School Page'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    final school = ctx['school'] as Map<String, dynamic>;

    return Scaffold(
      appBar: AppBar(title: const Text('Create Official School Page')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Stepper(
            currentStep: _step,
            onStepTapped: (i) {
              if (_createdPage == null && i <= 4) {
                setState(() => _step = i);
              }
            },
            controlsBuilder: (context, details) {
              if (_step == 5) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Row(
                  children: [
                    if (_step < 4)
                      FilledButton(
                        onPressed: () => setState(() => _step += 1),
                        child: const Text('Continue'),
                      )
                    else
                      FilledButton.icon(
                        onPressed: _submitting ? null : _publishNow,
                        icon: _submitting
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.publish),
                        label: const Text('Publish School Page Now'),
                      ),
                    const SizedBox(width: 12),
                    if (_step > 0)
                      TextButton(
                        onPressed: _submitting
                            ? null
                            : () => setState(() => _step -= 1),
                        child: const Text('Back'),
                      ),
                  ],
                ),
              );
            },
            steps: [
              Step(
                title: const Text('1. Institution Identification'),
                isActive: _step >= 0,
                content: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Official School: ${school['name']}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Country: ${school['country_code']} • Verified Teacher Eligibility Confirmed',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _displayName,
                      decoration: const InputDecoration(
                        labelText: 'Public School Page Name *',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _regNumber,
                      decoration: const InputDecoration(
                        labelText: 'Official School Registration Number',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),
              ),
              Step(
                title: const Text('2. Profile & Location'),
                isActive: _step >= 1,
                content: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    GeographySelector(
                      initialSelection: _geography,
                      onChanged: (sel) => setState(() => _geography = sel),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _address,
                      decoration: const InputDecoration(
                        labelText: 'Physical Address',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _category,
                            decoration: const InputDecoration(
                              labelText: 'School Category',
                              border: OutlineInputBorder(),
                            ),
                            items: const [
                              DropdownMenuItem(value: 'pre_primary', child: Text('Pre-Primary')),
                              DropdownMenuItem(value: 'primary', child: Text('Primary')),
                              DropdownMenuItem(value: 'secondary', child: Text('Secondary')),
                              DropdownMenuItem(value: 'high_school', child: Text('High School')),
                              DropdownMenuItem(value: 'college', child: Text('College')),
                              DropdownMenuItem(value: 'other', child: Text('Other')),
                            ],
                            onChanged: (v) {
                              if (v != null) setState(() => _category = v);
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _ownership,
                            decoration: const InputDecoration(
                              labelText: 'Ownership',
                              border: OutlineInputBorder(),
                            ),
                            items: const [
                              DropdownMenuItem(value: 'government', child: Text('Government')),
                              DropdownMenuItem(value: 'private', child: Text('Private')),
                              DropdownMenuItem(value: 'faith_based', child: Text('Faith-based')),
                              DropdownMenuItem(value: 'community', child: Text('Community')),
                              DropdownMenuItem(value: 'other', child: Text('Other')),
                            ],
                            onChanged: (v) {
                              if (v != null) setState(() => _ownership = v);
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _educationLevels,
                      decoration: const InputDecoration(
                        labelText: 'Education Levels (comma separated)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _languages,
                      decoration: const InputDecoration(
                        labelText: 'Instruction Languages (comma separated)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),
              ),
              Step(
                title: const Text('3. Page Appearance & Contact'),
                isActive: _step >= 2,
                content: Column(
                  children: [
                    TextField(
                      controller: _description,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'School Description',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _motto,
                      decoration: const InputDecoration(
                        labelText: 'School Motto',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _officialEmail,
                      decoration: const InputDecoration(
                        labelText: 'Official Email (optional)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _officialPhone,
                      decoration: const InputDecoration(
                        labelText: 'Official Phone (optional)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _website,
                      decoration: const InputDecoration(
                        labelText: 'Official Website (optional)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),
              ),
              Step(
                title: const Text('4. Preview'),
                isActive: _step >= 3,
                content: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const CircleAvatar(
                              backgroundColor: _brandBlue,
                              child: Icon(Icons.school, color: Colors.white),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _displayName.text.trim().isEmpty
                                        ? school['name'].toString()
                                        : _displayName.text.trim(),
                                    style: Theme.of(context).textTheme.titleMedium,
                                  ),
                                  Text(
                                    '${_geography.countryCode} • ${_geography.region?.name ?? ''} ${_geography.district?.name ?? ''}',
                                  ),
                                ],
                              ),
                            ),
                            const Chip(label: Text('Unverified School Page')),
                          ],
                        ),
                        if (_description.text.trim().isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Text(_description.text.trim()),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              Step(
                title: const Text('5. Publish'),
                isActive: _step >= 4,
                content: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0F6FC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: _brandBlue.withValues(alpha: 0.3)),
                      ),
                      child: const Text(
                        'Your School Page can be published immediately. Institutional '
                        'verification is optional and can be requested separately. '
                        'Your page will display an Unverified label until LearnTZ '
                        'approves its institutional verification.',
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        style: TextStyle(color: Theme.of(context).colorScheme.error),
                      ),
                    ],
                  ],
                ),
              ),
              Step(
                title: const Text('6. Confirmation'),
                isActive: _step >= 5,
                content: _createdPage == null
                    ? const SizedBox.shrink()
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.check_circle, color: Color(0xFF15803D)),
                              SizedBox(width: 8),
                              Text(
                                'School Page Published!',
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text('Share link: /schools/${_createdPage!['id']}'),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            children: [
                              FilledButton(
                                onPressed: () => context.push('/schools/${_createdPage!['id']}'),
                                child: const Text('View Public Page'),
                              ),
                              OutlinedButton(
                                onPressed: () => context.push('/schools/${_createdPage!['id']}/manage'),
                                child: const Text('Manage & Apply for Verification'),
                              ),
                              TextButton.icon(
                                onPressed: () {
                                  Clipboard.setData(
                                    ClipboardData(text: '/schools/${_createdPage!['id']}'),
                                  );
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('Share link copied')),
                                  );
                                },
                                icon: const Icon(Icons.copy),
                                label: const Text('Copy Link'),
                              ),
                            ],
                          ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// School Page Management Dashboard for authorized owners, administrators, and editors.
class SchoolPageManageScreen extends ConsumerStatefulWidget {
  const SchoolPageManageScreen({super.key, required this.schoolPageId});

  final String schoolPageId;

  @override
  ConsumerState<SchoolPageManageScreen> createState() =>
      _SchoolPageManageScreenState();
}

class _SchoolPageManageScreenState extends ConsumerState<SchoolPageManageScreen> {
  final _postTitle = TextEditingController();
  final _postContent = TextEditingController();
  final _verExplanation = TextEditingController();
  final _regNumber = TextEditingController();

  Map<String, dynamic>? _profile;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  SocialRepository get _repo => ref.read(socialRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _postTitle.dispose();
    _postContent.dispose();
    _verExplanation.dispose();
    _regNumber.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final profile = await _repo.getSchoolPagePublicProfile(widget.schoolPageId);
      if (!mounted) return;
      _regNumber.text = profile?['registration_number']?.toString() ?? '';
      setState(() {
        _profile = profile;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _publishPost() async {
    if (_postTitle.text.trim().length < 4 || _postContent.text.trim().length < 10) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a title (4+ chars) and content (10+ chars).')),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      await _repo.createSchoolPagePost(
        schoolPageId: widget.schoolPageId,
        title: _postTitle.text.trim(),
        content: _postContent.text.trim(),
      );
      if (!mounted) return;
      _postTitle.clear();
      _postContent.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Post published to School Page.')),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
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
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Verification application submitted (${res['application_reference']}).',
          ),
        ),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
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
    if (_error != null || _profile == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Manage School Page')),
        body: Center(child: Text(_error ?? 'School page not found')),
      );
    }

    final p = _profile!;
    final verStatus = p['verification_status']?.toString() ?? 'unverified';
    final pubStatus = p['publication_status']?.toString() ?? 'published';

    return Scaffold(
      appBar: AppBar(
        title: Text('Manage · ${p['display_name']}'),
        actions: [
          TextButton(
            onPressed: () => context.push('/schools/${widget.schoolPageId}'),
            child: const Text('Public View'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              title: Text(p['display_name']?.toString() ?? ''),
              subtitle: Text('Publication: $pubStatus • Verification: $verStatus'),
              trailing: Chip(
                label: Text(p['is_verified'] == true ? 'Verified' : verStatus),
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
                  Text('Publish School Update', style: Theme.of(context).textTheme.titleMedium),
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
                      labelText: 'Announcement or educational update',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _busy ? null : _publishPost,
                    child: const Text('Publish Post'),
                  ),
                ],
              ),
            ),
          ),
          if (verStatus != 'verified') ...[
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Institutional Verification (Optional)',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Your School Page is already live. Apply for official LearnTZ '
                      'verification to receive the verified badge.',
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _regNumber,
                      decoration: const InputDecoration(
                        labelText: 'Official Registration Number',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _verExplanation,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Institutional identity notes',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.tonal(
                      onPressed: _busy || verStatus == 'pending' ? null : _submitVerification,
                      child: Text(
                        verStatus == 'pending'
                            ? 'Verification Pending Review'
                            : 'Submit Institutional Verification',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
