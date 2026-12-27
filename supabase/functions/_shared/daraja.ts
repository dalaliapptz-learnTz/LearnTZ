import { parseMajorAmountToMinorBigInt, parseMinorAmountToBigInt } from "./currency.ts";
import {
  ALLOWED_DARAJA_ORIGINS,
  assertDarajaCountryEnabled,
  constantTimeStringEquals,
  getDarajaConfigByCountry,
  validateDarajaBaseUrl,
  validateDarajaCurrencyForConfig,
  type DarajaCountryCode,
  type DarajaCurrencyCode,
  type DarajaProviderId,
} from "./daraja_config.ts";
import { WebhookSettlementError } from "./mobile_money.ts";

export { ALLOWED_DARAJA_ORIGINS, constantTimeStringEquals, validateDarajaBaseUrl };

export const MAX_DARAJA_CALLBACK_BYTES = 65_536;
export const DARAJA_HTTP_TIMEOUT_MS = 10_000;

/**
 * Independently verified Safaricom Daraja STK Push / Query terminal failure codes:
 *   - "1":    Insufficient Funds
 *   - "1032": Request cancelled by user
 *   - "1037": DS timeout (user unreachable / did not respond)
 *   - "2001": Wrong PIN / invalid initiator information
 * Any other code (including "4999", empty, malformed, or undocumented codes)
 * must keep the payment pending.
 */
export const DARAJA_TERMINAL_FAILURE_CODES: ReadonlySet<string> = new Set([
  "1",
  "1032",
  "1037",
  "2001",
]);

export function toSafeRpcAmount(amountMinor: bigint): number {
  if (
    typeof amountMinor !== "bigint" ||
    amountMinor <= 0n ||
    amountMinor > BigInt(Number.MAX_SAFE_INTEGER)
  ) {
    throw new WebhookSettlementError(422, "Invalid payment amount", "unsafe_rpc_amount");
  }
  return Number(amountMinor);
}

/**
 * Normalizes a mobile number into the country's Daraja 12-digit MSISDN format
 * using the country registry (`KE` -> `254[17]XXXXXXXX`).
 */
export function normalizeMsisdnForCountry(rawPhone: string, countryCode: string): string {
  const cfg = getDarajaConfigByCountry(countryCode);
  if (typeof rawPhone !== "string") {
    throw new WebhookSettlementError(400, "Phone number is required", "invalid_phone");
  }
  const cleaned = rawPhone.replace(/[\s\-()]/g, "");
  const withoutPlus = cleaned.startsWith("+") ? cleaned.slice(1) : cleaned;

  let normalized: string;
  if (cfg.msisdnPattern.test(withoutPlus)) {
    normalized = withoutPlus;
  } else if (withoutPlus.startsWith("0") && cfg.localPrefixPattern.test(withoutPlus.slice(1))) {
    normalized = `${cfg.dialCode}${withoutPlus.slice(1)}`;
  } else if (cfg.localPrefixPattern.test(withoutPlus)) {
    normalized = `${cfg.dialCode}${withoutPlus}`;
  } else {
    throw new WebhookSettlementError(
      400,
      `Valid ${cfg.countryCode} mobile number is required`,
      "invalid_phone",
    );
  }
  return normalized;
}

/**
 * Compatibility wrapper for Kenyan MSISDN normalization (`254[17]XXXXXXXX`).
 */
export function normalizeKenyanMsisdn(rawPhone: string): string {
  return normalizeMsisdnForCountry(rawPhone, "KE");
}

/**
 * Converts LearnTZ internal ×100 minor units into Daraja whole major-unit Amount.
 * Rejects fractional minor units (must be exact multiple of 100n); never rounds.
 */
