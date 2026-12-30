-- ============================================================================
-- LearnTZ — Phase 3A: Strict Sequential Learning Backend (Additive Only)
-- Enforces Country -> Curriculum -> Level -> Grade -> Subject ->
-- Main Competence -> Specific Competence -> Lessons -> 4 Required Stages
-- (content, activity, practice, assessment).
-- Replaces untracked/unapplied draft 20261232000001.
-- Does NOT modify existing deployed migrations, legacy learner progress,
-- or gamification records.
-- ============================================================================

begin;

-- 1. Additive flag on learner_progress to distinguish legacy vs 4-stage verified completion
alter table public.learner_progress
  add column if not exists sequential_verified boolean not null default false;

-- 2. Lesson Stage Requirements (configurable per lesson; defaults to all 4 stages required)
create table if not exists public.lesson_stage_requirements (
  id uuid primary key default gen_random_uuid(),
  lesson_id uuid not null references public.lessons (id) on delete cascade,
  stage_code text not null
    check (stage_code in ('content', 'activity', 'practice', 'assessment')),
  is_required boolean not null default true,
  min_completion_percent integer not null default 100
    check (min_completion_percent between 0 and 100),
  pass_score_percent integer
    check (pass_score_percent is null or pass_score_percent between 1 and 100),
  display_order integer not null
    check (display_order between 1 and 4),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint lesson_stage_requirements_lesson_stage_unique unique (lesson_id, stage_code),
  constraint lesson_stage_requirements_assessment_pass_check check (
    stage_code <> 'assessment' or pass_score_percent is not null
  )
);

create index if not exists lesson_stage_requirements_lesson_idx
  on public.lesson_stage_requirements (lesson_id, display_order);

drop trigger if exists trg_lesson_stage_requirements_updated_at on public.lesson_stage_requirements;
create trigger trg_lesson_stage_requirements_updated_at
  before update on public.lesson_stage_requirements
  for each row execute function public.set_updated_at();

-- 3. Learner Lesson Stage Progress (authoritative per-stage tracking)
create table if not exists public.learner_lesson_stage_progress (
  id uuid primary key default gen_random_uuid(),
  learner_id uuid not null references public.learners (id) on delete cascade,
  lesson_id uuid not null references public.lessons (id) on delete cascade,
  stage_code text not null
    check (stage_code in ('content', 'activity', 'practice', 'assessment')),
  status text not null default 'AVAILABLE'
    check (status in ('LOCKED', 'AVAILABLE', 'IN_PROGRESS', 'COMPLETED', 'FAILED_ASSESSMENT', 'REQUIRES_REVIEW')),
  completion_percent integer not null default 0
    check (completion_percent between 0 and 100),
  assessment_score_percent integer
    check (assessment_score_percent is null or assessment_score_percent between 0 and 100),
  assessment_attempt_id uuid references public.learner_assessment_attempts (id) on delete set null,
  attempt_count integer not null default 0 check (attempt_count >= 0),
  is_legacy boolean not null default false,
  started_at timestamptz,
  completed_at timestamptz,
  updated_at timestamptz not null default now(),
  constraint learner_lesson_stage_progress_unique unique (learner_id, lesson_id, stage_code)
);

create index if not exists learner_lesson_stage_progress_learner_lesson_idx
  on public.learner_lesson_stage_progress (learner_id, lesson_id);

drop trigger if exists trg_learner_lesson_stage_progress_updated_at on public.learner_lesson_stage_progress;
create trigger trg_learner_lesson_stage_progress_updated_at
  before update on public.learner_lesson_stage_progress
  for each row execute function public.set_updated_at();

-- 4. Learner Competence Progress (authoritative roll-up for specific & main competences)
create table if not exists public.learner_competence_progress (
  id uuid primary key default gen_random_uuid(),
  learner_id uuid not null references public.learners (id) on delete cascade,
  subject_id uuid not null references public.subjects (id) on delete cascade,
  main_competence_id uuid not null references public.curriculum_main_competences (id) on delete cascade,
  specific_competence_id uuid references public.curriculum_specific_competences (id) on delete cascade,
  status text not null default 'LOCKED'
    check (status in ('LOCKED', 'AVAILABLE', 'IN_PROGRESS', 'COMPLETED')),
  required_item_count integer not null default 0 check (required_item_count >= 0),
  completed_item_count integer not null default 0 check (completed_item_count >= 0),
  completed_at timestamptz,
  updated_at timestamptz not null default now()
);

create unique index if not exists learner_competence_progress_specific_unique
  on public.learner_competence_progress (learner_id, specific_competence_id)
  where specific_competence_id is not null;

