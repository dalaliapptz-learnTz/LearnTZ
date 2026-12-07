begin;

create table public.community_membership_requests (
  id uuid primary key default gen_random_uuid(),
  community_id uuid not null references public.communities (id) on delete cascade,
  learner_id uuid not null references public.learners (id) on delete cascade,
  requested_by_user_id uuid references auth.users (id) on delete set null,
  status text not null default 'pending'
    check (status in ('pending', 'approved', 'rejected')),
  requested_at timestamptz not null default now(),
  reviewed_by_user_id uuid references auth.users (id) on delete set null,
  reviewed_at timestamptz,
  constraint community_membership_request_review_state check (
    (status = 'pending' and reviewed_at is null and reviewed_by_user_id is null)
    or (status <> 'pending' and reviewed_at is not null and reviewed_by_user_id is not null)
  )
);

create unique index community_membership_requests_pending_unique
  on public.community_membership_requests (community_id, learner_id)
  where status = 'pending';
create index community_membership_requests_community_status_idx
  on public.community_membership_requests (community_id, status, requested_at);

alter table public.community_membership_requests enable row level security;
revoke all on public.community_membership_requests
  from public, anon, authenticated, service_role;

create or replace function public.community_learner_is_eligible(
  p_community_id uuid,
  p_learner_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.communities community
    join public.learners learner
      on learner.id = p_learner_id
     and learner.country_code = community.country_code
     and learner.status = 'active'
    join public.learner_profiles learner_profile
      on learner_profile.learner_id = learner.id
     and learner_profile.access_status = 'active'
    where community.id = p_community_id
      and case community.community_tier
        when 'national' then true
        when 'school' then
          community.school_id = learner.school_id
          and exists (
            select 1
            from public.schools school
            where school.id = learner.school_id
              and school.country_code = learner.country_code
              and school.education_system_id = learner.education_system_id
              and school.is_enabled
          )
        when 'class' then
          community.school_id = learner.school_id
          and community.grade_id = learner.grade_id
          and exists (
            select 1
            from public.schools school
            where school.id = learner.school_id
              and school.country_code = learner.country_code
              and school.education_system_id = learner.education_system_id
              and school.is_enabled
          )
        when 'subject' then exists (
          select 1
          from public.subjects subject
          where subject.id = community.subject_id
            and subject.country_code = learner.country_code
            and subject.curriculum_id = learner.curriculum_id
            and subject.education_level_id = learner.education_level_id
            and (subject.grade_id is null or subject.grade_id = learner.grade_id)
            and subject.is_published
        )
        when 'district' then exists (
          select 1
          from public.schools school
          join public.organizations school_organization
            on school_organization.id = school.organization_id
           and school_organization.country_code = learner.country_code
           and school_organization.type = 'school'
           and school_organization.status = 'active'
          join public.organization_hierarchies hierarchy
            on hierarchy.descendant_id = school_organization.id
          join public.organizations district
            on district.id = hierarchy.ancestor_id
           and district.country_code = learner.country_code
           and district.type = 'district_office'
           and district.status = 'active'
          where school.id = learner.school_id
            and school.is_enabled
            and community.district_name is not null
            and lower(btrim(district.name)) = lower(btrim(community.district_name))
        )
        when 'region' then exists (
          select 1
          from public.schools school
          join public.organizations school_organization
            on school_organization.id = school.organization_id
           and school_organization.country_code = learner.country_code
           and school_organization.type = 'school'
           and school_organization.status = 'active'
          join public.organization_hierarchies hierarchy
            on hierarchy.descendant_id = school_organization.id
          join public.organizations region
            on region.id = hierarchy.ancestor_id
           and region.country_code = learner.country_code
           and region.type = 'regional_office'
           and region.status = 'active'
          where school.id = learner.school_id
            and school.is_enabled
            and community.region_name is not null
            and lower(btrim(region.name)) = lower(btrim(community.region_name))
        )
        else false
      end
  );
$$;

