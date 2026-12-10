-- ============================================================================
-- Social Network Phase 4 hardening — `academic_challenges.questions_payload`
-- answer-key lockdown (closes the residual documented in
-- docs/social_network_phase4_implementation.md §3).
--
-- Finding (local proof): `authenticated` held table-level SELECT/INSERT/
-- UPDATE/DELETE/TRUNCATE on public.academic_challenges and the RLS policy
-- "Authenticated users can read challenges" was USING (true), so ANY signed-in
-- parent/learner could read questions_payload ->> 'correct_index' directly
-- (PostgREST or SQL) for every challenge, eligible or not, without ever
-- participating. Anon was already denied (42501). Payload keys in seeded data:
-- id, prompt, options, correct_index (jsonb column accepted arbitrary keys,
-- including future explanation/points metadata).
--
-- Fix:
--  1. New server-only table public.academic_challenge_questions (RLS on,
--     ZERO grants to anon/authenticated; answers live here only).
--  2. Backfill from questions_payload (safe fields allowlisted client-side;
--     correct_index/explanation extracted server-side), then DROP the column.
--  3. Rewrite get_active_challenges / participate_in_challenge /
--     submit_challenge_attempt / create_academic_challenge (identical
--     signatures, eligibility, attempt-token, idempotency, max_attempts,
--     scoring, audit behavior) to read/write the protected table.
--  4. Revoke write/truncate/reference grants on academic_challenges from
--     authenticated (creation stays RPC-only via SECURITY DEFINER, matching
--     the Phase 4 pattern). SELECT stays for catalog listing via RPCs.
-- ============================================================================
begin;

create table public.academic_challenge_questions (
  id uuid primary key default gen_random_uuid(),
  challenge_id uuid not null references public.academic_challenges (id) on delete cascade,
  question_order integer not null check (question_order >= 0),
  safe_payload jsonb not null,
  correct_index integer,
  explanation text,
  created_at timestamptz not null default now(),
  constraint academic_challenge_questions_order_uq unique (challenge_id, question_order)
);
create index academic_challenge_questions_challenge_idx
  on public.academic_challenge_questions (challenge_id, question_order);

alter table public.academic_challenge_questions enable row level security;
-- Zero grants for anon/authenticated: answer keys are unreachable via table
-- or PostgREST. service_role (backend jobs) keeps full access.
revoke all on public.academic_challenge_questions from public, anon, authenticated;
grant select, insert, update, delete on public.academic_challenge_questions to service_role;

-- Backfill: allowlist only client-visible fields into safe_payload; grading
-- fields extracted server-side. Non-array payloads (should not exist) yield
-- no rows, preserving the pre-lockdown "[] questions" behavior.
insert into public.academic_challenge_questions
  (challenge_id, question_order, safe_payload, correct_index, explanation)
select ac.id,
       (elem.ord - 1)::integer,
       jsonb_build_object(
         'id', elem.q ->> 'id',
         'prompt', coalesce(elem.q ->> 'prompt', elem.q ->> 'question', ''),
         'options', coalesce(elem.q -> 'options', '[]'::jsonb)
       ),
       nullif(elem.q ->> 'correct_index', '')::integer,
       elem.q ->> 'explanation'
from public.academic_challenges ac
cross join lateral jsonb_array_elements(
  case when jsonb_typeof(ac.questions_payload) = 'array'
       then ac.questions_payload else '[]'::jsonb end
) with ordinality as elem(q, ord);

-- Guard: answer keys for challenges with submissions are immutable audit
-- evidence (prevents silently rewriting history after attempts exist).
create or replace function public.guard_challenge_question_delete()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if exists (select 1 from public.challenge_attempt_submissions sub
             where sub.challenge_id = old.challenge_id) then
    raise exception 'Answer key is locked once attempts exist' using errcode = '42501';
  end if;
  return old;
