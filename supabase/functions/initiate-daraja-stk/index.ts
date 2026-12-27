import { createClient } from "jsr:@supabase/supabase-js@2";
import { parseMinorAmountToBigInt } from "../_shared/currency.ts";
import {
  DARAJA_HTTP_TIMEOUT_MS,
  handleDarajaStkInitiate,
  initiateDarajaStkPush,
  normalizeMsisdnForCountry,
  type DarajaInitiationClaimResult,
  type DarajaInitiationDependencies,
} from "../_shared/daraja.ts";
import {
  assertDarajaCountryEnabled,
  getDarajaConfigByCountry,
  resolveDarajaCredentials,
  validateDarajaCurrencyForConfig,
  type DarajaCountryCredentials,
} from "../_shared/daraja_config.ts";
import { WebhookSettlementError } from "../_shared/mobile_money.ts";

function createLiveDeps(): DarajaInitiationDependencies | null {
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? serviceKey;

  if (!supabaseUrl || !serviceKey || !anonKey) {
    return null;
  }

  const serviceClient = createClient(supabaseUrl, serviceKey, {
    auth: { persistSession: false },
  });

  // Bound per-request credentials resolved from the authoritative subscription plan
  let activeCreds: DarajaCountryCredentials | null = null;

  return {
    async authenticateParent(bearerJwt: string): Promise<string | null> {
      const { data, error } = await serviceClient.auth.getUser(bearerJwt);
      if (error || !data?.user?.id) return null;
      return data.user.id;
    },
    async claimInitiation({
      bearerJwt,
      parentUserId,
      targetPlanId,
      idempotencyKey,
      msisdn,
    }): Promise<DarajaInitiationClaimResult> {
      // 1. Resolve authoritative plan country & currency from DB
      const { data: planRow, error: planErr } = await serviceClient
        .from("subscription_plans")
        .select("id, country_code, currency, is_active, plan_tier")
        .eq("id", targetPlanId)
        .limit(1)
        .maybeSingle();

      if (planErr || !planRow) {
        throw new WebhookSettlementError(422, "Target subscription plan not found", "plan_not_found");
      }

      const countryConfig = getDarajaConfigByCountry(String(planRow.country_code ?? ""));
      assertDarajaCountryEnabled(countryConfig);
      validateDarajaCurrencyForConfig(String(planRow.currency ?? ""), countryConfig);

      const creds = resolveDarajaCredentials(countryConfig);
      if (!creds) {
        throw new WebhookSettlementError(500, "Payment initiation not configured", "daraja_unconfigured");
      }
      activeCreds = creds;

      const normalizedMsisdn = normalizeMsisdnForCountry(msisdn, countryConfig.countryCode);

      // 2. Fast-path check for existing idempotency_key before creating a pending checkout row
      const { data: preRows, error: preErr } = await serviceClient
        .from("payment_transactions")
        .select("id, reference, amount, currency, status, metadata")
        .eq("parent_user_id", parentUserId)
        .eq("provider", creds.provider)
        .eq("metadata->>idempotency_key", idempotencyKey)
        .limit(1);

      if (preErr) {
        throw new WebhookSettlementError(500, "Payment lookup failed", "db_lookup_error");
      }
      if (preRows && preRows.length === 1) {
        const row = preRows[0];
        const meta = (row.metadata as Record<string, unknown> | null) ?? {};
        return {
          kind: "existing",
          record: {
            transactionId: String(row.id),
            reference: String(row.reference),
            amountMinor: parseMinorAmountToBigInt(row.amount, String(row.currency)),
            currency: String(row.currency),
            countryCode: creds.countryCode,
            provider: creds.provider,
            status: String(row.status),
            initiationState: typeof meta.initiation_state === "string" ? meta.initiation_state : null,
            checkoutRequestId:
              typeof meta.checkout_request_id === "string" ? meta.checkout_request_id : null,
            merchantRequestId:
              typeof meta.merchant_request_id === "string" ? meta.merchant_request_id : null,
          },
        };
      }

      // 3. Create (or atomically reuse) authoritative pending checkout under the caller's parent JWT
      const checkoutRes = await fetch(`${supabaseUrl}/rest/v1/rpc/start_upgrade_checkout`, {
        method: "POST",
        headers: {
          apikey: anonKey,
          Authorization: `Bearer ${bearerJwt}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          p_target_plan_id: targetPlanId,
          p_payment_method: creds.provider,
          p_idempotency_key: idempotencyKey,
        }),
        signal: AbortSignal.timeout(DARAJA_HTTP_TIMEOUT_MS),
      });
      if (!checkoutRes.ok) {
        throw new WebhookSettlementError(422, "Unable to initiate checkout for plan", "checkout_rejected");
      }
      const checkoutData = (await checkoutRes.json()) as Record<string, unknown>;
      const txId = String(checkoutData.transaction_id ?? "");
      if (!txId) {
        throw new WebhookSettlementError(500, "Checkout returned invalid transaction", "checkout_invalid");
      }

      // 4. Atomically claim (parent_user_id, provider, idempotency_key) & transition to 'sending'
      const { data: claimData, error: claimErr } = await serviceClient.rpc(
        "claim_daraja_stk_initiation",
        {
          p_parent_user_id: parentUserId,
          p_transaction_id: txId,
          p_idempotency_key: idempotencyKey,
          p_msisdn: normalizedMsisdn,
          p_business_short_code: creds.businessShortCode,
        },
      );
      if (claimErr || !claimData) {
        throw new WebhookSettlementError(500, "Failed to claim payment initiation", "claim_failed");
      }

      const c = claimData as Record<string, unknown>;
      if (c.conflict === true) {
        return {
          kind: "conflict",
          transactionId: String(c.transaction_id ?? ""),
          initiationState: String(c.initiation_state ?? "sending"),
        };
      }
      if (c.existing === true) {
        return {
          kind: "existing",
          record: {
            transactionId: String(c.transaction_id),
            reference: String(c.reference),
            amountMinor: parseMinorAmountToBigInt(c.amount as number | string, String(c.currency)),
            currency: String(c.currency),
            countryCode: creds.countryCode,
            provider: creds.provider,
            status: String(c.status),
            initiationState: typeof c.initiation_state === "string" ? c.initiation_state : null,
            checkoutRequestId:
              typeof c.checkout_request_id === "string" ? c.checkout_request_id : null,
            merchantRequestId:
              typeof c.merchant_request_id === "string" ? c.merchant_request_id : null,
          },
        };
      }

      return {
        kind: "claimed",
        record: {
          transactionId: String(c.transaction_id),
          reference: String(c.reference),
          amountMinor: parseMinorAmountToBigInt(c.amount as number | string, String(c.currency)),
          currency: String(c.currency),
          countryCode: creds.countryCode,
          provider: creds.provider,
          status: String(c.status),
          initiationState: "sending",
          checkoutRequestId: null,
          merchantRequestId: null,
        },
      };
    },
    async recordInitiationResult({
      parentUserId,
      transactionId,
      initiationState,
      checkoutRequestId,
      merchantRequestId,
      providerMeta,
    }) {
      const { data, error } = await serviceClient.rpc("record_daraja_stk_initiation_result", {
        p_parent_user_id: parentUserId,
        p_transaction_id: transactionId,
        p_initiation_state: initiationState,
        p_checkout_request_id: checkoutRequestId ?? null,
        p_merchant_request_id: merchantRequestId ?? null,
        p_provider_meta: providerMeta ?? {},
      });
      if (error || !data) {
        throw new WebhookSettlementError(
          503,
          "Failed to persist payment initiation state",
          "persistence_error",
        );
      }
    },
    sendStkPush({ amountWholeKes, msisdn, accountReference }) {
      if (!activeCreds) {
        throw new WebhookSettlementError(500, "Payment initiation not configured", "daraja_unconfigured");
      }
      const countryConfig = getDarajaConfigByCountry(activeCreds.countryCode);
      const callbackUrl =
        `${supabaseUrl}/functions/v1/daraja-stk-notice?provider=${encodeURIComponent(activeCreds.provider)}&token=${encodeURIComponent(activeCreds.callbackToken)}`;
      return initiateDarajaStkPush({
        baseUrl: activeCreds.baseUrl,
        consumerKey: activeCreds.consumerKey,
        consumerSecret: activeCreds.consumerSecret,
        businessShortCode: activeCreds.businessShortCode,
        passkey: activeCreds.passkey,
        amountWholeKes,
        phoneNumberMsisdn: msisdn,
        countryCode: activeCreds.countryCode,
        callbackUrl,
        accountReference,
        transactionDesc: countryConfig.transactionDesc,
      });
    },
  };
}

if (import.meta.main) {
  Deno.serve((req: Request) => {
    const deps = createLiveDeps();
    if (!deps) {
      return new Response(JSON.stringify({ error: "Payment initiation not configured" }), {
        status: 500,
        headers: { "Content-Type": "application/json" },
      });
    }
    return handleDarajaStkInitiate(req, deps);
  });
}
