-- Private profile pictures for learner, teacher and parent accounts.
-- Pictures are served only as short-lived signed URLs after the caller is
-- checked against the owning account and existing social-profile visibility.
begin;

alter table public.learner_social_profiles
  add column avatar_storage_path text;
alter table public.teacher_social_profiles
  add column avatar_storage_path text;
alter table public.profiles
  add column avatar_storage_path text;

create table public.profile_picture_uploads (
  id uuid primary key default gen_random_uuid(),
  owner_kind text not null check (owner_kind in ('learner','teacher','parent')),
  owner_id uuid not null,
  storage_path text not null unique,
  declared_mime text not null check (declared_mime in ('image/jpeg','image/png','image/webp')),
  verified_mime text check (verified_mime in ('image/jpeg','image/png','image/webp')),
  file_size_bytes bigint check (file_size_bytes is null or file_size_bytes between 1 and 5242880),
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index profile_picture_uploads_owner_idx
  on public.profile_picture_uploads(owner_kind, owner_id, created_at desc);
alter table public.profile_picture_uploads enable row level security;
revoke all on public.profile_picture_uploads from public, anon, authenticated;

insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
values ('profile-pictures','profile-pictures',false,5242880,array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public=false,file_size_limit=5242880,
  allowed_mime_types=array['image/jpeg','image/png','image/webp'];

create or replace function public.can_manage_profile_picture(
  p_owner_kind text,p_owner_id uuid,p_session_token text default null
) returns boolean language plpgsql stable security definer set search_path='' as $$
begin
  if p_owner_kind='learner' then
    return public.can_access_social_learner(p_owner_id,p_session_token);
  elsif p_owner_kind='teacher' then
    return p_session_token is null and auth.uid()=p_owner_id
      and exists(select 1 from public.teacher_social_profiles p where p.user_id=p_owner_id);
  elsif p_owner_kind='parent' then
    return p_session_token is null and auth.uid()=p_owner_id
      and exists(select 1 from public.parent_accounts p where p.user_id=p_owner_id);
  end if;
  return false;
end; $$;
revoke all on function public.can_manage_profile_picture(text,uuid,text) from public,anon,authenticated;

create or replace function public.prepare_profile_picture_upload(
  p_owner_kind text,p_owner_id uuid,p_declared_mime text,p_session_token text default null
) returns jsonb language plpgsql security definer set search_path='' as $$
declare v_path text; v_ext text;
begin
  if not public.can_manage_profile_picture(p_owner_kind,p_owner_id,p_session_token) then
    raise exception 'Unauthorized profile picture owner' using errcode='42501';
  end if;
  v_ext:=case p_declared_mime when 'image/jpeg' then 'jpg' when 'image/png' then 'png' when 'image/webp' then 'webp' else null end;
  if v_ext is null then raise exception 'Unsupported profile picture type' using errcode='23514'; end if;
  v_path:=case p_owner_kind when 'learner' then 'learners/' when 'teacher' then 'teachers/' else 'parents/' end
    ||p_owner_id::text||'/'||gen_random_uuid()::text||'.'||v_ext;
  insert into public.profile_picture_uploads(owner_kind,owner_id,storage_path,declared_mime)
  values(p_owner_kind,p_owner_id,v_path,p_declared_mime);
  return jsonb_build_object('storage_path',v_path,'bucket','profile-pictures','max_bytes',5242880);
end; $$;
revoke all on function public.prepare_profile_picture_upload(text,uuid,text,text) from public,anon,authenticated;
grant execute on function public.prepare_profile_picture_upload(text,uuid,text,text) to authenticated,anon;

create or replace function public.can_upload_profile_picture_object(p_storage_path text)
returns boolean language sql stable security definer set search_path='' as $$
  select exists(select 1 from public.profile_picture_uploads u
    where u.storage_path=p_storage_path and u.status='pending');
$$;
revoke all on function public.can_upload_profile_picture_object(text) from public;
grant execute on function public.can_upload_profile_picture_object(text) to authenticated,anon;

create policy "Profile picture upload pending objects"
  on storage.objects for insert to authenticated,anon
  with check(bucket_id='profile-pictures' and public.can_upload_profile_picture_object(name));

create or replace function public.can_verify_profile_picture_upload(
  p_storage_path text,p_session_token text default null
) returns boolean language plpgsql stable security definer set search_path='' as $$
declare v_upload public.profile_picture_uploads%rowtype;
begin
  select * into v_upload from public.profile_picture_uploads where storage_path=p_storage_path and status='pending';
  if not found then return false; end if;
  return public.can_manage_profile_picture(v_upload.owner_kind,v_upload.owner_id,p_session_token);
end; $$;
revoke all on function public.can_verify_profile_picture_upload(text,text) from public,anon,authenticated;
grant execute on function public.can_verify_profile_picture_upload(text,text) to authenticated,anon;

create or replace function public.register_profile_picture_upload(
  p_storage_path text,p_verified_mime text,p_file_size_bytes bigint
) returns boolean language plpgsql security definer set search_path='' as $$
begin
  if auth.role()<>'service_role' then raise exception 'Service role required' using errcode='42501'; end if;
  if p_verified_mime not in ('image/jpeg','image/png','image/webp')
     or p_file_size_bytes is null or p_file_size_bytes<1 or p_file_size_bytes>5242880 then
    raise exception 'Profile picture is not allowed' using errcode='23514';
  end if;
  update public.profile_picture_uploads set verified_mime=p_verified_mime,
    file_size_bytes=p_file_size_bytes,status='approved',updated_at=now()
  where storage_path=p_storage_path and status='pending' and declared_mime=p_verified_mime;
  if not found then raise exception 'Pending profile picture upload not found' using errcode='P0002'; end if;
  return true;
end; $$;
revoke all on function public.register_profile_picture_upload(text,text,bigint) from public,anon,authenticated;
grant execute on function public.register_profile_picture_upload(text,text,bigint) to service_role;

create or replace function public.reject_profile_picture_upload(p_storage_path text)
returns boolean language plpgsql security definer set search_path='' as $$
begin
  if auth.role()<>'service_role' then raise exception 'Service role required' using errcode='42501'; end if;
  update public.profile_picture_uploads set status='rejected',updated_at=now()
  where storage_path=p_storage_path and status='pending';
  return found;
end; $$;
revoke all on function public.reject_profile_picture_upload(text) from public,anon,authenticated;
grant execute on function public.reject_profile_picture_upload(text) to service_role;

create or replace function public.set_profile_picture(
  p_owner_kind text,p_owner_id uuid,p_storage_path text,p_session_token text default null
) returns boolean language plpgsql security definer set search_path='' as $$
begin
  if not public.can_manage_profile_picture(p_owner_kind,p_owner_id,p_session_token) then
    raise exception 'Unauthorized profile picture owner' using errcode='42501';
  end if;
  if p_storage_path is not null and not exists(select 1 from public.profile_picture_uploads u
    where u.owner_kind=p_owner_kind and u.owner_id=p_owner_id and u.storage_path=p_storage_path and u.status='approved') then
    raise exception 'Profile picture is not approved for this account' using errcode='42501';
  end if;
  if p_owner_kind='learner' then
    update public.learner_social_profiles set avatar_storage_path=p_storage_path,updated_at=now() where learner_id=p_owner_id;
  elsif p_owner_kind='teacher' then
    update public.teacher_social_profiles set avatar_storage_path=p_storage_path,updated_at=now() where user_id=p_owner_id;
  elsif p_owner_kind='parent' then
    update public.profiles set avatar_storage_path=p_storage_path,updated_at=now() where id=p_owner_id;
  else
    raise exception 'Invalid profile picture owner kind' using errcode='23514';
  end if;
  if not found then raise exception 'Profile not found' using errcode='P0002'; end if;
  return true;
end; $$;
revoke all on function public.set_profile_picture(text,uuid,text,text) from public,anon,authenticated;
grant execute on function public.set_profile_picture(text,uuid,text,text) to authenticated,anon;

create or replace function public.get_profile_picture_signed_path(
  p_storage_path text,p_viewer_kind text,p_viewer_learner_id uuid default null,p_session_token text default null
) returns text language plpgsql stable security definer set search_path='' as $$
declare v_upload public.profile_picture_uploads%rowtype; v_visible boolean:=false;
  v_viewer_country text; v_author_country text;
begin
  select * into v_upload from public.profile_picture_uploads where storage_path=p_storage_path and status='approved';
  if not found then return null; end if;
  if v_upload.owner_kind='parent' then
    v_visible:=auth.uid()=v_upload.owner_id and p_viewer_kind='parent'
      and exists(select 1 from public.profiles p where p.id=v_upload.owner_id and p.avatar_storage_path=p_storage_path);
  elsif v_upload.owner_kind='teacher' then
    if not exists(select 1 from public.teacher_social_profiles p where p.user_id=v_upload.owner_id and p.avatar_storage_path=p_storage_path) then return null; end if;
    if p_viewer_kind='teacher' then
      if auth.uid()=v_upload.owner_id then
        v_visible:=true;
      elsif public.can_teacher_use_social(auth.uid()) then
        select country_code into v_viewer_country
          from public.teacher_profiles where user_id=auth.uid();
        select coalesce(tp.country_code,taa.country_code) into v_author_country
          from public.teacher_social_profiles p
          left join public.teacher_profiles tp on tp.user_id=p.user_id
          left join lateral (select country_code from public.teacher_access_applications
            where applicant_user_id=p.user_id and status='approved' limit 1) taa on true
          where p.user_id=v_upload.owner_id and p.profile_visibility='public';
        v_visible:=exists(select 1 from public.teacher_social_profiles p
            where p.user_id=v_upload.owner_id and p.profile_visibility='public')
          and not public.has_active_teacher_social_restriction(v_upload.owner_id,'suspended')
          and (v_viewer_country is null or v_author_country is null or v_viewer_country=v_author_country)
          and not exists(select 1 from public.teacher_blocks b where
            (b.blocker_teacher_user_id=v_upload.owner_id and b.blocked_teacher_user_id=auth.uid())
            or (b.blocker_teacher_user_id=auth.uid() and b.blocked_teacher_user_id=v_upload.owner_id));
      end if;
    elsif p_viewer_kind='learner' and p_viewer_learner_id is not null
      and public.can_access_social_learner(p_viewer_learner_id,p_session_token) then
      v_visible:=exists(select 1 from public.teacher_social_profiles p where p.user_id=v_upload.owner_id and p.profile_visibility='public')
        and not public.has_active_teacher_social_restriction(v_upload.owner_id,'suspended')
        and not exists(select 1 from public.learners viewer where viewer.id=p_viewer_learner_id
          and viewer.country_code is not null
          and coalesce((select tp.country_code from public.teacher_profiles tp where tp.user_id=v_upload.owner_id),
            (select taa.country_code from public.teacher_access_applications taa
              where taa.applicant_user_id=v_upload.owner_id and taa.status='approved' limit 1)) is not null
          and viewer.country_code<>coalesce((select tp.country_code from public.teacher_profiles tp where tp.user_id=v_upload.owner_id),
            (select taa.country_code from public.teacher_access_applications taa
              where taa.applicant_user_id=v_upload.owner_id and taa.status='approved' limit 1))
        )
        and not exists(select 1 from public.teacher_blocks b where b.blocker_teacher_user_id=v_upload.owner_id and b.blocked_learner_id=p_viewer_learner_id);
    end if;
  elsif v_upload.owner_kind='learner' then
    if not exists(select 1 from public.learner_social_profiles p where p.learner_id=v_upload.owner_id and p.avatar_storage_path=p_storage_path) then return null; end if;
    if p_viewer_kind='learner' and p_viewer_learner_id is not null
      and public.can_access_social_learner(p_viewer_learner_id,p_session_token) then
      v_visible:=public.can_view_social_profile_as_learner(v_upload.owner_id,p_viewer_learner_id)
        and not public.has_active_restriction(v_upload.owner_id,'suspended')
        and not exists(select 1 from public.learner_blocks b where
          (b.blocker_learner_id=p_viewer_learner_id and b.blocked_learner_id=v_upload.owner_id)
          or (b.blocker_learner_id=v_upload.owner_id and b.blocked_learner_id=p_viewer_learner_id));
    elsif p_viewer_kind='parent' and auth.uid() is not null then
      v_visible:=public.is_authorized_learner_parent(v_upload.owner_id);
    elsif p_viewer_kind='teacher' and public.can_teacher_use_social(auth.uid()) then
      v_visible:=exists(select 1 from public.learner_social_profiles p where p.learner_id=v_upload.owner_id
        and p.avatar_storage_path=p_storage_path and p.profile_visibility='public')
        and not public.has_active_restriction(v_upload.owner_id,'suspended')
        and exists(select 1 from public.learners learner join public.teacher_profiles teacher
          on teacher.user_id=auth.uid() where learner.id=v_upload.owner_id
            and (teacher.country_code is null or learner.country_code=teacher.country_code))
        and not exists(select 1 from public.teacher_blocks b where
          b.blocker_teacher_user_id=auth.uid() and b.blocked_learner_id=v_upload.owner_id);
    end if;
  end if;
  return case when v_visible then p_storage_path else null end;
end; $$;
revoke all on function public.get_profile_picture_signed_path(text,text,uuid,text) from public,anon,authenticated;
grant execute on function public.get_profile_picture_signed_path(text,text,uuid,text) to authenticated,anon;

-- Keep the owner/public learner profile response visibility-gated while
-- exposing only the opaque private path (never a permanent/public URL).
create or replace function public.get_public_learner_social_profile(
  p_target_learner_id uuid,p_viewer_learner_id uuid default null,p_session_token text default null
) returns jsonb language plpgsql security definer set search_path='' as $$
declare v_profile public.learner_social_profiles%rowtype; v_target public.learners%rowtype;
  v_viewer uuid:=p_viewer_learner_id; v_session jsonb;
begin
  if p_session_token is not null then
    if btrim(p_session_token)='' then raise exception 'Invalid learner session' using errcode='42501'; end if;
    v_session:=public.validate_learner_session(p_session_token);
    if coalesce(v_session->>'valid','false')<>'true' then raise exception 'Invalid learner session' using errcode='42501'; end if;
    if v_viewer is not null and v_session->'learner'->>'id'<>v_viewer::text then raise exception 'Viewer does not match learner session' using errcode='42501'; end if;
    v_viewer:=(v_session->'learner'->>'id')::uuid;
  elsif v_viewer is not null and not public.can_access_social_learner(v_viewer) then
    raise exception 'Unauthorized viewer learner' using errcode='42501';
  end if;
  select * into v_profile from public.learner_social_profiles where learner_id=p_target_learner_id;
  if not found then return null; end if;
  select * into v_target from public.learners where id=p_target_learner_id;
  if not found or not public.can_view_social_profile_for_learner(p_target_learner_id,v_viewer) then return null; end if;
  return jsonb_build_object(
    'learner_id',v_profile.learner_id,'display_name',v_profile.display_name,
    'avatar_preset',v_profile.avatar_preset,'avatar_storage_path',v_profile.avatar_storage_path,
    'bio',v_profile.bio,'academic_interests',v_profile.academic_interests,
    'points',case when v_profile.show_achievements then v_profile.points else 0 end,
    'badges_count',case when v_profile.show_achievements then v_profile.badges_count else 0 end,
    'profile_visibility',v_profile.profile_visibility,'allow_follower_requests',v_profile.allow_follower_requests,
    'is_private',false,'is_restricted',false,
    'followers_count',(select count(*)::integer from public.learner_follows f where f.target_learner_id=p_target_learner_id and f.status='active'),
    'following_count',(select count(*)::integer from public.learner_follows f where f.follower_learner_id=p_target_learner_id and f.status='active'),
    'viewer_is_following',coalesce(exists(select 1 from public.learner_follows f where f.follower_learner_id=v_viewer and f.target_learner_id=p_target_learner_id and f.status='active'),false),
    'is_demo',coalesce(v_target.is_demo,false),'account_kind',coalesce(v_profile.account_kind,'learner'));
end; $$;
revoke all on function public.get_public_learner_social_profile(uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.get_public_learner_social_profile(uuid,uuid,text) to anon,authenticated;

create or replace function public.get_my_teacher_social_profile()
returns jsonb language plpgsql volatile security definer set search_path='' as $$
declare v_actor uuid:=(select auth.uid()); v_profile public.teacher_social_profiles%rowtype; v_verified boolean:=false;
begin
  perform public.assert_teacher_social_actor(v_actor);
  select * into v_profile from public.teacher_social_profiles where user_id=v_actor;
  select exists(select 1 from public.teacher_profiles tp where tp.user_id=v_actor and tp.verification_status='verified') into v_verified;
  return jsonb_build_object(
    'user_id',v_profile.user_id,'display_name',v_profile.display_name,
    'avatar_preset',v_profile.avatar_preset,'avatar_storage_path',v_profile.avatar_storage_path,
    'bio',v_profile.bio,'academic_interests',v_profile.academic_interests,
    'points',v_profile.points,'badges_count',v_profile.badges_count,
    'profile_visibility',v_profile.profile_visibility,
    'allow_follower_requests',v_profile.allow_follower_requests,
    'is_verified_teacher',v_verified,'created_at',v_profile.created_at,'updated_at',v_profile.updated_at);
end; $$;
revoke all on function public.get_my_teacher_social_profile() from public,anon;
grant execute on function public.get_my_teacher_social_profile() to authenticated;

create or replace function public.get_learner_followers(
  p_profile_learner_id uuid,p_viewer_learner_id uuid,p_session_token text default null
) returns jsonb language plpgsql stable security definer set search_path='' as $$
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
    'avatar_preset',p.avatar_preset,'avatar_storage_path',p.avatar_storage_path,
    'account_kind',coalesce(p.account_kind,'learner')
  ) order by f.created_at desc),'[]'::jsonb) into v_result
  from public.learner_follows f
  join public.learner_social_profiles p on p.learner_id=f.follower_learner_id
  where f.target_learner_id=p_profile_learner_id and f.status='active'
    and public.can_view_social_profile_as_learner(f.follower_learner_id,p_viewer_learner_id)
    and not exists(select 1 from public.learner_blocks b where
      (b.blocker_learner_id=p_viewer_learner_id and b.blocked_learner_id=f.follower_learner_id)
      or (b.blocker_learner_id=f.follower_learner_id and b.blocked_learner_id=p_viewer_learner_id));
  return v_result;
