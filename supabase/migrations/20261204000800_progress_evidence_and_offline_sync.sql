begin;

alter table public.learner_progress
  add column completion_source text
    check (completion_source in ('parent', 'learner', 'offline', 'quiz', 'legacy')),
  add column completion_verification text
    check (completion_verification in (
      'self_declared',
      'activity_verified',
      'assessment_verified',
      'legacy'
    )),
  add column completion_declared_at timestamptz,
  add column completion_device_id uuid
    references public.learner_devices (id) on delete set null,
  add column last_source_device_id uuid
    references public.learner_devices (id) on delete set null,
  add column last_client_recorded_at timestamptz;

update public.learner_progress
set completion_source = 'legacy',
    completion_verification = 'legacy',
    completion_declared_at = completed_at
where status = 'completed';

alter table public.learner_progress
  add constraint learner_progress_completion_evidence_check
  check (
    status <> 'completed'
    or (completion_source is not null and completion_verification is not null)
  );

create table public.learner_progress_history (
  id uuid primary key default gen_random_uuid(),
  learner_id uuid not null references public.learners (id) on delete cascade,
  lesson_id uuid not null references public.lessons (id) on delete cascade,
  event_type text not null
    check (event_type in ('reading_progress', 'lesson_completed', 'quiz_submission')),
  status text not null
    check (status in ('not_started', 'in_progress', 'completed')),
  reading_progress_percent integer not null
    check (reading_progress_percent between 0 and 100),
  best_quiz_score_percent integer
    check (best_quiz_score_percent is null or best_quiz_score_percent between 0 and 100),
  completion_source text
    check (completion_source is null or completion_source in ('parent', 'learner', 'offline', 'quiz', 'legacy')),
  completion_verification text
    check (
      completion_verification is null
      or completion_verification in ('self_declared', 'activity_verified', 'assessment_verified', 'legacy')
    ),
  completion_declared_at timestamptz,
  source_device_id uuid references public.learner_devices (id) on delete set null,
  client_recorded_at timestamptz,
  recorded_at timestamptz not null default now()
);

create index learner_progress_history_lookup_idx
  on public.learner_progress_history (learner_id, lesson_id, recorded_at desc);

alter table public.learner_progress_history enable row level security;
revoke all on public.learner_progress_history from public, anon, authenticated;
grant select on public.learner_progress_history to authenticated;

create policy "Parents read their learner progress history"
  on public.learner_progress_history for select to authenticated
  using (
    public.is_authorized_learner_parent(learner_id)
    or exists (
      select 1
      from public.learners l
      where l.id = learner_progress_history.learner_id
        and l.created_by_parent_user_id = auth.uid()
    )
    or public.has_role('super_admin')
  );

create or replace function public.is_learner_lesson_in_scope(
  p_learner_id uuid,
  p_lesson_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.learners learner
    join public.lessons lesson on lesson.id = p_lesson_id
    join public.topics topic on topic.id = lesson.topic_id
    join public.subjects subject on subject.id = topic.subject_id
    where learner.id = p_learner_id
      and subject.country_code = learner.country_code
      and subject.curriculum_id = learner.curriculum_id
      and subject.education_level_id = learner.education_level_id
      and (subject.grade_id is null or subject.grade_id = learner.grade_id)
  );
$$;

revoke all on function public.is_learner_lesson_in_scope(uuid, uuid) from public, anon;
grant execute on function public.is_learner_lesson_in_scope(uuid, uuid) to authenticated;

