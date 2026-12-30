import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../config/country_configuration.dart';
import '../../config/country_repository.dart';
import '../models/administrative_area.dart';
import '../models/administrative_area_level.dart';

/// Persistent key-value cache interface for geography lookups.
abstract class GeographyCacheStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> deleteByPrefix(String prefix);
}

class SecureGeographyCacheStore implements GeographyCacheStore {
  const SecureGeographyCacheStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) async {
    try {
      return await _storage.read(key: key);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String key, String value) async {
    try {
      await _storage.write(key: key, value: value);
    } catch (_) {
      // Cache writes are best-effort; network data remains authoritative.
    }
  }

  @override
  Future<void> deleteByPrefix(String prefix) async {
    try {
      final all = await _storage.readAll();
      for (final key in all.keys) {
        if (key.startsWith(prefix)) {
          await _storage.delete(key: key);
        }
      }
    } catch (_) {
      // Best-effort invalidation.
    }
  }
}

class InMemoryGeographyCacheStore implements GeographyCacheStore {
  final Map<String, String> _values = {};

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async {
    _values[key] = value;
  }

  @override
  Future<void> deleteByPrefix(String prefix) async {
    _values.removeWhere((key, _) => key.startsWith(prefix));
  }
}

class _MemoryEntry<T> {
  const _MemoryEntry(this.value, this.cachedAt);
  final T value;
  final DateTime cachedAt;
}

/// Reusable, country-independent repository wrapping LearnTZ administrative
/// geography RPCs with TTL caching and offline fallback.
class GeographyRepository {
  GeographyRepository(
    SupabaseClient supabase, {
    GeographyCacheStore? cacheStore,
    this.levelCacheTtl = const Duration(hours: 24),
    this.areaCacheTtl = const Duration(hours: 6),
    this.maxOfflineCacheAge = const Duration(days: 7),
  }) : _supabase = supabase,
       _cacheStore = cacheStore ?? const SecureGeographyCacheStore();

  /// Test-friendly constructor that avoids touching a real [SupabaseClient].
  GeographyRepository.forTesting({
    GeographyCacheStore? cacheStore,
    this.levelCacheTtl = const Duration(hours: 24),
    this.areaCacheTtl = const Duration(hours: 6),
    this.maxOfflineCacheAge = const Duration(days: 7),
  }) : _supabase = null,
       _cacheStore = cacheStore ?? InMemoryGeographyCacheStore();

  static const _cachePrefix = 'learntz_geo_v1:';

  final SupabaseClient? _supabase;
  final GeographyCacheStore _cacheStore;
  final Duration levelCacheTtl;
  final Duration areaCacheTtl;
  final Duration maxOfflineCacheAge;

  final Map<String, _MemoryEntry<List<AdministrativeAreaLevel>>> _levelsMem =
      {};
  final Map<String, _MemoryEntry<List<AdministrativeArea>>> _areasMem = {};

  Future<List<CountryConfiguration>> getSupportedCountries() async {
    final client = _supabase;
    if (client == null) return const [];
    return CountryRepository(client).listEnabled();
  }

  Future<List<AdministrativeAreaLevel>> getAdministrativeAreaLevels(
    String countryCode, {
    bool forceRefresh = false,
  }) async {
    final cc = countryCode.trim().toUpperCase();
    if (cc.isEmpty) return const [];
    final cacheKey = '${_cachePrefix}levels:$cc';

    if (!forceRefresh) {
      final mem = _levelsMem[cacheKey];
      if (mem != null &&
          DateTime.now().difference(mem.cachedAt) < levelCacheTtl) {
        return mem.value;
      }
    }

    try {
      final client = _supabase;
      if (client == null) {
        return (await _readCachedLevels(cacheKey)) ?? const [];
      }
      final response = await client.rpc(
        'get_administrative_area_levels',
        params: {'p_country_code': cc},
      );
      if (response is List) {
        final levels = response
            .map(
              (item) => AdministrativeAreaLevel.fromJson(
                Map<String, dynamic>.from(item as Map),
              ),
            )
            .toList()
          ..sort((a, b) => a.depth.compareTo(b.depth));
        _levelsMem[cacheKey] = _MemoryEntry(levels, DateTime.now());
        await _writeJsonCache(
          cacheKey,
          levels.map((e) => e.toJson()).toList(),
        );
        return levels;
      }
      return const [];
    } catch (_) {
      final cached = await _readCachedLevels(cacheKey);
      if (cached != null) return cached;
      rethrow;
    }
  }

