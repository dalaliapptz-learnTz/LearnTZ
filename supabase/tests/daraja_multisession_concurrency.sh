#!/usr/bin/env bash
set -euo pipefail

# Local-only multi-session PostgreSQL concurrency verification for Batch 6A-12C3ST.
# Uses independent `psql` backend processes inside local `supabase_db_learntz`.

CONTAINER="supabase_db_learntz"
PSQL_BASE=(docker exec -i "$CONTAINER" psql -U postgres -d postgres -v ON_ERROR_STOP=1 -qAt)

if ! docker ps --format '{{.Names}}' | grep -qx "$CONTAINER"; then
  echo "ERROR: Local container $CONTAINER is not running." >&2
  exit 1
fi

P1="00000000-0000-0000-0000-0000000c3601"
P2="00000000-0000-0000-0000-0000000c3602"
S1="00000000-0000-0000-0000-0000000c3621"
S2="00000000-0000-0000-0000-0000000c3622"

cleanup() {
  "${PSQL_BASE[@]}" <<SQL >/dev/null 2>&1 || true
delete from public.payment_transactions where parent_user_id in ('$P1', '$P2');
delete from public.parent_subscriptions where parent_user_id in ('$P1', '$P2');
delete from public.parent_accounts where user_id in ('$P1', '$P2');
delete from auth.users where id in ('$P1', '$P2');
SQL
}
trap cleanup EXIT

cleanup

echo "=== Seeding isolated multi-session QA parents ($P1, $P2) ==="
KE_PLAN=$("${PSQL_BASE[@]}" <<SQL
insert into auth.users (id, email, raw_user_meta_data)
values
  ('$P1', 'daraja-multi-1@example.test', '{"full_name":"Daraja Multi 1","country_code":"KE"}'::jsonb),
  ('$P2', 'daraja-multi-2@example.test', '{"full_name":"Daraja Multi 2","country_code":"KE"}'::jsonb)
on conflict (id) do nothing;

insert into public.parent_accounts (user_id, country_code)
values ('$P1', 'KE'), ('$P2', 'KE')
on conflict (user_id) do nothing;

select id::text from public.subscription_plans
where country_code = 'KE' and is_active = true and price_cents > 0
order by created_at asc limit 1;
SQL
)
echo "Using KE plan: $KE_PLAN"

run_barrier_pair() {
  local barrier_key="$1"
  local sql1="$2"
  local sql2="$3"
  local out1 out2
  out1=$(mktemp)
  out2=$(mktemp)

  # Session 0 holds exclusive advisory lock, waits 0.6s for S1 & S2 to queue on it, then unlocks
  (
    "${PSQL_BASE[@]}" <<SQL >/dev/null
select pg_advisory_lock($barrier_key);
select pg_sleep(0.6);
select pg_advisory_unlock($barrier_key);
SQL
  ) &
  local pid0=$!
  sleep 0.15

  (
    docker exec -i "$CONTAINER" psql -U postgres -d postgres -At <<SQL >"$out1" 2>&1 || true
select 'PID=' || pg_backend_pid();
select pg_advisory_lock_shared($barrier_key);
select pg_advisory_unlock_shared($barrier_key);
$sql1
SQL
  ) &
  local pid1=$!

  (
    docker exec -i "$CONTAINER" psql -U postgres -d postgres -At <<SQL >"$out2" 2>&1 || true
select 'PID=' || pg_backend_pid();
select pg_advisory_lock_shared($barrier_key);
select pg_advisory_unlock_shared($barrier_key);
$sql2
SQL
  ) &
  local pid2=$!

  wait "$pid0" "$pid1" "$pid2"
  echo "--- Session 1 output ---"
  cat "$out1"
  echo "--- Session 2 output ---"
  cat "$out2"
  rm -f "$out1" "$out2"
}

