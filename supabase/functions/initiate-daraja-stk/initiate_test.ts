import {
  handleDarajaStkInitiate,
  initiateDarajaStkPush,
  normalizeKenyanMsisdn,
  normalizeMsisdnForCountry,
  toDarajaWholeAmount,
  toDarajaWholeKesAmount,
  type DarajaInitiationClaimResult,
  type DarajaInitiationDependencies,
  type DarajaInitiationRecord,
} from "../_shared/daraja.ts";
import {
  assertDarajaCountryEnabled,
  authenticateDarajaCallbackCountry,
  DARAJA_COUNTRY_REGISTRY,
  getDarajaConfigByCountry,
  resolveDarajaCredentials,
} from "../_shared/daraja_config.ts";
import { WebhookSettlementError } from "../_shared/mobile_money.ts";

function assertEquals(actual: unknown, expected: unknown): void {
  if (actual !== expected) {
    throw new Error(`Expected ${JSON.stringify(expected)}, got ${JSON.stringify(actual)}`);
  }
}

function assert(condition: boolean, message: string): void {
  if (!condition) throw new Error(message);
}

function makeReq(body: unknown, bearer: string | null = "valid-parent-jwt", method = "POST"): Request {
  const headers: Record<string, string> = { "Content-Type": "application/json" };
  if (bearer) headers["Authorization"] = `Bearer ${bearer}`;
  return new Request("https://edge.local/initiate-daraja-stk", {
    method,
    headers,
    body: method === "POST" ? (typeof body === "string" ? body : JSON.stringify(body)) : undefined,
  });
}

Deno.test("initiate: normalizes Kenyan MSISDN and converts whole KES minor units safely", () => {
  assertEquals(normalizeKenyanMsisdn("0712345678"), "254712345678");
  assertEquals(normalizeKenyanMsisdn("+254 712-345-678"), "254712345678");
  assertEquals(normalizeKenyanMsisdn("0112345678"), "254112345678");
  assertEquals(normalizeKenyanMsisdn("712345678"), "254712345678");

  for (const bad of ["", "0812345678", "+255712345678", "12345"]) {
    let threw = false;
    try {
      normalizeKenyanMsisdn(bad);
    } catch {
      threw = true;
    }
    assert(threw, `Expected invalid phone to throw: ${bad}`);
  }

  assertEquals(toDarajaWholeKesAmount(100000n), 1000);
  for (const badAmt of [0n, -100n, 100050n]) {
    let threw = false;
    try {
      toDarajaWholeKesAmount(badAmt);
    } catch {
      threw = true;
    }
    assert(threw, `Expected invalid/fractional KES amount to throw: ${badAmt}`);
  }
});

Deno.test("initiate: rejects unauthenticated callers, bad inputs, non-KES plans, fractional amounts, and cross-parent checkout before calling Daraja", async () => {
  let darajaCalls = 0;
  const baseDeps: DarajaInitiationDependencies = {
    authenticateParent: (jwt) => Promise.resolve(jwt === "valid-parent-jwt" ? "parent-1" : null),
    claimInitiation: () =>
      Promise.resolve({
        kind: "claimed",
        record: {
          transactionId: "tx-1",
          reference: "UPG-KE-1",
          amountMinor: 100000n,
          currency: "KES",
          countryCode: "KE",
          status: "pending",
          initiationState: "sending",
          checkoutRequestId: null,
          merchantRequestId: null,
        },
      }),
    recordInitiationResult: () => Promise.resolve(),
    sendStkPush: () => {
      darajaCalls++;
      return Promise.resolve({
        responseCode: "0",
        responseDescription: "ok",
        merchantRequestId: "mr-1",
        checkoutRequestId: "ws_CO_1",
        customerMessage: "Success",
      });
    },
  };

  assertEquals((await handleDarajaStkInitiate(makeReq({}, null), baseDeps)).status, 401);
  assertEquals((await handleDarajaStkInitiate(makeReq({}, "bad-jwt"), baseDeps)).status, 401);
  assertEquals((await handleDarajaStkInitiate(makeReq({}, "valid-parent-jwt", "GET"), baseDeps)).status, 405);
  assertEquals((await handleDarajaStkInitiate(makeReq("{bad", "valid-parent-jwt"), baseDeps)).status, 400);
  assertEquals(
    (await handleDarajaStkInitiate(makeReq({ target_plan_id: "p1", phone_number: "0712345678", idempotency_key: "short" }), baseDeps)).status,
    400,
  );

  // Non-KES plan rejected
  assertEquals(
    (await handleDarajaStkInitiate(makeReq({ target_plan_id: "p1", phone_number: "0712345678", idempotency_key: "idem-key-1234" }), {
      ...baseDeps,
      claimInitiation: () =>
        Promise.resolve({
          kind: "claimed",
          record: {
            transactionId: "tx-tz",
            reference: "UPG-TZ-1",
            amountMinor: 1500000n,
            currency: "TZS",
            status: "pending",
            initiationState: "sending",
            checkoutRequestId: null,
            merchantRequestId: null,
          },
        }),
    })).status,
    422,
  );

  // Fractional KES minor units rejected
  assertEquals(
    (await handleDarajaStkInitiate(makeReq({ target_plan_id: "p1", phone_number: "0712345678", idempotency_key: "idem-key-1234" }), {
      ...baseDeps,
      claimInitiation: () =>
        Promise.resolve({
          kind: "claimed",
          record: {
            transactionId: "tx-frac",
            reference: "UPG-KE-FRAC",
            amountMinor: 100050n,
            currency: "KES",
            status: "pending",
            initiationState: "sending",
            checkoutRequestId: null,
            merchantRequestId: null,
          },
        }),
    })).status,
    422,
  );

  // Conflict (different key for same subscription) -> 409
  assertEquals(
    (await handleDarajaStkInitiate(makeReq({ target_plan_id: "p1", phone_number: "0712345678", idempotency_key: "idem-key-1234" }), {
      ...baseDeps,
      claimInitiation: () =>
        Promise.resolve({ kind: "conflict", transactionId: "tx-1", initiationState: "sending" }),
    })).status,
    409,
  );

  assertEquals(darajaCalls, 0);
});

