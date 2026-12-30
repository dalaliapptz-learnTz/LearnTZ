import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/geography/models/geography_selection.dart';
import '../../core/geography/providers/geography_providers.dart';
import '../../core/geography/widgets/geography_selector.dart';
import '../../core/utils/user_friendly_error.dart';
import '../../l10n/generated/app_localizations.dart';
import '../social/social_providers.dart';
import '../social/social_repository.dart';

class SchoolApplicationsScreen extends ConsumerStatefulWidget {
  const SchoolApplicationsScreen({super.key});

  @override
  ConsumerState<SchoolApplicationsScreen> createState() =>
      _SchoolApplicationsScreenState();
}

class _SchoolApplicationsScreenState
    extends ConsumerState<SchoolApplicationsScreen> {
  late Future<List<Map<String, dynamic>>> _applicationsFuture;
  late Future<List<Map<String, dynamic>>> _managedPagesFuture;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    final repo = ref.read(socialRepositoryProvider);
    _applicationsFuture = repo.getMySchoolVerificationApplications();
    _managedPagesFuture = repo.getMyManagedSchoolPages().catchError(
      (_) => <Map<String, dynamic>>[],
    );
  }

  Future<void> _openRoute(String route) async {
    await context.push(route);
    if (mounted) {
      setState(_reload);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.schoolPagesApplications)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openRoute('/schools/apply'),
        icon: const Icon(Icons.add_business),
        label: Text(l10n.schoolPagesApply),
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _managedPagesFuture,
            builder: (context, managedSnap) {
              final pages = managedSnap.data ?? const [];
              if (pages.isEmpty) return const SizedBox.shrink();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'My School Pages',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  ...pages.map((page) {
                    final pageId = page['id']?.toString() ?? '';
                    return Card(
                      child: ListTile(
                        leading: const Icon(Icons.school, color: Color(0xFF0F4C81)),
                        title: Text(page['display_name']?.toString() ?? ''),
                        subtitle: Text(
                          '${page['country_code']} · Role: ${page['manager_role']} · '
                          '${page['publication_status']} · ${page['verification_status']}',
                        ),
                        trailing: Wrap(
                          spacing: 6,
                          children: [
                            OutlinedButton(
                              onPressed: () => _openRoute('/schools/$pageId'),
                              child: const Text('View'),
                            ),
                            FilledButton(
                              onPressed: () => _openRoute('/schools/$pageId/manage'),
                              child: const Text('Manage'),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 16),
                  Text(
                    l10n.schoolPagesApplications,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                ],
              );
            },
          ),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _applicationsFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: CircularProgressIndicator(),
                  ),
                );
              }
              if (snapshot.hasError) {
                return Center(child: Text(l10n.schoolPagesApplicationLoadError));
              }
              final applications = snapshot.data ?? const [];
              if (applications.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(l10n.schoolPagesNoApplications),
                  ),
                );
              }
              return Column(
                children: applications.map((application) {
                  final id = application['id']?.toString();
                  final reason = application['decision_reason']?.toString().trim();
                  final statusLine =
                      '${application['country_code']} · ${application['status']}';
                  return Card(
                    child: ListTile(
                      leading: const Icon(Icons.account_balance_outlined),
                      title: Text(
                        application['display_name']?.toString() ??
                            application['official_school_name']?.toString() ??
                            '',
                      ),
                      subtitle: Text(
                        reason != null && reason.isNotEmpty
                            ? '$statusLine\n$reason'
                            : statusLine,
                      ),
                      isThreeLine: reason != null && reason.isNotEmpty,
                      trailing: const Icon(Icons.chevron_right),
                      onTap: id == null
                          ? null
                          : () => _openRoute(
                              Uri(
                                path: '/schools/apply',
                                queryParameters: {'edit': id},
                              ).toString(),
                            ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}

class SchoolApplicationFormScreen extends ConsumerStatefulWidget {
  const SchoolApplicationFormScreen({
    super.key,
    this.initialApplicationId,
    this.initialPublicDetails,
    this.initialApplicantDetails,
  });

  final String? initialApplicationId;
  final Map<String, dynamic>? initialPublicDetails;
  final Map<String, dynamic>? initialApplicantDetails;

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
    'languages',
    'applicantName',
    'designation',
    'contactEmail',
    'contactPhone',
  ];
  Uint8List? _evidence;
  String? _evidenceFileName;
  bool _isImageEvidence = false;
  bool _hasExistingEvidence = false;
  String? _applicationId;
  String _status = 'draft';
  String? _decisionReason;
  String? _schoolCategory;
  String? _ownershipCategory;
  late Future<List<Map<String, dynamic>>> _categories;
  late Future<List<Map<String, dynamic>>> _ownershipOptions;
  bool _authorityConfirmed = false;
  bool _loadingApplication = false;
  bool _applicationMissing = false;
  bool _busy = false;
  GeographySelection _geoSelection = const GeographySelection(
    countryCode: 'TZ',
  );
  bool _geoTouched = false;

  SocialRepository get _repository => ref.read(socialRepositoryProvider);

  bool get _isEditable =>
      _status == 'draft' || _status == 'information_requested';

  @override
  void initState() {
    super.initState();
    _fields['countryCode']!.text = 'TZ';
    _categories = _repository.getSchoolCategoryOptions();
    _ownershipOptions = _repository.getSchoolOwnershipOptions();
    _applicationId = widget.initialApplicationId;

    if (widget.initialPublicDetails != null ||
        widget.initialApplicantDetails != null) {
      _prefillDetails(
        publicDetails: widget.initialPublicDetails ?? const {},
        applicantDetails: widget.initialApplicantDetails ?? const {},
      );
    }

    final editId = widget.initialApplicationId?.trim();
    if (editId != null && editId.isNotEmpty) {
      _loadingApplication = true;
      _loadExistingApplication(editId);
    }
  }

  Future<void> _loadExistingApplication(String applicationId) async {
    try {
      final app = await _repository.getSchoolVerificationApplication(
        applicationId,
      );
      if (!mounted) return;
      if (app == null) {
        setState(() {
          _applicationMissing = true;
          _loadingApplication = false;
        });
        return;
      }

      List<Map<String, dynamic>> existingDocs = const [];
      try {
        existingDocs = await _repository.getSchoolApplicationDocuments(
          applicationId,
        );
      } catch (_) {
        existingDocs = const [];
      }
      if (!mounted) return;

      final publicDetails = app['public_details'] is Map
          ? Map<String, dynamic>.from(app['public_details'] as Map)
          : const <String, dynamic>{};
      final applicantDetails = app['applicant_details'] is Map
          ? Map<String, dynamic>.from(app['applicant_details'] as Map)
          : const <String, dynamic>{};

      final countryCode =
          (app['country_code']?.toString() ??
                  publicDetails['country_code']?.toString() ??
                  'TZ')
              .toUpperCase();
      final effectiveCountry = countryCode.isEmpty ? 'TZ' : countryCode;
      final savedAreaId = app['administrative_area_id']?.toString();

      setState(() {
        _applicationId = app['id']?.toString() ?? applicationId;
        _status = app['status']?.toString() ?? 'draft';
        _decisionReason = app['decision_reason']?.toString().trim();
        _hasExistingEvidence = existingDocs.isNotEmpty;
        _geoSelection = GeographySelection(countryCode: effectiveCountry);

        final officialName =
            app['official_school_name']?.toString() ??
            publicDetails['official_school_name']?.toString() ??
            '';
        final displayName =
            app['display_name']?.toString() ??
            publicDetails['display_name']?.toString() ??
            officialName;

        _fields['officialName']!.text = officialName;
        _fields['displayName']!.text = displayName;
        _fields['countryCode']!.text = effectiveCountry;

        _prefillDetails(
          publicDetails: publicDetails,
          applicantDetails: applicantDetails,
        );
        _loadingApplication = false;
      });

      if (savedAreaId != null && savedAreaId.isNotEmpty) {
        final geoService = ref.read(geographyServiceProvider);
        if (geoService != null) {
          final hydrated = await geoService.hydrateFromAreaId(
            countryCode: effectiveCountry,
            areaId: savedAreaId,
          );
          if (mounted && !_geoTouched) {
            setState(() => _geoSelection = hydrated);
          }
        }
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _loadingApplication = false);
      _showError(error);
    }
  }

  void _prefillDetails({
    required Map<String, dynamic> publicDetails,
    required Map<String, dynamic> applicantDetails,
  }) {
    String stringVal(Map<String, dynamic> map, String key) =>
        map[key]?.toString() ?? '';

    String listVal(Map<String, dynamic> map, String key) {
      final raw = map[key];
      if (raw is Iterable) {
        return raw
            .map((item) => item?.toString().trim() ?? '')
            .where((item) => item.isNotEmpty)
            .join(', ');
      }
      return raw?.toString() ?? '';
    }

    if (publicDetails.isNotEmpty) {
      if (publicDetails['official_school_name'] != null &&
          _fields['officialName']!.text.isEmpty) {
        _fields['officialName']!.text = stringVal(
          publicDetails,
          'official_school_name',
        );
      }
      if (publicDetails['display_name'] != null &&
          _fields['displayName']!.text.isEmpty) {
        _fields['displayName']!.text = stringVal(publicDetails, 'display_name');
      }
      if (publicDetails['country_code'] != null) {
        final cc = stringVal(publicDetails, 'country_code').toUpperCase();
        if (cc.isNotEmpty) _fields['countryCode']!.text = cc;
      }
      _fields['description']!.text = stringVal(publicDetails, 'description');
      _fields['motto']!.text = stringVal(publicDetails, 'motto');
      _fields['establishedYear']!.text = stringVal(
        publicDetails,
        'established_year',
      );
      _fields['region']!.text = stringVal(publicDetails, 'region');
      _fields['district']!.text = stringVal(publicDetails, 'district');
      _fields['locality']!.text = stringVal(publicDetails, 'locality');
      _fields['address']!.text = stringVal(publicDetails, 'physical_address');
      _fields['officialEmail']!.text = stringVal(
        publicDetails,
        'official_email',
      );
      _fields['officialPhone']!.text = stringVal(
        publicDetails,
        'official_phone',
      );
      _fields['website']!.text = stringVal(publicDetails, 'website');
      _fields['educationLevels']!.text = listVal(
        publicDetails,
        'education_levels',
      );
      _fields['languages']!.text = listVal(
        publicDetails,
        'instruction_languages',
      );
      final category = publicDetails['school_category']?.toString();
      if (category != null && category.isNotEmpty) {
        _schoolCategory = category;
      }
      final ownership = publicDetails['ownership_category']?.toString();
      if (ownership != null && ownership.isNotEmpty) {
        _ownershipCategory = ownership;
      }
    }

    if (applicantDetails.isNotEmpty) {
      _fields['applicantName']!.text = stringVal(applicantDetails, 'full_name');
      _fields['designation']!.text = stringVal(applicantDetails, 'designation');
      _fields['contactEmail']!.text = stringVal(
        applicantDetails,
        'contact_email',
      );
      _fields['contactPhone']!.text = stringVal(
        applicantDetails,
        'contact_phone',
      );
      final confirmed = applicantDetails['authority_confirmed'];
      _authorityConfirmed =
          confirmed == true || confirmed?.toString() == 'true';
    }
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
    'instruction_languages': _list('languages'),
  };

  Map<String, dynamic> get _applicantDetails => {
    'full_name': _text('applicantName'),
    'designation': _text('designation'),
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
    if (_geoTouched) {
      final geoRepo = ref.read(geographyRepositoryProvider);
      final geoService = ref.read(geographyServiceProvider);
      if (geoRepo != null && geoService != null) {
        final levels = await geoService.resolveLevelsForCountry(
          _geoSelection.countryCode,
        );
        await geoRepo.setSchoolApplicationAdministrativeArea(
          applicationId: _applicationId!,
          administrativeAreaId: _geoSelection.leafAreaId(levels),
        );
      }
    }
    return _applicationId!;
  }

  Future<void> _pickEvidence() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final file = result.files.first;
    final bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) return;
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
    final detectedMime = SocialRepository.detectEvidenceMime(bytes);
    if (detectedMime.isEmpty) {
      if (mounted) {
        _showError(
          const FormatException('Evidence must be a PDF, JPEG, or PNG file'),
        );
      }
      return;
    }
    final isImage =
        detectedMime == 'image/jpeg' || detectedMime == 'image/png';
    setState(() {
      _evidence = bytes;
      _evidenceFileName = file.name;
      _isImageEvidence = isImage;
    });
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
    if (_evidence == null && !_hasExistingEvidence) {
      _showError(
        StateError(AppLocalizations.of(context)!.schoolPagesEvidenceRequired),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      final id = await _save();
      if (_evidence != null) {
        await _repository.uploadSchoolVerificationEvidence(
          applicationId: id,
          bytes: _evidence!,
          documentKind: 'registration',
        );
        _hasExistingEvidence = true;
      }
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
    ).showSnackBar(SnackBar(content: Text(formatUserFriendlyError(error))));
  }

  Widget _sectionHeader(String title) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      title,
      style: Theme.of(context).textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
      ),
    ),
  );

  Widget _field(
    String key,
    String label, {
    bool required = false,
    bool readOnly = false,
    int lines = 1,
    ValueChanged<String>? onChanged,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: _fields[key],
      maxLines: lines,
      readOnly: readOnly || !_isEditable,
      onChanged: onChanged,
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
      if (snapshot.hasError) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            'Could not load $label options.',
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        );
      }
      if (!snapshot.hasData) {
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: LinearProgressIndicator(),
        );
      }
      final language = Localizations.localeOf(context).languageCode;
      final items = snapshot.data!
          .map(
            (row) => DropdownMenuItem<String>(
              value: row['code'].toString(),
              child: Text(
                (language == 'sw' ? row['label_sw'] : row['label_en'])
                        ?.toString() ??
                    row['code'].toString(),
              ),
            ),
          )
          .toList();
      final effectiveValue = items.any((item) => item.value == value)
          ? value
          : null;
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: DropdownButtonFormField<String>(
          key: ValueKey<String?>('$label:$effectiveValue'),
          initialValue: effectiveValue,
          validator: (selected) => selected == null
              ? AppLocalizations.of(context)!.schoolPagesCompleteRequired
              : null,
          decoration: InputDecoration(labelText: label),
          items: items,
          onChanged: _isEditable ? onChanged : null,
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (_loadingApplication) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.schoolPagesApply)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (_applicationMissing) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.schoolPagesApply)),
        body: Center(child: Text(l10n.schoolPagesApplicationLoadError)),
      );
    }

    final identityLocked = _applicationId != null;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.schoolPagesApply)),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          children: [
            if (_applicationId != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Card(
                  child: ListTile(
                    leading: const Icon(Icons.info_outline),
                    title: Text(_status),
                    subtitle:
                        _decisionReason != null && _decisionReason!.isNotEmpty
                        ? Text(_decisionReason!)
                        : null,
                  ),
                ),
              ),
            _sectionHeader(l10n.schoolPagesInstitutionalDetails),
            _field(
              'officialName',
              l10n.schoolPagesOfficialName,
              required: true,
              readOnly: identityLocked,
            ),
            _field(
              'displayName',
              l10n.schoolPagesDisplayName,
              required: true,
              readOnly: identityLocked,
            ),
            _field(
              'countryCode',
              l10n.schoolPagesCountryCode,
              required: true,
              readOnly: identityLocked,
              onChanged: (value) {
                final cc = value.trim().toUpperCase();
                if (cc.length == 2 && cc != _geoSelection.countryCode) {
                  setState(() {
                    _geoSelection = _geoSelection.withCountryChanged(cc);
                  });
                }
              },
            ),
            _field('description', l10n.schoolPagesDescription, lines: 3),
            _field('motto', l10n.schoolPagesMotto),
            _field('establishedYear', l10n.schoolPagesEstablishedYear),
            const Divider(height: 32),
            _sectionHeader(l10n.schoolPagesLocationDetails),
            if (_isEditable) ...[
              const SizedBox(height: 8),
              GeographySelector(
                initialSelection: _geoSelection.countryCode ==
                        (_fields['countryCode']!.text.trim().isEmpty
                            ? 'TZ'
                            : _fields['countryCode']!.text.trim().toUpperCase())
                    ? _geoSelection
                    : GeographySelection(
                        countryCode: _fields['countryCode']!.text.trim().isEmpty
                            ? 'TZ'
                            : _fields['countryCode']!.text.trim().toUpperCase(),
                      ),
                onChanged: (selection) {
                  _geoTouched = true;
                  _geoSelection = selection;
                  final lang = Localizations.localeOf(context).languageCode;
                  if (selection.region != null) {
                    _fields['region']!.text = selection.region!.localizedName(
                      lang,
                    );
                  }
                  if (selection.district != null) {
                    _fields['district']!.text =
                        selection.district!.localizedName(lang);
                  }
                  if (selection.ward != null || selection.localityName != null) {
                    _fields['locality']!.text = [
                      if (selection.ward != null)
                        selection.ward!.localizedName(lang),
                      if (selection.localityName != null)
                        selection.localityName!,
                    ].join(', ');
                  }
                },
              ),
              const SizedBox(height: 10),
            ] else ...[
              _field('region', l10n.schoolPagesRegion),
              _field('district', l10n.schoolPagesDistrict),
              _field('locality', l10n.schoolPagesLocality),
            ],
            _field('address', l10n.schoolPagesAddress),
            const Divider(height: 32),
            _sectionHeader(l10n.schoolPagesAcademicDetails),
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
            _field('languages', l10n.schoolPagesLanguages),
            const Divider(height: 32),
            _sectionHeader(l10n.schoolPagesContactDetails),
            _field('officialEmail', l10n.schoolPagesOfficialEmail),
            _field('officialPhone', l10n.schoolPagesOfficialPhone),
            _field('website', l10n.schoolPagesWebsite),
            const Divider(height: 32),
            _sectionHeader(l10n.schoolPagesApplicantDetails),
            _field(
              'applicantName',
              l10n.schoolPagesApplicantName,
              required: true,
            ),
            _field('designation', l10n.schoolPagesDesignation, required: true),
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
            const SizedBox(height: 4),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _authorityConfirmed,
              onChanged: _isEditable
                  ? (value) =>
                        setState(() => _authorityConfirmed = value ?? false)
                  : null,
              title: Text(l10n.schoolPagesAuthorityConfirmation),
            ),
            const SizedBox(height: 8),
            if (_isEditable)
              OutlinedButton.icon(
                onPressed: _busy ? null : _pickEvidence,
                icon: const Icon(Icons.upload_file),
                label: Text(
                  _evidence == null && !_hasExistingEvidence
                      ? l10n.schoolPagesUploadEvidence
                      : l10n.schoolPagesEvidenceSelected,
                ),
              ),
            if (_evidence != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: _isImageEvidence
                    ? Image.memory(
                        _evidence!,
                        height: 180,
                        fit: BoxFit.contain,
                      )
                    : Row(
                        children: [
                          const Icon(
                            Icons.picture_as_pdf_outlined,
                            size: 36,
                            color: Colors.redAccent,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _evidenceFileName ?? l10n.schoolPagesEvidence,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
              ),
            if (_busy) const LinearProgressIndicator(),
            if (_isEditable) ...[
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: _busy ? null : _saveDraft,
                child: Text(l10n.schoolPagesSaveDraft),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: Text(l10n.schoolPagesSubmitApplication),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
