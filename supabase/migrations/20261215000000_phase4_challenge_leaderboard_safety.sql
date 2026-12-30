-- ============================================================================
-- Social Network Phase 4 — Challenge Integrity, Leaderboard Privacy,
-- Session Protection, Moderation Enforcement, Notifications & Resources
-- Additive migration after 20261214000000 (Phase 3 feed architecture).
-- See docs/social_network_phase4_audit.md (W1-W11) and
-- docs/social_network_phase4_implementation.md.
-- ============================================================================
begin;

alter table public.academic_challenges
  add column if not exists max_attempts integer not null default 1
    check (max_attempts >= 1 and max_attempts <= 20);

create table public.challenge_attempt_submissions (
  id uuid primary key default gen_random_uuid(),
  challenge_id uuid not null references public.academic_challenges (id) on delete cascade,
  learner_id uuid not null references public.learners (id) on delete cascade,
  participant_id uuid references public.challenge_participants (id) on delete set null,
  answers_payload jsonb not null default '[]'::jsonb,
  server_score integer not null check (server_score between 0 and 100),
  correct_count integer not null default 0 check (correct_count >= 0),
  total_questions integer not null default 0 check (total_questions >= 0),
  time_spent_seconds integer not null default 0 check (time_spent_seconds >= 0),
  earned_points integer not null default 0 check (earned_points >= 0),
  awarded_badge text,
  idempotency_key text not null check (char_length(btrim(idempotency_key)) between 8 and 128),
  attempt_number integer not null check (attempt_number >= 1),
  created_at timestamptz not null default now()
);
create unique index challenge_attempt_submissions_idem_uidx
  on public.challenge_attempt_submissions (learner_id, challenge_id, idempotency_key);
create index challenge_attempt_submissions_learner_idx
  on public.challenge_attempt_submissions (learner_id, created_at desc);
create index challenge_attempt_submissions_challenge_idx
  on public.challenge_attempt_submissions (challenge_id, server_score desc, created_at asc);

create table public.challenge_attempt_sessions (
  id uuid primary key default gen_random_uuid(),
  challenge_id uuid not null references public.academic_challenges (id) on delete cascade,
  learner_id uuid not null references public.learners (id) on delete cascade,
  attempt_token_hash text not null unique,
  expires_at timestamptz not null,
  consumed_at timestamptz,
  created_at timestamptz not null default now()
);
create index challenge_attempt_sessions_learner_idx
  on public.challenge_attempt_sessions (learner_id, created_at desc);

