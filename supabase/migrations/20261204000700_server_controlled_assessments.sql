begin;

create or replace function public.is_active_learner_session_for(
  p_learner_id uuid,
  p_session_token text
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.learner_sessions s
    join public.learner_profiles p on p.learner_id = s.learner_id
    where s.learner_id = p_learner_id
      and s.session_token_hash = public.hash_learner_secret('session_salt', p_session_token)
      and s.session_status = 'active'
      and s.expires_at > now()
      and p.access_status = 'active'
  );
$$;

create or replace function public.is_authorized_learner_access(
  p_learner_id uuid,
  p_session_token text default null
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select (
    auth.uid() is not null
    and (
      public.is_authorized_learner_parent(p_learner_id)
      or exists (
        select 1
        from public.learners l
        where l.id = p_learner_id
          and l.created_by_parent_user_id = auth.uid()
      )
    )
  ) or (
    p_session_token is not null
    and public.is_active_learner_session_for(p_learner_id, p_session_token)
  );
$$;

revoke all on function public.is_active_learner_session_for(uuid, text) from public, anon;
revoke all on function public.is_authorized_learner_access(uuid, text) from public, anon;
grant execute on function public.is_active_learner_session_for(uuid, text) to authenticated;
grant execute on function public.is_authorized_learner_access(uuid, text) to authenticated;

create or replace function public.can_access_learning_lesson_for_learner(
  p_lesson_id uuid,
  p_learner_id uuid,
  p_session_token text default null
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when auth.uid() is not null
      and public.is_authorized_learner_access(p_learner_id, p_session_token)
      then public.can_access_learning_lesson(p_lesson_id)
    else exists (
      select 1
      from public.learners learner
      join public.lessons lesson on lesson.id = p_lesson_id
      join public.topics topic on topic.id = lesson.topic_id
      join public.subjects subject on subject.id = topic.subject_id
      where learner.id = p_learner_id
        and public.is_active_learner_session_for(p_learner_id, p_session_token)
        and lesson.is_published
        and lesson.status = 'published'
        and topic.is_published
        and subject.is_published
        and (
          lesson.is_free_preview
          or public.has_active_parent_subscription(learner.created_by_parent_user_id)
        )
    )
  end;
$$;

revoke all on function public.can_access_learning_lesson_for_learner(uuid, uuid, text)
  from public, anon;
grant execute on function public.can_access_learning_lesson_for_learner(uuid, uuid, text)
  to authenticated;

create table public.learner_assessment_sessions (
  id uuid primary key default gen_random_uuid(),
  learner_id uuid not null references public.learners (id) on delete cascade,
  topic_id uuid not null references public.topics (id) on delete cascade,
  question_ids uuid[] not null check (cardinality(question_ids) > 0),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null,
  submitted_at timestamptz,
  unique (id, learner_id, topic_id)
);

create index learner_assessment_sessions_learner_idx
  on public.learner_assessment_sessions (learner_id, created_at desc);

alter table public.learner_assessment_sessions enable row level security;
revoke all on public.learner_assessment_sessions from public, anon, authenticated;

alter table public.learner_assessment_attempts
  add column assessment_session_id uuid
    references public.learner_assessment_sessions (id) on delete set null;

create unique index learner_assessment_attempts_session_unique_idx
  on public.learner_assessment_attempts (assessment_session_id)
  where assessment_session_id is not null;

revoke insert, update on public.learner_topic_mastery from authenticated;
drop policy if exists "Parents manage own learner topic mastery"
  on public.learner_topic_mastery;
grant select on public.learner_topic_mastery to authenticated;

create or replace function public.validate_question_bank_curriculum_alignment()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_subject record;
  v_topic record;
  v_lesson record;
  v_grade record;
  v_main record;
  v_specific record;
  v_version record;
begin
  select id, country_code, curriculum_id, education_level_id, grade_id
  into v_subject
  from public.subjects
  where id = new.subject_id;
  if not found then
    raise exception 'Question alignment error: subject % does not exist', new.subject_id
      using errcode = '23503';
  end if;

  select id, subject_id into v_topic
  from public.topics
  where id = new.topic_id;
  if not found then
    raise exception 'Question alignment error: topic % does not exist', new.topic_id
      using errcode = '23503';
  end if;
  if v_topic.subject_id <> new.subject_id then
    raise exception 'Question alignment error: topic % does not belong to subject %',
      new.topic_id, new.subject_id
      using errcode = '23514';
  end if;

  if new.country_code <> v_subject.country_code
     or new.curriculum_id <> v_subject.curriculum_id then
    raise exception 'Question alignment error: question country/curriculum does not match subject'
      using errcode = '23514';
  end if;

  if new.education_level_id is not null
     and new.education_level_id <> v_subject.education_level_id then
    raise exception 'Question alignment error: education level does not match subject'
      using errcode = '23514';
  end if;

  if new.grade_id is not null then
    select id, curriculum_id, education_level_id
    into v_grade
    from public.education_grades
    where id = new.grade_id;
    if not found
       or v_grade.curriculum_id <> v_subject.curriculum_id
       or v_grade.education_level_id <> v_subject.education_level_id
       or (v_subject.grade_id is not null and v_subject.grade_id <> new.grade_id) then
      raise exception 'Question alignment error: grade does not match subject'
        using errcode = '23514';
    end if;
  end if;

  if new.lesson_id is not null then
    select topic_id into v_lesson
    from public.lessons
    where id = new.lesson_id;
    if not found or v_lesson.topic_id <> new.topic_id then
      raise exception 'Question alignment error: lesson does not belong to topic'
        using errcode = '23514';
    end if;
  end if;

  if new.curriculum_version_id is not null then
    select curriculum_id into v_version
    from public.curriculum_versions
    where id = new.curriculum_version_id;
    if not found or v_version.curriculum_id <> new.curriculum_id then
      raise exception 'Question alignment error: curriculum version does not match question'
        using errcode = '23514';
    end if;
  end if;

  if new.main_competence_id is not null then
    select subject_id into v_main
    from public.curriculum_main_competences
    where id = new.main_competence_id;
    if not found or v_main.subject_id <> new.subject_id then
      raise exception 'Question alignment error: main competence does not match subject'
        using errcode = '23514';
    end if;
  end if;

  if new.specific_competence_id is not null then
    select main_competence_id, subject_id, topic_id
    into v_specific
    from public.curriculum_specific_competences
    where id = new.specific_competence_id;
    if not found or v_specific.subject_id <> new.subject_id then
      raise exception 'Question alignment error: specific competence does not match subject'
        using errcode = '23514';
    end if;
    if new.main_competence_id is null then
      new.main_competence_id := v_specific.main_competence_id;
    elsif new.main_competence_id <> v_specific.main_competence_id then
      raise exception 'Question alignment error: specific competence does not match main competence'
        using errcode = '23514';
    end if;
    if v_specific.topic_id is not null and v_specific.topic_id <> new.topic_id then
      raise exception 'Question alignment error: specific competence does not match topic'
        using errcode = '23514';
    end if;
  end if;

  return new;
end;
$$;

drop trigger if exists question_bank_validate_curriculum_alignment
  on public.question_bank;
create trigger question_bank_validate_curriculum_alignment
  before insert or update on public.question_bank
  for each row execute function public.validate_question_bank_curriculum_alignment();

drop function public.get_topic_assessment_questions(uuid, integer);
create function public.get_topic_assessment_questions(
  p_topic_id uuid,
  p_limit integer default 10,
  p_learner_id uuid default null,
  p_session_token text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_learner record;
  v_question_ids uuid[];
  v_assessment_id uuid;
  v_questions jsonb;
begin
  if p_learner_id is null then
    if auth.uid() is null then
      raise exception 'Authentication is required' using errcode = '28000';
    end if;
  else
    if not public.is_authorized_learner_access(p_learner_id, p_session_token) then
      raise exception 'Not authorized for this learner' using errcode = '42501';
    end if;

    select country_code, curriculum_id, education_level_id, grade_id
    into v_learner
    from public.learners
    where id = p_learner_id;

    if not exists (
      select 1
      from public.topics t
      join public.subjects s on s.id = t.subject_id
      where t.id = p_topic_id
        and t.is_published
        and s.is_published
        and s.country_code = v_learner.country_code
        and s.curriculum_id = v_learner.curriculum_id
        and s.education_level_id = v_learner.education_level_id
        and (s.grade_id is null or s.grade_id = v_learner.grade_id)
        and exists (
          select 1
          from public.lessons lesson
          where lesson.topic_id = t.id
            and lesson.is_published
            and lesson.status = 'published'
            and public.can_access_learning_lesson_for_learner(
              lesson.id, p_learner_id, p_session_token
            )
        )
    ) then
      raise exception 'Topic is not available in this learner curriculum'
        using errcode = '42501';
    end if;
  end if;

  select coalesce(array_agg(q.id order by q.display_order, q.created_at, q.id), '{}'::uuid[])
  into v_question_ids
  from (
    select qb.id, qb.display_order, qb.created_at
    from public.question_bank qb
    join public.topics t on t.id = qb.topic_id
    join public.subjects s on s.id = t.subject_id
    where qb.topic_id = p_topic_id
      and qb.is_published
      and qb.review_status = 'approved'
      and qb.question_type in (
        'multiple_choice',
        'true_false',
        'fill_in_the_blank',
        'matching',
        'short_answer'
      )
      and t.is_published
      and s.is_published
      and qb.subject_id = t.subject_id
      and qb.country_code = s.country_code
      and qb.curriculum_id = s.curriculum_id
      and (
        p_learner_id is null
        or qb.lesson_id is null
        or exists (
          select 1
          from public.lessons lesson
          where lesson.id = qb.lesson_id
            and lesson.topic_id = t.id
            and lesson.is_published
            and lesson.status = 'published'
            and public.can_access_learning_lesson_for_learner(
              lesson.id, p_learner_id, p_session_token
            )
        )
      )
    order by qb.display_order, qb.created_at, qb.id
    limit 10
  ) q;

  if cardinality(v_question_ids) = 0 then
    return '[]'::jsonb;
  end if;

  if p_learner_id is not null then
    insert into public.learner_assessment_sessions (
      learner_id, topic_id, question_ids, expires_at
    ) values (
      p_learner_id, p_topic_id, v_question_ids, now() + interval '7 days'
    )
    returning id into v_assessment_id;
  end if;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'id', q.id,
        'topic_id', q.topic_id,
        'lesson_id', q.lesson_id,
        'question_type', q.question_type,
        'difficulty_level', q.difficulty_level,
        'question_text', q.question_text,
        'options', q.options,
        'cognitive_tier', q.cognitive_tier,
        'display_order', q.display_order,
        'assessment_id', v_assessment_id
      )
      order by array_position(v_question_ids, q.id)
    ),
    '[]'::jsonb
  )
  into v_questions
  from public.question_bank q
  where q.id = any(v_question_ids);

  return v_questions;