revoke all on function public.community_learner_is_eligible(uuid, uuid)
  from public, anon, authenticated, service_role;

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
              and public.is_authorized_learner_parent(membership.learner_id)
          )
        )
    );
$$;

revoke all on function public.can_manage_community(uuid)
  from public, anon, authenticated, service_role;

drop policy if exists "Authenticated users can read communities"
  on public.communities;
drop policy if exists "Authorized administrators manage communities"
  on public.communities;
create policy "Authorized administrators manage communities"
  on public.communities for all to authenticated
  using (
    (select public.has_role('super_admin'))
    or (select public.has_role('country_admin', country_code))
  )
  with check (
    (select public.has_role('super_admin'))
    or (select public.has_role('country_admin', country_code))
  );
revoke all on public.communities from public, anon, authenticated;
grant select, insert, update, delete on public.communities to authenticated;

drop policy if exists "Authenticated users can read memberships"
  on public.community_memberships;
drop policy if exists "Authorized parents and admins manage memberships"
  on public.community_memberships;
drop policy if exists "Authenticated users can read channels"
  on public.community_channels;
drop policy if exists "Authenticated users can read messages"
  on public.channel_messages;
drop policy if exists "Authorized parents and admins can post channel messages"
  on public.channel_messages;
revoke all on public.community_memberships,
  public.community_channels,
  public.channel_messages
  from public, anon, authenticated;

drop function if exists public.get_learner_communities(uuid);
create function public.get_learner_communities(
  p_learner_id uuid,
  p_session_token text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_result jsonb;
begin
  if not public.can_access_social_learner(p_learner_id, p_session_token) then
    raise exception 'Unauthorized to view learner communities'
      using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(community_row), '[]'::jsonb)
  into v_result
  from (
    select
      community.id,
      community.community_tier,
      community.name,
      community.description,
      community.country_code,
      community.school_id,
      community.grade_id,
      community.district_name,
      community.region_name,
      community.subject_id,
      community.icon_name,
      community.members_count,
      community.posts_count,
      community.is_official,
      membership.role as learner_role,
      membership.joined_at,
      true as is_member,
      false as is_pending
    from public.community_memberships membership
    join public.communities community
      on community.id = membership.community_id
    where membership.learner_id = p_learner_id
      and public.community_learner_is_eligible(community.id, p_learner_id)
    order by
      case community.community_tier
        when 'class' then 1
        when 'school' then 2
        when 'district' then 3
        when 'region' then 4
        when 'subject' then 5
        when 'national' then 6
        else 7
      end,
      community.name
  ) community_row;

  return v_result;
end;
$$;

revoke all on function public.get_learner_communities(uuid, text)
  from public, anon, authenticated, service_role;
grant execute on function public.get_learner_communities(uuid, text)
  to anon, authenticated;

drop function if exists public.get_discoverable_communities(uuid, text);
create function public.get_discoverable_communities(
  p_learner_id uuid,
  p_tier text default null,
  p_session_token text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_result jsonb;
begin
  if not public.can_access_social_learner(p_learner_id, p_session_token) then
    raise exception 'Unauthorized to discover communities'
      using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(community_row), '[]'::jsonb)
  into v_result
  from (
    select
      community.id,
      community.community_tier,
      community.name,
      community.description,
      community.country_code,
      community.school_id,
      community.grade_id,
      community.district_name,
      community.region_name,
      community.subject_id,
      community.icon_name,
      community.members_count,
      community.posts_count,
      community.is_official,
      exists (
        select 1
        from public.community_memberships membership
        where membership.community_id = community.id
          and membership.learner_id = p_learner_id
      ) as is_member,
      exists (
        select 1
        from public.community_membership_requests request
        where request.community_id = community.id
          and request.learner_id = p_learner_id
          and request.status = 'pending'
      ) as is_pending
    from public.communities community
    where (p_tier is null or community.community_tier = p_tier)
      and public.community_learner_is_eligible(community.id, p_learner_id)
    order by community.members_count desc, community.name
    limit 50
  ) community_row;

  return v_result;
