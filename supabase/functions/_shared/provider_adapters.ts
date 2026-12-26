import {
  computeHmacSha256Hex,
  WebhookSettlementError,
  type MobileMoneyProvider,
} from "./mobile_money.ts";

export type NormalizedPaymentStatus = "succeeded" | "failed" | "refunded";

export type NormalizedPaymentEvent = {
  provider: MobileMoneyProvider;
  providerTransactionId: string;
  learnTzPaymentReference: string;
  amountMinor: bigint;
  currency: string;
  status: NormalizedPaymentStatus;
  occurredAt: string | null;
  providerEventId: string | null;
};

export type ProviderAuthResult =
  | { ok: true; verifiedAt: string; method: string }
  | { ok: false; statusCode: 401 | 403 | 500; reason: string };

export interface ProviderAuthContext {
  rawBody: string;
  headers: Headers;
  url: URL;
  nowSeconds: number;
}

export interface ProviderCallbackAdapter {
  readonly provider: MobileMoneyProvider;
  readonly verificationStatus: "VERIFIED" | "UNVERIFIED";
  authenticate(ctx: ProviderAuthContext): Promise<ProviderAuthResult>;
  normalize(payload: Record<string, unknown>): NormalizedPaymentEvent;
}

export interface ProviderPipelineDependencies {
  adapters: Readonly<Record<string, ProviderCallbackAdapter>>;
  verifyCorrelation: (
    event: NormalizedPaymentEvent,
  ) => Promise<{ ok: true } | { ok: false; reason: string }>;
  settle: (event: NormalizedPaymentEvent) => Promise<Record<string, unknown>>;
  nowSeconds?: () => number;
}

const PROVIDER_ROUTE_ALIASES: Readonly<Record<string, MobileMoneyProvider>> = {
  "mpesa-tz": "mpesa_tz",
  "mpesa_tz": "mpesa_tz",
  "mpesa-ke": "mpesa_ke",
  "mpesa_ke": "mpesa_ke",
  "airtel-money": "airtel_money",
  "airtel_money": "airtel_money",
  "tigo-pesa": "tigo_pesa",
  "tigo_pesa": "tigo_pesa",
};

export function resolveProviderSlug(url: URL): MobileMoneyProvider | null {
  const q = url.searchParams.get("provider")?.trim().toLowerCase();
  if (q && PROVIDER_ROUTE_ALIASES[q]) return PROVIDER_ROUTE_ALIASES[q];
  const segments = url.pathname.split("/").filter(Boolean);
  const tail = segments[segments.length - 1]?.toLowerCase();
  if (tail && PROVIDER_ROUTE_ALIASES[tail]) return PROVIDER_ROUTE_ALIASES[tail];
  return null;
}

export function validateNormalizedEvent(event: NormalizedPaymentEvent): NormalizedPaymentEvent {
  if (!event.providerTransactionId || event.providerTransactionId.trim().length < 2) {
    throw new Error("Missing providerTransactionId");
  }
  if (!event.learnTzPaymentReference || event.learnTzPaymentReference.trim().length < 4) {
    throw new Error("Missing learnTzPaymentReference");
  }
  if (event.amountMinor <= 0n) {
    throw new Error("amountMinor must be positive");
  }
  if (!/^[A-Z]{3}$/.test(event.currency)) {
    throw new Error("Invalid ISO currency");
  }
  if (!["succeeded", "failed", "refunded"].includes(event.status)) {
    throw new Error("Unsupported normalized payment status");
  }
  return event;
}

function createUnverifiedAdapter(provider: MobileMoneyProvider): ProviderCallbackAdapter {
  return {
    provider,
    verificationStatus: "UNVERIFIED",
    authenticate(): Promise<ProviderAuthResult> {
      return Promise.resolve({
        ok: false,
        statusCode: 403,
        reason: "Provider adapter is unverified and disabled",
      });
    },
    normalize(): NormalizedPaymentEvent {
      throw new Error(`Provider adapter ${provider} is UNVERIFIED`);
    },
  };
}

export const UNVERIFIED_PROVIDER_ADAPTERS: Readonly<
  Record<MobileMoneyProvider, ProviderCallbackAdapter>
