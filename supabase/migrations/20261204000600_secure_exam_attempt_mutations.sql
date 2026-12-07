begin;

create or replace function public.save_exam_v2_response(
  p_attempt_id uuid,
  p_examination_question_id uuid,
  p_response_payload jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_attempt record;
  v_exam record;
  v_q record;
begin
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  select * into v_attempt
  from public.examination_attempts
  where id = p_attempt_id
  for update;

  if not found then
    raise exception 'Attempt % not found', p_attempt_id using errcode = '22023';
  end if;

  select country_code into v_exam
  from public.examinations
  where id = v_attempt.examination_id;

  if not (
    exists (
      select 1
      from public.learners l
      where l.id = v_attempt.learner_id
        and l.created_by_parent_user_id = v_uid
    )
    or public.is_authorized_learner_parent(v_attempt.learner_id)
    or public.can_publish_lesson(v_exam.country_code)
    or public.can_review_lesson(v_exam.country_code)
  ) then
    raise exception 'Permission denied: caller cannot access this learner attempt'
      using errcode = '42501';
  end if;

  if v_attempt.status <> 'in_progress' then
    raise exception 'Attempt already submitted or closed' using errcode = '22023';
  end if;

  if now() > v_attempt.server_deadline_at then
    raise exception 'Examination time expired' using errcode = '22023';
  end if;

  select * into v_q
  from public.examination_questions
  where id = p_examination_question_id
    and examination_id = v_attempt.examination_id;

  if not found then
    raise exception 'Question does not belong to this examination' using errcode = '22023';
  end if;

  insert into public.examination_responses (
    attempt_id, examination_question_id, response_payload, saved_at, max_marks, marking_status
  ) values (
    p_attempt_id, p_examination_question_id, coalesce(p_response_payload, '{}'::jsonb), now(), v_q.marks, 'pending'
  )
  on conflict (attempt_id, examination_question_id) do update
    set response_payload = excluded.response_payload,
        saved_at = now();

  return jsonb_build_object(
    'attempt_id', p_attempt_id,
    'question_id', p_examination_question_id,
    'saved', true
  );
end;
$$;

create or replace function public.submit_exam_v2_attempt(
  p_attempt_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_attempt record;
  v_exam record;
  v_q record;
  v_resp record;
  v_expected text;
  v_actual text;
  v_summary jsonb;
begin
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  select * into v_attempt
  from public.examination_attempts
  where id = p_attempt_id
  for update;

  if not found then
    raise exception 'Attempt % not found', p_attempt_id using errcode = '22023';
  end if;

  select country_code into v_exam
  from public.examinations
  where id = v_attempt.examination_id;

  if not (
    exists (
      select 1
      from public.learners l
      where l.id = v_attempt.learner_id
        and l.created_by_parent_user_id = v_uid
    )
    or public.is_authorized_learner_parent(v_attempt.learner_id)
    or public.can_publish_lesson(v_exam.country_code)
    or public.can_review_lesson(v_exam.country_code)
  ) then
    raise exception 'Permission denied: caller cannot access this learner attempt'
      using errcode = '42501';
  end if;

  if v_attempt.status <> 'in_progress' then
    raise exception 'Attempt already submitted' using errcode = '22023';
  end if;

  if now() > v_attempt.server_deadline_at then
    raise exception 'Examination time expired' using errcode = '22023';
  end if;

  for v_q in
    select * from public.examination_questions
    where examination_id = v_attempt.examination_id
    order by question_number asc
  loop
    select * into v_resp
    from public.examination_responses
    where attempt_id = p_attempt_id and examination_question_id = v_q.id;

    if not found then
      insert into public.examination_responses (
        attempt_id, examination_question_id, response_payload, max_marks,
        auto_marked, marks_awarded, marking_status
      ) values (
        p_attempt_id, v_q.id, '{}'::jsonb, v_q.marks,
        true, 0, 'auto_marked'
      );
      continue;
    end if;

    if v_q.question_type in (
      'multiple_choice',
      'true_false',
      'fill_in_the_blank',
      'matching',
      'word_completion'
    ) then
      v_expected := lower(btrim(coalesce(v_q.correct_answer ->> 'answer', '')));
      v_actual := lower(btrim(coalesce(v_resp.response_payload ->> 'answer', '')));

      update public.examination_responses
      set auto_marked = true,
          marks_awarded = case
            when v_expected <> '' and v_actual = v_expected then v_q.marks
            else 0
          end,
          marking_status = 'auto_marked',
          marked_at = now()
      where id = v_resp.id;
    else
      update public.examination_responses
      set auto_marked = false,
          marking_status = 'awaiting_manual_marking'
      where id = v_resp.id;
    end if;
  end loop;

  update public.examination_attempts
  set submitted_at = now(), status = 'submitted', updated_at = now()
  where id = p_attempt_id;

  if v_attempt.candidate_id is not null then
    update public.examination_candidates
    set status = 'submitted', updated_at = now()
    where id = v_attempt.candidate_id;
  end if;

  v_summary := public.recalculate_exam_v2_attempt_results(p_attempt_id);
  return v_summary || jsonb_build_object(
    'attempt_id', p_attempt_id,
    'submitted', true
  );
end;
$$;

revoke all on function public.save_exam_v2_response(uuid, uuid, jsonb) from public, anon;
grant execute on function public.save_exam_v2_response(uuid, uuid, jsonb) to authenticated, service_role;

revoke all on function public.submit_exam_v2_attempt(uuid) from public, anon;
grant execute on function public.submit_exam_v2_attempt(uuid) to authenticated, service_role;

commit;
