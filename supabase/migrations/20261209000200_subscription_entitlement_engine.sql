-- ============================================================================
-- LearnTZ Subscription Entitlement Engine (December 2026 launch specification)
-- Authoritative matrix: Free=my_subjects,practice_centre,achievements;
-- Basic=Free+revision_centre,mock_exams,study_library; Family=Basic.
-- Rafiki AI / AI Homework Assistant are NOT launch-plan benefits.
-- TZ Basic = legacy tz-family-* rows (TZS 15,000/mo, 150,000/yr) re-tiered.
-- TZ Family = TZS 30,000/mo, 300,000/yr (new tz-family2-* rows).
-- Other countries: existing paid rows kept (tier family), free tier added.
-- ============================================================================

begin;

alter table public.subscription_plans
  add column if not exists plan_tier text not null default 'family'
    check (plan_tier in ('free', 'basic', 'family')),
  add column if not exists supersedes_plan_id uuid
    references public.subscription_plans (id) on delete set null;

create unique index if not exists subscription_plans_tier_interval_unique
  on public.subscription_plans (country_code, plan_tier, billing_interval)
  where is_active;

update public.subscription_plans p
set plan_tier = 'basic',
    name = replace(replace(p.name, 'Family', 'Basic'), 'family', 'Basic')
where p.country_code = 'TZ'
  and p.code in ('tz-family-monthly', 'tz-family-annual');

insert into public.subscription_plans
  (country_code, code, name, price_cents, currency, billing_interval, features, is_active, plan_tier)
select c.country_code, lower(c.country_code) || '-free-monthly',
       c.product_name || ' Free', 0, c.currency_code, 'monthly',
       '["My Subjects","Practice Centre","Achievements","1 learner profile"]'::jsonb,
       true, 'free'
from public.countries c
where c.is_enabled
on conflict (country_code, code) do nothing;

insert into public.subscription_plans
  (country_code, code, name, price_cents, currency, billing_interval, features, is_active, plan_tier)
select c.country_code, lower(c.country_code) || '-free-annual',
       c.product_name || ' Free (annual)', 0, c.currency_code, 'annual',
       '["My Subjects","Practice Centre","Achievements","1 learner profile"]'::jsonb,
       true, 'free'
from public.countries c
where c.is_enabled
  and not exists (select 1 from public.subscription_plans p
    where p.country_code = c.country_code and p.plan_tier = 'free' and p.billing_interval = 'annual')
on conflict (country_code, code) do nothing;

insert into public.subscription_plans
  (country_code, code, name, price_cents, currency, billing_interval, features, is_active, plan_tier)
values
  ('TZ', 'tz-family2-monthly', 'LearnTZ Family Monthly', 3000000, 'TZS', 'monthly',
   '["Everything in Basic","Up to 3 learner profiles","Up to 2 additional adults","Family management"]'::jsonb, true, 'family'),
  ('TZ', 'tz-family2-annual', 'LearnTZ Family Annual', 30000000, 'TZS', 'annual',
   '["Everything in Basic","Up to 3 learner profiles","Up to 2 additional adults","Family management","Two months saved vs monthly"]'::jsonb, true, 'family')
on conflict (country_code, code) do nothing;

insert into public.subscription_plans
  (country_code, code, name, price_cents, currency, billing_interval, features, is_active, plan_tier)
select c.country_code, lower(c.country_code) || '-family2-monthly',
       c.product_name || ' Family Monthly',
       case c.country_code
         when 'KE' then 200000 when 'UG' then 5000000 when 'RW' then 2000000
         when 'BI' then 6000000 when 'SS' then 4000000 else 0 end,
       c.currency_code, 'monthly',
       '["Everything in Basic","Up to 3 learner profiles","Family management"]'::jsonb,
       true, 'family'
from public.countries c
where c.is_enabled and c.country_code <> 'TZ'
  and not exists (select 1 from public.subscription_plans p
    where p.country_code = c.country_code and p.plan_tier = 'family'
      and p.billing_interval = 'monthly' and p.is_active)
on conflict (country_code, code) do nothing;

insert into public.subscription_plans
  (country_code, code, name, price_cents, currency, billing_interval, features, is_active, plan_tier)
select c.country_code, lower(c.country_code) || '-family2-annual',
       c.product_name || ' Family Annual',
       (select p.price_cents * 10 from public.subscription_plans p
         where p.country_code = c.country_code and p.plan_tier = 'family'
           and p.billing_interval = 'monthly' and p.is_active
         order by p.price_cents limit 1),
       c.currency_code, 'annual',
       '["Everything in Basic","Up to 3 learner profiles","Family management","Two months saved vs monthly"]'::jsonb,
       true, 'family'
from public.countries c
where c.is_enabled and c.country_code <> 'TZ'
  and exists (select 1 from public.subscription_plans p
    where p.country_code = c.country_code and p.plan_tier = 'family'
      and p.billing_interval = 'monthly' and p.is_active)
  and not exists (select 1 from public.subscription_plans p
    where p.country_code = c.country_code and p.plan_tier = 'family'
      and p.billing_interval = 'annual' and p.is_active)
on conflict (country_code, code) do nothing;


create table if not exists public.plan_features (
  id uuid primary key default gen_random_uuid(),
  plan_id uuid not null references public.subscription_plans (id) on delete cascade,
  feature_key text not null check (feature_key in (
    'my_subjects','practice_centre','achievements','revision_centre',
    'mock_exams','study_library','rafiki_ai','ai_homework_assistant')),
  enabled boolean not null default false,
  limits_json jsonb not null default '{}'::jsonb check (jsonb_typeof(limits_json) = 'object'),
  constraint plan_features_plan_feature_unique unique (plan_id, feature_key)
);
create index if not exists plan_features_plan_idx on public.plan_features (plan_id);

