import { parseMajorAmountToMinorBigInt, parseMinorAmountToBigInt } from "./currency.ts";
import { WebhookSettlementError } from "./mobile_money.ts";

export const MAX_DARAJA_CALLBACK_BYTES = 65_536;
export const DARAJA_HTTP_TIMEOUT_MS = 10_000;

export const ALLOWED_DARAJA_ORIGINS: ReadonlySet<string> = new Set([
  "https://sandbox.safaricom.co.ke",
  "https://api.safaricom.co.ke",
]);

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
  currency: "KES";
  status: "pending" | "succeeded" | "failed" | "refunded";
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
  findPendingByCheckoutId: (
    checkoutRequestId: string,
  ) => Promise<DarajaPendingPayment | null>;
  queryStkStatus: (checkoutRequestId: string) => Promise<DarajaStkQueryResult>;
  settlePayment: (args: {
    reference: string;
    status: "succeeded" | "failed";
    amountMinor: bigint;
    currency: "KES";
    rawResponse: Record<string, unknown>;
  }) => Promise<Record<string, unknown>>;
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
    amountMinor = parseMajorAmountToMinorBigInt(rawAmount, "KES");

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

  if (!deps.expectedToken || deps.expectedToken.trim().length < 16) {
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
    callback = parseDarajaStkCallback(parsedBody);
  } catch {
    return jsonAck(400, { error: "Invalid STK callback structure" });
  }

  const pending = await deps.findPendingByCheckoutId(callback.checkoutRequestId);
  if (!pending) {
    return jsonAck(422, { error: "Unknown checkout reference" });
  }
  if (pending.currency !== "KES") {
    return jsonAck(422, { error: "Currency mismatch" });
  }
  if (pending.status !== "pending") {
    return jsonAck(200, { ResultCode: 0, ResultDesc: "Accepted" });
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
      reference: pending.reference,
      status: targetStatus,
      amountMinor: parseMinorAmountToBigInt(pending.amountMinor, "KES"),
      currency: "KES",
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
      provider: "mpesa_ke",
      reference: pending.reference,
      outcome: "internal_error",
      status: 500,
    }));
    return jsonAck(500, { error: "Internal settlement error" });
  }
}