end;
$$;
revoke all on function public.guard_challenge_question_delete() from public, anon, authenticated;
drop trigger if exists trg_guard_challenge_question_delete on public.academic_challenge_questions;
create trigger trg_guard_challenge_question_delete
  before delete on public.academic_challenge_questions
  for each row execute function public.guard_challenge_question_delete();

-- ----------------------------------------------------------------------------
-- Rewritten challenge RPCs: identical signatures & behavior, answers now read
-- exclusively from the protected table (SECURITY DEFINER, search_path='').
-- ----------------------------------------------------------------------------
create or replace function public.get_active_challenges(p_learner_id uuid, p_session_token text default null)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_country text; v_grade uuid; v_level uuid; v_out jsonb;
begin
  if not public.is_phase4_learner_actor(p_learner_id, p_session_token) then
    raise exception 'Unauthorized learner' using errcode = '42501';
  end if;
  select country_code, grade_id, education_level_id into v_country, v_grade, v_level
    from public.learners where id = p_learner_id;
  if not found then return '[]'::jsonb; end if;
  if public.has_active_restriction(p_learner_id, 'suspended') then return '[]'::jsonb; end if;
  select coalesce(jsonb_agg(ch_row), '[]'::jsonb) into v_out from (
    select ac.id, ac.title, ac.description, ac.challenge_type, ac.reward_points,
      ac.badge_key, ac.starts_at, ac.ends_at, ac.status, ac.max_attempts,
      (select count(*)::integer from public.academic_challenge_questions cq
        where cq.challenge_id = ac.id) as total_questions,
      s.name as subject_name, cp.id as attempt_id, cp.status as attempt_status,
      cp.score as learner_score, cp.completed_at,
      (select count(*)::integer from public.challenge_attempt_submissions sub
        where sub.challenge_id = ac.id and sub.learner_id = p_learner_id) as attempts_used
    from public.academic_challenges ac
    left join public.subjects s on s.id = ac.subject_id
    left join public.challenge_participants cp
      on cp.challenge_id = ac.id and cp.learner_id = p_learner_id
    where ac.country_code = v_country and ac.status = 'active'
      and ac.starts_at <= now() and ac.ends_at > now()
      and (ac.grade_id is null or ac.grade_id = v_grade)
      and (ac.education_level_id is null or ac.education_level_id = v_level)
    order by ac.ends_at asc
  ) ch_row;
  return v_out;
end;
$$;
revoke all on function public.get_active_challenges(uuid, text) from public, anon;
grant execute on function public.get_active_challenges(uuid, text) to authenticated;