create table if not exists public.plan_entitlement_overrides (
  id uuid primary key default gen_random_uuid(),
  parent_user_id uuid not null references public.parent_accounts (user_id) on delete cascade,
  feature_key text not null check (feature_key in (
    'my_subjects','practice_centre','achievements','revision_centre',
    'mock_exams','study_library','rafiki_ai','ai_homework_assistant')),
  enabled boolean not null,
  limits_json jsonb not null default '{}'::jsonb check (jsonb_typeof(limits_json) = 'object'),
  reason text,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint plan_entitlement_overrides_parent_feature_unique unique (parent_user_id, feature_key)
);

alter table public.plan_features enable row level security;
alter table public.plan_entitlement_overrides enable row level security;
revoke all on public.plan_features, public.plan_entitlement_overrides from public, anon, authenticated;
grant select on public.plan_features to anon, authenticated;
grant select, insert, update, delete on public.plan_entitlement_overrides to authenticated;

drop policy if exists "Anyone can read plan feature matrix" on public.plan_features;
create policy "Anyone can read plan feature matrix" on public.plan_features
  for select to anon, authenticated using (true);
drop policy if exists "Super admins manage plan feature matrix" on public.plan_features;
create policy "Super admins manage plan feature matrix" on public.plan_features
  for all to authenticated
  using (public.has_role('super_admin'))
  with check (public.has_role('super_admin'));
drop policy if exists "Parents read own entitlement overrides" on public.plan_entitlement_overrides;
create policy "Parents read own entitlement overrides" on public.plan_entitlement_overrides
  for select to authenticated using (parent_user_id = (select auth.uid()));
drop policy if exists "Super admins manage entitlement overrides" on public.plan_entitlement_overrides;
create policy "Super admins manage entitlement overrides" on public.plan_entitlement_overrides
  for all to authenticated using (public.has_role('super_admin')) with check (public.has_role('super_admin'));

insert into public.plan_features (plan_id, feature_key, enabled, limits_json)
select p.id, f.feature_key,
       case p.plan_tier when 'free' then f.free_enabled
                        when 'basic' then f.basic_enabled
                        else f.family_enabled end,
       '{}'::jsonb
from public.subscription_plans p
cross join (values
  ('my_subjects', true, true, true),
  ('practice_centre', true, true, true),
  ('achievements', true, true, true),
  ('revision_centre', false, true, true),
  ('mock_exams', false, true, true),
  ('study_library', false, true, true),
  ('rafiki_ai', false, false, false),
  ('ai_homework_assistant', false, false, false)
) as f(feature_key, free_enabled, basic_enabled, family_enabled)
on conflict (plan_id, feature_key) do update
  set enabled = excluded.enabled, limits_json = excluded.limits_json;

update public.plan_features pf
set limits_json = pf.limits_json || jsonb_build_object(
      'max_learners', case p.plan_tier when 'family' then 3 else 1 end,
      'max_additional_adults', case p.plan_tier when 'family' then 2 else 0 end)
from public.subscription_plans p
where pf.plan_id = p.id and pf.feature_key = 'my_subjects';

alter table public.parent_subscriptions drop constraint if exists parent_subscriptions_status_check;
alter table public.parent_subscriptions add constraint parent_subscriptions_status_check check (status in (
  'pending_payment','active','past_due','cancelled','expired','superseded'));

alter table public.payment_transactions
  add column if not exists upgrade_from_subscription_id uuid
    references public.parent_subscriptions (id) on delete set null,
  add column if not exists upgrade_credit_cents bigint not null default 0 check (upgrade_credit_cents >= 0),
  add column if not exists metadata jsonb not null default '{}'::jsonb
    check (jsonb_typeof(metadata) = 'object');

create unique index if not exists parent_subscriptions_one_active_per_parent_idx
  on public.parent_subscriptions (parent_user_id) where status = 'active';

comment on table public.plan_features is 'Authoritative plan feature matrix (Section 3). Resolved server-side only.';

-- 5. Entitlement engine (server-authoritative)
create or replace function public._plan_tier_rank(p_tier text)
returns integer language sql immutable as $$
  select case p_tier when 'free' then 0 when 'basic' then 1 when 'family' then 2 else -1 end;
$$;

create or replace function public._resolve_effective_subscription(p_parent_user_id uuid)
returns public.parent_subscriptions
language plpgsql stable security definer set search_path = ''
as $$
declare v_sub public.parent_subscriptions;
begin
  select * into v_sub from public.parent_subscriptions s
  where s.parent_user_id = p_parent_user_id and s.status = 'active'
    and (s.current_period_end is null or s.current_period_end > now())
  order by s.created_at desc limit 1;
  if found then return v_sub; end if;
  select * into v_sub from public.parent_subscriptions s
  where s.parent_user_id = p_parent_user_id
    and s.status in ('cancelled', 'expired')
    and s.current_period_end is not null
    and s.current_period_end > now() - interval '7 days'
    and s.current_period_end <= now()
  order by s.current_period_end desc limit 1;
  if found then return v_sub; end if;
  -- NOTE: no fallback to long-expired 'active' rows: a paid period that
  -- ended more than 7 days ago resolves to Free (expiry, not grace).
  return null;
end;
$$;
revoke all on function public._resolve_effective_subscription(uuid) from public, anon, authenticated;

create or replace function public.get_effective_entitlements(p_learner_id uuid default null)
returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_parent uuid; v_sub public.parent_subscriptions; v_plan public.subscription_plans;
  v_country text; v_grace boolean := false;
  v_ent jsonb := '{}'::jsonb; v_limits jsonb := '{}'::jsonb;
  v_learner_count integer := 0; v_adult_count integer := 0;
