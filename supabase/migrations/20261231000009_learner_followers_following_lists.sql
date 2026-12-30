-- Secure learner follower/following list RPCs. Reuses learner_follows and
-- applies the same session and profile visibility boundaries as social reads.
begin;

create or replace function public.get_learner_followers(
  p_profile_learner_id uuid, p_viewer_learner_id uuid, p_session_token text default null
) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_result jsonb;
begin
  if not public.can_access_social_learner(p_viewer_learner_id,p_session_token) then
    raise exception 'Unauthorized viewer learner' using errcode='42501';
  end if;
  if not public.can_view_social_profile_as_learner(p_profile_learner_id,p_viewer_learner_id) then
    raise exception 'Profile is not available' using errcode='42501';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object(
    'learner_id',p.learner_id,'display_name',p.display_name,
    'avatar_preset',p.avatar_preset,'account_kind',coalesce(p.account_kind,'learner')
  ) order by f.created_at desc),'[]'::jsonb) into v_result
  from public.learner_follows f
  join public.learner_social_profiles p on p.learner_id=f.follower_learner_id
  where f.target_learner_id=p_profile_learner_id and f.status='active'
    and public.can_view_social_profile_as_learner(f.follower_learner_id,p_viewer_learner_id)
    and not exists (select 1 from public.learner_blocks b where
      (b.blocker_learner_id=p_viewer_learner_id and b.blocked_learner_id=f.follower_learner_id)
      or (b.blocker_learner_id=f.follower_learner_id and b.blocked_learner_id=p_viewer_learner_id));
  return v_result;
end; $$;

create or replace function public.get_learner_following(
  p_profile_learner_id uuid, p_viewer_learner_id uuid, p_session_token text default null
) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_result jsonb;
begin
  if not public.can_access_social_learner(p_viewer_learner_id,p_session_token) then
    raise exception 'Unauthorized viewer learner' using errcode='42501';
  end if;
  if not public.can_view_social_profile_as_learner(p_profile_learner_id,p_viewer_learner_id) then
    raise exception 'Profile is not available' using errcode='42501';
  end if;
  select coalesce(jsonb_agg(x.item order by x.created_at desc),'[]'::jsonb) into v_result
  from (
    select jsonb_build_object('learner_id',p.learner_id,'display_name',p.display_name,
      'avatar_preset',p.avatar_preset,'account_kind',coalesce(p.account_kind,'learner')) item,
      f.created_at
    from public.learner_follows f
    join public.learner_social_profiles p on p.learner_id=f.target_learner_id
    where f.follower_learner_id=p_profile_learner_id and f.status='active'
      and public.can_view_social_profile_as_learner(f.target_learner_id,p_viewer_learner_id)
      and not exists (select 1 from public.learner_blocks b where
        (b.blocker_learner_id=p_viewer_learner_id and b.blocked_learner_id=f.target_learner_id)
        or (b.blocker_learner_id=f.target_learner_id and b.blocked_learner_id=p_viewer_learner_id))
    union all
    select jsonb_build_object('teacher_user_id',p.user_id,'display_name',p.display_name,
      'avatar_preset',p.avatar_preset,'account_kind','teacher') item,
      f.created_at
    from public.learner_follows f
    join public.teacher_social_profiles p on p.user_id=f.target_teacher_user_id
    where f.follower_learner_id=p_profile_learner_id and f.status='active'
      and p.profile_visibility='public'
      and not public.has_active_teacher_social_restriction(p.user_id,'suspended')
      and not exists (
        select 1 from public.learners viewer
        where viewer.id=p_viewer_learner_id
          and viewer.country_code is not null
          and coalesce(
            (select tp.country_code from public.teacher_profiles tp where tp.user_id=p.user_id),
            (select taa.country_code from public.teacher_access_applications taa
              where taa.applicant_user_id=p.user_id and taa.status='approved' limit 1)
          ) is not null
          and viewer.country_code<>coalesce(
            (select tp.country_code from public.teacher_profiles tp where tp.user_id=p.user_id),
            (select taa.country_code from public.teacher_access_applications taa
              where taa.applicant_user_id=p.user_id and taa.status='approved' limit 1)
          )
      )
      and not exists (select 1 from public.teacher_blocks b where
        b.blocker_teacher_user_id=p.user_id and b.blocked_learner_id=p_viewer_learner_id)
  ) x;
  return v_result;
end; $$;

revoke all on function public.get_learner_followers(uuid,uuid,text) from public,anon,authenticated;
revoke all on function public.get_learner_following(uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.get_learner_followers(uuid,uuid,text) to authenticated;
grant execute on function public.get_learner_following(uuid,uuid,text) to authenticated;
commit;