export function toDarajaWholeAmount(amountMinor: bigint, currency: string): number {
  const code = currency.trim().toUpperCase();
  if (code !== "KES" && code !== "TZS") {
    throw new WebhookSettlementError(
      422,
      `Unsupported Daraja currency: ${code || "(empty)"}`,
      "unsupported_currency",
    );
  }
  if (typeof amountMinor !== "bigint" || amountMinor <= 0n) {
    throw new WebhookSettlementError(422, "Payment amount must be positive", "invalid_amount");
  }
  if (amountMinor % 100n !== 0n) {
    throw new WebhookSettlementError(
      422,
      `Daraja STK Push requires whole ${code} amounts without cents`,
      "fractional_amount_unsupported",
    );
  }
  const whole = amountMinor / 100n;
  if (whole <= 0n || whole > BigInt(Number.MAX_SAFE_INTEGER)) {
    throw new WebhookSettlementError(422, "Payment amount out of range", "unsafe_daraja_amount");
  }
  return Number(whole);
}

/**
 * Compatibility wrapper for KES whole-shilling conversion.
 */
export function toDarajaWholeKesAmount(amountMinor: bigint): number {
  return toDarajaWholeAmount(amountMinor, "KES");
}

export type DarajaStkCallbackParsed = {
  merchantRequestId: string;
  checkoutRequestId: string;
  resultCode: number;
  resultDesc: string;
  amountMinor: bigint | null;
  mpesaReceiptNumber: string | null;
  transactionDate: string | null;
  phoneNumber: string | null;
};

export type DarajaPendingPayment = {
  reference: string;
  amountMinor: bigint;
  currency: DarajaCurrencyCode | string;
  provider?: DarajaProviderId | string;
  countryCode?: DarajaCountryCode | string;
  status: "pending" | "succeeded" | "failed" | "refunded";
  merchantRequestId: string | null;
};

export type DarajaStkQueryResult = {
  responseCode: string;
  resultCode: string;
  resultDesc: string;
  checkoutRequestId: string;
  merchantRequestId: string;
};

export interface DarajaNoticeDependencies {
  expectedToken: string | undefined;
  expectedCountryCode: DarajaCountryCode;
  expectedProvider: DarajaProviderId;
  expectedCurrency: DarajaCurrencyCode;
  findPendingByCheckoutId: (
    checkoutRequestId: string,
  ) => Promise<DarajaPendingPayment | null>;
  queryStkStatus: (checkoutRequestId: string) => Promise<DarajaStkQueryResult>;
  settlePayment: (args: {
    provider: DarajaProviderId;
    reference: string;
    status: "succeeded" | "failed";
    amountMinor: bigint;
    currency: DarajaCurrencyCode;
    rawResponse: Record<string, unknown>;
  }) => Promise<Record<string, unknown>>;
}

export function formatDarajaTimestamp(date: Date = new Date()): string {
  // Daraja expects YYYYMMDDHHmmss in East Africa Time (UTC+3)
  const eat = new Date(date.getTime() + 3 * 60 * 60 * 1000);
  const pad = (n: number) => String(n).padStart(2, "0");
  return (
    `${eat.getUTCFullYear()}` +
    `${pad(eat.getUTCMonth() + 1)}` +
    `${pad(eat.getUTCDate())}` +
    `${pad(eat.getUTCHours())}` +
    `${pad(eat.getUTCMinutes())}` +
    `${pad(eat.getUTCSeconds())}`
  );
}

