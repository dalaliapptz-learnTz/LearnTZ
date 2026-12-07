begin;

create or replace function public.get_learner_learning_catalog_for_session(
  p_learner_id uuid,
  p_session_token text
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_learner public.learners;
  v_subjects jsonb;
  v_topics jsonb;
  v_lessons jsonb;
  v_progress jsonb;
  v_summary jsonb;
  v_total integer;
  v_completed integer;
  v_in_progress integer;
  v_average_score integer;
  v_total_topics integer;
  v_mastered_topics integer;
  v_proficient_topics integer;
  v_in_progress_topics integer;
  v_mastery_percent integer;
  v_has_subscription boolean;
begin
  if not public.is_active_learner_session_for(p_learner_id, p_session_token) then
    raise exception 'Invalid or expired learner session' using errcode = '42501';
  end if;

  select * into v_learner
  from public.learners
  where id = p_learner_id;

  select coalesce(jsonb_agg(jsonb_build_object(
    'id', subject.id,
    'country_code', subject.country_code,
    'curriculum_id', subject.curriculum_id,
    'education_level_id', subject.education_level_id,
    'grade_id', subject.grade_id,
    'code', subject.code,
    'name', subject.name,
    'description', subject.description,
    'display_order', subject.display_order
  ) order by subject.display_order, subject.name), '[]'::jsonb)
  into v_subjects
  from public.subjects subject
  where subject.is_published
    and subject.country_code = v_learner.country_code
    and subject.curriculum_id = v_learner.curriculum_id
    and subject.education_level_id = v_learner.education_level_id
    and (subject.grade_id is null or subject.grade_id = v_learner.grade_id)
    and exists (
      select 1
      from public.topics topic
      join public.lessons lesson on lesson.topic_id = topic.id
      where topic.subject_id = subject.id
        and topic.is_published
        and lesson.is_published
        and lesson.status = 'published'
        and public.can_access_learning_lesson_for_learner(
          lesson.id, p_learner_id, p_session_token
        )
    );

  select coalesce(jsonb_agg(jsonb_build_object(
    'id', topic.id,
    'subject_id', topic.subject_id,
    'title', topic.title,
    'summary', topic.summary,
    'display_order', topic.display_order
  ) order by topic.display_order, topic.title), '[]'::jsonb)
  into v_topics
  from public.topics topic
  join public.subjects subject on subject.id = topic.subject_id
  where topic.is_published
    and subject.is_published
    and subject.country_code = v_learner.country_code
    and subject.curriculum_id = v_learner.curriculum_id
    and subject.education_level_id = v_learner.education_level_id
    and (subject.grade_id is null or subject.grade_id = v_learner.grade_id)
    and exists (
      select 1
      from public.lessons lesson
      where lesson.topic_id = topic.id
        and lesson.is_published
        and lesson.status = 'published'
        and public.can_access_learning_lesson_for_learner(
          lesson.id, p_learner_id, p_session_token
        )
    );

  select coalesce(jsonb_agg(to_jsonb(lesson)
    order by subject.display_order, topic.display_order, lesson.display_order, lesson.title),
    '[]'::jsonb)
  into v_lessons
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
    and (subject.grade_id is null or subject.grade_id = v_learner.grade_id)
    and public.can_access_learning_lesson_for_learner(
      lesson.id, p_learner_id, p_session_token
    );

  select coalesce(jsonb_agg(to_jsonb(progress)), '[]'::jsonb)
  into v_progress
  from public.learner_progress progress
  where progress.learner_id = p_learner_id
    and exists (
      select 1
      from public.lessons lesson
      join public.topics topic on topic.id = lesson.topic_id
      join public.subjects subject on subject.id = topic.subject_id
      where lesson.id = progress.lesson_id
        and lesson.is_published
        and lesson.status = 'published'
        and topic.is_published
        and subject.is_published
        and subject.country_code = v_learner.country_code
        and subject.curriculum_id = v_learner.curriculum_id
        and subject.education_level_id = v_learner.education_level_id
        and (subject.grade_id is null or subject.grade_id = v_learner.grade_id)
        and public.can_access_learning_lesson_for_learner(
          lesson.id, p_learner_id, p_session_token
        )
    );

  select
    count(*)::integer,
    count(progress.id) filter (where progress.status = 'completed')::integer,
    count(progress.id) filter (where progress.status = 'in_progress')::integer,
    coalesce(round(avg(progress.best_quiz_score_percent)), 0)::integer
  into v_total, v_completed, v_in_progress, v_average_score
  from public.lessons lesson
  join public.topics topic on topic.id = lesson.topic_id
  join public.subjects subject on subject.id = topic.subject_id
  left join public.learner_progress progress
    on progress.lesson_id = lesson.id
   and progress.learner_id = p_learner_id
  where lesson.is_published
    and lesson.status = 'published'
    and topic.is_published
    and subject.is_published
    and subject.country_code = v_learner.country_code
    and subject.curriculum_id = v_learner.curriculum_id
    and subject.education_level_id = v_learner.education_level_id
    and (subject.grade_id is null or subject.grade_id = v_learner.grade_id)
    and public.can_access_learning_lesson_for_learner(
      lesson.id, p_learner_id, p_session_token
    );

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

  v_mastery_percent := case
    when v_total_topics = 0 then 0
    else least(100, greatest(0, round(
      (
        v_mastered_topics::numeric
        + v_proficient_topics * 0.7
        + v_in_progress_topics * 0.3
      ) / v_total_topics * 100
    )::integer))
  end;
  v_has_subscription := public.has_active_parent_subscription(
    v_learner.created_by_parent_user_id
  );
  v_summary := jsonb_build_object(
    'learner_id', p_learner_id,
    'total_lessons', v_total,
    'completed_lessons', v_completed,
    'in_progress_lessons', v_in_progress,
    'average_quiz_score_percent', v_average_score,
    'mastery_percent', v_mastery_percent,
    'has_active_subscription', v_has_subscription
  );

  return jsonb_build_object(
    'subjects', v_subjects,
    'topics', v_topics,
    'lessons', v_lessons,
    'progress', v_progress,
    'summary', v_summary
  );
end;
$$;

revoke all on function public.get_learner_learning_catalog_for_session(uuid, text)
  from public, authenticated;
grant execute on function public.get_learner_learning_catalog_for_session(uuid, text)
  to anon, authenticated;

create or replace function public.get_lesson_interactive_content_for_session(
  p_learner_id uuid,
  p_lesson_id uuid,
  p_session_token text
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_lesson public.lessons;
begin
  if not public.is_active_learner_session_for(p_learner_id, p_session_token) then
    raise exception 'Invalid or expired learner session' using errcode = '42501';
  end if;
  if not public.is_learner_lesson_in_scope(p_learner_id, p_lesson_id)
     or not public.can_access_learning_lesson_for_learner(
       p_lesson_id, p_learner_id, p_session_token
     ) then
    raise exception 'Lesson is unavailable for this learner'
      using errcode = '42501';
  end if;

  select lesson.* into v_lesson
  from public.lessons lesson
  join public.topics topic on topic.id = lesson.topic_id
  join public.subjects subject on subject.id = topic.subject_id
  where lesson.id = p_lesson_id
    and lesson.is_published
    and lesson.status = 'published'
    and topic.is_published
    and subject.is_published;

  if not found then
    raise exception 'Lesson is unavailable' using errcode = '22023';
  end if;

  return to_jsonb(v_lesson);
end;
$$;

revoke all on function public.get_lesson_interactive_content_for_session(uuid, uuid, text)
  from public, authenticated;
grant execute on function public.get_lesson_interactive_content_for_session(uuid, uuid, text)
  to anon, authenticated;

create or replace function public.get_lesson_practice_quiz_for_session(
  p_learner_id uuid,
  p_lesson_id uuid,
  p_session_token text
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_quiz public.quizzes;
  v_sanitized jsonb;
begin
  if not public.is_active_learner_session_for(p_learner_id, p_session_token) then
    raise exception 'Invalid or expired learner session' using errcode = '42501';
  end if;
  if not public.is_learner_lesson_in_scope(p_learner_id, p_lesson_id)
     or not public.can_access_learning_lesson_for_learner(
       p_lesson_id, p_learner_id, p_session_token
     ) then
    raise exception 'Lesson is unavailable for this learner'
      using errcode = '42501';
  end if;

  select * into v_quiz
  from public.quizzes
  where lesson_id = p_lesson_id
    and is_published;

  if not found then
    return null;
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
    'id', question ->> 'id',
    'prompt', question ->> 'prompt',
    'options', question -> 'options'
  )), '[]'::jsonb)
  into v_sanitized
  from jsonb_array_elements(v_quiz.questions) question;

  return jsonb_build_object(
    'id', v_quiz.id,
    'lesson_id', v_quiz.lesson_id,
    'title', v_quiz.title,
    'pass_score_percent', v_quiz.pass_score_percent,
    'questions', v_sanitized
  );