echo ""
echo "=== Scenario A: Same idempotency_key (concurrent start_upgrade_checkout + claim) ==="
SQL_A1="
select set_config('request.jwt.claim.role', 'authenticated', false);
select set_config('request.jwt.claim.sub', '$P1', false);
with co as (
  select (public.start_upgrade_checkout('$KE_PLAN'::uuid, 'mpesa_ke', 'idem-multi-a-001') ->> 'transaction_id')::uuid as tx_id
), sr as (
  select set_config('request.jwt.claim.role', 'service_role', false)
)
select 'RES=' || public.claim_daraja_stk_initiation('$P1'::uuid, co.tx_id, 'idem-multi-a-001', '254712345678', '174379')::text
from co, sr;
"
run_barrier_pair 99887701 "$SQL_A1" "$SQL_A1"
"${PSQL_BASE[@]}" -c "select 'STATE_A=' || count(*) || '|pending=' || count(*) filter (where status='pending') || '|sending=' || count(*) filter (where metadata->>'initiation_state'='sending') from public.payment_transactions where parent_user_id='$P1' and metadata->>'idempotency_key'='idem-multi-a-001';"

echo ""
echo "=== Scenario B: Different keys, same subscription ==="
# Reset P1 transactions cleanly while keeping P1 subscription
"${PSQL_BASE[@]}" -c "delete from public.payment_transactions where parent_user_id='$P1';" >/dev/null
SQL_B_BASE() {
  local key="$1"
  cat <<EOF
select set_config('request.jwt.claim.role', 'authenticated', false);
select set_config('request.jwt.claim.sub', '$P1', false);
with co as (
  select (public.start_upgrade_checkout('$KE_PLAN'::uuid, 'mpesa_ke', '$key') ->> 'transaction_id')::uuid as tx_id
), sr as (
  select set_config('request.jwt.claim.role', 'service_role', false)
)
select 'RES=' || public.claim_daraja_stk_initiation('$P1'::uuid, co.tx_id, '$key', '254712345678', '174379')::text
from co, sr;
EOF
}
run_barrier_pair 99887702 "$(SQL_B_BASE idem-multi-b-001)" "$(SQL_B_BASE idem-multi-b-002)"
"${PSQL_BASE[@]}" -c "select 'STATE_B=' || count(*) || '|pending=' || count(*) filter (where status='pending') || '|failed_conflict=' || count(*) filter (where status='failed' and metadata->>'initiation_state'='conflict_cancelled') || '|sending=' || count(*) filter (where metadata->>'initiation_state'='sending') from public.payment_transactions where parent_user_id='$P1';"

echo ""
echo "=== Scenario C: CheckoutRequestID collision across two transactions ==="
"${PSQL_BASE[@]}" <<SQL >/dev/null
delete from public.payment_transactions where parent_user_id in ('$P1', '$P2');
insert into public.parent_subscriptions (id, parent_user_id, plan_id, status)
values ('$S2', '$P2', '$KE_PLAN', 'pending_payment')
on conflict (id) do nothing;
insert into public.payment_transactions (id, subscription_id, parent_user_id, provider, reference, amount, currency, status, metadata)
select '00000000-0000-0000-0000-0000000c3631', id, '$P1', 'mpesa_ke', 'UPG-MC-001', 100000, 'KES', 'pending', '{"idempotency_key":"idem-mc-1","initiation_state":"sending"}'::jsonb
from public.parent_subscriptions where parent_user_id='$P1' limit 1;
insert into public.payment_transactions (id, subscription_id, parent_user_id, provider, reference, amount, currency, status, metadata)
values ('00000000-0000-0000-0000-0000000c3632', '$S2', '$P2', 'mpesa_ke', 'UPG-MC-002', 100000, 'KES', 'pending', '{"idempotency_key":"idem-mc-2","initiation_state":"sending"}'::jsonb);
SQL
SQL_C1="
select set_config('request.jwt.claim.role', 'service_role', false);
select 'RES=' || public.record_daraja_stk_initiation_result('$P1'::uuid, '00000000-0000-0000-0000-0000000c3631'::uuid, 'queued', 'ws_CO_MULTI_COLLIDE_01', 'mr_MC_1', '{}'::jsonb)::text;
"
SQL_C2="
select set_config('request.jwt.claim.role', 'service_role', false);
select 'RES=' || public.record_daraja_stk_initiation_result('$P2'::uuid, '00000000-0000-0000-0000-0000000c3632'::uuid, 'queued', 'ws_CO_MULTI_COLLIDE_01', 'mr_MC_2', '{}'::jsonb)::text;
"
run_barrier_pair 99887703 "$SQL_C1" "$SQL_C2"
"${PSQL_BASE[@]}" -c "select 'STATE_C=queued:' || count(*) filter (where metadata->>'initiation_state'='queued') || '|sending:' || count(*) filter (where metadata->>'initiation_state'='sending') || '|cid_count:' || count(*) filter (where metadata->>'checkout_request_id'='ws_CO_MULTI_COLLIDE_01') from public.payment_transactions where id in ('00000000-0000-0000-0000-0000000c3631','00000000-0000-0000-0000-0000000c3632');"