  Future<List<AdministrativeArea>> getAdministrativeAreas({
    required String countryCode,
    String? levelCode,
    String? parentId,
    bool forceRefresh = false,
  }) async {
    final cc = countryCode.trim().toUpperCase();
    if (cc.isEmpty) return const [];
    final level = levelCode?.trim().toLowerCase();
    final parent = parentId?.trim();
    final cacheKey =
        '${_cachePrefix}areas:$cc:${level ?? '*'}:${parent ?? 'root'}';

    if (!forceRefresh) {
      final mem = _areasMem[cacheKey];
      if (mem != null &&
          DateTime.now().difference(mem.cachedAt) < areaCacheTtl) {
        return mem.value;
      }
    }

    try {
      final client = _supabase;
      if (client == null) {
        return await _readCachedAreas(cacheKey) ?? const [];
      }
      final response = await client.rpc(
        'get_administrative_areas',
        params: {
          'p_country_code': cc,
          'p_level_code': ?level,
          'p_parent_id': ?parent,
        },
      );
      if (response is List) {
        final areas = response
            .map(
              (item) => AdministrativeArea.fromJson(
                Map<String, dynamic>.from(item as Map),
              ),
            )
            .toList();
        _areasMem[cacheKey] = _MemoryEntry(areas, DateTime.now());
        await _writeJsonCache(
          cacheKey,
          areas.map((e) => e.toJson()).toList(),
        );
        return areas;
      }
      return const [];
    } catch (_) {
      final cached = await _readCachedAreas(cacheKey);
      if (cached != null) return cached;
      rethrow;
    }
  }

  Future<List<AdministrativeArea>> searchAdministrativeAreas({
    required String countryCode,
    required String query,
    String? levelCode,
    String? parentId,
    int limit = 50,
  }) async {
    final cc = countryCode.trim().toUpperCase();
    if (cc.isEmpty) return const [];
    final level = levelCode?.trim().toLowerCase();
    final parent = parentId?.trim();
    final client = _supabase;
    if (client == null) return const [];
    try {
      final response = await client.rpc(
        'search_administrative_areas',
        params: {
          'p_country_code': cc,
          'p_query': query.trim(),
          'p_level_code': ?level,
          'p_parent_id': ?parent,
          'p_limit': limit,
        },
      );
      if (response is List) {
        return response
            .map(
              (item) => AdministrativeArea.fromJson(
                Map<String, dynamic>.from(item as Map),
              ),
            )
            .toList();
      }
      return const [];
    } catch (_) {
      // Fallback to cached areas when offline.
      final cacheKey =
          '${_cachePrefix}areas:$cc:${level ?? '*'}:${parent ?? 'root'}';
      final cached = await _readCachedAreas(cacheKey);
      if (cached == null) rethrow;
      final q = query.trim().toLowerCase();
      if (q.isEmpty) return cached.take(limit).toList();
      return cached
          .where(
            (area) =>
                area.name.toLowerCase().contains(q) ||
                (area.nameEn?.toLowerCase().contains(q) ?? false) ||
                (area.nameSw?.toLowerCase().contains(q) ?? false) ||
                area.code.toLowerCase().contains(q),
          )
          .take(limit)
          .toList();
    }
  }