end; $$;

create or replace function public.get_learner_following(
  p_profile_learner_id uuid,p_viewer_learner_id uuid,p_session_token text default null
) returns jsonb language plpgsql stable security definer set search_path='' as $$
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
      'avatar_preset',p.avatar_preset,'avatar_storage_path',p.avatar_storage_path,
      'account_kind',coalesce(p.account_kind,'learner')) item,f.created_at
    from public.learner_follows f join public.learner_social_profiles p on p.learner_id=f.target_learner_id
    where f.follower_learner_id=p_profile_learner_id and f.status='active'
      and public.can_view_social_profile_as_learner(f.target_learner_id,p_viewer_learner_id)
      and not exists(select 1 from public.learner_blocks b where
        (b.blocker_learner_id=p_viewer_learner_id and b.blocked_learner_id=f.target_learner_id)
        or (b.blocker_learner_id=f.target_learner_id and b.blocked_learner_id=p_viewer_learner_id))
    union all
    select jsonb_build_object('teacher_user_id',p.user_id,'display_name',p.display_name,
      'avatar_preset',p.avatar_preset,'avatar_storage_path',p.avatar_storage_path,
      'account_kind','teacher') item,f.created_at
    from public.learner_follows f join public.teacher_social_profiles p on p.user_id=f.target_teacher_user_id
    where f.follower_learner_id=p_profile_learner_id and f.status='active'
      and p.profile_visibility='public'
      and not public.has_active_teacher_social_restriction(p.user_id,'suspended')
      and not exists(select 1 from public.learners viewer where viewer.id=p_viewer_learner_id
        and viewer.country_code is not null
        and coalesce((select tp.country_code from public.teacher_profiles tp where tp.user_id=p.user_id),
          (select taa.country_code from public.teacher_access_applications taa
            where taa.applicant_user_id=p.user_id and taa.status='approved' limit 1)) is not null
        and viewer.country_code<>coalesce((select tp.country_code from public.teacher_profiles tp where tp.user_id=p.user_id),
          (select taa.country_code from public.teacher_access_applications taa
            where taa.applicant_user_id=p.user_id and taa.status='approved' limit 1)))
      and not exists(select 1 from public.teacher_blocks b where
        b.blocker_teacher_user_id=p.user_id and b.blocked_learner_id=p_viewer_learner_id)
  ) x;
  return v_result;
