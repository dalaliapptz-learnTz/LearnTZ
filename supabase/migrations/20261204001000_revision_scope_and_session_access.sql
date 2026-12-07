begin;

create or replace function public._get_learner_revision_overview_for_context(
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
  v_total_topics integer := 0;
  v_proficient_topics integer := 0;
  v_mastered_topics integer := 0;
  v_readiness_index integer := 0;
  v_weak_topics jsonb := '[]'::jsonb;
  v_flashcard_decks_count integer := 0;
  v_resources_count integer := 0;
begin
  if not public.is_authorized_learner_access(p_learner_id, p_session_token) then
    raise exception 'Authorized learner access is required' using errcode = '42501';
  end if;

  select * into v_learner
  from public.learners
  where id = p_learner_id;
  if not found then
    raise exception 'Learner not found' using errcode = 'P0002';
  end if;

  select count(topic.id)::integer
  into v_total_topics
  from public.topics topic
  join public.subjects subject on subject.id = topic.subject_id
  where topic.is_published
    and subject.is_published
    and subject.country_code = v_learner.country_code
    and subject.curriculum_id = v_learner.curriculum_id
    and subject.education_level_id = v_learner.education_level_id
    and (subject.grade_id is null or subject.grade_id = v_learner.grade_id);

  select
    count(*) filter (where mastery.mastery_status = 'proficient')::integer,
    count(*) filter (where mastery.mastery_status = 'mastered')::integer
  into v_proficient_topics, v_mastered_topics
  from public.learner_topic_mastery mastery
  join public.topics topic on topic.id = mastery.topic_id
  join public.subjects subject on subject.id = topic.subject_id
  where mastery.learner_id = p_learner_id
    and topic.is_published
    and subject.is_published
    and subject.country_code = v_learner.country_code
    and subject.curriculum_id = v_learner.curriculum_id
    and subject.education_level_id = v_learner.education_level_id
    and (subject.grade_id is null or subject.grade_id = v_learner.grade_id);

  if v_total_topics > 0 then
    v_readiness_index := least(100, greatest(0, round(
      (
        v_proficient_topics * 0.7
        + v_mastered_topics
      ) / v_total_topics::numeric * 100
    )::integer));
  end if;

  select coalesce(jsonb_agg(
    jsonb_build_object(
      'topic_id', weak.topic_id,
      'topic_title', weak.topic_title,
      'subject_id', weak.subject_id,
      'subject_name', weak.subject_name,
      'accuracy_rate', weak.accuracy_rate,
      'quizzes_attempted', weak.quizzes_attempted,
      'mastery_status', weak.mastery_status
    ) order by weak.accuracy_rate asc, weak.quizzes_attempted asc
  ), '[]'::jsonb)
  into v_weak_topics
  from (
    select
      topic.id as topic_id,
      topic.title as topic_title,
      subject.id as subject_id,
      subject.name as subject_name,
      coalesce(mastery.accuracy_rate, 0.00) as accuracy_rate,
      coalesce(mastery.quizzes_attempted, 0) as quizzes_attempted,
      coalesce(mastery.mastery_status, 'not_started') as mastery_status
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
      and (subject.grade_id is null or subject.grade_id = v_learner.grade_id)
      and (
        mastery.mastery_status is null
        or mastery.mastery_status in ('in_progress', 'proficient')
        or mastery.accuracy_rate < 75.00
      )
      and exists (
        select 1
        from public.lessons lesson
        where lesson.topic_id = topic.id
          and lesson.is_published
          and lesson.status = 'published'
          and public.is_learner_lesson_in_scope(p_learner_id, lesson.id)
          and public.can_access_learning_lesson_for_learner(
            lesson.id, p_learner_id, p_session_token
          )
      )
    order by coalesce(mastery.accuracy_rate, 0.00),
      coalesce(mastery.quizzes_attempted, 0)
    limit 10
  ) weak;

  select count(*)::integer
  into v_flashcard_decks_count
  from public.flashcard_decks deck
  join public.subjects subject on subject.id = deck.subject_id
  where deck.is_published
    and subject.is_published
    and deck.country_code = v_learner.country_code
    and deck.curriculum_id = v_learner.curriculum_id
    and subject.country_code = v_learner.country_code
    and subject.education_level_id = v_learner.education_level_id
    and (subject.grade_id is null or subject.grade_id = v_learner.grade_id);

  select count(*)::integer
  into v_resources_count
  from public.learning_resources resource
  join public.subjects subject on subject.id = resource.subject_id
  where resource.is_published
    and subject.is_published
    and resource.country_code = v_learner.country_code
    and resource.curriculum_id = v_learner.curriculum_id
    and (resource.education_level_id is null
      or resource.education_level_id = v_learner.education_level_id)
    and (resource.grade_id is null or resource.grade_id = v_learner.grade_id)
    and subject.education_level_id = v_learner.education_level_id
    and (subject.grade_id is null or subject.grade_id = v_learner.grade_id);

  return jsonb_build_object(
    'learner_id', p_learner_id,
    'curriculum_id', v_learner.curriculum_id,
    'readiness_index', v_readiness_index,
    'total_curriculum_topics', v_total_topics,
    'proficient_topics_count', v_proficient_topics,
    'mastered_topics_count', v_mastered_topics,
    'weak_topics', v_weak_topics,
    'flashcard_decks_count', v_flashcard_decks_count,
    'learning_resources_count', v_resources_count
  );
end;
$$;

revoke all on function public._get_learner_revision_overview_for_context(uuid, text)
  from public, anon, authenticated;

create or replace function public.get_learner_revision_overview(p_learner_id uuid)
returns jsonb
language plpgsql
stable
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
  return public._get_learner_revision_overview_for_context(p_learner_id, null);
end;
$$;

revoke all on function public.get_learner_revision_overview(uuid) from public, anon;
grant execute on function public.get_learner_revision_overview(uuid) to authenticated;

create or replace function public.get_learner_revision_overview_for_session(
  p_learner_id uuid,
  p_session_token text
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not public.is_active_learner_session_for(p_learner_id, p_session_token) then
    raise exception 'Invalid or expired learner session' using errcode = '42501';
  end if;
  return public._get_learner_revision_overview_for_context(
    p_learner_id, p_session_token
  );
end;
$$;

revoke all on function public.get_learner_revision_overview_for_session(uuid, text)
  from public, authenticated;
grant execute on function public.get_learner_revision_overview_for_session(uuid, text)
  to anon, authenticated;

create or replace function public._get_weak_topic_drill_questions_for_context(
  p_learner_id uuid,
  p_limit integer,
  p_session_token text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_learner public.learners;
  v_questions jsonb;
  v_limit integer := least(greatest(1, coalesce(p_limit, 10)), 50);
begin
  if not public.is_authorized_learner_access(p_learner_id, p_session_token) then
    raise exception 'Authorized learner access is required' using errcode = '42501';
  end if;

  select * into v_learner
  from public.learners
  where id = p_learner_id;
  if not found then
    raise exception 'Learner not found' using errcode = 'P0002';
  end if;

  with weak_topics as (
    select topic.id as topic_id
    from public.topics topic
    join public.subjects subject on subject.id = topic.subject_id
    left join public.learner_topic_mastery mastery
      on mastery.topic_id = topic.id
     and mastery.learner_id = p_learner_id
    where subject.country_code = v_learner.country_code
      and subject.curriculum_id = v_learner.curriculum_id
      and subject.education_level_id = v_learner.education_level_id
      and (subject.grade_id is null or subject.grade_id = v_learner.grade_id)
      and subject.is_published
      and topic.is_published
      and exists (
        select 1
        from public.lessons lesson
        where lesson.topic_id = topic.id
          and lesson.is_published
          and lesson.status = 'published'
          and public.is_learner_lesson_in_scope(p_learner_id, lesson.id)
          and public.can_access_learning_lesson_for_learner(
            lesson.id, p_learner_id, p_session_token
          )
      )
    order by coalesce(mastery.accuracy_rate, 0.0),
      coalesce(mastery.quizzes_attempted, 0)
    limit 5
  )
  select coalesce(jsonb_agg(
    jsonb_build_object(
      'id', question.id,
      'topic_id', question.topic_id,
      'lesson_id', question.lesson_id,
      'question_type', question.question_type,
      'difficulty_level', question.difficulty_level,
      'question_text', question.question_text,
      'options', question.options,
      'cognitive_tier', question.cognitive_tier,
      'display_order', question.display_order
    ) order by question.display_order, question.created_at
  ), '[]'::jsonb)
  into v_questions
  from (
    select bank.*
    from public.question_bank bank
    join weak_topics weak on weak.topic_id = bank.topic_id
    where bank.is_published
      and bank.review_status = 'approved'
      and (
        bank.lesson_id is null
        or (
          public.is_learner_lesson_in_scope(p_learner_id, bank.lesson_id)
          and public.can_access_learning_lesson_for_learner(
            bank.lesson_id, p_learner_id, p_session_token
          )
        )
      )
    order by bank.display_order, bank.created_at
    limit v_limit
  ) question;

  return v_questions;
end;
$$;

revoke all on function public._get_weak_topic_drill_questions_for_context(uuid, integer, text)
  from public, anon, authenticated;

create or replace function public.get_weak_topic_drill_questions(
  p_learner_id uuid,
  p_limit integer default 10
)
returns jsonb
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
  return public._get_weak_topic_drill_questions_for_context(
    p_learner_id, p_limit, null
  );
end;
$$;

revoke all on function public.get_weak_topic_drill_questions(uuid, integer)
  from public, anon;
grant execute on function public.get_weak_topic_drill_questions(uuid, integer)
  to authenticated;

create or replace function public.get_weak_topic_drill_questions_for_session(
  p_learner_id uuid,
  p_limit integer,
  p_session_token text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.is_active_learner_session_for(p_learner_id, p_session_token) then
    raise exception 'Invalid or expired learner session' using errcode = '42501';
  end if;
  return public._get_weak_topic_drill_questions_for_context(
    p_learner_id, p_limit, p_session_token
  );
end;
$$;

revoke all on function public.get_weak_topic_drill_questions_for_session(uuid, integer, text)
  from public, authenticated;
grant execute on function public.get_weak_topic_drill_questions_for_session(uuid, integer, text)
  to anon, authenticated;

create or replace function public.get_flashcard_decks(
  p_learner_id uuid default null,
  p_subject_id uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_learner public.learners;
  v_decks jsonb;
begin
  if auth.uid() is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;

  if p_learner_id is not null then
    if not public.is_authorized_learner_access(p_learner_id) then
      raise exception 'Authorized parent access is required for this learner'
        using errcode = '42501';
    end if;
    select * into v_learner
    from public.learners
    where id = p_learner_id;
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
    'id', deck.id,
    'country_code', deck.country_code,
    'curriculum_id', deck.curriculum_id,
    'subject_id', deck.subject_id,
    'subject_name', subject.name,
    'topic_id', deck.topic_id,
    'topic_title', topic.title,
    'title', deck.title,
    'description', deck.description,
    'card_count', deck.card_count,
    'estimated_minutes', deck.estimated_minutes,
    'created_at', deck.created_at
  ) order by deck.created_at desc), '[]'::jsonb)
  into v_decks
  from public.flashcard_decks deck
  join public.subjects subject on subject.id = deck.subject_id
  left join public.topics topic on topic.id = deck.topic_id
  where deck.is_published
    and (p_subject_id is null or deck.subject_id = p_subject_id)
    and (
      p_learner_id is null
      or (
        deck.country_code = v_learner.country_code
        and subject.country_code = v_learner.country_code
        and deck.curriculum_id = v_learner.curriculum_id
        and subject.education_level_id = v_learner.education_level_id
        and (subject.grade_id is null or subject.grade_id = v_learner.grade_id)
      )
    )
    and (
      deck.topic_id is null
      or (
        topic.id = deck.topic_id
        and topic.subject_id = subject.id
        and topic.is_published
      )
    );

  return v_decks;
end;
$$;

revoke all on function public.get_flashcard_decks(uuid, uuid) from public, anon;
grant execute on function public.get_flashcard_decks(uuid, uuid) to authenticated;

create or replace function public.get_flashcard_decks_for_session(
  p_learner_id uuid,
  p_subject_id uuid,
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
  v_decks jsonb;
begin
  if not public.is_active_learner_session_for(p_learner_id, p_session_token) then
    raise exception 'Invalid or expired learner session' using errcode = '42501';
  end if;

  select * into v_learner
  from public.learners
  where id = p_learner_id;

  select coalesce(jsonb_agg(jsonb_build_object(
    'id', deck.id,
    'country_code', deck.country_code,
    'curriculum_id', deck.curriculum_id,
    'subject_id', deck.subject_id,
    'subject_name', subject.name,
    'topic_id', deck.topic_id,
    'topic_title', topic.title,
    'title', deck.title,
    'description', deck.description,
    'card_count', deck.card_count,
    'estimated_minutes', deck.estimated_minutes,
    'created_at', deck.created_at
  ) order by deck.created_at desc), '[]'::jsonb)
  into v_decks
  from public.flashcard_decks deck
  join public.subjects subject on subject.id = deck.subject_id
  left join public.topics topic on topic.id = deck.topic_id
  where deck.is_published
    and subject.is_published
    and deck.country_code = v_learner.country_code
    and deck.curriculum_id = v_learner.curriculum_id
    and subject.country_code = v_learner.country_code
    and subject.education_level_id = v_learner.education_level_id
    and (subject.grade_id is null or subject.grade_id = v_learner.grade_id)
    and (
      deck.topic_id is null
      or (
        topic.id = deck.topic_id
        and topic.subject_id = subject.id
        and topic.is_published
      )
    )
    and (p_subject_id is null or deck.subject_id = p_subject_id);

  return v_decks;
end;
$$;

revoke all on function public.get_flashcard_decks_for_session(uuid, uuid, text)
  from public, authenticated;
grant execute on function public.get_flashcard_decks_for_session(uuid, uuid, text)
  to anon, authenticated;

create or replace function public.get_deck_flashcards_for_session(
  p_deck_id uuid,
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
  v_cards jsonb;
begin
  if not public.is_active_learner_session_for(p_learner_id, p_session_token) then
    raise exception 'Invalid or expired learner session' using errcode = '42501';
  end if;

  select * into v_learner
  from public.learners
  where id = p_learner_id;

  if not exists (
    select 1
    from public.flashcard_decks deck
    join public.subjects subject on subject.id = deck.subject_id
    left join public.topics topic on topic.id = deck.topic_id
    where deck.id = p_deck_id
      and deck.is_published
      and subject.is_published
      and deck.country_code = v_learner.country_code
      and deck.curriculum_id = v_learner.curriculum_id
      and subject.education_level_id = v_learner.education_level_id
      and (subject.grade_id is null or subject.grade_id = v_learner.grade_id)
      and (
        deck.topic_id is null
        or (
          topic.id = deck.topic_id
          and topic.subject_id = subject.id
          and topic.is_published
        )
      )
  ) then
    raise exception 'Flashcard deck is unavailable for this learner'
      using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
    'id', card.id,
    'deck_id', card.deck_id,
    'front_prompt', card.front_prompt,
    'back_solution', card.back_solution,
    'hint', card.hint,
    'explanation', card.explanation,
    'display_order', card.display_order
  ) order by card.display_order, card.created_at), '[]'::jsonb)
  into v_cards
  from public.flashcards card
  where card.deck_id = p_deck_id;

  return v_cards;
end;
$$;

revoke all on function public.get_deck_flashcards_for_session(uuid, uuid, text)
  from public, authenticated;
grant execute on function public.get_deck_flashcards_for_session(uuid, uuid, text)
  to anon, authenticated;

create or replace function public.generate_learner_recommendations_for_session(
  p_learner_id uuid,
  p_session_token text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_learner public.learners;
begin
  if not public.is_active_learner_session_for(p_learner_id, p_session_token) then
    raise exception 'Invalid or expired learner session' using errcode = '42501';
  end if;

  select * into v_learner
  from public.learners
  where id = p_learner_id;

  insert into public.learner_recommendations (
    learner_id, subject_id, topic_id, lesson_id, recommendation_type,
    title, reason, priority
  )
  select
    p_learner_id, topic.subject_id, topic.id, lesson.id, 'remedial',
    'Zoezi la Uimarishaji: ' || topic.title,
    'Kiwango cha usahihi katika mada ya "' || topic.title || '" kiko chini ya 60%. Fanya marudio na zoezi la uimarishaji kuongeza umahiri.',
    1
  from public.learner_topic_mastery mastery
  join public.topics topic on topic.id = mastery.topic_id
  join public.subjects subject on subject.id = topic.subject_id
  cross join lateral (
    select candidate.id
    from public.lessons candidate
    where candidate.topic_id = topic.id
      and candidate.is_published
      and candidate.status = 'published'
      and public.is_learner_lesson_in_scope(p_learner_id, candidate.id)
      and public.can_access_learning_lesson_for_learner(
        candidate.id, p_learner_id, p_session_token
      )
    order by candidate.display_order
    limit 1
  ) lesson
  where mastery.learner_id = p_learner_id
    and (mastery.accuracy_rate < 60 or mastery.mastery_status = 'in_progress')
    and mastery.quizzes_attempted > 0
    and subject.country_code = v_learner.country_code
    and subject.curriculum_id = v_learner.curriculum_id
    and subject.education_level_id = v_learner.education_level_id
    and (subject.grade_id is null or subject.grade_id = v_learner.grade_id)
  on conflict (learner_id, topic_id, recommendation_type) do nothing;

  insert into public.learner_recommendations (
    learner_id, subject_id, topic_id, lesson_id, recommendation_type,
    title, reason, priority
  )
  select
    p_learner_id, next_topic.subject_id, next_topic.id, lesson.id, 'advanced',
    'Mada Inayofuata: ' || next_topic.title,
    'Umefaulu mada ya "' || current_topic.title || '" kwa umahiri mkubwa (85%+)! Endelea na mada mpya ili kukuza maarifa zaidi.',
    2
  from public.learner_topic_mastery mastery
  join public.topics current_topic on current_topic.id = mastery.topic_id
  join public.subjects subject on subject.id = current_topic.subject_id
  cross join lateral (
    select candidate.id, candidate.subject_id, candidate.title
    from public.topics candidate
    where candidate.subject_id = current_topic.subject_id
      and candidate.display_order > current_topic.display_order
      and candidate.is_published
    order by candidate.display_order
    limit 1
  ) next_topic
  cross join lateral (
    select candidate.id
    from public.lessons candidate
    where candidate.topic_id = next_topic.id
      and candidate.is_published
      and candidate.status = 'published'
      and public.is_learner_lesson_in_scope(p_learner_id, candidate.id)
      and public.can_access_learning_lesson_for_learner(
        candidate.id, p_learner_id, p_session_token
      )
    order by candidate.display_order
    limit 1
  ) lesson
  where mastery.learner_id = p_learner_id
    and mastery.mastery_status = 'mastered'
    and subject.country_code = v_learner.country_code
    and subject.curriculum_id = v_learner.curriculum_id
    and subject.education_level_id = v_learner.education_level_id
    and (subject.grade_id is null or subject.grade_id = v_learner.grade_id)
  on conflict (learner_id, topic_id, recommendation_type) do nothing;

  insert into public.learner_recommendations (
    learner_id, subject_id, topic_id, lesson_id, recommendation_type,
    title, reason, priority
  )
  select
    p_learner_id, topic.subject_id, topic.id, lesson.id, 'spaced_repetition',
    'Marudio ya Mara kwa Mara: ' || topic.title,
    'Imepita zaidi ya wiki 2 tangu usome mada hii. Fanya marudio mafupi kudumisha kumbukumbu ya somo.',
    3
  from public.learner_topic_mastery mastery
  join public.topics topic on topic.id = mastery.topic_id
  join public.subjects subject on subject.id = topic.subject_id
  cross join lateral (
    select candidate.id
    from public.lessons candidate
    where candidate.topic_id = topic.id
      and candidate.is_published
      and candidate.status = 'published'
      and public.is_learner_lesson_in_scope(p_learner_id, candidate.id)
      and public.can_access_learning_lesson_for_learner(
        candidate.id, p_learner_id, p_session_token
      )
    order by candidate.display_order
    limit 1
  ) lesson
  where mastery.learner_id = p_learner_id
    and mastery.last_practiced_at < now() - interval '14 days'
    and subject.country_code = v_learner.country_code
    and subject.curriculum_id = v_learner.curriculum_id
    and subject.education_level_id = v_learner.education_level_id
    and (subject.grade_id is null or subject.grade_id = v_learner.grade_id)
  on conflict (learner_id, topic_id, recommendation_type) do nothing;
end;
$$;

revoke all on function public.generate_learner_recommendations_for_session(uuid, text)
  from public, authenticated;

create or replace function public.get_learner_recommendations(p_learner_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_learner public.learners;
  v_result jsonb;
begin
  if auth.uid() is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  if not public.is_authorized_learner_access(p_learner_id) then
    raise exception 'Authorized parent access is required for this learner'
      using errcode = '42501';
  end if;

  perform public.generate_learner_recommendations(p_learner_id);
  select * into v_learner from public.learners where id = p_learner_id;

  select coalesce(jsonb_agg(jsonb_build_object(
    'id', recommendation.id,
    'subject_id', recommendation.subject_id,
    'subject_name', subject.name,
    'topic_id', recommendation.topic_id,
    'topic_title', topic.title,
    'lesson_id', recommendation.lesson_id,
    'lesson_title', lesson.title,
    'recommendation_type', recommendation.recommendation_type,
    'title', recommendation.title,
    'reason', recommendation.reason,
    'priority', recommendation.priority,
    'created_at', recommendation.created_at
  ) order by recommendation.priority, recommendation.created_at desc), '[]'::jsonb)
  into v_result
  from public.learner_recommendations recommendation
  join public.subjects subject on subject.id = recommendation.subject_id
  left join public.topics topic on topic.id = recommendation.topic_id
  left join public.lessons lesson on lesson.id = recommendation.lesson_id
  where recommendation.learner_id = p_learner_id
    and not recommendation.is_dismissed
    and subject.country_code = v_learner.country_code
    and subject.curriculum_id = v_learner.curriculum_id
    and subject.education_level_id = v_learner.education_level_id
    and (subject.grade_id is null or subject.grade_id = v_learner.grade_id)
    and (
      recommendation.lesson_id is null
      or public.can_access_learning_lesson(recommendation.lesson_id)
    );
  return v_result;
end;
$$;

revoke all on function public.get_learner_recommendations(uuid) from public, anon;
grant execute on function public.get_learner_recommendations(uuid) to authenticated;

create or replace function public.get_learner_recommendations_for_session(
  p_learner_id uuid,
  p_session_token text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_learner public.learners;
  v_result jsonb;
begin
  if not public.is_active_learner_session_for(p_learner_id, p_session_token) then
    raise exception 'Invalid or expired learner session' using errcode = '42501';
  end if;

  perform public.generate_learner_recommendations_for_session(
    p_learner_id, p_session_token
  );
  select * into v_learner from public.learners where id = p_learner_id;

  select coalesce(jsonb_agg(jsonb_build_object(
    'id', recommendation.id,
    'subject_id', recommendation.subject_id,
    'subject_name', subject.name,
    'topic_id', recommendation.topic_id,
    'topic_title', topic.title,
    'lesson_id', recommendation.lesson_id,
    'lesson_title', lesson.title,
    'recommendation_type', recommendation.recommendation_type,
    'title', recommendation.title,
    'reason', recommendation.reason,
    'priority', recommendation.priority,
    'created_at', recommendation.created_at
  ) order by recommendation.priority, recommendation.created_at desc), '[]'::jsonb)
  into v_result
  from public.learner_recommendations recommendation
  join public.subjects subject on subject.id = recommendation.subject_id
  left join public.topics topic on topic.id = recommendation.topic_id
  left join public.lessons lesson on lesson.id = recommendation.lesson_id
  where recommendation.learner_id = p_learner_id
    and not recommendation.is_dismissed
    and subject.country_code = v_learner.country_code
    and subject.curriculum_id = v_learner.curriculum_id
    and subject.education_level_id = v_learner.education_level_id
    and (subject.grade_id is null or subject.grade_id = v_learner.grade_id)
    and (
      recommendation.lesson_id is null
      or public.can_access_learning_lesson_for_learner(
        recommendation.lesson_id, p_learner_id, p_session_token
      )
    );

  return v_result;
end;
$$;

revoke all on function public.get_learner_recommendations_for_session(uuid, text)
  from public, authenticated;
grant execute on function public.get_learner_recommendations_for_session(uuid, text)
  to anon, authenticated;

create or replace function public.dismiss_learner_recommendation_for_session(
  p_learner_id uuid,
  p_recommendation_id uuid,
  p_session_token text
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.is_active_learner_session_for(p_learner_id, p_session_token) then
    raise exception 'Invalid or expired learner session' using errcode = '42501';
  end if;

  update public.learner_recommendations
  set is_dismissed = true,
      updated_at = now()
  where id = p_recommendation_id
    and learner_id = p_learner_id;
  return found;
end;
$$;

revoke all on function public.dismiss_learner_recommendation_for_session(uuid, uuid, text)
  from public, authenticated;
grant execute on function public.dismiss_learner_recommendation_for_session(uuid, uuid, text)
  to anon, authenticated;

commit;
