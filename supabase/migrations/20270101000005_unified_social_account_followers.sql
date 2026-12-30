-- ============================================================================
-- LearnTZ — Unified Global Social Account Followers List (Additive Migration)
-- Adds one read-only, paginated RPC for listing public followers across all
-- five social account types: parent, teacher, learner, school, learnea.
--
-- Reuses existing global follow tables ONLY:
--   - public.learner_follows
--   - public.teacher_follows
--   - public.parent_social_follows
--   - public.school_page_followers
--
-- No existing tables, columns, policies, or RPCs are modified or dropped.
--
-- Rollback:
--   DROP FUNCTION IF EXISTS public.get_social_account_followers(text, uuid, integer, integer);
-- ============================================================================

begin;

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
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  if p_target_id is null then
    raise exception 'p_target_id is required' using errcode = '22023';
  end if;

  if v_kind not in ('parent', 'teacher', 'learner', 'school', 'learnea') then
    raise exception 'Unsupported target kind: %', p_target_kind using errcode = '22023';
  end if;

  -- School and LearnEA share public.school_pages / public.school_page_followers
  if v_kind in ('school', 'learnea') then
    select exists (
      select 1
      from public.school_pages sp
      where sp.id = p_target_id
        and sp.publication_status = 'published'
    ) into v_visible;

    if not v_visible then
      return;
    end if;

    return query
    select
      f.follower_user_id as follower_id,
      case
        when tp.user_id is not null then 'teacher'::text
        when pp.user_id is not null then 'parent'::text
        else 'parent'::text
      end as account_kind,
      coalesce(
        nullif(btrim(tsp.display_name), ''),
        nullif(btrim(psp.display_name), ''),
        nullif(btrim(pp.full_name), ''),
        'Member'
      ) as display_name,
      coalesce(nullif(btrim(tsp.avatar_preset), ''), 'owl_scholar') as avatar_preset,
      tsp.avatar_storage_path as avatar_storage_path,
      f.created_at as followed_at
    from public.school_page_followers f
    left join public.teacher_profiles tp on tp.user_id = f.follower_user_id
    left join public.teacher_social_profiles tsp on tsp.user_id = f.follower_user_id
    left join public.parent_social_profiles psp on psp.user_id = f.follower_user_id
    left join public.parent_profiles pp on pp.user_id = f.follower_user_id
    where f.school_page_id = p_target_id
      and coalesce(tsp.profile_visibility, psp.profile_visibility, 'public') <> 'private'
    order by f.created_at desc, f.follower_user_id asc
    limit v_limit
    offset v_offset;
    return;
  end if;

  -- Visibility gate for learner / teacher / parent targets
  if v_kind = 'learner' then
    select exists (
      select 1
      from public.learner_social_profiles lsp
      where lsp.learner_id = p_target_id
        and coalesce(lsp.profile_visibility, 'public') <> 'private'
    ) into v_visible;
  elsif v_kind = 'teacher' then
    select exists (
      select 1
      from public.teacher_social_profiles tsp
      where tsp.user_id = p_target_id
        and coalesce(tsp.profile_visibility, 'public') <> 'private'
    ) into v_visible;
  elsif v_kind = 'parent' then
    select exists (
      select 1
      from public.parent_social_profiles psp
      where psp.user_id = p_target_id
        and coalesce(psp.profile_visibility, 'public') <> 'private'
    ) or exists (
      select 1
      from public.parent_profiles pp
      where pp.user_id = p_target_id
        and not exists (
          select 1 from public.parent_social_profiles psp2
          where psp2.user_id = p_target_id
            and psp2.profile_visibility = 'private'
        )
    ) into v_visible;
  end if;

  if not v_visible then
    return;
  end if;

  return query
  with raw_followers as (
    -- Learner followers
    select
      lf.follower_learner_id as fid,
      'learner'::text as akind,
      coalesce(nullif(btrim(lsp.display_name), ''), 'Learner') as dname,
      coalesce(nullif(btrim(lsp.avatar_preset), ''), 'owl_scholar') as apreset,
      lsp.avatar_storage_path as apath,
      lf.created_at as fat
    from public.learner_follows lf
    join public.learner_social_profiles lsp on lsp.learner_id = lf.follower_learner_id
    where lf.status = 'accepted'
      and coalesce(lsp.profile_visibility, 'public') <> 'private'
      and (
        (v_kind = 'learner' and lf.target_learner_id = p_target_id)
        or (v_kind = 'teacher' and lf.target_teacher_user_id = p_target_id)
        or (v_kind = 'parent' and lf.target_parent_user_id = p_target_id)
      )

    union all

    -- Teacher followers
    select
      tf.follower_teacher_user_id as fid,
      'teacher'::text as akind,
      coalesce(nullif(btrim(tsp.display_name), ''), 'Teacher') as dname,
      coalesce(nullif(btrim(tsp.avatar_preset), ''), 'owl_scholar') as apreset,
      tsp.avatar_storage_path as apath,
      tf.created_at as fat
    from public.teacher_follows tf
    left join public.teacher_social_profiles tsp on tsp.user_id = tf.follower_teacher_user_id
    where tf.status = 'accepted'
      and coalesce(tsp.profile_visibility, 'public') <> 'private'
      and (
        (v_kind = 'learner' and tf.target_learner_id = p_target_id)
        or (v_kind = 'teacher' and tf.target_teacher_user_id = p_target_id)
        or (v_kind = 'parent' and tf.target_parent_user_id = p_target_id)
      )

    union all

    -- Parent followers
    select
      pf.follower_parent_user_id as fid,
      'parent'::text as akind,
      coalesce(
        nullif(btrim(psp.display_name), ''),
        nullif(btrim(pp.full_name), ''),
        'Parent'
      ) as dname,
      'owl_scholar'::text as apreset,
      null::text as apath,
      pf.created_at as fat
    from public.parent_social_follows pf
    left join public.parent_social_profiles psp on psp.user_id = pf.follower_parent_user_id
    left join public.parent_profiles pp on pp.user_id = pf.follower_parent_user_id
    where pf.status = 'accepted'
      and coalesce(psp.profile_visibility, 'public') <> 'private'
      and (
        (v_kind = 'learner' and pf.target_learner_id = p_target_id)
        or (v_kind = 'teacher' and pf.target_teacher_user_id = p_target_id)
        or (v_kind = 'parent' and pf.target_parent_user_id = p_target_id)
      )
  ),
  deduped as (
    select distinct on (rf.akind, rf.fid)
      rf.fid, rf.akind, rf.dname, rf.apreset, rf.apath, rf.fat
    from raw_followers rf
    order by rf.akind asc, rf.fid asc, rf.fat desc
  )
  select d.fid, d.akind, d.dname, d.apreset, d.apath, d.fat
  from deduped d
  order by d.fat desc, d.akind asc, d.fid asc
  limit v_limit
  offset v_offset;
end;
$$;

revoke all on function public.get_social_account_followers(text, uuid, integer, integer) from public, anon;
grant execute on function public.get_social_account_followers(text, uuid, integer, integer) to authenticated;

commit;
