-- Cross-country family architecture: one parent, learners in many countries.
-- parent_accounts.country_code = registration/billing-home ONLY.
-- learners.country_code (validated per learner) drives curriculum/calendar/currency.
begin;

comment on column public.parent_accounts.country_code is
  'Registration/billing-home country only. NOT a learner restriction: one parent may link learners in any countries.';

-- 1. Family billing country: active subscription plan country, else home.
create or replace function public.resolve_family_billing_country(p_parent_user_id uuid default null)
returns text language plpgsql stable security definer set search_path = ''
as $$
declare v_parent uuid := coalesce(p_parent_user_id, auth.uid()); v_country text;
begin
  if v_parent is null then return null; end if;
  select p.country_code into v_country
  from public.parent_subscriptions s
  join public.subscription_plans p on p.id = s.plan_id
  where s.parent_user_id = v_parent and s.status = 'active'
    and (s.current_period_end is null or s.current_period_end > now())
  order by s.created_at desc limit 1;
  if v_country is not null then return v_country; end if;
  select country_code into v_country from public.parent_accounts where user_id = v_parent;
  return coalesce(v_country, 'TZ');
end; $$;
revoke all on function public.resolve_family_billing_country(uuid) from public, anon;
grant execute on function public.resolve_family_billing_country(uuid) to authenticated, service_role;

create index if not exists learners_family_country_status_idx
  on public.learners (country_code, status, created_at desc);
create index if not exists parent_learners_family_idx
  on public.parent_learners (parent_user_id, relationship_status, learner_id);

