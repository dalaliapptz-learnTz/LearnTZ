-- ============================================================================
-- School Pages: Live-on-Submit, Optional Relationship, & Verification Badge
--
-- 1. `school_pages.is_verified` (boolean, default false; existing approved
--    pages backfilled to true). `verified_at` and `verified_by` become
--    nullable so a page can go live immediately upon submission while awaiting
--    Super Admin / Country Admin verification.
-- 2. `submit_school_verification_application` no longer requires
--    `applicant_details->>'relationship'` and publishes an active unverified
--    `school_pages` row (`is_verified = false`) immediately on submit.
-- 3. `review_school_verification_application` sets `is_verified = true`,
--    `verified_at = now()`, `verified_by = v_actor` on approval, and suspends
--    the page on rejection/suspension.
-- 4. `search_school_pages`, `get_school_page_public_profile`, and
--    `get_parent_social_school_pages` expose `is_verified` to the UI.
-- ============================================================================

begin;

-- 1. Add is_verified and allow nullable verified_at / verified_by for live unverified pages
alter table public.school_pages
  add column if not exists is_verified boolean not null default false;

update public.school_pages
set is_verified = true
where verified_by is not null and is_verified = false;

alter table public.school_pages
  alter column verified_at drop not null,
  alter column verified_at drop default,
  alter column verified_by drop not null;

