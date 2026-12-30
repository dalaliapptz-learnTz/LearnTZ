/// Client-side CSV and JSON parser & preflight validator for Phase 2 calendar imports.
///
/// Validates structure, required fields, date ordering, remembrance tone rules,
/// and within-file duplicates before staging via `admin_import_calendar_batch_v1`.
library;

import 'dart:convert';

class ParsedCalendarImportRow {
  const ParsedCalendarImportRow({
    required this.rowNumber,
    required this.normalizedRecord,
    required this.canonicalCode,
    required this.nameEn,
    required this.startsOn,
    required this.endsOn,
    required this.classification,
    required this.errors,
    required this.isWithinFileDuplicate,
  });

  final int rowNumber;
  final Map<String, dynamic> normalizedRecord;
  final String canonicalCode;
  final String nameEn;
  final String startsOn;
  final String endsOn;
  final String classification;
  final List<String> errors;
  final bool isWithinFileDuplicate;

  bool get isValid => errors.isEmpty && !isWithinFileDuplicate;
}

class CalendarImportParsePreview {
  const CalendarImportParsePreview({
    required this.format,
    required this.rows,
    this.fatalError,
  });

  final String format;
  final List<ParsedCalendarImportRow> rows;
  final String? fatalError;

  int get totalCount => rows.length;
  int get validCount => rows.where((r) => r.isValid).length;
  int get invalidCount => rows.where((r) => r.errors.isNotEmpty).length;
  int get duplicateCount =>
      rows.where((r) => r.errors.isEmpty && r.isWithinFileDuplicate).length;

  List<Map<String, dynamic>> get allNormalizedRecords =>
      rows.map((r) => r.normalizedRecord).toList(growable: false);
}

const Set<String> _validClassifications = {
  'school_holiday',
  'school_term_milestone',
  'exam_period',
  'public_holiday',
  'observed_public_holiday',
  'national_holiday',
  'national_commemoration',
  'religious_holiday',
  'religious_observance',
  'cultural_observance',
  'international_observance',
  'emergency_closure',
};

const Set<String> _validClosurePolicies = {
  'none',
  'national_verified_closure',
  'regional_verified_closure',
  'school_discretion',
  'full_school_holiday',
};

const Set<String> _validDateCertainties = {
  'estimated_lunar',
  'provisional',
  'confirmed',
};

