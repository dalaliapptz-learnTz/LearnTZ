-- ============================================================================
-- LearnTZ Batch 1 (Workstreams 1 & 2): School Pages & Global Social Feed Fixes
-- ============================================================================

begin;

-- 1. Fix get_admin_school_page_reports (reason_category, not r.reason)
create or replace function public.get_admin_school_page_reports(
  p_country_code text default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_cc text := nullif(upper(btrim(coalesce(p_country_code, ''))), '');
  v_rows jsonb;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  perform public.assert_admin_mfa_verified();
  if not (public.has_role('super_admin') or (v_cc is not null and public.can_admin_education_country(v_cc))) then
    raise exception 'Administrator authorization required' using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(row_to_json(r) order by r.created_at desc), '[]'::jsonb)
  into v_rows
  from (
    select r.id, r.target_type, r.target_id, r.reason_category as reason, r.details, r.status, r.created_at,
           coalesce(pg.id, pg_post.id) as school_page_id,
           coalesce(pg.display_name, pg_post.display_name) as school_page_name,
           sp.title as post_title,
           s.country_code
    from public.social_moderation_reports r
    left join public.school_pages pg on r.target_type = 'school_page' and pg.id = r.target_id
    left join public.social_posts sp on r.target_type = 'post' and sp.id = r.target_id
    left join public.school_pages pg_post on pg_post.id = sp.school_page_id
    left join public.schools s on s.id = coalesce(pg.school_id, pg_post.school_id)
    where (pg.id is not null or pg_post.id is not null)
      and (v_cc is null or s.country_code = v_cc)
    order by r.created_at desc
    limit 100
  ) r;

  return v_rows;
end;
$$;
revoke all on function public.get_admin_school_page_reports(text) from public, anon;
grant execute on function public.get_admin_school_page_reports(text) to authenticated;

-- 2. Allow reporting School Pages and School Page posts by any authenticated user
alter table public.social_moderation_reports
  alter column reporter_learner_id drop not null;

alter table public.social_moderation_reports
  add column if not exists reporter_user_id uuid references auth.users (id) on delete cascade;

alter table public.social_moderation_reports
  drop constraint if exists social_moderation_reports_target_type_check;

alter table public.social_moderation_reports
  add constraint social_moderation_reports_target_type_check
  check (target_type in ('post', 'comment', 'channel_message', 'learner_profile', 'school_page'));

alter table public.social_moderation_reports
  drop constraint if exists social_moderation_reports_reason_category_check;

alter table public.social_moderation_reports
  add constraint social_moderation_reports_reason_category_check
  check (reason_category in (
    'inappropriate_language',
    'inappropriate_content',
    'contact_sharing',
    'bullying_harassment',
    'non_educational',
    'misinformation',
    'impersonation',
    'spam',
    'safety_concern',
    'other'
  ));

