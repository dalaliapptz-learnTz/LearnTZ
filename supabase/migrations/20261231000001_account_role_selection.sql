-- ============================================================================
-- Account Identity Correction: mandatory Parent/Teacher role selection.
--
-- A new user explicitly chooses Parent or Teacher during onboarding. The
-- roles are mutually exclusive, persisted server-side, preserved across
-- logout/login/device, and neither requires registering a learner.
-- Ordinary profile editing cannot change the role; learner registration
-- and teacher verification do not change it either.
--
-- Canonical model (unchanged): `public.user_roles` is the RBAC source of
-- truth (`has_role()`); `public.parent_accounts` marks parent capability;
-- `public.teacher_profiles` marks provisioned-teacher capability.
-- Additive/backward-compatible:
--   * `user_roles` gains 'teacher' (global, like 'parent').
--   * `profiles.account_role` records the explicit selection
--     ('parent' | 'teacher'); backfilled from current assignments so
--     existing accounts keep their valid roles.
--   * The auth trigger no longer 500s on a missing display name (placeholder
--     used), provisions NO parent_accounts/'parent' role row for a validated
--     'teacher' selection, and otherwise preserves today's behaviour.
--   * A BEFORE UPDATE guard makes account_role immutable to profile edits.
--     `user_roles` has no client INSERT/UPDATE grants (pre-existing), so
--     client-side manipulation cannot grant privileges.
--
-- Rollback: drop the guard trigger/function, restore the trigger function
-- from 20261207000100_store_parent_phone_on_signup.sql, drop
-- profiles.account_role. No destructive rewrites of existing rows.
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- 1. Allow 'teacher' in the canonical RBAC table (global scope, like parent).
-- ----------------------------------------------------------------------------
alter table public.user_roles
  drop constraint if exists user_roles_role_check,
  add constraint user_roles_role_check check (role in (
    'super_admin', 'country_admin', 'content_admin',
    'finance_admin', 'support_admin', 'parent', 'learner', 'teacher',
    'curriculum_editor', 'curriculum_reviewer',
    'curriculum_approver', 'curriculum_admin',
    'content_author', 'academic_reviewer'
  ));

alter table public.user_roles
  drop constraint if exists user_roles_country_scope_check,
  add constraint user_roles_country_scope_check check (
    (role in (
      'country_admin', 'curriculum_editor', 'curriculum_reviewer',
      'curriculum_approver', 'curriculum_admin',
      'content_author', 'academic_reviewer'
    ) and country_code is not null)
    or (role not in (
      'country_admin', 'curriculum_editor', 'curriculum_reviewer',
      'curriculum_approver', 'curriculum_admin',
      'content_author', 'academic_reviewer'
    ))
  );

alter table public.user_roles
  drop constraint if exists user_roles_end_user_scope_check,
  add constraint user_roles_end_user_scope_check check (
    role not in ('parent', 'learner', 'teacher') or country_code is null
  );


-- ----------------------------------------------------------------------------
-- 2. Persisted selected role on the canonical profile row (one per user).
-- ----------------------------------------------------------------------------
alter table public.profiles
  add column if not exists account_role text
    check (account_role is null or account_role in ('parent', 'teacher'));

create index if not exists profiles_account_role_idx
  on public.profiles (account_role) where account_role is not null;

comment on column public.profiles.account_role is
  'Account role explicitly selected during first-time onboarding: parent or teacher. Mutually exclusive; immutable after provisioning; NULL only for legacy rows created before mandatory selection (backfilled below).';

-- Backfill: preserve every existing account's current valid role.
update public.profiles p
set account_role = case
  when exists (select 1 from public.parent_accounts pa where pa.user_id = p.id)
    or exists (select 1 from public.user_roles ur
               where ur.user_id = p.id and ur.role = 'parent')
    then 'parent'
  when exists (select 1 from public.teacher_profiles tp where tp.user_id = p.id)
    then 'teacher'
  else 'parent'
end
where p.account_role is null;


-- ----------------------------------------------------------------------------
-- 3. Auth trigger: provision the explicitly selected role; a missing
--    display name (Admin API users) must not abort user creation.
-- ----------------------------------------------------------------------------
create or replace function public.create_parent_account_for_auth_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  profile_name text;
  selected_country text;
  selected_phone text;
  selected_role text;
begin
  profile_name := btrim(coalesce(new.raw_user_meta_data ->> 'full_name', ''));
  if char_length(profile_name) not between 1 and 120 then
    profile_name := 'LearnTZ User';
  end if;

  selected_country := upper(btrim(coalesce(
    new.raw_user_meta_data ->> 'country_code',
    (select country_code from public.countries where is_default and is_enabled)
  )));
  if not exists (
    select 1 from public.countries
    where country_code = selected_country and is_enabled
  ) then
    raise exception 'A supported country is required' using errcode = '22023';
  end if;

  -- Only the two explicit onboarding choices are honoured; absent/legacy/
  -- invalid metadata resolves to 'parent' (pre-existing behaviour). The
  -- Flutter client always sends a validated choice; the server is final.
  selected_role := lower(btrim(coalesce(new.raw_user_meta_data ->> 'account_role', '')));
  if selected_role not in ('parent', 'teacher') then
    selected_role := 'parent';
  end if;

  selected_phone := nullif(btrim(new.raw_user_meta_data ->> 'phone_number'), '');
  if selected_phone is not null and char_length(selected_phone) > 20 then
    raise exception 'A valid phone number is required' using errcode = '22023';
  end if;

  insert into public.profiles (id, full_name, account_role)
  values (new.id, profile_name, selected_role);

  insert into public.account_status (user_id, status)
  values (new.id, 'active');

  if selected_role = 'teacher' then
    -- Teacher identity: NO parent_accounts row, NO 'parent' role.
    -- Workspace/social access follows the existing teacher-access approval
    -- flow (teacher_profiles); account birth requires no learner.
    insert into public.user_roles (user_id, role)
    values (new.id, 'teacher');

    perform public.write_audit_log(
      new.id, new.id, 'teacher.registered',
      jsonb_build_object('country_code', selected_country, 'account_role', 'teacher')
    );
    return new;
  end if;

  insert into public.parent_accounts (user_id, country_code, phone_number)
  values (new.id, selected_country, selected_phone);

  insert into public.user_roles (user_id, role)
  values (new.id, 'parent');

  perform public.write_audit_log(
    new.id, new.id, 'parent.registered',
    jsonb_build_object('country_code', selected_country, 'account_role', 'parent')
  );
  return new;
end;
$$;

revoke all on function public.create_parent_account_for_auth_user()
  from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 4. Role immutability: ordinary profile edits can never change the role.
--    (user_roles already has no authenticated INSERT/UPDATE grants.)
-- ----------------------------------------------------------------------------
create or replace function public.profiles_guard_account_role()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'UPDATE' and new.account_role is distinct from old.account_role then
    raise exception 'Account role cannot be changed through profile editing'
      using errcode = '42501';
  end if;
  return new;
end;
$$;
revoke all on function public.profiles_guard_account_role()
  from public, anon, authenticated;

drop trigger if exists profiles_guard_account_role_trg on public.profiles;
create trigger profiles_guard_account_role_trg
  before update on public.profiles
  for each row execute function public.profiles_guard_account_role();

commit;
