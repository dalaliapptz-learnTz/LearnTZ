# LearnTZ — Subscription Entitlement Engine: Post-Reset Security & Production-Readiness Audit

**Date:** 2026-12-09 · **Scope:** migration `20261209000200_subscription_entitlement_engine.sql` + corrective `20261209000300_subscription_settlement_guards.sql`
**Method:** live-catalog inventory (RLS policies, grants, function ACLs/`search_path`), end-to-end code read of the entitlement core, adversarial probes on the **local** reset database (rolled-back transactions), six-country plan/matrix sweep, Flutter integration review, full re-validation (`supabase db reset`, migration re-apply, `supabase test db`, `flutter analyze`, `flutter test`).

> **Production data was not touched.** All probes ran against local Docker Supabase. No finding below is based on database tests alone where a live probe or code path was available.

---

## Verdict

**Conditionally ready for staging/canary — not declared production-ready.** One High finding (stale-settlement downgrade) was reproduced live and fixed with a minimal corrective migration. All other systems verified sound. Production sign-off still requires the ops checklist in §8 (webhook-secret management, canary rollout, monitoring) — database tests alone do not establish production readiness.

---

## 1. RLS and authorization — PASS (with notes)

All ten billing tables have RLS enabled. Verified live:

| Table | Authenticated access | Admin access |
|---|---|---|
| `parent_subscriptions` | SELECT own rows only (`parent_user_id = auth.uid()`) | finance/country admin scoped to plan's country |
| `payment_transactions` | SELECT own (via parent_subscriptions join) | finance/country admin per-country |
| `plan_features`, `subscription_plans` | SELECT active matrix/plans (anon+authenticated) | mutations: super_admin, or finance/country admin **for that country** |
| `plan_entitlement_overrides` | SELECT own | super_admin only |
| `organization_*` | org-scoped SELECT | super_admin only |

- **Learner context cannot read subscription data** — no learner-session policies exist on billing tables; learners reach plans only through SECURITY DEFINER RPCs that re-check authorization.
- **Function ACLs:** `settle_verified_payment`, `process_mobile_money_webhook`, `_resolve_effective_subscription`, `_legacy_*` are service_role/postgres only. `get_effective_entitlements`, `learner_has_feature`, `parent_has_feature`, `start_upgrade_checkout`, `get_plan_price` are authenticated+service_role with **no anon EXECUTE** (catalog-verified). All entitlement functions pin `search_path = ''`.
- **Cross-family probes denied (live):** parent B calling `get_effective_entitlements(A's learner)` → `42501 Authorized learner access is required`; `has_active_parent_subscription(A)` → `42501 Cannot inspect another parent account subscription`; `settle_verified_payment(...)` as authenticated → permission denied at ACL level.
- `learner_has_feature(uuid, text)` is authenticated-callable and does not itself check caller→learner authorization; it returns only a boolean feature verdict for the learner's own plan. Accepted as low-risk (plan-tier oracles require knowing a learner UUID, which is itself protected by learner RLS), documented in §6.

## 2. Subscription lifecycle — PASS after fix

Verified by code read, live probes, and the pgTAP suite:

- **Free→Basic, Free→Family, Basic→Family** (pro-rated credit ≈50% at half-period, suite-asserted), monthly + annual periods (1 month / 1 year), grace (cancelled row inside 7 days keeps paid features; long-expired resolves to Free), renewal stacking in the classic webhook (extends from `current_period_end`), cancellation via `cancel_parent_subscription`.
- **Idempotency:** re-settling a succeeded tx returns `already_settled=true` without side effects; `process_mobile_money_webhook` short-circuits terminal transactions (succeeded/failed/refunded) and validates provider+reference+amount+currency before any state change (amount mismatch → `22023`).
- **Out-of-order:** failed-after-succeeded stays succeeded (terminal-state guard, code-verified).
- 🔴 **Finding H1 (fixed): stale pending checkout downgraded a settled Family.** Reproduced live: settle Family, then settle an earlier pending Basic → parent resolved to Basic. `settle_verified_payment` had no tier-rank guard. Fixed in `20261209000300`: settlements whose target tier ranks below the currently-resolved tier are rejected, the stale tx is marked `failed` with `settlement_rejected=stale_lower_tier` in `raw_response`, and the call returns `{settled:false, stale:true, idempotent:true}` so provider retries converge. Re-probed live: stale tx lands `failed/subplan=free`, Family entitlement intact. Regression tests added (§24/25 in `subscription_entitlement_engine.test.sql`, suite now 46 assertions).