export function parseDarajaStkCallback(
  payload: Record<string, unknown>,
  currency: DarajaCurrencyCode,
): DarajaStkCallbackParsed {
  const body = payload.Body;
  if (!body || typeof body !== "object" || Array.isArray(body)) {
    throw new Error("Missing Body object");
  }
  const stk = (body as Record<string, unknown>).stkCallback;
  if (!stk || typeof stk !== "object" || Array.isArray(stk)) {
    throw new Error("Missing Body.stkCallback object");
  }
  const cb = stk as Record<string, unknown>;

  const merchantRequestId =
    typeof cb.MerchantRequestID === "string" ? cb.MerchantRequestID.trim() : "";
  const checkoutRequestId =
    typeof cb.CheckoutRequestID === "string" ? cb.CheckoutRequestID.trim() : "";
  const resultDesc =
    typeof cb.ResultDesc === "string" ? cb.ResultDesc.trim() : "";

  if (!merchantRequestId || !checkoutRequestId) {
    throw new Error("Missing MerchantRequestID or CheckoutRequestID");
  }
  if (typeof cb.ResultCode !== "number" || !Number.isInteger(cb.ResultCode)) {
    throw new Error("ResultCode must be an integer");
  }

  let amountMinor: bigint | null = null;
  let mpesaReceiptNumber: string | null = null;
  let transactionDate: string | null = null;
  let phoneNumber: string | null = null;

  if (cb.ResultCode === 0) {
    const meta = cb.CallbackMetadata as Record<string, unknown> | undefined;
    const items = meta && Array.isArray(meta.Item) ? meta.Item : null;
    if (!items) {
      throw new Error("Successful callback missing CallbackMetadata.Item");
    }
    const findVal = (name: string): unknown => {
      const hit = items.find(
        (it) => it && typeof it === "object" && (it as Record<string, unknown>).Name === name,
      ) as Record<string, unknown> | undefined;
      return hit?.Value;
    };

    const rawAmount = findVal("Amount");
    if (typeof rawAmount !== "number" && typeof rawAmount !== "string") {
      throw new Error("Successful callback missing Amount");
    }
    amountMinor = parseMajorAmountToMinorBigInt(rawAmount, currency);

    const rawReceipt = findVal("MpesaReceiptNumber");
    if (typeof rawReceipt !== "string" || rawReceipt.trim().length < 4) {
      throw new Error("Successful callback missing MpesaReceiptNumber");
    }
    mpesaReceiptNumber = rawReceipt.trim();

    const rawDate = findVal("TransactionDate");
    if (rawDate !== undefined && rawDate !== null) {
      transactionDate = String(rawDate).trim();
    }
    const rawPhone = findVal("PhoneNumber");
    if (rawPhone !== undefined && rawPhone !== null) {
      phoneNumber = String(rawPhone).trim();
    }
  }

  return {
    merchantRequestId,
    checkoutRequestId,
    resultCode: cb.ResultCode,
    resultDesc,
    amountMinor,
    mpesaReceiptNumber,
    transactionDate,
    phoneNumber,
  };
}

export async function queryDarajaStkPush(params: {
  baseUrl: string;
  consumerKey: string;
  consumerSecret: string;
  businessShortCode: string;
  passkey: string;
  checkoutRequestId: string;
  now?: Date;
  timeoutMs?: number;
  fetchFn?: typeof fetch;
}): Promise<DarajaStkQueryResult> {
  const origin = validateDarajaBaseUrl(params.baseUrl);
  const fetchImpl = params.fetchFn ?? fetch;
  const timeoutMs = params.timeoutMs ?? DARAJA_HTTP_TIMEOUT_MS;
  const basicAuth = btoa(`${params.consumerKey}:${params.consumerSecret}`);

  let tokenResp: Response;
  try {
    tokenResp = await fetchImpl(
      `${origin}/oauth/v1/generate?grant_type=client_credentials`,
      {
        method: "GET",
        headers: { Authorization: `Basic ${basicAuth}` },
        signal: AbortSignal.timeout(timeoutMs),
      },
    );
  } catch {
    throw new WebhookSettlementError(
      502,
      "Payment verification service unavailable",
      "daraja_oauth_timeout_or_network",
    );
  }
  if (!tokenResp.ok) {
    throw new WebhookSettlementError(
      502,
      "Payment verification service unavailable",
      "daraja_oauth_error",
    );
  }
  const tokenJson = (await tokenResp.json()) as Record<string, unknown>;
  const accessToken =
    typeof tokenJson.access_token === "string" ? tokenJson.access_token : "";
  if (!accessToken) {
    throw new WebhookSettlementError(
      502,
      "Payment verification service unavailable",
      "daraja_oauth_missing_token",
    );
  }

  const timestamp = formatDarajaTimestamp(params.now);
  const password = btoa(`${params.businessShortCode}${params.passkey}${timestamp}`);
  let queryResp: Response;
  try {
    queryResp = await fetchImpl(`${origin}/mpesa/stkpushquery/v1/query`, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${accessToken}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        BusinessShortCode: params.businessShortCode,
        Password: password,
        Timestamp: timestamp,
        CheckoutRequestID: params.checkoutRequestId,
      }),
      signal: AbortSignal.timeout(timeoutMs),
    });
  } catch {
    throw new WebhookSettlementError(
      502,
      "Payment verification service unavailable",
      "daraja_query_timeout_or_network",
    );
  }
  if (!queryResp.ok) {
    throw new WebhookSettlementError(
      502,
      "Payment verification service unavailable",
      "daraja_query_http_error",
    );
  }
  const q = (await queryResp.json()) as Record<string, unknown>;
  return {
    responseCode: String(q.ResponseCode ?? "").trim(),
    resultCode: String(q.ResultCode ?? "").trim(),
    resultDesc: String(q.ResultDesc ?? "").trim(),
    checkoutRequestId: String(q.CheckoutRequestID ?? "").trim(),
    merchantRequestId: String(q.MerchantRequestID ?? "").trim(),
  };
}