begin
  if p_learner_id is not null then
    if not public.is_authorized_learner_access(p_learner_id) then
      raise exception 'Authorized learner access is required' using errcode = '42501';
    end if;
    select created_by_parent_user_id, country_code into v_parent, v_country
    from public.learners where id = p_learner_id;
    if v_parent is null then raise exception 'Learner not found' using errcode = 'P0002'; end if;
  else
    v_parent := auth.uid();
    if v_parent is null then raise exception 'Authentication is required' using errcode = '28000'; end if;
    select country_code into v_country from public.parent_accounts where user_id = v_parent;
  end if;
  v_sub := public._resolve_effective_subscription(v_parent);
  if v_sub.id is not null then
    select * into v_plan from public.subscription_plans where id = v_sub.plan_id;
    v_grace := v_sub.status in ('cancelled','expired');
  end if;
  if v_plan.id is null then
    select * into v_plan from public.subscription_plans
    where country_code = coalesce(v_country, 'TZ') and plan_tier = 'free'
      and billing_interval = 'monthly' and is_active
    order by price_cents limit 1;
  end if;
  select coalesce(jsonb_object_agg(pf.feature_key, pf.enabled), '{}'::jsonb),
         coalesce((select jsonb_object_agg(pf2.feature_key, pf2.limits_json)
                     from public.plan_features pf2 where pf2.plan_id = v_plan.id), '{}'::jsonb)
    into v_ent, v_limits
  from public.plan_features pf where pf.plan_id = v_plan.id;
  select v_ent || coalesce(jsonb_object_agg(o.feature_key, o.enabled), '{}'::jsonb)
    into v_ent
  from public.plan_entitlement_overrides o
  where o.parent_user_id = v_parent;

  select count(*)::integer into v_learner_count
  from public.learners l
  where l.created_by_parent_user_id = v_parent and l.status = 'active';
  select count(*)::integer into v_adult_count
  from public.parent_learners pl
  join public.learners l on l.id = pl.learner_id
  where l.created_by_parent_user_id = v_parent
    and pl.relationship_role = 'guardian' and pl.relationship_status = 'active';
  return jsonb_build_object(
    'plan', coalesce(v_plan.plan_tier, 'free'),
    'plan_code', v_plan.code, 'plan_id', v_plan.id, 'plan_name', v_plan.name,
    'billing_interval', v_plan.billing_interval, 'price_cents', v_plan.price_cents,
    'currency', v_plan.currency, 'country_code', coalesce(v_country, v_plan.country_code),
    'subscription_id', v_sub.id, 'subscription_status', coalesce(v_sub.status, 'free'),
    'current_period_start', v_sub.current_period_start,
    'current_period_end', v_sub.current_period_end,
    'in_grace_period', v_grace, 'entitlements', v_ent,
    'limits', jsonb_build_object(
      'max_learners', coalesce((v_limits->'my_subjects'->>'max_learners')::integer,
                     case when v_plan.plan_tier = 'family' then 3 else 1 end),
      'current_learners', v_learner_count,
      'can_add_learner', v_learner_count < coalesce((v_limits->'my_subjects'->>'max_learners')::integer,
                     case when v_plan.plan_tier = 'family' then 3 else 1 end),
      'max_additional_adults', coalesce((v_limits->'my_subjects'->>'max_additional_adults')::integer,
                     case when v_plan.plan_tier = 'family' then 2 else 0 end),
      'current_additional_adults', v_adult_count,
      'can_invite_adult', v_plan.plan_tier = 'family'
                     and v_adult_count < coalesce((v_limits->'my_subjects'->>'max_additional_adults')::integer, 2)
    )
  );
end;
$$;
revoke all on function public.get_effective_entitlements(uuid) from public, anon;
grant execute on function public.get_effective_entitlements(uuid) to authenticated, service_role;

create or replace function public.learner_has_feature(p_learner_id uuid, p_feature_key text)
returns boolean language plpgsql stable security definer set search_path = ''
as $$
declare v_parent uuid; v_plan public.subscription_plans; v_sub public.parent_subscriptions;
begin
  select created_by_parent_user_id into v_parent from public.learners where id = p_learner_id;
  if v_parent is null then return false; end if;
  v_sub := public._resolve_effective_subscription(v_parent);
  if v_sub.id is not null then
    select * into v_plan from public.subscription_plans where id = v_sub.plan_id;
  end if;
  if v_plan.id is null then
    select * into v_plan from public.subscription_plans
    where country_code = (select country_code from public.learners where id = p_learner_id)
      and plan_tier = 'free' and billing_interval = 'monthly' and is_active
    order by price_cents limit 1;
  end if;
  if exists (select 1 from public.plan_entitlement_overrides o
             where o.parent_user_id = v_parent and o.feature_key = p_feature_key) then
    return (select o.enabled from public.plan_entitlement_overrides o
            where o.parent_user_id = v_parent and o.feature_key = p_feature_key);
  end if;
  return coalesce((select pf.enabled from public.plan_features pf
                   where pf.plan_id = v_plan.id and pf.feature_key = p_feature_key), false);
end;
$$;
revoke all on function public.learner_has_feature(uuid, text) from public, anon;
grant execute on function public.learner_has_feature(uuid, text) to authenticated, service_role;

create or replace function public.parent_has_feature(p_feature_key text)
returns boolean language plpgsql stable security definer set search_path = ''
as $$
declare v_uid uuid := auth.uid(); v_learner uuid;
begin
  if v_uid is null then return false; end if;
  select id into v_learner from public.learners
  where created_by_parent_user_id = v_uid order by created_at limit 1;
  if v_learner is null then
    -- No learner yet: resolve against the parent's own effective plan
    -- (override > plan matrix). Overrides alone must not deny paid plans.
    if exists (select 1 from public.plan_entitlement_overrides o
               where o.parent_user_id = v_uid and o.feature_key = p_feature_key) then
      return (select o.enabled from public.plan_entitlement_overrides o
              where o.parent_user_id = v_uid and o.feature_key = p_feature_key);
    end if;
    return coalesce(
      ((public.get_effective_entitlements(null) -> 'entitlements') ->> p_feature_key)::boolean,
      false);
  end if;
  return public.learner_has_feature(v_learner, p_feature_key);
