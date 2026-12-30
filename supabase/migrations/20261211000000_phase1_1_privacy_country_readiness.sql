begin;

-- ============================================================================
-- Phase 1.1: Social Network Privacy and Country Readiness (Tasks A-D)
-- TASK A: Country-configurable administrative geography (DB-driven; no
--         hierarchy hardcoding in Flutter).
-- TASK B: District/regional discovery, parent/guardian preference-gated,
--         default OFF when no preference record exists.
-- TASK C: Parent-only, consent-based, hashed phone contact matching.
-- TASK D: No GPS/precise-location columns, RPCs or plugins (verified none).
-- ============================================================================

-- TASK A: administrative_area_levels (per-country configurable levels)
create table if not exists public.administrative_area_levels (
  country_code text not null references public.countries (country_code) on delete cascade,
  level_code text not null check (char_length(btrim(level_code)) between 1 and 40),
  display_name text not null check (char_length(btrim(display_name)) between 1 and 80),
  parent_level_code text,
  depth integer not null check (depth >= 0),
  is_discovery_level boolean not null default true,
  is_enabled boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (country_code, level_code),
  constraint administrative_area_levels_parent_fk
    foreign key (country_code, parent_level_code)
    references public.administrative_area_levels (country_code, level_code) on delete restrict,
  constraint administrative_area_levels_root_check
    check ((depth = 0 and parent_level_code is null)
        or (depth > 0 and parent_level_code is not null))
);

alter table public.administrative_area_levels enable row level security;

create policy "Anyone can read enabled administrative area levels"
  on public.administrative_area_levels for select to authenticated, anon
  using (is_enabled);

create policy "Authorized administrators manage administrative area levels"
  on public.administrative_area_levels for all to authenticated
  using (public.has_country_access(country_code))
  with check (public.has_country_access(country_code));

revoke all on table public.administrative_area_levels from public, anon;
grant select on table public.administrative_area_levels to anon, authenticated;

insert into public.administrative_area_levels
  (country_code, level_code, display_name, parent_level_code, depth) values
  ('TZ','region','Region',null,0), ('TZ','district','District','region',1), ('TZ','ward','Ward','district',2),
  ('KE','county','County',null,0), ('KE','subcounty','Sub-county','county',1), ('KE','ward','Ward','subcounty',2),
  ('UG','region','Region',null,0), ('UG','district','District','region',1), ('UG','subcounty','Sub-county','district',2),
  ('RW','province','Province',null,0), ('RW','district','District','province',1), ('RW','sector','Sector','district',2),
  ('BI','province','Province',null,0), ('BI','commune','Commune','province',1), ('BI','hill','Hill','commune',2),
  ('SS','state','State',null,0), ('SS','county','County','state',1), ('SS','payam','Payam','county',2)
on conflict (country_code, level_code) do nothing;

-- TASK A: administrative_areas (parent-child tree per country)
create table if not exists public.administrative_areas (
  id uuid primary key default gen_random_uuid(),
  country_code text not null references public.countries (country_code) on delete cascade,
  level_code text not null,
  parent_id uuid references public.administrative_areas (id) on delete restrict,
  code text not null check (char_length(btrim(code)) between 1 and 80),
  name text not null check (char_length(btrim(name)) between 1 and 120),
  is_enabled boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint administrative_areas_level_fk
    foreign key (country_code, level_code)
    references public.administrative_area_levels (country_code, level_code) on delete restrict,
  constraint administrative_areas_code_unique unique (country_code, level_code, code),
  constraint administrative_areas_id_country_unique unique (id, country_code),
  constraint administrative_areas_no_self_parent check (parent_id is null or parent_id <> id)
);

create or replace function public.administrative_areas_validate_parent()
returns trigger language plpgsql as $$
declare
  v_parent public.administrative_areas%rowtype;
  v_child public.administrative_area_levels%rowtype;
  v_parent_level public.administrative_area_levels%rowtype;
begin
  select * into v_child from public.administrative_area_levels
  where country_code = new.country_code and level_code = new.level_code;
  if not found then
    raise exception 'Unknown administrative level' using errcode = '23503';
  end if;
  if v_child.parent_level_code is null then
    if new.parent_id is not null then
      raise exception 'Root-level area must not have a parent' using errcode = '23514';
    end if;
    return new;
  end if;
  if new.parent_id is null then
    raise exception 'Child area requires a parent' using errcode = '23514';
  end if;
  select * into v_parent from public.administrative_areas where id = new.parent_id;
  if not found then
    raise exception 'Parent administrative area not found' using errcode = '23503';
  end if;
  if v_parent.country_code <> new.country_code then
    raise exception 'Parent area country mismatch' using errcode = '23514';
  end if;
  if v_parent.level_code <> v_child.parent_level_code then
    raise exception 'Parent area must be the configured parent level' using errcode = '23514';
  end if;
  select * into v_parent_level from public.administrative_area_levels
  where country_code = v_parent.country_code and level_code = v_parent.level_code;
  if v_parent_level.depth <> v_child.depth - 1 then
    raise exception 'Parent area depth must be exactly one above child' using errcode = '23514';
  end if;
  return new;