create table public.social_notification_preferences (
  learner_id uuid primary key references public.learners (id) on delete cascade,
  reaction_received boolean not null default false,
  comment_received boolean not null default false,
  mention boolean not null default false,
  challenge_available boolean not null default false,
  badge_awarded boolean not null default false,
  community_announcement boolean not null default false,
  moderation_alert boolean not null default true,
  community_governance_alert boolean not null default true,
  updated_by uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.social_post_resources (
  post_id uuid primary key references public.social_posts (id) on delete cascade,
  lesson_id uuid not null references public.lessons (id) on delete cascade,
  shared_by_learner_id uuid not null references public.learners (id) on delete cascade,
  created_at timestamptz not null default now()
);
create index social_post_resources_lesson_idx
  on public.social_post_resources (lesson_id, created_at desc);

alter table public.social_notifications
  add column if not exists dedupe_key text;
create unique index social_notifications_dedupe_uidx
  on public.social_notifications (recipient_learner_id, notification_type, dedupe_key)
  where dedupe_key is not null;
create index social_notifications_recipient_unread_idx
  on public.social_notifications (recipient_learner_id, is_read, created_at desc);

alter table public.challenge_attempt_submissions enable row level security;
alter table public.challenge_attempt_sessions enable row level security;
alter table public.social_notification_preferences enable row level security;
alter table public.social_post_resources enable row level security;
revoke all on public.challenge_attempt_submissions,
  public.challenge_attempt_sessions, public.social_notification_preferences,
  public.social_post_resources from public, anon, authenticated;

revoke all on public.challenge_participants, public.social_notifications
  from public, anon, authenticated;
revoke select, insert, update, delete on public.academic_challenges,
  public.learner_badges, public.achievement_badges from public, anon;
drop policy if exists "Authenticated users can read challenge results" on public.challenge_participants;
drop policy if exists "Authorized parents and admins can manage challenge attempts" on public.challenge_participants;
drop policy if exists "Learners and parents can read notifications" on public.social_notifications;
drop policy if exists "Learners and parents can update notifications" on public.social_notifications;
-- challenges/badges keep existing authenticated-only RLS; only anon grants
-- closed above. RPCs never return correct_index (answers); full column
-- lockdown deferred (see implementation doc).

create or replace function public.is_phase4_learner_actor(p_learner_id uuid, p_session_token text default null)
returns boolean language plpgsql stable security definer set search_path = '' as $$
begin
  if p_learner_id is null then return false; end if;
  if p_session_token is not null then
    return btrim(p_session_token) <> ''
      and public.can_access_social_learner(p_learner_id, p_session_token);
  end if;
  return auth.uid() is not null
    and (public.is_authorized_learner_parent(p_learner_id)
      or public.has_role('super_admin'));
end;
$$;
revoke all on function public.is_phase4_learner_actor(uuid, text) from public, anon, authenticated;

create or replace function public.notify_social_safe(
  p_recipient uuid, p_actor uuid, p_type text, p_title text, p_body text,
  p_route text default null, p_dedupe text default null
) returns void language plpgsql security definer set search_path = '' as $$
declare v_pref public.social_notification_preferences%rowtype; v_ok boolean; v_blocked boolean;
begin
  if p_recipient is null then return; end if;
  select * into v_pref from public.social_notification_preferences where learner_id = p_recipient;
  if found then
    v_ok := case p_type
      when 'reaction_received' then v_pref.reaction_received
      when 'comment_received' then v_pref.comment_received
      when 'mention' then v_pref.mention
      when 'challenge_available' then v_pref.challenge_available
      when 'badge_awarded' then v_pref.badge_awarded
      when 'community_announcement' then v_pref.community_announcement
      when 'moderation_alert' then v_pref.moderation_alert
      when 'community_governance_alert' then v_pref.community_governance_alert
      else true end;
  else
    -- Missing prefs default OFF except safety-critical types.
    v_ok := p_type in ('moderation_alert', 'community_governance_alert');
  end if;
  if not v_ok then return; end if;
  if p_actor is not null then
    select exists (select 1 from public.learner_blocks b
      where (b.blocker_learner_id = p_recipient and b.blocked_learner_id = p_actor)
         or (b.blocker_learner_id = p_actor and b.blocked_learner_id = p_recipient))
      or exists (select 1 from public.learner_mutes m
        where m.muter_learner_id = p_recipient and m.muted_learner_id = p_actor)
      into v_blocked;
    if coalesce(v_blocked, false) then return; end if;
  end if;
  insert into public.social_notifications (recipient_learner_id, actor_learner_id,
    notification_type, title, body, target_route, dedupe_key)
  values (p_recipient, p_actor, p_type, left(p_title, 120), left(p_body, 500), p_route, p_dedupe)
  on conflict (recipient_learner_id, notification_type, dedupe_key)
    where dedupe_key is not null do nothing;
end;
$$;
revoke all on function public.notify_social_safe(uuid, uuid, text, text, text, text, text) from public, anon, authenticated;

create or replace function public.trg_notify_social_interaction()
returns trigger language plpgsql security definer set search_path = '' as $$
declare v_target uuid; v_display text;
begin
  if TG_TABLE_NAME = 'social_post_reactions' then
    select author_learner_id into v_target from public.social_posts where id = new.post_id;
    if v_target is not null and v_target <> new.learner_id then
      select display_name into v_display from public.learner_social_profiles where learner_id = new.learner_id;
      perform public.notify_social_safe(v_target, new.learner_id, 'reaction_received',
        'Reaction on your post',
        coalesce(v_display, 'A classmate') || ' reacted to your post.',
        '/social/feed', 'reaction:' || new.post_id::text || ':' || new.learner_id::text || ':' || new.reaction_type);
    end if;
  elsif TG_TABLE_NAME = 'social_post_comments' then
    select author_learner_id into v_target from public.social_posts where id = new.post_id;
    if v_target is not null and v_target <> new.author_learner_id then
      select display_name into v_display from public.learner_social_profiles where learner_id = new.author_learner_id;
      -- Generic preview only: never embed comment content (W8).
      perform public.notify_social_safe(v_target, new.author_learner_id, 'comment_received',
        'New answer or comment',
        coalesce(v_display, 'A classmate') || ' commented on your post.',
        '/social/feed', 'comment:' || new.id::text);
    end if;
  end if;
  return new;
end;
$$;
drop trigger if exists trg_notify_reaction on public.social_post_reactions;
create trigger trg_notify_reaction after insert on public.social_post_reactions
  for each row execute function public.trg_notify_social_interaction();
drop trigger if exists trg_notify_comment on public.social_post_comments;
create trigger trg_notify_comment after insert on public.social_post_comments
  for each row execute function public.trg_notify_social_interaction();

-- ----------------------------------------------------------------------------
-- 3. Phase 4.1 Challenge integrity (W1-W5, W11)
-- ----------------------------------------------------------------------------
create or replace function public.challenge_is_eligible(p_challenge_id uuid, p_learner_id uuid)
returns boolean language plpgsql stable security definer set search_path = '' as $$
declare v_ch public.academic_challenges%rowtype; v_l public.learners%rowtype;
begin
  select * into v_ch from public.academic_challenges where id = p_challenge_id;
  if not found then return false; end if;
  select * into v_l from public.learners where id = p_learner_id;
  if not found or v_l.status <> 'active' then return false; end if;
  if public.has_active_restriction(p_learner_id, 'suspended') then return false; end if;
  return v_ch.status = 'active' and v_ch.starts_at <= now() and v_ch.ends_at > now()
    and v_ch.country_code = v_l.country_code
    and (v_ch.grade_id is null or v_ch.grade_id = v_l.grade_id)
    and (v_ch.education_level_id is null or v_ch.education_level_id = v_l.education_level_id);
end;
$$;
revoke all on function public.challenge_is_eligible(uuid, uuid) from public, anon, authenticated;

drop function if exists public.get_active_challenges(uuid);
create function public.get_active_challenges(p_learner_id uuid, p_session_token text default null)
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
      jsonb_array_length(ac.questions_payload) as total_questions,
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

drop function if exists public.participate_in_challenge(uuid, uuid);
create function public.participate_in_challenge(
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
  -- Questions WITHOUT answers (id/prompt/options/index only).
  select coalesce(jsonb_agg(jsonb_build_object('index', ord - 1, 'id', q ->> 'id',
      'prompt', coalesce(q ->> 'prompt', q ->> 'question', ''),
      'options', coalesce(q -> 'options', '[]'::jsonb)) order by ord), '[]'::jsonb)
    into v_questions
    from jsonb_array_elements(
      (select questions_payload from public.academic_challenges where id = p_challenge_id))
      with ordinality as e(q, ord);
  v_row := jsonb_build_object('attempt_token', v_plain, 'expires_at', v_exp, 'questions', v_questions);
  return v_row;
end;
$$;
revoke all on function public.participate_in_challenge(uuid, uuid, text) from public, anon;
grant execute on function public.participate_in_challenge(uuid, uuid, text) to authenticated;

drop function if exists public.submit_challenge_attempt(uuid, uuid, integer, integer, jsonb);
create function public.submit_challenge_attempt(
  p_challenge_id uuid, p_learner_id uuid, p_answers jsonb,
  p_time_spent_seconds integer default 0, p_attempt_token text default null,
  p_idempotency_key text default null, p_session_token text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_ch public.academic_challenges%rowtype; v_existing public.challenge_attempt_submissions%rowtype;
  v_used integer; v_number integer; v_total integer; v_correct integer := 0;
  v_score integer; v_points integer := 0; v_badge text := null; v_scored boolean;
  v_ans jsonb := coalesce(p_answers, '[]'::jsonb); v_i integer; v_given integer; v_want text;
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
  v_total := jsonb_array_length(coalesce(v_ch.questions_payload, '[]'::jsonb));
  if jsonb_typeof(v_ans) <> 'array' or jsonb_array_length(v_ans) > 200 then
    raise exception 'Invalid answers payload' using errcode = '22023';
  end if;
  for v_i in 0 .. greatest(v_total - 1, 0) loop
    v_want := v_ch.questions_payload #>> array[v_i::text, 'correct_index'];
    v_given := nullif(v_ans #>> array[v_i::text], '')::integer;
    if v_want is not null and v_given is not null and v_given::text = v_want then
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
  insert into public.academic_challenges (title, description, country_code, challenge_type,
    reward_points, badge_key, starts_at, ends_at, subject_id, grade_id, education_level_id,
    questions_payload, max_attempts, status)
  values (btrim(p_title), btrim(p_description), p_country_code, p_challenge_type,
    coalesce(p_reward_points, 50), p_badge_key, coalesce(p_starts_at, now()),
    p_ends_at, p_subject_id, p_grade_id, p_education_level_id,
    coalesce(p_questions_payload, '[]'::jsonb), greatest(1, least(coalesce(p_max_attempts, 1), 20)), 'active')
  returning * into v_row;
  insert into public.social_moderation_audit_log (report_id, actor_user_id, action, target_type, target_id, target_learner_id, new_state, details)
  values (null, auth.uid(), 'challenge_created', 'challenge', v_row.id, null, 'active',
    jsonb_build_object('country_code', p_country_code, 'challenge_type', p_challenge_type));
  return jsonb_build_object('id', v_row.id, 'title', v_row.title, 'country_code', v_row.country_code,
    'status', v_row.status, 'starts_at', v_row.starts_at, 'ends_at', v_row.ends_at, 'max_attempts', v_row.max_attempts);
end;
$$;
revoke all on function public.create_academic_challenge(text, text, text, text, integer, text, timestamptz, timestamptz, uuid, uuid, uuid, jsonb, integer) from public, anon;
grant execute on function public.create_academic_challenge(text, text, text, text, integer, text, timestamptz, timestamptz, uuid, uuid, uuid, jsonb, integer) to authenticated;

-- Helper: is the caller a parent of any learner at this school? (W6 guard)
create or replace function public.is_authorized_learner_parent_of_school(p_school_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select auth.uid() is not null and exists (
    select 1 from public.parent_learners pl
    join public.learners l on l.id = pl.learner_id
    where pl.parent_user_id = auth.uid() and l.school_id = p_school_id
  );
$$;
revoke all on function public.is_authorized_learner_parent_of_school(uuid) from public, anon, authenticated;

drop function if exists public.get_community_leaderboard(text, text, integer);
create function public.get_community_leaderboard(
  p_scope text, p_scope_id text, p_limit integer,
  p_viewer_learner_id uuid default null, p_session_token text default null,
  p_subject_id uuid default null, p_challenge_id uuid default null)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_viewer public.learners%rowtype; v_out jsonb;
  v_limit integer := greatest(1, least(coalesce(p_limit, 25), 50));
  v_scope text := coalesce(nullif(btrim(p_scope), ''), 'country');
  v_scope_uuid uuid; v_adm_set uuid[];
begin
  if p_viewer_learner_id is null
     or not public.is_phase4_learner_actor(p_viewer_learner_id, p_session_token) then
    raise exception 'Unauthorized viewer learner' using errcode = '42501';
  end if;
  if v_scope not in ('country','region','district','school','class','subject','challenge') then
    raise exception 'Invalid leaderboard scope' using errcode = '23514';
  end if;
  select * into v_viewer from public.learners where id = p_viewer_learner_id;
  if not found then raise exception 'Unauthorized viewer learner' using errcode = '42501'; end if;
  if public.has_active_restriction(p_viewer_learner_id, 'suspended') then
    return '[]'::jsonb;
  end if;
  if v_scope = 'country' then
    if coalesce(nullif(btrim(p_scope_id), ''), v_viewer.country_code) <> v_viewer.country_code
       and not public.has_role('super_admin') then
      raise exception 'Learner cannot view other-country leaderboard' using errcode = '42501';
    end if;
  elsif v_scope = 'school' then
    v_scope_uuid := nullif(btrim(coalesce(p_scope_id, '')), '')::uuid;
    if v_scope_uuid is null or (v_scope_uuid is distinct from v_viewer.school_id
       and not public.is_authorized_learner_parent_of_school(v_scope_uuid)) then
      raise exception 'Learner cannot view this school leaderboard' using errcode = '42501';
    end if;
  elsif v_scope = 'class' then
    v_scope_uuid := nullif(btrim(coalesce(p_scope_id, '')), '')::uuid;
    if v_scope_uuid is null then
      raise exception 'Invalid leaderboard scope' using errcode = '23514';
    end if;
  elsif v_scope in ('region','district') then
    v_scope_uuid := nullif(btrim(coalesce(p_scope_id, '')), '')::uuid;
    if v_scope_uuid is null then
      raise exception 'Invalid leaderboard scope' using errcode = '23514';
    end if;
    select array_agg(a) into v_adm_set from public.learner_administrative_area_ids(p_viewer_learner_id) a;
    if v_adm_set is null or not (v_scope_uuid = any(v_adm_set)) then
      raise exception 'Learner cannot view this area leaderboard' using errcode = '42501';
    end if;
  elsif v_scope = 'subject' then
    if p_subject_id is null then
      raise exception 'Invalid leaderboard scope' using errcode = '23514';
    end if;
  elsif v_scope = 'challenge' then
    if p_challenge_id is null
       or not exists (select 1 from public.academic_challenges c
         where c.id = p_challenge_id and c.country_code = v_viewer.country_code) then
      raise exception 'Challenge leaderboard is not available' using errcode = '42501';
    end if;
  end if;
  with eligible as (
    select sp.learner_id, sp.display_name, sp.avatar_preset, sp.points,
      sp.badges_count, eg.name as grade_name, l.country_code,
      case when v_scope = 'challenge' then
        coalesce((select max(sub.server_score) from public.challenge_attempt_submissions sub
          where sub.challenge_id = p_challenge_id and sub.learner_id = sp.learner_id), 0)
      when v_scope = 'subject' then
        coalesce((select sum(sub.earned_points) from public.challenge_attempt_submissions sub
          join public.academic_challenges ac on ac.id = sub.challenge_id
          where sub.learner_id = sp.learner_id and ac.subject_id = p_subject_id), 0)
      else coalesce((select sum(sub.earned_points) from public.challenge_attempt_submissions sub
        where sub.learner_id = sp.learner_id
          and sub.attempt_number <= coalesce((select ac2.max_attempts from public.academic_challenges ac2 where ac2.id = sub.challenge_id), 1)), 0)
      end as verified_score
    from public.learner_social_profiles sp
    join public.learners l on l.id = sp.learner_id
    left join public.education_grades eg on eg.id = l.grade_id
    where l.status = 'active'
      and sp.profile_visibility <> 'private'
      and sp.show_achievements = true
      and not public.has_active_restriction(sp.learner_id, 'suspended')
      and not exists (select 1 from public.learner_blocks b
        where (b.blocker_learner_id = p_viewer_learner_id and b.blocked_learner_id = sp.learner_id)
           or (b.blocker_learner_id = sp.learner_id and b.blocked_learner_id = p_viewer_learner_id))
      and case v_scope
        when 'country' then l.country_code = coalesce(nullif(btrim(p_scope_id), ''), v_viewer.country_code)
        when 'school' then l.school_id = v_scope_uuid
        when 'class' then l.grade_id = v_scope_uuid and l.country_code = v_viewer.country_code
        when 'region' then exists (select 1 from public.learner_administrative_assignments laa
            where laa.learner_id = sp.learner_id
              and (laa.administrative_area_id = v_scope_uuid
                or exists (select 1 from public.administrative_area_ancestor_ids(laa.administrative_area_id) anc
                  where anc = v_scope_uuid)))
          or (l.school_id is not null and exists (select 1 from public.schools sch
            where sch.id = l.school_id and sch.administrative_area_id = v_scope_uuid))
        when 'district' then exists (select 1 from public.learner_administrative_assignments laa
            where laa.learner_id = sp.learner_id
              and (laa.administrative_area_id = v_scope_uuid
                or exists (select 1 from public.administrative_area_ancestor_ids(laa.administrative_area_id) anc
                  where anc = v_scope_uuid)))
          or (l.school_id is not null and exists (select 1 from public.schools sch
            where sch.id = l.school_id and sch.administrative_area_id = v_scope_uuid))
        when 'subject' then l.country_code = v_viewer.country_code
          and exists (select 1 from public.challenge_attempt_submissions sub
            join public.academic_challenges ac on ac.id = sub.challenge_id
            where sub.learner_id = sp.learner_id and ac.subject_id = p_subject_id)
        when 'challenge' then exists (select 1 from public.challenge_attempt_submissions sub
            where sub.challenge_id = p_challenge_id and sub.learner_id = sp.learner_id)
        else false end
  ), ranked as (
    select *, rank() over (order by (case when v_scope = 'challenge' then verified_score else points end) desc,
      badges_count desc, verified_score desc, points desc) as rnk,
           row_number() over (order by (case when v_scope = 'challenge' then verified_score else points end) desc,
             badges_count desc, verified_score desc, points desc, learner_id asc) as seq
    from eligible
  )
  select coalesce(jsonb_agg(jsonb_build_object(
      'rank', r.rnk, 'is_self', r.learner_id = p_viewer_learner_id,
      'learner_id', case when r.learner_id = p_viewer_learner_id then r.learner_id end,
      'display_name', r.display_name, 'avatar_preset', r.avatar_preset,
      'points', r.points, 'badges_count', r.badges_count,
      'verified_score', r.verified_score, 'grade_name', r.grade_name,
      'school_name', null, 'country_code', r.country_code)
    order by r.seq), '[]'::jsonb) into v_out
  from (select * from ranked order by seq limit v_limit) r;
  return v_out;
end;
$$;
revoke all on function public.get_community_leaderboard(text, text, integer, uuid, text, uuid, uuid) from public, anon;
grant execute on function public.get_community_leaderboard(text, text, integer, uuid, text, uuid, uuid) to authenticated;

create or replace function public.revoke_sessions_on_restriction()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.kind = 'suspended' and new.lifted_at is null then
    update public.learner_sessions
       set session_status = 'revoked', revoked_at = now()
     where learner_id = new.learner_id and session_status = 'active';
  end if;
  return new;
end;
$$;
drop trigger if exists trg_learner_restrictions_revoke_sessions on public.learner_restrictions;
create trigger trg_learner_restrictions_revoke_sessions
  after insert on public.learner_restrictions
  for each row execute function public.revoke_sessions_on_restriction();
revoke all on function public.revoke_sessions_on_restriction() from public, anon, authenticated;

-- Channel-message reports resolve their community via channel (W10). Body
-- identical to Phase 3 v2 except author notice via notify_social_safe.
create or replace function public.review_moderation_report_v2(
  p_report_id uuid, p_action text, p_notes text default null, p_expires_days integer default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_report public.social_moderation_reports%rowtype;
  v_is_staff boolean := public.has_role('super_admin') or public.has_role('support_admin');
  v_community uuid; v_learner uuid; v_prev text; v_new text := null; v_status text; v_kind text;
begin
  if p_action not in ('dismiss','hide','restore','warn','restrict_posting','suspend','unsuspend','remove_media','hidden','deleted','warning_issued','learner_suspended','dismissed') then
    raise exception 'Invalid moderation action: %', p_action using errcode = '23514';
  end if;
  select * into v_report from public.social_moderation_reports where id = p_report_id;
  if not found then raise exception 'Report not found' using errcode = 'P0002'; end if;
  if v_report.target_type = 'post' then
    select community_id, author_learner_id, status into v_community, v_learner, v_prev
    from public.social_posts where id = v_report.target_id;
  elsif v_report.target_type = 'comment' then
    select author_learner_id, status into v_learner, v_prev
    from public.social_post_comments where id = v_report.target_id;
    select p.community_id into v_community from public.social_posts p
    join public.social_post_comments c on c.post_id = p.id where c.id = v_report.target_id;
  elsif v_report.target_type = 'channel_message' then
    select author_learner_id into v_learner from public.channel_messages where id = v_report.target_id;
    select ch.community_id into v_community from public.channel_messages cm
    join public.community_channels ch on ch.id = cm.channel_id where cm.id = v_report.target_id;
  elsif v_report.target_type = 'learner_profile' then
    v_learner := v_report.target_id;
  end if;
  if not v_is_staff and (v_community is null or not public.can_manage_community(v_community)) then
    raise exception 'Unauthorized to review moderation reports' using errcode = '42501';
  end if;
  v_status := case when p_action in ('dismiss','dismissed') then 'resolved_dismissed' else 'resolved_action_taken' end;
  if p_action in ('hide','hidden','deleted') then
    if v_report.target_type = 'post' then update public.social_posts set status = 'hidden' where id = v_report.target_id;
    elsif v_report.target_type = 'comment' then update public.social_post_comments set status = 'hidden' where id = v_report.target_id;
    elsif v_report.target_type = 'channel_message' then update public.channel_messages set status = 'hidden' where id = v_report.target_id; end if;
    v_new := 'hidden';
  elsif p_action = 'restore' then
    if v_report.target_type = 'post' then update public.social_posts set status = 'published' where id = v_report.target_id and status in ('hidden','flagged');
    elsif v_report.target_type = 'comment' then update public.social_post_comments set status = 'published' where id = v_report.target_id and status in ('hidden','flagged');
    elsif v_report.target_type = 'channel_message' then update public.channel_messages set status = 'published' where id = v_report.target_id and status in ('hidden','flagged'); end if;
    v_new := 'published';
  elsif p_action in ('warn','warning_issued') then
    v_new := 'warned';
  elsif p_action in ('restrict_posting','suspend','learner_suspended') then
    v_kind := case when p_action = 'restrict_posting' then 'posting_banned' else 'suspended' end;
    insert into public.learner_restrictions (learner_id, kind, reason, report_id, created_by, expires_at)
    values (v_learner, v_kind, coalesce(p_notes, p_action), p_report_id, auth.uid(),
      case when p_expires_days is not null then now() + make_interval(days => p_expires_days) end);
    v_new := v_kind;
  elsif p_action = 'unsuspend' then
    update public.learner_restrictions set lifted_at = now(), lifted_by = auth.uid()
    where learner_id = v_learner and lifted_at is null;
    v_new := 'lifted';
  elsif p_action = 'remove_media' then
    update public.social_post_media set status = 'removed',
      rejection_reason = coalesce(p_notes, 'Removed by moderator'), updated_at = now()
    where post_id = v_report.target_id and status = 'approved';
    v_new := 'media_removed';
  end if;
  update public.social_moderation_reports set status = v_status, moderator_user_id = auth.uid(),
    action_taken = p_action, resolution_notes = p_notes, resolved_at = now() where id = p_report_id;
  perform public.log_moderation_audit(p_report_id, p_action, v_report.target_type, v_report.target_id,
    v_learner, v_prev, v_new, p_notes, jsonb_build_object('status', v_status));
  if v_learner is not null and v_status = 'resolved_action_taken' then
    perform public.notify_social_safe(v_learner, null, 'moderation_alert', 'Moderation outcome',
      'A moderation action was taken on content associated with your account: ' || p_action || '. You may appeal from Notifications.', '/social/notifications');
  end if;
  return jsonb_build_object('report_id', p_report_id, 'action_taken', p_action, 'status', v_status, 'resolved_at', now());
end;
$$;
revoke all on function public.review_moderation_report_v2(uuid, text, text, integer) from public, anon;
grant execute on function public.review_moderation_report_v2(uuid, text, text, integer) to authenticated;

drop function if exists public.get_learner_social_notifications(uuid, boolean, integer);
create function public.get_learner_social_notifications(
  p_learner_id uuid, p_unread_only boolean default false, p_limit integer default 25,
  p_session_token text default null)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_out jsonb;
begin
  if not public.is_phase4_learner_actor(p_learner_id, p_session_token) then
    raise exception 'Unauthorized to view learner notifications' using errcode = '42501';
  end if;
  select coalesce(jsonb_agg(n_row order by n_row.created_at desc), '[]'::jsonb) into v_out from (
    select n.id, n.recipient_learner_id, n.actor_learner_id,
      sp.display_name as actor_display_name, sp.avatar_preset as actor_avatar_preset,
      n.notification_type, n.title, n.body, n.target_route, n.is_read, n.created_at
    from public.social_notifications n
    left join public.learner_social_profiles sp on sp.learner_id = n.actor_learner_id
    where n.recipient_learner_id = p_learner_id
      and (not p_unread_only or not n.is_read)
      and (n.actor_learner_id is null or not exists (
        select 1 from public.learner_blocks b
        where (b.blocker_learner_id = p_learner_id and b.blocked_learner_id = n.actor_learner_id)
           or (b.blocker_learner_id = n.actor_learner_id and b.blocked_learner_id = p_learner_id)))
    order by n.created_at desc
    limit greatest(1, least(coalesce(p_limit, 25), 50))
  ) n_row;
  return v_out;
end;
$$;
revoke all on function public.get_learner_social_notifications(uuid, boolean, integer, text) from public, anon;
grant execute on function public.get_learner_social_notifications(uuid, boolean, integer, text) to authenticated;

drop function if exists public.mark_notifications_read(uuid, uuid[]);
create function public.mark_notifications_read(
  p_learner_id uuid, p_notification_ids uuid[] default null, p_session_token text default null)
returns integer language plpgsql security definer set search_path = '' as $$
declare v_updated integer;
begin
  if not public.is_phase4_learner_actor(p_learner_id, p_session_token) then
    raise exception 'Unauthorized to update learner notifications' using errcode = '42501';
  end if;
  update public.social_notifications set is_read = true
   where recipient_learner_id = p_learner_id
     and (p_notification_ids is null or id = any(p_notification_ids)) and not is_read;
  get diagnostics v_updated = row_count;
  return v_updated;
end;
$$;
revoke all on function public.mark_notifications_read(uuid, uuid[], text) from public, anon;
grant execute on function public.mark_notifications_read(uuid, uuid[], text) to authenticated;

create or replace function public.get_social_notification_preferences(
  p_learner_id uuid, p_session_token text default null)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_pref public.social_notification_preferences%rowtype;
begin
  if not public.is_phase4_learner_actor(p_learner_id, p_session_token) then
    raise exception 'Unauthorized to view notification preferences' using errcode = '42501';
  end if;
  select * into v_pref from public.social_notification_preferences where learner_id = p_learner_id;
  if not found then
    v_pref.learner_id := p_learner_id; v_pref.reaction_received := false;
    v_pref.comment_received := false; v_pref.mention := false;
    v_pref.challenge_available := false; v_pref.badge_awarded := false;
    v_pref.community_announcement := false; v_pref.moderation_alert := true;
    v_pref.community_governance_alert := true;
  end if;
  return jsonb_build_object('learner_id', p_learner_id,
    'reaction_received', v_pref.reaction_received, 'comment_received', v_pref.comment_received,
    'mention', v_pref.mention, 'challenge_available', v_pref.challenge_available,
    'badge_awarded', v_pref.badge_awarded, 'community_announcement', v_pref.community_announcement,
    'moderation_alert', v_pref.moderation_alert,
    'community_governance_alert', v_pref.community_governance_alert);
end;
$$;
revoke all on function public.get_social_notification_preferences(uuid, text) from public, anon;
grant execute on function public.get_social_notification_preferences(uuid, text) to authenticated;

create or replace function public.update_social_notification_preferences(
  p_learner_id uuid, p_reaction_received boolean default null, p_comment_received boolean default null,
  p_mention boolean default null, p_challenge_available boolean default null,
  p_badge_awarded boolean default null, p_community_announcement boolean default null,
  p_moderation_alert boolean default null, p_community_governance_alert boolean default null,
  p_session_token text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_pref public.social_notification_preferences%rowtype;
begin
  -- Parent-controlled: learner session tokens may not change preferences.
  if p_session_token is not null then
    raise exception 'Notification preferences are parent-controlled' using errcode = '42501';
  end if;
  if not public.is_phase4_learner_actor(p_learner_id, null) then
    raise exception 'Unauthorized to update notification preferences' using errcode = '42501';
  end if;
  insert into public.social_notification_preferences (learner_id) values (p_learner_id)
  on conflict (learner_id) do nothing;
  select * into v_pref from public.social_notification_preferences where learner_id = p_learner_id for update;
  update public.social_notification_preferences set
    reaction_received = coalesce(p_reaction_received, v_pref.reaction_received),
    comment_received = coalesce(p_comment_received, v_pref.comment_received),
    mention = coalesce(p_mention, v_pref.mention),
    challenge_available = coalesce(p_challenge_available, v_pref.challenge_available),
    badge_awarded = coalesce(p_badge_awarded, v_pref.badge_awarded),
    community_announcement = coalesce(p_community_announcement, v_pref.community_announcement),
    moderation_alert = coalesce(p_moderation_alert, v_pref.moderation_alert),
    community_governance_alert = coalesce(p_community_governance_alert, v_pref.community_governance_alert),
    updated_by = auth.uid(), updated_at = now()
  where learner_id = p_learner_id returning * into v_pref;
  return jsonb_build_object('learner_id', p_learner_id,
    'reaction_received', v_pref.reaction_received, 'comment_received', v_pref.comment_received,
    'mention', v_pref.mention, 'challenge_available', v_pref.challenge_available,
    'badge_awarded', v_pref.badge_awarded, 'community_announcement', v_pref.community_announcement,
    'moderation_alert', v_pref.moderation_alert,
    'community_governance_alert', v_pref.community_governance_alert);
end;
$$;
revoke all on function public.update_social_notification_preferences(uuid, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, text) from public, anon;
grant execute on function public.update_social_notification_preferences(uuid, boolean, boolean, boolean, boolean, boolean, boolean, boolean, boolean, text) to authenticated;

create or replace function public.get_unread_notification_count(
  p_learner_id uuid, p_session_token text default null)
returns integer language plpgsql stable security definer set search_path = '' as $$
declare v_n integer;
begin
  if not public.is_phase4_learner_actor(p_learner_id, p_session_token) then
    raise exception 'Unauthorized to view learner notifications' using errcode = '42501';
  end if;
  select count(*)::integer into v_n from public.social_notifications
   where recipient_learner_id = p_learner_id and not is_read
     and (actor_learner_id is null or not exists (
       select 1 from public.learner_blocks b
       where (b.blocker_learner_id = p_learner_id and b.blocked_learner_id = actor_learner_id)
          or (b.blocker_learner_id = actor_learner_id and b.blocked_learner_id = p_learner_id)));
  return v_n;
end;
$$;
revoke all on function public.get_unread_notification_count(uuid, text) from public, anon;
grant execute on function public.get_unread_notification_count(uuid, text) to authenticated;

create or replace function public.get_my_membership_requests(
  p_learner_id uuid, p_session_token text default null, p_limit integer default 25)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_out jsonb;
begin
  if not public.is_phase4_learner_actor(p_learner_id, p_session_token) then
    raise exception 'Unauthorized learner' using errcode = '42501';
  end if;
  select coalesce(jsonb_agg(row_to_json(r) order by r.requested_at desc), '[]'::jsonb) into v_out from (
    select mr.id, mr.community_id, c.name as community_name, c.community_tier,
      mr.status, mr.requested_at, mr.reviewed_at
    from public.community_membership_requests mr
    join public.communities c on c.id = mr.community_id and c.country_code = (
      select country_code from public.learners where id = p_learner_id)
    where mr.learner_id = p_learner_id
    order by mr.requested_at desc
    limit greatest(1, least(coalesce(p_limit, 25), 50))
  ) r;
  return v_out;
end;
$$;
revoke all on function public.get_my_membership_requests(uuid, text, integer) from public, anon;
grant execute on function public.get_my_membership_requests(uuid, text, integer) to authenticated;

create or replace function public.share_lesson_resource(
  p_learner_id uuid, p_lesson_id uuid, p_title text, p_content text,
  p_community_id uuid default null, p_session_token text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_post public.social_posts%rowtype; v_lesson public.lessons%rowtype;
begin
  if not public.is_phase4_learner_actor(p_learner_id, p_session_token) then
    raise exception 'Unauthorized to share resources for learner' using errcode = '42501';
  end if;
  select * into v_lesson from public.lessons where id = p_lesson_id;
  if not found or not v_lesson.is_published or v_lesson.status <> 'published' then
    raise exception 'Resource is not available' using errcode = '23514';
  end if;
  if not public.can_access_learning_lesson_for_learner(p_lesson_id, p_learner_id, p_session_token) then
    raise exception 'Resource is not available' using errcode = '23514';
  end if;
  if not exists (select 1 from public.learners where id = p_learner_id and status = 'active')
     or public.has_active_restriction(p_learner_id, 'suspended')
     or public.has_active_restriction(p_learner_id, 'posting_banned') then
    raise exception 'Posting is restricted' using errcode = '42501';
  end if;
  perform public.enforce_social_rate_limit(p_learner_id, 'resource_share', 20, 3600);
  insert into public.social_posts (author_learner_id, community_id, post_type, title, content, subject_id, topic_id, tags)
  values (p_learner_id, p_community_id, 'resource_share', btrim(p_title), btrim(p_content),
    v_lesson.subject_id, v_lesson.topic_id, '{}')
  returning * into v_post;
  insert into public.social_post_resources (post_id, lesson_id, shared_by_learner_id)
  values (v_post.id, p_lesson_id, p_learner_id);
  update public.learner_social_profiles set points = points + 10 where learner_id = p_learner_id;
  return jsonb_build_object('post_id', v_post.id, 'lesson_id', p_lesson_id,
    'post_type', 'resource_share', 'created_at', v_post.created_at);
end;
$$;
revoke all on function public.share_lesson_resource(uuid, uuid, text, text, uuid, text) from public, anon;
grant execute on function public.share_lesson_resource(uuid, uuid, text, text, uuid, text) to authenticated;

-- Feed v2 gains recipient-gated resource_lesson (Phase 3 body + 1 column).
drop function if exists public.get_social_feed_v2(uuid, text, text, uuid, uuid, timestamptz, uuid, integer, text);
create function public.get_social_feed_v2(
  p_viewer_learner_id uuid, p_scope text default 'for_you',
  p_post_type text default null, p_subject_id uuid default null,
  p_community_id uuid default null,
  p_cursor_created_at timestamptz default null, p_cursor_id uuid default null,
  p_limit integer default 20, p_session_token text default null)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_limit integer := greatest(1, least(coalesce(p_limit, 20), 50));
  v_posts jsonb; v_next_created timestamptz; v_next_id uuid;
  v_has_more boolean := false; v_viewer public.learners%rowtype;
begin
  if not public.can_access_social_learner(p_viewer_learner_id, p_session_token) then
    raise exception 'Unauthorized viewer learner' using errcode = '42501';
  end if;
  if coalesce(p_scope, 'for_you') not in ('for_you', 'following', 'community', 'school', 'country') then
    raise exception 'Invalid feed scope' using errcode = '23514';
  end if;
  if (p_cursor_created_at is null) <> (p_cursor_id is null) then
    raise exception 'Invalid feed cursor' using errcode = '23514';
  end if;
  select * into v_viewer from public.learners where id = p_viewer_learner_id;
  if not found then raise exception 'Unauthorized viewer learner' using errcode = '42501'; end if;
  with page as (
    select post.id, post.author_learner_id, profile.display_name as author_display_name,
      profile.avatar_preset as author_avatar_preset, post.community_id, post.post_type,
      post.title, post.content, post.tags, post.likes_count, post.comments_count,
      post.bookmarks_count, post.shares_count, post.created_at, post.subject_id,
      subject.name as subject_name,
      exists (select 1 from public.social_post_reactions r
        where r.post_id = post.id and r.learner_id = p_viewer_learner_id) as viewer_has_reacted,
      exists (select 1 from public.saved_posts s
        where s.post_id = post.id and s.learner_id = p_viewer_learner_id) as viewer_has_saved,
      exists (select 1 from public.social_post_shares sh
        where sh.post_id = post.id and sh.learner_id = p_viewer_learner_id) as viewer_has_shared,
      coalesce((select jsonb_agg(m.storage_path order by m.created_at)
        from public.social_post_media m
        where m.post_id = post.id and m.status = 'approved'), '[]'::jsonb) as media_paths,
      (select jsonb_build_object('lesson_id', l.id, 'title', l.title,
          'lesson_type', l.lesson_type, 'subject_id', l.subject_id,
          'subject_name', subj.name, 'topic_id', l.topic_id,
          'main_competence_id', l.main_competence_id,
          'specific_competence_id', l.specific_competence_id,
          'country_code', l.country_code, 'curriculum_id', l.curriculum_id,
          'route', '/learn/lessons/' || l.id::text)
        from public.social_post_resources spr
        join public.lessons l on l.id = spr.lesson_id
        left join public.subjects subj on subj.id = l.subject_id
        where spr.post_id = post.id and l.is_published and l.status = 'published'
          and public.can_access_learning_lesson_for_learner(l.id, p_viewer_learner_id, p_session_token))
      as resource_lesson
    from public.social_posts post
    join public.learner_social_profiles profile on profile.learner_id = post.author_learner_id
    left join public.subjects subject on subject.id = post.subject_id
    where post.status = 'published'
      and (p_post_type is null or post.post_type = p_post_type)
      and (p_subject_id is null or post.subject_id = p_subject_id)
      and (p_cursor_created_at is null or (post.created_at, post.id) < (p_cursor_created_at, p_cursor_id))
      and case coalesce(p_scope, 'for_you')
        when 'following' then exists (select 1 from public.learner_follows f
          where f.follower_learner_id = p_viewer_learner_id
            and f.target_learner_id = post.author_learner_id and f.status = 'active')
        when 'community' then post.community_id is not null
          and (p_community_id is null or post.community_id = p_community_id)
          and exists (select 1 from public.community_memberships mm
            where mm.community_id = post.community_id and mm.learner_id = p_viewer_learner_id)
        when 'school' then v_viewer.school_id is not null and exists (
          select 1 from public.learners a where a.id = post.author_learner_id and a.school_id = v_viewer.school_id)
        else true
      end
      and public.can_view_social_post(post.id, p_viewer_learner_id)
    order by post.created_at desc, post.id desc
    limit v_limit + 1
  ), windowed as (
    select p.*, count(*) over () as total_rows,
      row_number() over (order by p.created_at desc, p.id desc) as rn
    from page p
  ), trimmed as (
    select * from windowed where rn <= v_limit
  )
  select coalesce(jsonb_agg(to_jsonb(t) - 'total_rows' - 'rn' order by t.created_at desc, t.id desc), '[]'::jsonb),
         coalesce(max(t.total_rows), 0) > v_limit,
         (select created_at from trimmed order by created_at desc, id desc offset greatest(v_limit - 1, 0) limit 1),
         (select id from trimmed order by created_at desc, id desc offset greatest(v_limit - 1, 0) limit 1)
    into v_posts, v_has_more, v_next_created, v_next_id
  from trimmed t;
  return jsonb_build_object('posts', v_posts, 'has_more', v_has_more,
    'next_cursor_created_at', case when v_has_more then v_next_created end,
    'next_cursor_id', case when v_has_more then v_next_id end);
end;
$$;
revoke all on function public.get_social_feed_v2(uuid, text, text, uuid, uuid, timestamptz, uuid, integer, text) from public, anon;
grant execute on function public.get_social_feed_v2(uuid, text, text, uuid, uuid, timestamptz, uuid, integer, text) to authenticated;

-- Notify helpers route through prefs+dedupe (existing callers keep working;
-- moderation/governance notices honor preferences via notify_social_safe).
create or replace function public.notify_moderation_outcome(p_recipient_learner_id uuid, p_title text, p_body text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_recipient_learner_id is null then return; end if;
  perform public.notify_social_safe(p_recipient_learner_id, null, 'moderation_alert',
    left(p_title, 120), left(p_body, 500), '/social/notifications');
end;
$$;
revoke all on function public.notify_moderation_outcome(uuid, text, text) from public, anon, authenticated;

create or replace function public.notify_governance_action(
  p_recipient_learner_id uuid, p_actor_learner_id uuid, p_title text, p_body text,
  p_target_route text default null)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_recipient_learner_id is null then return; end if;
  perform public.notify_social_safe(p_recipient_learner_id, p_actor_learner_id,
    'community_governance_alert', left(p_title, 120), left(p_body, 500), p_target_route);
end;
$$;
revoke all on function public.notify_governance_action(uuid, uuid, text, text, text) from public, anon, authenticated, service_role;

-- Badge inserts notify via notify_social_safe trigger (challenge path also
-- calls it directly; dedupe makes double-delivery impossible).
create or replace function public.trg_notify_badge_awarded()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform public.notify_social_safe(new.learner_id, null, 'badge_awarded', 'Badge awarded',
    'You earned a new badge.', '/social/notifications',
    'badge:' || new.learner_id::text || ':' || new.badge_key);
  return new;
end;
$$;
drop trigger if exists trg_notify_badge_awarded on public.learner_badges;
create trigger trg_notify_badge_awarded after insert on public.learner_badges
  for each row execute function public.trg_notify_badge_awarded();
revoke all on function public.trg_notify_badge_awarded() from public, anon, authenticated;

commit;