create or replace function public.learner_progress_set_evidence()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_pass_score integer;
begin
  if new.status = 'completed' and new.best_quiz_score_percent is not null then
    select q.pass_score_percent into v_pass_score
    from public.quizzes q
    where q.lesson_id = new.lesson_id and q.is_published;

    if v_pass_score is not null and new.best_quiz_score_percent >= v_pass_score then
      new.completion_source := 'quiz';
      new.completion_verification := 'assessment_verified';
      new.completion_declared_at := coalesce(new.completion_declared_at, now());
    end if;
  end if;

  if new.status = 'completed' and new.completion_verification is null then
    new.completion_source := coalesce(new.completion_source, 'legacy');
    new.completion_verification := 'self_declared';
    new.completion_declared_at := coalesce(new.completion_declared_at, new.completed_at, now());
  end if;

  return new;
end;
$$;

drop trigger if exists learner_progress_set_evidence on public.learner_progress;
create trigger learner_progress_set_evidence
  before insert or update on public.learner_progress
  for each row execute function public.learner_progress_set_evidence();
revoke all on function public.learner_progress_set_evidence()
  from public, anon, authenticated;

create or replace function public.record_learner_progress_history()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_event_type text;
begin
  if tg_op = 'UPDATE'
     and new.status is not distinct from old.status
     and new.reading_progress_percent is not distinct from old.reading_progress_percent
     and new.best_quiz_score_percent is not distinct from old.best_quiz_score_percent
     and new.attempts_count is not distinct from old.attempts_count
     and new.completion_verification is not distinct from old.completion_verification then
    return new;
  end if;

  if tg_op = 'UPDATE'
     and (
       new.best_quiz_score_percent is distinct from old.best_quiz_score_percent
       or new.attempts_count is distinct from old.attempts_count
     ) then
    v_event_type := 'quiz_submission';
  elsif new.status = 'completed'
     and (tg_op = 'INSERT' or old.status is distinct from 'completed') then
    v_event_type := 'lesson_completed';
  else
    v_event_type := 'reading_progress';
  end if;

  insert into public.learner_progress_history (
    learner_id, lesson_id, event_type, status, reading_progress_percent,
    best_quiz_score_percent, completion_source, completion_verification,
    completion_declared_at, source_device_id, client_recorded_at
  ) values (
    new.learner_id, new.lesson_id, v_event_type, new.status,
    new.reading_progress_percent, new.best_quiz_score_percent,
    new.completion_source, new.completion_verification,
    new.completion_declared_at, new.last_source_device_id,
    new.last_client_recorded_at
  );

  return new;
end;
$$;

drop trigger if exists learner_progress_record_history on public.learner_progress;
create trigger learner_progress_record_history
  after insert or update on public.learner_progress
  for each row execute function public.record_learner_progress_history();
revoke all on function public.record_learner_progress_history()
  from public, anon, authenticated;

create or replace function public.apply_learner_lesson_progress(
  p_learner_id uuid,
  p_lesson_id uuid,
  p_reading_progress_percent integer,
  p_mark_completed boolean,
  p_completion_source text,
  p_client_recorded_at timestamptz,
  p_source_device_id uuid
)
returns public.learner_progress
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_progress public.learner_progress;
  v_reading_percent integer := least(
    100,
    greatest(0, coalesce(p_reading_progress_percent, 0))
  );
  v_status text;
