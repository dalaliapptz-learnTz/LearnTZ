-- PRODUCTION SMOKE AUDIT - cross-country family (20261209000500)
-- Project jmllsuohmllklzhmhiva. Synthetic accounts ...910/911/912 only.
-- Single transaction ending in ROLLBACK: nothing persists.
begin;

insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at
)
values
  ('00000000-0000-0000-0000-000000000000',
   '00000000-0000-0000-0000-000000000910',
   'authenticated', 'authenticated', 'cc-smoke-owner@example.test', '',
   now(), '{"provider":"email","providers":["email"]}',
   '{"full_name":"CC Smoke Owner","country_code":"TZ"}', now(), now()),
  ('00000000-0000-0000-0000-000000000000',
   '00000000-0000-0000-0000-000000000911',
   'authenticated', 'authenticated', 'cc-smoke-other@example.test', '',
   now(), '{"provider":"email","providers":["email"]}',
   '{"full_name":"CC Smoke Other","country_code":"KE"}', now(), now()),
  ('00000000-0000-0000-0000-000000000000',
   '00000000-0000-0000-0000-000000000912',
   'authenticated', 'authenticated', 'cc-smoke-guardian@example.test', '',
   now(), '{"provider":"email","providers":["email"]}',
   '{"full_name":"CC Smoke Guardian","country_code":"UG"}', now(), now());

-- trigger on parent_accounts auto-created an active Free sub; supersede it
-- (unique partial index allows only one active row per parent)
update public.parent_subscriptions s
set status = 'superseded'
from public.subscription_plans p
where s.plan_id = p.id and p.plan_tier = 'free'
  and s.parent_user_id = '00000000-0000-0000-0000-000000000910'
  and s.status = 'active';

insert into public.parent_subscriptions (
  parent_user_id, plan_id, status, current_period_start, current_period_end)
select '00000000-0000-0000-0000-000000000910', id, 'active', now(), now() + interval '1 month'
from public.subscription_plans
where country_code = 'TZ' and code = 'tz-family2-monthly' and is_active;

set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000910', true);
select set_config('request.jwt.claim.role', 'authenticated', true);

select set_config('learntz.cc_tz', (select (public.create_learner(
  '00000000-0000-0000-0000-000000000920', 'SmokeTz', null, 'Learner',
  '2017-01-01', 'female', 'TZ',
  '20000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000002',
  '20000000-0000-0000-0000-000000000010',
  (select id from public.education_grades
   where curriculum_id = '20000000-0000-0000-0000-000000000002' and code = 'STANDARD_1'),
  null)).id::text), true);

select set_config('learntz.cc_ke', (select (public.create_learner(
  '00000000-0000-0000-0000-000000000921', 'SmokeKe', null, 'Learner',
  '2017-01-01', 'male', 'KE',
  '20000000-0000-0000-0000-000000000021', '20000000-0000-0000-0000-000000000023',
  '20000000-0000-0000-0000-000000000031',
  '20000000-0000-0000-0000-000000000043',
  null)).id::text), true);

select set_config('learntz.cc_ug', (select (public.create_learner(
  '00000000-0000-0000-0000-000000000922', 'SmokeUg', null, 'Learner',
  '2017-01-01', 'female', 'UG',
  '20000000-0000-0000-0000-000000000051', '20000000-0000-0000-0000-000000000053',
  '20000000-0000-0000-0000-000000000060',
  '20000000-0000-0000-0000-000000000071',
  null)).id::text), true);

create temp table cc_checks (check_name text primary key, result text) on commit drop;

do $$
declare
  v_tz uuid := current_setting('learntz.cc_tz')::uuid;
  v_ke uuid := current_setting('learntz.cc_ke')::uuid;
  v_ug uuid := current_setting('learntz.cc_ug')::uuid;
  v_ctx_ke jsonb;
  v_ctx_ug jsonb;
  v_ctx_tz jsonb;
  v_ent jsonb;
