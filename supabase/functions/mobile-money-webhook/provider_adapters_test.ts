import {
  MAX_POSTGRES_BIGINT,
  parseMajorAmountToMinorBigInt,
  parseMinorAmountToBigInt,
} from "../_shared/currency.ts";
import { handleMobileMoneyWebhookRequest } from "../_shared/mobile_money.ts";
import {
  buildSignedInternalWebhookHeaders,
  handleProviderCallback,
  UNVERIFIED_PROVIDER_ADAPTERS,
  type NormalizedPaymentEvent,
  type ProviderCallbackAdapter,
} from "../_shared/provider_adapters.ts";

function assertEquals(actual: unknown, expected: unknown): void {
  if (actual !== expected) {
    throw new Error(`Expected ${JSON.stringify(expected)}, got ${JSON.stringify(actual)}`);
  }
}

function assert(condition: boolean, message: string): void {
  if (!condition) throw new Error(message);
}

function assertThrows(fn: () => unknown, message: string): void {
  let threw = false;
  try {
    fn();
  } catch {
    threw = true;
  }
  if (!threw) throw new Error(`Expected throw: ${message}`);
}

Deno.test("currency: deterministic major-to-minor BigInt conversion rejects precision overflow, zero, negatives, exponents, and unsupported currencies", () => {
  assertEquals(parseMajorAmountToMinorBigInt("15000", "TZS"), 1500000n);
  assertEquals(parseMajorAmountToMinorBigInt("15000.5", "tzs"), 1500050n);
  assertEquals(parseMajorAmountToMinorBigInt("0.01", "KES"), 1n);
  assertEquals(parseMajorAmountToMinorBigInt(1000, "KES"), 100000n);
  assertEquals(parseMinorAmountToBigInt("1500000", "TZS"), 1500000n);
  assertEquals(parseMinorAmountToBigInt(MAX_POSTGRES_BIGINT, "TZS"), MAX_POSTGRES_BIGINT);

  assertThrows(() => parseMajorAmountToMinorBigInt("150.123", "TZS"), "excess precision");
  assertThrows(() => parseMajorAmountToMinorBigInt("0", "TZS"), "zero");
  assertThrows(() => parseMajorAmountToMinorBigInt("-100", "KES"), "negative");
  assertThrows(() => parseMajorAmountToMinorBigInt("1e5", "TZS"), "scientific notation");
  assertThrows(() => parseMajorAmountToMinorBigInt("9223372036854775808", "TZS"), "bigint overflow");
  assertThrows(() => parseMajorAmountToMinorBigInt("100", "XYZ"), "unsupported currency");
  assertThrows(() => parseMinorAmountToBigInt(0n, "TZS"), "zero minor");
  assertThrows(() => parseMinorAmountToBigInt(-5n, "TZS"), "negative minor");
});

Deno.test("adapters: unknown provider and all UNVERIFIED placeholders fail closed without settling", async () => {
  let settleCalls = 0;
  const deps = {
    adapters: UNVERIFIED_PROVIDER_ADAPTERS,
    verifyCorrelation: () => Promise.resolve({ ok: true as const }),
    settle: () => {
      settleCalls++;
      return Promise.resolve({ ok: true });
    },
  };

  const rUnknown = await handleProviderCallback(
    new Request("https://edge.local/callback/unknown_pay", { method: "POST", body: "{}" }),
    deps,
  );
  assertEquals(rUnknown.status, 400);

  for (const slug of ["mpesa-tz", "mpesa-ke", "airtel-money", "tigo-pesa"]) {
    const r = await handleProviderCallback(
      new Request(`https://edge.local/callback/${slug}`, { method: "POST", body: "{bad-json" }),
      deps,
    );
    assertEquals(r.status, 501);
  }
  assertEquals(settleCalls, 0);
});