echo ""
echo "=== Scenario D: Raw partial unique index contention (payment_transactions_daraja_idempotency_uidx) ==="
SQL_D1="
insert into public.payment_transactions (id, subscription_id, parent_user_id, provider, reference, amount, currency, status, metadata)
select gen_random_uuid(), id, '$P1', 'mpesa_ke', 'UPG-MD-1-' || substr(gen_random_uuid()::text,1,6), 100000, 'KES', 'pending', jsonb_build_object('idempotency_key', 'idem-multi-d-001')
from public.parent_subscriptions where parent_user_id='$P1' limit 1
returning 'INSERTED=' || id;
"
SQL_D2="
insert into public.payment_transactions (id, subscription_id, parent_user_id, provider, reference, amount, currency, status, metadata)
select gen_random_uuid(), id, '$P1', 'mpesa_ke', 'UPG-MD-2-' || substr(gen_random_uuid()::text,1,6), 100000, 'KES', 'pending', jsonb_build_object('idempotency_key', 'idem-multi-d-001')
from public.parent_subscriptions where parent_user_id='$P1' limit 1
returning 'INSERTED=' || id;
"
run_barrier_pair 99887704 "$SQL_D1" "$SQL_D2"
"${PSQL_BASE[@]}" -c "select 'STATE_D_COUNT=' || count(*) from public.payment_transactions where parent_user_id='$P1' and metadata->>'idempotency_key'='idem-multi-d-001';"

echo ""
echo "=== Scenario E: State transition race (queued vs rejected on same transaction) ==="
SQL_E1="
select set_config('request.jwt.claim.role', 'service_role', false);
select 'RES=' || public.record_daraja_stk_initiation_result('$P1'::uuid, '00000000-0000-0000-0000-0000000c3631'::uuid, 'queued', 'ws_CO_MULTI_E_01', 'mr_ME_1', '{}'::jsonb)::text;
"
SQL_E2="
select set_config('request.jwt.claim.role', 'service_role', false);
select 'RES=' || public.record_daraja_stk_initiation_result('$P1'::uuid, '00000000-0000-0000-0000-0000000c3631'::uuid, 'rejected', null, null, '{}'::jsonb)::text;
"
# Reset c3631 back to sending without checkout_request_id for Scenario E
"${PSQL_BASE[@]}" -c "update public.payment_transactions set metadata='{\"idempotency_key\":\"idem-mc-1\",\"initiation_state\":\"sending\"}'::jsonb where id='00000000-0000-0000-0000-0000000c3631';" >/dev/null
run_barrier_pair 99887705 "$SQL_E1" "$SQL_E2"
"${PSQL_BASE[@]}" -c "select 'STATE_E=' || (metadata->>'initiation_state') || '|cid=' || coalesce(metadata->>'checkout_request_id','<null>') from public.payment_transactions where id='00000000-0000-0000-0000-0000000c3631';"

echo ""
echo "=== Multi-session concurrency test completed and cleaned up ==="
