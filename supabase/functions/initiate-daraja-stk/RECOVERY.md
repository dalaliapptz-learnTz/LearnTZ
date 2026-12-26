# Daraja STK Push Dual-Failure Operational Recovery Procedure

## Failure Mode
This rare dual-failure state occurs when:
1. `initiate-daraja-stk` atomically claims a transaction (`initiation_state = 'sending'`) and dispatches `POST /mpesa/stkpush/v1/processrequest`.
2. Safaricom Daraja accepts the request and returns a `CheckoutRequestID` (`ResponseCode = "0"`).
3. Persistence of the `queued` state and `CheckoutRequestID` via `record_daraja_stk_initiation_result` fails (e.g., transient DB outage), **AND**
4. The fallback call to persist `initiation_state = 'reconciliation_required'` also fails.

The transaction remains in `status = 'pending'` with `initiation_state = 'sending'` and `checkout_request_id IS NULL`.

## Why Automatic Correlation by Phone + Amount Is Unsafe
- Safaricom Daraja's STK Push Query API (`POST /mpesa/stkpushquery/v1/query`) requires the exact `CheckoutRequestID` and does **not** expose a reliable lookup by MSISDN + amount alone.
- A parent may have multiple attempts or similar subscription amounts across time; matching by MSISDN + amount risks cross-crediting an unrelated payment or missing proration differences.

## Mandatory Operational Response
1. **Block Automatic Retry:** Keep `initiation_state = 'sending'` in `public.payment_transactions`. `claim_daraja_stk_initiation` treats `'sending'` as an active in-flight state, preventing automatic duplicate STK Push dispatch for both the same and different idempotency keys.
2. **Preserve Audit Trail:** Never delete or overwrite the original `pending` `payment_transactions` row or its `metadata` (`idempotency_key`, `sending_at`, `msisdn`, `reference`).
3. **Authorized Support Investigation:**
   - Have authorized operations/support inspect the parent's `payment_transactions` row (`status = 'pending'`, `initiation_state = 'sending'`, `metadata->>'checkout_request_id' IS NULL`).
   - Cross-check the Safaricom M-Pesa Business Portal / statement using the parent's `msisdn`, `amount`, `reference` (`AccountReference`), and `sending_at` timestamp, or await an inbound `daraja-stk-notice` callback if Daraja delivers one.
4. **Never Manufacture Identifiers or Activate Unconfirmed Subscriptions:**
   - Never fabricate a `CheckoutRequestID`.
   - Never mark a `payment_transactions` row `succeeded` or activate a `parent_subscriptions` row without authoritative confirmation from Daraja/Safaricom settlement records.
