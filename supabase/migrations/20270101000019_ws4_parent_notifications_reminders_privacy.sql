-- WS4: Parent Dashboard — Unified Notifications, Study Reminders,
-- Guardian-Only Achievement Privacy, and Academic Detail Summary.

begin;

-- 1. Parent Notifications
create table if not exists public.parent_notifications (
  id uuid primary key default gen_random_uuid(),
  parent_user_id uuid not null references auth.users (id) on delete cascade,
  learner_id uuid references public.learners (id) on delete cascade,
  category text not null default 'system'
    check (category in ('achievement', 'assessment', 'reminder', 'progression', 'system')),
  title text not null check (char_length(btrim(title)) between 1 and 180),
  body text not null check (char_length(btrim(body)) between 1 and 1000),
  metadata jsonb not null default '{}'::jsonb,
  is_read boolean not null default false,
  read_at timestamptz,
  created_at timestamptz not null default now()
);

create index if not exists parent_notifications_parent_idx
  on public.parent_notifications (parent_user_id, is_read, created_at desc);

alter table public.parent_notifications enable row level security;
revoke all on public.parent_notifications from public, anon, authenticated;
grant select on public.parent_notifications to authenticated;

drop policy if exists "Parents read own notifications" on public.parent_notifications;
create policy "Parents read own notifications"
  on public.parent_notifications for select to authenticated
  using (parent_user_id = (select auth.uid()));

create or replace function public.list_parent_notifications(
  p_unread_only boolean default false,
  p_limit integer default 50
)
returns setof public.parent_notifications
language sql
stable
security definer
set search_path = ''
as $$
  select *
  from public.parent_notifications
  where parent_user_id = auth.uid()
    and (not coalesce(p_unread_only, false) or is_read = false)
  order by created_at desc
  limit least(100, greatest(1, coalesce(p_limit, 50)));
$$;

revoke all on function public.list_parent_notifications(boolean, integer) from public, anon;
grant execute on function public.list_parent_notifications(boolean, integer) to authenticated;

create or replace function public.mark_parent_notifications_read(
  p_notification_ids uuid[] default null
)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_updated integer;
begin
  if auth.uid() is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;

  update public.parent_notifications
  set is_read = true,
      read_at = coalesce(read_at, now())
  where parent_user_id = auth.uid()
    and is_read = false
    and (p_notification_ids is null or id = any(p_notification_ids));

  get diagnostics v_updated = row_count;
  return v_updated;
end;
$$;

revoke all on function public.mark_parent_notifications_read(uuid[]) from public, anon;
grant execute on function public.mark_parent_notifications_read(uuid[]) to authenticated;