function jsonAck(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

export async function handleDarajaStkNotice(
  req: Request,
  deps: DarajaNoticeDependencies,
): Promise<Response> {
  if (req.method === "OPTIONS") {
    return new Response("ok", { status: 200 });
  }
  if (req.method !== "POST") {
    return jsonAck(405, { error: "Method not allowed" });
  }

  if (
    !deps.expectedToken ||
    deps.expectedToken.trim().length < 16 ||
    !deps.expectedCountryCode ||
    !deps.expectedProvider ||
    !deps.expectedCurrency
  ) {
    return jsonAck(500, { error: "Callback endpoint not configured" });
  }

  const url = new URL(req.url);
  const providedToken = url.searchParams.get("token")?.trim() ?? "";
  if (!constantTimeStringEquals(providedToken, deps.expectedToken.trim())) {
    return jsonAck(401, { error: "Unauthorized" });
  }

  const contentType = req.headers.get("content-type")?.toLowerCase() ?? "";
  if (!contentType.includes("application/json")) {
    return jsonAck(415, { error: "Unsupported media type" });
  }

  const rawBytes = new Uint8Array(await req.arrayBuffer());
  if (rawBytes.length === 0 || rawBytes.length > MAX_DARAJA_CALLBACK_BYTES) {
    return jsonAck(413, { error: "Invalid callback payload size" });
  }

  let parsedBody: Record<string, unknown>;
  try {
    const decoded = JSON.parse(new TextDecoder().decode(rawBytes));
    if (!decoded || typeof decoded !== "object" || Array.isArray(decoded)) {
      return jsonAck(400, { error: "Invalid callback payload" });
    }
    parsedBody = decoded as Record<string, unknown>;
  } catch {
    return jsonAck(400, { error: "Malformed JSON payload" });
  }

  let callback: DarajaStkCallbackParsed;
  try {
    callback = parseDarajaStkCallback(parsedBody, deps.expectedCurrency);
  } catch {
    return jsonAck(400, { error: "Invalid STK callback structure" });
  }

  const pending = await deps.findPendingByCheckoutId(callback.checkoutRequestId);
  if (!pending) {
    return jsonAck(422, { error: "Unknown checkout reference" });
  }
  const expectedCurrency = deps.expectedCurrency;
  const expectedProvider = deps.expectedProvider;

  if (pending.currency !== expectedCurrency) {
    return jsonAck(422, { error: "Currency mismatch" });
  }
  if (pending.provider && pending.provider !== expectedProvider) {
    return jsonAck(422, { error: "Provider mismatch" });
  }
  if (pending.countryCode && pending.countryCode !== deps.expectedCountryCode) {
    return jsonAck(422, { error: "Country mismatch" });
  }
  if (pending.status !== "pending") {
    return jsonAck(200, { ResultCode: 0, ResultDesc: "Accepted" });
  }

  // Fail closed if persisted MerchantRequestID is missing/malformed or mismatches callback
  const persistedMerchantId =
    typeof pending.merchantRequestId === "string"
      ? pending.merchantRequestId.trim()
      : "";
  if (!persistedMerchantId || persistedMerchantId !== callback.merchantRequestId) {
    return jsonAck(422, { error: "Merchant request mismatch" });
  }

  // Reconcile callback amount before querying or settling
  if (callback.resultCode === 0) {
    if (callback.amountMinor === null || callback.amountMinor !== pending.amountMinor) {
      return jsonAck(422, { error: "Callback amount mismatch" });
    }
  }

  let queryRes: DarajaStkQueryResult;
  try {
    queryRes = await deps.queryStkStatus(callback.checkoutRequestId);
  } catch (err) {
    if (err instanceof WebhookSettlementError) {
      return jsonAck(err.statusCode, { error: err.publicMessage });
    }
    return jsonAck(502, { error: "Payment verification service unavailable" });
  }

  if (!queryRes.checkoutRequestId || queryRes.checkoutRequestId !== callback.checkoutRequestId) {
    return jsonAck(422, { error: "Checkout verification mismatch" });
  }
  // Safaricom STK Push Query normally returns MerchantRequestID alongside CheckoutRequestID;
  // when supplied, it must match the callback/persisted MerchantRequestID.
  if (
    queryRes.merchantRequestId &&
    queryRes.merchantRequestId !== callback.merchantRequestId
  ) {
    return jsonAck(422, { error: "Merchant verification mismatch" });
  }

  if (queryRes.responseCode !== "0" || queryRes.resultCode === "4999") {
    // Still pending / transient: do not settle or fail
    return jsonAck(200, { ResultCode: 0, ResultDesc: "Accepted" });
  }

  let targetStatus: "succeeded" | "failed";
  if (queryRes.resultCode === "0") {
    if (callback.resultCode !== 0 || callback.amountMinor !== pending.amountMinor) {
      return jsonAck(422, { error: "Payment reconciliation mismatch" });
    }
    targetStatus = "succeeded";
  } else if (DARAJA_TERMINAL_FAILURE_CODES.has(queryRes.resultCode)) {
    targetStatus = "failed";
  } else {
    // Unknown, empty, or undocumented ResultCode must keep payment pending
    return jsonAck(200, { ResultCode: 0, ResultDesc: "Accepted" });
  }

  try {
    await deps.settlePayment({
      provider: expectedProvider,
      reference: pending.reference,
      status: targetStatus,
      amountMinor: parseMinorAmountToBigInt(pending.amountMinor, expectedCurrency),
      currency: expectedCurrency,
      rawResponse: {
        daraja_checkout_request_id: callback.checkoutRequestId,
        daraja_merchant_request_id: callback.merchantRequestId,
        daraja_query_result_code: queryRes.resultCode,
        daraja_receipt: callback.mpesaReceiptNumber,
      },
    });
    return jsonAck(200, { ResultCode: 0, ResultDesc: "Accepted" });
  } catch (err) {
    if (err instanceof WebhookSettlementError) {
      return jsonAck(err.statusCode, { error: err.publicMessage });
    }
    console.error(JSON.stringify({
      event: "daraja_stk_settlement_error",
      provider: expectedProvider,
      reference: pending.reference,
      outcome: "internal_error",
      status: 500,
    }));
    return jsonAck(500, { error: "Internal settlement error" });
  }
}


export type DarajaStkInitiateResult = {
  responseCode: string;
  responseDescription: string;
  merchantRequestId: string;
  checkoutRequestId: string;
  customerMessage: string;
};

export async function initiateDarajaStkPush(params: {
  baseUrl: string;
  consumerKey: string;
  consumerSecret: string;
  businessShortCode: string;
  passkey: string;
  amountWholeKes: number;
  phoneNumberMsisdn: string;
  countryCode: DarajaCountryCode;
  callbackUrl: string;
  accountReference: string;
  transactionDesc: string;
  now?: Date;
  timeoutMs?: number;
  fetchFn?: typeof fetch;
}): Promise<DarajaStkInitiateResult> {
  const origin = validateDarajaBaseUrl(params.baseUrl);
  if (!Number.isSafeInteger(params.amountWholeKes) || params.amountWholeKes <= 0) {
    throw new WebhookSettlementError(422, "Invalid STK Push amount", "invalid_stk_amount");
  }
  const msisdn = normalizeMsisdnForCountry(params.phoneNumberMsisdn, params.countryCode);
  const fetchImpl = params.fetchFn ?? fetch;
  const timeoutMs = params.timeoutMs ?? DARAJA_HTTP_TIMEOUT_MS;
  const basicAuth = btoa(`${params.consumerKey}:${params.consumerSecret}`);

  let tokenResp: Response;
  try {
    tokenResp = await fetchImpl(
      `${origin}/oauth/v1/generate?grant_type=client_credentials`,
      {
        method: "GET",
        headers: { Authorization: `Basic ${basicAuth}` },
        signal: AbortSignal.timeout(timeoutMs),
      },
    );
  } catch {
    throw new WebhookSettlementError(
      504,
      "Payment provider verification timed out",
      "daraja_oauth_timeout",
    );
  }
  if (!tokenResp.ok) {
    throw new WebhookSettlementError(
      502,
      "Payment provider authentication failed",
      "daraja_oauth_error",
    );
  }
  const tokenJson = (await tokenResp.json()) as Record<string, unknown>;
  const accessToken =
    typeof tokenJson.access_token === "string" ? tokenJson.access_token : "";
  if (!accessToken) {
    throw new WebhookSettlementError(
      502,
      "Payment provider authentication failed",
      "daraja_oauth_missing_token",
    );
  }

  const timestamp = formatDarajaTimestamp(params.now);
  const password = btoa(`${params.businessShortCode}${params.passkey}${timestamp}`);
  let stkResp: Response;
  try {
    stkResp = await fetchImpl(`${origin}/mpesa/stkpush/v1/processrequest`, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${accessToken}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        BusinessShortCode: params.businessShortCode,
        Password: password,
        Timestamp: timestamp,
        TransactionType: "CustomerPayBillOnline",
        Amount: params.amountWholeKes,
        PartyA: msisdn,
        PartyB: params.businessShortCode,
        PhoneNumber: msisdn,
        CallBackURL: params.callbackUrl,
        AccountReference: params.accountReference.slice(0, 12),
        TransactionDesc: params.transactionDesc.slice(0, 13),
      }),
      signal: AbortSignal.timeout(timeoutMs),
    });
  } catch {
    throw new WebhookSettlementError(
      504,
      "Payment initiation timed out; verify status before retrying",
      "daraja_stk_timeout_ambiguous",
    );
  }

  if (!stkResp.ok) {
    throw new WebhookSettlementError(
      502,
      "Payment provider rejected initiation request",
      "daraja_stk_http_error",
    );
  }

  const body = (await stkResp.json()) as Record<string, unknown>;
  const responseCode = String(body.ResponseCode ?? "").trim();
  const merchantRequestId = String(body.MerchantRequestID ?? "").trim();
  const checkoutRequestId = String(body.CheckoutRequestID ?? "").trim();
  if (responseCode !== "0" || !merchantRequestId || !checkoutRequestId) {
    throw new WebhookSettlementError(
      502,
      "Payment provider did not accept STK Push",
      "daraja_stk_rejected",
    );
  }

  return {
    responseCode,
    responseDescription: String(body.ResponseDescription ?? "").trim(),
    merchantRequestId,
    checkoutRequestId,
    customerMessage: String(body.CustomerMessage ?? "").trim(),
  };
}