create unique index if not exists learner_competence_progress_main_unique
  on public.learner_competence_progress (learner_id, main_competence_id)
  where specific_competence_id is null;

create index if not exists learner_competence_progress_learner_subject_idx
  on public.learner_competence_progress (learner_id, subject_id);

drop trigger if exists trg_learner_competence_progress_updated_at on public.learner_competence_progress;
create trigger trg_learner_competence_progress_updated_at
  before update on public.learner_competence_progress
  for each row execute function public.set_updated_at();

-- 5. RLS & Strict Privileges
alter table public.lesson_stage_requirements enable row level security;
alter table public.learner_lesson_stage_progress enable row level security;
alter table public.learner_competence_progress enable row level security;

revoke all on public.lesson_stage_requirements from public, anon, authenticated;
revoke all on public.learner_lesson_stage_progress from public, anon, authenticated;
revoke all on public.learner_competence_progress from public, anon, authenticated;

grant select on public.lesson_stage_requirements to authenticated;
grant insert, update, delete on public.lesson_stage_requirements to authenticated;
grant select on public.learner_lesson_stage_progress to authenticated;
grant select on public.learner_competence_progress to authenticated;

create policy lesson_stage_requirements_select on public.lesson_stage_requirements
  for select to authenticated
  using (
    public.has_role('super_admin')
    or exists (
      select 1 from public.lessons l
      where l.id = lesson_stage_requirements.lesson_id
        and (l.is_published = true or l.author_id = auth.uid())
    )
  );

create policy lesson_stage_requirements_manage on public.lesson_stage_requirements
  for all to authenticated
  using (
    public.has_role('super_admin')
    or exists (
      select 1 from public.lessons l
      where l.id = lesson_stage_requirements.lesson_id
        and l.author_id = auth.uid()
    )
  )
  with check (
    public.has_role('super_admin')
    or exists (
      select 1 from public.lessons l
      where l.id = lesson_stage_requirements.lesson_id
        and l.author_id = auth.uid()
    )
  );

create policy learner_lesson_stage_progress_select on public.learner_lesson_stage_progress
  for select to authenticated
  using (
    public.has_role('super_admin')
    or public.is_authorized_learner_parent(learner_id)
  );

create policy learner_competence_progress_select on public.learner_competence_progress
  for select to authenticated
  using (
    public.has_role('super_admin')
    or public.is_authorized_learner_parent(learner_id)
  );

-- 6. Internal helper: effective 4-stage requirements for a lesson
create or replace function public._effective_lesson_stage_requirements(p_lesson_id uuid)
returns table (
  stage_code text,
  is_required boolean,
  min_completion_percent integer,
  pass_score_percent integer,
  display_order integer
)
language sql
stable
security definer
set search_path = ''
as $$
  with defaults(stage_code, is_required, min_completion_percent, pass_score_percent, display_order) as (
    values
      ('content'::text, true, 100, null::integer, 1),
      ('activity'::text, true, 100, null::integer, 2),
      ('practice'::text, true, 100, null::integer, 3),
      ('assessment'::text, true, 100, 70::integer, 4)
  )
  select
    d.stage_code,
    coalesce(r.is_required, d.is_required) as is_required,
    coalesce(r.min_completion_percent, d.min_completion_percent) as min_completion_percent,
    case
      when d.stage_code = 'assessment' then coalesce(r.pass_score_percent, d.pass_score_percent)
      else null
    end as pass_score_percent,
    coalesce(r.display_order, d.display_order) as display_order
  from defaults d
  left join public.lesson_stage_requirements r
    on r.lesson_id = p_lesson_id
   and r.stage_code = d.stage_code
  order by display_order;
$$;

revoke all on function public._effective_lesson_stage_requirements(uuid) from public, anon, authenticated;

