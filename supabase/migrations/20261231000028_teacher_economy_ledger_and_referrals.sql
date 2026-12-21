-- ============================================================================
-- LearnTZ Teacher Economy: Lesson Earnings (20% Creator Pool),
-- Single-Level Direct Referral Rewards, Double-Entry Financial Ledger,
-- Unified Teacher Wallet, Settlements, Withdrawals & Super Admin Controls
-- ============================================================================

-- 1. Creator Contributions (Multi-contributor attribution per lesson)
create table if not exists public.creator_contributions (
  id uuid primary key default gen_random_uuid(),
  lesson_id uuid not null references public.lessons (id) on delete cascade,
  teacher_user_id uuid not null references public.teacher_profiles (user_id) on delete restrict,
  role_label text not null default 'primary_author'
    check (role_label in ('primary_author', 'co_author', 'media_creator', 'reviewer')),
  share_bps integer not null check (share_bps between 1 and 10000),
  is_active boolean not null default true,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (lesson_id, teacher_user_id)
);

create index if not exists creator_contributions_teacher_idx
  on public.creator_contributions (teacher_user_id, is_active);

-- 2. Validated Lesson Engagement Events (video, slides, text; raw views excluded)
create table if not exists public.lesson_engagement_events (
  id uuid primary key default gen_random_uuid(),
  lesson_id uuid not null references public.lessons (id) on delete cascade,
  learner_id uuid not null references public.learners (id) on delete cascade,
  country_code text not null references public.countries (country_code) on delete restrict,
  format_type text not null check (format_type in ('video', 'slides', 'text')),
  active_seconds integer not null check (active_seconds between 0 and 7200),
  completion_percent integer not null check (completion_percent between 0 and 100),
  quiz_passed boolean not null default false,
  engagement_weight numeric(10,4) not null default 0 check (engagement_weight >= 0),
  is_validated boolean not null default false,
  fraud_flag text,
  session_key text not null check (char_length(btrim(session_key)) between 4 and 120),
  occurred_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  unique (lesson_id, learner_id, session_key)
);

create index if not exists lesson_engagement_period_idx
  on public.lesson_engagement_events (country_code, is_validated, occurred_at);

create index if not exists lesson_engagement_lesson_idx
  on public.lesson_engagement_events (lesson_id, is_validated, occurred_at);

-- 3. Creator Pool Periods (Monthly, country + currency isolated)
create table if not exists public.creator_pool_periods (
  id uuid primary key default gen_random_uuid(),
  country_code text not null references public.countries (country_code) on delete restrict,
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  period_month date not null,
  eligible_gross_minor bigint not null default 0 check (eligible_gross_minor >= 0),
  creator_pool_minor bigint not null default 0 check (creator_pool_minor >= 0),
  platform_share_minor bigint not null default 0 check (platform_share_minor >= 0),
  total_validated_weight numeric(14,4) not null default 0 check (total_validated_weight >= 0),
  status text not null default 'open' check (status in ('open', 'settled', 'locked')),
  settled_at timestamptz,
  settled_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (country_code, currency, period_month)
);

-- 4. Creator Pool Allocations (Immutable once settled)
create table if not exists public.creator_pool_allocations (
  id uuid primary key default gen_random_uuid(),
  period_id uuid not null references public.creator_pool_periods (id) on delete restrict,
  teacher_user_id uuid not null references public.teacher_profiles (user_id) on delete restrict,
  lesson_id uuid not null references public.lessons (id) on delete restrict,
  country_code text not null references public.countries (country_code) on delete restrict,
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  validated_weight numeric(14,4) not null check (validated_weight >= 0),
  contributor_bps integer not null check (contributor_bps between 1 and 10000),
  allocated_minor bigint not null check (allocated_minor >= 0),
  status text not null default 'settled' check (status in ('settled', 'reversed')),
  created_at timestamptz not null default now(),
  unique (period_id, teacher_user_id, lesson_id)
);

create index if not exists creator_pool_allocations_teacher_idx
  on public.creator_pool_allocations (teacher_user_id, created_at desc);