export type DarajaInitiationRecord = {
  transactionId: string;
  reference: string;
  amountMinor: bigint;
  currency: string;
  countryCode?: string;
  provider?: string;
  status: string;
  initiationState: string | null;
  checkoutRequestId: string | null;
  merchantRequestId: string | null;
};

export type DarajaInitiationClaimResult =
  | {
    kind: "claimed";
    record: DarajaInitiationRecord;
  }
  | {
    kind: "existing";
    record: DarajaInitiationRecord;
  }
  | {
    kind: "conflict";
    transactionId: string;
    initiationState: string;
  };

export interface DarajaInitiationDependencies {
  authenticateParent: (bearerJwt: string) => Promise<string | null>;
  claimInitiation: (args: {
    bearerJwt: string;
    parentUserId: string;
    targetPlanId: string;
    idempotencyKey: string;
    msisdn: string;
  }) => Promise<DarajaInitiationClaimResult>;
  recordInitiationResult: (args: {
    parentUserId: string;
    transactionId: string;
    initiationState: "queued" | "ambiguous_timeout" | "rejected" | "reconciliation_required";
    checkoutRequestId?: string;
    merchantRequestId?: string;
    providerMeta?: Record<string, unknown>;
  }) => Promise<void>;
  sendStkPush: (args: {
    amountWholeKes: number;
    msisdn: string;
    accountReference: string;
  }) => Promise<DarajaStkInitiateResult>;
}