## 3. Multi-country isolation — PASS

Live sweep of `subscription_plans` + `plan_features`:

- TZ: Free 0 TZS; Basic (`tz-family-*` legacy codes) 1,500,000¢/mo, 15,000,000¢/yr; Family (`tz-family2-*`) 3,000,000¢/mo, 30,000,000¢/yr. ✔ official prices
- KE/UG/RW/BI/SS: Free + Family rows in local currencies (KES/UGX/RWF/BIF/SSP); KE monthly is the legacy `ke-family-monthly` (100,000¢ KES, tier=family) beside `ke-family2-annual` — exactly one monthly + one annual family row per country, so the `(country, tier, interval)` unique index holds.
- Every plan row (28 total) carries exactly 8 feature rows: **3 enabled on Free, 6 on paid tiers, 0 AI features anywhere** — Rafiki AI / AI Homework Assistant remain unavailable on all launch plans in all six countries. ✔
- **Cross-country checkout denied live:** TZ parent → KE plan → `42501 Target plan country does not match your account country`. `start_upgrade_checkout` enforces account-country == plan-country; `get_effective_entitlements` falls back to the parent's own country Free plan only.
- Legacy codes keep their pre-entitlement prices; no cross-country subscription leakage found (0 duplicate active subscriptions per parent on the reset DB).

## 4. Flutter integration — PASS after hardening

- Plan comparison/prices come exclusively from `subscription_plans` (`listActivePlans`); upgrade affordances disable current/downgrade tiers; pending-payment cards show reference + server-computed amount due + credit.
- **Fail-closed gating:** while entitlements load/error, paid features default locked (`hasFeature` returns false for non-Free features); tiles that would flash open are overlaid with `EntitlementLockedCard`. Server RPCs independently enforce the same gates (defense in depth) — router routes themselves are not gated, but every data RPC behind them is.
- 🔧 **Fixed (audit):** (a) no app-resume refresh existed — a mobile-money payment confirmed while backgrounded never surfaced until manual refresh; `LearnerEntitlementNotifier` now observes `AppLifecycleState.resumed` and re-resolves. (b) `_tierLabel` returned "Current plan" for Free and hardcoded `Basic`/`Family` — now uses `planTierFree/Basic/Family` l10n keys. (c) 17 hardcoded English strings in `entitlement_widgets.dart` localized (EN+SW). (d) dead legacy `startCheckout`/`MobileMoneyCheckoutResult` removed from repository/models/tests (zero UI callers; entitlement upgrade checkout is the sole path).
- **Offline/stale:** entitlement errors leave paid features locked rather than open; last-resolved values are not cached aggressively (providers are autoDispose + refetch on session change).

## 5. Regression protection

- `supabase test db`: **52 files, 1072 tests PASS** (1,066 pre-audit + 6 new audit assertions: stale-settlement rejection ×3, cross-country denial, anon-EXECUTE catalog check, legacy search_path pin).
- `flutter analyze`: clean. `flutter test`: **279/279 PASS** (repository tests rewritten against `startUpgradeCheckout`).
- `supabase db reset` (fresh apply incl. `20261209000300`): exit 0. Migration re-application: clean no-op. Fresh-DB spot checks: TZ Basic 1,500,000¢ TZS, 0 duplicate active subscriptions, legacy functions `search_path=""`.

---

## 6. Findings by severity

### Critical
- None.

### High
- **H1 — Stale-settlement downgrade (FIXED, `20261209000300`).** Delayed/out-of-order webhook could silently downgrade Family→Basic. Evidence: live probe pre-fix (`succeeded/subplan=basic` after Family settled); post-fix the stale tx is `failed` and entitlement stays Family. Regression: pgTAP §24.

### Medium
- **M1 — Payment-confirmation UX relied on manual refresh (FIXED).** No lifecycle observer existed; entitlements now re-resolve on app resume. Residual: in-session confirmation still relies on checkout-completion refresh + manual banner refresh.
- **M2 — Router-level gating absent (accepted, defence-in-depth).** `/learn/revisionCentre`, `/learn/examCentreV2`, `/learn/resourceLibrary` routes are reachable by deep link; screens render locked/empty states and every underlying RPC enforces entitlement server-side. Recommendation: add a route guard redirecting locked routes to the upgrade sheet for cleaner UX (not a security hole).