end; $$;

revoke all on function public.get_learner_followers(uuid,uuid,text) from public,anon,authenticated;
revoke all on function public.get_learner_following(uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.get_learner_followers(uuid,uuid,text) to authenticated;
grant execute on function public.get_learner_following(uuid,uuid,text) to authenticated;

create or replace function public.get_social_author_profile_picture_path(
  p_author_kind text,p_author_id uuid,p_viewer_kind text,
  p_viewer_learner_id uuid default null,p_session_token text default null
) returns text language plpgsql stable security definer set search_path='' as $$
declare v_path text; v_viewer_country text; v_author_country text;
begin
  if p_author_kind is null or p_viewer_kind is null or p_author_id is null then return null; end if;
  if p_author_kind not in ('learner','teacher') then return null; end if;
  if p_viewer_kind='learner' then
    if not public.can_access_social_learner(p_viewer_learner_id,p_session_token) then return null; end if;
    select country_code into v_viewer_country from public.learners where id=p_viewer_learner_id;
  elsif p_viewer_kind='teacher' then
    if not public.can_teacher_use_social(auth.uid()) then return null; end if;
    select country_code into v_viewer_country from public.teacher_profiles where user_id=auth.uid();
  else return null;
  end if;

  if p_author_kind='learner' then
    select p.avatar_storage_path,l.country_code into v_path,v_author_country
    from public.learner_social_profiles p join public.learners l on l.id=p.learner_id
    where p.learner_id=p_author_id;
    if v_path is null or public.has_active_restriction(p_author_id,'suspended') then return null; end if;
    if p_viewer_kind='learner' then
      if not public.can_view_social_profile_as_learner(p_author_id,p_viewer_learner_id)
         or exists(select 1 from public.learner_blocks b where
           (b.blocker_learner_id=p_viewer_learner_id and b.blocked_learner_id=p_author_id)
           or (b.blocker_learner_id=p_author_id and b.blocked_learner_id=p_viewer_learner_id)) then return null; end if;
    else
      if exists(select 1 from public.learner_social_profiles p where p.learner_id=p_author_id and p.profile_visibility<>'public')
         or exists(select 1 from public.teacher_blocks b where b.blocker_teacher_user_id=auth.uid() and b.blocked_learner_id=p_author_id) then return null; end if;
    end if;
  else
    select p.avatar_storage_path,coalesce(tp.country_code,taa.country_code) into v_path,v_author_country
    from public.teacher_social_profiles p
    left join public.teacher_profiles tp on tp.user_id=p.user_id
    left join lateral (select country_code from public.teacher_access_applications where applicant_user_id=p.user_id and status='approved' limit 1) taa on true
    where p.user_id=p_author_id and p.profile_visibility='public';
    if v_path is null or public.has_active_teacher_social_restriction(p_author_id,'suspended') then return null; end if;
    if p_viewer_kind='learner' then
      if exists(select 1 from public.teacher_blocks b where b.blocker_teacher_user_id=p_author_id and b.blocked_learner_id=p_viewer_learner_id) then return null; end if;
    elsif exists(select 1 from public.teacher_blocks b where
      (b.blocker_teacher_user_id=p_author_id and b.blocked_teacher_user_id=auth.uid())
      or (b.blocker_teacher_user_id=auth.uid() and b.blocked_teacher_user_id=p_author_id)) then return null;
    end if;
  end if;
  if v_viewer_country is not null and v_author_country is not null and v_viewer_country<>v_author_country then return null; end if;
  return v_path;
end; $$;
revoke all on function public.get_social_author_profile_picture_path(text,uuid,text,uuid,text) from public;
grant execute on function public.get_social_author_profile_picture_path(text,uuid,text,uuid,text) to authenticated,anon;

comment on column public.learner_social_profiles.avatar_storage_path is 'Approved private profile picture path; access is checked per viewer before signing.';
comment on column public.teacher_social_profiles.avatar_storage_path is 'Approved private profile picture path; access is checked per viewer before signing.';
comment on column public.profiles.avatar_storage_path is 'Approved private parent account picture path; visible to that account only.';
commit;