-- 2. Cross-country checkout: parent registration country no longer restricts
--    the target plan. Proration credit applies only within one currency;
--    a same-tier plan in another country is a billing-country switch.
create or replace function public.start_upgrade_checkout(
  p_target_plan_id uuid,
  p_payment_method text default 'manual'
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_current_sub public.parent_subscriptions;
  v_current_plan public.subscription_plans;
  v_target public.subscription_plans;
  v_days_remaining numeric;
  v_credit bigint := 0;
  v_amount bigint;
  v_period_days numeric;
  v_tx_id uuid;
  v_ref text;
  v_provider text;
  v_sub_for_tx uuid;
  v_cross_country boolean := false;
  v_same_tier_switch boolean := false;
begin
  if auth.role() is distinct from 'authenticated'
     and auth.role() is distinct from 'service_role' then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  if v_uid is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  if not exists (
    select 1 from public.parent_accounts where user_id = v_uid
  ) then
    raise exception 'An active parent account is required' using errcode = '42501';
  end if;

  v_provider := case
    when p_payment_method in ('mpesa_tz', 'mpesa_ke', 'airtel_money', 'tigo_pesa')
      then p_payment_method
    else 'manual' end;

  select * into v_target
  from public.subscription_plans
  where id = p_target_plan_id;
  if v_target.id is null then
    raise exception 'Target plan not found' using errcode = 'P0002';
  end if;
  if not v_target.is_active then
    raise exception 'Target plan is not available' using errcode = '42501';
  end if;
  if v_target.plan_tier = 'free' then
    raise exception 'Free plan does not require upgrade checkout' using errcode = '42501';
  end if;

  v_current_sub := public._resolve_effective_subscription(v_uid);
  if v_current_sub.id is not null then
    select * into v_current_plan
    from public.subscription_plans
    where id = v_current_sub.plan_id;

    v_cross_country := v_target.country_code is distinct from v_current_plan.country_code;
    v_same_tier_switch := v_cross_country
      and v_target.plan_tier = v_current_plan.plan_tier;

    if v_current_plan.plan_tier = 'family' and not v_same_tier_switch then
      raise exception 'You are already on the Family plan' using errcode = '42501';
    end if;
    if v_current_plan.plan_tier = 'basic'
       and v_target.plan_tier <> 'family'
       and not v_same_tier_switch then
      raise exception 'Upgrades from Basic must target Family' using errcode = '42501';
    end if;
    if v_current_plan.plan_tier = v_target.plan_tier and not v_same_tier_switch then
      raise exception 'You are already on the % plan', v_target.plan_tier
        using errcode = '42501';
    end if;
  end if;

  -- Pro-rated credit is only meaningful inside a single currency. A
  -- cross-currency move (e.g. TZS -> KES) starts at the full target price;
  -- the superseded plan's remaining value is not silently converted.
  if v_current_sub.id is not null
     and v_current_plan.price_cents > 0
     and v_current_plan.currency = v_target.currency
     and v_current_sub.current_period_end is not null
     and v_current_sub.current_period_end > now() then
    v_period_days := greatest(
      extract(epoch from (
        v_current_sub.current_period_end
        - coalesce(v_current_sub.current_period_start, now() - interval '30 days')
      )) / 86400.0, 1);
    v_days_remaining := greatest(
      extract(epoch from (v_current_sub.current_period_end - now())) / 86400.0, 0);
    v_credit := floor(
      v_current_plan.price_cents * (v_days_remaining / v_period_days))::bigint;
  end if;

  v_amount := greatest(v_target.price_cents - v_credit, 0);
  v_ref := 'UPG-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 20));

  v_sub_for_tx := v_current_sub.id;
  if v_sub_for_tx is null then
    insert into public.parent_subscriptions (parent_user_id, plan_id, status)
    values (v_uid, v_target.id, 'pending_payment')
    returning id into v_sub_for_tx;
  end if;

  insert into public.payment_transactions (
    parent_user_id, subscription_id, provider, reference, amount,
    currency, status, upgrade_from_subscription_id, upgrade_credit_cents, metadata
  )
  values (
    v_uid, v_sub_for_tx, v_provider, v_ref, v_amount,
    v_target.currency, 'pending', v_current_sub.id, v_credit,
    jsonb_build_object(
      'is_upgrade', true,
      'from_plan', v_current_plan.plan_tier,
      'from_country', v_current_plan.country_code,
      'to_plan', v_target.plan_tier,
      'to_plan_id', v_target.id,
      'to_country', v_target.country_code,
      'cross_country', v_cross_country,
      'same_tier_switch', v_same_tier_switch,
      'proration_applied', v_credit > 0,
      'payment_method', p_payment_method,
      'posted_amount_cents', v_amount
    )
  )
  returning id into v_tx_id;

  return jsonb_build_object(
    'transaction_id', v_tx_id,
    'provider_reference', v_ref,
    'from_subscription_id', v_current_sub.id,
    'from_plan', v_current_plan.plan_tier,
    'from_country_code', v_current_plan.country_code,
    'to_plan_id', v_target.id,
    'to_plan', v_target.plan_tier,
    'target_country_code', v_target.country_code,
    'target_price_cents', v_target.price_cents,
    'upgrade_credit_cents', v_credit,
    'amount_due_cents', v_amount,
    'currency', v_target.currency,
    'billing_interval', v_target.billing_interval,
    'cross_country', v_cross_country,
    'same_tier_switch', v_same_tier_switch,
    'proration_applied', v_credit > 0,
    'status', 'pending'
  );
end;
$$;
revoke all on function public.start_upgrade_checkout(uuid, text) from public, anon;
grant execute on function public.start_upgrade_checkout(uuid, text)
  to authenticated, service_role;


-- 3. Entitlements: learner country stays separate from the family's single
--    billing country/currency. Existing keys keep working; 'country_code'
--    now reports the billing (plan) country.
create or replace function public.get_effective_entitlements(p_learner_id uuid default null)
returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_parent uuid;
  v_sub public.parent_subscriptions;
  v_plan public.subscription_plans;
  v_learner_country text;
  v_registration_country text;
  v_billing_country text;
  v_product_name text;
  v_grace boolean := false;
  v_ent jsonb := '{}'::jsonb;
  v_limits jsonb := '{}'::jsonb;
  v_learner_count integer := 0;
  v_adult_count integer := 0;
  v_max_learners integer;
  v_max_adults integer;
begin
  if p_learner_id is not null then
    if not public.is_authorized_learner_access(p_learner_id) then
      raise exception 'Authorized learner access is required' using errcode = '42501';
    end if;
    select created_by_parent_user_id, country_code
      into v_parent, v_learner_country
    from public.learners where id = p_learner_id;
    if v_parent is null then
      raise exception 'Learner not found' using errcode = 'P0002';
    end if;
  else
    v_parent := auth.uid();
    if v_parent is null then
      raise exception 'Authentication is required' using errcode = '28000';
    end if;
  end if;

  select country_code into v_registration_country
  from public.parent_accounts where user_id = v_parent;
  v_billing_country := public.resolve_family_billing_country(v_parent);

  v_sub := public._resolve_effective_subscription(v_parent);
  if v_sub.id is not null then
    select * into v_plan from public.subscription_plans where id = v_sub.plan_id;
    v_grace := v_sub.status in ('cancelled', 'expired');
  end if;
  if v_plan.id is null then
    select * into v_plan from public.subscription_plans
    where country_code = coalesce(v_billing_country, v_learner_country, 'TZ')
      and plan_tier = 'free' and billing_interval = 'monthly' and is_active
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

  select product_name into v_product_name
  from public.countries
  where country_code = coalesce(v_plan.country_code, v_billing_country);

  v_max_learners := coalesce((v_limits->'my_subjects'->>'max_learners')::integer,
    case when v_plan.plan_tier = 'family' then 3 else 1 end);
  v_max_adults := coalesce((v_limits->'my_subjects'->>'max_additional_adults')::integer,
    case when v_plan.plan_tier = 'family' then 2 else 0 end);

  return jsonb_build_object(
    'plan', coalesce(v_plan.plan_tier, 'free'),
    'plan_code', v_plan.code, 'plan_id', v_plan.id, 'plan_name', v_plan.name,
    'billing_interval', v_plan.billing_interval, 'price_cents', v_plan.price_cents,
    'currency', v_plan.currency,
    'country_code', coalesce(v_plan.country_code, v_billing_country, v_learner_country),
    'learner_id', p_learner_id,
    'learner_country_code', v_learner_country,
    'billing_country_code', v_billing_country,
    'parent_registration_country_code', v_registration_country,
    'plan_country_code', v_plan.country_code,
    'product_name', v_product_name,
    'subscription_id', v_sub.id, 'subscription_status', coalesce(v_sub.status, 'free'),
    'current_period_start', v_sub.current_period_start,
    'current_period_end', v_sub.current_period_end,
    'in_grace_period', v_grace, 'entitlements', v_ent,
    'limits', jsonb_build_object(
      'max_learners', v_max_learners,
      'current_learners', v_learner_count,
      'can_add_learner', v_learner_count < v_max_learners,
      'max_additional_adults', v_max_adults,
      'current_additional_adults', v_adult_count,
      'can_invite_adult', v_plan.plan_tier = 'family' and v_adult_count < v_max_adults
    )
  );
end;
$$;
revoke all on function public.get_effective_entitlements(uuid) from public, anon;
grant execute on function public.get_effective_entitlements(uuid)
  to authenticated, service_role;


-- 4. Learner switch context for the seamless dashboard switcher.
create or replace function public.get_learner_switch_context(p_learner_id uuid)
returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_row record;
  v_family_count integer := 0;
begin
  if p_learner_id is null then
    raise exception 'A learner is required' using errcode = '22023';
  end if;
  if not public.is_authorized_learner_parent(p_learner_id) then
    raise exception 'Authorized parent access is required for this learner'
      using errcode = '42501';
  end if;

  select l.id, l.first_name, l.middle_name, l.last_name, l.status,
         l.country_code, l.education_system_id, l.curriculum_id,
         l.education_level_id, l.grade_id, l.school_id,
         l.avatar_preset, l.learner_code, l.created_by_parent_user_id,
         es.name as system_name, es.code as system_code,
         cu.name as curriculum_name, cu.code as curriculum_code,
         el.name as level_name, el.code as level_code,
         eg.name as grade_name, eg.code as grade_code,
         sc.name as school_name,
         co.product_name, co.currency_code
    into v_row
  from public.learners l
  left join public.education_systems es on es.id = l.education_system_id
  left join public.curricula cu on cu.id = l.curriculum_id
  left join public.education_levels el on el.id = l.education_level_id
  left join public.education_grades eg on eg.id = l.grade_id
  left join public.schools sc on sc.id = l.school_id
  left join public.countries co on co.country_code = l.country_code
  where l.id = p_learner_id;
  if v_row.id is null then
    raise exception 'Learner not found' using errcode = 'P0002';
  end if;

  select count(*)::integer into v_family_count
  from public.learners l
  where l.created_by_parent_user_id = v_row.created_by_parent_user_id
    and l.status = 'active';

  return jsonb_build_object(
    'learner_id', v_row.id,
    'first_name', v_row.first_name,
    'middle_name', v_row.middle_name,
    'last_name', v_row.last_name,
    'full_name', btrim(v_row.first_name || ' ' || coalesce(v_row.middle_name || ' ', '') || v_row.last_name),
    'status', v_row.status,
    'country_code', v_row.country_code,
    'education_system_id', v_row.education_system_id,
    'curriculum_id', v_row.curriculum_id,
    'education_level_id', v_row.education_level_id,
    'grade_id', v_row.grade_id,
    'school_id', v_row.school_id,
    'avatar_preset', v_row.avatar_preset,
    'learner_code', v_row.learner_code,
    'system_name', coalesce(v_row.system_name, 'N/A'),
    'system_code', v_row.system_code,
    'curriculum_name', coalesce(v_row.curriculum_name, 'N/A'),
    'curriculum_code', v_row.curriculum_code,
    'level_name', coalesce(v_row.level_name, 'N/A'),
    'level_code', v_row.level_code,
    'grade_name', coalesce(v_row.grade_name, 'N/A'),
    'grade_code', v_row.grade_code,
    'school_name', coalesce(v_row.school_name, 'Independent Learner'),
    'product_name', v_row.product_name,
    'currency_code', v_row.currency_code,
    'billing_country_code', public.resolve_family_billing_country(v_row.created_by_parent_user_id),
    'family_active_learner_count', v_family_count
  );
end;
$$;
revoke all on function public.get_learner_switch_context(uuid) from public, anon;
grant execute on function public.get_learner_switch_context(uuid)
  to authenticated, service_role;

commit;