end;
$$;

grant execute on function public.get_topic_assessment_questions(uuid, integer, uuid, text)
  to anon, authenticated;
revoke all on function public.get_topic_assessment_questions(uuid, integer, uuid, text)
  from public;

drop function public.submit_assessment_attempt(uuid, uuid, jsonb);
create function public.submit_assessment_attempt(
  p_learner_id uuid,
  p_topic_id uuid,
  p_answers jsonb,
  p_assessment_id uuid default null,
  p_session_token text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_learner record;
  v_session public.learner_assessment_sessions;
  v_answer_ids uuid[];
  v_total integer;
  v_correct integer := 0;
  v_score_percent integer;
  v_passed boolean;
  v_results jsonb := '[]'::jsonb;
  v_item jsonb;
  v_q_id uuid;
  v_ans jsonb;
  v_q record;
  v_is_correct boolean;
  v_ans_str text;
  v_expected_str text;
  v_pair record;
  v_match_all boolean;
  v_mastery text;
  v_assessment_attempt_id uuid;
begin
  if not public.is_authorized_learner_access(p_learner_id, p_session_token) then
    raise exception 'Authorized learner access is required' using errcode = '42501';
  end if;

  if p_answers is null
     or jsonb_typeof(p_answers) <> 'array'
     or jsonb_array_length(p_answers) = 0 then
    raise exception 'Answers array is required and cannot be empty' using errcode = '22023';
  end if;

  select * into v_session
  from public.learner_assessment_sessions
  where id = p_assessment_id
    and learner_id = p_learner_id
    and topic_id = p_topic_id
  for update;

  if not found or v_session.submitted_at is not null or v_session.expires_at <= now() then
    raise exception 'Assessment session is missing, expired, or already submitted'
      using errcode = '22023';
  end if;

  select country_code, curriculum_id, education_level_id, grade_id
  into v_learner
  from public.learners
  where id = p_learner_id;

  if not exists (
    select 1
    from public.topics t
    join public.subjects s on s.id = t.subject_id
    where t.id = p_topic_id
      and t.is_published
      and s.is_published
      and s.country_code = v_learner.country_code
      and s.curriculum_id = v_learner.curriculum_id
      and s.education_level_id = v_learner.education_level_id
      and (s.grade_id is null or s.grade_id = v_learner.grade_id)
      and exists (
        select 1
        from public.lessons lesson
        where lesson.topic_id = t.id
          and lesson.is_published
          and lesson.status = 'published'
          and public.can_access_learning_lesson_for_learner(
            lesson.id, p_learner_id, p_session_token
          )
      )
  ) then
    raise exception 'Topic is not available in this learner curriculum'
      using errcode = '42501';
  end if;

  v_total := jsonb_array_length(p_answers);
  select array_agg((item ->> 'question_id')::uuid order by ordinality)
  into v_answer_ids
  from jsonb_array_elements(p_answers) with ordinality as answers(item, ordinality);

  if cardinality(v_answer_ids) <> cardinality(v_session.question_ids)
     or cardinality(v_answer_ids) <> (
       select count(distinct answer_id)::integer
       from unnest(v_answer_ids) as provided(answer_id)
     )
     or exists (
       select 1
       from unnest(v_answer_ids) as provided(answer_id)
       where answer_id is null
          or not (answer_id = any(v_session.question_ids))
     )
     or exists (
       select 1
       from unnest(v_session.question_ids) as expected(question_id)
       where not (question_id = any(v_answer_ids))
     ) then
    raise exception 'Answers must contain each server-selected question exactly once'
      using errcode = '22023';
  end if;

  if exists (
    select 1
    from unnest(v_session.question_ids) as selected(question_id)
    left join public.question_bank q
      on q.id = selected.question_id
     and q.topic_id = p_topic_id
     and q.is_published
     and q.review_status = 'approved'
     and (
       q.lesson_id is null
       or exists (
         select 1
         from public.lessons lesson
         where lesson.id = q.lesson_id
           and lesson.topic_id = p_topic_id
           and lesson.is_published
           and lesson.status = 'published'
           and public.can_access_learning_lesson_for_learner(
             lesson.id, p_learner_id, p_session_token
           )
       )
     )
    where q.id is null
  ) then
    raise exception 'Assessment question set is no longer available'
      using errcode = '22023';
  end if;

  for v_item in select * from jsonb_array_elements(p_answers) loop
    v_q_id := (v_item ->> 'question_id')::uuid;
    v_ans := v_item -> 'answer';

    select * into v_q
    from public.question_bank
    where id = v_q_id
      and topic_id = p_topic_id
      and is_published
      and review_status = 'approved';

    if not found then
      raise exception 'Question % is unavailable for this topic', v_q_id
        using errcode = '22023';
    end if;

    v_is_correct := false;

    case v_q.question_type
      when 'multiple_choice' then
        if jsonb_typeof(v_ans) = 'number' and jsonb_typeof(v_q.correct_answer) = 'number' then
          v_is_correct := (v_ans::int = v_q.correct_answer::int);
        else
          v_is_correct := (btrim(v_ans::text, '" ') = btrim(v_q.correct_answer::text, '" '));
        end if;
      when 'true_false' then
        if jsonb_typeof(v_ans) = 'boolean' and jsonb_typeof(v_q.correct_answer) = 'boolean' then
          v_is_correct := (v_ans::boolean = v_q.correct_answer::boolean);
        else
          v_ans_str := lower(btrim(v_ans::text, '" '));
          v_expected_str := lower(btrim(v_q.correct_answer::text, '" '));
          v_is_correct := (
            v_ans_str = v_expected_str
            or (
              v_ans_str in ('true', 'kweli', 't', 'yes')
              and v_expected_str in ('true', 'kweli', 't', 'yes')
            )
            or (
              v_ans_str in ('false', 'si kweli', 'f', 'no')
              and v_expected_str in ('false', 'si kweli', 'f', 'no')
            )
          );
        end if;
      when 'fill_in_the_blank', 'short_answer' then
        v_ans_str := lower(regexp_replace(btrim(v_ans::text, '" '), '\s+', ' ', 'g'));
        if jsonb_typeof(v_q.correct_answer) = 'array' then
          v_is_correct := exists (
            select 1
            from jsonb_array_elements_text(v_q.correct_answer) expected_alt
            where lower(regexp_replace(btrim(expected_alt), '\s+', ' ', 'g')) = v_ans_str
          );
        else
          v_expected_str := lower(regexp_replace(btrim(v_q.correct_answer::text, '" '), '\s+', ' ', 'g'));
          v_is_correct := (v_ans_str = v_expected_str);
        end if;
      when 'matching' then
        if jsonb_typeof(v_ans) = 'object' and jsonb_typeof(v_q.correct_answer) = 'object' then
          v_match_all := true;
          for v_pair in select key, value from jsonb_each_text(v_q.correct_answer) loop
            if (v_ans ->> v_pair.key) is distinct from v_pair.value then
              v_match_all := false;
            end if;
          end loop;
          v_is_correct := v_match_all;
        end if;
      else
        raise exception 'Unsupported assessment question type: %', v_q.question_type
          using errcode = '22023';
    end case;

    if v_is_correct then
      v_correct := v_correct + 1;
    end if;

    v_results := v_results || jsonb_build_object(
      'question_id', v_q.id,
      'question_type', v_q.question_type,
      'is_correct', v_is_correct,
      'user_answer', v_ans,
      'correct_answer', v_q.correct_answer,
      'explanation', coalesce(v_q.explanation, '')
    );
  end loop;

  v_score_percent := round((v_correct::numeric * 100.0) / v_total)::integer;
  v_passed := v_score_percent >= 70;

  insert into public.learner_assessment_attempts (
    learner_id, topic_id, score_percent, total_questions, correct_count,
    passed, results_detail, assessment_session_id
  ) values (
    p_learner_id, p_topic_id, v_score_percent, v_total, v_correct,
    v_passed, v_results, p_assessment_id
  )
  returning id into v_assessment_attempt_id;

  insert into public.learner_topic_mastery (
    learner_id, topic_id, mastery_status, accuracy_rate,
    quizzes_attempted, best_score_percent, last_practiced_at
  ) values (
    p_learner_id,
    p_topic_id,
    case when v_score_percent >= 60 then 'proficient' else 'in_progress' end,
    v_score_percent::numeric(5, 2),
    1,
    v_score_percent,
    now()
  )
  on conflict (learner_id, topic_id) do update
  set quizzes_attempted = public.learner_topic_mastery.quizzes_attempted + 1,
      accuracy_rate = round(
        (
          (public.learner_topic_mastery.accuracy_rate * public.learner_topic_mastery.quizzes_attempted)
          + v_score_percent
        ) / (public.learner_topic_mastery.quizzes_attempted + 1),
        2
      ),
      best_score_percent = greatest(public.learner_topic_mastery.best_score_percent, v_score_percent),
      mastery_status = case
        when greatest(public.learner_topic_mastery.best_score_percent, v_score_percent) >= 85
          and (public.learner_topic_mastery.quizzes_attempted + 1) >= 2 then 'mastered'
        when greatest(public.learner_topic_mastery.best_score_percent, v_score_percent) >= 60 then 'proficient'
        else 'in_progress'
      end,
      last_practiced_at = now(),
      updated_at = now()
  returning mastery_status into v_mastery;

  update public.learner_assessment_sessions
  set submitted_at = now()
  where id = p_assessment_id;

  return jsonb_build_object(
    'assessment_attempt_id', v_assessment_attempt_id,
    'assessment_id', p_assessment_id,
    'score_percent', v_score_percent,
    'passed', v_passed,
    'total_questions', v_total,
    'correct_count', v_correct,
    'mastery_status', v_mastery,
    'results', v_results
  );
end;
$$;

revoke all on function public.submit_assessment_attempt(uuid, uuid, jsonb, uuid, text)
  from public;
grant execute on function public.submit_assessment_attempt(uuid, uuid, jsonb, uuid, text)
  to anon, authenticated;

commit;