export async function handleDarajaStkInitiate(
  req: Request,
  deps: DarajaInitiationDependencies,
): Promise<Response> {
  if (req.method === "OPTIONS") {
    return new Response("ok", { status: 200 });
  }
  if (req.method !== "POST") {
    return jsonAck(405, { error: "Method not allowed" });
  }

  const authHeader = req.headers.get("Authorization") ?? "";
  const bearer = authHeader.startsWith("Bearer ")
    ? authHeader.slice("Bearer ".length).trim()
    : "";
  if (!bearer) {
    return jsonAck(401, { error: "Unauthorized" });
  }

  const parentUserId = await deps.authenticateParent(bearer);
  if (!parentUserId) {
    return jsonAck(401, { error: "Unauthorized" });
  }

  let body: Record<string, unknown>;
  try {
    const decoded = await req.json();
    if (!decoded || typeof decoded !== "object" || Array.isArray(decoded)) {
      return jsonAck(400, { error: "Invalid request payload" });
    }
    body = decoded as Record<string, unknown>;
  } catch {
    return jsonAck(400, { error: "Malformed JSON payload" });
  }

  const targetPlanId = typeof body.target_plan_id === "string" ? body.target_plan_id.trim() : "";
  const rawPhone = typeof body.phone_number === "string" ? body.phone_number : "";
  const idempotencyKey =
    typeof body.idempotency_key === "string" ? body.idempotency_key.trim() : "";

  if (!targetPlanId) return jsonAck(400, { error: "target_plan_id is required" });
  if (rawPhone.trim().length === 0) {
    return jsonAck(400, { error: "phone_number is required" });
  }
  if (idempotencyKey.length < 8 || idempotencyKey.length > 100) {
    return jsonAck(400, { error: "Valid idempotency_key (8-100 chars) is required" });
  }

  let claim: DarajaInitiationClaimResult;
  try {
    claim = await deps.claimInitiation({
      bearerJwt: bearer,
      parentUserId,
      targetPlanId,
      idempotencyKey,
      msisdn: rawPhone,
    });
  } catch (err) {
    if (err instanceof WebhookSettlementError) {
      return jsonAck(err.statusCode, { error: err.publicMessage });
    }
    return jsonAck(422, { error: "Unable to initiate pending checkout" });
  }

  if (claim.kind === "existing") {
    const existing = claim.record;
    if (existing.initiationState === "queued" && existing.checkoutRequestId) {
      return jsonAck(200, {
        ok: true,
        idempotent: true,
        transaction_id: existing.transactionId,
        reference: existing.reference,
        checkout_request_id: existing.checkoutRequestId,
        merchant_request_id: existing.merchantRequestId,
        amount_due_cents: toSafeRpcAmount(existing.amountMinor),
        currency: existing.currency,
        status: existing.status,
        initiation_state: "queued",
      });
    }
    return jsonAck(409, {
      error: "Checkout already in progress or ambiguous; reconcile before retrying",
      transaction_id: existing.transactionId,
      initiation_state: existing.initiationState ?? "unknown",
    });
  }

  if (claim.kind === "conflict") {
    return jsonAck(409, {
      error: "Another checkout initiation is already active for this subscription",
      transaction_id: claim.transactionId,
      initiation_state: claim.initiationState,
    });
  }

  const pending = claim.record;
  if (!pending.countryCode || pending.countryCode.trim().length === 0) {
    return jsonAck(422, { error: "Country context is required for Daraja initiation" });
  }
  let countryConfig;
  let msisdn: string;
  try {
    countryConfig = getDarajaConfigByCountry(pending.countryCode);
    assertDarajaCountryEnabled(countryConfig);
    validateDarajaCurrencyForConfig(pending.currency, countryConfig);
    msisdn = normalizeMsisdnForCountry(rawPhone, countryConfig.countryCode);
  } catch (err) {
    return jsonAck(
      err instanceof WebhookSettlementError ? err.statusCode : 422,
      { error: err instanceof WebhookSettlementError ? err.publicMessage : "Unsupported Daraja country or currency" },
    );
  }

  let wholeAmount: number;
  try {
    wholeAmount = toDarajaWholeAmount(pending.amountMinor, countryConfig.currency);
  } catch (err) {
    return jsonAck(
      err instanceof WebhookSettlementError ? err.statusCode : 422,
      { error: err instanceof WebhookSettlementError ? err.publicMessage : "Invalid amount" },
    );
  }

  let stk: DarajaStkInitiateResult;
  try {
    stk = await deps.sendStkPush({
      amountWholeKes: wholeAmount,
      msisdn,
      accountReference: pending.reference,
    });
  } catch (err) {
    const isTimeout =
      err instanceof WebhookSettlementError &&
      (err.category === "daraja_stk_timeout_ambiguous" || err.category === "daraja_oauth_timeout");
    try {
      await deps.recordInitiationResult({
        parentUserId,
        transactionId: pending.transactionId,
        initiationState: isTimeout ? "ambiguous_timeout" : "rejected",
      });
    } catch {
      // Best-effort state transition; transaction remains in 'sending' (blocks duplicate STK)
    }
    if (err instanceof WebhookSettlementError) {
      return jsonAck(err.statusCode, { error: err.publicMessage });
    }
    return jsonAck(502, { error: "Payment initiation failed" });
  }

  try {
    await deps.recordInitiationResult({
      parentUserId,
      transactionId: pending.transactionId,
      initiationState: "queued",
      checkoutRequestId: stk.checkoutRequestId,
      merchantRequestId: stk.merchantRequestId,
      providerMeta: {
        daraja_response_code: stk.responseCode,
        daraja_queued_at: new Date().toISOString(),
      },
    });
    return jsonAck(200, {
      ok: true,
      idempotent: false,
      transaction_id: pending.transactionId,
      reference: pending.reference,
      checkout_request_id: stk.checkoutRequestId,
      merchant_request_id: stk.merchantRequestId,
      amount_due_cents: toSafeRpcAmount(pending.amountMinor),
      currency: countryConfig.currency,
      status: "pending",
      initiation_state: "queued",
    });
  } catch {
    try {
      await deps.recordInitiationResult({
        parentUserId,
        transactionId: pending.transactionId,
        initiationState: "reconciliation_required",
      });
    } catch {
      // Transaction stays in 'sending' and blocks duplicate STK Pushes
    }
    return jsonAck(503, {
      error: "Payment initiated with provider; reconciliation required",
      transaction_id: pending.transactionId,
      initiation_state: "reconciliation_required",
    });
  }
}
