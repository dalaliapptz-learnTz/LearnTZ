-- ============================================================================
-- LearnTZ — Phase 3A Security Hardening (Additive Migration)
-- Addresses all audit findings from Phase 3A Final Security Gate:
--   1. Server-verifiable evidence for content, activity, and practice stages.
--   2. Single-use assessment_attempt_id enforcement (partial unique index).
--   3. Consistent competence-level advisory lock ordering.
--   4. Hardened anonymous/session-token validation on public RPCs.
--   5. Published lesson requirement protection (authors edit drafts only).
-- Does NOT modify already-applied migration 20261232000001.
-- ============================================================================

begin;

-- 1. Single-use assessment attempt constraint (no cross-lesson replay)
create unique index if not exists learner_lesson_stage_progress_attempt_unique
  on public.learner_lesson_stage_progress (assessment_attempt_id)
  where assessment_attempt_id is not null;

-- 2. Append-only server-verified stage evidence table
create table if not exists public.learner_stage_evidence (
  id uuid primary key default gen_random_uuid(),
  learner_id uuid not null references public.learners (id) on delete cascade,
  lesson_id uuid not null references public.lessons (id) on delete cascade,
  stage_code text not null
    check (stage_code in ('content', 'activity', 'practice')),
  evidence_type text not null
    check (evidence_type in ('content_dwell', 'activity_submission', 'practice_submission')),
  dwell_seconds integer not null default 0 check (dwell_seconds between 0 and 14400),
  completion_percent integer not null default 0 check (completion_percent between 0 and 100),
  payload_hash text not null check (char_length(btrim(payload_hash)) between 8 and 128),
  source_device_id uuid references public.learner_devices (id) on delete set null,
  client_recorded_at timestamptz,
  verified_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);

create index if not exists learner_stage_evidence_lookup_idx
  on public.learner_stage_evidence (learner_id, lesson_id, stage_code, created_at desc);

alter table public.learner_stage_evidence enable row level security;
revoke all on public.learner_stage_evidence from public, anon, authenticated;
grant select on public.learner_stage_evidence to authenticated;

create policy learner_stage_evidence_select on public.learner_stage_evidence
  for select to authenticated
  using (
    public.has_role('super_admin')
    or public.is_authorized_learner_parent(learner_id)
  );

create or replace function public.prevent_stage_evidence_mutation()
returns trigger
language plpgsql
as $$
begin
  raise exception 'learner_stage_evidence rows are immutable' using errcode = '42501';
end;
$$;

drop trigger if exists trg_learner_stage_evidence_immutable on public.learner_stage_evidence;
create trigger trg_learner_stage_evidence_immutable
  before update or delete on public.learner_stage_evidence
  for each row execute function public.prevent_stage_evidence_mutation();

-- 3. Link stage progress rows to their server-recorded evidence
alter table public.learner_lesson_stage_progress
  add column if not exists evidence_id uuid references public.learner_stage_evidence (id) on delete set null;

-- 4. Strengthen published lesson_stage_requirements policy
--    Authors may only manage requirements on UNPUBLISHED draft lessons.
--    Once published, only super_admin or content_reviewer may modify them.
drop policy if exists lesson_stage_requirements_manage on public.lesson_stage_requirements;
create policy lesson_stage_requirements_manage on public.lesson_stage_requirements
  for all to authenticated
  using (
    public.has_role('super_admin')
    or public.has_role('content_reviewer')
    or exists (
      select 1 from public.lessons l
      where l.id = lesson_stage_requirements.lesson_id
        and l.author_id = auth.uid()
        and l.is_published = false
    )
  )
  with check (
    public.has_role('super_admin')
    or public.has_role('content_reviewer')
    or exists (
      select 1 from public.lessons l
      where l.id = lesson_stage_requirements.lesson_id
        and l.author_id = auth.uid()
        and l.is_published = false
    )
  );

