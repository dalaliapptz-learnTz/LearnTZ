import 'dart:math';

/// Country-aware configuration for Daraja STK Push.
///
/// Only countries with [enabled] == true are eligible for Daraja checkout.
class DarajaCountryConfig {
  const DarajaCountryConfig({
    required this.countryCode,
    required this.countryAdjective,
    required this.provider,
    required this.currency,
    required this.enabled,
    required this.dialCode,
    required this.phoneExample,
    required this.msisdnPattern,
    required this.localPrefixPattern,
  });

  final String countryCode;
  final String countryAdjective;
  final String provider;
  final String currency;
  final bool enabled;
  final String dialCode;
  final String phoneExample;
  final RegExp msisdnPattern;
  final RegExp localPrefixPattern;
}

final Map<String, DarajaCountryConfig> darajaCountryConfigs = {
  'KE': DarajaCountryConfig(
    countryCode: 'KE',
    countryAdjective: 'Kenyan',
    provider: 'mpesa_ke',
    currency: 'KES',
    enabled: true,
    dialCode: '254',
    phoneExample: '0712 345 678 or 254712345678',
    msisdnPattern: RegExp(r'^254[17]\d{8}$'),
    localPrefixPattern: RegExp(r'^[17]\d{8}$'),
  ),
  'TZ': DarajaCountryConfig(
    countryCode: 'TZ',
    countryAdjective: 'Tanzanian',
    provider: 'mpesa_tz',
    currency: 'TZS',
    enabled: false,
    dialCode: '255',
    phoneExample: '0612/0712 345 678 or 2556/2557XXXXXXXX',
    msisdnPattern: RegExp(r'^255[67]\d{8}$'),
    localPrefixPattern: RegExp(r'^[67]\d{8}$'),
  ),
};

DarajaCountryConfig? darajaConfigForCountry(String countryCode) {
  return darajaCountryConfigs[countryCode.trim().toUpperCase()];
}

/// Normalizes a mobile number for [countryCode] matching the backend
/// `normalizeMsisdnForCountry` contract.
String normalizeMsisdnForCountry(String rawInput, String countryCode) {
  final cfg = darajaConfigForCountry(countryCode);
  if (cfg == null) {
    throw const DarajaValidationException(
      'Daraja M-Pesa is not supported for this country.',
    );
  }

  final stripped = rawInput.replaceAll(RegExp(r'[\s\-\(\)]'), '');
  final withoutPlus = stripped.startsWith('+') ? stripped.substring(1) : stripped;

  if (cfg.msisdnPattern.hasMatch(withoutPlus)) {
    return withoutPlus;
  }
  if (withoutPlus.startsWith('0') &&
      cfg.localPrefixPattern.hasMatch(withoutPlus.substring(1))) {
    return '${cfg.dialCode}${withoutPlus.substring(1)}';
  }
  if (cfg.localPrefixPattern.hasMatch(withoutPlus)) {
    return '${cfg.dialCode}$withoutPlus';
  }

  throw DarajaValidationException(
    'Enter a valid ${cfg.countryAdjective} M-Pesa number (e.g. ${cfg.phoneExample}).',
  );
}

/// Normalizes a Kenyan mobile number into `254[17]XXXXXXXX` format matching
/// the `initiate-daraja-stk` backend contract.
///
/// Throws [DarajaValidationException] if the number is not a valid Kenyan
/// Safaricom/mobile MSISDN.
String normalizeKenyanMsisdn(String rawInput) {
  return normalizeMsisdnForCountry(rawInput, 'KE');
}

/// Generates a client idempotency key (8-100 chars) for one logical Daraja
/// checkout attempt.
String generateDarajaIdempotencyKey() {
  final rand = Random.secure();
  final bytes = List<int>.generate(16, (_) => rand.nextInt(256));
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return 'drj_$hex';
}

enum DarajaInitiationState {
  queued('queued'),
  pending('pending'),
  sending('sending'),
  rejected('rejected'),
  ambiguousTimeout('ambiguous_timeout'),
  reconciliationRequired('reconciliation_required'),
  unknown('unknown');

  const DarajaInitiationState(this.code);
  final String code;

  static DarajaInitiationState fromCode(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    for (final value in DarajaInitiationState.values) {
      if (value.code == normalized) return value;
    }
    return DarajaInitiationState.unknown;
  }
}

class DarajaValidationException implements Exception {
  const DarajaValidationException(this.message);
  final String message;

  @override
  String toString() => message;
}

class DarajaInitiationException implements Exception {
  const DarajaInitiationException({
    required this.message,
    this.statusCode,
    this.initiationState = DarajaInitiationState.unknown,
    this.transactionId,
    this.preserveIdempotencyKey = true,
    this.allowsNewAttempt = false,
  });

  final String message;
  final int? statusCode;
  final DarajaInitiationState initiationState;
  final String? transactionId;
  final bool preserveIdempotencyKey;
  final bool allowsNewAttempt;

  @override
  String toString() => message;
}

class DarajaInitiationResult {
  const DarajaInitiationResult({
    required this.ok,
    required this.idempotent,
    required this.transactionId,
    required this.reference,
    required this.checkoutRequestId,
    required this.merchantRequestId,
    required this.status,
    required this.initiationState,
    this.amountDueCents,
    this.currency,
  });

  final bool ok;
  final bool idempotent;
  final String transactionId;
  final String reference;
  final String checkoutRequestId;
  final String? merchantRequestId;
  final String status;
  final DarajaInitiationState initiationState;
  final int? amountDueCents;
  final String? currency;

  String? get formattedPayableAmount {
    final cents = amountDueCents;
    if (cents == null || cents <= 0) return null;
    final curr = (currency ?? '').trim().toUpperCase();
    final prefix = curr.isEmpty ? 'KES' : curr;
    final whole = cents ~/ 100;
    final formattedWhole = whole.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]},',
    );
    return '$prefix $formattedWhole';
  }

  factory DarajaInitiationResult.fromJson(Map<String, dynamic> json) {
    final ok = json['ok'] == true;
    final txId = (json['transaction_id'] as String? ?? '').trim();
    final reference = (json['reference'] as String? ?? '').trim();
    final checkoutId = (json['checkout_request_id'] as String? ?? '').trim();
    final state = DarajaInitiationState.fromCode(
      json['initiation_state'] as String?,
    );

    if (!ok || txId.isEmpty || reference.isEmpty || checkoutId.isEmpty) {
      throw const DarajaInitiationException(
        message: 'Unexpected payment initiation response. Check payment status before retrying.',
        initiationState: DarajaInitiationState.unknown,
        preserveIdempotencyKey: true,
        allowsNewAttempt: false,
      );
    }

    final rawAmountDue = json['amount_due_cents'];
    final parsedAmountDue = rawAmountDue is num ? rawAmountDue.toInt() : null;
    final rawCurrency = (json['currency'] as String?)?.trim().toUpperCase();

    return DarajaInitiationResult(
      ok: ok,
      idempotent: json['idempotent'] == true,
      transactionId: txId,
      reference: reference,
      checkoutRequestId: checkoutId,
      merchantRequestId: (json['merchant_request_id'] as String?)?.trim(),
      status: (json['status'] as String? ?? 'pending').trim(),
      initiationState: state,
      amountDueCents: parsedAmountDue,
      currency: (rawCurrency != null && rawCurrency.isNotEmpty)
          ? rawCurrency
          : null,
    );
  }
}