### Low
- **L1 — `_legacy_start_exam_v2_attempt` / `_legacy_start_learner_exam_attempt` retained `search_path=public, pg_temp` (FIXED).** Service-role-only bodies, but pinned to `''` in `20261209000300` for defence in depth.
- **L2 — `learner_has_feature` is authenticated-callable without a caller-authorization check.** Returns only the learner's own feature verdict; requires knowing a learner UUID (protected by learner RLS). Consider adding `is_authorized_learner_access` for least-privilege symmetry with `get_effective_entitlements`.
- **L3 — i18n residues (FIXED).** `_tierLabel` Free case + 17 hardcoded widget strings localized EN/SW; regenerated via `flutter gen-l10n`.
- **L4 — Legacy KE monthly code naming.** `ke-family-monthly` is tier=family (100,000¢ KES) while annual is `ke-family2-annual`. Functionally correct (one row per tier/interval); keep a mapping note in ops docs so support doesn't misread codes. Same pattern in UG/RW/BI/SS annuals.

### Informational
- Webhook edge function verifies HMAC-SHA256 (constant-time), optional timestamp-skew window (300s), provider allowlist, and delegates settlement to the service-role RPC — correct separation. Secrets must remain edge-function env vars only (§8).
- `process_mobile_money_webhook` correctly refuses non-service-role callers and validates amount+currency against the stored transaction before mutating state (code-verified; covered by existing suite fixtures).



---

## 7. Reproducible failing tests (pre-fix evidence)

Pre-fix probe (rolled-back local tx): create Free parent → `start_upgrade_checkout(Basic)` (pending1) → `start_upgrade_checkout(Family)` (pending2) → `settle_verified_payment(pending2)` → `settle_verified_payment(pending1)` → observed `pending1=succeeded/subplan=basic` (downgrade). Post-fix: `pending1=failed/subplan=free`, effective plan remains `family`. The durable regression lives in `supabase/tests/subscription_entitlement_engine.test.sql` §24–25 (runs under `supabase test db`).

## 8. Production deployment checklist

- [ ] Apply migrations `20261209000200` then `20261209000300` to staging; run `supabase test db` + `flutter test` in CI on the staging clone.
- [ ] **Confirm settlement webhooks remain service-role-only in production**: `settle_verified_payment`/`process_mobile_money_webhook` EXECUTE granted to `service_role` only; edge function holds `SUPABASE_SERVICE_ROLE_KEY` + per-provider HMAC secrets (`MPESA_WEBHOOK_SECRET`, `AIRTEL_MONEY_WEBHOOK_SECRET`, `TIGO_PESA_WEBHOOK_SECRET` or fallbacks) exclusively as server env vars.
- [ ] Verify provider callback URLs point at the deployed `mobile-money-webhook` edge function and that signatures/timestamps are sent (`x-learntz-signature`, `x-learntz-timestamp`); test one sandbox STK end-to-end per provider before go-live.
- [ ] Canary: enable for a small TZ cohort; watch `payment_transactions` for `settlement_rejected=stale_lower_tier` in `raw_response` (expected occasionally; alert if frequent), duplicate-webhook idempotent returns, and pending-checkout aging.
- [ ] Confirm one-active-per-parent index + `(country, tier, interval)` uniqueness on the production clone; snapshot backup before migration.
- [ ] Document legacy plan-code mapping (TZ `tz-family-*` = Basic; `tz-family2-*` = Family; KE/UG/RW/BI/SS `*-family-monthly` vs `*-family2-annual`) in support runbooks.
- [ ] **Do not declare production readiness from DB tests alone** — require staging E2E (real device, real STK sandbox), monitoring/alerts on settlement failures, and a rollback plan (migrations are additive/function-replacement; rollback = redeploy prior function bodies from `20261209000200`).

---

## Files changed by this audit

- `supabase/migrations/20261209000300_subscription_settlement_guards.sql` (new) — stale-settlement guard + legacy search_path pins.
- `supabase/tests/subscription_entitlement_engine.test.sql` — plan 40→46, §24–25 audit regressions.
- `lib/features/billing/entitlement_providers.dart` — resume-refresh observer.
- `lib/features/billing/subscription_screen.dart` — `_tierLabel` i18n.
- `lib/features/billing/widgets/entitlement_widgets.dart` — full EN/SW localization.
- `lib/features/billing/billing_repository.dart`, `billing_models.dart` — dead legacy checkout removed.
- `lib/l10n/app_en.arb`, `app_sw.arb` (+ generated) — tier/entitlement keys.
- `test/features/billing/billing_repository_test.dart` — tests retargeted to `startUpgradeCheckout`.
- `docs/subscription_entitlement_post_reset_audit.md` (this report).