begin
  v_ctx_ke := public.get_learner_switch_context(v_ke);
  v_ctx_ug := public.get_learner_switch_context(v_ug);
  v_ctx_tz := public.get_learner_switch_context(v_tz);
  v_ent := public.get_effective_entitlements(v_ke);

  insert into cc_checks values
    ('dashboard_overview_count',
     (select count(*)::text from jsonb_array_elements(public.get_parent_dashboard_overview()) e
      where e ->> 'country_code' in ('TZ','KE','UG'))),
    ('dashboard_tz_count',
     (select count(*)::text from jsonb_array_elements(public.get_parent_dashboard_overview()) e
      where e ->> 'country_code' = 'TZ')),
    ('switch_ke_country', v_ctx_ke ->> 'country_code'),
    ('switch_ke_curriculum', v_ctx_ke ->> 'curriculum_id'),
    ('switch_ke_grade_name', v_ctx_ke ->> 'grade_name'),
    ('switch_ug_grade_name', v_ctx_ug ->> 'grade_name'),
    ('switch_ug_country', v_ctx_ug ->> 'country_code'),
    ('switch_billing_country_tz', v_ctx_tz ->> 'billing_country_code'),
    ('resolve_billing_country',
     public.resolve_family_billing_country('00000000-0000-0000-0000-000000000910')),
    ('ent_ke_learner_country', v_ent ->> 'learner_country_code'),
    ('ent_ke_billing_country', v_ent ->> 'billing_country_code'),
    ('ent_ke_currency', v_ent ->> 'currency'),
    ('ent_plan', v_ent ->> 'plan'),
    ('ent_parent_reg_country', v_ent ->> 'parent_registration_country_code'),
    ('learner_has_feature_mock_exams_ke',
     public.learner_has_feature(v_ke, 'mock_exams')::text);
end $$;

-- same-tier cross-country switch: TZ family -> KE family, zero credit
select set_config('learntz.cc_tx', (public.start_upgrade_checkout(
  (select id from public.subscription_plans
   where country_code = 'KE' and code = 'ke-family-monthly' and is_active limit 1),
  'manual') ->> 'transaction_id'), true);

do $$
declare v_tx uuid := current_setting('learntz.cc_tx')::uuid;
begin
  insert into cc_checks values
    ('checkout_cross_country_flag',
     (select metadata ->> 'cross_country' from public.payment_transactions where id = v_tx)),
    ('checkout_same_tier_switch_flag',
     (select metadata ->> 'same_tier_switch' from public.payment_transactions where id = v_tx)),
    ('checkout_credit_cents',
     (select upgrade_credit_cents::text from public.payment_transactions where id = v_tx)),
    ('checkout_currency',
     (select currency from public.payment_transactions where id = v_tx));
end $$;

-- cross-country guardian: TZ owner invites UG guardian to KE learner
select set_config('learntz.cc_invite', (select (public.invite_learner_guardian_by_email(
  current_setting('learntz.cc_ke')::uuid, 'cc-smoke-guardian@example.test')).id::text), true);

reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000912', true);
select set_config('request.jwt.claim.role', 'authenticated', true);
do $$
declare
  v_inv uuid := current_setting('learntz.cc_invite')::uuid;
  v_acc public.guardian_invitations;
begin
  v_acc := public.respond_guardian_invitation(v_inv, true);
  insert into cc_checks values
    ('guardian_accepted_not_null', (v_acc.id is not null)::text),
    ('guardian_invitation_status',
     (select status from public.guardian_invitations where id = v_inv)),
    ('guardian_can_open_ke_context',
     (public.get_learner_switch_context(current_setting('learntz.cc_ke')::uuid) ->> 'country_code'));
end $$;
reset role;

-- RLS isolation: unrelated KE parent (911) must be denied
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000911', true);
select set_config('request.jwt.claim.role', 'authenticated', true);

do $$
declare v_err text;
begin
  begin
    perform (public.get_learner_switch_context(current_setting('learntz.cc_ke')::uuid) ->> 'country_code');
    insert into cc_checks values ('rls_switch_context', 'ALLOWED_UNEXPECTEDLY');
  exception when insufficient_privilege then
    insert into cc_checks values ('rls_switch_context', 'DENIED_42501');
  when others then
    get stacked diagnostics v_err = message_text;
    insert into cc_checks values ('rls_switch_context', 'OTHER_ERROR: ' || v_err);
  end;
end $$;

do $$
declare v_err text;
begin
  begin
    perform (public.get_effective_entitlements(current_setting('learntz.cc_ke')::uuid) ->> 'plan');
    insert into cc_checks values ('rls_entitlements', 'ALLOWED_UNEXPECTEDLY');
  exception when insufficient_privilege then
    insert into cc_checks values ('rls_entitlements', 'DENIED_42501');
  when others then
    get stacked diagnostics v_err = message_text;
    insert into cc_checks values ('rls_entitlements', 'OTHER_ERROR: ' || v_err);
  end;
end $$;

do $$
begin
  insert into cc_checks values
    ('rls_other_parent_learners_visible',
     (select count(*)::text from public.learners
      where id = current_setting('learntz.cc_ke')::uuid));
end $$;

reset role;

do $$
begin
  insert into cc_checks values
    ('pre_rollback_synthetic_learners',
     (select count(*)::text from public.learners
      where created_by_parent_user_id = '00000000-0000-0000-0000-000000000910'));
end $$;

select check_name, result from cc_checks order by check_name;

rollback;

