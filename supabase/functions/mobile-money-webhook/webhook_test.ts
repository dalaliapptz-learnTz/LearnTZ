import {
  computeHmacSha256Hex,
  handleMobileMoneyWebhookRequest,
  normalizeMobileMoneyCallback,
  WebhookSettlementError,
  type NormalizedCallback,
} from "../_shared/mobile_money.ts";

function assertEquals(actual: unknown, expected: unknown): void {
  if (actual !== expected) {
    throw new Error(`Expected ${JSON.stringify(expected)}, got ${JSON.stringify(actual)}`);
  }
}

function assert(condition: boolean, message: string): void {
  if (!condition) throw new Error(message);
}

const TEST_SECRET = "learntz-sandbox-hmac-secret-2026";
const NOW_SEC = 1762950000;

async function signedHeaders(
  rawBody: string,
  ts: string | number = NOW_SEC,
  prefix = "",
): Promise<Record<string, string>> {
  const sig = await computeHmacSha256Hex(TEST_SECRET, `${ts}.${rawBody}`);
  return {
    "Content-Type": "application/json",
    "x-learntz-timestamp": String(ts),
    "x-learntz-signature": `${prefix}${sig}`,
  };
}

Deno.test("auth: rejects missing signature, missing/malformed timestamp, malformed/invalid signature, and skew > 300s (both past and future) without settling", async () => {
  const rawBody = JSON.stringify({
    provider: "mpesa_tz",
    reference: "LTZ-1234567890",
    status: "succeeded",
    amount: 1500000,
    currency: "TZS",
  });
  let settleCount = 0;
  const deps = {
    resolveSecret: () => TEST_SECRET,
    nowSeconds: () => NOW_SEC,
    settleWebhook: () => {
      settleCount++;
      return Promise.resolve({ ok: true });
    },
  };

  // 1. Missing signature
  const rMissingSig = await handleMobileMoneyWebhookRequest(
    new Request("https://edge.local/mobile-money-webhook/mpesa-tz", {
      method: "POST",
      headers: { "x-learntz-timestamp": String(NOW_SEC) },
      body: rawBody,
    }),
    deps,
  );
  assertEquals(rMissingSig.status, 401);

  // 2. Missing timestamp
  const sigNoTs = await computeHmacSha256Hex(TEST_SECRET, rawBody);
  const rMissingTs = await handleMobileMoneyWebhookRequest(
    new Request("https://edge.local/mobile-money-webhook/mpesa-tz", {
      method: "POST",
      headers: { "x-learntz-signature": sigNoTs },
      body: rawBody,
    }),
    deps,
  );
  assertEquals(rMissingTs.status, 401);

  // 3. Empty or malformed timestamps
  for (const badTs of ["", "   ", "abc", "1762950000.5", "-10", "0"]) {
    const sig = await computeHmacSha256Hex(TEST_SECRET, `${badTs}.${rawBody}`);
    const rBadTs = await handleMobileMoneyWebhookRequest(
      new Request("https://edge.local/mobile-money-webhook/mpesa-tz", {
        method: "POST",
        headers: { "x-learntz-timestamp": badTs, "x-learntz-signature": sig },
        body: rawBody,
      }),
      deps,
    );
    assertEquals(rBadTs.status, 401);
  }

  // 4. Malformed signature (non-hex / wrong length)
  const rMalSig = await handleMobileMoneyWebhookRequest(
    new Request("https://edge.local/mobile-money-webhook/mpesa-tz", {
      method: "POST",
      headers: { "x-learntz-timestamp": String(NOW_SEC), "x-learntz-signature": "not-hex" },
      body: rawBody,
    }),
    deps,
  );
  assertEquals(rMalSig.status, 401);

  // 5. Invalid 64-hex signature
  const rInvSig = await handleMobileMoneyWebhookRequest(
    new Request("https://edge.local/mobile-money-webhook/mpesa-tz", {
      method: "POST",
      headers: { "x-learntz-timestamp": String(NOW_SEC), "x-learntz-signature": "0".repeat(64) },
      body: rawBody,
    }),
    deps,
  );
  assertEquals(rInvSig.status, 401);

  // 6. Stale timestamp (> 300s in past)
  const staleTs = NOW_SEC - 301;
  const rStale = await handleMobileMoneyWebhookRequest(
    new Request("https://edge.local/mobile-money-webhook/tigo-pesa", {
      method: "POST",
      headers: await signedHeaders(rawBody, staleTs, "sha256="),
      body: rawBody,
    }),
    deps,
  );
  assertEquals(rStale.status, 401);

  // 7. Future-dated timestamp (> 300s in future)
  const futureTs = NOW_SEC + 301;
  const rFuture = await handleMobileMoneyWebhookRequest(
    new Request("https://edge.local/mobile-money-webhook/tigo-pesa", {
      method: "POST",
      headers: await signedHeaders(rawBody, futureTs),
      body: rawBody,
    }),
    deps,
  );
  assertEquals(rFuture.status, 401);

  assertEquals(settleCount, 0);
});

