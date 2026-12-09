begin;
select plan(25);

-- 1. Schema structure checks
select has_table('public', 'learner_sync_events', 'learner_sync_events table exists');
select has_column('public', 'learner_sync_events', 'client_event_id', 'has client_event_id column');
select has_column('public', 'learner_sync_events', 'event_type', 'has event_type column');

-- 2. Test setup: Auth users
insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at
)
values
  (
    '00000000-0000-0000-0000-000000000000',
    'e1000000-0000-0000-0000-000000000001',
    'authenticated', 'authenticated', 'parent_sync@learntz.test', '',
    now(), '{"provider":"email","providers":["email"]}',
    '{"full_name":"Sync Parent","country_code":"TZ"}', now(), now()
  ),
  (
    '00000000-0000-0000-0000-000000000002',
    'e1000000-0000-0000-0000-000000000002',
    'authenticated', 'authenticated', 'stranger_sync@learntz.test', '',
    now(), '{"provider":"email","providers":["email"]}',
    '{"full_name":"Stranger Sync","country_code":"TZ"}', now(), now()
  )
on conflict (id) do nothing;

set local role authenticated;
select set_config('request.jwt.claim.sub', 'e1000000-0000-0000-0000-000000000001', true);

-- Restore the legacy demo subject fixtures for this suite. Production hardening
-- archives these grade-less umbrella subjects by design.
reset role;
update public.subjects
set is_published = true
where id in (
  '30000000-0000-0000-0000-000000000101',
  '30000000-0000-0000-0000-000000000102'
);
set local role authenticated;
select set_config('request.jwt.claim.sub', 'e1000000-0000-0000-0000-000000000001', true);

-- Create learner
select set_config(
  'test.learner_id',
  (public.create_learner(
    '60000000-0000-0000-0000-000000000003',
    'Fatuma',
    null,
    'Sync',
    '2016-08-14',
    null,
    'TZ',
    '20000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000002',
    '20000000-0000-0000-0000-000000000010',
    (select id from public.education_grades where code = 'STANDARD_1'),
    null
  )).id::text,
  true
);

-- Stranger cannot sync or download offline pack
select set_config('request.jwt.claim.sub', 'e1000000-0000-0000-0000-000000000002', true);

select throws_ok(
  format('select public.sync_learner_offline_activity(%L::uuid, %L::jsonb)',
    current_setting('test.learner_id'), '[]'::text),
  '42501',
  'Authorized learner access is required',
  'Stranger cannot sync learner offline activity'
);

select throws_ok(
  format('select public.get_subject_offline_pack(%L::uuid, %L::uuid)',
    current_setting('test.learner_id'), '30000000-0000-0000-0000-000000000101'),
  '42501',
  'Authorized parent access is required for this learner',
  'Stranger cannot download subject offline pack'
);

-- Switch back to authorized parent
select set_config('request.jwt.claim.sub', 'e1000000-0000-0000-0000-000000000001', true);

-- Test 6: Sync offline reading progress (75%)
select is(
  (public.sync_learner_offline_activity(
    current_setting('test.learner_id')::uuid,
    jsonb_build_array(
      jsonb_build_object(
        'client_event_id', 'a0000000-0000-0000-0000-000000000001'::uuid,
        'event_type', 'reading_progress',
        'payload', jsonb_build_object(
          'lesson_id', '30000000-0000-0000-0000-000000000301'::uuid,
          'reading_progress_percent', 75
        ),
        'client_recorded_at', now()
      )
    )
  ) ->> 'events_processed')::integer,
  1,
  'First sync event processed successfully'
);

-- Test 7: Verify progress was recorded in learner_progress
select is(
  (select reading_progress_percent
   from public.learner_progress
   where learner_id = current_setting('test.learner_id')::uuid
     and lesson_id = '30000000-0000-0000-0000-000000000301'),
  75,
  'Learner progress reading_progress_percent set to 75%'
);

select public.sync_learner_offline_activity(
  current_setting('test.learner_id')::uuid,
  jsonb_build_array(
    jsonb_build_object(
      'client_event_id', 'a0000000-0000-0000-0000-000000000004'::uuid,
      'event_type', 'reading_progress',
      'payload', jsonb_build_object(
        'lesson_id', '30000000-0000-0000-0000-000000000301'::uuid,
        'reading_progress_percent', 100
      ),
      'client_recorded_at', now()
    )
  )
);

