-- ============================================================================
-- Account Role Selection Extension: add 'school' alongside 'parent' & 'teacher'
--
-- Extends mandatory onboarding role selection (20261231000001) so an official
-- school representative can create an account directly with the 'school' role:
--   * `public.user_roles` allows 'school' (global end-user scope, like
--     'parent' and 'teacher').
--   * `public.profiles.account_role` allows ('parent', 'teacher', 'school');
--     existing rows and the BEFORE UPDATE immutability trigger remain intact.
--   * `public.create_parent_account_for_auth_user()` provisions 'school'
--     accounts without a `parent_accounts` row or `'parent'` role. Official
--     School Page ownership/management is still granted exclusively through
--     verified approval (`school_verification_applications` -> `school_managers`).
-- ============================================================================

begin;

-- 1. Allow 'school' in canonical RBAC constraints.
alter table public.user_roles
  drop constraint if exists user_roles_role_check,
  add constraint user_roles_role_check check (role in (
    'super_admin', 'country_admin', 'content_admin',
    'finance_admin', 'support_admin', 'parent', 'learner', 'teacher', 'school',
    'curriculum_editor', 'curriculum_reviewer',
    'curriculum_approver', 'curriculum_admin',
    'content_author', 'academic_reviewer'
  ));

alter table public.user_roles
  drop constraint if exists user_roles_end_user_scope_check,
  add constraint user_roles_end_user_scope_check check (
    role not in ('parent', 'learner', 'teacher', 'school') or country_code is null
  );

-- 2. Allow 'school' on `public.profiles.account_role`.
do $$
declare
  v_con name;
begin
  for v_con in
    select c.conname
    from pg_constraint c
    join pg_attribute a
      on a.attrelid = c.conrelid and a.attnum = any(c.conkey)
    where c.conrelid = 'public.profiles'::regclass
      and c.contype = 'c'
      and a.attname = 'account_role'
  loop
    execute format('alter table public.profiles drop constraint %I', v_con);
  end loop;
end;
$$;

alter table public.profiles
  add constraint profiles_account_role_check
  check (account_role is null or account_role in ('parent', 'teacher', 'school'));

comment on column public.profiles.account_role is
  'Account role explicitly selected during first-time onboarding: parent, teacher, or school. Mutually exclusive; immutable after provisioning.';

-- 3. Provision 'school' accounts cleanly in the auth user trigger.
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

  selected_role := lower(btrim(coalesce(new.raw_user_meta_data ->> 'account_role', '')));
  if selected_role not in ('parent', 'teacher', 'school') then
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
    insert into public.user_roles (user_id, role)
    values (new.id, 'teacher');

    perform public.write_audit_log(
      new.id, new.id, 'teacher.registered',
      jsonb_build_object('country_code', selected_country, 'account_role', 'teacher')
    );
    return new;
  end if;

  if selected_role = 'school' then
    -- School representative identity: NO parent_accounts row, NO 'parent' role.
    -- Official School Page ownership/management is granted only after verified
    -- approval of a school_verification_applications submission.
    insert into public.user_roles (user_id, role)
    values (new.id, 'school');

    perform public.write_audit_log(
      new.id, new.id, 'school.registered',
      jsonb_build_object('country_code', selected_country, 'account_role', 'school')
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

commit;
