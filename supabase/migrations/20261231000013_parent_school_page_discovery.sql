-- Expose only official, enabled school community pages to authenticated
-- Parent Social viewers. This is discovery metadata, not learner content or
-- community membership access.
begin;

create or replace function public.get_parent_social_school_pages(p_limit integer default 50)
returns jsonb
language plpgsql
stable
security definer
set search_path=''
as $$
declare
  v_parent uuid := auth.uid();
  v_pages jsonb;
begin
  if not public.can_parent_use_social(v_parent) then
    raise exception 'Parent account required' using errcode='42501';
  end if;

  select coalesce(jsonb_agg(to_jsonb(page) order by page.country_name, page.name), '[]'::jsonb)
    into v_pages
  from (
    select community.id,
           community.name,
           community.description,
           country.country_code,
           country.display_name as country_name,
           community.members_count,
           community.posts_count
    from public.communities community
    join public.schools school on school.id = community.school_id
    join public.countries country on country.country_code = community.country_code
    where community.community_tier = 'school'
      and community.is_official
      and school.is_enabled
      and country.is_enabled
    order by country.display_name, community.name
    limit greatest(1, least(coalesce(p_limit, 50), 100))
  ) page;

  return v_pages;
end;
$$;

revoke all on function public.get_parent_social_school_pages(integer) from public, anon;
grant execute on function public.get_parent_social_school_pages(integer) to authenticated;

commit;