end;
$$;
revoke all on function public.parent_has_feature(text) from public, anon;
grant execute on function public.parent_has_feature(text) to authenticated, service_role;


-- 6. Automatic Free subscription: trigger for new parents + backfill for existing.
create or replace function public._ensure_free_subscription(p_parent_user_id uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare v_country text; v_plan public.subscription_plans;
begin
  select country_code into v_country from public.parent_accounts where user_id = p_parent_user_id;
  if v_country is null then v_country := 'TZ'; end if;
  select * into v_plan from public.subscription_plans
  where country_code = v_country and plan_tier = 'free'
    and is_active order by billing_interval = 'annual', price_cents limit 1;
  if v_plan.id is null then return; end if;
  insert into public.parent_subscriptions
    (parent_user_id, plan_id, status, current_period_start, current_period_end)
  values (p_parent_user_id, v_plan.id, 'active', now(), now() + interval '100 years')
  on conflict (parent_user_id) where status = 'active' do nothing;
end;
$$;
revoke all on function public._ensure_free_subscription(uuid) from public, anon, authenticated;

create or replace function public._parent_account_free_subscription_trigger()
returns trigger language plpgsql security definer set search_path = ''
as $$ begin perform public._ensure_free_subscription(new.user_id); return new; end; $$;

drop trigger if exists parent_accounts_assign_free_subscription
  on public.parent_accounts;
create trigger parent_accounts_assign_free_subscription
  after insert on public.parent_accounts
  for each row execute function public._parent_account_free_subscription_trigger();

do $$
declare r record;
begin
  for r in select user_id from public.parent_accounts loop
    perform public._ensure_free_subscription(r.user_id);
  end loop;
end $$;

-- 7. Learner + adult capacity enforcement.
create or replace function public._check_learner_capacity_trigger()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare
  v_parent uuid := new.created_by_parent_user_id;
  v_sub public.parent_subscriptions; v_plan public.subscription_plans;
  v_count integer; v_max integer;
begin
  if v_parent is null then return new; end if;
  v_sub := public._resolve_effective_subscription(v_parent);
  if v_sub.id is not null then
    select * into v_plan from public.subscription_plans where id = v_sub.plan_id;
  end if;
  if v_plan.id is null then
    select * into v_plan from public.subscription_plans
    where country_code = coalesce(new.country_code, 'TZ') and plan_tier = 'free'
      and billing_interval = 'monthly' and is_active
    order by price_cents limit 1;
  end if;
  select coalesce((pf.limits_json->>'max_learners')::integer, 1) into v_max
  from public.plan_features pf
  where pf.plan_id = v_plan.id and pf.feature_key = 'my_subjects';
  v_max := coalesce(v_max, case when v_plan.plan_tier = 'family' then 3 else 1 end);
  select count(*)::integer into v_count from public.learners
  where created_by_parent_user_id = v_parent and status = 'active'
    and (tg_op <> 'INSERT' or id is distinct from new.id);
  if v_count >= v_max then
    raise exception 'Learner profile limit reached for the % plan (% profiles maximum). Upgrade to add more learners.',
      coalesce(v_plan.plan_tier, 'free'), v_max using errcode = '42501';
  end if;
  return new;
end;
$$;

drop trigger if exists learners_enforce_plan_capacity on public.learners;
create trigger learners_enforce_plan_capacity
  before insert or update of status, created_by_parent_user_id on public.learners
  for each row execute function public._check_learner_capacity_trigger();

create or replace function public._check_guardian_capacity_trigger()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare
  v_parent uuid; v_sub public.parent_subscriptions; v_plan public.subscription_plans;
  v_count integer; v_max integer;
begin
  if new.relationship_role <> 'guardian' or new.relationship_status <> 'active' then
    return new;
  end if;
  select created_by_parent_user_id into v_parent from public.learners where id = new.learner_id;
  if v_parent is null then return new; end if;
  v_sub := public._resolve_effective_subscription(v_parent);
  if v_sub.id is not null then
    select * into v_plan from public.subscription_plans where id = v_sub.plan_id;
  end if;
  if v_plan.id is null or v_plan.plan_tier <> 'family' then
    raise exception 'Adding adults requires a Family plan' using errcode = '42501';
  end if;
  select coalesce((pf.limits_json->>'max_additional_adults')::integer, 2) into v_max
  from public.plan_features pf
  where pf.plan_id = v_plan.id and pf.feature_key = 'my_subjects';
  select count(distinct pl.parent_user_id)::integer into v_count
  from public.parent_learners pl
  join public.learners l on l.id = pl.learner_id
  where l.created_by_parent_user_id = v_parent
    and pl.relationship_role = 'guardian' and pl.relationship_status = 'active'
    and pl.parent_user_id <> v_parent;
  if v_count >= coalesce(v_max, 2) then
    raise exception 'Additional adult limit reached for the Family plan (owner + % adults maximum).',
      coalesce(v_max, 2) using errcode = '42501';
  end if;
  return new;
end;
$$;

drop trigger if exists parent_learners_enforce_adult_capacity on public.parent_learners;
create trigger parent_learners_enforce_adult_capacity
  before insert or update of relationship_role, relationship_status on public.parent_learners
  for each row execute function public._check_guardian_capacity_trigger();

comment on column public.subscription_plans.plan_tier is 'free | basic | family. Country prices remain configurable rows.';


-- 8. Upgrades: pro-rated credit, pending payment never removes entitlement.
create or replace function public.get_plan_price(p_country_code text, p_plan_code text)
returns table (plan_id uuid, plan_tier text, price_cents bigint, currency text,
               billing_interval text, country_code text, plan_name text, plan_code text, is_active boolean)
language sql stable security definer set search_path = ''
as $$
  select p.id, p.plan_tier, p.price_cents, p.currency, p.billing_interval,
         p.country_code, p.name, p.code, p.is_active
  from public.subscription_plans p
  where p.country_code = p_country_code and p.code = p_plan_code
$$;
revoke all on function public.get_plan_price(text, text) from public, anon;
grant execute on function public.get_plan_price(text, text) to authenticated, service_role;

-- payment_transactions.provider historically allowed only mobile-money
-- providers; upgrade checkout initiated in-app uses provider 'manual'
-- (settlement is still service_role-only via settle_verified_payment).
alter table public.payment_transactions
  drop constraint if exists payment_transactions_provider_check;
alter table public.payment_transactions
  add constraint payment_transactions_provider_check
  check (provider in ('mpesa_tz', 'mpesa_ke', 'airtel_money', 'tigo_pesa', 'manual'));

create or replace function public.start_upgrade_checkout(p_target_plan_id uuid, p_payment_method text default 'manual')
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_country text; v_current_sub public.parent_subscriptions;
  v_current_plan public.subscription_plans; v_target public.subscription_plans;
  v_days_remaining numeric; v_credit bigint := 0; v_amount bigint;
  v_period_days numeric; v_tx_id uuid; v_ref text; v_provider text;
  v_sub_for_tx uuid;
begin
  if auth.role() is distinct from 'authenticated' and auth.role() is distinct from 'service_role' then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  if v_uid is null then raise exception 'Authentication is required' using errcode = '28000'; end if;
  select country_code into v_country from public.parent_accounts where user_id = v_uid;
  if not found then
    raise exception 'An active parent account is required' using errcode = '42501';
  end if;
  v_provider := case
    when p_payment_method in ('mpesa_tz', 'mpesa_ke', 'airtel_money', 'tigo_pesa') then p_payment_method
    else 'manual' end;
  select * into v_target from public.subscription_plans where id = p_target_plan_id;
  if v_target.id is null then raise exception 'Target plan not found' using errcode = 'P0002'; end if;
  if not v_target.is_active then raise exception 'Target plan is not available' using errcode = '42501'; end if;
  if v_target.country_code <> v_country then
    raise exception 'Target plan country does not match your account country' using errcode = '42501';
  end if;
  if v_target.plan_tier = 'free' then
    raise exception 'Free plan does not require upgrade checkout' using errcode = '42501';
  end if;
  v_current_sub := public._resolve_effective_subscription(v_uid);
  if v_current_sub.id is not null then
    select * into v_current_plan from public.subscription_plans where id = v_current_sub.plan_id;
    if v_current_plan.plan_tier = 'family' then
      raise exception 'You are already on the Family plan' using errcode = '42501';
    end if;
    if v_current_plan.plan_tier = 'basic' and v_target.plan_tier <> 'family' then
      raise exception 'Upgrades from Basic must target Family' using errcode = '42501';
    end if;
    if v_current_plan.plan_tier = v_target.plan_tier then
      raise exception 'You are already on the % plan', v_target.plan_tier using errcode = '42501';
    end if;
  end if;
  if v_current_sub.id is not null and v_current_plan.price_cents > 0
     and v_current_sub.current_period_end is not null
     and v_current_sub.current_period_end > now() then
    v_period_days := greatest(extract(epoch from (v_current_sub.current_period_end - coalesce(v_current_sub.current_period_start, now() - interval '30 days'))) / 86400.0, 1);
    v_days_remaining := greatest(extract(epoch from (v_current_sub.current_period_end - now())) / 86400.0, 0);
    v_credit := floor(v_current_plan.price_cents * (v_days_remaining / v_period_days))::bigint;
  end if;
  v_amount := greatest(v_target.price_cents - v_credit, 0);
  v_ref := 'UPG-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 20));
  -- payment_transactions.subscription_id is NOT NULL (composite FK to
  -- parent_subscriptions): attach to the current subscription, or create a
  -- pending_payment row for the target plan when none exists yet.
  v_sub_for_tx := v_current_sub.id;
  if v_sub_for_tx is null then
    insert into public.parent_subscriptions (parent_user_id, plan_id, status)
    values (v_uid, v_target.id, 'pending_payment')
    returning id into v_sub_for_tx;
  end if;
  insert into public.payment_transactions
    (parent_user_id, subscription_id, provider, reference, amount,
     currency, status, upgrade_from_subscription_id, upgrade_credit_cents, metadata)
  values
    (v_uid, v_sub_for_tx, v_provider, v_ref, v_amount, v_target.currency,
     'pending', v_current_sub.id, v_credit,
     jsonb_build_object('is_upgrade', true, 'from_plan', v_current_plan.plan_tier,
                        'to_plan', v_target.plan_tier, 'to_plan_id', v_target.id,
                        'payment_method', p_payment_method, 'posted_amount_cents', v_amount))
  returning id into v_tx_id;
  return jsonb_build_object(
    'transaction_id', v_tx_id, 'provider_reference', v_ref,
    'from_subscription_id', v_current_sub.id, 'from_plan', v_current_plan.plan_tier,
    'to_plan_id', v_target.id, 'to_plan', v_target.plan_tier,
    'target_price_cents', v_target.price_cents, 'upgrade_credit_cents', v_credit,
    'amount_due_cents', v_amount, 'currency', v_target.currency,
    'billing_interval', v_target.billing_interval, 'status', 'pending');
end;
$$;
revoke all on function public.start_upgrade_checkout(uuid, text) from public, anon;

-- 9. Payment settlement: verified payment activates/replaces subscription.
create or replace function public.settle_verified_payment(p_transaction_id uuid)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  v_tx public.payment_transactions; v_sub public.parent_subscriptions;
  v_plan public.subscription_plans; v_parent uuid; v_end timestamptz;
  v_plan_id uuid; v_is_upgrade boolean; v_keep uuid;
begin
  if auth.role() is distinct from 'service_role' then
    raise exception 'Only verified webhook settlement may activate subscriptions' using errcode = '42501';
  end if;
  select * into v_tx from public.payment_transactions where id = p_transaction_id for update;
  if v_tx.id is null then raise exception 'Transaction not found' using errcode = 'P0002'; end if;
  -- Idempotent: a succeeded transaction settles exactly once, even if the
  -- subscription it activated was later superseded by a further upgrade.
  if v_tx.status = 'succeeded' then
    return jsonb_build_object('already_settled', true, 'subscription_id', v_tx.subscription_id,
                              'plan', (select p.plan_tier from public.subscription_plans p
                                       join public.parent_subscriptions s on s.plan_id = p.id
                                       where s.id = v_tx.subscription_id));
  end if;
  if v_tx.status <> 'pending' then
    raise exception 'Only pending payments can be settled (status: %)', v_tx.status using errcode = '42501';
  end if;
  v_parent := v_tx.parent_user_id;
  v_is_upgrade := coalesce((v_tx.metadata->>'is_upgrade')::boolean, false);
  if v_tx.subscription_id is not null then
    select * into v_sub from public.parent_subscriptions where id = v_tx.subscription_id;
    if v_sub.id is not null and v_sub.status = 'expired' then
      raise exception 'Expired subscription cannot be settled' using errcode = '42501';
    end if;
  end if;
  -- Upgrade transactions point at the FROM subscription; the target plan is
  -- carried in metadata. Classic mobile-money checkouts point at a
  -- pending_payment row that already carries the target plan.
  if v_is_upgrade and v_tx.metadata->>'to_plan_id' is not null then
    v_plan_id := (v_tx.metadata->>'to_plan_id')::uuid;
  else
    v_plan_id := v_sub.plan_id;
  end if;
  select * into v_plan from public.subscription_plans where id = v_plan_id;
  if v_plan.id is null then raise exception 'Plan not found' using errcode = 'P0002'; end if;
  if v_plan.plan_tier = 'free' then v_end := now() + interval '100 years';
  elsif v_plan.billing_interval = 'annual' then v_end := now() + interval '1 year';
  else v_end := now() + interval '1 month'; end if;
  -- Row to activate in place (classic checkout pending_payment) vs. fresh
  -- entitlement row (upgrade, where the tx points at the FROM subscription).
  v_keep := case
    when v_sub.id is not null and v_sub.plan_id = v_plan.id
         and v_sub.status in ('pending_payment', 'past_due', 'cancelled')
    then v_sub.id else null end;
  -- Supersede every live row except the one kept (preserves history;
  -- keeps the one-active-per-parent index satisfied for the insert below).
  update public.parent_subscriptions s
  set status = 'superseded'
  where s.parent_user_id = v_parent and s.status in ('active', 'pending_payment', 'past_due')
    and s.id is distinct from v_keep;
  if v_keep is not null then
    update public.parent_subscriptions s
    set status = 'active', current_period_start = now(), current_period_end = v_end
    where s.id = v_sub.id
    returning * into v_sub;
  else
    insert into public.parent_subscriptions
      (parent_user_id, plan_id, status, current_period_start, current_period_end)
    values (v_parent, v_plan.id, 'active', now(), v_end)
    returning * into v_sub;
    update public.payment_transactions t set subscription_id = v_sub.id where t.id = v_tx.id;
  end if;
  update public.payment_transactions t
  set status = 'succeeded'
  where t.id = v_tx.id and t.status <> 'succeeded';
  return jsonb_build_object('settled', true, 'subscription_id', v_sub.id,
                            'plan', v_plan.plan_tier, 'plan_code', v_plan.code,
                            'current_period_end', v_end,
                            'upgrade_credit_cents', v_tx.upgrade_credit_cents);
end;
$$;
revoke all on function public.settle_verified_payment(uuid) from public, anon, authenticated;
grant execute on function public.settle_verified_payment(uuid) to service_role;

-- 9b. Classic mobile-money webhook activation must supersede the
-- auto-provisioned Free row (one-active-per-parent index), mirroring
-- settle_verified_payment. Without this, first-purchase activation fails.
create or replace function public.process_mobile_money_webhook(
  p_provider text, p_reference text, p_status text, p_amount bigint,
  p_currency text, p_raw_response jsonb default '{}'::jsonb)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  v_tx public.payment_transactions; v_sub public.parent_subscriptions;
  v_plan public.subscription_plans; v_period_interval interval;
  v_base_time timestamptz; v_new_end timestamptz;
  v_clean_ref text := btrim(coalesce(p_reference, ''));
  v_clean_currency text := upper(btrim(coalesce(p_currency, '')));
begin
  if auth.role() is distinct from 'service_role' then
    raise exception 'Service role authorization is required' using errcode = '42501';
  end if;
  if p_provider is null or p_provider not in ('mpesa_tz', 'mpesa_ke', 'airtel_money', 'tigo_pesa') then
    raise exception 'Unsupported mobile money provider' using errcode = '22023';
  end if;
  if char_length(v_clean_ref) < 4 then
    raise exception 'Valid transaction reference is required' using errcode = '22023';
  end if;
  if p_status is null or p_status not in ('succeeded', 'failed') then
    raise exception 'Webhook status must be succeeded or failed' using errcode = '22023';
  end if;
  if p_amount is null or p_amount <= 0 or v_clean_currency !~ '^[A-Z]{3}$' then
    raise exception 'Valid positive amount and ISO currency code are required' using errcode = '22023';
  end if;
  select * into v_tx from public.payment_transactions
  where reference = v_clean_ref and provider = p_provider for update;
  if not found then
    raise exception 'Payment transaction not found for provider reference' using errcode = '22023';
  end if;
  if v_tx.amount <> p_amount or upper(v_tx.currency) <> v_clean_currency then
    raise exception 'Payment amount or currency mismatch' using errcode = '22023';
  end if;
  select * into v_sub from public.parent_subscriptions where id = v_tx.subscription_id for update;
  if v_tx.status in ('succeeded', 'failed', 'refunded') then
    return jsonb_build_object(
      'ok', true, 'idempotent', true, 'transaction_id', v_tx.id,
      'reference', v_tx.reference, 'transaction_status', v_tx.status,
      'subscription_id', v_sub.id, 'subscription_status', v_sub.status,
      'current_period_end', v_sub.current_period_end);
  end if;
  select * into v_plan from public.subscription_plans where id = v_sub.plan_id;
  update public.payment_transactions
  set status = p_status, raw_response = coalesce(p_raw_response, '{}'::jsonb)
  where id = v_tx.id returning * into v_tx;
  if p_status = 'succeeded' then
    v_period_interval := case v_plan.billing_interval
      when 'monthly' then interval '1 month'
      when 'quarterly' then interval '3 months'
      when 'annual' then interval '1 year'
    end;
    if v_sub.status = 'active' and v_sub.current_period_end is not null and v_sub.current_period_end > now() then
      v_base_time := v_sub.current_period_end;
    else
      v_base_time := now();
    end if;
    v_new_end := v_base_time + v_period_interval;
    -- Supersede any OTHER live subscription (e.g. auto-Free) before
    -- activating this row, preserving history under the one-active index.
    update public.parent_subscriptions s
    set status = 'superseded'
    where s.parent_user_id = v_sub.parent_user_id and s.status = 'active' and s.id <> v_sub.id;
    update public.parent_subscriptions
    set status = 'active',
        current_period_start = coalesce(v_sub.current_period_start, now()),
        current_period_end = v_new_end,
        auto_renew = true
    where id = v_sub.id
    returning * into v_sub;
  else
    if v_sub.status = 'pending_payment' then
      update public.parent_subscriptions
      set status = 'past_due' where id = v_sub.id returning * into v_sub;
    end if;
  end if;
  perform public.write_audit_log(
    null, v_sub.parent_user_id, 'billing.webhook_processed',
    jsonb_build_object(
      'transaction_id', v_tx.id, 'subscription_id', v_sub.id,
      'provider', v_tx.provider, 'reference', v_tx.reference,
      'transaction_status', v_tx.status, 'subscription_status', v_sub.status
    ));
  return jsonb_build_object(
    'ok', true, 'idempotent', false, 'transaction_id', v_tx.id,
    'reference', v_tx.reference, 'transaction_status', v_tx.status,
    'subscription_id', v_sub.id, 'subscription_status', v_sub.status,
    'current_period_end', v_sub.current_period_end);
end;
$$;
revoke all on function public.process_mobile_money_webhook(text, text, text, bigint, text, jsonb) from public, anon, authenticated;
grant execute on function public.process_mobile_money_webhook(text, text, text, bigint, text, jsonb) to service_role;

-- 9c. Legacy "has active subscription" helpers treated ANY active row as
-- paid. Auto-provisioned Free rows are active too, so both helpers now
-- delegate to the resolver and require a paid tier. Signatures unchanged.
create or replace function public.has_active_parent_subscription(p_parent_user_id uuid default null)
returns boolean language plpgsql stable security definer set search_path = ''
as $$
declare
  v_parent_user_id uuid := coalesce(p_parent_user_id, auth.uid());
  v_sub public.parent_subscriptions;
begin
  if auth.role() is distinct from 'service_role'
     and v_parent_user_id is distinct from auth.uid() then
    raise exception 'Cannot inspect another parent account subscription'
      using errcode = '42501';
  end if;
  if v_parent_user_id is null then
    return false;
  end if;
  v_sub := public._resolve_effective_subscription(v_parent_user_id);
  if v_sub.id is null then return false; end if;
  return exists (
    select 1 from public.subscription_plans p
    where p.id = v_sub.plan_id and p.plan_tier in ('basic', 'family')
  );
end;
$$;

create or replace function public.has_active_learner_subscription_for_session(p_learner_id uuid, p_session_token text)
returns boolean language plpgsql stable security definer set search_path = ''
as $$
declare v_parent uuid; v_sub public.parent_subscriptions;
begin
  if not public.is_active_learner_session_for(p_learner_id, p_session_token) then
    raise exception 'Invalid or expired learner session' using errcode = '42501';
  end if;
  select created_by_parent_user_id into v_parent
  from public.learners where id = p_learner_id;
  if v_parent is null then return false; end if;
  v_sub := public._resolve_effective_subscription(v_parent);
  if v_sub.id is null then return false; end if;
  return exists (
    select 1 from public.subscription_plans p
    where p.id = v_sub.plan_id and p.plan_tier in ('basic', 'family')
  );
end;
$$;


-- 10. Backend entitlement gates (wrap legacy bodies; direct legacy access revoked).
create or replace function public._require_learner_feature(p_learner_id uuid, p_feature_key text)
returns void language plpgsql security definer set search_path = ''
as $$
begin
  if not public.learner_has_feature(p_learner_id, p_feature_key) then
    raise exception 'This feature is not included in your current plan. Upgrade to Basic or Family to unlock %.',
      p_feature_key using errcode = '42501';
  end if;
end;
$$;
revoke all on function public._require_learner_feature(uuid, text) from public, anon, authenticated;

revoke all on function public.start_exam_v2_attempt(uuid, uuid) from public, anon, authenticated;
revoke all on function public.start_learner_exam_attempt(uuid, uuid) from public, anon, authenticated;
revoke all on function public.get_learning_resources(text, uuid, uuid, text, integer) from public, anon, authenticated;
revoke all on function public.get_learner_revision_overview(uuid) from public, anon, authenticated;
revoke all on function public.get_learner_revision_overview_for_session(uuid, text) from public, anon, authenticated;
revoke all on function public.get_learner_revision_drill_catalog(uuid) from public, anon, authenticated;


-- Rename only on a fresh apply: on a database where this migration already
-- ran, the legacy bodies already carry the _legacy_ names and the public
-- names below are the entitlement wrappers, so re-running must be a no-op.
do $$
declare
  v_pairs text[][] := array[
    array['start_exam_v2_attempt', 'uuid, uuid', '_legacy_start_exam_v2_attempt'],
    array['start_learner_exam_attempt', 'uuid, uuid', '_legacy_start_learner_exam_attempt'],
    array['get_learning_resources', 'text, uuid, uuid, text, integer', '_legacy_get_learning_resources'],
    array['get_learner_revision_overview', 'uuid', '_legacy_get_learner_revision_overview'],
    array['get_learner_revision_overview_for_session', 'uuid, text', '_legacy_get_learner_revision_overview_for_session'],
    array['get_learner_revision_drill_catalog', 'uuid', '_legacy_get_learner_revision_drill_catalog']
  ];
  v_pair text[];
begin
  foreach v_pair slice 1 in array v_pairs loop
    if exists (
      select 1 from pg_proc p
      join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public'
        and p.proname = v_pair[1]
        and oidvectortypes(p.proargtypes) = v_pair[2]
    ) and not exists (
      select 1 from pg_proc p
      join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public'
        and p.proname = v_pair[3]
        and oidvectortypes(p.proargtypes) = v_pair[2]
    ) then
      execute format(
        'alter function public.%I(%s) rename to %I',
        v_pair[1], v_pair[2], v_pair[3]
      );
    end if;
  end loop;
end $$;

create or replace function public.start_exam_v2_attempt(p_examination_id uuid, p_learner_id uuid)
returns jsonb language plpgsql security definer set search_path = ''
as $$
begin
  perform public._require_learner_feature(p_learner_id, 'mock_exams');
  return public._legacy_start_exam_v2_attempt(p_examination_id, p_learner_id);
end;
$$;

create or replace function public.start_learner_exam_attempt(p_mock_exam_id uuid, p_learner_id uuid)
returns jsonb language plpgsql security definer set search_path = ''
as $$
begin
  perform public._require_learner_feature(p_learner_id, 'mock_exams');
  return public._legacy_start_learner_exam_attempt(p_mock_exam_id, p_learner_id);
end;
$$;

create or replace function public.get_learning_resources(
  p_country_code text, p_curriculum_id uuid default null, p_subject_id uuid default null,
  p_resource_type text default null, p_limit integer default 50)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare v_parent uuid := auth.uid(); v_learner uuid;
begin
  if v_parent is null then raise exception 'Authentication is required' using errcode = '28000'; end if;
  select id into v_learner from public.learners
  where created_by_parent_user_id = v_parent order by created_at limit 1;
  if v_learner is not null then
    perform public._require_learner_feature(v_learner, 'study_library');
  elsif not public.parent_has_feature('study_library') then
    raise exception 'This feature is not included in your current plan. Upgrade to Basic or Family to unlock study_library.'
      using errcode = '42501';
  end if;
  return public._legacy_get_learning_resources(p_country_code, p_curriculum_id, p_subject_id, p_resource_type, p_limit);
end;
$$;

create or replace function public.get_learner_revision_overview(p_learner_id uuid)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
  perform public._require_learner_feature(p_learner_id, 'revision_centre');
  return public._legacy_get_learner_revision_overview(p_learner_id);
end;
$$;

create or replace function public.get_learner_revision_overview_for_session(p_learner_id uuid, p_session_token text)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
  perform public._require_learner_feature(p_learner_id, 'revision_centre');
  return public._legacy_get_learner_revision_overview_for_session(p_learner_id, p_session_token);
end;
$$;

create or replace function public.get_learner_revision_drill_catalog(p_learner_id uuid)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
  perform public._require_learner_feature(p_learner_id, 'revision_centre');
  return public._legacy_get_learner_revision_drill_catalog(p_learner_id);
end;
$$;

revoke all on function public._legacy_start_exam_v2_attempt(uuid, uuid) from public, anon, authenticated;
revoke all on function public._legacy_start_learner_exam_attempt(uuid, uuid) from public, anon, authenticated;
revoke all on function public._legacy_get_learning_resources(text, uuid, uuid, text, integer) from public, anon, authenticated;
revoke all on function public._legacy_get_learner_revision_overview(uuid) from public, anon, authenticated;
revoke all on function public._legacy_get_learner_revision_overview_for_session(uuid, text) from public, anon, authenticated;
revoke all on function public._legacy_get_learner_revision_drill_catalog(uuid) from public, anon, authenticated;
grant execute on function public._legacy_start_exam_v2_attempt(uuid, uuid) to service_role;
grant execute on function public._legacy_start_learner_exam_attempt(uuid, uuid) to service_role;
grant execute on function public._legacy_get_learning_resources(text, uuid, uuid, text, integer) to service_role;
grant execute on function public._legacy_get_learner_revision_overview(uuid) to service_role;
grant execute on function public._legacy_get_learner_revision_overview_for_session(uuid, text) to service_role;
grant execute on function public._legacy_get_learner_revision_drill_catalog(uuid) to service_role;

grant execute on function public.start_exam_v2_attempt(uuid, uuid) to authenticated, service_role;
grant execute on function public.start_learner_exam_attempt(uuid, uuid) to authenticated, service_role;
grant execute on function public.get_learning_resources(text, uuid, uuid, text, integer) to authenticated, service_role;
grant execute on function public.get_learner_revision_overview(uuid) to authenticated, service_role;
grant execute on function public.get_learner_revision_overview_for_session(uuid, text) to authenticated, service_role;
grant execute on function public.get_learner_revision_drill_catalog(uuid) to authenticated, service_role;

commit;

grant execute on function public.start_upgrade_checkout(uuid, text) to authenticated, service_role;