CalendarImportParsePreview parseCalendarImportContent({
  required String rawContent,
  required String format,
  required String expectedCountryCode,
  int maxBytes = 5 * 1024 * 1024,
}) {
  final normalizedFormat = format.trim().toLowerCase();
  final targetCountry = expectedCountryCode.trim().toUpperCase();
  final byteLength = utf8.encode(rawContent).length;

  if (byteLength == 0 || rawContent.trim().isEmpty) {
    return CalendarImportParsePreview(
      format: normalizedFormat,
      rows: const [],
      fatalError: 'Import content is empty.',
    );
  }
  if (byteLength > maxBytes) {
    return CalendarImportParsePreview(
      format: normalizedFormat,
      rows: const [],
      fatalError: 'Import file exceeds 5 MB maximum size.',
    );
  }

  List<Map<String, dynamic>> rawMaps;
  if (normalizedFormat == 'json') {
    try {
      final decoded = jsonDecode(rawContent);
      if (decoded is List) {
        rawMaps = decoded
            .map(
              (item) => item is Map
                  ? Map<String, dynamic>.from(item)
                  : <String, dynamic>{'_invalid': item},
            )
            .toList();
      } else if (decoded is Map && decoded['events'] is List) {
        rawMaps = (decoded['events'] as List)
            .map(
              (item) => item is Map
                  ? Map<String, dynamic>.from(item)
                  : <String, dynamic>{'_invalid': item},
            )
            .toList();
      } else {
        return const CalendarImportParsePreview(
          format: 'json',
          rows: [],
          fatalError:
              'JSON must be an array of event objects or {"events": [...]}.',
        );
      }
    } catch (e) {
      return CalendarImportParsePreview(
        format: 'json',
        rows: const [],
        fatalError: 'Malformed JSON: $e',
      );
    }
  } else if (normalizedFormat == 'csv') {
    final csvRows = _parseCsvLines(rawContent);
    if (csvRows.length < 2) {
      return const CalendarImportParsePreview(
        format: 'csv',
        rows: [],
        fatalError: 'CSV must include a header row and at least one data row.',
      );
    }
    final headers = csvRows.first
        .map((h) => h.trim().toLowerCase())
        .toList(growable: false);
    rawMaps = [];
    for (var i = 1; i < csvRows.length; i++) {
      final cells = csvRows[i];
      if (cells.every((c) => c.trim().isEmpty)) continue;
      final map = <String, dynamic>{};
      for (var c = 0; c < headers.length && c < cells.length; c++) {
        final key = headers[c];
        if (key.isEmpty) continue;
        final val = cells[c].trim();
        if (val.isEmpty) continue;
        if (key == 'is_public_holiday' || key == 'is_movable') {
          map[key] = val.toLowerCase() == 'true' || val == '1' || val.toLowerCase() == 'yes';
        } else if (key == 'academic_year') {
          map[key] = int.tryParse(val) ?? val;
        } else {
          map[key] = val;
        }
      }
      rawMaps.add(map);
    }
  } else {
    return CalendarImportParsePreview(
      format: normalizedFormat,
      rows: const [],
      fatalError: 'Unsupported import format: $format',
    );
  }

  if (rawMaps.isEmpty) {
    return CalendarImportParsePreview(
      format: normalizedFormat,
      rows: const [],
      fatalError: 'No event records found.',
    );
  }
  if (rawMaps.length > 500) {
    return CalendarImportParsePreview(
      format: normalizedFormat,
      rows: const [],
      fatalError: 'Batch exceeds maximum of 500 records.',
    );
  }

  final seenCodes = <String>{};
  final seenNameDates = <String>{};
  final parsedRows = <ParsedCalendarImportRow>[];
  final codeRegex = RegExp(r'^[A-Z0-9][A-Z0-9_-]{2,80}$');

  for (var i = 0; i < rawMaps.length; i++) {
    final rec = Map<String, dynamic>.from(rawMaps[i]);
    final errors = <String>[];

    if (rec.containsKey('_invalid')) {
      parsedRows.add(
        ParsedCalendarImportRow(
          rowNumber: i + 1,
          normalizedRecord: rec,
          canonicalCode: '',
          nameEn: '',
          startsOn: '',
          endsOn: '',
          classification: '',
          errors: const ['Record is not a valid object.'],
          isWithinFileDuplicate: false,
        ),
      );
      continue;
    }

    final recCountry = (rec['country_code']?.toString() ?? targetCountry)
        .trim()
        .toUpperCase();
    rec['country_code'] = recCountry;
    if (recCountry != targetCountry) {
      errors.add(
        'country_code ($recCountry) does not match selected country ($targetCountry).',
      );
    }

    final code = (rec['canonical_code']?.toString() ?? '').trim().toUpperCase();
    rec['canonical_code'] = code;
    if (!codeRegex.hasMatch(code)) {
      errors.add('Invalid or missing canonical_code.');
    }

    String nameEn = '';
    if (rec['names'] is Map) {
      final namesMap = Map<String, dynamic>.from(rec['names'] as Map);
      nameEn = (namesMap['en']?.toString() ?? '').trim();
    } else {
      nameEn = (rec['name_en']?.toString() ?? '').trim();
      final nameSw = (rec['name_sw']?.toString() ?? '').trim();
      if (nameEn.isNotEmpty) {
        rec['names'] = {
          'en': nameEn,
          if (nameSw.isNotEmpty) 'sw': nameSw,
        };
      }
    }
    if (nameEn.length < 2) {
      errors.add('Missing English event name (name_en or names.en).');
    }

    final startsStr = (rec['starts_on']?.toString() ?? '').trim();
    final endsStr = (rec['ends_on']?.toString() ?? startsStr).trim();
    rec['ends_on'] = endsStr;
    final startsDate = DateTime.tryParse(startsStr);
    final endsDate = DateTime.tryParse(endsStr);
    if (startsDate == null || endsDate == null || endsDate.isBefore(startsDate)) {
      errors.add('Invalid starts_on / ends_on ISO date range.');
    } else if (rec['academic_year'] == null) {
      rec['academic_year'] = startsDate.year;
    }

    String primaryCls = '';
    if (rec['classifications'] is List && (rec['classifications'] as List).isNotEmpty) {
      final clsList = (rec['classifications'] as List)
          .whereType<Map>()
          .map((m) => Map<String, dynamic>.from(m))
          .toList();
      if (clsList.isEmpty) {
        errors.add('classifications must contain objects.');
      } else {
        primaryCls = (clsList.first['classification']?.toString() ?? '').trim();
        for (final c in clsList) {
          final cName = (c['classification']?.toString() ?? '').trim();
          if (!_validClassifications.contains(cName)) {
            errors.add('Unsupported classification: $cName.');
          }
          if (c['national_subcategory'] == 'remembrance_day' &&
              c['tone_profile'] != null &&
              c['tone_profile'] != 'solemn_remembrance') {
            errors.add('remembrance_day requires tone_profile=solemn_remembrance.');
          }
        }
      }
    } else {
      primaryCls = (rec['classification']?.toString() ?? '').trim();
      final subcat = (rec['national_subcategory']?.toString() ?? '').trim();
      final tone = (rec['tone_profile']?.toString() ?? '').trim();
      if (!_validClassifications.contains(primaryCls)) {
        errors.add('Invalid or missing classification.');
      } else {
        if (subcat == 'remembrance_day' &&
            tone.isNotEmpty &&
            tone != 'solemn_remembrance') {
          errors.add('remembrance_day requires tone_profile=solemn_remembrance.');
        }
        rec['classifications'] = [
          {
            'classification': primaryCls,
            if (subcat.isNotEmpty) 'national_subcategory': subcat,
            'is_primary': true,
            'tone_profile': subcat == 'remembrance_day'
                ? 'solemn_remembrance'
                : (tone.isNotEmpty ? tone : 'standard'),
          },
        ];
      }
    }

    final closure = (rec['school_closure_policy']?.toString() ?? 'none').trim();
    rec['school_closure_policy'] = closure;
    if (!_validClosurePolicies.contains(closure)) {
      errors.add('Invalid school_closure_policy: $closure.');
    }

    final certainty = (rec['date_certainty']?.toString() ?? 'provisional').trim();
    rec['date_certainty'] = certainty;
    if (!_validDateCertainties.contains(certainty)) {
      errors.add('Invalid date_certainty: $certainty.');
    }

    var isDup = false;
    if (errors.isEmpty) {
      final nameDateKey = '${nameEn.toLowerCase()}|$startsStr';
      if (seenCodes.contains(code) || seenNameDates.contains(nameDateKey)) {
        isDup = true;
      } else {
        seenCodes.add(code);
        seenNameDates.add(nameDateKey);
      }
    }

    parsedRows.add(
      ParsedCalendarImportRow(
        rowNumber: i + 1,
        normalizedRecord: rec,
        canonicalCode: code,
        nameEn: nameEn,
        startsOn: startsStr,
        endsOn: endsStr,
        classification: primaryCls,
        errors: errors,
        isWithinFileDuplicate: isDup,
      ),
    );
  }

  return CalendarImportParsePreview(
    format: normalizedFormat,
    rows: parsedRows,
  );
}

List<List<String>> _parseCsvLines(String input) {
  final rows = <List<String>>[];
  var currentRow = <String>[];
  final cell = StringBuffer();
  var inQuotes = false;

  for (var i = 0; i < input.length; i++) {
    final ch = input[i];
    if (inQuotes) {
      if (ch == '"') {
        if (i + 1 < input.length && input[i + 1] == '"') {
          cell.write('"');
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        cell.write(ch);
      }
    } else {
      if (ch == '"') {
        inQuotes = true;
      } else if (ch == ',') {
        currentRow.add(cell.toString());
        cell.clear();
      } else if (ch == '\n' || ch == '\r') {
        if (ch == '\r' && i + 1 < input.length && input[i + 1] == '\n') {
          i++;
        }
        currentRow.add(cell.toString());
        cell.clear();
        if (currentRow.any((c) => c.trim().isNotEmpty)) {
          rows.add(currentRow);
        }
        currentRow = <String>[];
      } else {
        cell.write(ch);
      }
    }
  }
  if (cell.isNotEmpty || currentRow.isNotEmpty) {
    currentRow.add(cell.toString());
    if (currentRow.any((c) => c.trim().isNotEmpty)) {
      rows.add(currentRow);
    }
  }
  return rows;
}
