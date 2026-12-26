import { createClient } from "jsr:@supabase/supabase-js@2";
import { parseMinorAmountToBigInt } from "../_shared/currency.ts";
import {
  DARAJA_HTTP_TIMEOUT_MS,
  handleDarajaStkNotice,
  queryDarajaStkPush,
  toSafeRpcAmount,
  validateDarajaBaseUrl,
  type DarajaNoticeDependencies,
  type DarajaPendingPayment,
} from "../_shared/daraja.ts";
import { WebhookSettlementError } from "../_shared/mobile_money.ts";

function createLiveDeps(): DarajaNoticeDependencies | null {
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const callbackToken = Deno.env.get("DARAJA_CALLBACK_TOKEN");
  const darajaBaseUrl = Deno.env.get("DARAJA_BASE_URL");
  const consumerKey = Deno.env.get("DARAJA_CONSUMER_KEY");
  const consumerSecret = Deno.env.get("DARAJA_CONSUMER_SECRET");
  const businessShortCode = Deno.env.get("DARAJA_BUSINESS_SHORTCODE");
  const passkey = Deno.env.get("DARAJA_PASSKEY");

  if (
    !supabaseUrl ||
    !serviceKey ||
    !darajaBaseUrl ||
    !consumerKey ||
    !consumerSecret ||
    !businessShortCode ||
    !passkey
  ) {
    return null;
  }

  let validatedBaseUrl: string;
  try {
    validatedBaseUrl = validateDarajaBaseUrl(darajaBaseUrl);
  } catch {
    return null;
  }

  const client = createClient(supabaseUrl, serviceKey, {
    auth: { persistSession: false },
  });

  return {
    expectedToken: callbackToken,
    async findPendingByCheckoutId(
      checkoutRequestId: string,
    ): Promise<DarajaPendingPayment | null> {
      const { data, error } = await client
        .from("payment_transactions")
        .select("reference, amount, currency, status")
        .eq("provider", "mpesa_ke")
        .eq("metadata->>checkout_request_id", checkoutRequestId)
        .limit(2);

      if (error || !data || data.length !== 1) {
        return null;
      }
      const row = data[0];
      if (row.currency !== "KES") {
        return null;
      }
      return {
        reference: String(row.reference),
        amountMinor: parseMinorAmountToBigInt(row.amount, "KES"),
        currency: "KES",
        status: row.status as DarajaPendingPayment["status"],
      };
    },
    queryStkStatus(checkoutRequestId: string) {
      return queryDarajaStkPush({
        baseUrl: validatedBaseUrl,
        consumerKey,
        consumerSecret,
        businessShortCode,
        passkey,
        checkoutRequestId,
      });
    },
    async settlePayment({ reference, status, amountMinor, currency, rawResponse }) {
      const safeAmount = toSafeRpcAmount(amountMinor);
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
            p_provider: "mpesa_ke",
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
          provider: "mpesa_ke",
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
          provider: "mpesa_ke",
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
    const deps = createLiveDeps();
    if (!deps) {
      return new Response(JSON.stringify({ error: "Callback endpoint not configured" }), {
        status: 500,
        headers: { "Content-Type": "application/json" },
      });
    }
    return handleDarajaStkNotice(req, deps);
  });
}