end; $$;

drop trigger if exists trg_administrative_areas_validate_parent on public.administrative_areas;
create trigger trg_administrative_areas_validate_parent
  before insert or update of country_code, level_code, parent_id
  on public.administrative_areas
  for each row execute function public.administrative_areas_validate_parent();

create index if not exists administrative_areas_country_level_idx
  on public.administrative_areas (country_code, level_code);
create index if not exists administrative_areas_parent_idx
  on public.administrative_areas (parent_id);

alter table public.administrative_areas enable row level security;
create policy "Anyone can read enabled administrative areas"
  on public.administrative_areas for select to authenticated, anon using (is_enabled);
create policy "Authorized administrators manage administrative areas"
  on public.administrative_areas for all to authenticated
  using (public.has_country_access(country_code))
  with check (public.has_country_access(country_code));
revoke all on table public.administrative_areas from public, anon;
grant select on table public.administrative_areas to anon, authenticated;

-- Schools gain an optional administrative area (same-country enforced by trigger).
alter table public.schools
  add column if not exists administrative_area_id uuid
    references public.administrative_areas (id) on delete set null;
create index if not exists schools_administrative_area_idx
  on public.schools (administrative_area_id);

create or replace function public.schools_validate_administrative_country()
returns trigger language plpgsql as $$
declare v_area_country text;
begin
  if new.administrative_area_id is null then return new; end if;
  select country_code into v_area_country
  from public.administrative_areas where id = new.administrative_area_id;
  if v_area_country is null or v_area_country <> new.country_code then
    raise exception 'School administrative area country mismatch' using errcode = '23514';
  end if;
  return new;
end; $$;

drop trigger if exists trg_schools_validate_administrative_country on public.schools;
create trigger trg_schools_validate_administrative_country
  before insert or update of country_code, administrative_area_id
  on public.schools
  for each row execute function public.schools_validate_administrative_country();

-- TASK A: learner administrative assignment (parent/school-provided only).
-- One row per (learner, level): the most specific area known at each level.
create table if not exists public.learner_administrative_assignments (
  learner_id uuid not null references public.learners (id) on delete cascade,
  country_code text not null references public.countries (country_code) on delete cascade,
  level_code text not null,
  administrative_area_id uuid not null
    references public.administrative_areas (id) on delete restrict,
  assigned_by_parent_user_id uuid references public.parent_accounts (user_id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (learner_id, level_code),
  constraint learner_admin_assignments_level_fk
    foreign key (country_code, level_code)
    references public.administrative_area_levels (country_code, level_code) on delete restrict,
  constraint learner_admin_assignments_area_fk
    foreign key (administrative_area_id, country_code)
    references public.administrative_areas (id, country_code) on delete restrict
);

create index if not exists learner_admin_assignments_area_idx
  on public.learner_administrative_assignments (administrative_area_id);
create index if not exists learner_admin_assignments_country_idx
  on public.learner_administrative_assignments (country_code);

-- Learner country must match assignment country.
create or replace function public.learner_admin_assignments_validate()
returns trigger language plpgsql as $$
declare v_learner_country text;
begin
  select country_code into v_learner_country from public.learners where id = new.learner_id;
  if v_learner_country is null or v_learner_country <> new.country_code then
    raise exception 'Learner administrative assignment country mismatch' using errcode = '23514';
  end if;
  return new;
end; $$;

drop trigger if exists trg_learner_admin_assignments_validate on public.learner_administrative_assignments;
create trigger trg_learner_admin_assignments_validate
  before insert or update of learner_id, country_code
  on public.learner_administrative_assignments
  for each row execute function public.learner_admin_assignments_validate();

alter table public.learner_administrative_assignments enable row level security;
create policy "Authorized parents can read learner administrative assignments"
  on public.learner_administrative_assignments for select to authenticated
  using (public.is_authorized_learner_parent(learner_id) or public.has_role('super_admin'));
revoke all on table public.learner_administrative_assignments from public, anon, authenticated;

-- Helper: all ancestor area ids (incl. self) for an area, same-country bounded.
create or replace function public.administrative_area_ancestor_ids(p_area_id uuid)
returns setof uuid language sql stable security definer set search_path = ''
as $$
  with recursive chain(id) as (
    select id from public.administrative_areas where id = p_area_id
    union all
    select a.parent_id from public.administrative_areas a
    join chain c on a.id = c.id
    where a.parent_id is not null
  )
  select id from chain;
$$;
revoke all on function public.administrative_area_ancestor_ids(uuid) from public, anon, authenticated;

-- Helper: effective area ids for a learner = explicit assignments ∪ school
-- area ∪ all ancestors. Never derived from GPS/device location.
create or replace function public.learner_administrative_area_ids(p_learner_id uuid)
returns setof uuid language sql stable security definer set search_path = ''
as $$
  with base as (
    select administrative_area_id as area_id
    from public.learner_administrative_assignments
    where learner_id = p_learner_id
    union
    select s.administrative_area_id
    from public.learners l
    join public.schools s on s.id = l.school_id
    where l.id = p_learner_id and s.administrative_area_id is not null
  )
  select public.administrative_area_ancestor_ids(area_id) from base;
$$;
revoke all on function public.learner_administrative_area_ids(uuid) from public, anon, authenticated;

-- RPC: list configured levels for a country (Flutter renders generically).
create or replace function public.get_administrative_area_levels(p_country_code text)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare v_result jsonb;
begin
  select coalesce(jsonb_agg(row_to_json(t) order by t.depth), '[]'::jsonb) into v_result
  from (
    select country_code, level_code, display_name, parent_level_code, depth,
           is_discovery_level, is_enabled
    from public.administrative_area_levels
    where country_code = p_country_code and is_enabled
  ) t;
  return v_result;
end; $$;
revoke all on function public.get_administrative_area_levels(text) from public, anon;
grant execute on function public.get_administrative_area_levels(text) to authenticated, anon;

-- RPC: list areas (optionally by level/parent) for a country.
create or replace function public.get_administrative_areas(
  p_country_code text, p_level_code text default null, p_parent_id uuid default null)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare v_result jsonb;
begin
  select coalesce(jsonb_agg(row_to_json(t) order by t.name), '[]'::jsonb) into v_result
  from (
    select id, country_code, level_code, parent_id, code, name, is_enabled
    from public.administrative_areas
    where country_code = p_country_code and is_enabled
      and (p_level_code is null or level_code = p_level_code)
      and (p_parent_id is null or parent_id = p_parent_id)
  ) t;
  return v_result;
end; $$;
revoke all on function public.get_administrative_areas(text, text, uuid) from public, anon;
grant execute on function public.get_administrative_areas(text, text, uuid) to authenticated, anon;

-- RPC: parent sets/replaces a learner's area at a level (authorized parent
-- or super-admin only; never learner-session tokens for area writes).
create or replace function public.set_learner_administrative_assignment(
  p_learner_id uuid, p_level_code text, p_administrative_area_id uuid,
  p_session_token text default null)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  v_country text;
  v_area public.administrative_areas%rowtype;