begin
  v_status := case
    when coalesce(p_mark_completed, false) then 'completed'
    when v_reading_percent > 0 then 'in_progress'
    else 'not_started'
  end;

  insert into public.learner_progress (
    learner_id, lesson_id, status, reading_progress_percent,
    completed_at, last_accessed_at, completion_source,
    completion_verification, completion_declared_at,
    completion_device_id, last_source_device_id, last_client_recorded_at
  ) values (
    p_learner_id, p_lesson_id, v_status,
    case when p_mark_completed then 100 else v_reading_percent end,
    case when p_mark_completed then now() else null end,
    now(),
    case when p_mark_completed then p_completion_source else null end,
    case when p_mark_completed then 'self_declared' else null end,
    case when p_mark_completed then p_client_recorded_at else null end,
    case when p_mark_completed then p_source_device_id else null end,
    p_source_device_id,
    p_client_recorded_at
  )
  on conflict (learner_id, lesson_id) do update
  set reading_progress_percent = greatest(
        public.learner_progress.reading_progress_percent,
        excluded.reading_progress_percent
      ),
      status = case
        when public.learner_progress.status = 'completed'
          or excluded.status = 'completed' then 'completed'
        when greatest(
          public.learner_progress.reading_progress_percent,
          excluded.reading_progress_percent
        ) > 0 then 'in_progress'
        else 'not_started'
      end,
      completed_at = coalesce(
        public.learner_progress.completed_at,
        excluded.completed_at
      ),
      completion_source = case
        when public.learner_progress.status = 'completed'
          then public.learner_progress.completion_source
        else excluded.completion_source
      end,
      completion_verification = case
        when public.learner_progress.status = 'completed'
          then public.learner_progress.completion_verification
        else excluded.completion_verification
      end,
      completion_declared_at = case
        when public.learner_progress.status = 'completed'
          then public.learner_progress.completion_declared_at
        else excluded.completion_declared_at
      end,
      completion_device_id = case
        when public.learner_progress.status = 'completed'
          then public.learner_progress.completion_device_id
        else excluded.completion_device_id
      end,
      last_source_device_id = excluded.last_source_device_id,
      last_client_recorded_at = excluded.last_client_recorded_at,
      last_accessed_at = now()
  returning * into v_progress;

  return v_progress;
end;
$$;

revoke all on function public.apply_learner_lesson_progress(
  uuid, uuid, integer, boolean, text, timestamptz, uuid
) from public, anon, authenticated;

drop function public.upsert_learner_lesson_progress(uuid, uuid, integer, boolean);
create function public.upsert_learner_lesson_progress(
  p_learner_id uuid,
  p_lesson_id uuid,
  p_reading_progress_percent integer,
  p_mark_completed boolean default false
)
returns public.learner_progress
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  if not public.is_authorized_learner_access(p_learner_id) then
    raise exception 'Authorized parent access is required for this learner'
      using errcode = '42501';
  end if;
  if not public.can_access_learning_lesson(p_lesson_id)
     or not public.is_learner_lesson_in_scope(p_learner_id, p_lesson_id) then
    raise exception 'Lesson is unavailable for this learner'
      using errcode = '42501';
  end if;

  return public.apply_learner_lesson_progress(
    p_learner_id,
    p_lesson_id,
    p_reading_progress_percent,
    p_mark_completed,
    'parent',
    now(),
    null
  );
end;
$$;

grant execute on function public.upsert_learner_lesson_progress(uuid, uuid, integer, boolean)
  to authenticated;

