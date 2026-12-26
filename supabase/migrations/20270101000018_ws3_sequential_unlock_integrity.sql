-- WS3: Close 4-stage sequential bypass in legacy/offline lesson progress RPCs.
-- Ensures locked lessons cannot receive progress and lessons cannot be marked
-- completed via upsert_learner_lesson_progress, upsert_learner_lesson_progress_for_session,
-- or offline 'lesson_completed' sync events unless all required stages are COMPLETED.

begin;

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
  v_unlock jsonb;
  v_all_stages_completed boolean;
  v_effective_mark_completed boolean;
  v_status text;
begin
  -- Enforce sequential curriculum unlock before recording any progress.
  v_unlock := public._evaluate_lesson_unlock(p_learner_id, p_lesson_id);
  if not coalesce((v_unlock ->> 'unlocked')::boolean, false) then
    raise exception '%',
      coalesce(v_unlock ->> 'reason', 'Lesson is locked until previous lessons are completed')
      using errcode = '42501';
  end if;

  -- Enforce 4-stage completion (content, activity, practice, assessment).
  v_all_stages_completed := not exists (
    select 1
    from public._effective_lesson_stage_requirements(p_lesson_id) req
    where req.is_required = true
      and not exists (
        select 1
        from public.learner_lesson_stage_progress sp
        where sp.learner_id = p_learner_id
          and sp.lesson_id = p_lesson_id
          and sp.stage_code = req.stage_code
          and sp.status = 'COMPLETED'
      )
  );

  if coalesce(p_mark_completed, false) and not v_all_stages_completed then
    if coalesce(p_completion_source, '') <> 'offline' then
      raise exception 'Complete all required lesson stages (content, activity, practice, assessment) before completing this lesson'
        using errcode = '42501';
    end if;
    -- Offline sync degrades gracefully to in-progress rather than bypassing stages.
    v_effective_mark_completed := false;
  else
    v_effective_mark_completed := coalesce(p_mark_completed, false);
  end if;

  v_status := case
    when v_effective_mark_completed then 'completed'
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
    case when v_effective_mark_completed then 100 else v_reading_percent end,
    case when v_effective_mark_completed then now() else null end,
    now(),
    case when v_effective_mark_completed then p_completion_source else null end,
    case when v_effective_mark_completed then 'self_declared' else null end,
    case when v_effective_mark_completed then p_client_recorded_at else null end,
    case when v_effective_mark_completed then p_source_device_id else null end,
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

commit;