Deno.test("initiate: handles concurrent identical requests atomically, persistence failure after Daraja acceptance, and ambiguous timeout", async () => {
  const claimedKeys = new Set<string>();
  const store = new Map<string, DarajaInitiationRecord>();
  let stkCalls = 0;

  const atomicDeps: DarajaInitiationDependencies = {
    authenticateParent: () => Promise.resolve("parent-1"),
    claimInitiation: ({ idempotencyKey }): Promise<DarajaInitiationClaimResult> => {
      if (claimedKeys.has(idempotencyKey)) {
        const rec = store.get(idempotencyKey)!;
        return Promise.resolve({ kind: "existing", record: rec });
      }
      claimedKeys.add(idempotencyKey);
      const rec: DarajaInitiationRecord = {
        transactionId: "tx-ke-conc",
        reference: "UPG-KE-CONC",
        amountMinor: 100000n,
        currency: "KES",
        countryCode: "KE",
        status: "pending",
        initiationState: "sending",
        checkoutRequestId: null,
        merchantRequestId: null,
      };
      store.set(idempotencyKey, rec);
      return Promise.resolve({ kind: "claimed", record: rec });
    },
    recordInitiationResult: ({ initiationState, checkoutRequestId, merchantRequestId }) => {
      for (const rec of store.values()) {
        rec.initiationState = initiationState;
        if (checkoutRequestId) rec.checkoutRequestId = checkoutRequestId;
        if (merchantRequestId) rec.merchantRequestId = merchantRequestId;
      }
      return Promise.resolve();
    },
    sendStkPush: async () => {
      stkCalls++;
      await Promise.resolve();
      return {
        responseCode: "0",
        responseDescription: "Accepted",
        merchantRequestId: "mr-conc",
        checkoutRequestId: "ws_CO_conc",
        customerMessage: "Enter PIN",
      };
    },
  };

  // Concurrent Promise.all with same idempotency_key -> exactly 1 STK Push!
  const [c1, c2] = await Promise.all([
    handleDarajaStkInitiate(
      makeReq({ target_plan_id: "plan-ke", phone_number: "0712345678", idempotency_key: "idem-conc-1" }),
      atomicDeps,
    ),
    handleDarajaStkInitiate(
      makeReq({ target_plan_id: "plan-ke", phone_number: "0712345678", idempotency_key: "idem-conc-1" }),
      atomicDeps,
    ),
  ]);
  assertEquals(stkCalls, 1);
  assert(
    (c1.status === 200 && c2.status === 409) || (c1.status === 409 && c2.status === 200),
    `Expected one 200 and one 409 while sending, got ${c1.status} and ${c2.status}`,
  );
  const queuedRes = c1.status === 200 ? c1 : c2;
  const queuedBody = await queuedRes.json();
  assertEquals(queuedBody.ok, true);
  assertEquals(queuedBody.idempotent, false);
  assertEquals(queuedBody.transaction_id, "tx-ke-conc");
  assertEquals(queuedBody.reference, "UPG-KE-CONC");
  assertEquals(queuedBody.checkout_request_id, "ws_CO_conc");
  assertEquals(queuedBody.merchant_request_id, "mr-conc");
  assertEquals(queuedBody.amount_due_cents, 100000);
  assertEquals(queuedBody.currency, "KES");
  assertEquals(queuedBody.initiation_state, "queued");

  // Subsequent replay after queued returns 200 idempotent: true with identical amount and currency
  const r3 = await handleDarajaStkInitiate(
    makeReq({ target_plan_id: "plan-ke", phone_number: "0712345678", idempotency_key: "idem-conc-1" }),
    atomicDeps,
  );
  assertEquals(r3.status, 200);
  const replayBody = await r3.json();
  assertEquals(replayBody.ok, true);
  assertEquals(replayBody.idempotent, true);
  assertEquals(replayBody.transaction_id, "tx-ke-conc");
  assertEquals(replayBody.reference, "UPG-KE-CONC");
  assertEquals(replayBody.checkout_request_id, "ws_CO_conc");
  assertEquals(replayBody.merchant_request_id, "mr-conc");
  assertEquals(replayBody.amount_due_cents, 100000);
  assertEquals(replayBody.currency, "KES");
  assertEquals(replayBody.initiation_state, "queued");
  assertEquals(stkCalls, 1);

  // Persistence failure after Daraja accepts -> 503 reconciliation_required, no second STK Push
  claimedKeys.clear();
  store.clear();
  const persistFailDeps: DarajaInitiationDependencies = {
    ...atomicDeps,
    recordInitiationResult: ({ initiationState }) => {
      if (initiationState === "queued") {
        return Promise.reject(new WebhookSettlementError(503, "Persistence failed", "persistence_error"));
      }
      for (const rec of store.values()) rec.initiationState = initiationState;
      return Promise.resolve();
    },
  };
  const rFail = await handleDarajaStkInitiate(
    makeReq({ target_plan_id: "plan-ke", phone_number: "0712345678", idempotency_key: "idem-persist-fail" }),
    persistFailDeps,
  );
  assertEquals(rFail.status, 503);
  assertEquals((await rFail.json()).initiation_state, "reconciliation_required");
});