  Future<List<AdministrativeArea>> resolveAdministrativeChain(
    String areaId,
  ) async {
    final client = _supabase;
    if (client == null) return const [];
    final response = await client.rpc(
      'resolve_administrative_area_chain',
      params: {'p_area_id': areaId},
    );
    if (response is List) {
      return response
          .map(
            (item) => AdministrativeArea.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList();
    }
    return const [];
  }

  Future<String> reportMissingLocality({
    required String countryCode,
    required String parentAreaId,
    required String suggestedLevelCode,
    required String suggestedName,
    String? notes,
  }) async {
    final client = _supabase;
    if (client == null) {
      throw StateError('Geography backend is unavailable.');
    }
    final result = await client.rpc(
      'report_missing_administrative_locality',
      params: {
        'p_country_code': countryCode.trim().toUpperCase(),
        'p_parent_area_id': parentAreaId,
        'p_suggested_level_code': suggestedLevelCode.trim().toLowerCase(),
        'p_suggested_name': suggestedName.trim(),
        'p_notes': ?notes?.trim(),
      },
    );
    return result.toString();
  }

  Future<void> setParentAdministrativeArea({
    required String? administrativeAreaId,
    String? localityName,
  }) async {
    final client = _supabase;
    if (client == null) return;
    await client.rpc(
      'set_parent_administrative_area',
      params: {
        'p_administrative_area_id': administrativeAreaId,
        'p_locality_name': localityName?.trim(),
      },
    );
  }

  Future<void> setSchoolApplicationAdministrativeArea({
    required String applicationId,
    required String? administrativeAreaId,
  }) async {
    final client = _supabase;
    if (client == null) return;
    await client.rpc(
      'set_school_application_administrative_area',
      params: {
        'p_application_id': applicationId,
        'p_administrative_area_id': administrativeAreaId,
      },
    );
  }

  Future<void> setOrganizationAdministrativeArea({
    required String organizationId,
    required String? administrativeAreaId,
    String? physicalAddress,
    String? localityName,
  }) async {
    final client = _supabase;
    if (client == null) return;
    await client.rpc(
      'set_organization_administrative_area',
      params: {
        'p_organization_id': organizationId,
        'p_administrative_area_id': administrativeAreaId,
        'p_physical_address': ?physicalAddress?.trim(),
        'p_locality_name': localityName?.trim(),
      },
    );
  }

  Future<void> invalidateCache([String? countryCode]) async {
    if (countryCode == null) {
      _levelsMem.clear();
      _areasMem.clear();
      await _cacheStore.deleteByPrefix(_cachePrefix);
      return;
    }
    final cc = countryCode.trim().toUpperCase();
    _levelsMem.removeWhere((k, _) => k.contains(':$cc'));
    _areasMem.removeWhere((k, _) => k.contains(':$cc:'));
    await _cacheStore.deleteByPrefix('${_cachePrefix}levels:$cc');
    await _cacheStore.deleteByPrefix('${_cachePrefix}areas:$cc:');
  }

  Future<void> _writeJsonCache(String key, List<Map<String, dynamic>> items) =>
      _cacheStore.write(
        key,
        jsonEncode({
          'cached_at': DateTime.now().toIso8601String(),
          'items': items,
        }),
      );

  bool _isFreshPersistentEntry(Map<String, dynamic> decoded) {
    final rawTs = decoded['cached_at'] as String?;
    if (rawTs == null) return false;
    final parsed = DateTime.tryParse(rawTs);
    if (parsed == null) return false;
    return DateTime.now().difference(parsed) <= maxOfflineCacheAge;
  }

  Future<List<AdministrativeAreaLevel>?> _readCachedLevels(String key) async {
    final raw = await _cacheStore.read(key);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      if (!_isFreshPersistentEntry(decoded)) return null;
      final items = decoded['items'] as List<dynamic>? ?? const [];
      return items
          .map(
            (item) => AdministrativeAreaLevel.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList()
        ..sort((a, b) => a.depth.compareTo(b.depth));
    } catch (_) {
      return null;
    }
  }

  Future<List<AdministrativeArea>?> _readCachedAreas(String key) async {
    final raw = await _cacheStore.read(key);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      if (!_isFreshPersistentEntry(decoded)) return null;
      final items = decoded['items'] as List<dynamic>? ?? const [];
      return items
          .map(
            (item) => AdministrativeArea.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList();
    } catch (_) {
      return null;
    }
  }
}