create or replace function public.participate_in_challenge(
  p_challenge_id uuid, p_learner_id uuid, p_session_token text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_row jsonb; v_plain text := pg_catalog.gen_random_uuid()::text;
  v_exp timestamptz; v_questions jsonb;
begin
  if not public.is_phase4_learner_actor(p_learner_id, p_session_token) then
    raise exception 'Unauthorized to enter challenge for learner' using errcode = '42501';
  end if;
  if not public.challenge_is_eligible(p_challenge_id, p_learner_id) then
    raise exception 'Challenge is not currently available' using errcode = '23514';
  end if;
  perform public.enforce_social_rate_limit(p_learner_id, 'challenge_start', 30, 3600);
  insert into public.challenge_participants (challenge_id, learner_id, status)
  values (p_challenge_id, p_learner_id, 'in_progress')
  on conflict (challenge_id, learner_id) do update
    set status = challenge_participants.status;
  select least(now() + interval '2 hours', ends_at) into v_exp
    from public.academic_challenges where id = p_challenge_id;
  insert into public.challenge_attempt_sessions (challenge_id, learner_id, attempt_token_hash, expires_at)
  values (p_challenge_id, p_learner_id, public.hash_learner_secret('attempt_salt', v_plain), v_exp);
  -- Safe question fields only, rebuilt from the allowlisted safe_payload
  -- (never correct_index / explanation / grading metadata).
  select coalesce(jsonb_agg(jsonb_build_object('index', cq.question_order,
        'id', cq.safe_payload ->> 'id',
        'prompt', coalesce(cq.safe_payload ->> 'prompt', ''),
        'options', coalesce(cq.safe_payload -> 'options', '[]'::jsonb))
      order by cq.question_order), '[]'::jsonb)
    into v_questions
    from public.academic_challenge_questions cq
    where cq.challenge_id = p_challenge_id;
  v_row := jsonb_build_object('attempt_token', v_plain, 'expires_at', v_exp, 'questions', v_questions);
  return v_row;
end;
$$;
revoke all on function public.participate_in_challenge(uuid, uuid, text) from public, anon;
grant execute on function public.participate_in_challenge(uuid, uuid, text) to authenticated;

create or replace function public.submit_challenge_attempt(
  p_challenge_id uuid, p_learner_id uuid, p_answers jsonb,
  p_time_spent_seconds integer default 0, p_attempt_token text default null,
  p_idempotency_key text default null, p_session_token text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_ch public.academic_challenges%rowtype; v_existing public.challenge_attempt_submissions%rowtype;
  v_used integer; v_number integer; v_total integer; v_correct integer := 0;
  v_score integer; v_points integer := 0; v_badge text := null; v_scored boolean;
  v_ans jsonb := coalesce(p_answers, '[]'::jsonb); v_i integer; v_given integer; v_want integer;
  v_participant public.challenge_participants%rowtype; v_total_badges integer;
  v_key text := coalesce(nullif(btrim(p_idempotency_key), ''), '');
begin
  if not public.is_phase4_learner_actor(p_learner_id, p_session_token) then
    raise exception 'Unauthorized to submit challenge for learner' using errcode = '42501';
  end if;
  if char_length(v_key) < 8 or char_length(v_key) > 128 then
    raise exception 'Idempotency key required (8-128 chars)' using errcode = '22023';
  end if;
  select * into v_existing from public.challenge_attempt_submissions
   where learner_id = p_learner_id and challenge_id = p_challenge_id and idempotency_key = v_key;
  if found then
    return jsonb_build_object('challenge_id', p_challenge_id, 'learner_id', p_learner_id,
      'score', v_existing.server_score, 'earned_points', 0, 'awarded_badge', v_existing.awarded_badge,
      'idempotent_replay', true, 'submission_id', v_existing.id, 'completed_at', v_existing.created_at);
  end if;
  if not public.challenge_is_eligible(p_challenge_id, p_learner_id) then
    raise exception 'Challenge is not currently available' using errcode = '23514';
  end if;
  select * into v_ch from public.academic_challenges where id = p_challenge_id;
  if p_attempt_token is null or btrim(p_attempt_token) = '' then
    raise exception 'Attempt token required' using errcode = '42501';
  end if;
  if not exists (select 1 from public.challenge_attempt_sessions s
      where s.challenge_id = p_challenge_id and s.learner_id = p_learner_id
        and s.attempt_token_hash = public.hash_learner_secret('attempt_salt', p_attempt_token)
        and s.consumed_at is null and s.expires_at > now()) then
    raise exception 'Invalid or expired attempt' using errcode = '42501';
  end if;
  perform public.enforce_social_rate_limit(p_learner_id, 'challenge_submit', 30, 3600);
  select count(*)::integer into v_total from public.academic_challenge_questions cq
   where cq.challenge_id = p_challenge_id;
  if jsonb_typeof(v_ans) <> 'array' or jsonb_array_length(v_ans) > 200 then
    raise exception 'Invalid answers payload' using errcode = '22023';
  end if;
  -- Server-side grading from the protected answer key only.
  for v_i in 0 .. greatest(v_total - 1, 0) loop
    select cq.correct_index into v_want from public.academic_challenge_questions cq
     where cq.challenge_id = p_challenge_id and cq.question_order = v_i;
    v_given := nullif(v_ans #>> array[v_i::text], '')::integer;
    if v_want is not null and v_given is not null and v_given = v_want then
      v_correct := v_correct + 1;
    end if;
  end loop;
  v_score := case when v_total = 0 then 0 else round(v_correct * 100.0 / v_total)::integer end;

  select count(*) into v_used from public.challenge_attempt_submissions
   where challenge_id = p_challenge_id and learner_id = p_learner_id;
  v_number := v_used + 1;
  v_scored := v_number <= v_ch.max_attempts;
  if v_scored then
    if v_score >= 80 then v_points := v_ch.reward_points;
    elsif v_score >= 50 then v_points := (v_ch.reward_points * 0.5)::integer;
    else v_points := 10; end if;
    if v_ch.badge_key is not null and v_score >= 80 then v_badge := v_ch.badge_key; end if;
    if v_ch.challenge_type = 'speed_math' and v_score >= 70 then v_badge := 'math_champion'; end if;
  end if;
  insert into public.challenge_participants (challenge_id, learner_id, status)
  values (p_challenge_id, p_learner_id, 'in_progress')
  on conflict (challenge_id, learner_id) do nothing
  returning * into v_participant;
  if not found then
    select * into v_participant from public.challenge_participants
     where challenge_id = p_challenge_id and learner_id = p_learner_id;
  end if;
  update public.challenge_attempt_sessions set consumed_at = now()
   where challenge_id = p_challenge_id and learner_id = p_learner_id
     and attempt_token_hash = public.hash_learner_secret('attempt_salt', p_attempt_token)
     and consumed_at is null;
  if v_scored then
    update public.challenge_participants
       set score = greatest(score, v_score),
           time_spent_seconds = greatest(time_spent_seconds, coalesce(p_time_spent_seconds, 0)),
           status = 'completed', completed_at = now(), answers_payload = v_ans
     where challenge_id = p_challenge_id and learner_id = p_learner_id;
    update public.learner_social_profiles set points = points + v_points where learner_id = p_learner_id;
    if v_badge is not null then
      insert into public.learner_badges (learner_id, badge_key) values (p_learner_id, v_badge)
      on conflict do nothing;
      if found then
        perform public.notify_social_safe(p_learner_id, null, 'badge_awarded', 'Badge awarded',
          'You earned a new badge.', '/social/notifications',
          'badge:' || p_learner_id::text || ':' || v_badge);
      else v_badge := null; end if;
    end if;
    select count(*) into v_total_badges from public.learner_badges where learner_id = p_learner_id;
    update public.learner_social_profiles set badges_count = v_total_badges where learner_id = p_learner_id;
  end if;
  insert into public.challenge_attempt_submissions (challenge_id, learner_id, participant_id,
    answers_payload, server_score, correct_count, total_questions, time_spent_seconds,
    earned_points, awarded_badge, idempotency_key, attempt_number)
  values (p_challenge_id, p_learner_id, v_participant.id, v_ans, v_score, v_correct, v_total,
    coalesce(p_time_spent_seconds, 0), case when v_scored then v_points else 0 end,
    v_badge, v_key, v_number);
  insert into public.social_moderation_audit_log (report_id, actor_user_id, actor_learner_id, action, target_type, target_id, target_learner_id, new_state, details)
  values (null, auth.uid(), p_learner_id, 'challenge_submitted', 'challenge', p_challenge_id, p_learner_id,
    'score:' || v_score, jsonb_build_object('attempt_number', v_number, 'scored', v_scored, 'points', v_points));
  return jsonb_build_object('challenge_id', p_challenge_id, 'learner_id', p_learner_id,
    'score', v_score, 'earned_points', case when v_scored then v_points else 0 end,
    'awarded_badge', v_badge, 'attempt_number', v_number, 'scored_attempt', v_scored,
    'idempotent_replay', false, 'completed_at', now());
end;
$$;
revoke all on function public.submit_challenge_attempt(uuid, uuid, jsonb, integer, text, text, text) from public, anon;
grant execute on function public.submit_challenge_attempt(uuid, uuid, jsonb, integer, text, text, text) to authenticated;


create or replace function public.create_academic_challenge(
  p_title text, p_description text, p_country_code text, p_challenge_type text,
  p_reward_points integer default 50, p_badge_key text default null,
  p_starts_at timestamptz default null, p_ends_at timestamptz default null,
  p_subject_id uuid default null, p_grade_id uuid default null,
  p_education_level_id uuid default null, p_questions_payload jsonb default '[]'::jsonb,
  p_max_attempts integer default 1)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_row public.academic_challenges%rowtype;
begin
  if not (public.has_role('super_admin') or public.has_role('country_admin', p_country_code)) then
    raise exception 'Unauthorized to create challenge' using errcode = '42501';
  end if;
  if coalesce(p_ends_at, now()) <= coalesce(p_starts_at, now()) then
    raise exception 'Challenge end must be after start' using errcode = '23514';
  end if;
  if p_questions_payload is not null and jsonb_typeof(p_questions_payload) <> 'array' then
    raise exception 'Invalid questions payload' using errcode = '22023';
  end if;
  insert into public.academic_challenges (title, description, country_code, challenge_type,
    reward_points, badge_key, starts_at, ends_at, subject_id, grade_id, education_level_id,
    max_attempts, status)
  values (btrim(p_title), btrim(p_description), p_country_code, p_challenge_type,
    coalesce(p_reward_points, 50), p_badge_key, coalesce(p_starts_at, now()),
    p_ends_at, p_subject_id, p_grade_id, p_education_level_id,
    greatest(1, least(coalesce(p_max_attempts, 1), 20)), 'active')
  returning * into v_row;
  -- Answer-bearing fields go ONLY to the protected table; the catalog row
  -- never stores them. Safe fields are allowlisted identically to backfill.
  insert into public.academic_challenge_questions
    (challenge_id, question_order, safe_payload, correct_index, explanation)
  select v_row.id,
         (elem.ord - 1)::integer,
         jsonb_build_object(
           'id', elem.q ->> 'id',
           'prompt', coalesce(elem.q ->> 'prompt', elem.q ->> 'question', ''),
           'options', coalesce(elem.q -> 'options', '[]'::jsonb)
         ),
         nullif(elem.q ->> 'correct_index', '')::integer,
         elem.q ->> 'explanation'
  from jsonb_array_elements(coalesce(p_questions_payload, '[]'::jsonb))
    with ordinality as elem(q, ord);
  insert into public.social_moderation_audit_log (report_id, actor_user_id, action, target_type, target_id, target_learner_id, new_state, details)
  values (null, auth.uid(), 'challenge_created', 'challenge', v_row.id, null, 'active',
    jsonb_build_object('country_code', p_country_code, 'challenge_type', p_challenge_type));
  return jsonb_build_object('id', v_row.id, 'title', v_row.title, 'country_code', v_row.country_code,
    'status', v_row.status, 'starts_at', v_row.starts_at, 'ends_at', v_row.ends_at, 'max_attempts', v_row.max_attempts);
end;
$$;
revoke all on function public.create_academic_challenge(text, text, text, text, integer, text, timestamptz, timestamptz, uuid, uuid, uuid, jsonb, integer) from public, anon;
grant execute on function public.create_academic_challenge(text, text, text, text, integer, text, timestamptz, timestamptz, uuid, uuid, uuid, jsonb, integer) to authenticated;

-- Close the direct-write grants (creation is RPC-only; reads of catalog
-- metadata stay available, answer data does not exist on this table anymore).
revoke insert, update, delete, truncate, references, trigger
  on public.academic_challenges from authenticated;
revoke all on public.academic_challenges from anon;

-- Drop the answer-bearing column. All consumers now use
-- public.academic_challenge_questions via SECURITY DEFINER RPCs above.
alter table public.academic_challenges drop column questions_payload;

commit;
