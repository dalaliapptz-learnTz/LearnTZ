import { createClient } from "jsr:@supabase/supabase-js@2";
import { parseMinorAmountToBigInt } from "../_shared/currency.ts";
import {
  DARAJA_HTTP_TIMEOUT_MS,
  handleDarajaStkNotice,
  queryDarajaStkPush,
  toSafeRpcAmount,
  type DarajaNoticeDependencies,
  type DarajaPendingPayment,
} from "../_shared/daraja.ts";
import {
  authenticateDarajaCallbackCountry,
  type DarajaCountryCredentials,
} from "../_shared/daraja_config.ts";
import { WebhookSettlementError } from "../_shared/mobile_money.ts";

function createLiveDeps(creds: DarajaCountryCredentials): DarajaNoticeDependencies | null {
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");

  if (!supabaseUrl || !serviceKey) {
    return null;
  }

  const client = createClient(supabaseUrl, serviceKey, {
    auth: { persistSession: false },
  });

  return {
    expectedToken: creds.callbackToken,
    expectedCountryCode: creds.countryCode,
    expectedProvider: creds.provider,
    expectedCurrency: creds.currency,
    async findPendingByCheckoutId(
      checkoutRequestId: string,
    ): Promise<DarajaPendingPayment | null> {
      const { data, error } = await client
        .from("payment_transactions")
        .select("reference, amount, currency, provider, status, metadata")
        .eq("provider", creds.provider)
        .eq("currency", creds.currency)
        .eq("metadata->>checkout_request_id", checkoutRequestId)
        .limit(2);

      if (error || !data || data.length !== 1) {
        return null;
      }
      const row = data[0];
      const meta = (row.metadata as Record<string, unknown> | null) ?? {};
      const toCountry =
        typeof meta.to_country === "string"
          ? meta.to_country.trim().toUpperCase()
          : "";
      if (toCountry && toCountry !== creds.countryCode) {
        return null;
      }
      const rawMerchantId =
        typeof meta.merchant_request_id === "string"
          ? meta.merchant_request_id.trim()
          : "";
      return {
        reference: String(row.reference),
        amountMinor: parseMinorAmountToBigInt(row.amount, creds.currency),
        currency: creds.currency,
        provider: creds.provider,
        countryCode: creds.countryCode,
        status: row.status as DarajaPendingPayment["status"],
        merchantRequestId: rawMerchantId || null,
      };
    },
    queryStkStatus(checkoutRequestId: string) {
      return queryDarajaStkPush({
        baseUrl: creds.baseUrl,
        consumerKey: creds.consumerKey,
        consumerSecret: creds.consumerSecret,
        businessShortCode: creds.businessShortCode,
        passkey: creds.passkey,
        checkoutRequestId,
      });
    },
    async settlePayment({ provider, reference, status, amountMinor, currency, rawResponse }) {
      const safeAmount = toSafeRpcAmount(amountMinor);
      const effectiveProvider = provider ?? creds.provider;
      let res: Response;
      try {
        res = await fetch(`${supabaseUrl}/rest/v1/rpc/process_mobile_money_webhook`, {
          method: "POST",
          headers: {
            apikey: serviceKey,
            Authorization: `Bearer ${serviceKey}`,
            "Content-Type": "application/json",
          },
          body: JSON.stringify({
            p_provider: effectiveProvider,
            p_reference: reference,
            p_status: status,
            p_amount: safeAmount,
            p_currency: currency,
            p_raw_response: rawResponse,
          }),
          signal: AbortSignal.timeout(DARAJA_HTTP_TIMEOUT_MS),
        });
      } catch {
        console.error(JSON.stringify({
          event: "daraja_rpc_settlement_timeout",
          provider: effectiveProvider,
          reference,
          outcome: "settlement_timeout_ambiguous",
          status: 504,
        }));
        throw new WebhookSettlementError(
          504,
          "Payment settlement outcome unknown",
          "settlement_timeout_ambiguous",
        );
      }
      if (!res.ok) {
        const isClientErr = res.status === 400 || res.status === 404;
        console.error(JSON.stringify({
          event: "daraja_rpc_settlement_error",
          provider: effectiveProvider,
          reference,
          outcome: isClientErr ? "settlement_rejected" : "settlement_internal_error",
          status: res.status,
        }));
        if (isClientErr) {
          throw new WebhookSettlementError(422, "Payment settlement rejected", "settlement_rejected");
        }
        throw new WebhookSettlementError(502, "Payment settlement service unavailable", "settlement_internal_error");
      }
      const text = await res.text();
      return text ? JSON.parse(text) : { ok: true };
    },
  };
}

if (import.meta.main) {
  Deno.serve((req: Request) => {
    if (req.method === "OPTIONS") {
      return new Response("ok", { status: 200 });
    }
    if (req.method !== "POST") {
      return new Response(JSON.stringify({ error: "Method not allowed" }), {
        status: 405,
        headers: { "Content-Type": "application/json" },
      });
    }
    const url = new URL(req.url);
    const providerHint = url.searchParams.get("provider") ?? url.searchParams.get("country");
    const providedToken = url.searchParams.get("token") ?? "";
    const authResult = authenticateDarajaCallbackCountry(providedToken, providerHint);
    if (authResult.status === "unconfigured") {
      return new Response(JSON.stringify({ error: "Callback endpoint not configured" }), {
        status: 500,
        headers: { "Content-Type": "application/json" },
      });
    }
    if (authResult.status === "disabled") {
      return new Response(JSON.stringify({ error: "Daraja callbacks disabled for country" }), {
        status: 403,
        headers: { "Content-Type": "application/json" },
      });
    }
    if (authResult.status !== "ok") {
      return new Response(JSON.stringify({ error: "Unauthorized" }), {
        status: 401,
        headers: { "Content-Type": "application/json" },
      });
    }

    const deps = createLiveDeps(authResult.credentials);
    if (!deps) {
      return new Response(JSON.stringify({ error: "Callback endpoint not configured" }), {
        status: 500,
        headers: { "Content-Type": "application/json" },
      });
    }
    return handleDarajaStkNotice(req, deps);
  });
}
