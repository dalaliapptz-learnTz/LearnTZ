begin;

-- ============================================================================
-- Phase 1.1 follow-up: read an existing learner administrative assignment.
--
-- The Phase 1.1 picker could only WRITE assignments
-- (set_learner_administrative_assignment) — there was no read path, so the
-- administrative-area picker always started empty instead of preloading the
-- learner's saved area. This migration adds the matching read RPC:
--
-- * Authorization mirrors get_social_discovery_preferences: callers must
--   pass can_access_social_learner (authorized parent/super-admin OR a valid
--   learner session token). Reading back an area the parent already set is
--   safe for the learner's own session, while WRITES remain parent-only
--   (set_learner_administrative_assignment still rejects session tokens).
-- * Returns each explicit assignment (learner_administrative_assignments)
--   together with its full ancestor chain, so the client can preload every
--   level dropdown (region and district) from a single assignment.
-- * Same hard guarantees as Phase 1.1: authenticated only (anon revoked),
--   SECURITY DEFINER with search_path = '', no GPS/precise-location data,
--   display names and area ids only.
-- ============================================================================

create or replace function public.get_learner_administrative_assignments(
  p_learner_id uuid, p_session_token text default null)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare v_result jsonb;
begin
  if not public.can_access_social_learner(p_learner_id, p_session_token) then
    raise exception 'Unauthorized learner' using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(elem order by elem ->> 'level_code'), '[]'::jsonb)
  into v_result
  from (
    select distinct on (t.level_code) (
      jsonb_build_object(
        'learner_id', t.learner_id,
        'country_code', t.country_code,
        'level_code', t.level_code,
        'administrative_area_id', t.administrative_area_id,
        'area_name', t.area_name,
        'parent_id', t.parent_id,
        'assigned_by_parent_user_id', t.assigned_by_parent_user_id,
        'updated_at', t.updated_at
      )
    ) as elem
    from (
      -- Explicit assignments plus every ancestor, so one saved district
      -- preloads both the district and region dropdowns. A deeper explicit
      -- assignment wins over a shallower row's ancestor at the same level.
      select laa.learner_id, laa.country_code, aa.level_code,
             aa.id as administrative_area_id, aa.name as area_name,
             aa.parent_id, laa.assigned_by_parent_user_id, laa.updated_at,
             al.depth
      from public.learner_administrative_assignments laa
      cross join lateral public.administrative_area_ancestor_ids(laa.administrative_area_id) ancestor_id
      join public.administrative_areas aa on aa.id = ancestor_id
      join public.administrative_area_levels al
        on al.country_code = aa.country_code and al.level_code = aa.level_code
      where laa.learner_id = p_learner_id
    ) t
    order by t.level_code, t.depth desc
  ) expanded;
  return v_result;
end; $$;
revoke all on function public.get_learner_administrative_assignments(uuid, text) from public, anon, authenticated;
grant execute on function public.get_learner_administrative_assignments(uuid, text) to authenticated;

commit;