begin
  if not public.can_access_social_learner(p_learner_id, p_session_token) then
    raise exception 'Unauthorized learner' using errcode = '42501';
  end if;
  if p_session_token is not null then
    raise exception 'Learner session tokens cannot set administrative assignments' using errcode = '42501';
  end if;
  if not (public.is_authorized_learner_parent(p_learner_id) or public.has_role('super_admin')) then
    raise exception 'Only an authorized parent or guardian may set administrative assignments'
      using errcode = '42501';
  end if;

  select country_code into v_country from public.learners where id = p_learner_id;
  if v_country is null then
    raise exception 'Learner not found' using errcode = 'P0002';
  end if;

  select * into v_area from public.administrative_areas
  where id = p_administrative_area_id;
  if not found then
    raise exception 'Administrative area not found' using errcode = 'P0002';
  end if;
  if v_area.country_code <> v_country or v_area.level_code <> p_level_code then
    raise exception 'Administrative area does not match learner country/level' using errcode = '23514';
  end if;

  insert into public.learner_administrative_assignments
    (learner_id, country_code, level_code, administrative_area_id, assigned_by_parent_user_id)
  values (p_learner_id, v_country, p_level_code, p_administrative_area_id,
          case when public.is_authorized_learner_parent(p_learner_id) then auth.uid() end)
  on conflict (learner_id, level_code) do update
    set administrative_area_id = excluded.administrative_area_id,
        assigned_by_parent_user_id = excluded.assigned_by_parent_user_id,
        updated_at = now();
  return (select jsonb_build_object(
    'learner_id', laa.learner_id, 'country_code', laa.country_code,
    'level_code', laa.level_code, 'administrative_area_id', laa.administrative_area_id,
    'area_name', aa.name, 'area_level_code', aa.level_code, 'parent_id', aa.parent_id)
    from public.learner_administrative_assignments laa
    join public.administrative_areas aa on aa.id = laa.administrative_area_id
    where laa.learner_id = p_learner_id and laa.level_code = p_level_code);
end; $$;
revoke all on function public.set_learner_administrative_assignment(uuid, text, uuid, text) from public, anon, authenticated;
grant execute on function public.set_learner_administrative_assignment(uuid, text, uuid, text) to authenticated;

-- ----------------------------------------------------------------------------
-- TASK B: discovery preferences — default OFF, per-level opt-ins.
-- Existing rows created under Phase 1 defaults (visible) are flipped OFF;
-- parents must explicitly opt in. New columns default false.
-- ----------------------------------------------------------------------------
alter table public.social_discovery_preferences
  add column if not exists allow_district_discovery boolean not null default false,
  add column if not exists allow_regional_discovery boolean not null default false;

