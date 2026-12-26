import 'dart:math';

/// Normalizes a Kenyan mobile number into `254[17]XXXXXXXX` format matching
/// the `initiate-daraja-stk` backend contract.
///
/// Throws [DarajaValidationException] if the number is not a valid Kenyan
/// Safaricom/mobile MSISDN.
String normalizeKenyanMsisdn(String rawInput) {
  final stripped = rawInput.replaceAll(RegExp(r'[\s\-\(\)]'), '');
  final withoutPlus = stripped.startsWith('+') ? stripped.substring(1) : stripped;

  String candidate;
  if (RegExp(r'^254[17]\d{8}$').hasMatch(withoutPlus)) {
    candidate = withoutPlus;
  } else if (RegExp(r'^0[17]\d{8}$').hasMatch(withoutPlus)) {
    candidate = '254${withoutPlus.substring(1)}';
  } else if (RegExp(r'^[17]\d{8}$').hasMatch(withoutPlus)) {
    candidate = '254$withoutPlus';
  } else {
    throw const DarajaValidationException(
      'Enter a valid Kenyan M-Pesa number (e.g. 0712 345 678 or 254712345678).',
    );
  }

  return candidate;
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
  });

  final bool ok;
  final bool idempotent;
  final String transactionId;
  final String reference;
  final String checkoutRequestId;
  final String? merchantRequestId;
  final String status;
  final DarajaInitiationState initiationState;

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

    return DarajaInitiationResult(
      ok: ok,
      idempotent: json['idempotent'] == true,
      transactionId: txId,
      reference: reference,
      checkoutRequestId: checkoutId,
      merchantRequestId: (json['merchant_request_id'] as String?)?.trim(),
      status: (json['status'] as String? ?? 'pending').trim(),
      initiationState: state,
    );
  }
}
