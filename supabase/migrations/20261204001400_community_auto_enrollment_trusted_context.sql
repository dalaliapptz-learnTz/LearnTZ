begin;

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
    if coalesce(auth.role(), '') <> 'service_role'
       and session_user not in ('postgres', 'supabase_admin') then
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

commit;
