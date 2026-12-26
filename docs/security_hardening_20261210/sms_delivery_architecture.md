# SMS Delivery Architecture — Parent OTP (design only, 2026-12-10)

Status: **design document**. No provider purchased, no SMS sent, no
production configuration changed. Companion to `security_review_report.md` (R-7).

## Current state (staging-verified)

- `request_parent_phone_otp` generates a CSPRNG 6-digit code server-side,
  stores only `HMAC-SHA-256(canonical_phone:code)` (Vault secret
  `r7_otp_hmac_secret`), 10-minute expiry, 5-requests/10-min rate limit.
- The plaintext code is **never returned** by the RPC and is currently
  **not delivered anywhere** — DB-fallback codes are undeliverable until an
  SMS sender exists. Local Auth phone provider is disabled.
- Phone canonicalization (E.164, exact national lengths, `22023` on invalid)
  happens before hashing/storage — see `security_review_report.md` §E.

## Target architecture

```
Flutter app ──RPC──▶ request_parent_phone_otp (SECURITY DEFINER)
                       │  normalize → rate-limit → generate code
                       │  insert HMAC row (pending delivery)
                       ▼
                     outbox row (phone_e164, otp_row_id, idempotency_key,
                                 status=pending, attempts=0)
                       │
              pg_cron / Edge Function dispatcher (service role only)
                       ▼
              SMS provider API (HTTPS, Vault-held credentials)
                       │
              delivery receipt / webhook ──▶ outbox status update
```

1. **Enqueue, don't send inline.** The request RPC writes an outbox row in
   the same transaction as the HMAC row. The RPC never calls the provider —
   no network latency/failure modes leak into the auth path, and the code
   remains single-use with unchanged attempt semantics.
2. **Dispatcher.** A Supabase Edge Function (or pg_cron + `pg_net`) scans
   `status='pending'` rows older than a few seconds, claims them with
   `SELECT … FOR UPDATE SKIP LOCKED`, sends via provider, marks
   `sent`/`failed` with provider message id. Runs only with the service
   role; anon/authenticated have no grants on the outbox table.
3. **Plaintext handling.** The dispatcher needs the plaintext code. Options,
   in preference order:
   a. **Generate inside dispatcher**: RPC stores HMAC only; a worker-side
      PRF derives the code — requires redesign.
   b. **Encrypted-at-rest in outbox** (recommended): RPC inserts code
      encrypted with a Vault-held symmetric key (`pgcrypto` server-side);
      worker decrypts in memory, sends, then nulls the ciphertext. Keeps
      DB dumps free of plaintext while fitting Supabase primitives.
   Either way: ciphertext/plaintext lives **only** in the outbox row,
   deleted on send/expiry; never logged.

## Provider selection (Tanzania)

| Candidate | Notes |
|---|---|
| Africa's Talking | TZ coverage, pay-per-SMS, sandbox tier; HTTP API + DLR webhooks |
| Twilio | Global, strong delivery reporting; per-message cost higher in TZ |
| Beem / Nextel (TZ-local aggregators) | Local sender IDs (e.g. `LearnTZ`); verify current pricing/registration |

Evaluation criteria before purchase: sender-ID registration in TZ
(an alphanumeric sender ID such as `LearnTZ` typically requires business
registration), delivery-receipt webhooks, rate limits, multi-country
support (KE/UG/RW/BI/SS per current normalization), and data-residency.

## Credentials & secrets

- Provider API key/secret stored **only** in Vault (names e.g.
  `sms_provider_api_key`, `sms_provider_secret`, `sms_sender_id`),
  readable solely by `postgres`-owned SECURITY DEFINER code — same pattern
  as `r7_otp_hmac_secret` (verified: anon/authenticated denied).
- Edge Function secrets via Supabase function env, referencing Vault where
  possible; never in git, never in the Flutter app (publishable key only).
- Rotation: provider-side rotate → update Vault value (delete + recreate;
  Vault denies UPDATE) → no OTP impact (independent secret).

## Phone normalization (already implemented, reuse verbatim)

- Canonical form: `+<calling-code><national>` (TZ `+255` + 9 digits,
  KE `+254` + 9, UG `+256` + 9, RW `+250` + 9, SS `+211` + 9, BI `+257` + 8).
- Accept local (`07…`), bare national, bare dial-code, `+…`, `00…`;
  strip spaces/dashes/parens/dots; reject unsupported countries/calling
  codes with `22023` **before** any SMS spend — the dispatcher consumes
  only already-canonical E.164 from the request RPC, so provider-side
  numbers are always valid E.164.
- The OTP HMAC binds `canonical_phone:code`, so SMS delivery and
  verification formats can never diverge.

## Failure handling, retries, idempotency

- **Transient provider errors** (5xx/timeout): retry with exponential
  backoff (e.g. 30s, 2m, 10m), max ~5 attempts, then `failed` + alert.
  OTP TTL is 10 minutes — retries beyond ~8 minutes are pointless; cap
  total dispatch window inside TTL.
- **Permanent errors** (invalid number — impossible post-normalization —
  barred sender ID, insufficient credit): mark `failed` immediately,
  surface in admin metrics, do not retry.
- **Idempotency:** outbox row carries `idempotency_key = otp_row_id`
  (unique). Dispatcher passes it to the provider where supported;
  on ambiguous timeout, a retry reuses the same key so no duplicate SMS
  (and no duplicate charge) occurs. Claim-before-send with
  `SKIP LOCKED` prevents double-dispatch across concurrent workers.
- **Duplicate user requests:** existing 5/10-min request rate limit bounds
  send volume; each request supersedes sibling codes (single-use +
  sibling invalidation already implemented).
- **Observability:** outbox status + provider message id + DLR webhook
  (`delivered`/`failed`/`expired`) recorded; alert on failure-rate spikes
  and on `failed` backlog age. No code/PII in logs (phone masked).

## Pre-production checklist (owner actions)

1. Choose provider; register TZ sender ID; top up credit.
2. Provision Vault secrets (`sms_provider_*`) on the target project —
   **production requires separate written approval** (mirrors the R-7
   HMAC secret rule: staging secret exists, production deliberately not).
3. Deploy dispatcher (Edge Function) + outbox migration; verify
   end-to-end on staging with a test number (owner-consented).
4. Enable DLR webhook; confirm retry/idempotency behaviour with
   provider sandbox fault injection.