-- 5. Strict helper to validate caller identity (authenticated parent OR valid independent learner session)
create or replace function public._assert_valid_learner_caller(
  p_learner_id uuid,
  p_session_token text
)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    if p_session_token is null or char_length(btrim(p_session_token)) < 16 then
      raise exception 'Unauthorized learner access: valid session token required' using errcode = '42501';
    end if;
    if not public.is_active_learner_session_for(p_learner_id, p_session_token) then
      raise exception 'Unauthorized learner access: invalid or expired session token' using errcode = '42501';
    end if;
  else
    if not public.is_authorized_learner_access(p_learner_id, p_session_token) then
      raise exception 'Unauthorized learner access' using errcode = '42501';
    end if;
  end if;
end;
$$;

revoke all on function public._assert_valid_learner_caller(uuid, text) from public, anon, authenticated;

-- 6. Server-verified evidence submission RPC (supports offline client_recorded_at + device ID)
create or replace function public.submit_learner_stage_evidence_v1(
  p_learner_id uuid,
  p_lesson_id uuid,
  p_stage_code text,
  p_evidence_type text,
  p_dwell_seconds integer,
  p_completion_percent integer,
  p_payload_hash text,
  p_source_device_id uuid default null,
  p_client_recorded_at timestamptz default null,
  p_session_token text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_hash text := btrim(coalesce(p_payload_hash, ''));
  v_row public.learner_stage_evidence;
begin
  perform public._assert_valid_learner_caller(p_learner_id, p_session_token);
  perform public.assert_lesson_unlocked_v1(p_learner_id, p_lesson_id, p_session_token);

  if p_stage_code not in ('content', 'activity', 'practice') then
    raise exception 'Evidence submission only applies to content, activity, or practice' using errcode = '22023';
  end if;

  if (p_stage_code = 'content' and p_evidence_type <> 'content_dwell')
     or (p_stage_code = 'activity' and p_evidence_type <> 'activity_submission')
     or (p_stage_code = 'practice' and p_evidence_type <> 'practice_submission') then
    raise exception 'Evidence type % does not match stage %', p_evidence_type, p_stage_code using errcode = '22023';
  end if;

  if char_length(v_hash) < 8 or char_length(v_hash) > 128 then
    raise exception 'Valid evidence payload_hash (8-128 chars) is required' using errcode = '22023';
  end if;

  if p_stage_code = 'content' and coalesce(p_dwell_seconds, 0) < 10 then
    raise exception 'Minimum content dwell evidence (10s) is required' using errcode = '22023';
  end if;

  insert into public.learner_stage_evidence (
    learner_id, lesson_id, stage_code, evidence_type,
    dwell_seconds, completion_percent, payload_hash,
    source_device_id, client_recorded_at
  ) values (
    p_learner_id, p_lesson_id, p_stage_code, p_evidence_type,
    greatest(0, least(14400, coalesce(p_dwell_seconds, 0))),
    greatest(0, least(100, coalesce(p_completion_percent, 0))),
    v_hash,
    p_source_device_id,
    p_client_recorded_at
  )
  returning * into v_row;

  return jsonb_build_object(
    'ok', true,
    'evidence_id', v_row.id,
    'stage_code', v_row.stage_code,
    'completion_percent', v_row.completion_percent
  );
end;
$$;

revoke all on function public.submit_learner_stage_evidence_v1(uuid, uuid, text, text, integer, integer, text, uuid, timestamptz, text) from public, anon;
grant execute on function public.submit_learner_stage_evidence_v1(uuid, uuid, text, text, integer, integer, text, uuid, timestamptz, text) to authenticated, anon;

-- 7. Harden assert_lesson_unlocked_v1 to use strict caller check
create or replace function public.assert_lesson_unlocked_v1(
  p_learner_id uuid,
  p_lesson_id uuid,
  p_session_token text default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_eval jsonb;
begin
  perform public._assert_valid_learner_caller(p_learner_id, p_session_token);

  if not public.is_learner_lesson_in_scope(p_learner_id, p_lesson_id) then
    raise exception 'Lesson is outside the learner curriculum scope' using errcode = '42501';
  end if;

  if not exists (
    select 1 from public.lessons l where l.id = p_lesson_id and l.is_published = true
  ) then
    raise exception 'Lesson is not published' using errcode = '42501';
  end if;

  v_eval := public._evaluate_lesson_unlock(p_learner_id, p_lesson_id);
  if coalesce((v_eval->>'unlocked')::boolean, false) is not true then
    raise exception '%', coalesce(v_eval->>'reason', 'Lesson is locked') using errcode = '42501';
  end if;

  return jsonb_build_object('ok', true, 'unlocked', true, 'lesson_id', p_lesson_id);
end;
$$;

-- 8. Harden get_learner_sequential_path_v1 to use strict caller check
create or replace function public.get_learner_sequential_path_v1(
  p_learner_id uuid,
  p_subject_id uuid,
  p_session_token text default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_learner public.learners;
  v_subject public.subjects;
  v_main_arr jsonb := '[]'::jsonb;
  v_mc record;
  v_sc record;
  v_l record;
  v_spec_arr jsonb;
  v_lesson_arr jsonb;
  v_stages jsonb;
  v_unlock jsonb;
  v_lesson_done boolean;
  v_lesson_status text;
  v_main_locked boolean := false;
  v_spec_locked boolean;
  v_spec_done boolean;
  v_main_done boolean;
  v_prev_lesson_failed boolean;
begin
  perform public._assert_valid_learner_caller(p_learner_id, p_session_token);

  select * into v_learner from public.learners where id = p_learner_id;
  select * into v_subject from public.subjects where id = p_subject_id;

  if not found
     or v_subject.country_code <> v_learner.country_code
     or v_subject.curriculum_id <> v_learner.curriculum_id
     or v_subject.education_level_id <> v_learner.education_level_id
     or (v_subject.grade_id is not null and v_subject.grade_id <> v_learner.grade_id) then
    raise exception 'Subject is outside the learner curriculum scope' using errcode = '42501';
  end if;

  for v_mc in
    select mc.*
    from public.curriculum_main_competences mc
    where mc.subject_id = p_subject_id and mc.is_published = true
    order by mc.display_order, mc.id
  loop
    v_main_done := public._is_main_competence_completed(p_learner_id, v_mc.id);
    v_spec_arr := '[]'::jsonb;
    v_spec_locked := v_main_locked;

    for v_sc in
      select sc.*
      from public.curriculum_specific_competences sc
      where sc.main_competence_id = v_mc.id and sc.is_published = true
      order by sc.display_order, sc.id
    loop
      v_spec_done := public._is_specific_competence_completed(p_learner_id, v_sc.id);
      v_lesson_arr := '[]'::jsonb;

      for v_l in
        select l.*
        from public.lessons l
        where l.is_published = true
          and (l.specific_competence_id = v_sc.id
               or (l.specific_competence_id is null and v_sc.topic_id is not null and l.topic_id = v_sc.topic_id))
        order by l.display_order, l.id
      loop
        v_lesson_done := public._is_lesson_completed_for_learner(p_learner_id, v_l.id);
        v_unlock := public._evaluate_lesson_unlock(p_learner_id, v_l.id);

        select exists (
          select 1 from public.learner_lesson_stage_progress sp
          where sp.learner_id = p_learner_id
            and sp.lesson_id = v_l.id
            and sp.status = 'FAILED_ASSESSMENT'
        ) into v_prev_lesson_failed;

        v_lesson_status := case
          when v_lesson_done then 'COMPLETED'
          when not coalesce((v_unlock->>'unlocked')::boolean, false) then 'LOCKED'
          when v_prev_lesson_failed then 'FAILED_ASSESSMENT'
          when exists (
            select 1 from public.learner_lesson_stage_progress sp
            where sp.learner_id = p_learner_id
              and sp.lesson_id = v_l.id
              and sp.status in ('IN_PROGRESS', 'COMPLETED')
          ) then 'IN_PROGRESS'
          else 'AVAILABLE'
        end;

        select coalesce(jsonb_agg(jsonb_build_object(
          'stage_code', req.stage_code,
          'is_required', req.is_required,
          'min_completion_percent', req.min_completion_percent,
          'pass_score_percent', req.pass_score_percent,
          'display_order', req.display_order,
          'status', case
            when not coalesce((v_unlock->>'unlocked')::boolean, false) and not v_lesson_done then 'LOCKED'
            when sp.status is not null then sp.status
            when v_lesson_done then 'COMPLETED'
            else 'AVAILABLE'
          end,
          'completion_percent', coalesce(sp.completion_percent, case when v_lesson_done then 100 else 0 end),
          'assessment_score_percent', sp.assessment_score_percent,
          'attempt_count', coalesce(sp.attempt_count, 0)
        ) order by req.display_order), '[]'::jsonb)
        into v_stages
        from public._effective_lesson_stage_requirements(v_l.id) req
        left join public.learner_lesson_stage_progress sp
          on sp.learner_id = p_learner_id
         and sp.lesson_id = v_l.id
         and sp.stage_code = req.stage_code;

        v_lesson_arr := v_lesson_arr || jsonb_build_array(jsonb_build_object(
          'lesson_id', v_l.id,
          'title', v_l.title,
          'display_order', v_l.display_order,
          'status', v_lesson_status,
          'is_unlocked', (v_lesson_done or coalesce((v_unlock->>'unlocked')::boolean, false)),
          'lock_reason', case when v_lesson_done then null else v_unlock->>'reason' end,
          'stages', v_stages
        ));
      end loop;

      v_spec_arr := v_spec_arr || jsonb_build_array(jsonb_build_object(
        'specific_competence_id', v_sc.id,
        'title', v_sc.title,
        'display_order', v_sc.display_order,
        'status', case
          when v_spec_done then 'COMPLETED'
          when v_spec_locked then 'LOCKED'
          else 'AVAILABLE'
        end,
        'lessons', v_lesson_arr
      ));

      if not v_spec_done then
        v_spec_locked := true;
      end if;
    end loop;

    v_main_arr := v_main_arr || jsonb_build_array(jsonb_build_object(
      'main_competence_id', v_mc.id,
      'title', v_mc.title,
      'display_order', v_mc.display_order,
      'status', case
        when v_main_done then 'COMPLETED'
        when v_main_locked then 'LOCKED'
        else 'AVAILABLE'
      end,
      'specific_competences', v_spec_arr
    ));

    if not v_main_done then
      v_main_locked := true;
    end if;
  end loop;

  return jsonb_build_object(
    'learner_id', p_learner_id,
    'subject_id', p_subject_id,
    'main_competences', v_main_arr
  );
end;
$$;

-- 9. Replace record_lesson_stage_progress_v1 with hardened evidence + single-use attempt + deterministic competence locking
drop function if exists public.record_lesson_stage_progress_v1(uuid, uuid, text, integer, uuid, text);

create or replace function public.record_lesson_stage_progress_v1(
  p_learner_id uuid,
  p_lesson_id uuid,
  p_stage_code text,
  p_completion_percent integer default null,
  p_assessment_attempt_id uuid default null,
  p_session_token text default null,
  p_evidence_id uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_req record;
  v_scope record;
  v_attempt public.learner_assessment_attempts;
  v_evidence public.learner_stage_evidence;
  v_new_status text;
  v_new_percent integer := 0;
  v_score integer := null;
  v_stage_row public.learner_lesson_stage_progress;
  v_all_req_done boolean := false;
  v_comp_result jsonb := jsonb_build_object('specific_completed', false, 'main_completed', false);
  v_next_lesson_id uuid := null;
begin
  perform public._assert_valid_learner_caller(p_learner_id, p_session_token);

  if p_stage_code not in ('content', 'activity', 'practice', 'assessment') then
    raise exception 'Invalid stage_code: %', p_stage_code using errcode = '22023';
  end if;

  select * into v_scope from public._resolve_lesson_scope(p_lesson_id);

  -- Deterministic lock order: main competence -> specific competence -> lesson
  if v_scope.main_competence_id is not null then
    perform pg_advisory_xact_lock(hashtext(p_learner_id::text || ':main:' || v_scope.main_competence_id::text));
  end if;
  if v_scope.specific_competence_id is not null then
    perform pg_advisory_xact_lock(hashtext(p_learner_id::text || ':spec:' || v_scope.specific_competence_id::text));
  end if;
  perform pg_advisory_xact_lock(hashtext(p_learner_id::text || ':lesson:' || p_lesson_id::text));

  -- Verify lesson is unlocked and in scope
  perform public.assert_lesson_unlocked_v1(p_learner_id, p_lesson_id, p_session_token);

  select * into v_req
  from public._effective_lesson_stage_requirements(p_lesson_id)
  where stage_code = p_stage_code;

  if p_stage_code = 'assessment' then
    if p_assessment_attempt_id is null then
      raise exception 'Server-graded assessment_attempt_id is required' using errcode = '22023';
    end if;

    -- Prevent cross-lesson replay of any assessment attempt
    if exists (
      select 1 from public.learner_lesson_stage_progress sp
      where sp.assessment_attempt_id = p_assessment_attempt_id
        and sp.lesson_id <> p_lesson_id
    ) then
      raise exception 'Assessment attempt has already been used for another lesson' using errcode = '42501';
    end if;

    select * into v_attempt
    from public.learner_assessment_attempts
    where id = p_assessment_attempt_id
      and learner_id = p_learner_id
      and (lesson_id = p_lesson_id or (lesson_id is null and topic_id = v_scope.topic_id));

    if not found then
      raise exception 'Valid assessment attempt not found for this learner and lesson' using errcode = '42501';
    end if;

    v_score := v_attempt.score_percent;
    v_new_percent := 100;
    if v_score >= coalesce(v_req.pass_score_percent, 70) then
      v_new_status := 'COMPLETED';
    else
      v_new_status := 'FAILED_ASSESSMENT';
    end if;
  else
    -- Do NOT trust client-submitted p_completion_percent alone as proof of completion.
    if p_evidence_id is null then
      raise exception 'Server-recorded stage evidence_id is required' using errcode = '22023';
    end if;

    select * into v_evidence
    from public.learner_stage_evidence
    where id = p_evidence_id
      and learner_id = p_learner_id
      and lesson_id = p_lesson_id
      and stage_code = p_stage_code;

    if not found then
      raise exception 'Valid stage evidence not found for this learner, lesson, and stage' using errcode = '42501';
    end if;

    v_new_percent := v_evidence.completion_percent;
    if v_new_percent >= coalesce(v_req.min_completion_percent, 100) then
      v_new_status := 'COMPLETED';
    elsif v_new_percent > 0 then
      v_new_status := 'IN_PROGRESS';
    else
      v_new_status := 'AVAILABLE';
    end if;
  end if;

  insert into public.learner_lesson_stage_progress (
    learner_id, lesson_id, stage_code, status, completion_percent,
    assessment_score_percent, assessment_attempt_id, evidence_id, attempt_count,
    started_at, completed_at
  ) values (
    p_learner_id, p_lesson_id, p_stage_code, v_new_status, v_new_percent,
    v_score, p_assessment_attempt_id, p_evidence_id, 1,
    now(), case when v_new_status = 'COMPLETED' then now() else null end
  )
  on conflict (learner_id, lesson_id, stage_code) do update set
    status = case
      when public.learner_lesson_stage_progress.status = 'COMPLETED' then 'COMPLETED'
      else excluded.status
    end,
    completion_percent = greatest(public.learner_lesson_stage_progress.completion_percent, excluded.completion_percent),
    assessment_score_percent = case
      when excluded.assessment_score_percent is null then public.learner_lesson_stage_progress.assessment_score_percent
      when public.learner_lesson_stage_progress.assessment_score_percent is null then excluded.assessment_score_percent
      else greatest(public.learner_lesson_stage_progress.assessment_score_percent, excluded.assessment_score_percent)
    end,
    assessment_attempt_id = case
      when excluded.assessment_attempt_id is not null
       and public.learner_lesson_stage_progress.assessment_attempt_id is distinct from excluded.assessment_attempt_id
      then excluded.assessment_attempt_id
      else public.learner_lesson_stage_progress.assessment_attempt_id
    end,
    evidence_id = coalesce(excluded.evidence_id, public.learner_lesson_stage_progress.evidence_id),
    attempt_count = public.learner_lesson_stage_progress.attempt_count + 1,
    started_at = coalesce(public.learner_lesson_stage_progress.started_at, now()),
    completed_at = case
      when public.learner_lesson_stage_progress.status = 'COMPLETED' then public.learner_lesson_stage_progress.completed_at
      when excluded.status = 'COMPLETED' then now()
      else null
    end,
    updated_at = now()
  returning * into v_stage_row;

  select not exists (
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
  ) into v_all_req_done;

  if v_all_req_done then
    insert into public.learner_progress (
      learner_id, lesson_id, status, reading_progress_percent,
      best_quiz_score_percent, completed_at, last_accessed_at,
      completion_source, completion_verification, completion_declared_at,
      sequential_verified
    ) values (
      p_learner_id, p_lesson_id, 'completed', 100,
      (select assessment_score_percent from public.learner_lesson_stage_progress
       where learner_id = p_learner_id and lesson_id = p_lesson_id and stage_code = 'assessment'),
      now(), now(),
      'quiz', 'assessment_verified', now(),
      true
    )
    on conflict (learner_id, lesson_id) do update set
      status = 'completed',
      reading_progress_percent = 100,
      best_quiz_score_percent = greatest(
        coalesce(public.learner_progress.best_quiz_score_percent, 0),
        coalesce((select assessment_score_percent from public.learner_lesson_stage_progress
                  where learner_id = p_learner_id and lesson_id = p_lesson_id and stage_code = 'assessment'), 0)
      ),
      completed_at = coalesce(public.learner_progress.completed_at, now()),
      last_accessed_at = now(),
      sequential_verified = true,
      updated_at = now();

    v_comp_result := public._recalculate_competence_progress(
      p_learner_id, v_scope.subject_id, v_scope.main_competence_id, v_scope.specific_competence_id
    );

    select l.id into v_next_lesson_id
    from public.lessons l
    where l.is_published = true
      and (
        (v_scope.specific_competence_id is not null and l.specific_competence_id = v_scope.specific_competence_id)
        or (v_scope.specific_competence_id is null and l.topic_id = v_scope.topic_id)
      )
      and (l.display_order > v_scope.display_order
           or (l.display_order = v_scope.display_order and l.id > v_scope.lesson_id))
      and not public._is_lesson_completed_for_learner(p_learner_id, l.id)
    order by l.display_order, l.id
    limit 1;
  else
    insert into public.learner_progress (
      learner_id, lesson_id, status, reading_progress_percent, last_accessed_at
    ) values (
      p_learner_id, p_lesson_id, 'in_progress',
      case when p_stage_code = 'content' then v_new_percent else 0 end,
      now()
    )
    on conflict (learner_id, lesson_id) do update set
      status = case when public.learner_progress.status = 'completed' then 'completed' else 'in_progress' end,
      reading_progress_percent = case
        when p_stage_code = 'content' then greatest(public.learner_progress.reading_progress_percent, v_new_percent)
        else public.learner_progress.reading_progress_percent
      end,
      last_accessed_at = now(),
      updated_at = now();
  end if;

  return jsonb_build_object(
    'ok', true,
    'lesson_id', p_lesson_id,
    'stage_code', v_stage_row.stage_code,
    'stage_status', v_stage_row.status,
    'completion_percent', v_stage_row.completion_percent,
    'assessment_score_percent', v_stage_row.assessment_score_percent,
    'lesson_completed', v_all_req_done,
    'specific_competence_completed', coalesce((v_comp_result->>'specific_completed')::boolean, false),
    'main_competence_completed', coalesce((v_comp_result->>'main_completed')::boolean, false),
    'next_lesson_id', v_next_lesson_id
  );
end;
$$;

revoke all on function public.record_lesson_stage_progress_v1(uuid, uuid, text, integer, uuid, text, uuid) from public, anon;
grant execute on function public.record_lesson_stage_progress_v1(uuid, uuid, text, integer, uuid, text, uuid) to authenticated, anon;

commit;