Deno.test("auth: missing provider secret fails closed with 500", async () => {
  const rawBody = JSON.stringify({
    reference: "LTZ-NO-SECRET",
    status: "succeeded",
    amount: 1500000,
    currency: "TZS",
  });
  const resp = await handleMobileMoneyWebhookRequest(
    new Request("https://edge.local/mobile-money-webhook/mpesa-tz", {
      method: "POST",
      headers: await signedHeaders(rawBody),
      body: rawBody,
    }),
    {
      resolveSecret: () => undefined,
      nowSeconds: () => NOW_SEC,
      settleWebhook: () => Promise.resolve({ ok: true }),
    },
  );
  assertEquals(resp.status, 500);
});

Deno.test("validation: GET 405, OPTIONS 200, malformed/non-object JSON 400 after auth, unsupported provider 400", async () => {
  let settleCount = 0;
  const deps = {
    resolveSecret: () => TEST_SECRET,
    nowSeconds: () => NOW_SEC,
    settleWebhook: () => {
      settleCount++;
      return Promise.resolve({ ok: true });
    },
  };

  const rGet = await handleMobileMoneyWebhookRequest(
    new Request("https://edge.local/mobile-money-webhook", { method: "GET" }),
    deps,
  );
  assertEquals(rGet.status, 405);

  const rOpt = await handleMobileMoneyWebhookRequest(
    new Request("https://edge.local/mobile-money-webhook", { method: "OPTIONS" }),
    deps,
  );
  assertEquals(rOpt.status, 200);

  // Authenticated malformed JSON -> 400
  const badJson = "{not-valid-json";
  const rBadJson = await handleMobileMoneyWebhookRequest(
    new Request("https://edge.local/mobile-money-webhook/mpesa-tz", {
      method: "POST",
      headers: await signedHeaders(badJson),
      body: badJson,
    }),
    deps,
  );
  assertEquals(rBadJson.status, 400);

  // Authenticated non-object JSON -> 400
  const arrJson = "[1,2,3]";
  const rArr = await handleMobileMoneyWebhookRequest(
    new Request("https://edge.local/mobile-money-webhook/mpesa-tz", {
      method: "POST",
      headers: await signedHeaders(arrJson),
      body: arrJson,
    }),
    deps,
  );
  assertEquals(rArr.status, 400);

  // Unsupported provider -> 400
  const badProvBody = JSON.stringify({ provider: "unknown_pay", reference: "REF1", status: "succeeded", amount: 1000, currency: "TZS" });
  const rProv = await handleMobileMoneyWebhookRequest(
    new Request("https://edge.local/mobile-money-webhook", {
      method: "POST",
      headers: await signedHeaders(badProvBody),
      body: badProvBody,
    }),
    deps,
  );
  assertEquals(rProv.status, 400);
  assertEquals(settleCount, 0);
});

Deno.test("sanitization: unexpected PostgREST/SQL failures return generic 5xx without leaking SQL, URLs, or secrets", async () => {
  const rawBody = JSON.stringify({
    reference: "LTZ-ERR-001",
    status: "succeeded",
    amount: 1500000,
    currency: "TZS",
  });
  const headers = await signedHeaders(rawBody);

  // Unexpected raw Error containing sensitive internals
  const rRawErr = await handleMobileMoneyWebhookRequest(
    new Request("https://edge.local/mobile-money-webhook/mpesa-tz", {
      method: "POST",
      headers,
      body: rawBody,
    }),
    {
      resolveSecret: () => TEST_SECRET,
      nowSeconds: () => NOW_SEC,
      settleWebhook: () =>
        Promise.reject(
          new Error("RPC failed: SQLSTATE 42703 postgres://service:secret@db.internal/postgres"),
        ),
    },
  );
  assertEquals(rRawErr.status, 500);
  const rawText = await rRawErr.text();
  assert(!rawText.includes("SQLSTATE"), "must not leak SQLSTATE");
  assert(!rawText.includes("postgres://"), "must not leak DB URL");
  assert(!rawText.includes("secret"), "must not leak secret");

  // Upstream 502 WebhookSettlementError
  const r502 = await handleMobileMoneyWebhookRequest(
    new Request("https://edge.local/mobile-money-webhook/mpesa-tz", {
      method: "POST",
      headers,
      body: rawBody,
    }),
    {
      resolveSecret: () => TEST_SECRET,
      nowSeconds: () => NOW_SEC,
      settleWebhook: () =>
        Promise.reject(
          new WebhookSettlementError(502, "Payment settlement service unavailable", "settlement_internal_error"),
        ),
    },
  );
  assertEquals(r502.status, 502);
});