-- 2. Learner Study Reminders
create table if not exists public.learner_study_reminders (
  id uuid primary key default gen_random_uuid(),
  parent_user_id uuid not null references auth.users (id) on delete cascade,
  learner_id uuid not null references public.learners (id) on delete cascade,
  title text not null check (char_length(btrim(title)) between 2 and 120),
  reminder_time text not null check (reminder_time ~ '^\d{2}:\d{2}$'),
  days_of_week text[] not null default array['mon', 'tue', 'wed', 'thu', 'fri'],
  is_enabled boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists learner_study_reminders_parent_idx
  on public.learner_study_reminders (parent_user_id, learner_id, created_at desc);

alter table public.learner_study_reminders enable row level security;
revoke all on public.learner_study_reminders from public, anon, authenticated;
grant select on public.learner_study_reminders to authenticated;

drop policy if exists "Parents read own study reminders" on public.learner_study_reminders;
create policy "Parents read own study reminders"
  on public.learner_study_reminders for select to authenticated
  using (parent_user_id = (select auth.uid()));

create or replace function public.list_learner_study_reminders(
  p_learner_id uuid default null
)
returns setof public.learner_study_reminders
language sql
stable
security definer
set search_path = ''
as $$
  select *
  from public.learner_study_reminders
  where parent_user_id = auth.uid()
    and (p_learner_id is null or learner_id = p_learner_id)
  order by reminder_time asc, created_at desc;
$$;

revoke all on function public.list_learner_study_reminders(uuid) from public, anon;
grant execute on function public.list_learner_study_reminders(uuid) to authenticated;

create or replace function public.upsert_learner_study_reminder(
  p_learner_id uuid,
  p_title text,
  p_reminder_time text,
  p_days_of_week text[] default array['mon', 'tue', 'wed', 'thu', 'fri'],
  p_is_enabled boolean default true,
  p_reminder_id uuid default null
)
returns public.learner_study_reminders
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_row public.learner_study_reminders;
  v_title text := btrim(coalesce(p_title, ''));
begin
  if auth.uid() is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  if not public.is_authorized_learner_parent(p_learner_id) then
    raise exception 'Authorized parent access is required for this learner' using errcode = '42501';
  end if;
  if char_length(v_title) < 2 then
    raise exception 'Reminder title must be at least 2 characters' using errcode = '22023';
  end if;
  if coalesce(p_reminder_time, '') !~ '^\d{2}:\d{2}$' then
    raise exception 'Reminder time must be HH:MM' using errcode = '22023';
  end if;

  if p_reminder_id is not null then
    update public.learner_study_reminders
    set title = v_title,
        reminder_time = p_reminder_time,
        days_of_week = coalesce(p_days_of_week, array['mon', 'tue', 'wed', 'thu', 'fri']),
        is_enabled = coalesce(p_is_enabled, true),
        updated_at = now()
    where id = p_reminder_id
      and parent_user_id = auth.uid()
      and learner_id = p_learner_id
    returning * into v_row;

    if not found then
      raise exception 'Study reminder not found' using errcode = '22023';
    end if;
    return v_row;
  end if;

  insert into public.learner_study_reminders (
    parent_user_id, learner_id, title, reminder_time, days_of_week, is_enabled
  ) values (
    auth.uid(),
    p_learner_id,
    v_title,
    p_reminder_time,
    coalesce(p_days_of_week, array['mon', 'tue', 'wed', 'thu', 'fri']),
    coalesce(p_is_enabled, true)
  )
  returning * into v_row;

  return v_row;
end;
$$;

revoke all on function public.upsert_learner_study_reminder(uuid, text, text, text[], boolean, uuid) from public, anon;
grant execute on function public.upsert_learner_study_reminder(uuid, text, text, text[], boolean, uuid) to authenticated;

create or replace function public.delete_learner_study_reminder(
  p_reminder_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_deleted integer;
begin
  if auth.uid() is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;

  delete from public.learner_study_reminders
  where id = p_reminder_id
    and parent_user_id = auth.uid();

  get diagnostics v_deleted = row_count;
  return v_deleted > 0;
end;
$$;

revoke all on function public.delete_learner_study_reminder(uuid) from public, anon;
grant execute on function public.delete_learner_study_reminder(uuid) to authenticated;

-- 3. Guardian-Only Achievement Privacy & Score-Free Community Sharing
alter table public.learners
  add column if not exists allow_classmate_achievement_sharing boolean not null default false;

create or replace function public.set_learner_achievement_sharing(
  p_learner_id uuid,
  p_allow boolean
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  if not public.is_authorized_learner_parent(p_learner_id) then
    raise exception 'Authorized parent access is required for this learner' using errcode = '42501';
  end if;

  update public.learners
  set allow_classmate_achievement_sharing = coalesce(p_allow, false),
      updated_at = now()
  where id = p_learner_id;

  return coalesce(p_allow, false);
end;
$$;

revoke all on function public.set_learner_achievement_sharing(uuid, boolean) from public, anon;
grant execute on function public.set_learner_achievement_sharing(uuid, boolean) to authenticated;

create or replace function public.share_achievement_to_community(
  p_learner_id uuid,
  p_achievement_title text,
  p_subject_name text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_learner public.learners;
  v_clean_title text;
  v_post_title text;
  v_post_body text;
  v_post_id uuid;
begin
  if auth.uid() is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  if not public.is_authorized_learner_parent(p_learner_id) then
    raise exception 'Authorized parent access is required for this learner' using errcode = '42501';
  end if;

  select * into v_learner from public.learners where id = p_learner_id;
  if not found then
    raise exception 'Learner not found' using errcode = '22023';
  end if;

  if not coalesce(v_learner.allow_classmate_achievement_sharing, false) then
    raise exception 'Guardian achievement sharing is disabled for this learner' using errcode = '42501';
  end if;

  -- Strip numeric percentages/scores to enforce score-free celebration posts.
  v_clean_title := btrim(regexp_replace(coalesce(p_achievement_title, 'Learning Milestone'), '\d+\s*%', '', 'g'));
  if char_length(v_clean_title) < 4 then
    v_clean_title := 'Learning Milestone';
  end if;

  v_post_title := left('Achievement: ' || v_clean_title, 140);
  v_post_body := left(
    coalesce(nullif(btrim(v_learner.first_name), ''), 'A LearnTZ learner')
    || ' unlocked "' || v_clean_title || '"'
    || case
         when nullif(btrim(coalesce(p_subject_name, '')), '') is not null
           then ' in ' || btrim(p_subject_name)
         else ''
       end
    || '!',
    2000
  );

  insert into public.social_posts (
    author_learner_id,
    post_type,
    title,
    content,
    status
  ) values (
    p_learner_id,
    'discovery',
    v_post_title,
    v_post_body,
    'published'
  )
  returning id into v_post_id;

  return jsonb_build_object(
    'shared', true,
    'post_id', v_post_id,
    'title', v_post_title,
    'content', v_post_body
  );
end;
$$;

revoke all on function public.share_achievement_to_community(uuid, text, text) from public, anon;
grant execute on function public.share_achievement_to_community(uuid, text, text) to authenticated;

-- 4. Parent Learner Academic Details (assessments + pending lessons + privacy flag)
create or replace function public.get_parent_learner_academic_details(
  p_learner_id uuid
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_allow_sharing boolean := false;
  v_assessments jsonb := '[]'::jsonb;
  v_pending_lessons jsonb := '[]'::jsonb;
begin
  if auth.uid() is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  if not public.is_authorized_learner_parent(p_learner_id) then
    raise exception 'Authorized parent access is required for this learner' using errcode = '42501';
  end if;

  select coalesce(allow_classmate_achievement_sharing, false)
  into v_allow_sharing
  from public.learners
  where id = p_learner_id;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'id', a.id,
        'topic_id', a.topic_id,
        'topic_title', t.title,
        'lesson_id', a.lesson_id,
        'score_percent', a.score_percent,
        'total_questions', a.total_questions,
        'correct_count', a.correct_count,
        'passed', a.passed,
        'created_at', a.created_at
      )
      order by a.created_at desc
    ),
    '[]'::jsonb
  )
  into v_assessments
  from (
    select *
    from public.learner_assessment_attempts
    where learner_id = p_learner_id
    order by created_at desc
    limit 10
  ) a
  left join public.topics t on t.id = a.topic_id;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'lesson_id', l.id,
        'lesson_title', l.title,
        'topic_title', t.title,
        'status', lp.status,
        'reading_progress_percent', lp.reading_progress_percent,
        'last_accessed_at', lp.last_accessed_at
      )
      order by lp.last_accessed_at desc
    ),
    '[]'::jsonb
  )
  into v_pending_lessons
  from (
    select *
    from public.learner_progress
    where learner_id = p_learner_id
      and status <> 'completed'
    order by last_accessed_at desc
    limit 10
  ) lp
  join public.lessons l on l.id = lp.lesson_id
  left join public.topics t on t.id = l.topic_id;

  return jsonb_build_object(
    'allow_classmate_achievement_sharing', v_allow_sharing,
    'recent_assessments', v_assessments,
    'pending_lessons', v_pending_lessons
  );
end;
$$;

revoke all on function public.get_parent_learner_academic_details(uuid) from public, anon;
grant execute on function public.get_parent_learner_academic_details(uuid) to authenticated;

commit;