> = {
  mpesa_tz: createUnverifiedAdapter("mpesa_tz"),
  mpesa_ke: createUnverifiedAdapter("mpesa_ke"),
  airtel_money: createUnverifiedAdapter("airtel_money"),
  tigo_pesa: createUnverifiedAdapter("tigo_pesa"),
};

function jsonResp(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

/**
 * Shared provider-independent callback pipeline:
 *   1. Method & provider lookup
 *   2. Fail closed if adapter is UNVERIFIED
 *   3. Native provider authentication BEFORE JSON parsing
 *   4. JSON parse & strict payload normalization
 *   5. Correlation proof against pending LearnTZ payment record
 *   6. Service-role settlement with sanitized error handling
 */
export async function handleProviderCallback(
  req: Request,
  deps: ProviderPipelineDependencies,
): Promise<Response> {
  if (req.method === "OPTIONS") {
    return new Response("ok", { status: 200 });
  }
  if (req.method !== "POST") {
    return jsonResp(405, { error: "Method not allowed" });
  }

  const url = new URL(req.url);
  const provider = resolveProviderSlug(url);
  if (!provider || !deps.adapters[provider]) {
    return jsonResp(400, { error: "Unsupported or missing mobile money provider" });
  }

  const adapter = deps.adapters[provider];
  if (adapter.verificationStatus !== "VERIFIED") {
    return jsonResp(501, { error: "Provider adapter not yet verified" });
  }

  const rawBody = await req.text();
  const nowSeconds = deps.nowSeconds ? deps.nowSeconds() : Math.floor(Date.now() / 1000);
  const authResult = await adapter.authenticate({
    rawBody,
    headers: req.headers,
    url,
    nowSeconds,
  });
  if (!authResult.ok) {
    return jsonResp(authResult.statusCode, { error: authResult.reason });
  }

  let parsedBody: Record<string, unknown>;
  try {
    const decoded = JSON.parse(rawBody);
    if (!decoded || typeof decoded !== "object" || Array.isArray(decoded)) {
      return jsonResp(400, { error: "Webhook payload must be a JSON object" });
    }
    parsedBody = decoded as Record<string, unknown>;
  } catch {
    return jsonResp(400, { error: "Malformed JSON webhook payload" });
  }

  let event: NormalizedPaymentEvent;
  try {
    event = validateNormalizedEvent(adapter.normalize(parsedBody));
  } catch {
    return jsonResp(400, { error: "Invalid provider callback payload" });
  }

  const correlation = await deps.verifyCorrelation(event);
  if (!correlation.ok) {
    return jsonResp(422, { error: "Payment correlation rejected" });
  }

  try {
    const result = await deps.settle(event);
    return jsonResp(200, result);
  } catch (err) {
    if (err instanceof WebhookSettlementError) {
      return jsonResp(err.statusCode, { error: err.publicMessage });
    }
    console.error(JSON.stringify({
      event: "provider_adapter_settlement_error",
      provider: event.provider,
      reference: event.learnTzPaymentReference,
      outcome: "internal_error",
      status: 500,
    }));
    return jsonResp(500, { error: "Internal settlement error" });
  }
}

/**
 * Generates timestamp-bound LearnTZ HMAC headers for a trusted gateway
 * forwarding an ALREADY-authenticated and normalized event to `mobile-money-webhook`.
 */
export async function buildSignedInternalWebhookHeaders(
  secret: string,
  rawNormalizedBody: string,
  timestampSeconds: number,
): Promise<Record<string, string>> {
  if (!secret || secret.trim().length === 0) {
    throw new Error("Internal webhook signing secret is required");
  }
  if (!Number.isSafeInteger(timestampSeconds) || timestampSeconds <= 0) {
    throw new Error("Valid positive Unix timestamp is required");
  }
  const ts = String(timestampSeconds);
  const sig = await computeHmacSha256Hex(secret, `${ts}.${rawNormalizedBody}`);
  return {
    "Content-Type": "application/json",
    "x-learntz-timestamp": ts,
    "x-learntz-signature": sig,
  };
}