-- 2. Submit RPC: relationship optional, page goes live immediately (is_verified = false)
create or replace function public.submit_school_verification_application(p_application_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_app public.school_verification_applications%rowtype;
  v_school_id uuid;
  v_system_id uuid;
  v_page_id uuid;
begin
  select * into v_app
  from public.school_verification_applications
  where id = p_application_id and applicant_user_id = auth.uid()
  for update;

  if not found then
    raise exception 'Application not found' using errcode = '42501';
  end if;
  if v_app.status not in ('draft', 'information_requested') then
    raise exception 'Application cannot be submitted in its current state' using errcode = '23514';
  end if;

  if char_length(coalesce(v_app.applicant_details->>'full_name', '')) < 3
    or char_length(coalesce(v_app.applicant_details->>'designation', '')) < 2
    or char_length(coalesce(v_app.applicant_details->>'contact_email', '')) < 5
    or char_length(coalesce(v_app.applicant_details->>'contact_phone', '')) < 6
    or coalesce(v_app.applicant_details->>'authority_confirmed', 'false') <> 'true'
    or not exists (
      select 1 from public.school_verification_documents d where d.application_id = v_app.id
    ) then
    raise exception 'Applicant details, authority confirmation and verification evidence are required'
      using errcode = '23514';
  end if;

  v_school_id := v_app.school_id;
  if v_school_id is null then
    select e.id into v_system_id
    from public.education_systems e
    where e.country_code = v_app.country_code and e.is_enabled
    order by e.created_at
    limit 1;

    if v_system_id is not null then
      insert into public.schools (country_code, education_system_id, name)
      values (v_app.country_code, v_system_id, v_app.official_school_name)
      returning id into v_school_id;

      update public.school_verification_applications
      set school_id = v_school_id
      where id = v_app.id;
    end if;
  end if;

  if v_school_id is not null then
    insert into public.school_pages (
      school_id, application_id, status, is_verified, verified_at, verified_by,
      display_name, description, motto, history, mission, vision, established_year,
      region, district, locality, physical_address, postal_address,
      official_email, official_phone, website, official_links,
      education_levels, grades, curriculum_ids, instruction_languages,
      school_category, ownership_category, administrative_area_id
    )
    values (
      v_school_id, v_app.id, 'active', false, null, null,
      v_app.display_name,
      nullif(v_app.public_details->>'description', ''),
      nullif(v_app.public_details->>'motto', ''),
      nullif(v_app.public_details->>'history', ''),
      nullif(v_app.public_details->>'mission', ''),
      nullif(v_app.public_details->>'vision', ''),
      nullif(v_app.public_details->>'established_year', '')::integer,
      nullif(v_app.public_details->>'region', ''),
      nullif(v_app.public_details->>'district', ''),
      nullif(v_app.public_details->>'locality', ''),
      nullif(v_app.public_details->>'physical_address', ''),
      nullif(v_app.public_details->>'postal_address', ''),
      nullif(v_app.public_details->>'official_email', ''),
      nullif(v_app.public_details->>'official_phone', ''),
      nullif(v_app.public_details->>'website', ''),
      coalesce(v_app.public_details->'official_links', '{}'::jsonb),
      coalesce(array(select jsonb_array_elements_text(v_app.public_details->'education_levels')), '{}'),
      coalesce(array(select jsonb_array_elements_text(v_app.public_details->'grades')), '{}'),
      coalesce(array(select value::uuid from jsonb_array_elements_text(v_app.public_details->'curriculum_ids') value), '{}'),
      coalesce(array(select jsonb_array_elements_text(v_app.public_details->'instruction_languages')), '{}'),
      coalesce(v_app.public_details->>'school_category', 'other'),
      coalesce(v_app.public_details->>'ownership_category', 'other'),
      v_app.administrative_area_id
    )
    on conflict (application_id) do update
    set status = 'active',
        display_name = excluded.display_name,
        description = excluded.description,
        motto = excluded.motto,
        established_year = excluded.established_year,
        region = excluded.region,
        district = excluded.district,
        locality = excluded.locality,
        physical_address = excluded.physical_address,
        official_email = excluded.official_email,
        official_phone = excluded.official_phone,
        website = excluded.website,
        education_levels = excluded.education_levels,
        instruction_languages = excluded.instruction_languages,
        school_category = excluded.school_category,
        ownership_category = excluded.ownership_category,
        administrative_area_id = excluded.administrative_area_id,
        updated_at = now()
    returning id into v_page_id;

    insert into public.school_managers (school_page_id, user_id, manager_role, granted_by)
    values (v_page_id, v_app.applicant_user_id, 'owner', v_app.applicant_user_id)
    on conflict (school_page_id) where manager_role = 'owner' and revoked_at is null
    do nothing;
  end if;

  update public.school_verification_applications
  set status = 'submitted', updated_at = now()
  where id = v_app.id;
end;
$$;
revoke all on function public.submit_school_verification_application(uuid) from public, anon;
grant execute on function public.submit_school_verification_application(uuid) to authenticated;

-- 3. Review RPC: mark verified & active on approval, suspend on rejection/suspension
create or replace function public.review_school_verification_application(
  p_application_id uuid,
  p_decision text,
  p_reason text,
  p_education_system_id uuid default null,
  p_initial_owner_user_id uuid default null
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_app public.school_verification_applications%rowtype;
  v_school_id uuid;
  v_page_id uuid;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if p_decision not in ('under_review', 'information_requested', 'approved', 'rejected', 'suspended') then
    raise exception 'Invalid decision' using errcode = '22023';
  end if;
  select * into v_app from public.school_verification_applications where id = p_application_id for update;
  if not found then
    raise exception 'Application not found' using errcode = '22023';
  end if;
  if v_actor=v_app.applicant_user_id or not public.can_admin_education_country(v_app.country_code) then
    raise exception 'Not authorized to review this application' using errcode = '42501';
  end if;
  if v_app.status not in ('submitted', 'under_review', 'information_requested') then
    raise exception 'Application is not reviewable' using errcode = '23514';
  end if;
  if p_decision in ('information_requested', 'rejected') and char_length(btrim(coalesce(p_reason, ''))) < 5 then
    raise exception 'A decision reason is required' using errcode = '22023';
  end if;

  if p_decision = 'approved' then
    if p_initial_owner_user_id is distinct from v_app.applicant_user_id then
      raise exception 'An explicitly authorized initial school owner must be selected from the applicant'
        using errcode = '22023';
    end if;

    v_school_id := v_app.school_id;
    if v_school_id is null then
      if p_education_system_id is null or not exists (
        select 1 from public.education_systems e
        where e.id = p_education_system_id and e.country_code = v_app.country_code
      ) then
        raise exception 'A matching education system is required' using errcode = '22023';
      end if;
      insert into public.schools (country_code, education_system_id, name)
      values (v_app.country_code, p_education_system_id, v_app.official_school_name)
      returning id into v_school_id;
    elsif p_education_system_id is not null and exists (
      select 1 from public.education_systems e
      where e.id = p_education_system_id and e.country_code = v_app.country_code
    ) then
      update public.schools
      set education_system_id = p_education_system_id, updated_at = now()
      where id = v_school_id;
    end if;

    select id into v_page_id from public.school_pages where application_id = v_app.id;
    if v_page_id is null then
      insert into public.school_pages (
        school_id, application_id, status, is_verified, verified_at, verified_by,
        display_name, description, motto, history, mission, vision, established_year,
        region, district, locality, physical_address, postal_address,
        official_email, official_phone, website, official_links,
        education_levels, grades, curriculum_ids, instruction_languages,
        school_category, ownership_category, administrative_area_id
      )
      values (
        v_school_id, v_app.id, 'active', true, now(), v_actor,
        v_app.display_name,
        nullif(v_app.public_details->>'description', ''),
        nullif(v_app.public_details->>'motto', ''),
        nullif(v_app.public_details->>'history', ''),
        nullif(v_app.public_details->>'mission', ''),
        nullif(v_app.public_details->>'vision', ''),
        nullif(v_app.public_details->>'established_year', '')::integer,
        nullif(v_app.public_details->>'region', ''),
        nullif(v_app.public_details->>'district', ''),
        nullif(v_app.public_details->>'locality', ''),
        nullif(v_app.public_details->>'physical_address', ''),
        nullif(v_app.public_details->>'postal_address', ''),
        nullif(v_app.public_details->>'official_email', ''),
        nullif(v_app.public_details->>'official_phone', ''),
        nullif(v_app.public_details->>'website', ''),
        coalesce(v_app.public_details->'official_links', '{}'::jsonb),
        coalesce(array(select jsonb_array_elements_text(v_app.public_details->'education_levels')), '{}'),
        coalesce(array(select jsonb_array_elements_text(v_app.public_details->'grades')), '{}'),
        coalesce(array(select value::uuid from jsonb_array_elements_text(v_app.public_details->'curriculum_ids') value), '{}'),
        coalesce(array(select jsonb_array_elements_text(v_app.public_details->'instruction_languages')), '{}'),
        coalesce(v_app.public_details->>'school_category', 'other'),
        coalesce(v_app.public_details->>'ownership_category', 'other'),
        v_app.administrative_area_id
      )
      returning id into v_page_id;
    else
      update public.school_pages
      set status = 'active',
          is_verified = true,
          verified_at = now(),
          verified_by = v_actor,
          updated_at = now()
      where id = v_page_id;
    end if;

    insert into public.school_managers (school_page_id, user_id, manager_role, granted_by)
    values (v_page_id, p_initial_owner_user_id, 'owner', v_actor)
    on conflict (school_page_id) where manager_role = 'owner' and revoked_at is null
    do nothing;
  elsif p_decision in ('rejected', 'suspended') then
    update public.school_pages
    set status = 'suspended',
        is_verified = false,
        updated_at = now()
    where application_id = v_app.id
    returning id into v_page_id;
  end if;

  update public.school_verification_applications
  set status = p_decision,
      decision_reason = nullif(btrim(p_reason), ''),
      reviewed_by = v_actor,
      decided_at = case when p_decision in ('approved', 'rejected', 'suspended') then now() else null end,
      updated_at = now()
  where id = v_app.id;

  insert into public.school_page_audit_logs (
    application_id, school_page_id, actor_user_id, action, previous_status, new_status, reason
  ) values (
    v_app.id, v_page_id, v_actor, 'verification_decision', v_app.status, p_decision, nullif(btrim(p_reason), '')
  );

  return jsonb_build_object(
    'application_id', v_app.id,
    'school_page_id', v_page_id,
    'status', p_decision,
    'is_verified', (p_decision = 'approved')
  );
end;
$$;
revoke all on function public.review_school_verification_application(uuid, text, text, uuid, uuid) from public, anon;
grant execute on function public.review_school_verification_application(uuid, text, text, uuid, uuid) to authenticated;

-- 4. Expose is_verified on directory & public profile RPCs
drop function if exists public.search_school_pages(text, text, text, text, text, uuid, text, integer, integer);
create or replace function public.search_school_pages(
  p_search text default null,
  p_country_code text default null,
  p_region text default null,
  p_district text default null,
  p_education_level text default null,
  p_curriculum_id uuid default null,
  p_school_category text default null,
  p_page integer default 0,
  p_page_size integer default 20
) returns table(
  id uuid, school_id uuid, display_name text, description text, country_code text, country_name text,
  region text, district text, locality text, school_category text, education_levels text[], grades text[],
  is_verified boolean, followers_count bigint, total_count bigint
) language sql stable security definer set search_path = '' as $$
  with filtered as (
    select p.id, p.school_id, p.display_name, p.description, s.country_code, c.display_name country_name,
      p.region, p.district, p.locality, p.school_category, p.education_levels, p.grades, p.is_verified,
      (select count(*) from public.school_page_followers f where f.school_page_id = p.id) followers_count
    from public.school_pages p
    join public.schools s on s.id = p.school_id
    join public.countries c on c.country_code = s.country_code
    where p.status='active' and s.is_enabled and c.is_enabled
      and (nullif(btrim(coalesce(p_search, '')), '') is null or p.display_name ilike '%' || btrim(p_search) || '%' or s.name ilike '%' || btrim(p_search) || '%')
      and (p_country_code is null or s.country_code = upper(p_country_code))
      and (nullif(btrim(coalesce(p_region, '')), '') is null or p.region ilike '%' || btrim(p_region) || '%')
      and (nullif(btrim(coalesce(p_district, '')), '') is null or p.district ilike '%' || btrim(p_district) || '%')
      and (nullif(btrim(coalesce(p_education_level, '')), '') is null or p_education_level = any(p.education_levels))
      and (p_curriculum_id is null or p_curriculum_id = any(p.curriculum_ids))
      and (nullif(btrim(coalesce(p_school_category, '')), '') is null or p.school_category = p_school_category)
  )
  select f.id, f.school_id, f.display_name, f.description, f.country_code, f.country_name,
    f.region, f.district, f.locality, f.school_category, f.education_levels, f.grades, f.is_verified,
    f.followers_count, count(*) over()::bigint
  from filtered f
  order by f.is_verified desc, f.country_name, f.display_name
  limit greatest(1, least(coalesce(p_page_size, 20), 50))
  offset greatest(coalesce(p_page, 0), 0) * greatest(1, least(coalesce(p_page_size, 20), 50))
$$;
revoke all on function public.search_school_pages(text, text, text, text, text, uuid, text, integer, integer) from public;
grant execute on function public.search_school_pages(text, text, text, text, text, uuid, text, integer, integer) to anon, authenticated;

create or replace function public.get_school_page_public_profile(p_school_page_id uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'id', p.id, 'school_id', p.school_id, 'display_name', p.display_name,
    'description', p.description, 'motto', p.motto, 'history', p.history, 'mission', p.mission, 'vision', p.vision,
    'established_year', p.established_year, 'region', p.region, 'district', p.district, 'locality', p.locality,
    'physical_address', p.physical_address, 'official_email', p.official_email, 'official_phone', p.official_phone,
    'website', p.website, 'official_links', p.official_links, 'education_levels', p.education_levels, 'grades', p.grades,
    'curriculum_ids', p.curriculum_ids, 'instruction_languages', p.instruction_languages, 'school_category', p.school_category,
    'ownership_category', p.ownership_category, 'country_code', s.country_code, 'country_name', c.display_name,
    'official_school_name', s.name,
    'followers_count', (select count(*) from public.school_page_followers f where f.school_page_id = p.id),
    'viewer_is_following', exists(select 1 from public.school_page_followers f where f.school_page_id = p.id and f.follower_user_id = auth.uid()),
    'is_verified', p.is_verified,
    'verified_at', p.verified_at
  )
  from public.school_pages p
  join public.schools s on s.id = p.school_id
  join public.countries c on c.country_code = s.country_code
  where p.id = p_school_page_id and p.status = 'active' and s.is_enabled and c.is_enabled
$$;
revoke all on function public.get_school_page_public_profile(uuid) from public;
grant execute on function public.get_school_page_public_profile(uuid) to anon, authenticated;

create or replace function public.get_parent_social_school_pages(p_limit integer default 50)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_parent uuid := auth.uid(); v_pages jsonb;
begin
  if not public.can_parent_use_social(v_parent) then
    raise exception 'Parent account required' using errcode = '42501';
  end if;
  select coalesce(jsonb_agg(to_jsonb(page) order by page.is_verified desc, page.country_name, page.display_name), '[]'::jsonb)
  into v_pages
  from (
    select p.id, p.display_name, p.description, s.country_code, c.display_name country_name,
      s.name official_school_name, p.education_levels, p.grades, p.school_category, p.is_verified,
      (select count(*)::integer from public.school_page_followers f where f.school_page_id = p.id) followers_count,
      exists(select 1 from public.school_page_followers f where f.school_page_id = p.id and f.follower_user_id = v_parent) viewer_is_following
    from public.school_pages p
    join public.schools s on s.id = p.school_id
    join public.countries c on c.country_code = s.country_code
    where p.status='active' and s.is_enabled and c.is_enabled
    order by p.is_verified desc, c.display_name, p.display_name
    limit greatest(1, least(coalesce(p_limit, 50), 100))
  ) page;
  return v_pages;
end;
$$;
revoke all on function public.get_parent_social_school_pages(integer) from public, anon;
grant execute on function public.get_parent_social_school_pages(integer) to authenticated;

commit;