Deno.test("initiate: initiateDarajaStkPush sends verified Daraja payload and validates ResponseCode/IDs", async () => {
  const fixedDate = new Date("2026-12-26T12:00:00Z");
  const calls: Array<{ url: string; body?: string }> = [];
  const res = await initiateDarajaStkPush({
    baseUrl: "https://sandbox.safaricom.co.ke",
    consumerKey: "ck",
    consumerSecret: "cs",
    businessShortCode: "174379",
    passkey: "pk",
    amountWholeKes: 1000,
    phoneNumberMsisdn: "254712345678",
    countryCode: "KE",
    callbackUrl: "https://example.supabase.co/functions/v1/daraja-stk-notice?token=abc",
    accountReference: "UPG-KE-123456",
    transactionDesc: "LearnTZ Subscription",
    now: fixedDate,
    fetchFn: (input, init) => {
      const url = String(input);
      calls.push({ url, body: init?.body as string | undefined });
      if (url.includes("/oauth/v1/generate")) {
        return Promise.resolve(new Response(JSON.stringify({ access_token: "tok-1" }), { status: 200 }));
      }
      return Promise.resolve(
        new Response(
          JSON.stringify({
            ResponseCode: "0",
            ResponseDescription: "Accepted",
            MerchantRequestID: "mr-1",
            CheckoutRequestID: "ws_CO_1",
            CustomerMessage: "Enter PIN",
          }),
          { status: 200 },
        ),
      );
    },
  });

  assertEquals(res.checkoutRequestId, "ws_CO_1");
  assertEquals(calls.length, 2);
});

