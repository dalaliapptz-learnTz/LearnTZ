import { normalizeSupportedCurrency } from "./currency.ts";
import { WebhookSettlementError } from "./mobile_money.ts";

export type DarajaCountryCode = "KE" | "TZ";
export type DarajaProviderId = "mpesa_ke" | "mpesa_tz";
export type DarajaCurrencyCode = "KES" | "TZS";

export const ALLOWED_DARAJA_ORIGINS: ReadonlySet<string> = new Set([
  "https://sandbox.safaricom.co.ke",
  "https://api.safaricom.co.ke",
]);

export interface DarajaCountryConfig {
  readonly countryCode: DarajaCountryCode;
  readonly provider: DarajaProviderId;
  readonly currency: DarajaCurrencyCode;
  readonly enabled: boolean;
  readonly dialCode: string;
  readonly msisdnPattern: RegExp;
  readonly localPrefixPattern: RegExp;
  readonly envPrefix: string;
  readonly allowLegacyGlobalFallback: boolean;
  readonly requiresWholeMajorUnits: boolean;
  readonly transactionDesc: string;
}

export interface DarajaCountryCredentials {
  readonly countryCode: DarajaCountryCode;
  readonly provider: DarajaProviderId;
  readonly currency: DarajaCurrencyCode;
  readonly baseUrl: string;
  readonly consumerKey: string;
  readonly consumerSecret: string;
  readonly businessShortCode: string;
  readonly passkey: string;
  readonly callbackToken: string;
}

export const DARAJA_COUNTRY_REGISTRY: Readonly<Record<DarajaCountryCode, DarajaCountryConfig>> = {
  KE: {
    countryCode: "KE",
    provider: "mpesa_ke",
    currency: "KES",
    enabled: true,
    dialCode: "254",
    msisdnPattern: /^254[17]\d{8}$/,
    localPrefixPattern: /^[17]\d{8}$/,
    envPrefix: "DARAJA_KE_",
    allowLegacyGlobalFallback: true,
    requiresWholeMajorUnits: true,
    transactionDesc: "LearnKE Sub",
  },
  TZ: {
    countryCode: "TZ",
    provider: "mpesa_tz",
    currency: "TZS",
    enabled: false,
    dialCode: "255",
    msisdnPattern: /^255[67]\d{8}$/,
    localPrefixPattern: /^[67]\d{8}$/,
    envPrefix: "DARAJA_TZ_",
    allowLegacyGlobalFallback: false,
    requiresWholeMajorUnits: true,
    transactionDesc: "LearnTZ Sub",
  },
};

export function validateDarajaBaseUrl(rawUrl: string): string {
  if (typeof rawUrl !== "string" || rawUrl.trim().length === 0) {
    throw new WebhookSettlementError(500, "Daraja configuration invalid", "invalid_daraja_url");
  }
  let parsed: URL;
  try {
    parsed = new URL(rawUrl.trim());
  } catch {
    throw new WebhookSettlementError(500, "Daraja configuration invalid", "invalid_daraja_url");
  }
  if (
    parsed.protocol !== "https:" ||
    parsed.username !== "" ||
    parsed.password !== "" ||
    parsed.port !== "" ||
    parsed.search !== "" ||
    parsed.hash !== "" ||
    (parsed.pathname !== "" && parsed.pathname !== "/") ||
    !ALLOWED_DARAJA_ORIGINS.has(parsed.origin)
  ) {
    throw new WebhookSettlementError(500, "Daraja configuration invalid", "invalid_daraja_url");
  }
  return parsed.origin;
}

export function getDarajaConfigByCountry(rawCountryCode: string): DarajaCountryConfig {
  const code = typeof rawCountryCode === "string" ? rawCountryCode.trim().toUpperCase() : "";
  const cfg = (DARAJA_COUNTRY_REGISTRY as Record<string, DarajaCountryConfig>)[code];
  if (!cfg) {
    throw new WebhookSettlementError(
      422,
      "Daraja payments are not supported for this country",
      "unsupported_daraja_country",
    );
  }
  return cfg;
}

export function getDarajaConfigByProvider(rawProvider: string): DarajaCountryConfig {
  const norm = typeof rawProvider === "string" ? rawProvider.trim().toLowerCase() : "";
  for (const cfg of Object.values(DARAJA_COUNTRY_REGISTRY)) {
    if (cfg.provider === norm) return cfg;
  }
  throw new WebhookSettlementError(
    422,
    "Daraja payments are not supported for this provider",
    "unsupported_daraja_provider",
  );
}

export function assertDarajaCountryEnabled(config: DarajaCountryConfig): void {
  if (!config.enabled) {
    throw new WebhookSettlementError(
      403,
      `Daraja payments are not enabled for ${config.countryCode}`,
      "daraja_country_disabled",
    );
  }
}

