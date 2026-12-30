import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/country_configuration.dart';
import '../../../core/design_system/components/components.dart';
import '../../../core/design_system/layouts/admin_portal_shell.dart';
import '../../../core/design_system/tokens/design_tokens.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/state/app_providers.dart';
import '../../../core/utils/user_friendly_error.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../calendar_import_parser.dart';
import '../calendar_models.dart';
import '../calendar_providers.dart';
import '../calendar_repository.dart';
import 'applicable_calendar_screen.dart';

const List<String> kCalendarSourceTypes = [
  'government_gazette',
  'ministry_circular',
  'government_calendar',
  'exam_or_school_authority',
  'religious_authority',
  'secondary_discovery',
];

const List<String> kCalendarEvidenceRoles = [
  'corroborating',
  'lunar_confirmation',
  'school_closure_authority',
  'amendment',
];

abstract class AdminCalendarGateway {
  Future<CalendarCoverageReport> getCoverageReport({required int academicYear});

  Future<AdminCalendarWorkspace> getWorkspace({
    required String countryCode,
    required int academicYear,
  });

  Future<String> registerSource({
    required String countryCode,
    required int sourceTier,
    required String issuingAuthority,
    required String documentTitle,
    String sourceType = 'government_gazette',
    String? referenceNumber,
    String? sourceUrl,
    String? documentExtension,
    Uint8List? documentBytes,
  });

  Future<void> verifySource({required String sourceId, required bool approved});

  Future<void> attachEventSource({
    required String eventId,
    required String sourceId,
    required String evidenceRole,
  });

  Future<CalendarImportBatchResult> importBatch({
    required String countryCode,
    required String idempotencyKey,
    required String format,
    required List<Map<String, dynamic>> records,
    String? sourceId,
    String? fileName,
    int? fileSizeBytes,
  });

  Future<void> cancelImportBatch({required String batchId, String? reason});

  Future<void> resolveConflict({
    required String conflictId,
    required String resolution,
    String? newCanonicalCode,
  });

  Future<void> transitionEvent({
    required String eventId,
    required String action,
  });
}

class RepositoryAdminCalendarGateway implements AdminCalendarGateway {
  const RepositoryAdminCalendarGateway(this._repository);

  final CalendarRepository _repository;

  @override
  Future<CalendarCoverageReport> getCoverageReport({
    required int academicYear,
  }) => _repository.getCoverageReport(academicYear: academicYear);

  @override
  Future<AdminCalendarWorkspace> getWorkspace({
    required String countryCode,
    required int academicYear,
  }) => _repository.getAdminWorkspace(
    countryCode: countryCode,
    academicYear: academicYear,
  );

  @override
  Future<String> registerSource({
    required String countryCode,
    required int sourceTier,
    required String issuingAuthority,
    required String documentTitle,
    String sourceType = 'government_gazette',
    String? referenceNumber,
    String? sourceUrl,
    String? documentExtension,
    Uint8List? documentBytes,
  }) async {
    String? storagePath;
    String? checksum;
    if (documentBytes != null &&
        documentBytes.isNotEmpty &&
        documentExtension != null &&
        documentExtension.isNotEmpty) {
      final uploaded = await _repository.uploadCalendarSourceDocument(
        countryCode: countryCode,
        extension: documentExtension,
        bytes: documentBytes,
      );
      storagePath = uploaded.storageObjectPath;
      checksum = uploaded.sha256Checksum;
    }

    return _repository.registerCalendarSource(
      countryCode: countryCode,
      sourceTier: sourceTier,
      sourceType: sourceType,
      issuingAuthority: issuingAuthority,
      documentTitle: documentTitle,
      referenceNumber: referenceNumber,
      sourceUrl: sourceUrl,
      storageObjectPath: storagePath,
      sha256Checksum: checksum,
    );
  }

  @override
  Future<void> verifySource({
    required String sourceId,
    required bool approved,
  }) async {
    await _repository.verifyCalendarSource(
      sourceId: sourceId,
      approved: approved,
    );
  }

  @override
  Future<void> attachEventSource({
    required String eventId,
    required String sourceId,
    required String evidenceRole,
  }) async {
    await _repository.attachEventSource(
      eventId: eventId,
      sourceId: sourceId,
      evidenceRole: evidenceRole,
    );
  }

  @override
  Future<CalendarImportBatchResult> importBatch({
    required String countryCode,
    required String idempotencyKey,
    required String format,
    required List<Map<String, dynamic>> records,
    String? sourceId,
    String? fileName,
    int? fileSizeBytes,
  }) => _repository.importCalendarBatch(
    countryCode: countryCode,
    idempotencyKey: idempotencyKey,
    format: format,
    records: records,
    sourceId: sourceId,
    fileName: fileName,
    fileSizeBytes: fileSizeBytes,
  );

  @override
  Future<void> cancelImportBatch({
    required String batchId,
    String? reason,
  }) async {
    await _repository.cancelImportBatch(batchId: batchId, reason: reason);
  }

  @override
  Future<void> resolveConflict({
    required String conflictId,
    required String resolution,
    String? newCanonicalCode,
  }) async {
    await _repository.resolveImportConflict(
      conflictId: conflictId,
      resolution: resolution,
      newCanonicalCode: newCanonicalCode,
    );
  }