update public.social_discovery_preferences
set show_me_in_discovery = false,
    allow_recommendations = false
where show_me_in_discovery is true or allow_recommendations is true;

alter table public.social_discovery_preferences
  alter column show_me_in_discovery set default false,
  alter column allow_recommendations set default false;

-- RPC: get preferences. Missing row => all OFF (never discoverable).
create or replace function public.get_social_discovery_preferences(
  p_learner_id uuid, p_session_token text default null)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare v_prefs public.social_discovery_preferences%rowtype;
begin
  if not public.can_access_social_learner(p_learner_id, p_session_token) then
    raise exception 'Unauthorized learner' using errcode = '42501';
  end if;
  select * into v_prefs from public.social_discovery_preferences where learner_id = p_learner_id;
  if not found then
    return jsonb_build_object(
      'learner_id', p_learner_id, 'show_me_in_discovery', false,
      'allow_recommendations', false, 'allow_district_discovery', false,
      'allow_regional_discovery', false, 'max_recommendations', 20);
  end if;
  return jsonb_build_object(
    'learner_id', v_prefs.learner_id,
    'show_me_in_discovery', v_prefs.show_me_in_discovery,
    'allow_recommendations', v_prefs.allow_recommendations,
    'allow_district_discovery', v_prefs.allow_district_discovery,
    'allow_regional_discovery', v_prefs.allow_regional_discovery,
    'max_recommendations', v_prefs.max_recommendations,
    'updated_at', v_prefs.updated_at);
end; $$;
revoke all on function public.get_social_discovery_preferences(uuid, text) from public, anon, authenticated;
grant execute on function public.get_social_discovery_preferences(uuid, text) to authenticated;

-- RPC: update preferences. Null = keep current (or OFF on first insert).
-- Changing the signature: drop the Phase 1 5-arg version.
drop function if exists public.update_social_discovery_preferences(uuid, boolean, boolean, integer, text);
create or replace function public.update_social_discovery_preferences(
  p_learner_id uuid,
  p_show_me_in_discovery boolean default null,
  p_allow_recommendations boolean default null,
  p_max_recommendations integer default null,
  p_allow_district_discovery boolean default null,
  p_allow_regional_discovery boolean default null,
  p_session_token text default null)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare v_prefs public.social_discovery_preferences%rowtype;
begin
  if not public.can_access_social_learner(p_learner_id, p_session_token) then
    raise exception 'Unauthorized learner' using errcode = '42501';
  end if;

  insert into public.social_discovery_preferences (
    learner_id, show_me_in_discovery, allow_recommendations, max_recommendations,
    allow_district_discovery, allow_regional_discovery)
  values (p_learner_id,
    coalesce(p_show_me_in_discovery, false),
    coalesce(p_allow_recommendations, false),
    coalesce(p_max_recommendations, 20),
    coalesce(p_allow_district_discovery, false),
    coalesce(p_allow_regional_discovery, false))
  on conflict (learner_id) do update set
    show_me_in_discovery = coalesce(p_show_me_in_discovery, social_discovery_preferences.show_me_in_discovery),
    allow_recommendations = coalesce(p_allow_recommendations, social_discovery_preferences.allow_recommendations),
    allow_district_discovery = coalesce(p_allow_district_discovery, social_discovery_preferences.allow_district_discovery),
    allow_regional_discovery = coalesce(p_allow_regional_discovery, social_discovery_preferences.allow_regional_discovery),
    max_recommendations = coalesce(p_max_recommendations, social_discovery_preferences.max_recommendations),
    updated_at = now()
  returning * into v_prefs;

  return jsonb_build_object(
    'learner_id', v_prefs.learner_id,
    'show_me_in_discovery', v_prefs.show_me_in_discovery,
    'allow_recommendations', v_prefs.allow_recommendations,
    'allow_district_discovery', v_prefs.allow_district_discovery,
    'allow_regional_discovery', v_prefs.allow_regional_discovery,
    'max_recommendations', v_prefs.max_recommendations,
    'updated_at', v_prefs.updated_at);
end; $$;
revoke all on function public.update_social_discovery_preferences(uuid, boolean, boolean, integer, boolean, boolean, text)
  from public, anon, authenticated;
grant execute on function public.update_social_discovery_preferences(uuid, boolean, boolean, integer, boolean, boolean, text)
  to authenticated;

-- ----------------------------------------------------------------------------
-- TASK B: rewritten get_people_you_may_know.
-- - Missing viewer prefs row => not discoverable, no recommendations (OFF).
-- - Candidate must have an explicit prefs row with show_me_in_discovery=true
--   (inner JOIN, no COALESCE-to-visible).
-- - Cross-country isolation preserved (same country_code only).
-- - Admin-area signals: same district-level area (depth>=1) requires BOTH
--   parties' allow_district_discovery=true; same region/root-level area
--   requires BOTH allow_regional_discovery=true. Only level names are
--   returned for consented matches; never addresses/GPS.
-- ----------------------------------------------------------------------------
create or replace function public.get_people_you_may_know(
  p_viewer_learner_id uuid, p_session_token text default null, p_limit integer default 20)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  v_recommendations jsonb;
  v_viewer_profile public.learner_social_profiles%rowtype;
  v_viewer_learner public.learners%rowtype;
  v_prefs public.social_discovery_preferences%rowtype;
  v_max integer := greatest(1, least(p_limit, 50));
