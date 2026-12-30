/// Phase 1 & Phase 2: Unified Global Calendar & Holiday Intelligence Models.
///
/// Mirrors the authoritative PostgreSQL schema in migrations `000022` and `000023`.
library;

class CalendarSourceSummary {
  const CalendarSourceSummary({
    required this.issuingAuthority,
    required this.documentTitle,
    required this.sourceTier,
    this.referenceNumber,
    this.publishedOn,
  });

  factory CalendarSourceSummary.fromJson(Map<String, dynamic> json) {
    return CalendarSourceSummary(
      issuingAuthority: (json['issuing_authority'] as String? ?? '').trim(),
      documentTitle: (json['document_title'] as String? ?? '').trim(),
      referenceNumber: (json['reference_number'] as String?)?.trim(),
      publishedOn: _parseDate(json['published_on']),
      sourceTier: (json['source_tier'] as num?)?.toInt() ?? 6,
    );
  }

  final String issuingAuthority;
  final String documentTitle;
  final String? referenceNumber;
  final DateTime? publishedOn;
  final int sourceTier;

  Map<String, dynamic> toJson() => {
    'issuing_authority': issuingAuthority,
    'document_title': documentTitle,
    'reference_number': referenceNumber,
    'published_on': _formatDate(publishedOn),
    'source_tier': sourceTier,
  };
}

class CalendarSourceRecord {
  const CalendarSourceRecord({
    required this.id,
    required this.countryCode,
    required this.sourceTier,
    required this.sourceType,
    required this.issuingAuthority,
    required this.documentTitle,
    required this.verificationStatus,
    required this.createdBy,
    this.referenceNumber,
    this.publishedOn,
    this.effectiveOn,
    this.sourceUrl,
    this.sha256Checksum,
    this.verifiedBy,
    this.verificationNote,
  });

  factory CalendarSourceRecord.fromJson(Map<String, dynamic> json) {
    return CalendarSourceRecord(
      id: (json['id'] as String? ?? '').trim(),
      countryCode: (json['country_code'] as String? ?? '').trim().toUpperCase(),
      sourceTier: (json['source_tier'] as num?)?.toInt() ?? 6,
      sourceType: (json['source_type'] as String? ?? 'government_calendar')
          .trim(),
      issuingAuthority: (json['issuing_authority'] as String? ?? '').trim(),
      documentTitle: (json['document_title'] as String? ?? '').trim(),
      referenceNumber: (json['reference_number'] as String?)?.trim(),
      publishedOn: _parseDate(json['published_on']),
      effectiveOn: _parseDate(json['effective_on']),
      sourceUrl: (json['source_url'] as String?)?.trim(),
      sha256Checksum: (json['sha256_checksum'] as String?)?.trim(),
      verificationStatus:
          (json['verification_status'] as String? ?? 'unverified').trim(),
      createdBy: (json['created_by'] as String? ?? '').trim(),
      verifiedBy: (json['verified_by'] as String?)?.trim(),
      verificationNote: (json['verification_note'] as String?)?.trim(),
    );
  }

  final String id;
  final String countryCode;
  final int sourceTier;
  final String sourceType;
  final String issuingAuthority;
  final String documentTitle;
  final String? referenceNumber;
  final DateTime? publishedOn;
  final DateTime? effectiveOn;
  final String? sourceUrl;
  final String? sha256Checksum;
  final String verificationStatus;
  final String createdBy;
  final String? verifiedBy;
  final String? verificationNote;

  bool get isVerified => verificationStatus == 'verified';
}

class CalendarEventClassification {
  const CalendarEventClassification({
    required this.classification,
    this.nationalSubcategory,
    this.isPrimary = false,
    this.toneProfile = 'standard',
  });

  factory CalendarEventClassification.fromJson(Map<String, dynamic> json) {
    return CalendarEventClassification(
      classification: (json['classification'] as String? ?? '').trim(),
      nationalSubcategory: (json['national_subcategory'] as String?)?.trim(),
      isPrimary: json['is_primary'] == true,
      toneProfile: (json['tone_profile'] as String? ?? 'standard').trim(),
    );
  }

  final String classification;
  final String? nationalSubcategory;
  final bool isPrimary;
  final String toneProfile;

  bool get isSolemnRemembrance =>
      toneProfile == 'solemn_remembrance' ||
      nationalSubcategory == 'remembrance_day';

  Map<String, dynamic> toJson() => {
    'classification': classification,
    'national_subcategory': nationalSubcategory,
    'is_primary': isPrimary,
    'tone_profile': toneProfile,
  };
}

