-- LearnTZ: Store the parent phone number captured at sign-up.
-- Migration: 20261207000100_store_parent_phone_on_signup.sql

begin;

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
begin
  profile_name := btrim(coalesce(new.raw_user_meta_data ->> 'full_name', ''));
  if char_length(profile_name) not between 1 and 120 then
    raise exception 'A valid parent full name is required'
      using errcode = '22023';
  end if;

  selected_country := upper(btrim(coalesce(
    new.raw_user_meta_data ->> 'country_code',
    (select country_code from public.countries where is_default and is_enabled)
  )));
  if not exists (
    select 1 from public.countries
    where country_code = selected_country and is_enabled
  ) then
    raise exception 'A supported country is required'
      using errcode = '22023';
  end if;

  selected_phone := nullif(btrim(new.raw_user_meta_data ->> 'phone_number'), '');
  if selected_phone is not null and char_length(selected_phone) > 20 then
    raise exception 'A valid phone number is required'
      using errcode = '22023';
  end if;

  insert into public.profiles (id, full_name)
  values (new.id, profile_name);

  insert into public.parent_accounts (user_id, country_code, phone_number)
  values (new.id, selected_country, selected_phone);

  insert into public.account_status (user_id, status)
  values (new.id, 'active');

  -- The role is assigned from trusted database code; client metadata is ignored.
  insert into public.user_roles (user_id, role)
  values (new.id, 'parent');

  perform public.write_audit_log(
    new.id, new.id, 'parent.registered',
    jsonb_build_object('country_code', selected_country)
  );
  return new;
end;
$$;

revoke all on function public.create_parent_account_for_auth_user()
  from public, anon, authenticated;

commit;