end;
$$;

revoke all on function public.get_discoverable_communities(uuid, text, text)
  from public, anon, authenticated, service_role;
grant execute on function public.get_discoverable_communities(uuid, text, text)
  to anon, authenticated;

create or replace function public.auto_enroll_learner_communities(p_learner_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_learner public.learners%rowtype;
  v_national_community_id uuid;
  v_school_community_id uuid;
  v_class_community_id uuid;
  v_school_name text;
  v_grade_name text;
begin
  select *
  into v_learner
  from public.learners learner
  where learner.id = p_learner_id
    and learner.status = 'active';

  if not found then
    raise exception 'Learner is unavailable for community enrollment'
      using errcode = '42501';
  end if;

  if auth.uid() is null then
    if coalesce(auth.role(), '') <> 'service_role' then
      raise exception 'Authorized learner creation is required for enrollment'
        using errcode = '42501';
    end if;
  elsif v_learner.created_by_parent_user_id <> auth.uid()
     or not exists (
       select 1
       from public.parent_accounts account
       join public.account_status account_state
         on account_state.user_id = account.user_id
       join public.user_roles role_assignment
         on role_assignment.user_id = account.user_id
       where account.user_id = auth.uid()
         and account_state.status = 'active'
         and role_assignment.role = 'parent'
     ) then
    raise exception 'Only the learner creator may enroll the learner'
      using errcode = '42501';
  end if;

  select community.id
  into v_national_community_id
  from public.communities community
  where community.country_code = v_learner.country_code
    and community.community_tier = 'national'
  limit 1;

  if v_national_community_id is not null then
    insert into public.community_memberships (community_id, learner_id, role)
    values (v_national_community_id, p_learner_id, 'member')
    on conflict (community_id, learner_id) do nothing;
  end if;

  if v_learner.school_id is not null then
    select school.name
    into v_school_name
    from public.schools school
    where school.id = v_learner.school_id
      and school.country_code = v_learner.country_code
      and school.education_system_id = v_learner.education_system_id
      and school.is_enabled;

    if v_school_name is not null then
      insert into public.communities (
        community_tier, name, description, country_code, school_id, icon_name
      )
      values (
        'school',
        v_school_name || ' Community',
        'Official school academic community',
        v_learner.country_code,
        v_learner.school_id,
        'school'
      )
      on conflict do nothing;

      select community.id
      into v_school_community_id
      from public.communities community
      where community.community_tier = 'school'
        and community.school_id = v_learner.school_id;

      if v_school_community_id is not null then
        insert into public.community_memberships (community_id, learner_id, role)
        values (v_school_community_id, p_learner_id, 'member')
        on conflict (community_id, learner_id) do nothing;
      end if;

      select grade.name
      into v_grade_name
      from public.education_grades grade
      where grade.id = v_learner.grade_id
        and grade.education_level_id = v_learner.education_level_id
        and grade.curriculum_id = v_learner.curriculum_id;

      if v_grade_name is not null then
        insert into public.communities (
          community_tier, name, description, country_code,
          school_id, grade_id, icon_name
        )
        values (
          'class',
          v_school_name || ' - ' || v_grade_name,
          'Official classroom study group',
          v_learner.country_code,
          v_learner.school_id,
          v_learner.grade_id,
          'class'
        )
        on conflict do nothing;

        select community.id
        into v_class_community_id
        from public.communities community
        where community.community_tier = 'class'
          and community.school_id = v_learner.school_id
          and community.grade_id = v_learner.grade_id;

        if v_class_community_id is not null then
          insert into public.community_memberships (community_id, learner_id, role)
          values (v_class_community_id, p_learner_id, 'member')
          on conflict (community_id, learner_id) do nothing;
        end if;
      end if;
    end if;
  end if;
end;
$$;

revoke all on function public.auto_enroll_learner_communities(uuid)
  from public, anon, authenticated, service_role;

create or replace function public.trg_learners_auto_enroll_communities()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.auto_enroll_learner_communities(new.id);
  return new;
end;
$$;

revoke all on function public.trg_learners_auto_enroll_communities()
  from public, anon, authenticated, service_role;
revoke all on function public.update_community_member_count()
  from public, anon, authenticated, service_role;
revoke all on function public.provision_community_channels()
  from public, anon, authenticated, service_role;

create or replace function public.join_community(
  p_community_id uuid,
  p_learner_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_community public.communities%rowtype;
  v_learner public.learners%rowtype;
begin
  select *
  into v_community
  from public.communities community
  where community.id = p_community_id
  for update;

  if not found then
    raise exception 'Community not found' using errcode = 'P0002';
  end if;

  select *
  into v_learner
  from public.learners learner
  where learner.id = p_learner_id;

  if not found
     or auth.uid() is null
     or not (
       public.is_authorized_learner_parent(p_learner_id)
       or public.has_role('super_admin')
       or public.has_role('country_admin', v_learner.country_code)
     ) then
    raise exception 'Unauthorized to request community membership'
      using errcode = '42501';
  end if;

  if not public.community_learner_is_eligible(p_community_id, p_learner_id) then
    raise exception 'Learner is not eligible for this community'
      using errcode = '42501';
  end if;

  if exists (
    select 1
    from public.community_memberships membership
    where membership.community_id = p_community_id
      and membership.learner_id = p_learner_id
  ) then
    return true;
  end if;

  insert into public.community_membership_requests (
    community_id, learner_id, requested_by_user_id
  )
  values (p_community_id, p_learner_id, auth.uid())
  on conflict (community_id, learner_id) where status = 'pending'
  do nothing;

  return true;
end;
$$;

revoke all on function public.join_community(uuid, uuid)
  from public, anon, authenticated, service_role;
grant execute on function public.join_community(uuid, uuid) to authenticated;

create or replace function public.leave_community(
  p_community_id uuid,
  p_learner_id uuid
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
  where community.id = p_community_id
  for update;

  if not found then
    return false;
  end if;

  if auth.uid() is null
     or not (
       public.is_authorized_learner_parent(p_learner_id)
       or public.has_role('super_admin')
       or public.has_role('country_admin', v_community.country_code)
     ) then
    raise exception 'Unauthorized to leave community for learner'
      using errcode = '42501';
  end if;

  if v_community.community_tier in ('national', 'school', 'class') then
    raise exception 'Mandatory institutional communities cannot be left'
      using errcode = '23514';
  end if;

  delete from public.community_memberships membership
  where membership.community_id = p_community_id
    and membership.learner_id = p_learner_id;

  return true;
end;
$$;

revoke all on function public.leave_community(uuid, uuid)
  from public, anon, authenticated, service_role;
grant execute on function public.leave_community(uuid, uuid) to authenticated;

create or replace function public.review_community_membership_request(
  p_request_id uuid,
  p_decision text
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_community_id uuid;
  v_community public.communities%rowtype;
  v_request public.community_membership_requests%rowtype;
begin
  if auth.uid() is null
     or p_decision is null
     or p_decision not in ('approve', 'reject') then
    raise exception 'A valid moderator decision is required'
      using errcode = '42501';
  end if;

  select request.community_id
  into v_community_id
  from public.community_membership_requests request
  where request.id = p_request_id;

  if not found then
    raise exception 'Membership request not found' using errcode = 'P0002';
  end if;

  select *
  into v_community
  from public.communities community
  where community.id = v_community_id
  for update;

  if not public.can_manage_community(v_community_id) then
    raise exception 'Unauthorized to review community requests'
      using errcode = '42501';
  end if;

  select *
  into v_request
  from public.community_membership_requests request
  where request.id = p_request_id
  for update;

  if v_request.status <> 'pending' then
    raise exception 'Membership request has already been reviewed'
      using errcode = '23514';
  end if;

  if v_request.requested_by_user_id = auth.uid() then
    raise exception 'Requesters cannot approve their own request'
      using errcode = '42501';
  end if;

  if p_decision = 'approve' then
    if not public.community_learner_is_eligible(
      v_community_id,
      v_request.learner_id
    ) then
      raise exception 'Learner is no longer eligible for this community'
        using errcode = '42501';
    end if;

    insert into public.community_memberships (community_id, learner_id, role)
    values (v_community_id, v_request.learner_id, 'member')
    on conflict (community_id, learner_id) do nothing;
  end if;

  update public.community_membership_requests
  set status = case p_decision when 'approve' then 'approved' else 'rejected' end,
      reviewed_by_user_id = auth.uid(),
      reviewed_at = now()
  where id = p_request_id;

  return true;
end;
$$;

revoke all on function public.review_community_membership_request(uuid, text)
  from public, anon, authenticated, service_role;
grant execute on function public.review_community_membership_request(uuid, text)
  to authenticated;

create or replace function public.remove_community_member(
  p_community_id uuid,
  p_learner_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_member_role text;
begin
  if not public.can_manage_community(p_community_id) then
    raise exception 'Unauthorized to remove community members'
      using errcode = '42501';
  end if;

  select membership.role
  into v_member_role
  from public.community_memberships membership
  where membership.community_id = p_community_id
    and membership.learner_id = p_learner_id
  for update;

  if not found then
    return false;
  end if;

  if v_member_role in ('moderator', 'teacher_admin')
     and not exists (
       select 1
       from public.communities community
       where community.id = p_community_id
         and (
           public.has_role('super_admin')
           or public.has_role('country_admin', community.country_code)
         )
     ) then
    raise exception 'Only country administrators may remove community managers'
      using errcode = '42501';
  end if;

  delete from public.community_memberships membership
  where membership.community_id = p_community_id
    and membership.learner_id = p_learner_id;
  return true;
end;
$$;

revoke all on function public.remove_community_member(uuid, uuid)
  from public, anon, authenticated, service_role;
grant execute on function public.remove_community_member(uuid, uuid)
  to authenticated;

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

revoke all on function public.set_community_member_role(uuid, uuid, text)
  from public, anon, authenticated, service_role;
grant execute on function public.set_community_member_role(uuid, uuid, text)
  to authenticated;

drop function if exists public.get_community_channels(uuid);
create function public.get_community_channels(
  p_community_id uuid,
  p_learner_id uuid,
  p_session_token text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_channels jsonb;
begin
  if not public.can_access_social_learner(p_learner_id, p_session_token)
     or not public.community_learner_is_eligible(p_community_id, p_learner_id)
     or not exists (
       select 1
       from public.community_memberships membership
       where membership.community_id = p_community_id
         and membership.learner_id = p_learner_id
     ) then
    raise exception 'Unauthorized to view community channels'
      using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(channel_row), '[]'::jsonb)
  into v_channels
  from (
    select
      channel.id,
      channel.community_id,
      channel.name,
      channel.channel_type,
      channel.description,
      channel.created_at
    from public.community_channels channel
    where channel.community_id = p_community_id
    order by
      case channel.channel_type
        when 'announcements' then 1
        when 'general' then 2
        when 'q_and_a' then 3
        else 4
      end,
      channel.name
  ) channel_row;

  return v_channels;
end;
$$;

revoke all on function public.get_community_channels(uuid, uuid, text)
  from public, anon, authenticated, service_role;
grant execute on function public.get_community_channels(uuid, uuid, text)
  to anon, authenticated;

create or replace function public.send_channel_message(
  p_channel_id uuid,
  p_author_learner_id uuid,
  p_content text
)
returns public.channel_messages
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_message public.channel_messages%rowtype;
  v_community_id uuid;
begin
  if auth.uid() is null
     or not public.is_authorized_learner_parent(p_author_learner_id) then
    raise exception 'Unauthorized to send a message for this learner'
      using errcode = '42501';
  end if;

  select channel.community_id
  into v_community_id
  from public.community_channels channel
  where channel.id = p_channel_id;

  if not found then
    raise exception 'Channel not found' using errcode = 'P0002';
  end if;

  if not public.community_learner_is_eligible(v_community_id, p_author_learner_id)
     or not exists (
       select 1
       from public.community_memberships membership
       where membership.community_id = v_community_id
         and membership.learner_id = p_author_learner_id
     ) then
    raise exception 'Learner cannot access this channel'
      using errcode = '42501';
  end if;

  if p_content is null or char_length(btrim(p_content)) not between 1 and 1000 then
    raise exception 'Message content is invalid' using errcode = '22023';
  end if;

  insert into public.channel_messages (
    channel_id, author_learner_id, content
  )
  values (
    p_channel_id, p_author_learner_id, btrim(p_content)
  )
  returning * into v_message;

  return v_message;
end;
$$;

revoke all on function public.send_channel_message(uuid, uuid, text)
  from public, anon, authenticated, service_role;
grant execute on function public.send_channel_message(uuid, uuid, text)
  to authenticated;

drop function if exists public.get_channel_messages(uuid, uuid, integer);
create function public.get_channel_messages(
  p_channel_id uuid,
  p_viewer_learner_id uuid,
  p_limit integer default 50,
  p_session_token text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_community_id uuid;
  v_messages jsonb;
begin
  if not public.can_access_social_learner(
    p_viewer_learner_id,
    p_session_token
  ) then
    raise exception 'Unauthorized to view channel messages'
      using errcode = '42501';
  end if;

  select channel.community_id
  into v_community_id
  from public.community_channels channel
  where channel.id = p_channel_id;

  if not found
     or not public.community_learner_is_eligible(
       v_community_id,
       p_viewer_learner_id
     )
     or not exists (
       select 1
       from public.community_memberships membership
       where membership.community_id = v_community_id
         and membership.learner_id = p_viewer_learner_id
     ) then
    raise exception 'Unauthorized to view channel messages'
      using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(message_row), '[]'::jsonb)
  into v_messages
  from (
    select
      message.id,
      message.channel_id,
      case
        when message.author_learner_id = p_viewer_learner_id
          or public.can_view_social_profile_as_learner(
            message.author_learner_id,
            p_viewer_learner_id
          )
        then message.author_learner_id
        else null
      end as author_learner_id,
      case
        when message.author_learner_id = p_viewer_learner_id
          or public.can_view_social_profile_as_learner(
            message.author_learner_id,
            p_viewer_learner_id
          )
        then profile.display_name
        else null
      end as author_display_name,
      case
        when message.author_learner_id = p_viewer_learner_id
          or public.can_view_social_profile_as_learner(
            message.author_learner_id,
            p_viewer_learner_id
          )
        then profile.avatar_preset
        else null
      end as author_avatar_preset,
      (
        message.author_learner_id = p_viewer_learner_id
        or public.can_view_social_profile_as_learner(
          message.author_learner_id,
          p_viewer_learner_id
        )
      ) as author_profile_visible,
      message.content,
      message.created_at
    from public.channel_messages message
    left join public.learner_social_profiles profile
      on profile.learner_id = message.author_learner_id
    where message.channel_id = p_channel_id
      and message.status = 'published'
      and not exists (
        select 1
        from public.learner_blocks block
        where (
          block.blocker_learner_id = p_viewer_learner_id
          and block.blocked_learner_id = message.author_learner_id
        ) or (
          block.blocker_learner_id = message.author_learner_id
          and block.blocked_learner_id = p_viewer_learner_id
        )
      )
    order by message.created_at asc
    limit greatest(1, least(coalesce(p_limit, 50), 100))
  ) message_row;

  return v_messages;
end;
$$;

revoke all on function public.get_channel_messages(uuid, uuid, integer, text)
  from public, anon, authenticated, service_role;
grant execute on function public.get_channel_messages(uuid, uuid, integer, text)
  to anon, authenticated;

commit;