create or replace function public.get_learner_learning_summary(p_learner_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_learner public.learners;
  v_total_lessons integer := 0;
  v_completed_lessons integer := 0;
  v_in_progress_lessons integer := 0;
  v_average_score numeric := 0;
  v_total_topics integer := 0;
  v_mastered_topics integer := 0;
  v_proficient_topics integer := 0;
  v_in_progress_topics integer := 0;
  v_mastery_percent integer := 0;
  v_has_subscription boolean := false;
begin
  if auth.uid() is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  if not public.is_authorized_learner_access(p_learner_id) then
    raise exception 'Authorized parent access is required for this learner'
      using errcode = '42501';
  end if;

  select * into v_learner
  from public.learners
  where id = p_learner_id;
  if not found then
    raise exception 'Learner not found' using errcode = '22023';
  end if;

  select count(*)::integer
  into v_total_lessons
  from public.lessons lesson
  join public.topics topic on topic.id = lesson.topic_id
  join public.subjects subject on subject.id = topic.subject_id
  where lesson.is_published
    and lesson.status = 'published'
    and topic.is_published
    and subject.is_published
    and subject.country_code = v_learner.country_code
    and subject.curriculum_id = v_learner.curriculum_id
    and subject.education_level_id = v_learner.education_level_id
    and (subject.grade_id is null or subject.grade_id = v_learner.grade_id);

  select
    count(*) filter (where progress.status = 'completed')::integer,
    count(*) filter (where progress.status = 'in_progress')::integer,
    coalesce(avg(progress.best_quiz_score_percent)
      filter (where progress.best_quiz_score_percent is not null), 0)
  into v_completed_lessons, v_in_progress_lessons, v_average_score
  from public.learner_progress progress
  join public.lessons lesson on lesson.id = progress.lesson_id
  join public.topics topic on topic.id = lesson.topic_id
  join public.subjects subject on subject.id = topic.subject_id
  where progress.learner_id = p_learner_id
    and lesson.is_published
    and lesson.status = 'published'
    and topic.is_published
    and subject.is_published
    and subject.country_code = v_learner.country_code
    and subject.curriculum_id = v_learner.curriculum_id
    and subject.education_level_id = v_learner.education_level_id
    and (subject.grade_id is null or subject.grade_id = v_learner.grade_id);

  select
    count(topic.id)::integer,
    count(*) filter (where mastery.mastery_status = 'mastered')::integer,
    count(*) filter (where mastery.mastery_status = 'proficient')::integer,
    count(*) filter (where mastery.mastery_status = 'in_progress')::integer
  into v_total_topics, v_mastered_topics, v_proficient_topics, v_in_progress_topics
  from public.topics topic
  join public.subjects subject on subject.id = topic.subject_id
  left join public.learner_topic_mastery mastery
    on mastery.topic_id = topic.id
   and mastery.learner_id = p_learner_id
  where topic.is_published
    and subject.is_published
    and subject.country_code = v_learner.country_code
    and subject.curriculum_id = v_learner.curriculum_id
    and subject.education_level_id = v_learner.education_level_id
    and (subject.grade_id is null or subject.grade_id = v_learner.grade_id);

  if v_total_topics > 0 then
    v_mastery_percent := least(100, greatest(0, round(
      (
        v_mastered_topics::numeric
        + v_proficient_topics * 0.7
        + v_in_progress_topics * 0.3
      ) / v_total_topics * 100
    )::integer));
  end if;

  v_has_subscription := public.has_active_parent_subscription(auth.uid());
  return jsonb_build_object(
    'learner_id', p_learner_id,
    'total_lessons', v_total_lessons,
    'completed_lessons', v_completed_lessons,
    'in_progress_lessons', v_in_progress_lessons,
    'average_quiz_score_percent', round(v_average_score)::integer,
    'mastery_percent', v_mastery_percent,
    'has_active_subscription', v_has_subscription
  );
end;
$$;

revoke all on function public.get_learner_learning_summary(uuid) from public, anon;
grant execute on function public.get_learner_learning_summary(uuid) to authenticated;

create or replace function public.upsert_learner_lesson_progress_for_session(
  p_learner_id uuid,
  p_lesson_id uuid,
  p_reading_progress_percent integer,
  p_mark_completed boolean,
  p_session_token text
)
returns public.learner_progress
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_device_id uuid;
begin
  if not public.is_active_learner_session_for(p_learner_id, p_session_token) then
    raise exception 'Invalid or expired learner session' using errcode = '42501';
  end if;
  if not public.can_access_learning_lesson_for_learner(
    p_lesson_id, p_learner_id, p_session_token
  ) or not public.is_learner_lesson_in_scope(p_learner_id, p_lesson_id) then
    raise exception 'Lesson is unavailable for this learner'
      using errcode = '42501';
  end if;

  select device_id into v_device_id
  from public.learner_sessions
  where learner_id = p_learner_id
    and session_token_hash = public.hash_learner_secret('session_salt', p_session_token)
    and session_status = 'active';

  return public.apply_learner_lesson_progress(
    p_learner_id,
    p_lesson_id,
    p_reading_progress_percent,
    p_mark_completed,
    'learner',
    now(),
    v_device_id
  );
end;
$$;

revoke all on function public.upsert_learner_lesson_progress_for_session(
  uuid, uuid, integer, boolean, text
) from public, authenticated;
grant execute on function public.upsert_learner_lesson_progress_for_session(
  uuid, uuid, integer, boolean, text
) to anon, authenticated;

alter table public.learner_sync_events
  drop constraint if exists learner_sync_events_client_event_id_key;
alter table public.learner_sync_events
  add constraint learner_sync_events_learner_event_unique
  unique (learner_id, client_event_id);
alter table public.learner_sync_events
  add column source_device_id uuid
    references public.learner_devices (id) on delete set null;
alter table public.learner_sync_events
  alter column processed_at drop default,
  alter column processed_at drop not null;

revoke insert on public.learner_sync_events from authenticated;
drop policy if exists "Parents insert own learner sync events"
  on public.learner_sync_events;

drop function public.sync_learner_offline_activity(uuid, jsonb);
create function public.sync_learner_offline_activity(
  p_learner_id uuid,
  p_events jsonb,
  p_session_token text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_event record;
  v_processed_count integer := 0;
  v_duplicate_count integer := 0;
  v_client_event_id uuid;
  v_event_type text;
  v_payload jsonb;
  v_recorded_at timestamptz;
  v_lesson_id uuid;
  v_topic_id uuid;
  v_quiz_id uuid;
  v_reading_percent integer;
  v_selected_indices integer[];
  v_event_row_id uuid;
  v_device_id uuid;
begin
  if not public.is_authorized_learner_access(p_learner_id, p_session_token) then
    raise exception 'Authorized learner access is required' using errcode = '42501';
  end if;
  if p_events is null or jsonb_typeof(p_events) <> 'array'
     or jsonb_array_length(p_events) > 100 then
    raise exception 'Events must be a JSON array containing at most 100 items'
      using errcode = '22023';
  end if;

  if p_session_token is not null then
    select device_id into v_device_id
    from public.learner_sessions
    where learner_id = p_learner_id
      and session_token_hash = public.hash_learner_secret('session_salt', p_session_token)
      and session_status = 'active'
      and expires_at > now();
  end if;

  for v_event in
    select * from jsonb_to_recordset(p_events) as item(
      client_event_id uuid,
      event_type text,
      payload jsonb,
      client_recorded_at timestamptz
    )
  loop
    v_client_event_id := v_event.client_event_id;
    v_event_type := v_event.event_type;
    v_payload := coalesce(v_event.payload, '{}'::jsonb);
    v_recorded_at := coalesce(v_event.client_recorded_at, now());

    if v_client_event_id is null
       or v_event_type is null
       or v_event_type not in (
         'reading_progress',
         'lesson_completed',
         'assessment_submission',
         'quiz_submission'
       )
       or jsonb_typeof(v_payload) <> 'object' then
      raise exception 'Invalid offline event'
        using errcode = '22023';
    end if;

    v_event_row_id := null;
    insert into public.learner_sync_events (
      client_event_id, learner_id, event_type, payload,
      client_recorded_at, source_device_id, processed_at
    ) values (
      v_client_event_id, p_learner_id, v_event_type, v_payload,
      v_recorded_at, v_device_id, null
    )
    on conflict (learner_id, client_event_id) do nothing
    returning id into v_event_row_id;

    if v_event_row_id is null then
      v_duplicate_count := v_duplicate_count + 1;
      continue;
    end if;

    if v_event_type in ('reading_progress', 'lesson_completed') then
      v_lesson_id := nullif(v_payload ->> 'lesson_id', '')::uuid;
      if v_lesson_id is null
         or not public.is_learner_lesson_in_scope(p_learner_id, v_lesson_id)
         or not public.can_access_learning_lesson_for_learner(
           v_lesson_id, p_learner_id, p_session_token
         ) then
        raise exception 'Lesson is unavailable for this learner'
          using errcode = '42501';
      end if;

      v_reading_percent := least(
        100,
        greatest(0, coalesce((v_payload ->> 'reading_progress_percent')::integer, 0))
      );

      perform public.apply_learner_lesson_progress(
        p_learner_id,
        v_lesson_id,
        v_reading_percent,
        v_event_type = 'lesson_completed',
        'offline',
        v_recorded_at,
        v_device_id
      );
    elsif v_event_type = 'assessment_submission' then
      v_topic_id := nullif(v_payload ->> 'topic_id', '')::uuid;
      if v_topic_id is null or v_payload -> 'answers' is null
         or nullif(v_payload ->> 'assessment_id', '') is null then
        raise exception 'Assessment sync event is missing its server-issued attempt'
          using errcode = '22023';
      end if;

      perform public.submit_assessment_attempt(
        p_learner_id,
        v_topic_id,
        v_payload -> 'answers',
        (v_payload ->> 'assessment_id')::uuid,
        p_session_token
      );
    elsif v_event_type = 'quiz_submission' then
      v_quiz_id := nullif(v_payload ->> 'quiz_id', '')::uuid;
      if v_quiz_id is null or jsonb_typeof(v_payload -> 'selected_indices') <> 'array' then
        raise exception 'Quiz sync event is missing its quiz answers'
          using errcode = '22023';
      end if;

      select array_agg(answer::integer order by ordinality)
      into v_selected_indices
      from jsonb_array_elements_text(v_payload -> 'selected_indices')
        with ordinality as answers(answer, ordinality);

      if p_session_token is null then
        perform public.submit_learner_quiz_attempt(
          p_learner_id,
          v_quiz_id,
          v_selected_indices
        );
      else
        perform public.submit_learner_quiz_attempt_for_session(
          p_learner_id,
          v_quiz_id,
          v_selected_indices,
          p_session_token
        );
      end if;
    end if;

    update public.learner_sync_events
    set processed_at = now()
    where id = v_event_row_id;
    v_processed_count := v_processed_count + 1;
  end loop;

  if v_device_id is not null then
    update public.learner_devices
    set last_sync_at = now(), last_active_at = now()
    where id = v_device_id;
  end if;

  return jsonb_build_object(
    'learner_id', p_learner_id,
    'events_received', jsonb_array_length(p_events),
    'events_processed', v_processed_count,
    'events_duplicate', v_duplicate_count,
    'synced_at', now()
  );
end;
$$;

revoke all on function public.sync_learner_offline_activity(uuid, jsonb, text)
  from public, authenticated;
grant execute on function public.sync_learner_offline_activity(uuid, jsonb, text)
  to anon, authenticated;

create or replace function public.sync_learner_device_activity(
  p_learner_id uuid,
  p_session_token text,
  p_events jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_result jsonb;
  v_device_id uuid;
begin
  v_result := public.sync_learner_offline_activity(
    p_learner_id,
    p_events,
    p_session_token
  );

  if p_session_token is not null then
    select device_id into v_device_id
    from public.learner_sessions
    where learner_id = p_learner_id
      and session_token_hash = public.hash_learner_secret('session_salt', p_session_token)
      and session_status = 'active';
    if v_device_id is not null then
      update public.learner_devices
      set last_sync_at = now(), last_active_at = now()
      where id = v_device_id;
    end if;
  end if;

  return jsonb_build_object(
    'learner_id', p_learner_id,
    'processed_count', v_result -> 'events_processed',
    'duplicate_count', v_result -> 'events_duplicate',
    'synchronized_at', v_result -> 'synced_at'
  );
end;
$$;

revoke all on function public.sync_learner_device_activity(uuid, text, jsonb)
  from public;
grant execute on function public.sync_learner_device_activity(uuid, text, jsonb)
  to anon, authenticated;

commit;