select is(
  (select status
   from public.learner_progress
   where learner_id = current_setting('test.learner_id')::uuid
     and lesson_id = '30000000-0000-0000-0000-000000000301'),
  'in_progress',
  'Reading progress reaching 100% does not claim lesson completion'
);

-- Test 8: Re-sending same event is recognized as duplicate (idempotent)
select is(
  (public.sync_learner_offline_activity(
    current_setting('test.learner_id')::uuid,
    jsonb_build_array(
      jsonb_build_object(
        'client_event_id', 'a0000000-0000-0000-0000-000000000001'::uuid,
        'event_type', 'reading_progress',
        'payload', jsonb_build_object(
          'lesson_id', '30000000-0000-0000-0000-000000000301'::uuid,
          'reading_progress_percent', 75
        ),
        'client_recorded_at', now()
      )
    )
  ) ->> 'events_duplicate')::integer,
  1,
  'Re-sent event identified as duplicate'
);

-- Test 9: Conflict resolution: sending lower progress (40%) does NOT decrease recorded 100%
select public.sync_learner_offline_activity(
  current_setting('test.learner_id')::uuid,
  jsonb_build_array(
    jsonb_build_object(
      'client_event_id', 'a0000000-0000-0000-0000-000000000002'::uuid,
      'event_type', 'reading_progress',
      'payload', jsonb_build_object(
        'lesson_id', '30000000-0000-0000-0000-000000000301'::uuid,
        'reading_progress_percent', 40
      ),
      'client_recorded_at', now()
    )
  )
);

select is(
  (select reading_progress_percent
   from public.learner_progress
   where learner_id = current_setting('test.learner_id')::uuid
     and lesson_id = '30000000-0000-0000-0000-000000000301'),
  100,
  'Conflict resolution keeps higher progress percent (100% retained over 40%)'
);

-- Test 11: Sync lesson_completed event completes the lesson
select public.sync_learner_offline_activity(
  current_setting('test.learner_id')::uuid,
  jsonb_build_array(
    jsonb_build_object(
      'client_event_id', 'a0000000-0000-0000-0000-000000000003'::uuid,
      'event_type', 'lesson_completed',
      'payload', jsonb_build_object(
        'lesson_id', '30000000-0000-0000-0000-000000000301'::uuid
      ),
      'client_recorded_at', now()
    )
  )
);

select is(
  (select status
   from public.learner_progress
   where learner_id = current_setting('test.learner_id')::uuid
     and lesson_id = '30000000-0000-0000-0000-000000000301'),
  'completed',
  'Status transitioned to completed'
);

select is(
  (select completion_source
   from public.learner_progress
   where learner_id = current_setting('test.learner_id')::uuid
     and lesson_id = '30000000-0000-0000-0000-000000000301'),
  'offline',
  'Offline completion records its source'
);

select is(
  (select completion_verification
   from public.learner_progress
   where learner_id = current_setting('test.learner_id')::uuid
     and lesson_id = '30000000-0000-0000-0000-000000000301'),
  'self_declared',
  'Offline completion is recorded as self-declared rather than verified mastery'
);

select cmp_ok(
  (select count(*)::integer
   from public.learner_progress_history
   where learner_id = current_setting('test.learner_id')::uuid
     and lesson_id = '30000000-0000-0000-0000-000000000301'
     and event_type = 'lesson_completed'),
  '>=',
  1,
  'Progress history records explicit lesson completion'
);

select is(
  (public.get_learner_learning_summary(
    current_setting('test.learner_id')::uuid
  ) ->> 'mastery_percent')::integer,
  0,
  'Self-declared lesson completion does not increase topic mastery'
);

-- Test 12: Offline pack download returns topics and flashcard decks
select is(
  (select (public.get_subject_offline_pack(
    current_setting('test.learner_id')::uuid,
    '30000000-0000-0000-0000-000000000101'::uuid
  ) ->> 'subject_name')),
  'Kiswahili',
  'Offline pack downloaded for Kiswahili subject'
);

select set_config('test.session_token', 'offline-session-token', true);
reset role;
insert into public.learner_sessions (
  learner_id, session_token_hash, session_status, expires_at
)
values (
  current_setting('test.learner_id')::uuid,
  public.hash_learner_secret('session_salt', current_setting('test.session_token')),
  'active',
  now() + interval '1 hour'
);