Deno.test("regression: settles M-Pesa TZ, M-Pesa KE (Daraja), Airtel Money, and Tigo Pesa with timestamped HMAC and idempotency", async () => {
  const settled: NormalizedCallback[] = [];
  const seenRefs = new Set<string>();
  const deps = {
    resolveSecret: () => TEST_SECRET,
    nowSeconds: () => NOW_SEC,
    settleWebhook: (cb: NormalizedCallback) => {
      const duplicate = seenRefs.has(cb.reference);
      seenRefs.add(cb.reference);
      settled.push(cb);
      return Promise.resolve({
        ok: true,
        idempotent: duplicate,
        reference: cb.reference,
        transaction_status: cb.status,
        subscription_status: cb.status === "succeeded" ? "active" : "past_due",
      });
    },
  };

  // 1. Vodacom M-Pesa TZ + duplicate replay within skew
  const mpesaBody = JSON.stringify({
    reference: "LTZ-MPESA-TZ-01",
    ResultCode: 0,
    Amount: 1500000,
    Currency: "TZS",
    TransactionID: "MPE998877",
  });
  const mpesaHeaders = await signedHeaders(mpesaBody, NOW_SEC, "sha256=");

  const r1 = await handleMobileMoneyWebhookRequest(
    new Request("https://edge.local/mobile-money-webhook/mpesa-tz", {
      method: "POST",
      headers: mpesaHeaders,
      body: mpesaBody,
    }),
    deps,
  );
  assertEquals(r1.status, 200);
  const j1 = await r1.json();
  assertEquals(j1.idempotent, false);
  assertEquals(j1.subscription_status, "active");

  const rDup = await handleMobileMoneyWebhookRequest(
    new Request("https://edge.local/mobile-money-webhook/mpesa-tz", {
      method: "POST",
      headers: mpesaHeaders,
      body: mpesaBody,
    }),
    deps,
  );
  assertEquals(rDup.status, 200);
  assertEquals((await rDup.json()).idempotent, true);

  // 2. Safaricom Daraja M-Pesa KE envelope
  const keNormalized = normalizeMobileMoneyCallback("mpesa_ke", {
    Body: {
      stkCallback: {
        MerchantRequestID: "LTZ-KE-88",
        ResultCode: 0,
        CallbackMetadata: { Item: [{ Name: "Amount", Value: 100000 }] },
      },
    },
  });
  assertEquals(keNormalized.reference, "LTZ-KE-88");
  assertEquals(keNormalized.amount, 100000);
  assertEquals(keNormalized.currency, "KES");
  assertEquals(keNormalized.status, "succeeded");

  // 3. Airtel Money nested transaction envelope (failed)
  const airtelBody = JSON.stringify({
    transaction: { id: "LTZ-AIRTEL-01", status_code: "TF", amount: 1500000, currency: "TZS" },
  });
  const rAirtel = await handleMobileMoneyWebhookRequest(
    new Request("https://edge.local/mobile-money-webhook?provider=airtel_money", {
      method: "POST",
      headers: await signedHeaders(airtelBody),
      body: airtelBody,
    }),
    deps,
  );
  assertEquals(rAirtel.status, 200);
  assertEquals((await rAirtel.json()).transaction_status, "failed");

  // 4. Tigo Pesa (succeeded)
  const tigoBody = JSON.stringify({
    provider: "tigo_pesa",
    reference: "LTZ-TIGO-01",
    status: "succeeded",
    amount: 1500000,
    currency: "TZS",
  });
  const rTigo = await handleMobileMoneyWebhookRequest(
    new Request("https://edge.local/mobile-money-webhook", {
      method: "POST",
      headers: await signedHeaders(tigoBody),
      body: tigoBody,
    }),
    deps,
  );
  assertEquals(rTigo.status, 200);
  assertEquals((await rTigo.json()).subscription_status, "active");
  assertEquals(settled.length, 4);
});