-- 5. Referral Codes (One unique code per teacher)
create table if not exists public.referral_codes (
  id uuid primary key default gen_random_uuid(),
  teacher_user_id uuid not null unique references public.teacher_profiles (user_id) on delete cascade,
  code text not null unique check (code ~ '^[A-Z0-9]{6,16}$'),
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

-- 6. Single-Level Referral Relationships (One immutable original referrer per account)
create table if not exists public.referral_relationships (
  id uuid primary key default gen_random_uuid(),
  referred_user_id uuid not null unique references auth.users (id) on delete cascade,
  referrer_teacher_user_id uuid not null references public.teacher_profiles (user_id) on delete restrict,
  referral_code_id uuid not null references public.referral_codes (id) on delete restrict,
  country_code text not null references public.countries (country_code) on delete restrict,
  attribution_source text not null default 'link'
    check (attribution_source in ('link', 'manual_code', 'admin_correction')),
  is_locked boolean not null default true,
  created_at timestamptz not null default now(),
  check (referred_user_id <> referrer_teacher_user_id)
);

create index if not exists referral_relationships_referrer_idx
  on public.referral_relationships (referrer_teacher_user_id, created_at desc);

-- 7. Country-Configurable Referral Reward Rules (Never silently convert currencies)
create table if not exists public.referral_reward_rules (
  id uuid primary key default gen_random_uuid(),
  country_code text not null unique references public.countries (country_code) on delete restrict,
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  reward_amount_minor bigint not null check (reward_amount_minor >= 0),
  qualifying_plan_tiers text[] not null default array['basic', 'family'],
  eligibility_window_days integer not null default 90 check (eligibility_window_days between 1 and 365),
  is_active boolean not null default true,
  updated_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Seed per-country referral rules (100 minor units per major unit, matching subscription_plans.price_cents)
-- TZ: TZS 1,500 = 150000 minor units
insert into public.referral_reward_rules (country_code, currency, reward_amount_minor, qualifying_plan_tiers, eligibility_window_days, is_active)
values
  ('TZ', 'TZS', 150000, array['basic', 'family'], 90, true),
  ('KE', 'KES', 15000,  array['basic', 'family'], 90, true),
  ('UG', 'UGX', 450000, array['basic', 'family'], 90, true),
  ('RW', 'RWF', 150000, array['basic', 'family'], 90, true),
  ('BI', 'BIF', 350000, array['basic', 'family'], 90, true),
  ('SS', 'SSP', 200000, array['basic', 'family'], 90, true)
on conflict (country_code) do nothing;

-- 8. Referral Conversions (Max 1 reward per referred user, tied to first qualifying payment)
create table if not exists public.referral_conversions (
  id uuid primary key default gen_random_uuid(),
  relationship_id uuid not null unique references public.referral_relationships (id) on delete restrict,
  referrer_teacher_user_id uuid not null references public.teacher_profiles (user_id) on delete restrict,
  referred_user_id uuid not null references auth.users (id) on delete restrict,
  payment_transaction_id uuid not null unique references public.payment_transactions (id) on delete restrict,
  subscription_id uuid not null references public.parent_subscriptions (id) on delete restrict,
  country_code text not null references public.countries (country_code) on delete restrict,
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  reward_amount_minor bigint not null check (reward_amount_minor > 0),
  status text not null default 'credited'
    check (status in ('pending', 'approved', 'credited', 'reversed', 'rejected')),
  fraud_reason text,
  reviewed_by uuid references auth.users (id) on delete set null,
  reviewed_at timestamptz,
  credited_at timestamptz,
  reversed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists referral_conversions_referrer_idx
  on public.referral_conversions (referrer_teacher_user_id, status, created_at desc);

-- 9. Unified Teacher Wallets (Single-currency per wallet; no direct client mutation)
create table if not exists public.teacher_wallets (
  id uuid primary key default gen_random_uuid(),
  teacher_user_id uuid not null references public.teacher_profiles (user_id) on delete restrict,
  country_code text not null references public.countries (country_code) on delete restrict,
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  pending_minor bigint not null default 0 check (pending_minor >= 0),
  available_minor bigint not null default 0 check (available_minor >= 0),
  withdrawn_minor bigint not null default 0 check (withdrawn_minor >= 0),
  lesson_earnings_lifetime_minor bigint not null default 0 check (lesson_earnings_lifetime_minor >= 0),
  referral_earnings_lifetime_minor bigint not null default 0 check (referral_earnings_lifetime_minor >= 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (teacher_user_id, currency)
);

-- 10. Double-Entry Immutable Financial Ledger
create table if not exists public.financial_ledger_entries (
  id uuid primary key default gen_random_uuid(),
  journal_id uuid not null,
  country_code text not null references public.countries (country_code) on delete restrict,
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  account_code text not null check (
    account_code in (
      'subscription_clearing',
      'creator_pool_liability',
      'platform_revenue',
      'platform_referral_acquisition_expense',
      'teacher_wallet_pending',
      'teacher_wallet_available',
      'teacher_withdrawal_payable',
      'teacher_wallet_subscription_spend'
    )
  ),
  teacher_user_id uuid references public.teacher_profiles (user_id) on delete restrict,
  direction text not null check (direction in ('debit', 'credit')),
  amount_minor bigint not null check (amount_minor > 0),
  source_type text not null,
  source_id uuid not null,
  description text not null,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);

create index if not exists financial_ledger_journal_idx
  on public.financial_ledger_entries (journal_id);

create index if not exists financial_ledger_account_idx
  on public.financial_ledger_entries (country_code, currency, account_code, created_at desc);

create or replace function public.prevent_financial_ledger_mutation()
returns trigger
language plpgsql
as $$
begin
  raise exception 'financial_ledger_entries are immutable and cannot be updated or deleted'
    using errcode = '42501';
end;
$$;

drop trigger if exists trg_financial_ledger_immutable on public.financial_ledger_entries;
create trigger trg_financial_ledger_immutable
  before update or delete on public.financial_ledger_entries
  for each row execute function public.prevent_financial_ledger_mutation();

-- 11. Wallet Transactions (Teacher-facing statement lines)
create table if not exists public.wallet_transactions (
  id uuid primary key default gen_random_uuid(),
  wallet_id uuid not null references public.teacher_wallets (id) on delete restrict,
  teacher_user_id uuid not null references public.teacher_profiles (user_id) on delete restrict,
  journal_id uuid not null,
  country_code text not null references public.countries (country_code) on delete restrict,
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  category text not null check (
    category in (
      'lesson_earning',
      'referral_reward',
      'referral_reversal',
      'withdrawal_hold',
      'withdrawal_completed',
      'withdrawal_released',
      'subscription_payment'
    )
  ),
  direction text not null check (direction in ('credit', 'debit')),
  amount_minor bigint not null check (amount_minor > 0),
  balance_after_available_minor bigint not null,
  balance_after_pending_minor bigint not null,
  reference_type text not null,
  reference_id uuid not null,
  description text not null,
  created_at timestamptz not null default now()
);

create index if not exists wallet_transactions_teacher_idx
  on public.wallet_transactions (teacher_user_id, created_at desc);

-- 12. Wallet Withdrawals
create table if not exists public.wallet_withdrawals (
  id uuid primary key default gen_random_uuid(),
  wallet_id uuid not null references public.teacher_wallets (id) on delete restrict,
  teacher_user_id uuid not null references public.teacher_profiles (user_id) on delete restrict,
  country_code text not null references public.countries (country_code) on delete restrict,
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  amount_minor bigint not null check (amount_minor > 0),
  payout_method text not null check (payout_method in ('mobile_money', 'bank_transfer')),
  payout_destination text not null check (char_length(btrim(payout_destination)) between 4 and 120),
  status text not null default 'pending'
    check (status in ('pending', 'approved', 'paid', 'rejected', 'cancelled')),
  reviewed_by uuid references auth.users (id) on delete set null,
  reviewed_at timestamptz,
  review_note text,
  payout_reference text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists wallet_withdrawals_teacher_idx
  on public.wallet_withdrawals (teacher_user_id, created_at desc);

-- 13. Monthly Economy Settlements
create table if not exists public.economy_settlements (
  id uuid primary key default gen_random_uuid(),
  period_id uuid not null unique references public.creator_pool_periods (id) on delete restrict,
  country_code text not null references public.countries (country_code) on delete restrict,
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  total_distributed_minor bigint not null check (total_distributed_minor >= 0),
  teacher_count integer not null check (teacher_count >= 0),
  journal_id uuid not null,
  settled_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);

-- 14. Economy Audit Logs
create table if not exists public.economy_audit_logs (
  id uuid primary key default gen_random_uuid(),
  actor_user_id uuid references auth.users (id) on delete set null,
  action text not null,
  entity_type text not null,
  entity_id uuid,
  country_code text,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

-- 15. Track processed payment transactions to ensure idempotent economy accounting
create table if not exists public.economy_processed_payments (
  payment_transaction_id uuid primary key references public.payment_transactions (id) on delete restrict,
  processed_status text not null check (processed_status in ('succeeded', 'refunded')),
  pool_period_id uuid references public.creator_pool_periods (id) on delete restrict,
  journal_id uuid not null,
  referral_journal_id uuid,
  reversal_journal_id uuid,
  processed_at timestamptz not null default now()
);

-- ============================================================================
-- RLS & Grants (Strict read-only for owners/admins; all writes via SECURITY DEFINER RPCs)
-- ============================================================================
do $$
declare
  t text;
begin
  foreach t in array array[
    'creator_contributions',
    'lesson_engagement_events',
    'creator_pool_periods',
    'creator_pool_allocations',
    'referral_codes',
    'referral_relationships',
    'referral_reward_rules',
    'referral_conversions',
    'teacher_wallets',
    'financial_ledger_entries',
    'wallet_transactions',
    'wallet_withdrawals',
    'economy_settlements',
    'economy_audit_logs',
    'economy_processed_payments'
  ] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from public, anon, authenticated', t);
    execute format('grant select on public.%I to authenticated', t);
  end loop;
end $$;

create policy creator_contributions_select on public.creator_contributions
  for select to authenticated
  using (teacher_user_id = auth.uid() or public.has_role('super_admin'));

create policy lesson_engagement_select on public.lesson_engagement_events
  for select to authenticated
  using (
    public.has_role('super_admin')
    or exists (
      select 1 from public.creator_contributions cc
      where cc.lesson_id = lesson_engagement_events.lesson_id
        and cc.teacher_user_id = auth.uid()
    )
  );

create policy creator_pool_periods_select on public.creator_pool_periods
  for select to authenticated
  using (public.has_role('super_admin') or exists (
    select 1 from public.teacher_profiles tp where tp.user_id = auth.uid()
  ));

create policy creator_pool_allocations_select on public.creator_pool_allocations
  for select to authenticated
  using (teacher_user_id = auth.uid() or public.has_role('super_admin'));

create policy referral_codes_select on public.referral_codes
  for select to authenticated
  using (teacher_user_id = auth.uid() or public.has_role('super_admin'));

create policy referral_relationships_select on public.referral_relationships
  for select to authenticated
  using (
    referrer_teacher_user_id = auth.uid()
    or referred_user_id = auth.uid()
    or public.has_role('super_admin')
  );

create policy referral_reward_rules_select on public.referral_reward_rules
  for select to authenticated
  using (true);

create policy referral_conversions_select on public.referral_conversions
  for select to authenticated
  using (
    referrer_teacher_user_id = auth.uid()
    or referred_user_id = auth.uid()
    or public.has_role('super_admin')
  );

create policy teacher_wallets_select on public.teacher_wallets
  for select to authenticated
  using (teacher_user_id = auth.uid() or public.has_role('super_admin'));

create policy financial_ledger_entries_select on public.financial_ledger_entries
  for select to authenticated
  using (public.has_role('super_admin'));

create policy wallet_transactions_select on public.wallet_transactions
  for select to authenticated
  using (teacher_user_id = auth.uid() or public.has_role('super_admin'));

create policy wallet_withdrawals_select on public.wallet_withdrawals
  for select to authenticated
  using (teacher_user_id = auth.uid() or public.has_role('super_admin'));

create policy economy_settlements_select on public.economy_settlements
  for select to authenticated
  using (public.has_role('super_admin') or exists (
    select 1 from public.teacher_profiles tp where tp.user_id = auth.uid()
  ));

create policy economy_audit_logs_select on public.economy_audit_logs
  for select to authenticated
  using (public.has_role('super_admin'));

create policy economy_processed_payments_select on public.economy_processed_payments
  for select to authenticated
  using (public.has_role('super_admin'));

-- ============================================================================
-- Helper: Ensure teacher wallet exists for (teacher_user_id, country_code, currency)
-- ============================================================================
create or replace function public._ensure_teacher_wallet(
  p_teacher_user_id uuid,
  p_country_code text,
  p_currency text
)
returns public.teacher_wallets
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_wallet public.teacher_wallets;
begin
  insert into public.teacher_wallets (teacher_user_id, country_code, currency)
  values (p_teacher_user_id, p_country_code, upper(btrim(p_currency)))
  on conflict (teacher_user_id, currency) do nothing;

  select * into v_wallet
  from public.teacher_wallets
  where teacher_user_id = p_teacher_user_id
    and currency = upper(btrim(p_currency))
  for update;

  return v_wallet;
end;
$$;

revoke all on function public._ensure_teacher_wallet(uuid, text, text) from public, anon, authenticated;

-- ============================================================================
-- RPC 1: Get or Create Unique Teacher Referral Code
-- ============================================================================
create or replace function public.get_or_create_teacher_referral_code_v1()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_teacher public.teacher_profiles;
  v_existing public.referral_codes;
  v_candidate text;
  v_attempt integer := 0;
begin
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  select * into v_teacher
  from public.teacher_profiles
  where user_id = v_uid;

  if not found then
    raise exception 'Only provisioned teachers can hold a referral code' using errcode = '42501';
  end if;

  select * into v_existing
  from public.referral_codes
  where teacher_user_id = v_uid;

  if found then
    return jsonb_build_object(
      'code', v_existing.code,
      'is_active', v_existing.is_active,
      'country_code', v_teacher.country_code,
      'verification_status', v_teacher.verification_status
    );
  end if;

  loop
    v_attempt := v_attempt + 1;
    v_candidate := 'LTZ' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 7));
    begin
      insert into public.referral_codes (teacher_user_id, code)
      values (v_uid, v_candidate)
      returning * into v_existing;
      exit;
    exception when unique_violation then
      if v_attempt >= 5 then
        raise exception 'Could not allocate unique referral code';
      end if;
    end;
  end loop;

  return jsonb_build_object(
    'code', v_existing.code,
    'is_active', v_existing.is_active,
    'country_code', v_teacher.country_code,
    'verification_status', v_teacher.verification_status
  );
end;
$$;

revoke all on function public.get_or_create_teacher_referral_code_v1() from public, anon;
grant execute on function public.get_or_create_teacher_referral_code_v1() to authenticated;

-- ============================================================================
-- RPC 2: Attribute Referral at Registration (Single-Level, Immutable, No Self-Referral)
-- ============================================================================
create or replace function public.attribute_referral_signup_v1(
  p_referral_code text,
  p_country_code text default 'TZ',
  p_source text default 'link'
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_clean_code text := upper(btrim(coalesce(p_referral_code, '')));
  v_code_row public.referral_codes;
  v_teacher public.teacher_profiles;
  v_existing public.referral_relationships;
  v_rel public.referral_relationships;
  v_country text := upper(btrim(coalesce(p_country_code, 'TZ')));
begin
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  if v_clean_code !~ '^[A-Z0-9]{6,16}$' then
    raise exception 'Invalid referral code format' using errcode = '22023';
  end if;

  select * into v_existing
  from public.referral_relationships
  where referred_user_id = v_uid;

  if found then
    return jsonb_build_object(
      'ok', true,
      'already_attributed', true,
      'relationship_id', v_existing.id,
      'referrer_teacher_user_id', v_existing.referrer_teacher_user_id
    );
  end if;

  select * into v_code_row
  from public.referral_codes
  where code = v_clean_code
    and is_active = true;

  if not found then
    raise exception 'Referral code not found or inactive' using errcode = '22023';
  end if;

  if v_code_row.teacher_user_id = v_uid then
    raise exception 'Self-referral is not permitted' using errcode = '42501';
  end if;

  select * into v_teacher
  from public.teacher_profiles
  where user_id = v_code_row.teacher_user_id;

  if v_teacher.verification_status = 'suspended' then
    raise exception 'Referrer account is suspended' using errcode = '42501';
  end if;

  insert into public.referral_relationships (
    referred_user_id,
    referrer_teacher_user_id,
    referral_code_id,
    country_code,
    attribution_source,
    is_locked
  ) values (
    v_uid,
    v_code_row.teacher_user_id,
    v_code_row.id,
    v_country,
    case when p_source in ('link', 'manual_code') then p_source else 'link' end,
    true
  )
  returning * into v_rel;

  insert into public.economy_audit_logs (actor_user_id, action, entity_type, entity_id, country_code, details)
  values (
    v_uid,
    'referral_attributed',
    'referral_relationship',
    v_rel.id,
    v_country,
    jsonb_build_object('code', v_clean_code, 'referrer_teacher_user_id', v_code_row.teacher_user_id)
  );

  return jsonb_build_object(
    'ok', true,
    'already_attributed', false,
    'relationship_id', v_rel.id,
    'referrer_teacher_user_id', v_rel.referrer_teacher_user_id
  );
end;
$$;

revoke all on function public.attribute_referral_signup_v1(text, text, text) from public, anon;
grant execute on function public.attribute_referral_signup_v1(text, text, text) to authenticated;

-- ============================================================================
-- RPC 3: Set Lesson Contributor Attribution (Verified teachers / Super Admin)
-- ============================================================================
create or replace function public.set_lesson_contributors_v1(
  p_lesson_id uuid,
  p_contributors jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_is_admin boolean := public.has_role('super_admin');
  v_elem jsonb;
  v_total_bps integer := 0;
  v_teacher_id uuid;
  v_share_bps integer;
  v_role text;
begin
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  if not v_is_admin and not exists (
    select 1 from public.teacher_profiles tp
    where tp.user_id = v_uid and tp.verification_status = 'verified'
  ) then
    raise exception 'Only verified teachers or Super Admin can manage lesson contributors' using errcode = '42501';
  end if;

  if jsonb_typeof(p_contributors) <> 'array' or jsonb_array_length(p_contributors) = 0 then
    raise exception 'At least one contributor is required' using errcode = '22023';
  end if;

  for v_elem in select * from jsonb_array_elements(p_contributors) loop
    v_share_bps := (v_elem->>'share_bps')::integer;
    if v_share_bps is null or v_share_bps <= 0 then
      raise exception 'Contributor share_bps must be positive' using errcode = '22023';
    end if;
    v_total_bps := v_total_bps + v_share_bps;
  end loop;

  if v_total_bps <> 10000 then
    raise exception 'Total contributor share_bps must equal 10000 (100%%)' using errcode = '22023';
  end if;

  delete from public.creator_contributions where lesson_id = p_lesson_id;

  for v_elem in select * from jsonb_array_elements(p_contributors) loop
    v_teacher_id := (v_elem->>'teacher_user_id')::uuid;
    v_share_bps := (v_elem->>'share_bps')::integer;
    v_role := coalesce(v_elem->>'role_label', 'primary_author');

    insert into public.creator_contributions (
      lesson_id, teacher_user_id, role_label, share_bps, is_active, created_by
    ) values (
      p_lesson_id, v_teacher_id, v_role, v_share_bps, true, v_uid
    );
  end loop;

  return jsonb_build_object('ok', true, 'lesson_id', p_lesson_id, 'total_bps', v_total_bps);
end;
$$;

revoke all on function public.set_lesson_contributors_v1(uuid, jsonb) from public, anon;
grant execute on function public.set_lesson_contributors_v1(uuid, jsonb) to authenticated;

-- ============================================================================
-- RPC 4: Record Validated Lesson Engagement (Anti-fraud & Raw-View Filter)
-- ============================================================================
create or replace function public.record_lesson_engagement_v1(
  p_lesson_id uuid,
  p_learner_id uuid,
  p_format_type text,
  p_active_seconds integer,
  p_completion_percent integer,
  p_quiz_passed boolean default false,
  p_session_key text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_lesson public.lessons;
  v_learner public.learners;
  v_key text := coalesce(nullif(btrim(p_session_key), ''), gen_random_uuid()::text);
  v_has_verified_creator boolean;
  v_recent_duplicate boolean;
  v_is_validated boolean := false;
  v_fraud_flag text := null;
  v_weight numeric(10,4) := 0;
  v_event public.lesson_engagement_events;
begin
  if v_uid is null and auth.role() is distinct from 'service_role' then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  select * into v_lesson from public.lessons where id = p_lesson_id;
  if not found then
    raise exception 'Lesson not found' using errcode = '22023';
  end if;

  select * into v_learner from public.learners where id = p_learner_id;
  if not found then
    raise exception 'Learner not found' using errcode = '22023';
  end if;

  -- Idempotency check on (lesson_id, learner_id, session_key)
  select * into v_event
  from public.lesson_engagement_events
  where lesson_id = p_lesson_id
    and learner_id = p_learner_id
    and session_key = v_key;

  if found then
    return jsonb_build_object(
      'ok', true,
      'idempotent', true,
      'event_id', v_event.id,
      'is_validated', v_event.is_validated,
      'fraud_flag', v_event.fraud_flag,
      'engagement_weight', v_event.engagement_weight
    );
  end if;

  select exists (
    select 1
    from public.creator_contributions cc
    join public.teacher_profiles tp on tp.user_id = cc.teacher_user_id
    where cc.lesson_id = p_lesson_id
      and cc.is_active = true
      and tp.verification_status = 'verified'
  ) into v_has_verified_creator;

  select exists (
    select 1
    from public.lesson_engagement_events e
    where e.lesson_id = p_lesson_id
      and e.learner_id = p_learner_id
      and e.is_validated = true
      and e.occurred_at > now() - interval '6 hours'
  ) into v_recent_duplicate;

  if not v_lesson.is_published then
    v_fraud_flag := 'unverified_lesson';
  elsif not v_has_verified_creator then
    v_fraud_flag := 'unverified_creator';
  elsif p_active_seconds < 30 and p_completion_percent < 25 then
    v_fraud_flag := 'raw_view_only';
  elsif v_recent_duplicate then
    v_fraud_flag := 'duplicate_session';
  else
    v_is_validated := true;
    v_weight := round(
      (least(p_active_seconds, 1800)::numeric / 600.0) * 0.40
      + (p_completion_percent::numeric / 100.0) * 0.40
      + (case when p_quiz_passed then 0.20 else 0.00 end),
      4
    );
  end if;

  insert into public.lesson_engagement_events (
    lesson_id,
    learner_id,
    country_code,
    format_type,
    active_seconds,
    completion_percent,
    quiz_passed,
    engagement_weight,
    is_validated,
    fraud_flag,
    session_key
  ) values (
    p_lesson_id,
    p_learner_id,
    coalesce(v_lesson.country_code, v_learner.country_code, 'TZ'),
    p_format_type,
    p_active_seconds,
    p_completion_percent,
    p_quiz_passed,
    v_weight,
    v_is_validated,
    v_fraud_flag,
    v_key
  )
  returning * into v_event;

  return jsonb_build_object(
    'ok', true,
    'idempotent', false,
    'event_id', v_event.id,
    'is_validated', v_event.is_validated,
    'fraud_flag', v_event.fraud_flag,
    'engagement_weight', v_event.engagement_weight
  );
end;
$$;

revoke all on function public.record_lesson_engagement_v1(uuid, uuid, text, integer, integer, boolean, text) from public, anon;
grant execute on function public.record_lesson_engagement_v1(uuid, uuid, text, integer, integer, boolean, text) to authenticated;

-- ============================================================================
-- RPC 5: Process Subscription Payment into 20%/80% Pool + Single-Level Referral
-- ============================================================================
create or replace function public.process_subscription_economy_event_v1(
  p_payment_transaction_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_tx public.payment_transactions;
  v_sub public.parent_subscriptions;
  v_plan public.subscription_plans;
  v_processed public.economy_processed_payments;
  v_period_month date;
  v_period public.creator_pool_periods;
  v_pool_minor bigint;
  v_platform_minor bigint;
  v_journal_id uuid;
  v_ref_journal_id uuid;
  v_rev_journal_id uuid;
  v_rel public.referral_relationships;
  v_rule public.referral_reward_rules;
  v_conv public.referral_conversions;
  v_wallet public.teacher_wallets;
  v_referrer_profile public.teacher_profiles;
  v_prior_succeeded_count integer;
begin
  if auth.role() is distinct from 'service_role' and not public.has_role('super_admin') then
    raise exception 'Service role or Super Admin required' using errcode = '42501';
  end if;

  select * into v_tx
  from public.payment_transactions
  where id = p_payment_transaction_id
  for update;

  if not found then
    raise exception 'Payment transaction not found' using errcode = '22023';
  end if;

  if v_tx.status not in ('succeeded', 'refunded') then
    return jsonb_build_object('ok', false, 'reason', 'transaction_not_settled');
  end if;

  select * into v_sub from public.parent_subscriptions where id = v_tx.subscription_id;
  select * into v_plan from public.subscription_plans where id = v_sub.plan_id;

  select * into v_processed
  from public.economy_processed_payments
  where payment_transaction_id = v_tx.id
  for update;

  -- Case A: Handle succeeded payment (idempotent)
  if v_tx.status = 'succeeded' then
    if found then
      return jsonb_build_object('ok', true, 'idempotent', true, 'journal_id', v_processed.journal_id);
    end if;

    v_period_month := date_trunc('month', coalesce(v_tx.created_at, now()))::date;
    v_pool_minor := (v_tx.amount * 20) / 100;
    v_platform_minor := v_tx.amount - v_pool_minor;
    v_journal_id := gen_random_uuid();

    insert into public.creator_pool_periods (country_code, currency, period_month)
    values (v_plan.country_code, upper(v_tx.currency), v_period_month)
    on conflict (country_code, currency, period_month) do nothing;

    select * into v_period
    from public.creator_pool_periods
    where country_code = v_plan.country_code
      and currency = upper(v_tx.currency)
      and period_month = v_period_month
    for update;

    update public.creator_pool_periods
    set eligible_gross_minor = eligible_gross_minor + v_tx.amount,
        creator_pool_minor = creator_pool_minor + v_pool_minor,
        platform_share_minor = platform_share_minor + v_platform_minor,
        updated_at = now()
    where id = v_period.id;

    -- Balanced double-entry for 20% / 80% subscription split
    insert into public.financial_ledger_entries
      (journal_id, country_code, currency, account_code, direction, amount_minor, source_type, source_id, description)
    values
      (v_journal_id, v_plan.country_code, upper(v_tx.currency), 'subscription_clearing', 'debit', v_tx.amount,
       'payment_transaction', v_tx.id, 'Subscription proceeds collected'),
      (v_journal_id, v_plan.country_code, upper(v_tx.currency), 'creator_pool_liability', 'credit', v_pool_minor,
       'payment_transaction', v_tx.id, '20% Teacher Creator Pool allocation'),
      (v_journal_id, v_plan.country_code, upper(v_tx.currency), 'platform_revenue', 'credit', v_platform_minor,
       'payment_transaction', v_tx.id, '80% LearnTZ platform revenue allocation');

    -- Check single-level direct referral eligibility (first qualifying payment only)
    select * into v_rel
    from public.referral_relationships
    where referred_user_id = v_tx.parent_user_id;

    if found then
      select count(*) into v_prior_succeeded_count
      from public.payment_transactions pt
      where pt.parent_user_id = v_tx.parent_user_id
        and pt.status = 'succeeded'
        and pt.id <> v_tx.id;

      select * into v_rule
      from public.referral_reward_rules
      where country_code = v_plan.country_code
        and is_active = true;

      select * into v_referrer_profile
      from public.teacher_profiles
      where user_id = v_rel.referrer_teacher_user_id;

      if v_prior_succeeded_count = 0
         and v_rule.id is not null
         and v_rule.reward_amount_minor > 0
         and upper(v_rule.currency) = upper(v_tx.currency)
         and v_referrer_profile.verification_status <> 'suspended'
         and v_tx.created_at <= v_rel.created_at + make_interval(days => v_rule.eligibility_window_days)
         and not exists (
           select 1 from public.referral_conversions rc where rc.relationship_id = v_rel.id
         ) then

        v_ref_journal_id := gen_random_uuid();
        v_wallet := public._ensure_teacher_wallet(
          v_rel.referrer_teacher_user_id, v_plan.country_code, v_rule.currency
        );

        insert into public.referral_conversions (
          relationship_id, referrer_teacher_user_id, referred_user_id,
          payment_transaction_id, subscription_id, country_code, currency,
          reward_amount_minor, status, credited_at
        ) values (
          v_rel.id, v_rel.referrer_teacher_user_id, v_tx.parent_user_id,
          v_tx.id, v_sub.id, v_plan.country_code, v_rule.currency,
          v_rule.reward_amount_minor, 'credited', now()
        )
        returning * into v_conv;

        -- Referral reward funded from platform acquisition expense, NEVER from Creator Pool
        insert into public.financial_ledger_entries
          (journal_id, country_code, currency, account_code, teacher_user_id, direction, amount_minor, source_type, source_id, description)
        values
          (v_ref_journal_id, v_plan.country_code, v_rule.currency, 'platform_referral_acquisition_expense',
           v_rel.referrer_teacher_user_id, 'debit', v_rule.reward_amount_minor,
           'referral_conversion', v_conv.id, 'Direct referral acquisition expense'),
          (v_ref_journal_id, v_plan.country_code, v_rule.currency, 'teacher_wallet_available',
           v_rel.referrer_teacher_user_id, 'credit', v_rule.reward_amount_minor,
           'referral_conversion', v_conv.id, 'Direct referral reward credited to teacher wallet');

        update public.teacher_wallets
        set available_minor = available_minor + v_rule.reward_amount_minor,
            referral_earnings_lifetime_minor = referral_earnings_lifetime_minor + v_rule.reward_amount_minor,
            updated_at = now()
        where id = v_wallet.id
        returning * into v_wallet;

        insert into public.wallet_transactions (
          wallet_id, teacher_user_id, journal_id, country_code, currency,
          category, direction, amount_minor,
          balance_after_available_minor, balance_after_pending_minor,
          reference_type, reference_id, description
        ) values (
          v_wallet.id, v_rel.referrer_teacher_user_id, v_ref_journal_id, v_plan.country_code, v_rule.currency,
          'referral_reward', 'credit', v_rule.reward_amount_minor,
          v_wallet.available_minor, v_wallet.pending_minor,
          'referral_conversion', v_conv.id, 'Direct referral reward for first qualifying subscription'
        );
      end if;
    end if;

    insert into public.economy_processed_payments (
      payment_transaction_id, processed_status, pool_period_id, journal_id, referral_journal_id
    ) values (
      v_tx.id, 'succeeded', v_period.id, v_journal_id, v_ref_journal_id
    );

    return jsonb_build_object(
      'ok', true,
      'idempotent', false,
      'journal_id', v_journal_id,
      'referral_journal_id', v_ref_journal_id
    );
  end if;

  -- Case B: Handle refunded payment (compensating reversal entries)
  if v_tx.status = 'refunded' then
    if not found then
      return jsonb_build_object('ok', true, 'nothing_to_reverse', true);
    end if;
    if v_processed.processed_status = 'refunded' then
      return jsonb_build_object('ok', true, 'idempotent', true, 'reversal_journal_id', v_processed.reversal_journal_id);
    end if;

    v_rev_journal_id := gen_random_uuid();
    v_pool_minor := (v_tx.amount * 20) / 100;
    v_platform_minor := v_tx.amount - v_pool_minor;

    insert into public.financial_ledger_entries
      (journal_id, country_code, currency, account_code, direction, amount_minor, source_type, source_id, description)
    values
      (v_rev_journal_id, v_plan.country_code, upper(v_tx.currency), 'creator_pool_liability', 'debit', v_pool_minor,
       'payment_refund', v_tx.id, 'Reversal of 20% creator pool on refund'),
      (v_rev_journal_id, v_plan.country_code, upper(v_tx.currency), 'platform_revenue', 'debit', v_platform_minor,
       'payment_refund', v_tx.id, 'Reversal of 80% platform revenue on refund'),
      (v_rev_journal_id, v_plan.country_code, upper(v_tx.currency), 'subscription_clearing', 'credit', v_tx.amount,
       'payment_refund', v_tx.id, 'Subscription refund clearing');

    update public.creator_pool_periods
    set eligible_gross_minor = greatest(0, eligible_gross_minor - v_tx.amount),
        creator_pool_minor = greatest(0, creator_pool_minor - v_pool_minor),
        platform_share_minor = greatest(0, platform_share_minor - v_platform_minor),
        updated_at = now()
    where id = v_processed.pool_period_id
      and status = 'open';

    select * into v_conv
    from public.referral_conversions
    where payment_transaction_id = v_tx.id
      and status = 'credited'
    for update;

    if found then
      v_wallet := public._ensure_teacher_wallet(
        v_conv.referrer_teacher_user_id, v_conv.country_code, v_conv.currency
      );

      insert into public.financial_ledger_entries
        (journal_id, country_code, currency, account_code, teacher_user_id, direction, amount_minor, source_type, source_id, description)
      values
        (v_rev_journal_id, v_conv.country_code, v_conv.currency, 'teacher_wallet_available',
         v_conv.referrer_teacher_user_id, 'debit', v_conv.reward_amount_minor,
         'referral_reversal', v_conv.id, 'Referral reward reversed due to payment refund'),
        (v_rev_journal_id, v_conv.country_code, v_conv.currency, 'platform_referral_acquisition_expense',
         v_conv.referrer_teacher_user_id, 'credit', v_conv.reward_amount_minor,
         'referral_reversal', v_conv.id, 'Referral acquisition expense reversed on refund');

      update public.teacher_wallets
      set available_minor = greatest(0, available_minor - v_conv.reward_amount_minor),
          updated_at = now()
      where id = v_wallet.id
      returning * into v_wallet;

      update public.referral_conversions
      set status = 'reversed',
          reversed_at = now(),
          fraud_reason = 'payment_refunded',
          updated_at = now()
      where id = v_conv.id;

      insert into public.wallet_transactions (
        wallet_id, teacher_user_id, journal_id, country_code, currency,
        category, direction, amount_minor,
        balance_after_available_minor, balance_after_pending_minor,
        reference_type, reference_id, description
      ) values (
        v_wallet.id, v_conv.referrer_teacher_user_id, v_rev_journal_id, v_conv.country_code, v_conv.currency,
        'referral_reversal', 'debit', v_conv.reward_amount_minor,
        v_wallet.available_minor, v_wallet.pending_minor,
        'referral_conversion', v_conv.id, 'Referral reward reversed after subscription refund'
      );
    end if;

    update public.economy_processed_payments
    set processed_status = 'refunded',
        reversal_journal_id = v_rev_journal_id,
        processed_at = now()
    where payment_transaction_id = v_tx.id;

    return jsonb_build_object('ok', true, 'reversed', true, 'reversal_journal_id', v_rev_journal_id);
  end if;

  return jsonb_build_object('ok', false);
end;
$$;

revoke all on function public.process_subscription_economy_event_v1(uuid) from public, anon, authenticated;
grant execute on function public.process_subscription_economy_event_v1(uuid) to authenticated;

-- Hook payment_transactions status transitions automatically
create or replace function public.trg_payment_transactions_economy_hook()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.status in ('succeeded', 'refunded') and (tg_op = 'INSERT' or old.status is distinct from new.status) then
    perform public.process_subscription_economy_event_v1(new.id);
  end if;
  return new;
end;
$$;

drop trigger if exists trg_payment_transactions_economy on public.payment_transactions;
create trigger trg_payment_transactions_economy
  after insert or update of status on public.payment_transactions
  for each row execute function public.trg_payment_transactions_economy_hook();

-- ============================================================================
-- RPC 6: Settle Monthly Creator Pool Period (Super Admin)
-- ============================================================================
create or replace function public.settle_creator_pool_period_v1(
  p_country_code text,
  p_currency text,
  p_period_month date
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_period public.creator_pool_periods;
  v_month date := date_trunc('month', p_period_month)::date;
  v_total_weight numeric(14,4) := 0;
  v_journal_id uuid := gen_random_uuid();
  v_distributed_total bigint := 0;
  v_teacher_count integer := 0;
  v_rec record;
  v_alloc_minor bigint;
  v_wallet public.teacher_wallets;
begin
  if not public.has_role('super_admin') and auth.role() is distinct from 'service_role' then
    raise exception 'Super Admin authorization required' using errcode = '42501';
  end if;

  select * into v_period
  from public.creator_pool_periods
  where country_code = upper(btrim(p_country_code))
    and currency = upper(btrim(p_currency))
    and period_month = v_month
  for update;

  if not found then
    raise exception 'Creator pool period not found' using errcode = '22023';
  end if;

  if v_period.status <> 'open' then
    raise exception 'Historical settlement is immutable (status: %)', v_period.status using errcode = '42501';
  end if;

  select coalesce(sum(e.engagement_weight * (cc.share_bps::numeric / 10000.0)), 0)
  into v_total_weight
  from public.lesson_engagement_events e
  join public.creator_contributions cc on cc.lesson_id = e.lesson_id and cc.is_active = true
  join public.teacher_profiles tp on tp.user_id = cc.teacher_user_id and tp.verification_status = 'verified'
  where e.country_code = v_period.country_code
    and e.is_validated = true
    and e.occurred_at >= v_month
    and e.occurred_at < (v_month + interval '1 month');

  if v_total_weight > 0 and v_period.creator_pool_minor > 0 then
    for v_rec in
      select
        cc.teacher_user_id,
        e.lesson_id,
        cc.share_bps,
        sum(e.engagement_weight * (cc.share_bps::numeric / 10000.0)) as weighted_score
      from public.lesson_engagement_events e
      join public.creator_contributions cc on cc.lesson_id = e.lesson_id and cc.is_active = true
      join public.teacher_profiles tp on tp.user_id = cc.teacher_user_id and tp.verification_status = 'verified'
      where e.country_code = v_period.country_code
        and e.is_validated = true
        and e.occurred_at >= v_month
        and e.occurred_at < (v_month + interval '1 month')
      group by cc.teacher_user_id, e.lesson_id, cc.share_bps
    loop
      v_alloc_minor := floor(v_period.creator_pool_minor * (v_rec.weighted_score / v_total_weight))::bigint;
      if v_alloc_minor > 0 then
        insert into public.creator_pool_allocations (
          period_id, teacher_user_id, lesson_id, country_code, currency,
          validated_weight, contributor_bps, allocated_minor, status
        ) values (
          v_period.id, v_rec.teacher_user_id, v_rec.lesson_id, v_period.country_code, v_period.currency,
          v_rec.weighted_score, v_rec.share_bps, v_alloc_minor, 'settled'
        );

        v_wallet := public._ensure_teacher_wallet(v_rec.teacher_user_id, v_period.country_code, v_period.currency);

        insert into public.financial_ledger_entries
          (journal_id, country_code, currency, account_code, teacher_user_id, direction, amount_minor, source_type, source_id, description, created_by)
        values
          (v_journal_id, v_period.country_code, v_period.currency, 'creator_pool_liability',
           v_rec.teacher_user_id, 'debit', v_alloc_minor, 'creator_pool_period', v_period.id,
           'Monthly creator pool settlement debit', v_uid),
          (v_journal_id, v_period.country_code, v_period.currency, 'teacher_wallet_available',
           v_rec.teacher_user_id, 'credit', v_alloc_minor, 'creator_pool_period', v_period.id,
           'Monthly lesson earnings credited to teacher wallet', v_uid);

        update public.teacher_wallets
        set available_minor = available_minor + v_alloc_minor,
            lesson_earnings_lifetime_minor = lesson_earnings_lifetime_minor + v_alloc_minor,
            updated_at = now()
        where id = v_wallet.id
        returning * into v_wallet;

        insert into public.wallet_transactions (
          wallet_id, teacher_user_id, journal_id, country_code, currency,
          category, direction, amount_minor,
          balance_after_available_minor, balance_after_pending_minor,
          reference_type, reference_id, description
        ) values (
          v_wallet.id, v_rec.teacher_user_id, v_journal_id, v_period.country_code, v_period.currency,
          'lesson_earning', 'credit', v_alloc_minor,
          v_wallet.available_minor, v_wallet.pending_minor,
          'creator_pool_period', v_period.id,
          'Creator Pool settlement for ' || to_char(v_month, 'YYYY-MM')
        );

        v_distributed_total := v_distributed_total + v_alloc_minor;
      end if;
    end loop;
  end if;

  select count(distinct teacher_user_id) into v_teacher_count
  from public.creator_pool_allocations
  where period_id = v_period.id;

  update public.creator_pool_periods
  set total_validated_weight = v_total_weight,
      status = 'settled',
      settled_at = now(),
      settled_by = v_uid,
      updated_at = now()
  where id = v_period.id;

  insert into public.economy_settlements (
    period_id, country_code, currency, total_distributed_minor, teacher_count, journal_id, settled_by
  ) values (
    v_period.id, v_period.country_code, v_period.currency, v_distributed_total, v_teacher_count, v_journal_id, v_uid
  );

  insert into public.economy_audit_logs (actor_user_id, action, entity_type, entity_id, country_code, details)
  values (
    v_uid, 'period_settled', 'creator_pool_period', v_period.id, v_period.country_code,
    jsonb_build_object('distributed_minor', v_distributed_total, 'teacher_count', v_teacher_count)
  );

  return jsonb_build_object(
    'ok', true,
    'period_id', v_period.id,
    'distributed_minor', v_distributed_total,
    'teacher_count', v_teacher_count
  );
end;
$$;

revoke all on function public.settle_creator_pool_period_v1(text, text, date) from public, anon;
grant execute on function public.settle_creator_pool_period_v1(text, text, date) to authenticated;

-- ============================================================================
-- RPC 7: Teacher Withdrawal Request (From Available Balance Only)
-- ============================================================================
create or replace function public.request_teacher_withdrawal_v1(
  p_currency text,
  p_amount_minor bigint,
  p_payout_method text,
  p_payout_destination text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_wallet public.teacher_wallets;
  v_withdrawal public.wallet_withdrawals;
  v_journal_id uuid := gen_random_uuid();
begin
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  if p_amount_minor is null or p_amount_minor <= 0 then
    raise exception 'Positive withdrawal amount is required' using errcode = '22023';
  end if;

  select * into v_wallet
  from public.teacher_wallets
  where teacher_user_id = v_uid
    and currency = upper(btrim(p_currency))
  for update;

  if not found or v_wallet.available_minor < p_amount_minor then
    raise exception 'Insufficient available wallet balance' using errcode = '22023';
  end if;

  insert into public.wallet_withdrawals (
    wallet_id, teacher_user_id, country_code, currency,
    amount_minor, payout_method, payout_destination, status
  ) values (
    v_wallet.id, v_uid, v_wallet.country_code, v_wallet.currency,
    p_amount_minor, p_payout_method, btrim(p_payout_destination), 'pending'
  )
  returning * into v_withdrawal;

  update public.teacher_wallets
  set available_minor = available_minor - p_amount_minor,
      pending_minor = pending_minor + p_amount_minor,
      updated_at = now()
  where id = v_wallet.id
  returning * into v_wallet;

  insert into public.financial_ledger_entries
    (journal_id, country_code, currency, account_code, teacher_user_id, direction, amount_minor, source_type, source_id, description, created_by)
  values
    (v_journal_id, v_wallet.country_code, v_wallet.currency, 'teacher_wallet_available',
     v_uid, 'debit', p_amount_minor, 'wallet_withdrawal', v_withdrawal.id, 'Withdrawal hold from available balance', v_uid),
    (v_journal_id, v_wallet.country_code, v_wallet.currency, 'teacher_withdrawal_payable',
     v_uid, 'credit', p_amount_minor, 'wallet_withdrawal', v_withdrawal.id, 'Pending teacher withdrawal payable', v_uid);

  insert into public.wallet_transactions (
    wallet_id, teacher_user_id, journal_id, country_code, currency,
    category, direction, amount_minor,
    balance_after_available_minor, balance_after_pending_minor,
    reference_type, reference_id, description
  ) values (
    v_wallet.id, v_uid, v_journal_id, v_wallet.country_code, v_wallet.currency,
    'withdrawal_hold', 'debit', p_amount_minor,
    v_wallet.available_minor, v_wallet.pending_minor,
    'wallet_withdrawal', v_withdrawal.id, 'Withdrawal requested (' || p_payout_method || ')'
  );

  return jsonb_build_object('ok', true, 'withdrawal_id', v_withdrawal.id, 'status', v_withdrawal.status);
end;
$$;

revoke all on function public.request_teacher_withdrawal_v1(text, bigint, text, text) from public, anon;
grant execute on function public.request_teacher_withdrawal_v1(text, bigint, text, text) to authenticated;

-- ============================================================================
-- RPC 8: Pay Learner Subscription from Teacher Available Wallet Balance
-- ============================================================================
create or replace function public.pay_learner_subscription_from_wallet_v1(
  p_parent_user_id uuid,
  p_plan_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_plan public.subscription_plans;
  v_wallet public.teacher_wallets;
  v_sub public.parent_subscriptions;
  v_tx_id uuid;
  v_journal_id uuid := gen_random_uuid();
  v_period_interval interval;
begin
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  select * into v_plan from public.subscription_plans where id = p_plan_id and is_active = true;
  if not found or v_plan.price_cents <= 0 then
    raise exception 'Paid active subscription plan not found' using errcode = '22023';
  end if;

  select * into v_wallet
  from public.teacher_wallets
  where teacher_user_id = v_uid
    and currency = upper(v_plan.currency)
  for update;

  if not found or v_wallet.available_minor < v_plan.price_cents then
    raise exception 'Insufficient available wallet balance in %', v_plan.currency using errcode = '22023';
  end if;

  v_period_interval := case v_plan.billing_interval
    when 'monthly' then interval '1 month'
    when 'quarterly' then interval '3 months'
    when 'annual' then interval '1 year'
    else interval '1 month'
  end;

  insert into public.parent_subscriptions (
    parent_user_id, plan_id, status, current_period_start, current_period_end
  ) values (
    p_parent_user_id, v_plan.id, 'active', now(), now() + v_period_interval
  )
  returning * into v_sub;

  update public.teacher_wallets
  set available_minor = available_minor - v_plan.price_cents,
      withdrawn_minor = withdrawn_minor + v_plan.price_cents,
      updated_at = now()
  where id = v_wallet.id
  returning * into v_wallet;

  v_tx_id := gen_random_uuid();

  insert into public.financial_ledger_entries
    (journal_id, country_code, currency, account_code, teacher_user_id, direction, amount_minor, source_type, source_id, description, created_by)
  values
    (v_journal_id, v_plan.country_code, v_plan.currency, 'teacher_wallet_available',
     v_uid, 'debit', v_plan.price_cents, 'wallet_subscription_payment', v_sub.id,
     'Teacher paid learner subscription from wallet', v_uid),
    (v_journal_id, v_plan.country_code, v_plan.currency, 'teacher_wallet_subscription_spend',
     v_uid, 'credit', v_plan.price_cents, 'wallet_subscription_payment', v_sub.id,
     'Subscription settled from teacher wallet', v_uid);

  insert into public.wallet_transactions (
    wallet_id, teacher_user_id, journal_id, country_code, currency,
    category, direction, amount_minor,
    balance_after_available_minor, balance_after_pending_minor,
    reference_type, reference_id, description
  ) values (
    v_wallet.id, v_uid, v_journal_id, v_plan.country_code, v_plan.currency,
    'subscription_payment', 'debit', v_plan.price_cents,
    v_wallet.available_minor, v_wallet.pending_minor,
    'parent_subscription', v_sub.id, 'Paid subscription: ' || v_plan.name
  );

  return jsonb_build_object(
    'ok', true,
    'subscription_id', v_sub.id,
    'amount_minor', v_plan.price_cents,
    'currency', v_plan.currency
  );
end;
$$;

revoke all on function public.pay_learner_subscription_from_wallet_v1(uuid, uuid) from public, anon;
grant execute on function public.pay_learner_subscription_from_wallet_v1(uuid, uuid) to authenticated;

-- ============================================================================
-- RPC 9: Teacher Economy Dashboard Aggregation (10-Section Data)
-- ============================================================================
create or replace function public.get_teacher_economy_dashboard_v1()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_teacher public.teacher_profiles;
  v_currency text;
  v_wallet public.teacher_wallets;
  v_code text;
begin
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  select * into v_teacher from public.teacher_profiles where user_id = v_uid;
  if not found then
    raise exception 'Teacher profile not found' using errcode = '42501';
  end if;

  select c.currency_code into v_currency
  from public.countries c
  where c.country_code = v_teacher.country_code;

  v_currency := coalesce(v_currency, 'TZS');
  v_wallet := public._ensure_teacher_wallet(v_uid, v_teacher.country_code, v_currency);

  select code into v_code from public.referral_codes where teacher_user_id = v_uid;

  return jsonb_build_object(
    'country_code', v_teacher.country_code,
    'currency', v_currency,
    'verification_status', v_teacher.verification_status,
    'referral_code', v_code,
    'wallet', jsonb_build_object(
      'pending_minor', v_wallet.pending_minor,
      'available_minor', v_wallet.available_minor,
      'withdrawn_minor', v_wallet.withdrawn_minor,
      'lesson_earnings_lifetime_minor', v_wallet.lesson_earnings_lifetime_minor,
      'referral_earnings_lifetime_minor', v_wallet.referral_earnings_lifetime_minor
    ),
    'monetized_lessons', coalesce((
      select jsonb_agg(jsonb_build_object(
        'lesson_id', l.id,
        'title', l.title,
        'is_published', l.is_published,
        'role_label', cc.role_label,
        'share_bps', cc.share_bps,
        'validated_events', (
          select count(*) from public.lesson_engagement_events e
          where e.lesson_id = l.id and e.is_validated = true
        ),
        'total_weight', (
          select coalesce(sum(e.engagement_weight), 0) from public.lesson_engagement_events e
          where e.lesson_id = l.id and e.is_validated = true
        ),
        'lifetime_earned_minor', (
          select coalesce(sum(a.allocated_minor), 0) from public.creator_pool_allocations a
          where a.lesson_id = l.id and a.teacher_user_id = v_uid
        )
      ) order by l.created_at desc)
      from public.creator_contributions cc
      join public.lessons l on l.id = cc.lesson_id
      where cc.teacher_user_id = v_uid and cc.is_active = true
    ), '[]'::jsonb),
    'referrals', coalesce((
      select jsonb_agg(jsonb_build_object(
        'relationship_id', rr.id,
        'referred_user_id', rr.referred_user_id,
        'created_at', rr.created_at,
        'conversion_status', rc.status,
        'reward_amount_minor', rc.reward_amount_minor,
        'currency', rc.currency,
        'credited_at', rc.credited_at
      ) order by rr.created_at desc)
      from public.referral_relationships rr
      left join public.referral_conversions rc on rc.relationship_id = rr.id
      where rr.referrer_teacher_user_id = v_uid
    ), '[]'::jsonb),
    'transactions', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', wt.id,
        'category', wt.category,
        'direction', wt.direction,
        'amount_minor', wt.amount_minor,
        'currency', wt.currency,
        'description', wt.description,
        'created_at', wt.created_at
      ) order by wt.created_at desc)
      from (
        select * from public.wallet_transactions
        where teacher_user_id = v_uid
        order by created_at desc
        limit 50
      ) wt
    ), '[]'::jsonb),
    'withdrawals', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', w.id,
        'amount_minor', w.amount_minor,
        'currency', w.currency,
        'payout_method', w.payout_method,
        'payout_destination', w.payout_destination,
        'status', w.status,
        'created_at', w.created_at
      ) order by w.created_at desc)
      from public.wallet_withdrawals w
      where w.teacher_user_id = v_uid
    ), '[]'::jsonb),
    'statements', coalesce((
      select jsonb_agg(jsonb_build_object(
        'period_id', p.id,
        'period_month', p.period_month,
        'currency', p.currency,
        'status', p.status,
        'teacher_allocated_minor', (
          select coalesce(sum(a.allocated_minor), 0)
          from public.creator_pool_allocations a
          where a.period_id = p.id and a.teacher_user_id = v_uid
        ),
        'settled_at', p.settled_at
      ) order by p.period_month desc)
      from public.creator_pool_periods p
      where p.country_code = v_teacher.country_code
    ), '[]'::jsonb)
  );
end;
$$;

revoke all on function public.get_teacher_economy_dashboard_v1() from public, anon;
grant execute on function public.get_teacher_economy_dashboard_v1() to authenticated;

-- ============================================================================
-- RPCs 10-13: Super Admin Controls (Rules, Withdrawals, Reconciliation)
-- ============================================================================
create or replace function public.admin_configure_referral_rule_v1(
  p_country_code text,
  p_currency text,
  p_reward_amount_minor bigint,
  p_eligibility_window_days integer default 90,
  p_is_active boolean default true
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_rule public.referral_reward_rules;
begin
  if not public.has_role('super_admin') then
    raise exception 'Super Admin authorization required' using errcode = '42501';
  end if;

  insert into public.referral_reward_rules (
    country_code, currency, reward_amount_minor, eligibility_window_days, is_active, updated_by
  ) values (
    upper(btrim(p_country_code)), upper(btrim(p_currency)),
    p_reward_amount_minor, p_eligibility_window_days, p_is_active, v_uid
  )
  on conflict (country_code) do update
  set currency = excluded.currency,
      reward_amount_minor = excluded.reward_amount_minor,
      eligibility_window_days = excluded.eligibility_window_days,
      is_active = excluded.is_active,
      updated_by = v_uid,
      updated_at = now()
  returning * into v_rule;

  insert into public.economy_audit_logs (actor_user_id, action, entity_type, entity_id, country_code, details)
  values (
    v_uid, 'referral_rule_updated', 'referral_reward_rule', v_rule.id, v_rule.country_code,
    jsonb_build_object('currency', v_rule.currency, 'reward_amount_minor', v_rule.reward_amount_minor, 'is_active', v_rule.is_active)
  );

  return jsonb_build_object('ok', true, 'rule_id', v_rule.id, 'country_code', v_rule.country_code);
end;
$$;

revoke all on function public.admin_configure_referral_rule_v1(text, text, bigint, integer, boolean) from public, anon;
grant execute on function public.admin_configure_referral_rule_v1(text, text, bigint, integer, boolean) to authenticated;

create or replace function public.admin_review_withdrawal_v1(
  p_withdrawal_id uuid,
  p_action text,
  p_note text default null,
  p_payout_reference text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_w public.wallet_withdrawals;
  v_wallet public.teacher_wallets;
  v_journal_id uuid := gen_random_uuid();
begin
  if not public.has_role('super_admin') then
    raise exception 'Super Admin authorization required' using errcode = '42501';
  end if;

  if p_action not in ('approve', 'mark_paid', 'reject') then
    raise exception 'Invalid withdrawal review action' using errcode = '22023';
  end if;

  select * into v_w from public.wallet_withdrawals where id = p_withdrawal_id for update;
  if not found then
    raise exception 'Withdrawal not found' using errcode = '22023';
  end if;

  select * into v_wallet from public.teacher_wallets where id = v_w.wallet_id for update;

  if p_action = 'approve' and v_w.status = 'pending' then
    update public.wallet_withdrawals
    set status = 'approved', reviewed_by = v_uid, reviewed_at = now(), review_note = p_note, updated_at = now()
    where id = v_w.id;
  elsif p_action = 'mark_paid' and v_w.status in ('pending', 'approved') then
    update public.wallet_withdrawals
    set status = 'paid', reviewed_by = v_uid, reviewed_at = now(), review_note = p_note, payout_reference = p_payout_reference, updated_at = now()
    where id = v_w.id;

    update public.teacher_wallets
    set pending_minor = greatest(0, pending_minor - v_w.amount_minor),
        withdrawn_minor = withdrawn_minor + v_w.amount_minor,
        updated_at = now()
    where id = v_wallet.id
    returning * into v_wallet;

    insert into public.wallet_transactions (
      wallet_id, teacher_user_id, journal_id, country_code, currency,
      category, direction, amount_minor,
      balance_after_available_minor, balance_after_pending_minor,
      reference_type, reference_id, description
    ) values (
      v_wallet.id, v_w.teacher_user_id, v_journal_id, v_w.country_code, v_w.currency,
      'withdrawal_completed', 'debit', v_w.amount_minor,
      v_wallet.available_minor, v_wallet.pending_minor,
      'wallet_withdrawal', v_w.id, 'Withdrawal paid (' || coalesce(p_payout_reference, 'settled') || ')'
    );
  elsif p_action = 'reject' and v_w.status in ('pending', 'approved') then
    update public.wallet_withdrawals
    set status = 'rejected', reviewed_by = v_uid, reviewed_at = now(), review_note = p_note, updated_at = now()
    where id = v_w.id;

    update public.teacher_wallets
    set pending_minor = greatest(0, pending_minor - v_w.amount_minor),
        available_minor = available_minor + v_w.amount_minor,
        updated_at = now()
    where id = v_wallet.id
    returning * into v_wallet;

    insert into public.financial_ledger_entries
      (journal_id, country_code, currency, account_code, teacher_user_id, direction, amount_minor, source_type, source_id, description, created_by)
    values
      (v_journal_id, v_w.country_code, v_w.currency, 'teacher_withdrawal_payable',
       v_w.teacher_user_id, 'debit', v_w.amount_minor, 'wallet_withdrawal', v_w.id, 'Rejected withdrawal released', v_uid),
      (v_journal_id, v_w.country_code, v_w.currency, 'teacher_wallet_available',
       v_w.teacher_user_id, 'credit', v_w.amount_minor, 'wallet_withdrawal', v_w.id, 'Funds returned to available balance', v_uid);

    insert into public.wallet_transactions (
      wallet_id, teacher_user_id, journal_id, country_code, currency,
      category, direction, amount_minor,
      balance_after_available_minor, balance_after_pending_minor,
      reference_type, reference_id, description
    ) values (
      v_wallet.id, v_w.teacher_user_id, v_journal_id, v_w.country_code, v_w.currency,
      'withdrawal_released', 'credit', v_w.amount_minor,
      v_wallet.available_minor, v_wallet.pending_minor,
      'wallet_withdrawal', v_w.id, 'Withdrawal rejected and funds restored'
    );
  else
    raise exception 'Invalid status transition from % via %', v_w.status, p_action using errcode = '22023';
  end if;

  return jsonb_build_object('ok', true, 'withdrawal_id', v_w.id, 'action', p_action);
end;
$$;

revoke all on function public.admin_review_withdrawal_v1(uuid, text, text, text) from public, anon;
grant execute on function public.admin_review_withdrawal_v1(uuid, text, text, text) to authenticated;

create or replace function public.admin_reconcile_economy_v1()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_unbalanced_journals integer;
  v_wallet_mismatches integer;
begin
  if not public.has_role('super_admin') and auth.role() is distinct from 'service_role' then
    raise exception 'Super Admin authorization required' using errcode = '42501';
  end if;

  select count(*) into v_unbalanced_journals
  from (
    select journal_id
    from public.financial_ledger_entries
    group by journal_id
    having sum(case when direction = 'debit' then amount_minor else 0 end)
        <> sum(case when direction = 'credit' then amount_minor else 0 end)
  ) u;

  select count(*) into v_wallet_mismatches
  from public.teacher_wallets w
  where w.available_minor <> coalesce((
    select sum(case when e.direction = 'credit' then e.amount_minor else -e.amount_minor end)
    from public.financial_ledger_entries e
    where e.teacher_user_id = w.teacher_user_id
      and e.currency = w.currency
      and e.account_code = 'teacher_wallet_available'
  ), 0);

  return jsonb_build_object(
    'balanced', (v_unbalanced_journals = 0 and v_wallet_mismatches = 0),
    'unbalanced_journals', v_unbalanced_journals,
    'wallet_mismatches', v_wallet_mismatches,
    'rules', coalesce((
      select jsonb_agg(jsonb_build_object(
        'country_code', r.country_code,
        'currency', r.currency,
        'reward_amount_minor', r.reward_amount_minor,
        'eligibility_window_days', r.eligibility_window_days,
        'is_active', r.is_active
      ) order by r.country_code)
      from public.referral_reward_rules r
    ), '[]'::jsonb),
    'periods', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', p.id,
        'country_code', p.country_code,
        'currency', p.currency,
        'period_month', p.period_month,
        'eligible_gross_minor', p.eligible_gross_minor,
        'creator_pool_minor', p.creator_pool_minor,
        'platform_share_minor', p.platform_share_minor,
        'status', p.status
      ) order by p.period_month desc, p.country_code)
      from public.creator_pool_periods p
    ), '[]'::jsonb),
    'pending_withdrawals', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', w.id,
        'teacher_user_id', w.teacher_user_id,
        'country_code', w.country_code,
        'currency', w.currency,
        'amount_minor', w.amount_minor,
        'payout_method', w.payout_method,
        'payout_destination', w.payout_destination,
        'status', w.status,
        'created_at', w.created_at
      ) order by w.created_at asc)
      from public.wallet_withdrawals w
      where w.status in ('pending', 'approved')
    ), '[]'::jsonb)
  );
end;
$$;

revoke all on function public.admin_reconcile_economy_v1() from public, anon;
grant execute on function public.admin_reconcile_economy_v1() to authenticated;