-- 7. Internal helper: is a lesson completed authoritatively (all required stages OR legacy completed)
create or replace function public._is_lesson_completed_for_learner(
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
    select 1 from public.learner_progress lp
    where lp.learner_id = p_learner_id
      and lp.lesson_id = p_lesson_id
      and lp.status = 'completed'
  )
  or not exists (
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
$$;

revoke all on function public._is_lesson_completed_for_learner(uuid, uuid) from public, anon, authenticated;

-- 8. Internal helper: resolve a lesson's exact curriculum scope
create or replace function public._resolve_lesson_scope(p_lesson_id uuid)
returns table (
  lesson_id uuid,
  topic_id uuid,
  subject_id uuid,
  main_competence_id uuid,
  specific_competence_id uuid,
  display_order integer,
  specific_display_order integer,
  main_display_order integer
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    l.id as lesson_id,
    l.topic_id,
    coalesce(l.subject_id, t.subject_id, sc.subject_id) as subject_id,
    coalesce(l.main_competence_id, sc.main_competence_id) as main_competence_id,
    coalesce(l.specific_competence_id, sc.id) as specific_competence_id,
    l.display_order,
    sc.display_order as specific_display_order,
    mc.display_order as main_display_order
  from public.lessons l
  left join public.topics t on t.id = l.topic_id
  left join public.curriculum_specific_competences sc
    on sc.id = l.specific_competence_id
    or (l.specific_competence_id is null and sc.topic_id = l.topic_id)
  left join public.curriculum_main_competences mc
    on mc.id = coalesce(l.main_competence_id, sc.main_competence_id)
  where l.id = p_lesson_id;
$$;

revoke all on function public._resolve_lesson_scope(uuid) from public, anon, authenticated;

-- 9. Internal helper: check whether a specific competence is complete
create or replace function public._is_specific_competence_completed(
  p_learner_id uuid,
  p_specific_competence_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  with scoped_lessons as (
    select l.id
    from public.lessons l
    left join public.curriculum_specific_competences sc on sc.id = p_specific_competence_id
    where l.is_published = true
      and (l.specific_competence_id = p_specific_competence_id
           or (l.specific_competence_id is null and sc.topic_id is not null and l.topic_id = sc.topic_id))
  )
  select
    exists (select 1 from scoped_lessons)
    and not exists (
      select 1 from scoped_lessons sl
      where not public._is_lesson_completed_for_learner(p_learner_id, sl.id)
    );
$$;

revoke all on function public._is_specific_competence_completed(uuid, uuid) from public, anon, authenticated;

-- 10. Internal helper: check whether a main competence is complete
create or replace function public._is_main_competence_completed(
  p_learner_id uuid,
  p_main_competence_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  with scoped_specs as (
    select sc.id
    from public.curriculum_specific_competences sc
    where sc.main_competence_id = p_main_competence_id
      and sc.is_published = true
  )
  select
    exists (select 1 from scoped_specs)
    and not exists (
      select 1 from scoped_specs ss
      where not public._is_specific_competence_completed(p_learner_id, ss.id)
    );
$$;

revoke all on function public._is_main_competence_completed(uuid, uuid) from public, anon, authenticated;

-- 11. Internal helper: recalculate learner_competence_progress rows
create or replace function public._recalculate_competence_progress(
  p_learner_id uuid,
  p_subject_id uuid,
  p_main_competence_id uuid,
  p_specific_competence_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_spec_req integer := 0;
  v_spec_done integer := 0;
  v_spec_status text := 'AVAILABLE';
  v_main_req integer := 0;
  v_main_done integer := 0;
  v_main_status text := 'AVAILABLE';
begin
  if p_subject_id is null or p_main_competence_id is null then
    return jsonb_build_object(
      'specific_completed', false,
      'main_completed', false
    );
  end if;

  if p_specific_competence_id is not null then
    select
      count(*)::integer,
      count(*) filter (where public._is_lesson_completed_for_learner(p_learner_id, l.id))::integer
    into v_spec_req, v_spec_done
    from public.lessons l
    left join public.curriculum_specific_competences sc on sc.id = p_specific_competence_id
    where l.is_published = true
      and (l.specific_competence_id = p_specific_competence_id
           or (l.specific_competence_id is null and sc.topic_id is not null and l.topic_id = sc.topic_id));

    v_spec_status := case
      when v_spec_req > 0 and v_spec_done >= v_spec_req then 'COMPLETED'
      when v_spec_done > 0 then 'IN_PROGRESS'
      else 'AVAILABLE'
    end;

    insert into public.learner_competence_progress (
      learner_id, subject_id, main_competence_id, specific_competence_id,
      status, required_item_count, completed_item_count, completed_at
    ) values (
      p_learner_id, p_subject_id, p_main_competence_id, p_specific_competence_id,
      v_spec_status, v_spec_req, v_spec_done,
      case when v_spec_status = 'COMPLETED' then now() else null end
    )
    on conflict (learner_id, specific_competence_id) where specific_competence_id is not null
    do update set
      status = excluded.status,
      required_item_count = excluded.required_item_count,
      completed_item_count = excluded.completed_item_count,
      completed_at = case
        when excluded.status = 'COMPLETED' then coalesce(public.learner_competence_progress.completed_at, now())
        else null
      end,
      updated_at = now();
  end if;

  select
    count(*)::integer,
    count(*) filter (where public._is_specific_competence_completed(p_learner_id, sc.id))::integer
  into v_main_req, v_main_done
  from public.curriculum_specific_competences sc
  where sc.main_competence_id = p_main_competence_id
    and sc.is_published = true;

  v_main_status := case
    when v_main_req > 0 and v_main_done >= v_main_req then 'COMPLETED'
    when v_main_done > 0 then 'IN_PROGRESS'
    else 'AVAILABLE'
  end;

  insert into public.learner_competence_progress (
    learner_id, subject_id, main_competence_id, specific_competence_id,
    status, required_item_count, completed_item_count, completed_at
  ) values (
    p_learner_id, p_subject_id, p_main_competence_id, null,
    v_main_status, v_main_req, v_main_done,
    case when v_main_status = 'COMPLETED' then now() else null end
  )
  on conflict (learner_id, main_competence_id) where specific_competence_id is null
  do update set
    status = excluded.status,
    required_item_count = excluded.required_item_count,
    completed_item_count = excluded.completed_item_count,
    completed_at = case
      when excluded.status = 'COMPLETED' then coalesce(public.learner_competence_progress.completed_at, now())
      else null
    end,
    updated_at = now();

  return jsonb_build_object(
    'specific_completed', (v_spec_status = 'COMPLETED'),
    'main_completed', (v_main_status = 'COMPLETED')
  );
end;
$$;

revoke all on function public._recalculate_competence_progress(uuid, uuid, uuid, uuid) from public, anon, authenticated;

-- 12. Internal helper: evaluate whether a lesson is unlocked and why
create or replace function public._evaluate_lesson_unlock(
  p_learner_id uuid,
  p_lesson_id uuid
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope record;
  v_prev_main record;
  v_prev_spec record;
  v_prev_lesson record;
begin
  select * into v_scope from public._resolve_lesson_scope(p_lesson_id);
  if not found then
    return jsonb_build_object('unlocked', false, 'reason', 'Lesson not found.');
  end if;

  -- Check preceding main competences within the same subject
  if v_scope.subject_id is not null and v_scope.main_competence_id is not null then
    for v_prev_main in
      select mc.id, mc.title
      from public.curriculum_main_competences mc
      where mc.subject_id = v_scope.subject_id
        and mc.is_published = true
        and (mc.display_order < v_scope.main_display_order
             or (mc.display_order = v_scope.main_display_order and mc.id < v_scope.main_competence_id))
      order by mc.display_order, mc.id
    loop
      if not public._is_main_competence_completed(p_learner_id, v_prev_main.id) then
        return jsonb_build_object(
          'unlocked', false,
          'reason', 'Complete the previous main competence first: ' || v_prev_main.title
        );
      end if;
    end loop;
  end if;

  -- Check preceding specific competences within the same main competence
  if v_scope.main_competence_id is not null and v_scope.specific_competence_id is not null then
    for v_prev_spec in
      select sc.id, sc.title
      from public.curriculum_specific_competences sc
      where sc.main_competence_id = v_scope.main_competence_id
        and sc.is_published = true
        and (sc.display_order < v_scope.specific_display_order
             or (sc.display_order = v_scope.specific_display_order and sc.id < v_scope.specific_competence_id))
      order by sc.display_order, sc.id
    loop
      if not public._is_specific_competence_completed(p_learner_id, v_prev_spec.id) then
        return jsonb_build_object(
          'unlocked', false,
          'reason', 'Complete the previous specific competence first: ' || v_prev_spec.title
        );
      end if;
    end loop;
  end if;

  -- Check preceding lessons within the same specific competence (or topic fallback)
  for v_prev_lesson in
    select l.id, l.title
    from public.lessons l
    where l.is_published = true
      and (
        (v_scope.specific_competence_id is not null and l.specific_competence_id = v_scope.specific_competence_id)
        or (v_scope.specific_competence_id is null and l.topic_id = v_scope.topic_id)
        or (v_scope.specific_competence_id is not null and l.specific_competence_id is null and l.topic_id = v_scope.topic_id)
      )
      and (l.display_order < v_scope.display_order
           or (l.display_order = v_scope.display_order and l.id < v_scope.lesson_id))
    order by l.display_order, l.id
  loop
    if not public._is_lesson_completed_for_learner(p_learner_id, v_prev_lesson.id) then
      return jsonb_build_object(
        'unlocked', false,
        'reason', 'Complete the previous lesson to unlock this lesson: ' || v_prev_lesson.title
      );
    end if;
  end loop;

  return jsonb_build_object('unlocked', true, 'reason', null);
end;
$$;

revoke all on function public._evaluate_lesson_unlock(uuid, uuid) from public, anon, authenticated;

-- 13. Public RPC: assert_lesson_unlocked_v1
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
  if not public.is_authorized_learner_access(p_learner_id, p_session_token) then
    raise exception 'Unauthorized learner access' using errcode = '42501';
  end if;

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

revoke all on function public.assert_lesson_unlocked_v1(uuid, uuid, text) from public, anon;
grant execute on function public.assert_lesson_unlocked_v1(uuid, uuid, text) to authenticated, anon;

-- 14. Public RPC: get_learner_sequential_path_v1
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
  if not public.is_authorized_learner_access(p_learner_id, p_session_token) then
    raise exception 'Unauthorized learner access' using errcode = '42501';
  end if;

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
    where mc.subject_id = p_subject_id
      and mc.is_published = true
    order by mc.display_order, mc.id
  loop
    v_main_done := public._is_main_competence_completed(p_learner_id, v_mc.id);
    v_spec_arr := '[]'::jsonb;
    v_spec_locked := v_main_locked;

    for v_sc in
      select sc.*
      from public.curriculum_specific_competences sc
      where sc.main_competence_id = v_mc.id
        and sc.is_published = true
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

revoke all on function public.get_learner_sequential_path_v1(uuid, uuid, text) from public, anon;
grant execute on function public.get_learner_sequential_path_v1(uuid, uuid, text) to authenticated, anon;

-- 15. Public RPC: record_lesson_stage_progress_v1
create or replace function public.record_lesson_stage_progress_v1(
  p_learner_id uuid,
  p_lesson_id uuid,
  p_stage_code text,
  p_completion_percent integer default null,
  p_assessment_attempt_id uuid default null,
  p_session_token text default null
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
  v_new_status text;
  v_new_percent integer := 0;
  v_score integer := null;
  v_stage_row public.learner_lesson_stage_progress;
  v_all_req_done boolean := false;
  v_comp_result jsonb := jsonb_build_object('specific_completed', false, 'main_completed', false);
  v_next_lesson_id uuid := null;
  v_existing_lp public.learner_progress;
begin
  -- Concurrency lock per (learner, lesson)
  perform pg_advisory_xact_lock(hashtext(p_learner_id::text || ':' || p_lesson_id::text));

  if p_stage_code not in ('content', 'activity', 'practice', 'assessment') then
    raise exception 'Invalid stage_code: %', p_stage_code using errcode = '22023';
  end if;

  -- Enforce auth, scope, publication, and strict sequential unlock order
  perform public.assert_lesson_unlocked_v1(p_learner_id, p_lesson_id, p_session_token);

  select * into v_req
  from public._effective_lesson_stage_requirements(p_lesson_id)
  where stage_code = p_stage_code;

  select * into v_scope from public._resolve_lesson_scope(p_lesson_id);

  if p_stage_code = 'assessment' then
    -- Assessment MUST come from a server-graded row in public.learner_assessment_attempts
    if p_assessment_attempt_id is null then
      raise exception 'Server-graded assessment_attempt_id is required' using errcode = '22023';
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
    v_new_percent := least(100, greatest(0, coalesce(p_completion_percent, 0)));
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
    assessment_score_percent, assessment_attempt_id, attempt_count,
    started_at, completed_at
  ) values (
    p_learner_id, p_lesson_id, p_stage_code, v_new_status, v_new_percent,
    v_score, p_assessment_attempt_id, 1,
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
    assessment_attempt_id = coalesce(excluded.assessment_attempt_id, public.learner_lesson_stage_progress.assessment_attempt_id),
    attempt_count = public.learner_lesson_stage_progress.attempt_count + 1,
    started_at = coalesce(public.learner_lesson_stage_progress.started_at, now()),
    completed_at = case
      when public.learner_lesson_stage_progress.status = 'COMPLETED' then public.learner_lesson_stage_progress.completed_at
      when excluded.status = 'COMPLETED' then now()
      else null
    end,
    updated_at = now()
  returning * into v_stage_row;

  -- Check if ALL required stages are now COMPLETED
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
    select * into v_existing_lp
    from public.learner_progress
    where learner_id = p_learner_id and lesson_id = p_lesson_id;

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

    -- Find next eligible lesson within the same specific competence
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
    -- Ensure learner_progress shows in_progress (never downgrading a legacy completed row)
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

revoke all on function public.record_lesson_stage_progress_v1(uuid, uuid, text, integer, uuid, text) from public, anon;
grant execute on function public.record_lesson_stage_progress_v1(uuid, uuid, text, integer, uuid, text) to authenticated, anon;

commit;