class CalendarEventScope {
  const CalendarEventScope({
    required this.scopeType,
    this.administrativeAreaId,
    this.organizationId,
    this.schoolId,
    this.educationSystemId,
    this.curriculumId,
  });

  factory CalendarEventScope.fromJson(Map<String, dynamic> json) {
    return CalendarEventScope(
      scopeType: (json['scope_type'] as String? ?? 'national').trim(),
      administrativeAreaId: (json['administrative_area_id'] as String?)?.trim(),
      organizationId: (json['organization_id'] as String?)?.trim(),
      schoolId: (json['school_id'] as String?)?.trim(),
      educationSystemId: (json['education_system_id'] as String?)?.trim(),
      curriculumId: (json['curriculum_id'] as String?)?.trim(),
    );
  }

  final String scopeType;
  final String? administrativeAreaId;
  final String? organizationId;
  final String? schoolId;
  final String? educationSystemId;
  final String? curriculumId;

  bool get isNational => scopeType == 'national';

  Map<String, dynamic> toJson() => {
    'scope_type': scopeType,
    'administrative_area_id': administrativeAreaId,
    'organization_id': organizationId,
    'school_id': schoolId,
    'education_system_id': educationSystemId,
    'curriculum_id': curriculumId,
  };
}

class CalendarAttachedSource {
  const CalendarAttachedSource({
    required this.sourceId,
    required this.evidenceRole,
    required this.documentTitle,
    required this.issuingAuthority,
    required this.sourceTier,
    required this.verificationStatus,
    this.note,
  });

  factory CalendarAttachedSource.fromJson(Map<String, dynamic> json) {
    return CalendarAttachedSource(
      sourceId: (json['source_id'] as String? ?? '').trim(),
      evidenceRole:
          (json['evidence_role'] as String? ?? 'corroborating').trim(),
      documentTitle: (json['document_title'] as String? ?? '').trim(),
      issuingAuthority: (json['issuing_authority'] as String? ?? '').trim(),
      sourceTier: (json['source_tier'] as num?)?.toInt() ?? 6,
      verificationStatus:
          (json['verification_status'] as String? ?? 'unverified').trim(),
      note: (json['note'] as String?)?.trim(),
    );
  }

  final String sourceId;
  final String evidenceRole;
  final String documentTitle;
  final String issuingAuthority;
  final int sourceTier;
  final String verificationStatus;
  final String? note;

  Map<String, dynamic> toJson() => {
    'source_id': sourceId,
    'evidence_role': evidenceRole,
    'document_title': documentTitle,
    'issuing_authority': issuingAuthority,
    'source_tier': sourceTier,
    'verification_status': verificationStatus,
    'note': note,
  };
}

class CalendarEvent {
  const CalendarEvent({
    required this.id,
    required this.countryCode,
    required this.canonicalCode,
    required this.academicYear,
    required this.names,
    required this.startsOn,
    required this.endsOn,
    required this.isPublicHoliday,
    required this.schoolClosurePolicy,
    required this.dateCertainty,
    required this.lifecycleStatus,
    required this.versionNo,
    required this.syncVersion,
    required this.classifications,
    required this.scopes,
    this.seriesCode,
    this.primarySourceId,
    this.createdBy,
    this.lastModifiedBy,
    this.attachedSources = const [],
    this.altNames = const {},
    this.descriptions = const {},
    this.historicalContext = const {},
    this.observedOn,
    this.isMovable = false,
    this.calendarBasis = 'gregorian',
    this.supersededByEventId,
    this.sourceSummary,
  });