export function validateDarajaCurrencyForConfig(
  rawCurrency: string,
  config: DarajaCountryConfig,
): DarajaCurrencyCode {
  const normalized = normalizeSupportedCurrency(rawCurrency);
  if (normalized !== config.currency) {
    throw new WebhookSettlementError(
      422,
      `Currency ${normalized} does not match ${config.countryCode} Daraja currency ${config.currency}`,
      "daraja_currency_mismatch",
    );
  }
  return config.currency;
}

export function resolveDarajaCredentials(
  config: DarajaCountryConfig,
  getEnv: (name: string) => string | undefined = (name) => Deno.env.get(name),
): DarajaCountryCredentials | null {
  if (!config.enabled) {
    return null;
  }

  const readSecret = (suffix: string): string | undefined => {
    const scoped = getEnv(`${config.envPrefix}${suffix}`)?.trim();
    if (scoped) return scoped;
    if (config.allowLegacyGlobalFallback) {
      const legacy = getEnv(`DARAJA_${suffix}`)?.trim();
      if (legacy) return legacy;
    }
    return undefined;
  };

  const darajaBaseUrl = readSecret("BASE_URL");
  const consumerKey = readSecret("CONSUMER_KEY");
  const consumerSecret = readSecret("CONSUMER_SECRET");
  const businessShortCode = readSecret("BUSINESS_SHORTCODE");
  const passkey = readSecret("PASSKEY");
  const callbackToken = readSecret("CALLBACK_TOKEN");

  if (
    !darajaBaseUrl ||
    !consumerKey ||
    !consumerSecret ||
    !businessShortCode ||
    !passkey ||
    !callbackToken ||
    callbackToken.length < 16
  ) {
    return null;
  }

  let validatedBaseUrl: string;
  try {
    validatedBaseUrl = validateDarajaBaseUrl(darajaBaseUrl);
  } catch {
    return null;
  }

  return {
    countryCode: config.countryCode,
    provider: config.provider,
    currency: config.currency,
    baseUrl: validatedBaseUrl,
    consumerKey,
    consumerSecret,
    businessShortCode,
    passkey,
    callbackToken,
  };
}

export function constantTimeStringEquals(a: string, b: string): boolean {
  const enc = new TextEncoder();
  const bytesA = enc.encode(a);
  const bytesB = enc.encode(b);
  if (bytesA.length === 0 || bytesA.length !== bytesB.length) {
    return false;
  }
  let diff = 0;
  for (let i = 0; i < bytesA.length; i++) {
    diff |= bytesA[i] ^ bytesB[i];
  }
  return diff === 0;
}

/**
 * Resolves the enabled country credentials for an incoming callback.
 * - If `countryOrProviderHint` is supplied, validates that country/provider is enabled
 *   and authenticates against that country's dedicated callback token only.
 * - Otherwise matches against enabled countries' callback tokens only (never disabled countries).
 */
export function authenticateDarajaCallbackCountry(
  providedToken: string,
  countryOrProviderHint?: string | null,
  getEnv: (name: string) => string | undefined = (name) => Deno.env.get(name),
): { status: "ok"; credentials: DarajaCountryCredentials } | { status: "unconfigured" | "unauthorized" | "disabled" } {
  const trimmedToken = providedToken.trim();
  const enabledConfigs = Object.values(DARAJA_COUNTRY_REGISTRY).filter((c) => c.enabled);

  if (countryOrProviderHint && countryOrProviderHint.trim().length > 0) {
    const hint = countryOrProviderHint.trim();
    let cfg: DarajaCountryConfig;
    try {
      cfg = hint.includes("_")
        ? getDarajaConfigByProvider(hint)
        : getDarajaConfigByCountry(hint);
    } catch {
      return { status: "unauthorized" };
    }
    if (!cfg.enabled) {
      return { status: "disabled" };
    }
    const creds = resolveDarajaCredentials(cfg, getEnv);
    if (!creds) return { status: "unconfigured" };
    if (!constantTimeStringEquals(trimmedToken, creds.callbackToken)) {
      return { status: "unauthorized" };
    }
    return { status: "ok", credentials: creds };
  }

  const configuredEnabled = enabledConfigs
    .map((cfg) => resolveDarajaCredentials(cfg, getEnv))
    .filter((c): c is DarajaCountryCredentials => c !== null);

  if (configuredEnabled.length === 0) {
    return { status: "unconfigured" };
  }

  for (const creds of configuredEnabled) {
    if (constantTimeStringEquals(trimmedToken, creds.callbackToken)) {
      return { status: "ok", credentials: creds };
    }
  }

  return { status: "unauthorized" };
}