set local role anon;
select set_config('request.jwt.claim.sub', '', true);

select ok(
  jsonb_array_length(public.get_learner_learning_catalog_for_session(
    current_setting('test.learner_id')::uuid,
    current_setting('test.session_token')
  ) -> 'lessons') > 0,
  'Independent learner session receives its authorized learning catalogue'
);

select is(
  public.get_lesson_interactive_content_for_session(
    current_setting('test.learner_id')::uuid,
    '30000000-0000-0000-0000-000000000302'::uuid,
    current_setting('test.session_token')
  ) ->> 'title',
  'Matendo ya Namba Katika Maisha ya Kila Siku',
  'Independent learner session can read an entitled lesson'
);

select is(
  (public.get_learner_learning_catalog_for_session(
    current_setting('test.learner_id')::uuid,
    current_setting('test.session_token')
  ) -> 'summary' ->> 'mastery_percent')::integer,
  0,
  'Independent session summary does not derive mastery from completion'
);

select is(
  (public.get_learner_learning_catalog_for_session(
    current_setting('test.learner_id')::uuid,
    current_setting('test.session_token')
  ) -> 'summary' ->> 'has_active_subscription')::boolean,
  false,
  'Independent session reports only its own learner entitlement'
);

reset role;
-- Entitlement fixture: upgrade the parent to the real Basic plan (an ad-hoc
-- 'family' plan would collide with the active tz-family2-monthly row under
-- subscription_plans_tier_interval_unique) and supersede the auto-Free row
-- so exactly one active subscription remains.
update public.parent_subscriptions ps
set status = 'superseded'
from public.learners learner
where learner.id = current_setting('test.learner_id')::uuid
  and ps.parent_user_id = learner.created_by_parent_user_id
  and ps.status = 'active';

insert into public.parent_subscriptions (
  parent_user_id, plan_id, status, current_period_start, current_period_end
)
select
  learner.created_by_parent_user_id,
  plan.id,
  'active',
  now() - interval '1 day',
  now() + interval '1 day'
from public.learners learner
join public.subscription_plans plan
  on plan.country_code = learner.country_code
 and plan.code = 'tz-family-monthly'
 and plan.is_active
where learner.id = current_setting('test.learner_id')::uuid;

update public.lessons
set is_free_preview = false
where id = '30000000-0000-0000-0000-000000000302';

set local role anon;
select set_config('request.jwt.claim.sub', '', true);

select is(
  (public.get_learner_learning_catalog_for_session(
    current_setting('test.learner_id')::uuid,
    current_setting('test.session_token')
  ) -> 'summary' ->> 'has_active_subscription')::boolean,
  true,
  'Independent session resolves its own parent-managed entitlement'
);

select is(
  public.get_lesson_interactive_content_for_session(
    current_setting('test.learner_id')::uuid,
    '30000000-0000-0000-0000-000000000302'::uuid,
    current_setting('test.session_token')
  ) ->> 'title',
  'Matendo ya Namba Katika Maisha ya Kila Siku',
  'Active learner subscription unlocks non-preview lesson content'
);

select is(
  (public.sync_learner_offline_activity(
    current_setting('test.learner_id')::uuid,
    jsonb_build_array(
      jsonb_build_object(
        'client_event_id', 'a0000000-0000-0000-0000-000000000005'::uuid,
        'event_type', 'reading_progress',
        'payload', jsonb_build_object(
          'lesson_id', '30000000-0000-0000-0000-000000000302'::uuid,
          'reading_progress_percent', 40
        ),
        'client_recorded_at', now()
      )
    ),
    current_setting('test.session_token')
  ) ->> 'events_processed')::integer,
  1,
  'Independent learner offline sync applies the event to shared progress'
);

select throws_ok(
  format(
    'select public.sync_learner_offline_activity(%L::uuid, %L::jsonb, %L)',
    current_setting('test.learner_id'),
    '[]'::jsonb,
    'invalid-session-token'
  ),
  '42501',
  'Authorized learner access is required',
  'An invalid independent learner session cannot sync progress'
);

reset role;
select is(
  (select status
   from public.learner_progress
   where learner_id = current_setting('test.learner_id')::uuid
     and lesson_id = '30000000-0000-0000-0000-000000000302'),
  'in_progress',
  'Independent session progress is stored in the shared learner record'
);

select * from finish();
rollback;