create or replace function public.report_school_content_or_page(
  p_target_type text,
  p_target_id uuid,
  p_reason_category text,
  p_details text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_type text := lower(btrim(coalesce(p_target_type, '')));
  v_reason text := lower(btrim(coalesce(p_reason_category, '')));
  v_details text := nullif(left(btrim(coalesce(p_details, '')), 500), '');
  v_report_id uuid;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if v_type not in ('school_page', 'post') then
    raise exception 'Invalid school report target type' using errcode = '22023';
  end if;
  if v_reason not in (
    'inappropriate_language', 'inappropriate_content', 'contact_sharing',
    'bullying_harassment', 'non_educational', 'misinformation',
    'impersonation', 'spam', 'safety_concern', 'other'
  ) then
    raise exception 'Invalid report reason category' using errcode = '22023';
  end if;

  if v_type = 'school_page' then
    if not exists (select 1 from public.school_pages p where p.id = p_target_id) then
      raise exception 'School page not found' using errcode = 'P0002';
    end if;
  else
    if not exists (select 1 from public.social_posts sp where sp.id = p_target_id and sp.school_page_id is not null) then
      raise exception 'School post not found' using errcode = 'P0002';
    end if;
  end if;

  insert into public.social_moderation_reports (
    reporter_user_id, target_type, target_id, reason_category, details
  )
  values (v_actor, v_type, p_target_id, v_reason, v_details)
  returning id into v_report_id;

  return jsonb_build_object('report_id', v_report_id, 'status', 'pending');
end;
$$;
revoke all on function public.report_school_content_or_page(text, uuid, text, text) from public, anon;
grant execute on function public.report_school_content_or_page(text, uuid, text, text) to authenticated;

-- 3. Allow any active authenticated user (learner, parent, teacher, school) to follow School Pages
create or replace function public.toggle_school_page_follow(p_school_page_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_exists boolean;
begin
  if v_user is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if exists (select 1 from public.account_status s where s.user_id = v_user and s.status <> 'active') then
    raise exception 'Active account required' using errcode = '42501';
  end if;
  if not exists (
    select 1 from public.school_pages p
    where p.id = p_school_page_id
      and p.status = 'active'
      and p.publication_status = 'published'
      and p.moderation_status <> 'suspended'
  ) then
    raise exception 'School page not found' using errcode = '22023';
  end if;

  select exists (
    select 1 from public.school_page_followers f
    where f.school_page_id = p_school_page_id and f.follower_user_id = v_user
  ) into v_exists;

  if v_exists then
    delete from public.school_page_followers
    where school_page_id = p_school_page_id and follower_user_id = v_user;
    return jsonb_build_object('action', 'unfollowed');
  end if;

  insert into public.school_page_followers (school_page_id, follower_user_id)
  values (p_school_page_id, v_user);
  return jsonb_build_object('action', 'followed');
end;
$$;
revoke all on function public.toggle_school_page_follow(uuid) from public, anon;
grant execute on function public.toggle_school_page_follow(uuid) to authenticated;

-- 4. Include verification_status, logo_storage_path, and is_official_platform_page in search_school_pages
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
  is_verified boolean, verification_status text, logo_storage_path text, is_official_platform_page boolean,
  followers_count bigint, total_count bigint
) language sql stable security definer set search_path = '' as $$
  with filtered as (
    select p.id, p.school_id, p.display_name, p.description,
      coalesce(s.country_code, 'TZ') as country_code,
      coalesce(c.display_name, 'East Africa') as country_name,
      p.region, p.district, p.locality, p.school_category, p.education_levels, p.grades,
      p.is_verified, p.verification_status, p.logo_storage_path, p.is_official_platform_page,
      (select count(*) from public.school_page_followers f where f.school_page_id = p.id) followers_count
    from public.school_pages p
    left join public.schools s on s.id = p.school_id
    left join public.countries c on c.country_code = s.country_code
    where p.status = 'active'
      and p.publication_status = 'published'
      and p.moderation_status <> 'suspended'
      and (p.is_official_platform_page or (s.is_enabled and c.is_enabled))
      and (nullif(btrim(coalesce(p_search, '')), '') is null or p.display_name ilike '%' || btrim(p_search) || '%' or coalesce(s.name, '') ilike '%' || btrim(p_search) || '%')
      and (p_country_code is null or s.country_code = upper(p_country_code) or p.is_official_platform_page)
      and (nullif(btrim(coalesce(p_region, '')), '') is null or p.region ilike '%' || btrim(p_region) || '%')
      and (nullif(btrim(coalesce(p_district, '')), '') is null or p.district ilike '%' || btrim(p_district) || '%')
      and (nullif(btrim(coalesce(p_education_level, '')), '') is null or p_education_level = any(p.education_levels))
      and (p_curriculum_id is null or p_curriculum_id = any(p.curriculum_ids))
      and (nullif(btrim(coalesce(p_school_category, '')), '') is null or p.school_category = p_school_category)
  )
  select f.id, f.school_id, f.display_name, f.description, f.country_code, f.country_name,
    f.region, f.district, f.locality, f.school_category, f.education_levels, f.grades,
    f.is_verified, f.verification_status, f.logo_storage_path, f.is_official_platform_page,
    f.followers_count, count(*) over()::bigint
  from filtered f
  order by f.is_official_platform_page desc, f.is_verified desc, f.country_name, f.display_name
  limit greatest(1, least(coalesce(p_page_size, 20), 50))
  offset greatest(coalesce(p_page, 0), 0) * greatest(1, least(coalesce(p_page_size, 20), 50))
$$;
revoke all on function public.search_school_pages(text, text, text, text, text, uuid, text, integer, integer) from public;
grant execute on function public.search_school_pages(text, text, text, text, text, uuid, text, integer, integer) to anon, authenticated;

-- 5. Grant anon EXECUTE on session-token-aware unified comments RPCs for session learners
do $$
declare
  v_sig text;
begin
  for v_sig in
    select p.oid::regprocedure::text
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.proname in (
        'get_comments_v1',
        'get_comment_replies_v1',
        'create_comment_v1',
        'prepare_comment_attachment_upload_v1',
        'edit_comment_v1',
        'delete_comment_v1',
        'toggle_comment_reaction_v1',
        'report_comment_v1'
      )
  loop
    execute format('grant execute on function %s to anon', v_sig);
  end loop;
end $$;

-- 6. Fix get_social_account_followers status filter ('active' and 'accepted')
create or replace function public.get_social_account_followers(
  p_target_kind text,
  p_target_id uuid,
  p_limit integer default 30,
  p_offset integer default 0
)
returns table (
  follower_id uuid,
  account_kind text,
  display_name text,
  avatar_preset text,
  avatar_storage_path text,
  followed_at timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_kind text := lower(btrim(coalesce(p_target_kind, '')));
  v_limit integer := greatest(1, least(100, coalesce(p_limit, 30)));
  v_offset integer := greatest(0, coalesce(p_offset, 0));
  v_visible boolean := false;
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if p_target_id is null or v_kind not in ('parent', 'teacher', 'learner', 'school', 'learnea') then
    return;
  end if;

  if v_kind in ('school', 'learnea') then
    return query
    select
      spf.follower_user_id as follower_id,
      case
        when exists (select 1 from public.teacher_profiles tp where tp.user_id = spf.follower_user_id) then 'teacher'
        when exists (select 1 from public.parent_accounts pa where pa.user_id = spf.follower_user_id) then 'parent'
        else 'learner'
      end::text as account_kind,
      coalesce(
        nullif(btrim(pr.full_name), ''),
        nullif(btrim(tsp.display_name), ''),
        nullif(btrim(psp.display_name), ''),
        'Member'
      ) as display_name,
      coalesce(nullif(btrim(tsp.avatar_preset), ''), 'owl_scholar') as avatar_preset,
      pr.avatar_storage_path,
      spf.created_at as followed_at
    from public.school_page_followers spf
    left join public.profiles pr on pr.id = spf.follower_user_id
    left join public.teacher_social_profiles tsp on tsp.user_id = spf.follower_user_id
    left join public.parent_social_profiles psp on psp.user_id = spf.follower_user_id
    where spf.school_page_id = p_target_id
    order by spf.created_at desc, spf.follower_user_id asc
    limit v_limit
    offset v_offset;
    return;
  end if;

  if v_kind = 'learner' then
    select exists (
      select 1 from public.learner_social_profiles lsp
      where lsp.learner_id = p_target_id and coalesce(lsp.profile_visibility, 'public') <> 'private'
    ) into v_visible;
  elsif v_kind = 'teacher' then
    select exists (
      select 1 from public.teacher_social_profiles tsp
      where tsp.user_id = p_target_id and coalesce(tsp.profile_visibility, 'public') <> 'private'
    ) into v_visible;
  elsif v_kind = 'parent' then
    select exists (
      select 1 from public.parent_social_profiles psp
      where psp.user_id = p_target_id and coalesce(psp.profile_visibility, 'public') <> 'private'
    ) or exists (
      select 1 from public.parent_profiles pp
      where pp.user_id = p_target_id
        and not exists (select 1 from public.parent_social_profiles psp2 where psp2.user_id = p_target_id and psp2.profile_visibility = 'private')
    ) into v_visible;
  end if;

  if not v_visible then
    return;
  end if;

  return query
  with raw_followers as (
    select lf.follower_learner_id as fid, 'learner'::text as akind,
      coalesce(nullif(btrim(lsp.display_name), ''), 'Learner') as dname,
      coalesce(nullif(btrim(lsp.avatar_preset), ''), 'owl_scholar') as apreset,
      lsp.avatar_storage_path as apath, lf.created_at as fat
    from public.learner_follows lf
    join public.learner_social_profiles lsp on lsp.learner_id = lf.follower_learner_id
    where lf.status in ('active', 'accepted')
      and coalesce(lsp.profile_visibility, 'public') <> 'private'
      and ((v_kind = 'learner' and lf.target_learner_id = p_target_id)
        or (v_kind = 'teacher' and lf.target_teacher_user_id = p_target_id)
        or (v_kind = 'parent' and lf.target_parent_user_id = p_target_id))
    union all
    select tf.follower_teacher_user_id as fid, 'teacher'::text as akind,
      coalesce(nullif(btrim(tsp.display_name), ''), 'Teacher') as dname,
      coalesce(nullif(btrim(tsp.avatar_preset), ''), 'owl_scholar') as apreset,
      tsp.avatar_storage_path as apath, tf.created_at as fat
    from public.teacher_follows tf
    left join public.teacher_social_profiles tsp on tsp.user_id = tf.follower_teacher_user_id
    where tf.status in ('active', 'accepted')
      and coalesce(tsp.profile_visibility, 'public') <> 'private'
      and ((v_kind = 'learner' and tf.target_learner_id = p_target_id)
        or (v_kind = 'teacher' and tf.target_teacher_user_id = p_target_id)
        or (v_kind = 'parent' and tf.target_parent_user_id = p_target_id))
    union all
    select pf.follower_parent_user_id as fid, 'parent'::text as akind,
      coalesce(nullif(btrim(psp.display_name), ''), nullif(btrim(pp.full_name), ''), 'Parent') as dname,
      'owl_scholar'::text as apreset, null::text as apath, pf.created_at as fat
    from public.parent_social_follows pf
    left join public.parent_social_profiles psp on psp.user_id = pf.follower_parent_user_id
    left join public.parent_profiles pp on pp.user_id = pf.follower_parent_user_id
    where pf.status in ('active', 'accepted')
      and coalesce(psp.profile_visibility, 'public') <> 'private'
      and ((v_kind = 'learner' and pf.target_learner_id = p_target_id)
        or (v_kind = 'teacher' and pf.target_teacher_user_id = p_target_id)
        or (v_kind = 'parent' and pf.target_parent_user_id = p_target_id))
  ),
  deduped as (
    select distinct on (rf.akind, rf.fid) rf.fid, rf.akind, rf.dname, rf.apreset, rf.apath, rf.fat
    from raw_followers rf
    order by rf.akind asc, rf.fid asc, rf.fat desc
  )
  select d.fid, d.akind, d.dname, d.apreset, d.apath, d.fat
  from deduped d
  order by d.fat desc, d.akind asc, d.fid asc
  limit v_limit offset v_offset;
end;
$$;

-- 7. Support p_scope ('trending_posts' | 'shorts') in get_parent_social_feed
drop function if exists public.get_parent_social_feed(integer, timestamptz, uuid);

create or replace function public.get_parent_social_feed(
  p_limit integer default 20,
  p_cursor_created_at timestamptz default null,
  p_cursor_id uuid default null,
  p_scope text default 'trending_posts'
) returns jsonb language plpgsql security definer set search_path='' as $$
declare
  v_parent uuid := auth.uid();
  v_limit integer := greatest(1, least(coalesce(p_limit, 20), 50));
  v_scope text := lower(btrim(coalesce(p_scope, 'trending_posts')));
  v_posts jsonb; v_more boolean; v_next_at timestamptz; v_next_id uuid;
begin
  if not public.can_parent_use_social(v_parent) then
    raise exception 'Parent account required' using errcode = '42501';
  end if;
  if (p_cursor_created_at is null) <> (p_cursor_id is null) then
    raise exception 'Invalid feed cursor' using errcode = '23514';
  end if;

  with page as (
    select post.id, post.author_learner_id, post.author_teacher_user_id, post.author_parent_user_id,
      post.school_page_id,
      case
        when post.school_page_id is not null then sp.display_name
        when post.author_parent_user_id is not null then pp.display_name
        when post.author_teacher_user_id is not null then tp.display_name
        else lp.display_name
      end author_display_name,
      case
        when post.school_page_id is not null and sp.is_official_platform_page then 'learnea'
        when post.school_page_id is not null then 'school'
        when post.author_parent_user_id is not null then 'parent'
        when post.author_teacher_user_id is not null then 'teacher'
        else coalesce(lp.account_kind, 'learner')
      end author_kind,
      case
        when post.school_page_id is not null then sp.logo_storage_path
        when post.author_parent_user_id is not null then (select pr.avatar_storage_path from public.profiles pr where pr.id = post.author_parent_user_id)
        else null
      end author_avatar_storage_path,
      case
        when post.school_page_id is not null then 'school'
        when post.author_parent_user_id is not null then 'owl_scholar'
        when post.author_teacher_user_id is not null then tp.avatar_preset
        else lp.avatar_preset
      end author_avatar_preset,
      post.community_id, post.post_type, post.title, post.content, post.tags, post.visibility,
      post.likes_count, post.comments_count, post.bookmarks_count, post.shares_count,
      post.created_at, coalesce(post.published_at, post.created_at) as published_at,
      post.subject_id, subject.name subject_name,
      case
        when post.school_page_id is not null then sp.is_verified
        else coalesce(tu.verification_status = 'verified', false)
      end author_is_verified,
      case
        when post.school_page_id is not null then
          (select count(*)::integer from public.school_page_followers f where f.school_page_id = post.school_page_id)
        when post.author_parent_user_id is not null then
          (select count(*)::integer from public.parent_social_follows f where f.target_parent_user_id = post.author_parent_user_id and f.status = 'active')
        when post.author_teacher_user_id is not null then
          (select count(*)::integer from public.learner_follows f where f.target_teacher_user_id = post.author_teacher_user_id and f.status = 'active') +
          (select count(*)::integer from public.teacher_follows f where f.target_teacher_user_id = post.author_teacher_user_id and f.status = 'active') +
          (select count(*)::integer from public.parent_social_follows f where f.target_teacher_user_id = post.author_teacher_user_id and f.status = 'active')
        else
          (select count(*)::integer from public.learner_follows f where f.target_learner_id = post.author_learner_id and f.status = 'active') +
          (select count(*)::integer from public.parent_social_follows f where f.target_learner_id = post.author_learner_id and f.status = 'active')
      end author_followers_count,
      exists(select 1 from public.social_post_reactions r where r.post_id = post.id and r.parent_user_id = v_parent) viewer_has_reacted,
      (select r.reaction_type from public.social_post_reactions r where r.post_id = post.id and r.parent_user_id = v_parent order by r.created_at desc limit 1) viewer_reaction_type,
      exists(select 1 from public.social_post_shares s where s.post_id = post.id and s.parent_user_id = v_parent) viewer_has_shared,
      case
        when post.school_page_id is not null then
          exists(select 1 from public.school_page_followers f where f.school_page_id = post.school_page_id and f.follower_user_id = v_parent)
        else
          exists(select 1 from public.parent_social_follows f where f.follower_parent_user_id = v_parent
            and f.status = 'active' and ((post.author_parent_user_id is not null and f.target_parent_user_id = post.author_parent_user_id)
              or (post.author_teacher_user_id is not null and f.target_teacher_user_id = post.author_teacher_user_id)
              or (post.author_learner_id is not null and f.target_learner_id = post.author_learner_id)))
      end viewer_is_following_author,
      (select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'storage_path', m.storage_path,
        'media_kind', coalesce(m.media_kind, 'image'), 'verified_mime', m.verified_mime,
        'duration_seconds', m.duration_seconds, 'width', m.width, 'height', m.height,
        'thumbnail_storage_path', m.thumbnail_storage_path) order by m.created_at), '[]'::jsonb)
        from public.social_post_media m where m.post_id = post.id and m.status = 'approved') media,
      (select coalesce(jsonb_agg(m.storage_path order by m.created_at), '[]'::jsonb)
        from public.social_post_media m where m.post_id = post.id and m.status = 'approved') media_paths
    from public.social_posts post
    left join public.school_pages sp on sp.id = post.school_page_id
    left join public.parent_social_profiles pp on pp.user_id = post.author_parent_user_id
    left join public.teacher_social_profiles tp on tp.user_id = post.author_teacher_user_id
    left join public.teacher_profiles tu on tu.user_id = post.author_teacher_user_id
    left join public.learner_social_profiles lp on lp.learner_id = post.author_learner_id
    left join public.learners learner on learner.id = post.author_learner_id
    left join public.subjects subject on subject.id = post.subject_id
    where post.status = 'published' and post.community_id is null
      and (p_cursor_created_at is null or (coalesce(post.published_at, post.created_at), post.id) < (p_cursor_created_at, p_cursor_id))
      and (
        v_scope <> 'shorts'
        or exists (
          select 1 from public.social_post_media vm
          where vm.post_id = post.id
            and vm.status = 'approved'
            and coalesce(vm.media_kind, 'image') = 'video'
            and vm.duration_seconds is not null
            and vm.duration_seconds > 0
            and vm.duration_seconds <= 60
        )
      )
      and (
        (post.school_page_id is not null and sp.publication_status = 'published' and sp.moderation_status <> 'suspended')
        or (post.author_parent_user_id = v_parent)
        or (post.author_parent_user_id is not null and post.visibility = 'public' and pp.profile_visibility = 'public'
          and not exists(select 1 from public.account_status s where s.user_id = post.author_parent_user_id and s.status <> 'active'))
        or (post.author_teacher_user_id is not null and tp.profile_visibility = 'public'
          and not public.has_active_teacher_social_restriction(post.author_teacher_user_id, 'suspended'))
        or (post.author_learner_id is not null and lp.profile_visibility = 'public' and learner.status = 'active'
          and not public.has_active_restriction(post.author_learner_id, 'suspended'))
      )
      and (post.author_parent_user_id is null or post.visibility = 'public' or post.author_parent_user_id = v_parent)
    order by coalesce(post.published_at, post.created_at) desc, post.id desc limit v_limit + 1
  ), windowed as (select page.*, count(*) over() total_rows, row_number() over(order by published_at desc, id desc) rn from page),
  trimmed as (select * from windowed where rn <= v_limit)
  select coalesce(jsonb_agg((to_jsonb(t) - 'total_rows' - 'rn') order by t.published_at desc, t.id desc), '[]'::jsonb),
    coalesce(max(t.total_rows), 0) > v_limit,
    (select published_at from trimmed order by published_at desc, id desc offset greatest(v_limit - 1, 0) limit 1),
    (select id from trimmed order by published_at desc, id desc offset greatest(v_limit - 1, 0) limit 1)
  into v_posts, v_more, v_next_at, v_next_id from trimmed t;

  return jsonb_build_object(
    'posts', v_posts,
    'has_more', v_more,
    'next_cursor_created_at', case when v_more then v_next_at end,
    'next_cursor_id', case when v_more then v_next_id end
  );
end; $$;
revoke all on function public.get_parent_social_feed(integer, timestamptz, uuid, text) from public, anon;
grant execute on function public.get_parent_social_feed(integer, timestamptz, uuid, text) to authenticated;

commit;