begin
  if not public.can_access_social_learner(p_viewer_learner_id, p_session_token) then
    raise exception 'Unauthorized viewer learner' using errcode = '42501';
  end if;

  select * into v_viewer_profile from public.learner_social_profiles
  where learner_id = p_viewer_learner_id;
  if not found then
    raise exception 'Viewer social profile not found' using errcode = '42501';
  end if;

  select * into v_viewer_learner from public.learners where id = p_viewer_learner_id;
  if not found then
    raise exception 'Viewer learner not found' using errcode = '42501';
  end if;

  select * into v_prefs from public.social_discovery_preferences
  where learner_id = p_viewer_learner_id;
  if not found or not v_prefs.allow_recommendations then
    -- Default OFF: no preference record => no recommendations.
    return '[]'::jsonb;
  end if;

  select coalesce(jsonb_agg(rec_row order by rec_row.score desc, rec_row.learner_id), '[]'::jsonb)
    into v_recommendations
  from (
    select
      l.id as learner_id,
      lsp.display_name,
      lsp.avatar_preset,
      l.country_code,
      eg.name as grade_name,
      (
        case when exists (
          select 1 from public.community_memberships cm1
          join public.community_memberships cm2 on cm2.community_id = cm1.community_id
          where cm1.learner_id = p_viewer_learner_id and cm2.learner_id = l.id
        ) then 3 else 0 end
        + case when l.grade_id = v_viewer_learner.grade_id then 2 else 0 end
        + case when l.country_code = v_viewer_learner.country_code then 1 else 0 end
        + case when exists (
          select 1 from unnest(coalesce(lsp.academic_interests, '{}'::text[])) t(i)
          where i = any(coalesce(v_viewer_profile.academic_interests, '{}'::text[]))
        ) then 1 else 0 end
        + case when l.school_id is not null
          and l.school_id = v_viewer_learner.school_id then 2 else 0 end
        + case when v_prefs.allow_district_discovery and ldp.allow_district_discovery
          and exists (
            select 1
            from public.learner_administrative_area_ids(p_viewer_learner_id) va
            join public.learner_administrative_area_ids(l.id) ta
              on ta = va
            join public.administrative_area_levels lvl
              on lvl.country_code = l.country_code and lvl.is_discovery_level
             and lvl.level_code = (select level_code from public.administrative_areas where id = va)
             and lvl.depth >= 1
          ) then 2 else 0 end
        + case when v_prefs.allow_regional_discovery and ldp.allow_regional_discovery
          and exists (
            select 1
            from public.learner_administrative_area_ids(p_viewer_learner_id) va
            join public.learner_administrative_area_ids(l.id) ta
              on ta = va
            join public.administrative_area_levels lvl
              on lvl.country_code = l.country_code and lvl.is_discovery_level
             and lvl.level_code = (select level_code from public.administrative_areas where id = va)
             and lvl.depth = 0
          ) then 1 else 0 end
      ) as score,
      jsonb_build_object(
        'shared_communities', (
          select count(*) from public.community_memberships cm1
          join public.community_memberships cm2 on cm2.community_id = cm1.community_id
          where cm1.learner_id = p_viewer_learner_id and cm2.learner_id = l.id
        ),
        'shared_grade', (l.grade_id = v_viewer_learner.grade_id),
        'shared_country', (l.country_code = v_viewer_learner.country_code),
        'shared_school', (l.school_id is not null and l.school_id = v_viewer_learner.school_id),
        'shared_interests', (
          select count(*) from unnest(coalesce(lsp.academic_interests, '{}'::text[])) t(i)
          where i = any(coalesce(v_viewer_profile.academic_interests, '{}'::text[]))
        ),
        -- Consented admin-area signals only (both-party opt-in enforced above).
        -- Returns display names of the *least* specific matching discovery
        -- level above district when regional-only, and the deepest matching
        -- district-level name when district-consented. Never an address.
        'shared_district', case
          when v_prefs.allow_district_discovery and ldp.allow_district_discovery then
            (select aa.name from public.administrative_areas aa
             where aa.id in (select public.learner_administrative_area_ids(p_viewer_learner_id))
               and aa.id in (select public.learner_administrative_area_ids(l.id))
               and aa.level_code in (
                 select level_code from public.administrative_area_levels
                 where country_code = l.country_code and is_discovery_level and depth >= 1)
             order by aa.level_code desc limit 1)
          else null end,
        'shared_region', case
          when v_prefs.allow_regional_discovery and ldp.allow_regional_discovery then
            (select aa.name from public.administrative_areas aa
             where aa.id in (select public.learner_administrative_area_ids(p_viewer_learner_id))
               and aa.id in (select public.learner_administrative_area_ids(l.id))
               and aa.level_code in (
                 select level_code from public.administrative_area_levels
                 where country_code = l.country_code and is_discovery_level and depth = 0)
             limit 1)
          else null end
      ) as signals
    from public.learners l
    join public.learner_social_profiles lsp on lsp.learner_id = l.id
    -- Inner JOIN: no preference row => not discoverable (default OFF).
    join public.social_discovery_preferences ldp on ldp.learner_id = l.id
    join public.education_grades eg on eg.id = l.grade_id
    where l.id <> p_viewer_learner_id
      and ldp.show_me_in_discovery = true
      and lsp.profile_visibility in ('public', 'school_only')
      and l.country_code = v_viewer_learner.country_code
      and not exists (
        select 1 from public.learner_blocks lb
        where (lb.blocker_learner_id = p_viewer_learner_id and lb.blocked_learner_id = l.id)
           or (lb.blocker_learner_id = l.id and lb.blocked_learner_id = p_viewer_learner_id)
      )
      and not exists (
        select 1 from public.learner_follows lf
        where (lf.follower_learner_id = p_viewer_learner_id and lf.target_learner_id = l.id and lf.status = 'active')
           or (lf.follower_learner_id = l.id and lf.target_learner_id = p_viewer_learner_id and lf.status = 'active')
      )
      and not exists (
        select 1 from public.social_connection_requests scr
        where (scr.requester_learner_id = p_viewer_learner_id and scr.target_learner_id = l.id
               and scr.status in ('pending', 'active'))
           or (scr.requester_learner_id = l.id and scr.target_learner_id = p_viewer_learner_id
               and scr.status in ('pending', 'active'))
      )
      and public.can_view_social_profile_as_learner(l.id, p_viewer_learner_id)
  ) rec_row
  where rec_row.score > 0
  limit v_max;

  return v_recommendations;
