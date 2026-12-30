import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'calendar_models.dart';

/// Persisted per-country calendar cache snapshot keyed by
/// `calendar_cache_v1:<country_code>:<academic_year>` so switching countries
/// never mixes stale events across country boundaries.
class CachedCountryCalendar {
  const CachedCountryCalendar({
    required this.countryCode,
    required this.academicYear,
    required this.defaultTimezone,
    required this.syncVersion,
    required this.events,
    required this.cachedAtUtc,
  });

  factory CachedCountryCalendar.fromJson(Map<String, dynamic> json) {
    final rawEvents = (json['events'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(CalendarEvent.fromJson)
        .toList(growable: false);
    return CachedCountryCalendar(
      countryCode: (json['country_code'] as String? ?? '').trim().toUpperCase(),
      academicYear: (json['academic_year'] as num?)?.toInt() ?? 0,
      defaultTimezone:
          (json['default_timezone'] as String? ?? 'Africa/Dar_es_Salaam')
              .trim(),
      syncVersion: (json['sync_version'] as num?)?.toInt() ?? 0,
      events: rawEvents,
      cachedAtUtc:
          DateTime.tryParse(json['cached_at_utc'] as String? ?? '')?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }

  final String countryCode;
  final int academicYear;
  final String defaultTimezone;
  final int syncVersion;
  final List<CalendarEvent> events;
  final DateTime cachedAtUtc;

  CachedCountryCalendar mergeDelta(
    CalendarSyncPayload delta, {
    DateTime? nowUtc,
  }) {
    final targetCountry = countryCode.trim().toUpperCase();
    final byId = <String, CalendarEvent>{for (final e in events) e.id: e};

    for (final incoming in delta.events) {
      if (incoming.countryCode.trim().toUpperCase() != targetCountry) {
        continue;
      }
      if (incoming.isActivePublished) {
        byId[incoming.id] = incoming;
      } else {
        byId.remove(incoming.id);
      }
    }

    final merged = byId.values.toList()
      ..sort((a, b) {
        final cmp = a.startsOn.compareTo(b.startsOn);
        return cmp != 0 ? cmp : a.canonicalCode.compareTo(b.canonicalCode);
      });

    return CachedCountryCalendar(
      countryCode: targetCountry,
      academicYear: academicYear,
      defaultTimezone: delta.defaultTimezone,
      syncVersion: delta.maxSyncVersion > syncVersion
          ? delta.maxSyncVersion
          : syncVersion,
      events: merged,
      cachedAtUtc: (nowUtc ?? DateTime.now()).toUtc(),
    );
  }

  Map<String, dynamic> toJson() => {
    'country_code': countryCode,
    'academic_year': academicYear,
    'default_timezone': defaultTimezone,
    'sync_version': syncVersion,
    'events': events.map((e) => e.toJson()).toList(),
    'cached_at_utc': cachedAtUtc.toIso8601String(),
  };
}

abstract class CalendarCacheStore {
  Future<CachedCountryCalendar?> read({
    required String countryCode,
    required int academicYear,
  });

  Future<void> write(CachedCountryCalendar snapshot);

  Future<void> clear({required String countryCode, required int academicYear});

  Future<ApplicableCalendarFeed?> readScopedFeed(String scopeKey) async => null;

  Future<void> writeScopedFeed(
    String scopeKey,
    ApplicableCalendarFeed feed,
  ) async {}
}

class InMemoryCalendarCacheStore implements CalendarCacheStore {
  final Map<String, CachedCountryCalendar> _entries = {};
  final Map<String, ApplicableCalendarFeed> _scopedFeeds = {};

  String _key(String countryCode, int academicYear) =>
      'calendar_cache_v1:${countryCode.trim().toUpperCase()}:$academicYear';

  @override
  Future<CachedCountryCalendar?> read({
    required String countryCode,
    required int academicYear,
  }) async => _entries[_key(countryCode, academicYear)];

  @override
  Future<void> write(CachedCountryCalendar snapshot) async {
    _entries[_key(snapshot.countryCode, snapshot.academicYear)] = snapshot;
  }

  @override
  Future<void> clear({
    required String countryCode,
    required int academicYear,
  }) async {
    _entries.remove(_key(countryCode, academicYear));
  }

  @override
  Future<ApplicableCalendarFeed?> readScopedFeed(String scopeKey) async =>
      _scopedFeeds[scopeKey];

  @override
  Future<void> writeScopedFeed(
    String scopeKey,
    ApplicableCalendarFeed feed,
  ) async {
    _scopedFeeds[scopeKey] = feed;
  }
}

class SecureCalendarCacheStore implements CalendarCacheStore {
  SecureCalendarCacheStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  String _key(String countryCode, int academicYear) =>
      'calendar_cache_v1:${countryCode.trim().toUpperCase()}:$academicYear';

  @override
  Future<CachedCountryCalendar?> read({
    required String countryCode,
    required int academicYear,
  }) async {
    try {
      final raw = await _storage.read(key: _key(countryCode, academicYear));
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      return CachedCountryCalendar.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(CachedCountryCalendar snapshot) async {
    try {
      await _storage.write(
        key: _key(snapshot.countryCode, snapshot.academicYear),
        value: jsonEncode(snapshot.toJson()),
      );
    } catch (_) {
      // Cache write errors must never block calendar display.
    }
  }

  @override
  Future<void> clear({
    required String countryCode,
    required int academicYear,
  }) async {
    try {
      await _storage.delete(key: _key(countryCode, academicYear));
    } catch (_) {
      // Ignore storage cleanup errors.
    }
  }

  @override
  Future<ApplicableCalendarFeed?> readScopedFeed(String scopeKey) async {
    try {
      final raw = await _storage.read(key: 'calendar_scoped_v1:$scopeKey');
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      return ApplicableCalendarFeed.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> writeScopedFeed(
    String scopeKey,
    ApplicableCalendarFeed feed,
  ) async {
    try {
      await _storage.write(
        key: 'calendar_scoped_v1:$scopeKey',
        value: jsonEncode(feed.toJson()),
      );
    } catch (_) {
      // Ignore storage write errors.
    }
  }
}

class CalendarRepository {
  CalendarRepository(this._client, {CalendarCacheStore? cacheStore})
    : _cacheStore = cacheStore ?? SecureCalendarCacheStore();

  final SupabaseClient _client;
  final CalendarCacheStore _cacheStore;

  /// Incremental delta sync with country-isolated offline fallback.
  Future<CachedCountryCalendar> syncCountryCalendar({
    required String countryCode,
    required int academicYear,
  }) async {
    final normalizedCountry = countryCode.trim().toUpperCase();
    final existing = await _cacheStore.read(
      countryCode: normalizedCountry,
      academicYear: academicYear,
    );
    final sinceVersion = existing?.syncVersion ?? 0;

    try {
      final raw = await _client.rpc<Map<String, dynamic>>(
        'sync_country_calendar_v1',
        params: {
          'p_country_code': normalizedCountry,
          'p_since_sync_version': sinceVersion,
          'p_academic_year': academicYear,
        },
      );
      final delta = CalendarSyncPayload.fromJson(raw);
      final base =
          existing ??
          CachedCountryCalendar(
            countryCode: normalizedCountry,
            academicYear: academicYear,
            defaultTimezone: delta.defaultTimezone,
            syncVersion: 0,
            events: const [],
            cachedAtUtc: DateTime.now().toUtc(),
          );
      final merged = base.mergeDelta(delta);
      await _cacheStore.write(merged);
      return merged;
    } catch (_) {
      if (existing != null) {
        return existing;
      }
      rethrow;
    }
  }

  static String buildScopedCacheKey({
    required String countryCode,
    required int academicYear,
    String? schoolPageId,
    String? administrativeAreaId,
    String? learnerId,
  }) {
    final c = countryCode.trim().toUpperCase();
    return '$c:$academicYear:${schoolPageId ?? '-'}:${administrativeAreaId ?? '-'}:${learnerId ?? '-'}';
  }

  /// Applicable calendar feed for learners and parents (merges national,
  /// regional ancestor areas, academic terms, and school events), falling back
  /// to the scoped cache first and then the country-isolated national cache
  /// (with `isScopedOfflineDegraded: true` when regional/school context cannot
  /// be resolved offline).
  Future<ApplicableCalendarFeed> getApplicableCalendarFeed({
    required String countryCode,
    required int academicYear,
    String? schoolPageId,
    String? administrativeAreaId,
    String? learnerId,
    String? sessionToken,
  }) async {
    final normalizedCountry = countryCode.trim().toUpperCase();
    final isScoped =
        (schoolPageId != null && schoolPageId.isNotEmpty) ||
        (administrativeAreaId != null && administrativeAreaId.isNotEmpty) ||
        (learnerId != null && learnerId.isNotEmpty);
    final scopeKey = buildScopedCacheKey(
      countryCode: normalizedCountry,
      academicYear: academicYear,
      schoolPageId: schoolPageId,
      administrativeAreaId: administrativeAreaId,
      learnerId: learnerId,
    );

    try {
      final raw = await _client.rpc<Map<String, dynamic>>(
        'get_applicable_calendar_feed_v1',
        params: {
          'p_country_code': normalizedCountry,
          'p_academic_year': academicYear,
          'p_school_page_id': schoolPageId,
          'p_administrative_area_id': administrativeAreaId,
          'p_learner_id': learnerId,
          'p_session_token': sessionToken,
        },
      );
      final feed = ApplicableCalendarFeed.fromJson(raw);
      if (!isScoped) {
        await _cacheStore.write(
          CachedCountryCalendar(
            countryCode: normalizedCountry,
            academicYear: academicYear,
            defaultTimezone: feed.defaultTimezone,
            syncVersion: feed.calendarEvents.fold<int>(
              0,
              (maxV, e) => e.syncVersion > maxV ? e.syncVersion : maxV,
            ),
            events: feed.calendarEvents,
            cachedAtUtc: DateTime.now().toUtc(),
          ),
        );
      } else {
        await _cacheStore.writeScopedFeed(scopeKey, feed);
      }
      return feed;
    } catch (_) {
      if (isScoped) {
        final scopedCached = await _cacheStore.readScopedFeed(scopeKey);
        if (scopedCached != null) {
          return scopedCached.withOfflineState(
            isOfflineFallback: true,
            isScopedOfflineDegraded: false,
          );
        }
      }
      final cached = await _cacheStore.read(
        countryCode: normalizedCountry,
        academicYear: academicYear,
      );
      if (cached != null) {
        return ApplicableCalendarFeed(
          countryCode: cached.countryCode,
          academicYear: cached.academicYear,
          defaultTimezone: cached.defaultTimezone,
          calendarEvents: cached.events,
          schoolEvents: const [],
          isOfflineFallback: true,
          isScopedOfflineDegraded: isScoped,
        );
      }
      rethrow;
    }
  }

  // ---------------------------------------------------------------------------
  // Admin Calendar Coverage, Sources, Imports & Lifecycle RPCs (MFA-protected)
  // ---------------------------------------------------------------------------

  Future<CalendarCoverageReport> getCoverageReport({
    required int academicYear,
    String? countryCode,
  }) async {
    final raw = await _client.rpc<Map<String, dynamic>>(
      'get_admin_calendar_coverage_report_v1',
      params: {
        'p_academic_year': academicYear,
        'p_country_code': countryCode?.trim().toUpperCase(),
      },
    );
    return CalendarCoverageReport.fromJson(raw);
  }

  Future<AdminCalendarWorkspace> getAdminWorkspace({
    required String countryCode,
    required int academicYear,
  }) async {
    final raw = await _client.rpc<Map<String, dynamic>>(
      'admin_get_calendar_workspace_v1',
      params: {
        'p_country_code': countryCode.trim().toUpperCase(),
        'p_academic_year': academicYear,
      },
    );
    return AdminCalendarWorkspace.fromJson(raw);
  }

  Future<String> registerCalendarSource({
    required String countryCode,
    required int sourceTier,
    required String sourceType,
    required String issuingAuthority,
    required String documentTitle,
    String? referenceNumber,
    String? publishedOnIso,
    String? effectiveOnIso,
    String? sourceUrl,
    String? storageObjectPath,
    String? sha256Checksum,
  }) async {
    return await _client.rpc<String>(
      'admin_register_calendar_source_v1',
      params: {
        'p_country_code': countryCode.trim().toUpperCase(),
        'p_source_tier': sourceTier,
        'p_source_type': sourceType,
        'p_issuing_authority': issuingAuthority,
        'p_document_title': documentTitle,
        'p_reference_number': referenceNumber,
        'p_published_on': publishedOnIso,
        'p_effective_on': effectiveOnIso,
        'p_source_url': sourceUrl,
        'p_storage_object_path': storageObjectPath,
        'p_sha256_checksum': sha256Checksum,
      },
    );
  }

  Future<Map<String, dynamic>> verifyCalendarSource({
    required String sourceId,
    required bool approved,
    String? note,
  }) async {
    return await _client.rpc<Map<String, dynamic>>(
      'admin_verify_calendar_source_v1',
      params: {
        'p_source_id': sourceId,
        'p_approved': approved,
        'p_note': note,
      },
    );
  }

  Future<Map<String, dynamic>> attachEventSource({
    required String eventId,
    required String sourceId,
    String evidenceRole = 'corroborating',
    String? note,
  }) async {
    return await _client.rpc<Map<String, dynamic>>(
      'admin_attach_calendar_event_source_v1',
      params: {
        'p_event_id': eventId,
        'p_source_id': sourceId,
        'p_evidence_role': evidenceRole,
        'p_note': note,
      },
    );
  }

  Future<CalendarImportBatchResult> importCalendarBatch({
    required String countryCode,
    required String idempotencyKey,
    required String format,
    required List<Map<String, dynamic>> records,
    String? sourceId,
    String? fileName,
    int? fileSizeBytes,
  }) async {
    final raw = await _client.rpc<Map<String, dynamic>>(
      'admin_import_calendar_batch_v1',
      params: {
        'p_country_code': countryCode.trim().toUpperCase(),
        'p_idempotency_key': idempotencyKey,
        'p_format': format,
        'p_records': records,
        'p_source_id': sourceId,
        'p_file_name': fileName,
        'p_file_size_bytes': fileSizeBytes,
      },
    );
    return CalendarImportBatchResult.fromJson(raw);
  }

  Future<({String storageObjectPath, String sha256Checksum})>
  uploadCalendarSourceDocument({
    required String countryCode,
    required String extension,
    required Uint8List bytes,
  }) async {
    final normalizedCountry = countryCode.trim().toUpperCase();
    final ext = extension.trim().toLowerCase();
    final uid =
        _client.auth.currentUser?.id ?? '00000000-0000-0000-0000-000000000000';
    final docId = _generateUuidV4();
    final path = '$normalizedCountry/$uid/$docId.$ext';
    final checksum = sha256.convert(bytes).toString();
    final contentType = switch (ext) {
      'pdf' => 'application/pdf',
      'csv' => 'text/csv',
      _ => 'application/json',
    };

    await _client.storage
        .from('calendar-source-documents')
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: contentType, upsert: false),
        );

    return (storageObjectPath: path, sha256Checksum: checksum);
  }

  Future<Map<String, dynamic>> cancelImportBatch({
    required String batchId,
    String? reason,
  }) async {
    return await _client.rpc<Map<String, dynamic>>(
      'admin_cancel_calendar_import_batch_v1',
      params: {'p_batch_id': batchId, 'p_reason': reason},
    );
  }

  static String _generateUuidV4() {
    final rnd = Random.secure();
    final bytes = List<int>.generate(16, (_) => rnd.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    String hex(int b) => b.toRadixString(16).padLeft(2, '0');
    final h = bytes.map(hex).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20, 32)}';
  }

  Future<Map<String, dynamic>> resolveImportConflict({
    required String conflictId,
    required String resolution,
    String? note,
    String? newCanonicalCode,
  }) async {
    return await _client.rpc<Map<String, dynamic>>(
      'admin_resolve_calendar_import_conflict_v1',
      params: {
        'p_conflict_id': conflictId,
        'p_resolution': resolution,
        'p_note': note,
        'p_new_canonical_code': newCanonicalCode,
      },
    );
  }

  Future<Map<String, dynamic>> transitionCalendarEvent({
    required String eventId,
    required String action,
    String? reason,
    String? startsOnIso,
    String? endsOnIso,
    String? dateCertainty,
  }) async {
    return await _client.rpc<Map<String, dynamic>>(
      'admin_transition_calendar_event_v1',
      params: {
        'p_event_id': eventId,
        'p_action': action,
        'p_reason': reason,
        'p_starts_on': startsOnIso,
        'p_ends_on': endsOnIso,
        'p_date_certainty': dateCertainty,
      },
    );
  }

  // ---------------------------------------------------------------------------
  // School Manager Event RPCs (Server-enforced school_page_id authorization)
  // ---------------------------------------------------------------------------

  Future<List<SchoolCalendarEvent>> listSchoolEvents({
    required String schoolPageId,
    bool includeUnpublished = false,
  }) async {
    final rows = await _client.rpc<List<dynamic>>(
      'list_school_page_events_v1',
      params: {
        'p_school_page_id': schoolPageId,
        'p_include_unpublished': includeUnpublished,
      },
    );
    return rows
        .whereType<Map<String, dynamic>>()
        .map(SchoolCalendarEvent.fromJson)
        .toList(growable: false);
  }

  Future<SchoolCalendarEvent> createSchoolEvent({
    required String schoolPageId,
    required String title,
    required String eventCategory,
    required DateTime startsAt,
    required DateTime endsAt,
    String description = '',
    String? location,
    bool isSchoolClosure = false,
    bool affectsReopening = false,
    bool publishImmediately = false,
  }) async {
    final raw = await _client.rpc<Map<String, dynamic>>(
      'manage_create_school_event_v1',
      params: {
        'p_school_page_id': schoolPageId,
        'p_title': title,
        'p_event_category': eventCategory,
        'p_starts_at': startsAt.toUtc().toIso8601String(),
        'p_ends_at': endsAt.toUtc().toIso8601String(),
        'p_description': description,
        'p_location': location,
        'p_is_school_closure': isSchoolClosure,
        'p_affects_reopening': affectsReopening,
        'p_publish_immediately': publishImmediately,
      },
    );
    return SchoolCalendarEvent.fromJson(raw);
  }

  Future<SchoolCalendarEvent> updateSchoolEvent({
    required String schoolEventId,
    required String title,
    required String eventCategory,
    required DateTime startsAt,
    required DateTime endsAt,
    String description = '',
    String? location,
    bool isSchoolClosure = false,
    bool affectsReopening = false,
    String? reason,
  }) async {
    final raw = await _client.rpc<Map<String, dynamic>>(
      'manage_update_school_event_v1',
      params: {
        'p_school_event_id': schoolEventId,
        'p_title': title,
        'p_event_category': eventCategory,
        'p_starts_at': startsAt.toUtc().toIso8601String(),
        'p_ends_at': endsAt.toUtc().toIso8601String(),
        'p_description': description,
        'p_location': location,
        'p_is_school_closure': isSchoolClosure,
        'p_affects_reopening': affectsReopening,
        'p_reason': reason,
      },
    );
    return SchoolCalendarEvent.fromJson(raw);
  }

  Future<SchoolCalendarEvent> transitionSchoolEvent({
    required String schoolEventId,
    required String action,
    String? reason,
  }) async {
    final raw = await _client.rpc<Map<String, dynamic>>(
      'manage_transition_school_event_v1',
      params: {
        'p_school_event_id': schoolEventId,
        'p_action': action,
        'p_reason': reason,
      },
    );
    return SchoolCalendarEvent.fromJson(raw);
  }
}
