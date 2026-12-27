import {
  DARAJA_TERMINAL_FAILURE_CODES,
  formatDarajaTimestamp,
  handleDarajaStkNotice,
  MAX_DARAJA_CALLBACK_BYTES,
  queryDarajaStkPush,
  toSafeRpcAmount,
  validateDarajaBaseUrl,
  type DarajaNoticeDependencies,
  type DarajaPendingPayment,
  type DarajaStkQueryResult,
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

const VALID_TOKEN = "daraja-qa-secret-token-2026-high-entropy";
const VALID_MERCHANT_ID = "29115-34620561-1";

function makeSuccessPayload(amountMajor: number | string = 1000, checkoutId = "ws_CO_12345") {
  return {
    Body: {
      stkCallback: {
        MerchantRequestID: "29115-34620561-1",
        CheckoutRequestID: checkoutId,
        ResultCode: 0,
        ResultDesc: "The service request is processed successfully.",
        CallbackMetadata: {
          Item: [
            { Name: "Amount", Value: amountMajor },
            { Name: "MpesaReceiptNumber", Value: "SJ12ABC3DE" },
            { Name: "TransactionDate", Value: 20261226150000 },
            { Name: "PhoneNumber", Value: 254712345678 },
          ],
        },
      },
    },
  };
}

function makeFailPayload(resultCode = 1032, checkoutId = "ws_CO_12345") {
  return {
    Body: {
      stkCallback: {
        MerchantRequestID: "29115-34620561-1",
        CheckoutRequestID: checkoutId,
        ResultCode: resultCode,
        ResultDesc: "Request cancelled by user",
      },
    },
  };
}

function makeReq(
  body: string,
  token: string | null = VALID_TOKEN,
  method = "POST",
  contentType = "application/json",
): Request {
  const url = token !== null
    ? `https://edge.local/daraja-stk-notice?token=${encodeURIComponent(token)}`
    : "https://edge.local/daraja-stk-notice";
  return new Request(url, {
    method,
    headers: { "Content-Type": contentType },
    body: method === "POST" ? body : undefined,
  });
}

Deno.test("daraja: rejects missing/invalid token, wrong method, wrong content-type, oversized body, and malformed JSON before query/settlement", async () => {
  let queryCalls = 0;
  let settleCalls = 0;
  const deps: DarajaNoticeDependencies = {
    expectedToken: VALID_TOKEN,
    expectedCountryCode: "KE",
    expectedProvider: "mpesa_ke",
    expectedCurrency: "KES",
    findPendingByCheckoutId: () =>
      Promise.resolve({
        reference: "UPG-KE-1",
        amountMinor: 100000n,
        currency: "KES",
        status: "pending",
        merchantRequestId: VALID_MERCHANT_ID,
      }),
    queryStkStatus: () => {
      queryCalls++;
      return Promise.resolve({
        responseCode: "0",
        resultCode: "0",
        resultDesc: "ok",
        checkoutRequestId: "ws_CO_12345",
        merchantRequestId: VALID_MERCHANT_ID,
      });
    },
    settlePayment: () => {
      settleCalls++;
      return Promise.resolve({ ok: true });
    },
  };

  assertEquals((await handleDarajaStkNotice(makeReq("{}", null), deps)).status, 401);
  assertEquals((await handleDarajaStkNotice(makeReq("{}", "wrong-token"), deps)).status, 401);
  assertEquals((await handleDarajaStkNotice(makeReq("{}", VALID_TOKEN, "GET"), deps)).status, 405);
  assertEquals((await handleDarajaStkNotice(makeReq("{}", VALID_TOKEN, "OPTIONS"), deps)).status, 200);
  assertEquals(
    (await handleDarajaStkNotice(makeReq("{}", VALID_TOKEN, "POST", "text/plain"), deps)).status,
    415,
  );
  assertEquals((await handleDarajaStkNotice(makeReq("", VALID_TOKEN), deps)).status, 413);
  assertEquals(
    (await handleDarajaStkNotice(makeReq("x".repeat(MAX_DARAJA_CALLBACK_BYTES + 1), VALID_TOKEN), deps)).status,
    413,
  );
  assertEquals((await handleDarajaStkNotice(makeReq("{bad", VALID_TOKEN), deps)).status, 400);
  assertEquals((await handleDarajaStkNotice(makeReq("{}", VALID_TOKEN), deps)).status, 400);

  // Unconfigured token fails closed (500)
  assertEquals(
    (await handleDarajaStkNotice(makeReq("{}", VALID_TOKEN), { ...deps, expectedToken: undefined })).status,
    500,
  );
  assertEquals(queryCalls, 0);
  assertEquals(settleCalls, 0);
});

Deno.test("daraja: unknown CheckoutRequestID and amount mismatch fail before query/settlement", async () => {
  let queryCalls = 0;
  let settleCalls = 0;

  const rUnknown = await handleDarajaStkNotice(
    makeReq(JSON.stringify(makeSuccessPayload(1000))),
    {
      expectedToken: VALID_TOKEN,
      expectedCountryCode: "KE",
      expectedProvider: "mpesa_ke",
      expectedCurrency: "KES",
      findPendingByCheckoutId: () => Promise.resolve(null),
      queryStkStatus: () => {
        queryCalls++;
        throw new Error("should not query");
      },
      settlePayment: () => {
        settleCalls++;
        return Promise.resolve({});
      },
    },
  );
  assertEquals(rUnknown.status, 422);

  const rMismatch = await handleDarajaStkNotice(
    makeReq(JSON.stringify(makeSuccessPayload(500))), // 500 KES != 1000 KES pending
    {
      expectedToken: VALID_TOKEN,
      expectedCountryCode: "KE",
      expectedProvider: "mpesa_ke",
      expectedCurrency: "KES",
      findPendingByCheckoutId: () =>
        Promise.resolve({
          reference: "UPG-KE-1",
          amountMinor: 100000n,
          currency: "KES",
          status: "pending",
          merchantRequestId: VALID_MERCHANT_ID,
        }),
      queryStkStatus: () => {
        queryCalls++;
        throw new Error("should not query");
      },
      settlePayment: () => {
        settleCalls++;
        return Promise.resolve({});
      },
    },
  );
  assertEquals(rMismatch.status, 422);
  assertEquals(queryCalls, 0);
  assertEquals(settleCalls, 0);
});

Deno.test("daraja: reconciles callback with mandatory stkpushquery for success, pending (4999), failure, and spoofed mismatch", async () => {
  const settled: Array<{ reference: string; status: string; amountMinor: bigint }> = [];
  const basePending: DarajaPendingPayment = {
    reference: "UPG-KE-1000",
    amountMinor: 100000n, // 1000.00 KES
    currency: "KES",
    status: "pending",
    merchantRequestId: VALID_MERCHANT_ID,
  };

  // 1. Confirmed success (callback 0 + query "0")
  const rOk = await handleDarajaStkNotice(makeReq(JSON.stringify(makeSuccessPayload(1000))), {
    expectedToken: VALID_TOKEN,
    expectedCountryCode: "KE",
    expectedProvider: "mpesa_ke",
    expectedCurrency: "KES",
    findPendingByCheckoutId: () => Promise.resolve(basePending),
    queryStkStatus: () =>
      Promise.resolve({
        responseCode: "0",
        resultCode: "0",
        resultDesc: "Success",
        checkoutRequestId: "ws_CO_12345",
        merchantRequestId: VALID_MERCHANT_ID,
      }),
    settlePayment: (args) => {
      settled.push(args);
      return Promise.resolve({ ok: true });
    },
  });
  assertEquals(rOk.status, 200);
  assertEquals(settled.length, 1);
  assertEquals(settled[0].status, "succeeded");
  assertEquals(settled[0].amountMinor, 100000n);

  // 2. Query returns 4999 (in progress) -> keeps pending, does NOT settle
  let pendingSettled = 0;
  const r4999 = await handleDarajaStkNotice(makeReq(JSON.stringify(makeFailPayload(1032))), {
    expectedToken: VALID_TOKEN,
    expectedCountryCode: "KE",
    expectedProvider: "mpesa_ke",
    expectedCurrency: "KES",
    findPendingByCheckoutId: () => Promise.resolve(basePending),
    queryStkStatus: () =>
      Promise.resolve({
        responseCode: "0",
        resultCode: "4999",
        resultDesc: "In progress",
        checkoutRequestId: "ws_CO_12345",
        merchantRequestId: VALID_MERCHANT_ID,
      }),
    settlePayment: () => {
      pendingSettled++;
      return Promise.resolve({});
    },
  });
  assertEquals(r4999.status, 200);
  assertEquals(pendingSettled, 0);

  // 3. Spoofed callback claims ResultCode 0, but authoritative query returns 1032 -> settles 'failed'
  const spoofedResults: string[] = [];
  const rSpoof = await handleDarajaStkNotice(makeReq(JSON.stringify(makeSuccessPayload(1000))), {
    expectedToken: VALID_TOKEN,
    expectedCountryCode: "KE",
    expectedProvider: "mpesa_ke",
    expectedCurrency: "KES",
    findPendingByCheckoutId: () => Promise.resolve(basePending),
    queryStkStatus: (): Promise<DarajaStkQueryResult> =>
      Promise.resolve({
        responseCode: "0",
        resultCode: "1032",
        resultDesc: "Cancelled by user",
        checkoutRequestId: "ws_CO_12345",
        merchantRequestId: VALID_MERCHANT_ID,
      }),
    settlePayment: (args) => {
      spoofedResults.push(args.status);
      return Promise.resolve({ ok: true });
    },
  });
  assertEquals(rSpoof.status, 200);
  assertEquals(spoofedResults.join(","), "failed");

  // 4. Already-settled transaction returns 200 Accepted idempotently without querying
  let dupQuery = 0;
  const rDup = await handleDarajaStkNotice(makeReq(JSON.stringify(makeSuccessPayload(1000))), {
    expectedToken: VALID_TOKEN,
    expectedCountryCode: "KE",
    expectedProvider: "mpesa_ke",
    expectedCurrency: "KES",
    findPendingByCheckoutId: () => Promise.resolve({ ...basePending, status: "succeeded" }),
    queryStkStatus: () => {
      dupQuery++;
      throw new Error("should not query");
    },
    settlePayment: () => {
      throw new Error("should not settle");
    },
  });
  assertEquals(rDup.status, 200);
  assertEquals(dupQuery, 0);
});

Deno.test("daraja: queryDarajaStkPush builds EAT timestamp, Password, OAuth Bearer, and sanitizes upstream errors", async () => {
  const fixedDate = new Date("2026-12-26T12:00:00Z"); // 15:00:00 EAT
  assertEquals(formatDarajaTimestamp(fixedDate), "20261226150000");

  const calls: Array<{ url: string; auth: string | null; body?: string }> = [];
  const res = await queryDarajaStkPush({
    baseUrl: "https://sandbox.safaricom.co.ke",
    consumerKey: "ck",
    consumerSecret: "cs",
    businessShortCode: "174379",
    passkey: "pk",
    checkoutRequestId: "ws_CO_999",
    now: fixedDate,
    fetchFn: (input, init) => {
      const url = String(input);
      const hdrs = new Headers(init?.headers);
      calls.push({ url, auth: hdrs.get("Authorization"), body: init?.body as string | undefined });
      if (url.includes("/oauth/v1/generate")) {
        return Promise.resolve(new Response(JSON.stringify({ access_token: "tok-123" }), { status: 200 }));
      }
      return Promise.resolve(
        new Response(
          JSON.stringify({
            ResponseCode: "0",
            ResultCode: "0",
            ResultDesc: "Success",
            CheckoutRequestID: "ws_CO_999",
            MerchantRequestID: "mr_999",
          }),
          { status: 200 },
        ),
      );
    },
  });

  assertEquals(res.resultCode, "0");
  assertEquals(calls.length, 2);
  assert(calls[0].auth?.startsWith("Basic ") ?? false, "OAuth uses Basic auth");
  assertEquals(calls[1].auth, "Bearer tok-123");
  const qBody = JSON.parse(calls[1].body ?? "{}");
  assertEquals(qBody.Timestamp, "20261226150000");
  assertEquals(qBody.Password, btoa("174379pk20261226150000"));
});

Deno.test("daraja-6a12c2s: validates CheckoutRequestID match, explicit failure allowlist, and keeps unknown/empty codes pending", async () => {
  const basePending: DarajaPendingPayment = {
    reference: "UPG-KE-ALLOW",
    amountMinor: 100000n,
    currency: "KES",
    status: "pending",
    merchantRequestId: VALID_MERCHANT_ID,
  };

  // 1 & 2. Mismatched or missing query CheckoutRequestID -> 422, zero settlement
  for (const badId of ["ws_CO_OTHER", ""]) {
    let settled = 0;
    const r = await handleDarajaStkNotice(makeReq(JSON.stringify(makeSuccessPayload(1000))), {
      expectedToken: VALID_TOKEN,
      expectedCountryCode: "KE",
      expectedProvider: "mpesa_ke",
      expectedCurrency: "KES",
      findPendingByCheckoutId: () => Promise.resolve(basePending),
      queryStkStatus: () =>
        Promise.resolve({
          responseCode: "0",
          resultCode: "0",
          resultDesc: "Success",
          checkoutRequestId: badId,
          merchantRequestId: VALID_MERCHANT_ID,
        }),
      settlePayment: () => {
        settled++;
        return Promise.resolve({});
      },
    });
    assertEquals(r.status, 422);
    assertEquals(settled, 0);
  }

  // 3 & 4. Unknown, empty, malformed codes remain pending (200 Accepted, zero settlement)
  for (const unkCode of ["9999", "", "ERR_TIMEOUT", "4999"]) {
    let settled = 0;
    const r = await handleDarajaStkNotice(makeReq(JSON.stringify(makeFailPayload(1032))), {
      expectedToken: VALID_TOKEN,
      expectedCountryCode: "KE",
      expectedProvider: "mpesa_ke",
      expectedCurrency: "KES",
      findPendingByCheckoutId: () => Promise.resolve(basePending),
      queryStkStatus: () =>
        Promise.resolve({
          responseCode: "0",
          resultCode: unkCode,
          resultDesc: "Ambiguous",
          checkoutRequestId: "ws_CO_12345",
          merchantRequestId: VALID_MERCHANT_ID,
        }),
      settlePayment: () => {
        settled++;
        return Promise.resolve({});
      },
    });
    assertEquals(r.status, 200);
    assertEquals(settled, 0);
  }

  // 5. Every verified terminal failure code settles 'failed'
  for (const code of DARAJA_TERMINAL_FAILURE_CODES) {
    const outcomes: string[] = [];
    const r = await handleDarajaStkNotice(makeReq(JSON.stringify(makeFailPayload(Number(code)))), {
      expectedToken: VALID_TOKEN,
      expectedCountryCode: "KE",
      expectedProvider: "mpesa_ke",
      expectedCurrency: "KES",
      findPendingByCheckoutId: () => Promise.resolve(basePending),
      queryStkStatus: () =>
        Promise.resolve({
          responseCode: "0",
          resultCode: code,
          resultDesc: "Terminal failure",
          checkoutRequestId: "ws_CO_12345",
          merchantRequestId: VALID_MERCHANT_ID,
        }),
      settlePayment: (args) => {
        outcomes.push(args.status);
        return Promise.resolve({ ok: true });
      },
    });
    assertEquals(r.status, 200);
    assertEquals(outcomes.join(","), "failed");
  }

  // 9. Query success ("0") with callback ResultCode !== 0 -> 422 reconciliation mismatch
  let mismatchSettle = 0;
  const rCbFail = await handleDarajaStkNotice(makeReq(JSON.stringify(makeFailPayload(1032))), {
    expectedToken: VALID_TOKEN,
    expectedCountryCode: "KE",
    expectedProvider: "mpesa_ke",
    expectedCurrency: "KES",
    findPendingByCheckoutId: () => Promise.resolve(basePending),
    queryStkStatus: () =>
      Promise.resolve({
        responseCode: "0",
        resultCode: "0",
        resultDesc: "Success",
        checkoutRequestId: "ws_CO_12345",
        merchantRequestId: VALID_MERCHANT_ID,
      }),
    settlePayment: () => {
      mismatchSettle++;
      return Promise.resolve({});
    },
  });
  assertEquals(rCbFail.status, 422);
  assertEquals(mismatchSettle, 0);
});

Deno.test("daraja-6a12c2s: validates Daraja base URL, safe BigInt RPC bounds, timeouts, and concurrent callbacks", async () => {
  // 14 & 15. Base URL validation (Sandbox & Production origins only, no network calls)
  assertEquals(validateDarajaBaseUrl("https://sandbox.safaricom.co.ke"), "https://sandbox.safaricom.co.ke");
  assertEquals(validateDarajaBaseUrl("https://api.safaricom.co.ke/"), "https://api.safaricom.co.ke");
  for (const badUrl of [
    "",
    "http://sandbox.safaricom.co.ke",
    "https://localhost:8080",
    "https://sandbox.safaricom.co.ke.evil.test",
    "https://user:pass@sandbox.safaricom.co.ke",
    "https://sandbox.safaricom.co.ke:8443",
    "https://sandbox.safaricom.co.ke/extra",
    "https://sandbox.safaricom.co.ke?x=1",
  ]) {
    let threw = false;
    try {
      validateDarajaBaseUrl(badUrl);
    } catch {
      threw = true;
    }
    assert(threw, `Expected bad Daraja URL to be rejected: ${badUrl}`);
  }

  // 13. Safe BigInt conversion
  assertEquals(toSafeRpcAmount(100000n), 100000);
  assertEquals(toSafeRpcAmount(BigInt(Number.MAX_SAFE_INTEGER)), Number.MAX_SAFE_INTEGER);
  for (const badAmt of [0n, -1n, BigInt(Number.MAX_SAFE_INTEGER) + 1n]) {
    let threw = false;
    try {
      toSafeRpcAmount(badAmt);
    } catch {
      threw = true;
    }
    assert(threw, `Expected unsafe BigInt to be rejected: ${badAmt}`);
  }

  // 6 & 7. OAuth failure/timeout & STK Query timeout -> 502 sanitized
  let oauthErr = false;
  try {
    await queryDarajaStkPush({
      baseUrl: "https://sandbox.safaricom.co.ke",
      consumerKey: "ck",
      consumerSecret: "cs",
      businessShortCode: "174379",
      passkey: "pk",
      checkoutRequestId: "ws_CO_1",
      fetchFn: () => Promise.reject(new DOMException("Timed out", "TimeoutError")),
    });
  } catch (e) {
    oauthErr = e instanceof WebhookSettlementError && e.statusCode === 502;
  }
  assert(oauthErr, "OAuth timeout must throw sanitized 502 WebhookSettlementError");

  // 8. Settlement timeout -> 504 ambiguous outcome
  const r504 = await handleDarajaStkNotice(makeReq(JSON.stringify(makeSuccessPayload(1000))), {
    expectedToken: VALID_TOKEN,
    expectedCountryCode: "KE",
    expectedProvider: "mpesa_ke",
    expectedCurrency: "KES",
    findPendingByCheckoutId: () =>
      Promise.resolve({
        reference: "UPG-KE-T",
        amountMinor: 100000n,
        currency: "KES",
        status: "pending",
        merchantRequestId: VALID_MERCHANT_ID,
      }),
    queryStkStatus: () =>
      Promise.resolve({
        responseCode: "0",
        resultCode: "0",
        resultDesc: "Success",
        checkoutRequestId: "ws_CO_12345",
        merchantRequestId: VALID_MERCHANT_ID,
      }),
    settlePayment: () =>
      Promise.reject(new WebhookSettlementError(504, "Payment settlement outcome unknown", "settlement_timeout_ambiguous")),
  });
  assertEquals(r504.status, 504);

  // 10, 11, 12. Concurrent callbacks for same CheckoutRequestID
  let txStatus: "pending" | "succeeded" = "pending";
  let settleExecutions = 0;
  const concDeps: DarajaNoticeDependencies = {
    expectedToken: VALID_TOKEN,
    expectedCountryCode: "KE",
    expectedProvider: "mpesa_ke",
    expectedCurrency: "KES",
    findPendingByCheckoutId: () =>
      Promise.resolve({
        reference: "UPG-KE-CONC",
        amountMinor: 100000n,
        currency: "KES",
        status: txStatus,
        merchantRequestId: VALID_MERCHANT_ID,
      }),
    queryStkStatus: () =>
      Promise.resolve({
        responseCode: "0",
        resultCode: "0",
        resultDesc: "Success",
        checkoutRequestId: "ws_CO_12345",
        merchantRequestId: VALID_MERCHANT_ID,
      }),
    settlePayment: () => {
      const idempotent = txStatus === "succeeded";
      txStatus = "succeeded";
      settleExecutions++;
      return Promise.resolve({ ok: true, idempotent });
    },
  };
  const [c1, c2] = await Promise.all([
    handleDarajaStkNotice(makeReq(JSON.stringify(makeSuccessPayload(1000))), concDeps),
    handleDarajaStkNotice(makeReq(JSON.stringify(makeSuccessPayload(1000))), concDeps),
  ]);
  assertEquals(c1.status, 200);
  assertEquals(c2.status, 200);
  assertEquals(txStatus, "succeeded");
  assert(settleExecutions >= 1, "at least one settlement executed");
});

Deno.test("daraja-merchant-correlation: enforces persisted and STK Query MerchantRequestID correlation", async () => {
  const basePending: DarajaPendingPayment = {
    reference: "UPG-KE-MERCH",
    amountMinor: 100000n,
    currency: "KES",
    status: "pending",
    merchantRequestId: VALID_MERCHANT_ID,
  };

  // 1 & 2. Persisted MerchantRequestID mismatch or missing (null / "") -> 422 before query/settlement
  for (const badPersistedId of ["99999-wrong-merchant-1", null, ""]) {
    let queryCalls = 0;
    let settleCalls = 0;
    const r = await handleDarajaStkNotice(makeReq(JSON.stringify(makeSuccessPayload(1000))), {
      expectedToken: VALID_TOKEN,
      expectedCountryCode: "KE",
      expectedProvider: "mpesa_ke",
      expectedCurrency: "KES",
      findPendingByCheckoutId: () =>
        Promise.resolve({ ...basePending, merchantRequestId: badPersistedId }),
      queryStkStatus: () => {
        queryCalls++;
        throw new Error("should not query on persisted MerchantRequestID mismatch/missing");
      },
      settlePayment: () => {
        settleCalls++;
        throw new Error("should not settle");
      },
    });
    assertEquals(r.status, 422);
    assertEquals(queryCalls, 0);
    assertEquals(settleCalls, 0);
  }

  // 3. STK Query MerchantRequestID mismatch -> 422, zero settlement
  let mismatchSettles = 0;
  const rQueryMismatch = await handleDarajaStkNotice(
    makeReq(JSON.stringify(makeSuccessPayload(1000))),
    {
      expectedToken: VALID_TOKEN,
      expectedCountryCode: "KE",
      expectedProvider: "mpesa_ke",
      expectedCurrency: "KES",
      findPendingByCheckoutId: () => Promise.resolve(basePending),
      queryStkStatus: () =>
        Promise.resolve({
          responseCode: "0",
          resultCode: "0",
          resultDesc: "Success",
          checkoutRequestId: "ws_CO_12345",
          merchantRequestId: "99999-wrong-query-merchant",
        }),
      settlePayment: () => {
        mismatchSettles++;
        return Promise.resolve({});
      },
    },
  );
  assertEquals(rQueryMismatch.status, 422);
  assertEquals(mismatchSettles, 0);

  // 4. STK Query omits MerchantRequestID ("") while persisted & CheckoutRequestID match -> succeeds once
  let omittedSettles = 0;
  const rQueryOmitted = await handleDarajaStkNotice(
    makeReq(JSON.stringify(makeSuccessPayload(1000))),
    {
      expectedToken: VALID_TOKEN,
      expectedCountryCode: "KE",
      expectedProvider: "mpesa_ke",
      expectedCurrency: "KES",
      findPendingByCheckoutId: () => Promise.resolve(basePending),
      queryStkStatus: () =>
        Promise.resolve({
          responseCode: "0",
          resultCode: "0",
          resultDesc: "Success",
          checkoutRequestId: "ws_CO_12345",
          merchantRequestId: "",
        }),
      settlePayment: () => {
        omittedSettles++;
        return Promise.resolve({ ok: true });
      },
    },
  );
  assertEquals(rQueryOmitted.status, 200);
  assertEquals(omittedSettles, 1);

  // 5. Cross-country/provider callback rejected (422, zero settlement)
  let crossCountrySettles = 0;
  const rCross = await handleDarajaStkNotice(
    makeReq(JSON.stringify(makeSuccessPayload(1000))),
    {
      expectedToken: VALID_TOKEN,
      expectedCountryCode: "KE",
      expectedProvider: "mpesa_ke",
      expectedCurrency: "KES",
      findPendingByCheckoutId: () =>
        Promise.resolve({
          ...basePending,
          countryCode: "TZ",
          provider: "mpesa_tz",
          currency: "TZS",
        }),
      queryStkStatus: () => {
        throw new Error("should not query on cross-country mismatch");
      },
      settlePayment: () => {
        crossCountrySettles++;
        return Promise.resolve({});
      },
    },
  );
  assertEquals(rCross.status, 422);
  assertEquals(crossCountrySettles, 0);
});

Deno.test("daraja-stage-c: preserves terminal succeeded/failed states on out-of-order, duplicate cancellation, and duplicate pending callbacks", async () => {
  const basePending: DarajaPendingPayment = {
    reference: "UPG-KE-STAGEC",
    amountMinor: 100000n,
    currency: "KES",
    status: "pending",
    merchantRequestId: VALID_MERCHANT_ID,
  };

  // 1. Out-of-order cancellation (1032) after terminal 'succeeded' -> preserves 'succeeded', zero query/settlement
  let queryCalls = 0;
  let settleCalls = 0;
  const rCancelAfterSuccess = await handleDarajaStkNotice(
    makeReq(JSON.stringify(makeFailPayload(1032))),
    {
      expectedToken: VALID_TOKEN,
      expectedCountryCode: "KE",
      expectedProvider: "mpesa_ke",
      expectedCurrency: "KES",
      findPendingByCheckoutId: () => Promise.resolve({ ...basePending, status: "succeeded" }),
      queryStkStatus: () => {
        queryCalls++;
        throw new Error("should not query after terminal succeeded");
      },
      settlePayment: () => {
        settleCalls++;
        throw new Error("should not settle after terminal succeeded");
      },
    },
  );
  assertEquals(rCancelAfterSuccess.status, 200);
  assertEquals(queryCalls, 0);
  assertEquals(settleCalls, 0);

  // 2. Duplicate cancellation (1032) after terminal 'failed' -> zero query/settlement
  const rDupCancel = await handleDarajaStkNotice(
    makeReq(JSON.stringify(makeFailPayload(1032))),
    {
      expectedToken: VALID_TOKEN,
      expectedCountryCode: "KE",
      expectedProvider: "mpesa_ke",
      expectedCurrency: "KES",
      findPendingByCheckoutId: () => Promise.resolve({ ...basePending, status: "failed" }),
      queryStkStatus: () => {
        queryCalls++;
        throw new Error("should not query after terminal failed");
      },
      settlePayment: () => {
        settleCalls++;
        throw new Error("should not settle after terminal failed");
      },
    },
  );
  assertEquals(rDupCancel.status, 200);
  assertEquals(queryCalls, 0);
  assertEquals(settleCalls, 0);

  // 3. Duplicate pending (4999) callbacks -> keeps pending, zero settlement
  for (let i = 0; i < 2; i++) {
    const rDupPending = await handleDarajaStkNotice(
      makeReq(JSON.stringify(makeFailPayload(4999))),
      {
        expectedToken: VALID_TOKEN,
        expectedCountryCode: "KE",
        expectedProvider: "mpesa_ke",
        expectedCurrency: "KES",
        findPendingByCheckoutId: () => Promise.resolve(basePending),
        queryStkStatus: () =>
          Promise.resolve({
            responseCode: "0",
            resultCode: "4999",
            resultDesc: "Pending",
            checkoutRequestId: "ws_CO_12345",
            merchantRequestId: VALID_MERCHANT_ID,
          }),
        settlePayment: () => {
          settleCalls++;
          throw new Error("should not settle on 4999");
        },
      },
    );
    assertEquals(rDupPending.status, 200);
  }
  assertEquals(settleCalls, 0);
});