end; $$;
revoke all on function public.get_people_you_may_know(uuid, text, integer) from public, anon, authenticated;
grant execute on function public.get_people_you_may_know(uuid, text, integer) to authenticated;

-- ============================================================================
-- TASK C: Parent-controlled phone contact matching (parent devices only)
-- ============================================================================

-- Consent record: one per parent. Revocable; withdrawal deletes matching data.
create table if not exists public.parent_contact_matching_consent (
  parent_user_id uuid primary key references public.parent_accounts (user_id) on delete cascade,
  consent_status text not null default 'not_given'
    check (consent_status in ('not_given', 'granted', 'withdrawn')),
  consent_version text not null default '1.0',
  consented_at timestamptz,
  withdrawn_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.parent_contact_matching_consent enable row level security;
create policy "Parents manage own contact matching consent"
  on public.parent_contact_matching_consent for all to authenticated
  using (parent_user_id = (select auth.uid()))
  with check (parent_user_id = (select auth.uid()));
revoke all on table public.parent_contact_matching_consent from public, anon, authenticated;
grant select, insert, update on table public.parent_contact_matching_consent to authenticated;

-- Verified-parent phone digests. Computed server-side from
-- parent_accounts.phone_number by trigger; plaintext never copied here and
-- plaintext is never returned by any RPC.
create table if not exists public.parent_phone_hashes (
  parent_user_id uuid primary key references public.parent_accounts (user_id) on delete cascade,
  country_code text not null references public.countries (country_code) on delete cascade,
  phone_hash text not null check (phone_hash ~ '^[0-9a-f]{64}$'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists parent_phone_hashes_hash_idx
  on public.parent_phone_hashes (phone_hash);
alter table public.parent_phone_hashes enable row level security;
revoke all on table public.parent_phone_hashes from public, anon, authenticated;

-- Normalize to E.164-ish digits and HMAC-free SHA-256 hex digest.
create or replace function public.normalize_and_hash_phone(p_phone text)
returns text language plpgsql immutable as $$
declare
  v_digits text := regexp_replace(coalesce(p_phone, ''), '[^0-9]', '', 'g');
begin
  if char_length(v_digits) < 7 then return null; end if;
  return encode(extensions.digest(v_digits, 'sha256'), 'hex');
end; $$;
revoke all on function public.normalize_and_hash_phone(text) from public, anon, authenticated;

-- Keep parent_phone_hashes in sync with parent_accounts.phone_number.
create or replace function public.parent_accounts_sync_phone_hash()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare v_hash text;
begin
  if tg_op = 'DELETE' then
    delete from public.parent_phone_hashes where parent_user_id = old.user_id;
    return old;
  end if;
  v_hash := public.normalize_and_hash_phone(new.phone_number);
  if v_hash is null then
    delete from public.parent_phone_hashes where parent_user_id = new.user_id;
  else
    insert into public.parent_phone_hashes (parent_user_id, country_code, phone_hash)
    values (new.user_id, new.country_code, v_hash)
    on conflict (parent_user_id) do update
      set country_code = excluded.country_code, phone_hash = excluded.phone_hash,
          updated_at = now();
  end if;
  return new;
end; $$;

drop trigger if exists trg_parent_accounts_sync_phone_hash on public.parent_accounts;
create trigger trg_parent_accounts_sync_phone_hash
  after insert or update of phone_number, country_code on public.parent_accounts
  for each row execute function public.parent_accounts_sync_phone_hash();

-- Backfill current verified parent phones.
insert into public.parent_phone_hashes (parent_user_id, country_code, phone_hash)
select user_id, country_code, public.normalize_and_hash_phone(phone_number)
from public.parent_accounts where phone_number is not null
on conflict (parent_user_id) do update
  set country_code = excluded.country_code, phone_hash = excluded.phone_hash, updated_at = now()
where public.normalize_and_hash_phone(
  (select phone_number from public.parent_accounts pa where pa.user_id = excluded.parent_user_id)) is not null;

-- Device-supplied contact digests (hashes only; no names/numbers ever accepted).
create table if not exists public.parent_contact_hash_uploads (
  id uuid primary key default gen_random_uuid(),
  parent_user_id uuid not null references public.parent_accounts (user_id) on delete cascade,
  contact_hash text not null check (contact_hash ~ '^[0-9a-f]{64}$'),
  created_at timestamptz not null default now(),
  unique (parent_user_id, contact_hash)
);
create index if not exists parent_contact_hash_uploads_hash_idx
  on public.parent_contact_hash_uploads (contact_hash);
alter table public.parent_contact_hash_uploads enable row level security;
create policy "Parents manage own contact hash uploads"
  on public.parent_contact_hash_uploads for all to authenticated
  using (parent_user_id = (select auth.uid()))
  with check (parent_user_id = (select auth.uid()));
revoke all on table public.parent_contact_hash_uploads from public, anon, authenticated;
grant select, insert, delete on table public.parent_contact_hash_uploads to authenticated;

-- Suggestions: hash-matched parent pairs only. No phone/contact data columns.
create table if not exists public.parent_contact_match_suggestions (
  id uuid primary key default gen_random_uuid(),
  viewer_parent_user_id uuid not null references public.parent_accounts (user_id) on delete cascade,
  matched_parent_user_id uuid not null references public.parent_accounts (user_id) on delete cascade,
  matched_country_code text not null references public.countries (country_code),
  match_type text not null default 'phone_hash_match'
    check (match_type in ('phone_hash_match')),
  created_at timestamptz not null default now(),
  unique (viewer_parent_user_id, matched_parent_user_id)
);
create index if not exists parent_contact_match_suggestions_viewer_idx
  on public.parent_contact_match_suggestions (viewer_parent_user_id);
alter table public.parent_contact_match_suggestions enable row level security;
revoke all on table public.parent_contact_match_suggestions from public, anon, authenticated;

-- RPCs are parent-role only (verified via parent_accounts presence + role check).
create or replace function public.assert_active_parent()
returns boolean language plpgsql stable security definer set search_path = ''
as $$
begin
  return public.has_role('parent')
     and exists (select 1 from public.parent_accounts where user_id = auth.uid());
end; $$;
revoke all on function public.assert_active_parent() from public, anon, authenticated;
grant execute on function public.assert_active_parent() to authenticated;

create or replace function public.get_my_contact_matching_consent()
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare v_row public.parent_contact_matching_consent%rowtype;
begin
  if not public.assert_active_parent() then
    raise exception 'Only authenticated parents may use contact matching' using errcode = '42501';
  end if;
  select * into v_row from public.parent_contact_matching_consent
  where parent_user_id = auth.uid();
  if not found then
    return jsonb_build_object('consent_status', 'not_given', 'consent_version', '1.0');
  end if;
  return jsonb_build_object(
    'consent_status', v_row.consent_status, 'consent_version', v_row.consent_version,
    'consented_at', v_row.consented_at, 'withdrawn_at', v_row.withdrawn_at);
end; $$;
revoke all on function public.get_my_contact_matching_consent() from public, anon, authenticated;
grant execute on function public.get_my_contact_matching_consent() to authenticated;

create or replace function public.grant_contact_matching_consent(
  p_consent_version text default '1.0')
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare v_country text;
begin
  if not public.assert_active_parent() then
    raise exception 'Only authenticated parents may grant contact matching consent' using errcode = '42501';
  end if;
  select country_code into v_country from public.parent_accounts where user_id = auth.uid();
  if v_country is null then
    raise exception 'Parent account not found' using errcode = 'P0002';
  end if;
  insert into public.parent_contact_matching_consent
    (parent_user_id, consent_status, consent_version, consented_at, withdrawn_at)
  values (auth.uid(), 'granted', p_consent_version, now(), null)
  on conflict (parent_user_id) do update set
    consent_status = 'granted', consent_version = excluded.consent_version,
    consented_at = now(), withdrawn_at = null, updated_at = now();
  return jsonb_build_object('consent_status', 'granted', 'consent_version', p_consent_version);
end; $$;
revoke all on function public.grant_contact_matching_consent(text) from public, anon, authenticated;
grant execute on function public.grant_contact_matching_consent(text) to authenticated;

-- RPC: replace device contact digests and regenerate suggestions.
-- Accepts ONLY 64-hex SHA-256 digests; raw numbers/names are rejected.
-- Parent-role (auth.uid()) only — learner session tokens have no parent auth.
create or replace function public.sync_contact_hashes(p_hashes text[] default '{}')
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  v_status text;
  v_country text;
  v_count integer;
  v_matches integer;
begin
  if not public.assert_active_parent() then
    raise exception 'Only authenticated parents may sync contact hashes' using errcode = '42501';
  end if;
  select consent_status into v_status from public.parent_contact_matching_consent
  where parent_user_id = auth.uid();
  if v_status is distinct from 'granted' then
    raise exception 'Contact matching consent not granted' using errcode = '42501';
  end if;
  if exists (select 1 from unnest(coalesce(p_hashes, '{}'::text[])) h
             where h !~ '^[0-9a-f]{64}$') then
    raise exception 'Only 64-character hex SHA-256 digests are accepted' using errcode = '22023';
  end if;

  select country_code into v_country from public.parent_accounts where user_id = auth.uid();

  delete from public.parent_contact_hash_uploads
  where parent_user_id = auth.uid()
    and contact_hash <> all (coalesce(p_hashes, '{}'::text[]));
  insert into public.parent_contact_hash_uploads (parent_user_id, contact_hash)
  select auth.uid(), h from unnest(coalesce(p_hashes, '{}'::text[])) h
  on conflict (parent_user_id, contact_hash) do nothing;
  get diagnostics v_count = row_count;

  delete from public.parent_contact_match_suggestions
  where viewer_parent_user_id = auth.uid();
  insert into public.parent_contact_match_suggestions
    (viewer_parent_user_id, matched_parent_user_id, matched_country_code, match_type)
  select auth.uid(), pph.parent_user_id, pph.country_code, 'phone_hash_match'
  from public.parent_contact_hash_uploads up
  join public.parent_phone_hashes pph on pph.phone_hash = up.contact_hash
  join public.parent_contact_matching_consent mc
    on mc.parent_user_id = pph.parent_user_id and mc.consent_status = 'granted'
  where up.parent_user_id = auth.uid()
    and pph.parent_user_id <> auth.uid()
    and pph.country_code = v_country
  on conflict (viewer_parent_user_id, matched_parent_user_id) do nothing;
  get diagnostics v_matches = row_count;

  return jsonb_build_object(
    'uploaded_hashes', array_length(coalesce(p_hashes, '{}'::text[]), 1),
    'new_matches', v_matches);
end; $$;
revoke all on function public.sync_contact_hashes(text[]) from public, anon, authenticated;
grant execute on function public.sync_contact_hashes(text[]) to authenticated;

-- RPC: suggestions for the calling parent. Returns ONLY ids/country —
-- no phone numbers, names, or contact details of matched parents.
create or replace function public.get_contact_match_suggestions()
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.assert_active_parent() then
    raise exception 'Only authenticated parents may view contact suggestions' using errcode = '42501';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'matched_parent_user_id', s.matched_parent_user_id,
      'matched_country_code', s.matched_country_code,
      'match_type', s.match_type,
      'created_at', s.created_at) order by s.created_at)
    from public.parent_contact_match_suggestions s
    where s.viewer_parent_user_id = auth.uid()), '[]'::jsonb);
