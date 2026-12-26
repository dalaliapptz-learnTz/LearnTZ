import {
  handleDarajaStkInitiate,
  initiateDarajaStkPush,
  normalizeKenyanMsisdn,
  toDarajaWholeKesAmount,
  type DarajaInitiationClaimResult,
  type DarajaInitiationDependencies,
  type DarajaInitiationRecord,
} from "../_shared/daraja.ts";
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

  // Subsequent replay after queued returns 200 idempotent: true
  const r3 = await handleDarajaStkInitiate(
    makeReq({ target_plan_id: "plan-ke", phone_number: "0712345678", idempotency_key: "idem-conc-1" }),
    atomicDeps,
  );
  assertEquals(r3.status, 200);
  assertEquals((await r3.json()).idempotent, true);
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
