import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/app_localizations.dart';
import '../social/social_providers.dart';
import '../social/social_repository.dart';

class SchoolApplicationsScreen extends ConsumerWidget {
  const SchoolApplicationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.schoolPagesApplications)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/schools/apply'),
        icon: const Icon(Icons.add_business),
        label: Text(l10n.schoolPagesApply),
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: ref
            .read(socialRepositoryProvider)
            .getMySchoolVerificationApplications(),
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text(l10n.schoolPagesApplicationLoadError));
          }
          final applications = snapshot.data ?? const [];
          if (applications.isEmpty) {
            return Center(child: Text(l10n.schoolPagesNoApplications));
          }
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: applications.length,
            itemBuilder: (context, index) {
              final application = applications[index];
              return Card(
                child: ListTile(
                  leading: const Icon(Icons.account_balance_outlined),
                  title: Text(application['display_name']?.toString() ?? ''),
                  subtitle: Text(
                    '${application['country_code']} · ${application['status']}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class SchoolApplicationFormScreen extends ConsumerStatefulWidget {
  const SchoolApplicationFormScreen({super.key});

  @override
  ConsumerState<SchoolApplicationFormScreen> createState() =>
      _SchoolApplicationFormScreenState();
}

class _SchoolApplicationFormScreenState
    extends ConsumerState<SchoolApplicationFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final Map<String, TextEditingController> _fields = {
    for (final key in _fieldKeys) key: TextEditingController(),
  };
  static const _fieldKeys = [
    'officialName',
    'displayName',
    'countryCode',
    'description',
    'motto',
    'establishedYear',
    'region',
    'district',
    'locality',
    'address',
    'officialEmail',
    'officialPhone',
    'website',
    'educationLevels',
    'grades',
    'languages',
    'applicantName',
    'designation',
    'relationship',
    'contactEmail',
    'contactPhone',
  ];
  Uint8List? _evidence;
  String? _applicationId;
  String? _schoolCategory;
  String? _ownershipCategory;
  late Future<List<Map<String, dynamic>>> _categories;
  late Future<List<Map<String, dynamic>>> _ownershipOptions;
  bool _authorityConfirmed = false;
  bool _busy = false;

  SocialRepository get _repository => ref.read(socialRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _categories = _repository.getSchoolCategoryOptions();
    _ownershipOptions = _repository.getSchoolOwnershipOptions();
  }

  @override
  void dispose() {
    for (final field in _fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  String _text(String key) => _fields[key]!.text.trim();
  List<String> _list(String key) => _text(key)
      .split(',')
      .map((value) => value.trim())
      .where((value) => value.isNotEmpty)
      .toList();

  Map<String, dynamic> get _publicDetails => {
    'description': _text('description'),
    'motto': _text('motto'),
    'established_year': _text('establishedYear'),
    'region': _text('region'),
    'district': _text('district'),
    'locality': _text('locality'),
    'physical_address': _text('address'),
    'official_email': _text('officialEmail'),
    'official_phone': _text('officialPhone'),
    'website': _text('website'),
    'school_category': _schoolCategory ?? 'other',
    'ownership_category': _ownershipCategory ?? 'other',
    'education_levels': _list('educationLevels'),
    'grades': _list('grades'),
    'instruction_languages': _list('languages'),
  };

  Map<String, dynamic> get _applicantDetails => {
    'full_name': _text('applicantName'),
    'designation': _text('designation'),
    'relationship': _text('relationship'),
    'contact_email': _text('contactEmail'),
    'contact_phone': _text('contactPhone'),
    'authority_confirmed': _authorityConfirmed,
  };

  Future<String> _save({bool validateAll = true}) async {
    if (validateAll && !_formKey.currentState!.validate()) {
      throw StateError(
        AppLocalizations.of(context)!.schoolPagesCompleteRequired,
      );
    }
    if (!validateAll &&
        (_text('officialName').length < 2 ||
            _text('countryCode').length != 2)) {
      throw StateError(
        AppLocalizations.of(context)!.schoolPagesCompleteRequired,
      );
    }
    final payload = {
      'country_code': _text('countryCode').toUpperCase(),
      'official_school_name': _text('officialName'),
      'display_name': _text('displayName'),
      'public_details': _publicDetails,
      'applicant_details': _applicantDetails,
    };
    final existing = _applicationId;
    if (existing == null) {
      _applicationId = await _repository.createSchoolVerificationDraft(
        application: payload,
      );
    } else {
      await _repository.saveSchoolVerificationDraft(
        applicationId: existing,
        publicDetails: _publicDetails,
        applicantDetails: _applicantDetails,
      );
    }
    return _applicationId!;
  }

  Future<void> _pickEvidence() async {
    final image = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (image == null) return;
    final bytes = await image.readAsBytes();
    if (bytes.lengthInBytes > 15 * 1024 * 1024) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context)!.schoolPagesEvidenceTooLarge,
            ),
          ),
        );
      }
      return;
    }
    setState(() => _evidence = bytes);
  }

  Future<void> _saveDraft() async {
    setState(() => _busy = true);
    try {
      final id = await _save(validateAll: false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${AppLocalizations.of(context)!.schoolPagesDraftSaved} · $id',
          ),
        ),
      );
    } catch (error) {
      if (mounted) _showError(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    if (!_authorityConfirmed) {
      _showError(
        StateError(
          AppLocalizations.of(context)!.schoolPagesAuthorityConfirmation,
        ),
      );
      return;
    }
    if (_evidence == null) {
      _showError(
        StateError(AppLocalizations.of(context)!.schoolPagesEvidenceRequired),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      final id = await _save();
      await _repository.uploadSchoolVerificationEvidence(
        applicationId: id,
        bytes: _evidence!,
        documentKind: 'registration',
      );
      await _repository.submitSchoolVerificationApplication(id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.schoolPagesSubmitted),
        ),
      );
      context.go('/schools/applications');
    } catch (error) {
      if (mounted) _showError(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showError(Object error) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(error.toString())));
  }

  Widget _field(
    String key,
    String label, {
    bool required = false,
    int lines = 1,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextFormField(
      controller: _fields[key],
      maxLines: lines,
      textCapitalization: TextCapitalization.sentences,
      validator: required
          ? (value) => (value ?? '').trim().length < 2
                ? AppLocalizations.of(context)!.schoolPagesCompleteRequired
                : null
          : null,
      decoration: InputDecoration(labelText: label),
    ),
  );

  Widget _classificationDropdown({
    required Future<List<Map<String, dynamic>>> options,
    required String label,
    required String? value,
    required ValueChanged<String?> onChanged,
  }) => FutureBuilder<List<Map<String, dynamic>>>(
    future: options,
    builder: (context, snapshot) {
      if (!snapshot.hasData) {
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: LinearProgressIndicator(),
        );
      }
      final language = Localizations.localeOf(context).languageCode;
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: DropdownButtonFormField<String>(
          initialValue: value,
          validator: (selected) => selected == null
              ? AppLocalizations.of(context)!.schoolPagesCompleteRequired
              : null,
          decoration: InputDecoration(labelText: label),
          items: snapshot.data!
              .map(
                (row) => DropdownMenuItem(
                  value: row['code'].toString(),
                  child: Text(
                    (language == 'sw' ? row['label_sw'] : row['label_en'])
                            ?.toString() ??
                        row['code'].toString(),
                  ),
                ),
              )
              .toList(),
          onChanged: onChanged,
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    _fields['countryCode']!.text = _fields['countryCode']!.text.isEmpty
        ? 'TZ'
        : _fields['countryCode']!.text;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.schoolPagesApply)),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              l10n.schoolPagesInstitutionalDetails,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            _field(
              'officialName',
              l10n.schoolPagesOfficialName,
              required: true,
            ),
            _field('displayName', l10n.schoolPagesDisplayName, required: true),
            _field('countryCode', l10n.schoolPagesCountryCode, required: true),
            _field('description', l10n.schoolPagesDescription, lines: 3),
            _field('motto', l10n.schoolPagesMotto),
            _field('establishedYear', l10n.schoolPagesEstablishedYear),
            Text(
              l10n.schoolPagesLocationDetails,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            _field('region', l10n.schoolPagesRegion),
            _field('district', l10n.schoolPagesDistrict),
            _field('locality', l10n.schoolPagesLocality),
            _field('address', l10n.schoolPagesAddress),
            Text(
              l10n.schoolPagesAcademicDetails,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            _classificationDropdown(
              options: _categories,
              label: l10n.schoolPagesCategory,
              value: _schoolCategory,
              onChanged: (value) => setState(() => _schoolCategory = value),
            ),
            _classificationDropdown(
              options: _ownershipOptions,
              label: l10n.schoolPagesOwnership,
              value: _ownershipCategory,
              onChanged: (value) => setState(() => _ownershipCategory = value),
            ),
            _field('educationLevels', l10n.schoolPagesEducationLevels),
            _field('grades', l10n.schoolPagesGrades),
            _field('languages', l10n.schoolPagesLanguages),
            Text(
              l10n.schoolPagesContactDetails,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            _field('officialEmail', l10n.schoolPagesOfficialEmail),
            _field('officialPhone', l10n.schoolPagesOfficialPhone),
            _field('website', l10n.schoolPagesWebsite),
            Text(
              l10n.schoolPagesApplicantDetails,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            _field(
              'applicantName',
              l10n.schoolPagesApplicantName,
              required: true,
            ),
            _field('designation', l10n.schoolPagesDesignation, required: true),
            _field(
              'relationship',
              l10n.schoolPagesRelationship,
              required: true,
            ),
            _field(
              'contactEmail',
              l10n.schoolPagesApplicantEmail,
              required: true,
            ),
            _field(
              'contactPhone',
              l10n.schoolPagesApplicantPhone,
              required: true,
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _authorityConfirmed,
              onChanged: (value) =>
                  setState(() => _authorityConfirmed = value ?? false),
              title: Text(l10n.schoolPagesAuthorityConfirmation),
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : _pickEvidence,
              icon: const Icon(Icons.upload_file),
              label: Text(
                _evidence == null
                    ? l10n.schoolPagesUploadEvidence
                    : l10n.schoolPagesEvidenceSelected,
              ),
            ),
            if (_evidence != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Image.memory(
                  _evidence!,
                  height: 180,
                  fit: BoxFit.contain,
                ),
              ),
            if (_busy) const LinearProgressIndicator(),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: _busy ? null : _saveDraft,
              child: Text(l10n.schoolPagesSaveDraft),
            ),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: Text(l10n.schoolPagesSubmitApplication),
            ),
          ],
        ),
      ),
    );
  }
}