end; $$;
revoke all on function public.get_contact_match_suggestions() from public, anon, authenticated;
grant execute on function public.get_contact_match_suggestions() to authenticated;

-- RPC: withdraw consent and delete all matching data for the caller.
-- Removes uploaded contact hashes and suggestions in both directions;
-- the verified phone digest row is retained (server-side account data,
-- not contact-matching data) but the parent is excluded from future matches
-- because consent_status != 'granted'.
create or replace function public.withdraw_contact_matching_consent()
returns jsonb language plpgsql security definer set search_path = ''
as $$
begin
  if not public.assert_active_parent() then
    raise exception 'Only authenticated parents may withdraw contact consent' using errcode = '42501';
  end if;
  delete from public.parent_contact_hash_uploads where parent_user_id = auth.uid();
  delete from public.parent_contact_match_suggestions
  where viewer_parent_user_id = auth.uid() or matched_parent_user_id = auth.uid();
  insert into public.parent_contact_matching_consent
    (parent_user_id, consent_status, withdrawn_at, consented_at)
  values (auth.uid(), 'withdrawn', now(), null)
  on conflict (parent_user_id) do update set
    consent_status = 'withdrawn', withdrawn_at = now(), consented_at = null,
    updated_at = now();
  return jsonb_build_object('consent_status', 'withdrawn');
end; $$;
revoke all on function public.withdraw_contact_matching_consent() from public, anon, authenticated;
grant execute on function public.withdraw_contact_matching_consent() to authenticated;

commit;
