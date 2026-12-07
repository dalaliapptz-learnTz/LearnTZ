begin;

create or replace function public.can_manage_community(p_community_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select auth.uid() is not null
    and exists (
      select 1
      from public.communities community
      where community.id = p_community_id
        and (
          public.has_role('super_admin')
          or public.has_role('country_admin', community.country_code)
          or exists (
            select 1
            from public.community_memberships membership
            join public.parent_learners relationship
              on relationship.learner_id = membership.learner_id
             and relationship.parent_user_id = auth.uid()
             and relationship.relationship_status = 'active'
            where membership.community_id = community.id
              and membership.role in ('moderator', 'teacher_admin')
              and public.community_learner_is_eligible(
                community.id,
                membership.learner_id
              )
              and public.is_authorized_learner_parent(membership.learner_id)
          )
        )
    );
$$;

create or replace function public.set_community_member_role(
  p_community_id uuid,
  p_learner_id uuid,
  p_role text
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_community public.communities%rowtype;
begin
  select *
  into v_community
  from public.communities community
  where community.id = p_community_id;

  if not found
     or auth.uid() is null
     or not (
       public.has_role('super_admin')
       or public.has_role('country_admin', v_community.country_code)
     ) then
    raise exception 'Unauthorized to assign community roles'
      using errcode = '42501';
  end if;

  if p_role is null
     or p_role not in ('member', 'prefect', 'moderator', 'teacher_admin') then
    raise exception 'Invalid community role' using errcode = '22023';
  end if;

  if not public.community_learner_is_eligible(p_community_id, p_learner_id) then
    raise exception 'Learner is not eligible for this community'
      using errcode = '42501';
  end if;

  update public.community_memberships
  set role = p_role
  where community_id = p_community_id
    and learner_id = p_learner_id;

  if not found then
    raise exception 'Community member not found' using errcode = 'P0002';
  end if;
  return true;
end;
$$;

revoke all on function public.can_manage_community(uuid)
  from public, anon, authenticated, service_role;
revoke all on function public.set_community_member_role(uuid, uuid, text)
  from public, anon, authenticated, service_role;
grant execute on function public.set_community_member_role(uuid, uuid, text)
  to authenticated;

commit;