  @override
  Future<void> transitionEvent({
    required String eventId,
    required String action,
  }) async {
    await _repository.transitionCalendarEvent(eventId: eventId, action: action);
  }
}

/// Phase 2 Admin Global Calendar & Six-Country Coverage Studio (DS 3.0).
///
/// Protected behind `/admin/calendar` (AAL2 MFA + country-scoped RBAC).
class GlobalCalendarAdminScreen extends ConsumerStatefulWidget {
  const GlobalCalendarAdminScreen({
    super.key,
    this.initialCountryCode,
    this.initialAcademicYear,
    this.gateway,
    this.embedInPortalShell = true,
  });

  final String? initialCountryCode;
  final int? initialAcademicYear;
  final AdminCalendarGateway? gateway;
  final bool embedInPortalShell;

  @override
  ConsumerState<GlobalCalendarAdminScreen> createState() =>
      _GlobalCalendarAdminScreenState();
}

class _GlobalCalendarAdminScreenState
    extends ConsumerState<GlobalCalendarAdminScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  late String _countryCode;
  late int _academicYear;
  bool _countryInitialized = false;

  CalendarCoverageReport? _coverage;
  AdminCalendarWorkspace? _workspace;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  // CSV / JSON Import state
  String _importFormat = 'json';
  String? _selectedSourceId;
  String? _pickedFileName;
  final _importController = TextEditingController();
  CalendarImportParsePreview? _preview;
  String? _lastBatchMessage;

  AdminCalendarGateway? _resolveGateway() {
    if (widget.gateway != null) return widget.gateway;
    final repo = ref.read(calendarRepositoryProvider);
    if (repo == null) return null;
    return RepositoryAdminCalendarGateway(repo);
  }

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 5, vsync: this);
    _academicYear = widget.initialAcademicYear ?? DateTime.now().year;
    _countryCode = (widget.initialCountryCode ?? 'TZ').trim().toUpperCase();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_countryInitialized) {
      if (widget.initialCountryCode == null) {
        final selected = ref.read(selectedCountryProvider).countryCode;
        if (selected.trim().isNotEmpty) {
          _countryCode = selected.trim().toUpperCase();
        }
      }
      _countryInitialized = true;
      _reloadAll();
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    _importController.dispose();
    super.dispose();
  }

  Future<void> _reloadAll() async {
    final gateway = _resolveGateway();
    if (gateway == null) {
      setState(() {
        _loading = false;
        _coverage = CalendarCoverageReport(
          academicYear: _academicYear,
          countries: const [],
        );
        _workspace = AdminCalendarWorkspace(
          countryCode: _countryCode,
          academicYear: _academicYear,
          sources: const [],
          events: const [],
          pendingConflicts: const [],
        );
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        gateway.getCoverageReport(academicYear: _academicYear),
        gateway.getWorkspace(
          countryCode: _countryCode,
          academicYear: _academicYear,
        ),
      ]);
      if (!mounted) return;
      final ws = results[1] as AdminCalendarWorkspace;
      setState(() {
        _coverage = results[0] as CalendarCoverageReport;
        _workspace = ws;
        if (_selectedSourceId != null &&
            !ws.sources.any((s) => s.id == _selectedSourceId)) {
          _selectedSourceId = null;
        }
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

  Future<void> _pickImportFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['json', 'csv'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final file = result.files.first;
    final bytes = file.bytes;
    if (bytes == null) return;
    final content = utf8.decode(bytes, allowMalformed: true);
    final ext = (file.extension ?? '').toLowerCase();
    setState(() {
      _pickedFileName = file.name;
      if (ext == 'csv' || ext == 'json') {
        _importFormat = ext;
      }
      _importController.text = content;
      _preview = parseCalendarImportContent(
        rawContent: content,
        format: _importFormat,
        expectedCountryCode: _countryCode,
      );
    });
  }

  void _runPreview() {
    setState(() {
      _lastBatchMessage = null;
      _preview = parseCalendarImportContent(
        rawContent: _importController.text,
        format: _importFormat,
        expectedCountryCode: _countryCode,
      );
    });
  }

  Future<void> _stageImportBatch() async {
    final gateway = _resolveGateway();
    final preview = _preview;
    if (gateway == null ||
        preview == null ||
        preview.fatalError != null ||
        preview.validCount == 0) {
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    final rawText = _importController.text;
    final idempotencyKey =
        'ui-${_countryCode.toLowerCase()}-$_academicYear-${rawText.hashCode.abs()}-${preview.totalCount}';

    setState(() => _busy = true);
    try {
      final res = await gateway.importBatch(
        countryCode: _countryCode,
        idempotencyKey: idempotencyKey,
        format: _importFormat,
        records: preview.allNormalizedRecords,
        sourceId: _selectedSourceId,
        fileName: _pickedFileName,
        fileSizeBytes: utf8.encode(rawText).length,
      );
      if (!mounted) return;
      final msg = l10n.calendarImportBatchComplete(
        res.stagedCount,
        res.conflictCount,
        res.invalidCount,
      );
      setState(() => _lastBatchMessage = msg);
      await _reloadAll();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatUserFriendlyError(e))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancelImportBatch(String batchId) async {
    final gateway = _resolveGateway();
    if (gateway == null) return;
    setState(() => _busy = true);
    try {
      await gateway.cancelImportBatch(
        batchId: batchId,
        reason: 'Cancelled from Calendar Admin Studio',
      );
      await _reloadAll();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatUserFriendlyError(e))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _localizeSourceType(AppLocalizations l10n, String sourceType) {
    return switch (sourceType) {
      'government_gazette' => l10n.calendarSourceTypeGazette,
      'ministry_circular' => l10n.calendarSourceTypeCircular,
      'government_calendar' => l10n.calendarSourceTypeGovCalendar,
      'exam_or_school_authority' => l10n.calendarSourceTypeExamAuthority,
      'religious_authority' => l10n.calendarSourceTypeReligious,
      _ => l10n.calendarSourceTypeSecondary,
    };
  }

  Future<void> _openRegisterSourceDialog() async {
    final l10n = AppLocalizations.of(context)!;
    final gateway = _resolveGateway();
    if (gateway == null) return;

    final authorityCtrl = TextEditingController();
    final titleCtrl = TextEditingController();
    final refCtrl = TextEditingController();
    final urlCtrl = TextEditingController();
    var tier = 1;
    var sourceType = 'government_gazette';
    String? docName;
    String? docExt;
    Uint8List? docBytes;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(l10n.calendarSourcesAddAction),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<int>(
                    isExpanded: true,
                    initialValue: tier,
                    decoration: InputDecoration(
                      labelText: l10n.calendarSourceTierLabel,
                      border: const OutlineInputBorder(),
                    ),
                    items: List.generate(
                      6,
                      (idx) => DropdownMenuItem<int>(
                        value: idx + 1,
                        child: Text(l10n.calendarSourceTierItem(idx + 1)),
                      ),
                    ),
                    onChanged: (v) {
                      if (v != null) setDialogState(() => tier = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    key: const Key('calendar_source_type_dropdown'),
                    isExpanded: true,
                    initialValue: sourceType,
                    decoration: InputDecoration(
                      labelText: l10n.calendarSourceTypeLabel,
                      border: const OutlineInputBorder(),
                    ),
                    items: kCalendarSourceTypes
                        .map(
                          (st) => DropdownMenuItem<String>(
                            value: st,
                            child: Text(_localizeSourceType(l10n, st)),
                          ),
                        )
                        .toList(growable: false),
                    onChanged: (v) {
                      if (v != null) setDialogState(() => sourceType = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('calendar_source_authority_input'),
                    controller: authorityCtrl,
                    decoration: InputDecoration(
                      labelText: l10n.calendarSourceAuthorityLabel,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('calendar_source_title_input'),
                    controller: titleCtrl,
                    decoration: InputDecoration(
                      labelText: l10n.calendarSourceTitleLabel,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: refCtrl,
                    decoration: InputDecoration(
                      labelText: l10n.calendarSourceRefLabel,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('calendar_source_url_input'),
                    controller: urlCtrl,
                    decoration: InputDecoration(
                      labelText: l10n.calendarSourceUrlLabel,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    key: const Key('calendar_source_pick_doc_button'),
                    onPressed: () async {
                      final res = await FilePicker.platform.pickFiles(
                        type: FileType.custom,
                        allowedExtensions: const ['pdf', 'csv', 'json'],
                        withData: true,
                      );
                      if (res == null || res.files.isEmpty) return;
                      final f = res.files.first;
                      if (f.bytes == null) return;
                      setDialogState(() {
                        docName = f.name;
                        docExt = (f.extension ?? 'pdf').toLowerCase();
                        docBytes = f.bytes;
                      });
                    },
                    icon: const Icon(Icons.attach_file_rounded),
                    label: Text(
                      docName != null
                          ? l10n.calendarSourceDocumentSelected(docName!)
                          : l10n.calendarSourcePickDocument,
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(false),
              child: Text(l10n.closeAction),
            ),
            FilledButton(
              key: const Key('calendar_source_submit_button'),
              style: FilledButton.styleFrom(
                backgroundColor: LearnTzColors.primary,
              ),
              onPressed: () {
                final hasHttps = urlCtrl.text.trim().startsWith('https://');
                final hasDoc = docBytes != null && docBytes!.isNotEmpty;
                if (authorityCtrl.text.trim().length < 3 ||
                    titleCtrl.text.trim().length < 3 ||
                    (!hasHttps && !hasDoc)) {
                  return;
                }
                Navigator.of(dialogCtx).pop(true);
              },
              child: Text(l10n.calendarSourcesAddAction),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await gateway.registerSource(
        countryCode: _countryCode,
        sourceTier: tier,
        sourceType: sourceType,
        issuingAuthority: authorityCtrl.text.trim(),
        documentTitle: titleCtrl.text.trim(),
        referenceNumber: refCtrl.text.trim().isEmpty
            ? null
            : refCtrl.text.trim(),
        sourceUrl: urlCtrl.text.trim().isEmpty ? null : urlCtrl.text.trim(),
        documentExtension: docExt,
        documentBytes: docBytes,
      );
      await _reloadAll();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatUserFriendlyError(e))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openAttachSourceDialog(CalendarEvent event) async {
    final l10n = AppLocalizations.of(context)!;
    final gateway = _resolveGateway();
    final sources = _workspace?.sources ?? const [];
    if (gateway == null || sources.isEmpty) return;

    var selectedSourceId = sources.first.id;
    var selectedRole = kCalendarEvidenceRoles.first;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(l10n.calendarEventAttachSourceAction),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  key: const Key('attach_source_selector'),
                  isExpanded: true,
                  initialValue: selectedSourceId,
                  decoration: InputDecoration(
                    labelText: l10n.calendarImportSourceOptional,
                    border: const OutlineInputBorder(),
                  ),
                  items: sources
                      .map(
                        (s) => DropdownMenuItem<String>(
                          value: s.id,
                          child: Text(
                            s.documentTitle,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => selectedSourceId = v);
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: const Key('attach_source_role_selector'),
                  isExpanded: true,
                  initialValue: selectedRole,
                  decoration: InputDecoration(
                    labelText: l10n.calendarEventEvidenceRoleLabel,
                    border: const OutlineInputBorder(),
                  ),
                  items: kCalendarEvidenceRoles
                      .map(
                        (role) => DropdownMenuItem<String>(
                          value: role,
                          child: Text(role),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => selectedRole = v);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(false),
              child: Text(l10n.closeAction),
            ),
            FilledButton(
              key: const Key('attach_source_confirm_button'),
              style: FilledButton.styleFrom(
                backgroundColor: LearnTzColors.primary,
              ),
              onPressed: () => Navigator.of(dialogCtx).pop(true),
              child: Text(l10n.calendarEventAttachSourceAction),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await gateway.attachEventSource(
        eventId: event.id,
        sourceId: selectedSourceId,
        evidenceRole: selectedRole,
      );
      await _reloadAll();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatUserFriendlyError(e))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resolveConflict(
    CalendarImportConflictItem conflict,
    String resolution,
  ) async {
    final gateway = _resolveGateway();
    if (gateway == null) return;
    final newCode = resolution == 'stage_as_new'
        ? '${conflict.canonicalCode}_R${conflict.rowNumber}'
        : null;
    setState(() => _busy = true);
    try {
      await gateway.resolveConflict(
        conflictId: conflict.id,
        resolution: resolution,
        newCanonicalCode: newCode,
      );
      await _reloadAll();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatUserFriendlyError(e))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifySource(String sourceId, bool approved) async {
    final gateway = _resolveGateway();
    if (gateway == null) return;
    setState(() => _busy = true);
    try {
      await gateway.verifySource(sourceId: sourceId, approved: approved);
      await _reloadAll();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatUserFriendlyError(e))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _transitionEvent(String eventId, String action) async {
    final gateway = _resolveGateway();
    if (gateway == null) return;
    setState(() => _busy = true);
    try {
      await gateway.transitionEvent(eventId: eventId, action: action);
      await _reloadAll();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(formatUserFriendlyError(e))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final selectedBrandCountry = ref.watch(selectedCountryProvider).countryCode;

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildTopControls(context, l10n),
        Container(
          color: Colors.white,
          child: TabBar(
            controller: _tabs,
            isScrollable: true,
            labelColor: LearnTzColors.primary,
            indicatorColor: LearnTzColors.primary,
            tabs: [
              Tab(text: l10n.calendarTabCoverage),
              Tab(text: l10n.calendarTabImport),
              Tab(text: l10n.calendarTabConflicts),
              Tab(text: l10n.calendarTabSources),
              Tab(text: l10n.calendarTabEvents),
            ],
          ),
        ),
        const Divider(height: 1, color: LearnTzColors.border),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: AppCard(
                      backgroundColor: LearnTzColors.errorBg,
                      borderColor: LearnTzColors.errorBorder,
                      child: Text(
                        _error!,
                        style: const TextStyle(color: LearnTzColors.errorText),
                      ),
                    ),
                  ),
                )
              : TabBarView(
                  controller: _tabs,
                  children: [
                    _buildCoverageTab(l10n),
                    _buildImportTab(l10n),
                    _buildConflictsTab(l10n),
                    _buildSourcesTab(l10n),
                    _buildEventsTab(l10n),
                  ],
                ),
        ),
      ],
    );

    if (!widget.embedInPortalShell) {
      return Scaffold(backgroundColor: LearnTzColors.background, body: content);
    }

    return AdminPortalShell(
      currentPath: AppRoutes.adminCalendar,
      countryCode: selectedBrandCountry,
      breadcrumbs: [l10n.calendarAdminTitle],
      groups: [
        AdminNavGroup(
          title: l10n.calendarAdminNavGroup,
          items: [
            AdminNavItem(
              route: AppRoutes.adminDashboard,
              label: l10n.calendarAdminNavControlCentre,
              icon: Icons.dashboard_outlined,
            ),
            AdminNavItem(
              route: AppRoutes.adminCalendar,
              label: l10n.calendarAdminTitle,
              icon: Icons.calendar_month_outlined,
            ),
            AdminNavItem(
              route: AppRoutes.adminSchoolVerification,
              label: l10n.calendarAdminNavSchoolVerification,
              icon: Icons.account_balance_outlined,
            ),
          ],
        ),
      ],
      onNavigate: (route) {
        if (route != AppRoutes.adminCalendar) {
          context.go(route);
        }
      },
      child: content,
    );
  }

  Widget _buildTopControls(BuildContext context, AppLocalizations l10n) {
    final nowYear = DateTime.now().year;
    final years = <int>{
      nowYear - 1,
      nowYear,
      nowYear + 1,
      _academicYear,
    }.toList()..sort();

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.calendarAdminTitle, style: LearnTzTypography.h3),
          const SizedBox(height: 4),
          Text(
            l10n.calendarAdminSubtitle,
            style: LearnTzTypography.bodySmall.copyWith(
              color: LearnTzColors.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 210,
                child: DropdownButtonFormField<String>(
                  key: const Key('admin_calendar_country_filter'),
                  isExpanded: true,
                  initialValue: kSupportedCalendarCountries.contains(_countryCode)
                      ? _countryCode
                      : 'TZ',
                  decoration: InputDecoration(
                    labelText: l10n.calendarCountryLabel,
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                  items: kSupportedCalendarCountries
                      .map(
                        (c) => DropdownMenuItem<String>(
                          value: c,
                          child: Text(
                            '$c · ${CountryConfiguration.productNameFor(c)}',
                          ),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: (next) {
                    if (next == null || next == _countryCode) return;
                    setState(() {
                      _countryCode = next;
                      _preview = null;
                    });
                    _reloadAll();
                  },
                ),
              ),
              SizedBox(
                width: 150,
                child: DropdownButtonFormField<int>(
                  key: const Key('admin_calendar_year_filter'),
                  isExpanded: true,
                  initialValue: _academicYear,
                  decoration: InputDecoration(
                    labelText: l10n.calendarYearLabel,
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                  items: years
                      .map(
                        (y) => DropdownMenuItem<int>(
                          value: y,
                          child: Text('$y'),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: (next) {
                    if (next == null || next == _academicYear) return;
                    setState(() => _academicYear = next);
                    _reloadAll();
                  },
                ),
              ),
              AppButton(
                label: l10n.calendarRefreshAction,
                variant: AppButtonVariant.outlined,
                size: AppButtonSize.sm,
                icon: Icons.refresh_rounded,
                onPressed: _busy ? null : _reloadAll,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCoverageTab(AppLocalizations l10n) {
    final countries = _coverage?.countries ?? const [];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (final item in countries) ...[
          _buildCountryCoverageCard(l10n, item),
          const SizedBox(height: 14),
        ],
      ],
    );
  }

  Widget _buildCountryCoverageCard(
    AppLocalizations l10n,
    CountryCoverageItem item,
  ) {
    final (statusLabel, statusVariant) = switch (item.coverageStatus) {
      'verified_coverage' => (
        l10n.calendarCoverageVerified,
        AppBadgeVariant.success,
      ),
      'partial_coverage' => (
        l10n.calendarCoveragePartial,
        AppBadgeVariant.info,
      ),
      'awaiting_confirmation' => (
        l10n.calendarCoverageAwaiting,
        AppBadgeVariant.warning,
      ),
      _ => (l10n.calendarCoverageMissing, AppBadgeVariant.error),
    };

    return AppCard(
      key: Key('coverage_card_${item.countryCode}'),
      borderColor: item.countryCode == _countryCode
          ? LearnTzColors.primary
          : LearnTzColors.border,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppBrandLogo(height: 26, countryCode: item.countryCode),
                  const SizedBox(width: 10),
                  Text(
                    '${item.displayName} (${item.countryCode}) · ${item.defaultTimezone}',
                    style: LearnTzTypography.bodyRegular.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              AppBadge(label: statusLabel, variant: statusVariant),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _metricChip(l10n.calendarStatPublished, item.verifiedPublishedCount),
              _metricChip(
                l10n.calendarStatPendingVerify,
                item.draftPendingVerificationCount +
                    item.verifiedUnpublishedCount,
              ),
              _metricChip(
                l10n.calendarStatProvisional,
                item.provisionalCount + item.estimatedLunarCount,
              ),
              _metricChip(
                l10n.calendarStatConflicts,
                item.openImportConflictsCount,
              ),
              _metricChip(
                l10n.calendarStatPublicHolidays,
                item.publicHolidayCount,
              ),
              _metricChip(
                l10n.calendarStatCommemorations,
                item.nationalCommemorationCount,
              ),
              _metricChip(l10n.calendarStatSources, item.verifiedSourcesCount),
              _metricChip(
                l10n.calendarStatAcademicTerms,
                item.academicTermCount,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            l10n.calendarGapsHeading,
            style: LearnTzTypography.caption.copyWith(
              fontWeight: FontWeight.w700,
              color: LearnTzColors.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          if (item.coverageGaps.isEmpty)
            Text(
              l10n.calendarNoGaps,
              style: LearnTzTypography.bodySmall.copyWith(
                color: LearnTzColors.successText,
              ),
            )
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: item.coverageGaps
                  .map(
                    (gap) => AppBadge(
                      label: _localizeCoverageGap(l10n, gap),
                      variant: AppBadgeVariant.warning,
                      size: AppBadgeSize.sm,
                    ),
                  )
                  .toList(growable: false),
            ),
        ],
      ),
    );
  }

  Widget _metricChip(String label, int count) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: LearnTzColors.neutral50,
        borderRadius: LearnTzRadii.borderMd,
        border: Border.all(color: LearnTzColors.border),
      ),
      child: Text(
        '$label: $count',
        style: LearnTzTypography.caption.copyWith(
          color: LearnTzColors.textPrimary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  String _localizeCoverageGap(AppLocalizations l10n, String code) {
    return switch (code) {
      'missing_verified_official_sources' ||
      'missing_verified_sources' => l10n.calendarGapMissingSources,
      'missing_published_public_holidays' ||
      'no_published_public_holidays' => l10n.calendarGapMissingPublic,
      'missing_national_holidays_and_commemorations' ||
      'no_published_national_days' => l10n.calendarGapMissingNational,
      'missing_academic_calendar_or_terms' ||
      'missing_academic_calendar' => l10n.calendarGapMissingAcademic,
      'awaiting_official_date_confirmation' ||
      'provisional_or_lunar_dates_awaiting_confirmation' =>
        l10n.calendarGapAwaitingConfirm,
      'unresolved_import_conflicts' => l10n.calendarGapOpenConflicts,
      'pending_verification_or_publication' ||
      'staged_items_awaiting_verification_or_publication' =>
        l10n.calendarGapPendingPublish,
      _ => code,
    };
  }

  Widget _buildImportTab(AppLocalizations l10n) {
    final sources = _workspace?.sources ?? const [];
    final batches = _workspace?.importBatches ?? const [];
    final preview = _preview;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.calendarImportHeading, style: LearnTzTypography.h4),
              const SizedBox(height: 4),
              Text(
                l10n.calendarImportDescription,
                style: LearnTzTypography.bodySmall.copyWith(
                  color: LearnTzColors.textSecondary,
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SegmentedButton<String>(
                    segments: [
                      ButtonSegment<String>(
                        value: 'json',
                        label: Text(l10n.calendarImportFormatJson),
                      ),
                      ButtonSegment<String>(
                        value: 'csv',
                        label: Text(l10n.calendarImportFormatCsv),
                      ),
                    ],
                    selected: {_importFormat},
                    onSelectionChanged: (sel) {
                      setState(() {
                        _importFormat = sel.first;
                        _preview = null;
                      });
                    },
                  ),
                  AppButton(
                    label: l10n.calendarImportPickFile,
                    variant: AppButtonVariant.outlined,
                    size: AppButtonSize.sm,
                    icon: Icons.upload_file_outlined,
                    onPressed: _busy ? null : _pickImportFile,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                isExpanded: true,
                initialValue: _selectedSourceId,
                decoration: InputDecoration(
                  labelText: l10n.calendarImportSourceOptional,
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(l10n.calendarImportNoSource),
                  ),
                  for (final s in sources)
                    DropdownMenuItem<String?>(
                      value: s.id,
                      child: Text(
                        '[${l10n.calendarSourceTierItem(s.sourceTier)} · ${s.verificationStatus}] ${s.documentTitle}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (next) => setState(() => _selectedSourceId = next),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('admin_calendar_import_textarea'),
                controller: _importController,
                maxLines: 7,
                decoration: InputDecoration(
                  hintText: l10n.calendarImportInputHint,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  AppButton(
                    key: const Key('admin_calendar_preview_button'),
                    label: l10n.calendarImportPreviewAction,
                    variant: AppButtonVariant.outlined,
                    size: AppButtonSize.sm,
                    onPressed: _busy ? null : _runPreview,
                  ),
                  AppButton(
                    key: const Key('admin_calendar_stage_button'),
                    label: l10n.calendarImportStageAction,
                    size: AppButtonSize.sm,
                    isLoading: _busy,
                    onPressed:
                        (_busy ||
                            preview == null ||
                            preview.fatalError != null ||
                            preview.validCount == 0)
                        ? null
                        : _stageImportBatch,
                  ),
                ],
              ),
              if (_lastBatchMessage != null) ...[
                const SizedBox(height: 12),
                AppBadge(
                  label: _lastBatchMessage!,
                  variant: AppBadgeVariant.success,
                ),
              ],
            ],
          ),
        ),
        if (preview != null) ...[
          const SizedBox(height: 16),
          AppCard(
            key: const Key('admin_calendar_preview_card'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.calendarImportSummaryTitle,
                  style: LearnTzTypography.h4,
                ),
                const SizedBox(height: 10),
                if (preview.fatalError != null)
                  Text(
                    preview.fatalError!,
                    style: const TextStyle(color: LearnTzColors.error),
                  )
                else ...[
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _metricChip(
                        l10n.calendarImportTotalRows,
                        preview.totalCount,
                      ),
                      _metricChip(
                        l10n.calendarImportValidRows,
                        preview.validCount,
                      ),
                      _metricChip(
                        l10n.calendarImportInvalidRows,
                        preview.invalidCount,
                      ),
                      _metricChip(
                        l10n.calendarImportDuplicateRows,
                        preview.duplicateCount,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  for (final row in preview.rows) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: row.isValid
                            ? LearnTzColors.successBg
                            : LearnTzColors.warningBg,
                        borderRadius: LearnTzRadii.borderMd,
                        border: Border.all(
                          color: row.isValid
                              ? LearnTzColors.successBorder
                              : LearnTzColors.warningBorder,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '#${row.rowNumber} · ${row.canonicalCode.isEmpty ? '—' : row.canonicalCode} · ${row.nameEn} (${row.startsOn})',
                            style: LearnTzTypography.bodySmall.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (row.isWithinFileDuplicate)
                            Text(
                              l10n.calendarImportDuplicateRows,
                              style: LearnTzTypography.caption.copyWith(
                                color: LearnTzColors.warningText,
                              ),
                            ),
                          if (row.errors.isNotEmpty)
                            Text(
                              row.errors.join(' '),
                              style: LearnTzTypography.caption.copyWith(
                                color: LearnTzColors.errorText,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ],
        if (batches.isNotEmpty) ...[
          const SizedBox(height: 16),
          AppCard(
            key: const Key('admin_calendar_batches_card'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.calendarBatchHistoryHeading,
                  style: LearnTzTypography.h4,
                ),
                const SizedBox(height: 10),
                for (final b in batches) ...[
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: LearnTzColors.neutral50,
                      borderRadius: LearnTzRadii.borderMd,
                      border: Border.all(color: LearnTzColors.border),
                    ),
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${b.fileName ?? b.idempotencyKey} (${b.format.toUpperCase()})',
                              style: LearnTzTypography.bodySmall.copyWith(
                                fontWeight: FontWeight.w700,
                                color: LearnTzColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              l10n.calendarImportBatchComplete(
                                b.stagedCount,
                                b.conflictCount,
                                b.invalidCount,
                              ),
                              style: LearnTzTypography.caption,
                            ),
                          ],
                        ),
                        Wrap(
                          spacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            AppBadge(
                              label: b.status.toUpperCase(),
                              variant: b.status == 'cancelled'
                                  ? AppBadgeVariant.error
                                  : AppBadgeVariant.info,
                              size: AppBadgeSize.sm,
                            ),
                            if (b.status == 'staged')
                              AppButton(
                                key: Key('cancel_batch_${b.batchId}'),
                                label: l10n.calendarBatchCancelAction,
                                variant: AppButtonVariant.destructive,
                                size: AppButtonSize.sm,
                                onPressed: _busy
                                    ? null
                                    : () => _cancelImportBatch(b.batchId),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildConflictsTab(AppLocalizations l10n) {
    final conflicts = _workspace?.pendingConflicts ?? const [];
    if (conflicts.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AppCard(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(child: Text(l10n.calendarConflictsEmpty)),
            ),
          ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (final c in conflicts) ...[
          AppCard(
            key: Key('conflict_card_${c.id}'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    AppBadge(
                      label: c.conflictType,
                      variant: AppBadgeVariant.warning,
                      size: AppBadgeSize.sm,
                    ),
                    Text(
                      l10n.calendarConflictRowTitle(
                        c.rowNumber,
                        c.canonicalCode,
                      ),
                      style: LearnTzTypography.bodyRegular.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  jsonEncode(c.conflictDetails),
                  style: LearnTzTypography.caption.copyWith(
                    color: LearnTzColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    AppButton(
                      key: Key('conflict_keep_${c.id}'),
                      label: l10n.calendarConflictKeepExisting,
                      variant: AppButtonVariant.outlined,
                      size: AppButtonSize.sm,
                      onPressed: _busy
                          ? null
                          : () => _resolveConflict(c, 'keep_existing'),
                    ),
                    AppButton(
                      key: Key('conflict_stage_new_${c.id}'),
                      label: l10n.calendarConflictStageNew,
                      size: AppButtonSize.sm,
                      onPressed: _busy
                          ? null
                          : () => _resolveConflict(c, 'stage_as_new'),
                    ),
                    if (c.existingEventId != null &&
                        (c.conflictDetails['existing_status'] == 'draft' ||
                            c.conflictDetails['existing_lifecycle_status'] ==
                                'draft'))
                      AppButton(
                        key: Key('conflict_update_draft_${c.id}'),
                        label: l10n.calendarConflictUpdateDraft,
                        variant: AppButtonVariant.secondary,
                        size: AppButtonSize.sm,
                        onPressed: _busy
                            ? null
                            : () => _resolveConflict(c, 'stage_draft_update'),
                      ),
                    AppButton(
                      key: Key('conflict_dismiss_${c.id}'),
                      label: l10n.calendarConflictDismiss,
                      variant: AppButtonVariant.ghost,
                      size: AppButtonSize.sm,
                      onPressed: _busy
                          ? null
                          : () => _resolveConflict(c, 'dismissed'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  Widget _buildSourcesTab(AppLocalizations l10n) {
    final sources = _workspace?.sources ?? const [];
    final currentUserId = ref.watch(supabaseClientProvider)?.auth.currentUser?.id;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: AppButton(
            key: const Key('admin_calendar_register_source_button'),
            label: l10n.calendarSourcesAddAction,
            size: AppButtonSize.sm,
            icon: Icons.add_link_rounded,
            onPressed: _busy ? null : _openRegisterSourceDialog,
          ),
        ),
        const SizedBox(height: 14),
        if (sources.isEmpty)
          AppCard(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(child: Text(l10n.calendarSourcesEmpty)),
            ),
          )
        else
          for (final s in sources) ...[
            AppCard(
              key: Key('source_card_${s.id}'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    alignment: WrapAlignment.spaceBetween,
                    children: [
                      Text(
                        s.documentTitle,
                        style: LearnTzTypography.bodyRegular.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      AppBadge(
                        label:
                            '${l10n.calendarSourceTierItem(s.sourceTier)} · ${s.verificationStatus.toUpperCase()}',
                        variant: s.isVerified
                            ? AppBadgeVariant.success
                            : AppBadgeVariant.warning,
                        size: AppBadgeSize.sm,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${s.issuingAuthority} · ${_localizeSourceType(l10n, s.sourceType)}${s.referenceNumber != null ? ' · ${s.referenceNumber}' : ''}',
                    style: LearnTzTypography.bodySmall.copyWith(
                      color: LearnTzColors.textSecondary,
                    ),
                  ),
                  if (s.verificationStatus == 'unverified') ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        AppButton(
                          key: Key('source_verify_${s.id}'),
                          label: l10n.calendarSourceVerifyApprove,
                          size: AppButtonSize.sm,
                          onPressed:
                              (_busy ||
                                  (currentUserId != null &&
                                      currentUserId == s.createdBy))
                              ? null
                              : () => _verifySource(s.id, true),
                        ),
                        AppButton(
                          key: Key('source_reject_${s.id}'),
                          label: l10n.calendarSourceVerifyReject,
                          variant: AppButtonVariant.destructive,
                          size: AppButtonSize.sm,
                          onPressed: _busy
                              ? null
                              : () => _verifySource(s.id, false),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
      ],
    );
  }

  Widget _buildEventsTab(AppLocalizations l10n) {
    final events = _workspace?.events ?? const [];
    final sources = _workspace?.sources ?? const [];
    final localeCode = Localizations.localeOf(context).languageCode;
    final currentUserId = ref.watch(supabaseClientProvider)?.auth.currentUser?.id;

    if (events.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AppCard(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(child: Text(l10n.calendarEventsEmpty)),
            ),
          ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (final ev in events) ...[
          AppCard(
            key: Key('admin_event_card_${ev.id}'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    Text(
                      '${ev.localizedName(localeCode)} (${ev.canonicalCode})',
                      style: LearnTzTypography.bodyRegular.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    AppBadge(
                      label: ev.lifecycleStatus.toUpperCase(),
                      variant: switch (ev.lifecycleStatus) {
                        'published' || 'corrected' => AppBadgeVariant.success,
                        'verified' => AppBadgeVariant.info,
                        'cancelled' => AppBadgeVariant.error,
                        _ => AppBadgeVariant.warning,
                      },
                      size: AppBadgeSize.sm,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  ev.formattedDateRange,
                  style: LearnTzTypography.bodySmall.copyWith(
                    color: LearnTzColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (ev.isSolemnRemembrance)
                      AppBadge(
                        label: l10n.calendarBadgeSolemn,
                        variant: AppBadgeVariant.neutral,
                        size: AppBadgeSize.sm,
                      ),
                    if (ev.isPublicHoliday)
                      AppBadge(
                        label: l10n.calendarBadgePublicHoliday,
                        variant: AppBadgeVariant.primary,
                        size: AppBadgeSize.sm,
                      ),
                    AppBadge(
                      label: ev.hasVerifiedSchoolClosure
                          ? l10n.calendarBadgeSchoolClosure
                          : l10n.calendarBadgeSchoolOpen,
                      variant: ev.hasVerifiedSchoolClosure
                          ? AppBadgeVariant.warning
                          : AppBadgeVariant.success,
                      size: AppBadgeSize.sm,
                    ),
                    if (ev.isEstimatedLunar)
                      AppBadge(
                        label: l10n.calendarBadgeLunarEstimated,
                        variant: AppBadgeVariant.accent,
                        size: AppBadgeSize.sm,
                      )
                    else if (ev.dateCertainty == 'provisional')
                      AppBadge(
                        label: l10n.calendarBadgeProvisional,
                        variant: AppBadgeVariant.warning,
                        size: AppBadgeSize.sm,
                      ),
                    for (final asrc in ev.attachedSources)
                      AppBadge(
                        label: '${asrc.documentTitle} (${asrc.evidenceRole})',
                        variant: AppBadgeVariant.info,
                        size: AppBadgeSize.sm,
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (ev.lifecycleStatus == 'draft')
                      AppButton(
                        key: Key('admin_event_verify_${ev.id}'),
                        label: l10n.calendarEventVerifyAction,
                        size: AppButtonSize.sm,
                        onPressed:
                            (_busy ||
                                (currentUserId != null &&
                                    (currentUserId == ev.createdBy ||
                                        currentUserId == ev.lastModifiedBy)))
                            ? null
                            : () => _transitionEvent(ev.id, 'verify'),
                      ),
                    if (ev.lifecycleStatus == 'verified')
                      AppButton(
                        key: Key('admin_event_publish_${ev.id}'),
                        label: l10n.calendarEventPublishAction,
                        size: AppButtonSize.sm,
                        onPressed: _busy
                            ? null
                            : () => _transitionEvent(ev.id, 'publish'),
                      ),
                    if (sources.isNotEmpty)
                      AppButton(
                        key: Key('admin_event_attach_source_${ev.id}'),
                        label: l10n.calendarEventAttachSourceAction,
                        variant: AppButtonVariant.outlined,
                        size: AppButtonSize.sm,
                        onPressed: _busy
                            ? null
                            : () => _openAttachSourceDialog(ev),
                      ),
                    if (ev.lifecycleStatus != 'cancelled' &&
                        ev.lifecycleStatus != 'superseded')
                      AppButton(
                        key: Key('admin_event_cancel_${ev.id}'),
                        label: l10n.calendarEventCancelAction,
                        variant: AppButtonVariant.destructive,
                        size: AppButtonSize.sm,
                        onPressed: _busy
                            ? null
                            : () => _transitionEvent(ev.id, 'cancel'),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}