end;
$$;

revoke all on function public.get_lesson_practice_quiz_for_session(uuid, uuid, text)
  from public, authenticated;
grant execute on function public.get_lesson_practice_quiz_for_session(uuid, uuid, text)
  to anon, authenticated;

create or replace function public.submit_learner_quiz_attempt_for_session(
  p_learner_id uuid,
  p_quiz_id uuid,
  p_selected_indices integer[],
  p_session_token text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_quiz public.quizzes;
  v_total integer;
  v_correct integer := 0;
  v_idx integer;
  v_question jsonb;
  v_selected integer;
  v_expected integer;
  v_score_percent integer;
  v_passed boolean;
  v_progress public.learner_progress;
  v_results jsonb := '[]'::jsonb;
  v_device_id uuid;
begin
  if not public.is_active_learner_session_for(p_learner_id, p_session_token) then
    raise exception 'Invalid or expired learner session' using errcode = '42501';
  end if;

  select quiz.* into v_quiz
  from public.quizzes quiz
  join public.lessons lesson on lesson.id = quiz.lesson_id
  where quiz.id = p_quiz_id
    and quiz.is_published
    and lesson.is_published
    and lesson.status = 'published';

  if not found then
    raise exception 'Quiz is unavailable' using errcode = '22023';
  end if;
  if not public.is_learner_lesson_in_scope(p_learner_id, v_quiz.lesson_id)
     or not public.can_access_learning_lesson_for_learner(
       v_quiz.lesson_id, p_learner_id, p_session_token
     ) then
    raise exception 'Lesson is unavailable for this learner'
      using errcode = '42501';
  end if;

  v_total := jsonb_array_length(v_quiz.questions);
  if v_total = 0
     or p_selected_indices is null
     or array_length(p_selected_indices, 1) is distinct from v_total then
    raise exception 'All quiz questions must be answered' using errcode = '22023';
  end if;

  for v_idx in 1..v_total loop
    v_question := v_quiz.questions -> (v_idx - 1);
    v_selected := p_selected_indices[v_idx];
    v_expected := (v_question ->> 'correct_index')::integer;
    if v_selected is null
       or v_selected < 0
       or v_selected >= jsonb_array_length(v_question -> 'options') then
      raise exception 'A quiz answer is outside the available options'
        using errcode = '22023';
    end if;
    if v_selected = v_expected then
      v_correct := v_correct + 1;
    end if;
    v_results := v_results || jsonb_build_object(
      'question_id', v_question ->> 'id',
      'selected_index', v_selected,
      'correct_index', v_expected,
      'is_correct', v_selected = v_expected,
      'explanation', coalesce(v_question ->> 'explanation', '')
    );
  end loop;

  v_score_percent := round(v_correct::numeric * 100 / v_total)::integer;
  v_passed := v_score_percent >= v_quiz.pass_score_percent;

  select device_id into v_device_id
  from public.learner_sessions
  where learner_id = p_learner_id
    and session_token_hash = public.hash_learner_secret('session_salt', p_session_token)
    and session_status = 'active';

  insert into public.learner_progress (
    learner_id, lesson_id, status, reading_progress_percent,
    best_quiz_score_percent, last_quiz_answers, attempts_count,
    completed_at, last_accessed_at, completion_source,
    completion_verification, completion_declared_at, completion_device_id,
    last_source_device_id, last_client_recorded_at
  ) values (
    p_learner_id,
    v_quiz.lesson_id,
    case when v_passed then 'completed' else 'in_progress' end,
    case when v_passed then 100 else 50 end,
    v_score_percent,
    to_jsonb(p_selected_indices),
    1,
    case when v_passed then now() else null end,
    now(),
    case when v_passed then 'quiz' else null end,
    case when v_passed then 'assessment_verified' else null end,
    case when v_passed then now() else null end,
    case when v_passed then v_device_id else null end,
    v_device_id,
    now()
  )
  on conflict (learner_id, lesson_id) do update
  set best_quiz_score_percent = greatest(
        coalesce(public.learner_progress.best_quiz_score_percent, 0),
        excluded.best_quiz_score_percent
      ),
      last_quiz_answers = excluded.last_quiz_answers,
      attempts_count = public.learner_progress.attempts_count + 1,
      reading_progress_percent = case
        when v_passed then 100
        else greatest(public.learner_progress.reading_progress_percent, 50)
      end,
      status = case
        when public.learner_progress.status = 'completed' or v_passed then 'completed'
        else 'in_progress'
      end,
      completed_at = coalesce(
        public.learner_progress.completed_at,
        excluded.completed_at
      ),
      completion_source = case
        when v_passed then 'quiz'
        else public.learner_progress.completion_source
      end,
      completion_verification = case
        when v_passed then 'assessment_verified'
        else public.learner_progress.completion_verification
      end,
      completion_declared_at = case
        when v_passed then now()
        else public.learner_progress.completion_declared_at
      end,
      completion_device_id = case
        when v_passed then v_device_id
        else public.learner_progress.completion_device_id
      end,
      last_source_device_id = v_device_id,
      last_client_recorded_at = now(),
      last_accessed_at = now()
  returning * into v_progress;

  return jsonb_build_object(
    'quiz_id', v_quiz.id,
    'lesson_id', v_quiz.lesson_id,
    'score_percent', v_score_percent,
    'correct_count', v_correct,
    'total_questions', v_total,
    'passed', v_passed,
    'pass_score_percent', v_quiz.pass_score_percent,
    'best_quiz_score_percent', v_progress.best_quiz_score_percent,
    'lesson_status', v_progress.status,
    'attempts_count', v_progress.attempts_count,
    'results', v_results
  );
end;
$$;

revoke all on function public.submit_learner_quiz_attempt_for_session(uuid, uuid, integer[], text)
  from public, authenticated;
grant execute on function public.submit_learner_quiz_attempt_for_session(uuid, uuid, integer[], text)
  to anon, authenticated;

commit;
