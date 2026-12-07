begin;

create or replace function public.has_active_learner_subscription_for_session(
  p_learner_id uuid,
  p_session_token text
)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not public.is_active_learner_session_for(p_learner_id, p_session_token) then
    raise exception 'Invalid or expired learner session' using errcode = '42501';
  end if;

  return exists (
    select 1
    from public.learners learner
    join public.parent_subscriptions subscription
      on subscription.parent_user_id = learner.created_by_parent_user_id
    where learner.id = p_learner_id
      and subscription.status = 'active'
      and (
        subscription.current_period_end is null
        or subscription.current_period_end > now()
      )
  );
end;
$$;

revoke all on function public.has_active_learner_subscription_for_session(uuid, text)
  from public, anon, authenticated;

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
          or public.has_active_learner_subscription_for_session(
            p_learner_id, p_session_token
          )
        )
    )
  end;
$$;

revoke all on function public.can_access_learning_lesson_for_learner(uuid, uuid, text)
  from public, anon;
grant execute on function public.can_access_learning_lesson_for_learner(uuid, uuid, text)
  to authenticated;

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
  v_has_subscription := public.has_active_learner_subscription_for_session(
    p_learner_id, p_session_token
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

commit;