Deno.test("adapters: enforces auth before JSON parse, rejects bad normalization/correlation, and sanitizes settlement errors", async () => {
  let settleCalls = 0;
  const syntheticAdapter: ProviderCallbackAdapter = {
    provider: "airtel_money",
    verificationStatus: "VERIFIED",
    authenticate(ctx) {
      const sig = ctx.headers.get("x-test-auth");
      if (!sig) return Promise.resolve({ ok: false, statusCode: 401, reason: "Missing auth" });
      if (sig !== "valid-sig") return Promise.resolve({ ok: false, statusCode: 403, reason: "Invalid auth" });
      return Promise.resolve({ ok: true, verifiedAt: "2026-12-26T00:00:00Z", method: "synthetic" });
    },
    normalize(payload): NormalizedPaymentEvent {
      const status = String(payload.status ?? "");
      if (!["succeeded", "failed", "refunded"].includes(status)) {
        throw new Error("Unsupported status");
      }
      return {
        provider: "airtel_money",
        providerTransactionId: String(payload.txId ?? ""),
        learnTzPaymentReference: String(payload.ref ?? ""),
        amountMinor: parseMajorAmountToMinorBigInt(String(payload.amount ?? "0"), String(payload.currency ?? "")),
        currency: String(payload.currency ?? "").toUpperCase(),
        status: status as "succeeded" | "failed" | "refunded",
        occurredAt: null,
        providerEventId: payload.eventId ? String(payload.eventId) : null,
      };
    },
  };

  const baseDeps = {
    adapters: { airtel_money: syntheticAdapter },
    verifyCorrelation: (ev: NormalizedPaymentEvent) =>
      Promise.resolve(
        ev.learnTzPaymentReference === "UPG-VALID-001"
          ? { ok: true as const }
          : { ok: false as const, reason: "No matching pending tx" },
      ),
    settle: () => {
      settleCalls++;
      return Promise.resolve({ ok: true });
    },
  };

  // Missing auth & invalid auth fail before JSON parse
  const r401 = await handleProviderCallback(
    new Request("https://edge.local/cb/airtel-money", { method: "POST", body: "{not-json" }),
    baseDeps,
  );
  assertEquals(r401.status, 401);

  const r403 = await handleProviderCallback(
    new Request("https://edge.local/cb/airtel-money", {
      method: "POST",
      headers: { "x-test-auth": "wrong" },
      body: "{not-json",
    }),
    baseDeps,
  );
  assertEquals(r403.status, 403);

  // Authenticated malformed JSON -> 400
  const rBadJson = await handleProviderCallback(
    new Request("https://edge.local/cb/airtel-money", {
      method: "POST",
      headers: { "x-test-auth": "valid-sig" },
      body: "{not-json",
    }),
    baseDeps,
  );
  assertEquals(rBadJson.status, 400);

  // Missing txId, missing ref, unsupported status, invalid currency -> 400
  for (const body of [
    { txId: "", ref: "UPG-VALID-001", amount: "15000", currency: "TZS", status: "succeeded" },
    { txId: "TX1", ref: "", amount: "15000", currency: "TZS", status: "succeeded" },
    { txId: "TX1", ref: "UPG-VALID-001", amount: "15000", currency: "TZS", status: "pending" },
    { txId: "TX1", ref: "UPG-VALID-001", amount: "15000", currency: "ZZZ", status: "succeeded" },
  ]) {
    const r = await handleProviderCallback(
      new Request("https://edge.local/cb/airtel-money", {
        method: "POST",
        headers: { "x-test-auth": "valid-sig" },
        body: JSON.stringify(body),
      }),
      baseDeps,
    );
    assertEquals(r.status, 400);
  }

  // Correlation mismatch -> 422
  const rCorr = await handleProviderCallback(
    new Request("https://edge.local/cb/airtel-money", {
      method: "POST",
      headers: { "x-test-auth": "valid-sig" },
      body: JSON.stringify({ txId: "TX1", ref: "UPG-UNKNOWN", amount: "15000", currency: "TZS", status: "succeeded" }),
    }),
    baseDeps,
  );
  assertEquals(rCorr.status, 422);
  assertEquals(settleCalls, 0);

  // Settlement SQL error is sanitized (500)
  const rLeak = await handleProviderCallback(
    new Request("https://edge.local/cb/airtel-money", {
      method: "POST",
      headers: { "x-test-auth": "valid-sig" },
      body: JSON.stringify({ txId: "TX1", ref: "UPG-VALID-001", amount: "15000", currency: "TZS", status: "succeeded" }),
    }),
    {
      ...baseDeps,
      settle: () => Promise.reject(new Error("SQLSTATE 42501 secret=abc raw_payload")),
    },
  );
  assertEquals(rLeak.status, 500);
  const leakBody = await rLeak.text();
  assert(!leakBody.includes("SQLSTATE"), "must not leak SQLSTATE");
  assert(!leakBody.includes("secret=abc"), "must not leak secret");
});

Deno.test("gateway: buildSignedInternalWebhookHeaders integrates with handleMobileMoneyWebhookRequest and preserves duplicate/out-of-order contract", async () => {
  const gatewaySecret = "internal-gateway-hmac-secret";
  const nowSec = 1762950000;
  const seen = new Map<string, string>();

  const payload = JSON.stringify({
    provider: "mpesa_tz",
    reference: "UPG-GW-001",
    status: "succeeded",
    amount: 1500000,
    currency: "TZS",
  });
  const headers = await buildSignedInternalWebhookHeaders(gatewaySecret, payload, nowSec);

  const settleDeps = {
    resolveSecret: () => gatewaySecret,
    nowSeconds: () => nowSec,
    settleWebhook: (cb: { reference: string; status: string }) => {
      const prev = seen.get(cb.reference);
      if (prev) {
        return Promise.resolve({ ok: true, idempotent: true, transaction_status: prev });
      }
      seen.set(cb.reference, cb.status);
      return Promise.resolve({ ok: true, idempotent: false, transaction_status: cb.status });
    },
  };

  const r1 = await handleMobileMoneyWebhookRequest(
    new Request("https://edge.local/mobile-money-webhook", { method: "POST", headers, body: payload }),
    settleDeps,
  );
  assertEquals(r1.status, 200);
  assertEquals((await r1.json()).idempotent, false);

  // Duplicate / out-of-order replay returns idempotent: true with original terminal status
  const r2 = await handleMobileMoneyWebhookRequest(
    new Request("https://edge.local/mobile-money-webhook", { method: "POST", headers, body: payload }),
    settleDeps,
  );
  assertEquals(r2.status, 200);
  const j2 = await r2.json();
  assertEquals(j2.idempotent, true);
  assertEquals(j2.transaction_status, "succeeded");
});