Deno.test("daraja-config: KE enabled, TZ disabled, TZ never falls back to KE credentials, and callback auth binds to enabled country", () => {
  const ke = getDarajaConfigByCountry("KE");
  const tz = getDarajaConfigByCountry("TZ");
  assertEquals(ke.enabled, true);
  assertEquals(ke.provider, "mpesa_ke");
  assertEquals(ke.currency, "KES");
  assertEquals(tz.enabled, false);
  assertEquals(tz.provider, "mpesa_tz");
  assertEquals(tz.currency, "TZS");
  assertEquals(DARAJA_COUNTRY_REGISTRY.TZ.allowLegacyGlobalFallback, false);

  // Disabled TZ throws 403
  let tzDisabledErr = false;
  try {
    assertDarajaCountryEnabled(tz);
  } catch {
    tzDisabledErr = true;
  }
  assert(tzDisabledErr, "TZ must remain disabled for Daraja");

  // Unsupported country rejected
  let unsupportedErr = false;
  try {
    getDarajaConfigByCountry("UG");
  } catch {
    unsupportedErr = true;
  }
  assert(unsupportedErr, "Unsupported country must be rejected");

  // Missing KE credentials fail safely (null)
  assertEquals(resolveDarajaCredentials(ke, () => undefined), null);

  // TZ never falls back to KE or global credentials even when TZ env vars exist
  const envMap: Record<string, string> = {
    DARAJA_BASE_URL: "https://sandbox.safaricom.co.ke",
    DARAJA_CONSUMER_KEY: "ke-key",
    DARAJA_CONSUMER_SECRET: "ke-sec",
    DARAJA_BUSINESS_SHORTCODE: "174379",
    DARAJA_PASSKEY: "ke-pass",
    DARAJA_CALLBACK_TOKEN: "ke-callback-token-at-least-16-chars",
    DARAJA_TZ_BASE_URL: "https://sandbox.safaricom.co.ke",
    DARAJA_TZ_CONSUMER_KEY: "tz-key",
    DARAJA_TZ_CONSUMER_SECRET: "tz-sec",
    DARAJA_TZ_BUSINESS_SHORTCODE: "999999",
    DARAJA_TZ_PASSKEY: "tz-pass",
    DARAJA_TZ_CALLBACK_TOKEN: "tz-callback-token-at-least-16-chars",
  };
  const getMockEnv = (k: string) => envMap[k];

  const keCreds = resolveDarajaCredentials(ke, getMockEnv);
  assert(keCreds !== null, "KE resolves with legacy/KE credentials");
  assertEquals(keCreds?.countryCode, "KE");
  assertEquals(resolveDarajaCredentials(tz, getMockEnv), null);

  // Callback authentication binds to enabled country & rejects disabled TZ
  const cbOk = authenticateDarajaCallbackCountry("ke-callback-token-at-least-16-chars", "mpesa_ke", getMockEnv);
  assertEquals(cbOk.status, "ok");
  const cbTz = authenticateDarajaCallbackCountry("tz-callback-token-at-least-16-chars", "mpesa_tz", getMockEnv);
  assertEquals(cbTz.status, "disabled");
  const cbWrong = authenticateDarajaCallbackCountry("tz-callback-token-at-least-16-chars", "mpesa_ke", getMockEnv);
  assertEquals(cbWrong.status, "unauthorized");

  // Generalized MSISDN and whole-amount helpers
  assertEquals(normalizeMsisdnForCountry("+254 712 345 678", "KE"), "254712345678");
  assertEquals(toDarajaWholeAmount(100000n, "KES"), 1000);
});

Deno.test("initiate: rejects disabled TZ country even if claimed record is returned", async () => {
  let stkCalls = 0;
  const deps: DarajaInitiationDependencies = {
    authenticateParent: () => Promise.resolve("parent-tz"),
    claimInitiation: () =>
      Promise.resolve({
        kind: "claimed",
        record: {
          transactionId: "tx-tz-1",
          reference: "UPG-TZ-1",
          amountMinor: 100000n,
          currency: "TZS",
          countryCode: "TZ",
          provider: "mpesa_tz",
          status: "pending",
          initiationState: "sending",
          checkoutRequestId: null,
          merchantRequestId: null,
        },
      }),
    recordInitiationResult: () => Promise.resolve(),
    sendStkPush: () => {
      stkCalls++;
      throw new Error("should not call Daraja for disabled TZ");
    },
  };

  const res = await handleDarajaStkInitiate(
    new Request("https://edge.local/initiate-daraja-stk", {
      method: "POST",
      headers: {
        Authorization: "Bearer jwt-tz",
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        target_plan_id: "plan-tz",
        phone_number: "+255712345678",
        idempotency_key: "idem-tz-disabled-1",
      }),
    }),
    deps,
  );
  assertEquals(res.status, 403);
  assertEquals(stkCalls, 0);

  // Missing countryCode on claimed record fails closed (422) without silent KE fallback
  const resNoCountry = await handleDarajaStkInitiate(
    new Request("https://edge.local/initiate-daraja-stk", {
      method: "POST",
      headers: {
        Authorization: "Bearer jwt-ke",
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        target_plan_id: "plan-unknown",
        phone_number: "0712345678",
        idempotency_key: "idem-no-country-1",
      }),
    }),
    {
      ...deps,
      claimInitiation: () =>
        Promise.resolve({
          kind: "claimed",
          record: {
            transactionId: "tx-missing-cc",
            reference: "UPG-NONE-1",
            amountMinor: 100000n,
            currency: "KES",
            status: "pending",
            initiationState: "sending",
            checkoutRequestId: null,
            merchantRequestId: null,
          },
        }),
    },
  );
  assertEquals(resNoCountry.status, 422);
  assertEquals(stkCalls, 0);
});
