/**
 * Deterministic, zero-floating-point monetary conversion utilities for LearnTZ.
 *
 * LearnTZ stores all subscription prices (`subscription_plans.price_cents`) and
 * payment amounts (`payment_transactions.amount`) as PostgreSQL `bigint` in
 * 2-decimal minor units (`cents`, exponent = 2).
 */

export const MAX_POSTGRES_BIGINT = 9_223_372_036_854_775_807n;

export interface CurrencyRule {
  readonly code: string;
  readonly minorUnitExponent: number;
}

export const SUPPORTED_CURRENCIES: Readonly<Record<string, CurrencyRule>> = {
  TZS: { code: "TZS", minorUnitExponent: 2 },
  KES: { code: "KES", minorUnitExponent: 2 },
  UGX: { code: "UGX", minorUnitExponent: 2 },
  RWF: { code: "RWF", minorUnitExponent: 2 },
  BIF: { code: "BIF", minorUnitExponent: 2 },
  SSP: { code: "SSP", minorUnitExponent: 2 },
  USD: { code: "USD", minorUnitExponent: 2 },
};

export function normalizeSupportedCurrency(rawCurrency: unknown): string {
  if (typeof rawCurrency !== "string") {
    throw new Error("Currency must be a 3-letter ISO code");
  }
  const code = rawCurrency.trim().toUpperCase();
  if (!/^[A-Z]{3}$/.test(code) || !SUPPORTED_CURRENCIES[code]) {
    throw new Error(`Unsupported currency: ${code || "(empty)"}`);
  }
  return code;
}

/**
 * Converts a major-unit monetary value (e.g. "15000" or "15000.50" TZS) into
 * exact minor-unit `bigint` without floating-point arithmetic or silent rounding.
 */
export function parseMajorAmountToMinorBigInt(
  rawAmount: string | number,
  rawCurrency: string,
): bigint {
  const currency = normalizeSupportedCurrency(rawCurrency);
  const rule = SUPPORTED_CURRENCIES[currency];

  let str: string;
  if (typeof rawAmount === "number") {
    if (!Number.isFinite(rawAmount)) {
      throw new Error("Monetary amount must be a finite number");
    }
    if (Math.abs(rawAmount) > Number.MAX_SAFE_INTEGER) {
      throw new Error("Numeric amount exceeds safe integer precision; pass string");
    }
    str = String(rawAmount);
  } else if (typeof rawAmount === "string") {
    str = rawAmount.trim();
  } else {
    throw new Error("Monetary amount must be a string or number");
  }

  if (!/^\d+(?:\.\d+)?$/.test(str)) {
    throw new Error("Monetary amount must be a non-negative decimal without exponents");
  }

  const [wholePart, fracPart = ""] = str.split(".");
  if (fracPart.length > rule.minorUnitExponent) {
    throw new Error(
      `Amount precision (${fracPart.length} decimals) exceeds ${currency} exponent (${rule.minorUnitExponent})`,
    );
  }

  const paddedFrac = fracPart.padEnd(rule.minorUnitExponent, "0");
  const combined = `${wholePart}${paddedFrac}`.replace(/^0+(?=\d)/, "");
  const minor = BigInt(combined || "0");

  if (minor <= 0n) {
    throw new Error("Monetary amount must be greater than zero");
  }
  if (minor > MAX_POSTGRES_BIGINT) {
    throw new Error("Monetary amount exceeds PostgreSQL bigint maximum");
  }
  return minor;
}

/**
 * Validates an integer minor-unit amount (already in cents) as positive `bigint`.
 */
export function parseMinorAmountToBigInt(
  rawMinor: string | number | bigint,
  rawCurrency: string,
): bigint {
  normalizeSupportedCurrency(rawCurrency);

  let minor: bigint;
  if (typeof rawMinor === "bigint") {
    minor = rawMinor;
  } else if (typeof rawMinor === "number") {
    if (!Number.isSafeInteger(rawMinor)) {
      throw new Error("Minor-unit numeric amount must be a safe integer");
    }
    minor = BigInt(rawMinor);
  } else if (typeof rawMinor === "string") {
    const trimmed = rawMinor.trim();
    if (!/^\d+$/.test(trimmed)) {
      throw new Error("Minor-unit string amount must be a non-negative integer");
    }
    minor = BigInt(trimmed);
  } else {
    throw new Error("Invalid minor-unit amount type");
  }

  if (minor <= 0n) {
    throw new Error("Minor-unit amount must be greater than zero");
  }
  if (minor > MAX_POSTGRES_BIGINT) {
    throw new Error("Minor-unit amount exceeds PostgreSQL bigint maximum");
  }
  return minor;
}