  factory CalendarEvent.fromJson(Map<String, dynamic> json) {
    final rawClassifications =
        (json['classifications'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(CalendarEventClassification.fromJson)
            .toList(growable: false);
    final rawScopes = (json['scopes'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(CalendarEventScope.fromJson)
        .toList(growable: false);
    final rawAttached =
        (json['attached_sources'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(CalendarAttachedSource.fromJson)
            .toList(growable: false);
    final rawSource = json['source_summary'];

    return CalendarEvent(
      id: (json['id'] as String? ?? '').trim(),
      countryCode: (json['country_code'] as String? ?? '').trim().toUpperCase(),
      canonicalCode: (json['canonical_code'] as String? ?? '').trim(),
      seriesCode: (json['series_code'] as String?)?.trim(),
      primarySourceId: (json['primary_source_id'] as String?)?.trim(),
      createdBy: (json['created_by'] as String?)?.trim(),
      lastModifiedBy: (json['last_modified_by'] as String?)?.trim(),
      attachedSources: rawAttached,
      academicYear: (json['academic_year'] as num?)?.toInt() ?? 0,
      names: _toStringMap(json['names']),
      altNames: _toStringMap(json['alt_names']),
      descriptions: _toStringMap(json['descriptions']),
      historicalContext: _toStringMap(json['historical_context']),
      startsOn: _parseDate(json['starts_on']) ?? DateTime.utc(1970),
      endsOn: _parseDate(json['ends_on']) ?? DateTime.utc(1970),
      observedOn: _parseDate(json['observed_on']),
      isMovable: json['is_movable'] == true,
      calendarBasis: (json['calendar_basis'] as String? ?? 'gregorian').trim(),
      isPublicHoliday: json['is_public_holiday'] == true,
      schoolClosurePolicy: (json['school_closure_policy'] as String? ?? 'none')
          .trim(),
      dateCertainty: (json['date_certainty'] as String? ?? 'confirmed').trim(),
      lifecycleStatus: (json['lifecycle_status'] as String? ?? 'draft').trim(),
      supersededByEventId: (json['superseded_by_event_id'] as String?)?.trim(),
      versionNo: (json['version_no'] as num?)?.toInt() ?? 1,
      syncVersion: (json['sync_version'] as num?)?.toInt() ?? 0,
      sourceSummary: rawSource is Map<String, dynamic>
          ? CalendarSourceSummary.fromJson(rawSource)
          : null,
      classifications: rawClassifications,
      scopes: rawScopes,
    );
  }

  final String id;
  final String countryCode;
  final String canonicalCode;
  final String? seriesCode;
  final String? primarySourceId;
  final String? createdBy;
  final String? lastModifiedBy;
  final List<CalendarAttachedSource> attachedSources;
  final int academicYear;
  final Map<String, String> names;
  final Map<String, String> altNames;
  final Map<String, String> descriptions;
  final Map<String, String> historicalContext;
  final DateTime startsOn;
  final DateTime endsOn;
  final DateTime? observedOn;
  final bool isMovable;
  final String calendarBasis;
  final bool isPublicHoliday;
  final String schoolClosurePolicy;
  final String dateCertainty;
  final String lifecycleStatus;
  final String? supersededByEventId;
  final int versionNo;
  final int syncVersion;
  final CalendarSourceSummary? sourceSummary;
  final List<CalendarEventClassification> classifications;
  final List<CalendarEventScope> scopes;

  bool get isActivePublished =>
      lifecycleStatus == 'published' || lifecycleStatus == 'corrected';

  bool get isNationalHoliday =>
      classifications.any((c) => c.classification == 'national_holiday');

  bool get isNationalCommemoration =>
      classifications.any((c) => c.classification == 'national_commemoration');

  bool get isSchoolHoliday =>
      classifications.any((c) => c.classification == 'school_holiday') ||
      schoolClosurePolicy == 'full_school_holiday';

  /// True only when school closure is explicitly verified/active — never
  /// inferred merely from `isPublicHoliday` or `isNationalCommemoration`.
  bool get hasVerifiedSchoolClosure => const {
    'national_verified_closure',
    'regional_verified_closure',
    'full_school_holiday',
  }.contains(schoolClosurePolicy);

  bool get isSolemnRemembrance =>
      classifications.any((c) => c.isSolemnRemembrance);

  bool get isProvisionalDate =>
      dateCertainty == 'provisional' || dateCertainty == 'estimated_lunar';

  bool get isEstimatedLunar => dateCertainty == 'estimated_lunar';

  String get formattedDateRange {
    final s = _formatDate(startsOn) ?? '';
    final e = _formatDate(endsOn) ?? '';
    return s == e ? s : '$s → $e';
  }

  String localizedName(String languageCode) {
    final code = languageCode.trim().toLowerCase();
    return names[code] ??
        names['en'] ??
        (names.values.isNotEmpty ? names.values.first : canonicalCode);
  }

  String? localizedDescription(String languageCode) {
    final code = languageCode.trim().toLowerCase();
    return descriptions[code] ?? descriptions['en'];
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'country_code': countryCode,
    'canonical_code': canonicalCode,
    'series_code': seriesCode,
    'primary_source_id': primarySourceId,
    'academic_year': academicYear,
    'names': names,
    'alt_names': altNames,
    'descriptions': descriptions,
    'historical_context': historicalContext,
    'starts_on': _formatDate(startsOn),
    'ends_on': _formatDate(endsOn),
    'observed_on': _formatDate(observedOn),
    'is_movable': isMovable,
    'calendar_basis': calendarBasis,
    'is_public_holiday': isPublicHoliday,
    'school_closure_policy': schoolClosurePolicy,
    'date_certainty': dateCertainty,
    'lifecycle_status': lifecycleStatus,
    'superseded_by_event_id': supersededByEventId,
    'version_no': versionNo,
    'sync_version': syncVersion,
    'source_summary': sourceSummary?.toJson(),
    'classifications': classifications.map((c) => c.toJson()).toList(),
    'scopes': scopes.map((s) => s.toJson()).toList(),
  };
}

class CalendarSyncPayload {
  const CalendarSyncPayload({
    required this.countryCode,
    required this.defaultTimezone,
    required this.sinceSyncVersion,
    required this.maxSyncVersion,
    required this.events,
  });

  factory CalendarSyncPayload.fromJson(Map<String, dynamic> json) {
    final rawEvents = (json['events'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(CalendarEvent.fromJson)
        .toList(growable: false);
    return CalendarSyncPayload(
      countryCode: (json['country_code'] as String? ?? '').trim().toUpperCase(),
      defaultTimezone:
          (json['default_timezone'] as String? ?? 'Africa/Dar_es_Salaam')
              .trim(),
      sinceSyncVersion: (json['since_sync_version'] as num?)?.toInt() ?? 0,
      maxSyncVersion: (json['max_sync_version'] as num?)?.toInt() ?? 0,
      events: rawEvents,
    );
  }

  final String countryCode;
  final String defaultTimezone;
  final int sinceSyncVersion;
  final int maxSyncVersion;
  final List<CalendarEvent> events;

  Map<String, dynamic> toJson() => {
    'country_code': countryCode,
    'default_timezone': defaultTimezone,
    'since_sync_version': sinceSyncVersion,
    'max_sync_version': maxSyncVersion,
    'events': events.map((e) => e.toJson()).toList(),
  };
}

class CountryCoverageItem {
  const CountryCoverageItem({
    required this.countryCode,
    required this.displayName,
    required this.productName,
    required this.defaultTimezone,
    required this.academicYear,
    required this.coverageStatus,
    required this.verifiedPublishedCount,
    required this.verifiedUnpublishedCount,
    required this.draftPendingVerificationCount,
    required this.provisionalCount,
    required this.estimatedLunarCount,
    required this.publicHolidayCount,
    required this.nationalHolidayCount,
    required this.nationalCommemorationCount,
    required this.religiousObservanceCount,
    required this.culturalInternationalCount,
    required this.schoolHolidayOrExamCount,
    required this.regionalOrScopedCount,
    required this.verifiedSourcesCount,
    required this.pendingSourcesCount,
    required this.openImportConflictsCount,
    required this.hasAcademicCalendar,
    required this.academicTermCount,
    required this.coverageGaps,
  });

  factory CountryCoverageItem.fromJson(Map<String, dynamic> json) {
    return CountryCoverageItem(
      countryCode: (json['country_code'] as String? ?? '').trim().toUpperCase(),
      displayName: (json['display_name'] as String? ?? '').trim(),
      productName: (json['product_name'] as String? ?? '').trim(),
      defaultTimezone:
          (json['default_timezone'] as String? ?? 'Africa/Dar_es_Salaam')
              .trim(),
      academicYear: (json['academic_year'] as num?)?.toInt() ?? 0,
      coverageStatus:
          (json['coverage_status'] as String? ?? 'missing_data').trim(),
      verifiedPublishedCount:
          (json['verified_published_count'] as num?)?.toInt() ?? 0,
      verifiedUnpublishedCount:
          (json['verified_unpublished_count'] as num?)?.toInt() ?? 0,
      draftPendingVerificationCount:
          (json['draft_pending_verification_count'] as num?)?.toInt() ?? 0,
      provisionalCount: (json['provisional_count'] as num?)?.toInt() ?? 0,
      estimatedLunarCount:
          (json['estimated_lunar_count'] as num?)?.toInt() ?? 0,
      publicHolidayCount: (json['public_holiday_count'] as num?)?.toInt() ?? 0,
      nationalHolidayCount:
          (json['national_holiday_count'] as num?)?.toInt() ?? 0,
      nationalCommemorationCount:
          (json['national_commemoration_count'] as num?)?.toInt() ?? 0,
      religiousObservanceCount:
          (json['religious_observance_count'] as num?)?.toInt() ?? 0,
      culturalInternationalCount:
          (json['cultural_international_count'] as num?)?.toInt() ?? 0,
      schoolHolidayOrExamCount:
          (json['school_holiday_or_exam_count'] as num?)?.toInt() ?? 0,
      regionalOrScopedCount:
          (json['regional_or_scoped_count'] as num?)?.toInt() ?? 0,
      verifiedSourcesCount:
          (json['verified_sources_count'] as num?)?.toInt() ?? 0,
      pendingSourcesCount:
          (json['pending_sources_count'] as num?)?.toInt() ?? 0,
      openImportConflictsCount:
          (json['open_import_conflicts_count'] as num?)?.toInt() ?? 0,
      hasAcademicCalendar: json['has_academic_calendar'] == true,
      academicTermCount: (json['academic_term_count'] as num?)?.toInt() ?? 0,
      coverageGaps: (json['coverage_gaps'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(growable: false),
    );
  }

  final String countryCode;
  final String displayName;
  final String productName;
  final String defaultTimezone;
  final int academicYear;
  final String coverageStatus;
  final int verifiedPublishedCount;
  final int verifiedUnpublishedCount;
  final int draftPendingVerificationCount;
  final int provisionalCount;
  final int estimatedLunarCount;
  final int publicHolidayCount;
  final int nationalHolidayCount;
  final int nationalCommemorationCount;
  final int religiousObservanceCount;
  final int culturalInternationalCount;
  final int schoolHolidayOrExamCount;
  final int regionalOrScopedCount;
  final int verifiedSourcesCount;
  final int pendingSourcesCount;
  final int openImportConflictsCount;
  final bool hasAcademicCalendar;
  final int academicTermCount;
  final List<String> coverageGaps;
}

class CalendarCoverageReport {
  const CalendarCoverageReport({
    required this.academicYear,
    required this.countries,
  });

  factory CalendarCoverageReport.fromJson(Map<String, dynamic> json) {
    return CalendarCoverageReport(
      academicYear: (json['academic_year'] as num?)?.toInt() ?? 0,
      countries: (json['countries'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(CountryCoverageItem.fromJson)
          .toList(growable: false),
    );
  }

  final int academicYear;
  final List<CountryCoverageItem> countries;
}

class CalendarImportBatchResult {
  const CalendarImportBatchResult({
    required this.batchId,
    required this.countryCode,
    required this.idempotentReplay,
    required this.status,
    required this.totalRecords,
    required this.stagedCount,
    required this.invalidCount,
    required this.duplicateCount,
    required this.conflictCount,
  });

  factory CalendarImportBatchResult.fromJson(Map<String, dynamic> json) {
    return CalendarImportBatchResult(
      batchId: (json['batch_id'] as String? ?? '').trim(),
      countryCode: (json['country_code'] as String? ?? '').trim().toUpperCase(),
      idempotentReplay: json['idempotent_replay'] == true,
      status: (json['status'] as String? ?? 'staged').trim(),
      totalRecords: (json['total_records'] as num?)?.toInt() ?? 0,
      stagedCount: (json['staged_count'] as num?)?.toInt() ?? 0,
      invalidCount: (json['invalid_count'] as num?)?.toInt() ?? 0,
      duplicateCount: (json['duplicate_count'] as num?)?.toInt() ?? 0,
      conflictCount: (json['conflict_count'] as num?)?.toInt() ?? 0,
    );
  }

  final String batchId;
  final String countryCode;
  final bool idempotentReplay;
  final String status;
  final int totalRecords;
  final int stagedCount;
  final int invalidCount;
  final int duplicateCount;
  final int conflictCount;
}

class CalendarImportConflictItem {
  const CalendarImportConflictItem({
    required this.id,
    required this.batchId,
    required this.countryCode,
    required this.conflictType,
    required this.resolutionStatus,
    required this.rowNumber,
    required this.canonicalCode,
    required this.conflictDetails,
    required this.rawRecord,
    this.existingEventId,
    this.startsOn,
    this.endsOn,
  });

  factory CalendarImportConflictItem.fromJson(Map<String, dynamic> json) {
    return CalendarImportConflictItem(
      id: (json['id'] as String? ?? '').trim(),
      batchId: (json['batch_id'] as String? ?? '').trim(),
      countryCode: (json['country_code'] as String? ?? '').trim().toUpperCase(),
      existingEventId: (json['existing_event_id'] as String?)?.trim(),
      conflictType: (json['conflict_type'] as String? ?? '').trim(),
      resolutionStatus:
          (json['resolution_status'] as String? ?? 'pending').trim(),
      rowNumber: (json['row_number'] as num?)?.toInt() ?? 0,
      canonicalCode: (json['canonical_code'] as String? ?? '').trim(),
      startsOn: _parseDate(json['starts_on']),
      endsOn: _parseDate(json['ends_on']),
      conflictDetails: json['conflict_details'] is Map<String, dynamic>
          ? json['conflict_details'] as Map<String, dynamic>
          : const {},
      rawRecord: json['raw_record'] is Map<String, dynamic>
          ? json['raw_record'] as Map<String, dynamic>
          : const {},
    );
  }

  final String id;
  final String batchId;
  final String countryCode;
  final String? existingEventId;
  final String conflictType;
  final String resolutionStatus;
  final int rowNumber;
  final String canonicalCode;
  final DateTime? startsOn;
  final DateTime? endsOn;
  final Map<String, dynamic> conflictDetails;
  final Map<String, dynamic> rawRecord;
}

class CalendarImportBatchSummary {
  const CalendarImportBatchSummary({
    required this.batchId,
    required this.countryCode,
    required this.idempotencyKey,
    required this.format,
    required this.status,
    required this.totalRecords,
    required this.stagedCount,
    required this.invalidCount,
    required this.duplicateCount,
    required this.conflictCount,
    this.fileName,
  });

  factory CalendarImportBatchSummary.fromJson(Map<String, dynamic> json) {
    return CalendarImportBatchSummary(
      batchId: (json['batch_id'] as String? ?? '').trim(),
      countryCode: (json['country_code'] as String? ?? '').trim().toUpperCase(),
      idempotencyKey: (json['idempotency_key'] as String? ?? '').trim(),
      format: (json['format'] as String? ?? 'json').trim(),
      fileName: (json['file_name'] as String?)?.trim(),
      status: (json['status'] as String? ?? 'staged').trim(),
      totalRecords: (json['total_records'] as num?)?.toInt() ?? 0,
      stagedCount: (json['staged_count'] as num?)?.toInt() ?? 0,
      invalidCount: (json['invalid_count'] as num?)?.toInt() ?? 0,
      duplicateCount: (json['duplicate_count'] as num?)?.toInt() ?? 0,
      conflictCount: (json['conflict_count'] as num?)?.toInt() ?? 0,
    );
  }

  final String batchId;
  final String countryCode;
  final String idempotencyKey;
  final String format;
  final String? fileName;
  final String status;
  final int totalRecords;
  final int stagedCount;
  final int invalidCount;
  final int duplicateCount;
  final int conflictCount;
}

class AdminCalendarWorkspace {
  const AdminCalendarWorkspace({
    required this.countryCode,
    required this.academicYear,
    required this.sources,
    required this.events,
    required this.pendingConflicts,
    this.importBatches = const [],
  });

  factory AdminCalendarWorkspace.fromJson(Map<String, dynamic> json) {
    return AdminCalendarWorkspace(
      countryCode: (json['country_code'] as String? ?? '').trim().toUpperCase(),
      academicYear: (json['academic_year'] as num?)?.toInt() ?? 0,
      sources: (json['sources'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(CalendarSourceRecord.fromJson)
          .toList(growable: false),
      events: (json['events'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(CalendarEvent.fromJson)
          .toList(growable: false),
      pendingConflicts:
          (json['pending_conflicts'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(CalendarImportConflictItem.fromJson)
              .toList(growable: false),
      importBatches: (json['import_batches'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(CalendarImportBatchSummary.fromJson)
          .toList(growable: false),
    );
  }

  final String countryCode;
  final int academicYear;
  final List<CalendarSourceRecord> sources;
  final List<CalendarEvent> events;
  final List<CalendarImportConflictItem> pendingConflicts;
  final List<CalendarImportBatchSummary> importBatches;
}

class SchoolCalendarEvent {
  const SchoolCalendarEvent({
    required this.id,
    required this.schoolPageId,
    required this.title,
    required this.description,
    required this.eventCategory,
    required this.startsAt,
    required this.endsAt,
    required this.status,
    required this.isSchoolClosure,
    required this.affectsReopening,
    this.location,
    this.academicYear,
    this.versionNo = 1,
    this.cancellationReason,
  });

  factory SchoolCalendarEvent.fromJson(Map<String, dynamic> json) {
    return SchoolCalendarEvent(
      id: (json['id'] as String? ?? '').trim(),
      schoolPageId: (json['school_page_id'] as String? ?? '').trim(),
      title: (json['title'] as String? ?? '').trim(),
      description: (json['description'] as String? ?? '').trim(),
      eventCategory: (json['event_category'] as String? ?? 'general').trim(),
      startsAt:
          DateTime.tryParse(json['starts_at']?.toString() ?? '')?.toUtc() ??
          DateTime.utc(1970),
      endsAt:
          DateTime.tryParse(json['ends_at']?.toString() ?? '')?.toUtc() ??
          DateTime.utc(1970),
      location: (json['location'] as String?)?.trim(),
      status: (json['status'] as String? ?? 'draft').trim(),
      isSchoolClosure: json['is_school_closure'] == true,
      affectsReopening: json['affects_reopening'] == true,
      academicYear: (json['academic_year'] as num?)?.toInt(),
      versionNo: (json['version_no'] as num?)?.toInt() ?? 1,
      cancellationReason: (json['cancellation_reason'] as String?)?.trim(),
    );
  }

  final String id;
  final String schoolPageId;
  final String title;
  final String description;
  final String eventCategory;
  final DateTime startsAt;
  final DateTime endsAt;
  final String? location;
  final String status;
  final bool isSchoolClosure;
  final bool affectsReopening;
  final int? academicYear;
  final int versionNo;
  final String? cancellationReason;

  String get formattedDateRange {
    final s = _formatDate(startsAt) ?? '';
    final e = _formatDate(endsAt) ?? '';
    return s == e ? s : '$s → $e';
  }
}

class ApplicableAcademicTermSummary {
  const ApplicableAcademicTermSummary({
    required this.id,
    required this.termNumber,
    required this.termKind,
    required this.name,
    required this.startsOn,
    required this.endsOn,
    required this.isBreak,
  });

  factory ApplicableAcademicTermSummary.fromJson(Map<String, dynamic> json) {
    return ApplicableAcademicTermSummary(
      id: (json['id'] as String? ?? '').trim(),
      termNumber: (json['term_number'] as num?)?.toInt() ?? 1,
      termKind: (json['term_kind'] as String? ?? 'instructional').trim(),
      name: (json['name'] as String? ?? '').trim(),
      startsOn: _parseDate(json['starts_on']) ?? DateTime.utc(1970),
      endsOn: _parseDate(json['ends_on']) ?? DateTime.utc(1970),
      isBreak: json['is_break'] == true,
    );
  }

  final String id;
  final int termNumber;
  final String termKind;
  final String name;
  final DateTime startsOn;
  final DateTime endsOn;
  final bool isBreak;
}

class ApplicableCalendarFeed {
  const ApplicableCalendarFeed({
    required this.countryCode,
    required this.academicYear,
    required this.defaultTimezone,
    required this.calendarEvents,
    required this.schoolEvents,
    this.academicCalendarName,
    this.academicTerms = const [],
    this.resolvedSchoolPageId,
    this.resolvedAreaCount = 0,
    this.isOfflineFallback = false,
    this.isScopedOfflineDegraded = false,
  });

  factory ApplicableCalendarFeed.fromJson(Map<String, dynamic> json) {
    final rawAcad = json['academic_calendar'];
    String? acadName;
    List<ApplicableAcademicTermSummary> terms = const [];
    if (rawAcad is Map<String, dynamic>) {
      acadName = (rawAcad['name'] as String?)?.trim();
      terms = (rawAcad['terms'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ApplicableAcademicTermSummary.fromJson)
          .toList(growable: false);
    }

    return ApplicableCalendarFeed(
      countryCode: (json['country_code'] as String? ?? '').trim().toUpperCase(),
      academicYear: (json['academic_year'] as num?)?.toInt() ?? 0,
      defaultTimezone:
          (json['default_timezone'] as String? ?? 'Africa/Dar_es_Salaam')
              .trim(),
      academicCalendarName: acadName,
      academicTerms: terms,
      resolvedSchoolPageId: (json['resolved_school_page_id'] as String?)
          ?.trim(),
      resolvedAreaCount: (json['resolved_area_count'] as num?)?.toInt() ?? 0,
      isOfflineFallback: json['is_offline_fallback'] == true,
      isScopedOfflineDegraded: json['is_scoped_offline_degraded'] == true,
      calendarEvents: (json['calendar_events'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(CalendarEvent.fromJson)
          .toList(growable: false),
      schoolEvents: (json['school_events'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(SchoolCalendarEvent.fromJson)
          .toList(growable: false),
    );
  }

  final String countryCode;
  final int academicYear;
  final String defaultTimezone;
  final String? academicCalendarName;
  final List<ApplicableAcademicTermSummary> academicTerms;
  final String? resolvedSchoolPageId;
  final int resolvedAreaCount;
  final bool isOfflineFallback;
  final bool isScopedOfflineDegraded;
  final List<CalendarEvent> calendarEvents;
  final List<SchoolCalendarEvent> schoolEvents;

  ApplicableCalendarFeed withOfflineState({
    required bool isOfflineFallback,
    required bool isScopedOfflineDegraded,
  }) {
    return ApplicableCalendarFeed(
      countryCode: countryCode,
      academicYear: academicYear,
      defaultTimezone: defaultTimezone,
      academicCalendarName: academicCalendarName,
      academicTerms: academicTerms,
      resolvedSchoolPageId: resolvedSchoolPageId,
      resolvedAreaCount: resolvedAreaCount,
      isOfflineFallback: isOfflineFallback,
      isScopedOfflineDegraded: isScopedOfflineDegraded,
      calendarEvents: calendarEvents,
      schoolEvents: schoolEvents,
    );
  }

  Map<String, dynamic> toJson() => {
    'country_code': countryCode,
    'academic_year': academicYear,
    'default_timezone': defaultTimezone,
    'resolved_school_page_id': resolvedSchoolPageId,
    'resolved_area_count': resolvedAreaCount,
    if (academicCalendarName != null || academicTerms.isNotEmpty)
      'academic_calendar': {
        'name': academicCalendarName,
        'terms': academicTerms
            .map(
              (t) => {
                'id': t.id,
                'term_number': t.termNumber,
                'term_kind': t.termKind,
                'name': t.name,
                'starts_on': _formatDate(t.startsOn),
                'ends_on': _formatDate(t.endsOn),
                'is_break': t.isBreak,
              },
            )
            .toList(),
      },
    'calendar_events': calendarEvents.map((e) => e.toJson()).toList(),
    'school_events': schoolEvents
        .map(
          (se) => {
            'id': se.id,
            'school_page_id': se.schoolPageId,
            'title': se.title,
            'description': se.description,
            'event_category': se.eventCategory,
            'starts_at': se.startsAt.toUtc().toIso8601String(),
            'ends_at': se.endsAt.toUtc().toIso8601String(),
            'location': se.location,
            'status': se.status,
            'is_school_closure': se.isSchoolClosure,
            'affects_reopening': se.affectsReopening,
            'academic_year': se.academicYear,
          },
        )
        .toList(),
  };

  /// Resolves the next upcoming school reopening date from either a verified
  /// school-level `affectsReopening` event or the next instructional academic term.
  DateTime? nextReopeningDate(DateTime referenceDate) {
    final refDay = DateTime.utc(
      referenceDate.year,
      referenceDate.month,
      referenceDate.day,
    );
    final candidates = <DateTime>[];

    for (final se in schoolEvents) {
      if (se.status == 'published' &&
          (se.affectsReopening || se.eventCategory == 'term_opening')) {
        final d = DateTime.utc(
          se.startsAt.year,
          se.startsAt.month,
          se.startsAt.day,
        );
        if (!d.isBefore(refDay)) candidates.add(d);
      }
    }

    for (final term in academicTerms) {
      if (!term.isBreak && term.termKind == 'instructional') {
        final d = DateTime.utc(
          term.startsOn.year,
          term.startsOn.month,
          term.startsOn.day,
        );
        if (d.isAfter(refDay)) candidates.add(d);
      }
    }

    if (candidates.isEmpty) return null;
    candidates.sort();
    return candidates.first;
  }
}

Map<String, String> _toStringMap(dynamic raw) {
  if (raw is! Map) return const {};
  final out = <String, String>{};
  for (final entry in raw.entries) {
    final k = entry.key?.toString().trim();
    final v = entry.value?.toString().trim();
    if (k != null && k.isNotEmpty && v != null && v.isNotEmpty) {
      out[k] = v;
    }
  }
  return out;
}

DateTime? _parseDate(dynamic raw) {
  if (raw == null) return null;
  final str = raw.toString().trim();
  if (str.isEmpty) return null;
  return DateTime.tryParse(str);
}

String? _formatDate(DateTime? d) {
  if (d == null) return null;
  final y = d.year.toString().padLeft(4, '0');
  final m = d.month.toString().padLeft(2, '0');
  final day = d.day.toString().padLeft(2, '0');
  return '$y-$m-$day';
}
