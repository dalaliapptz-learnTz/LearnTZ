begin;
select plan(30);

-- Session-token overloads exist (Phase 2/3 mutations callable as anon).
select has_function('public', 'create_social_post',
  array['uuid','text','text','text','uuid','uuid','text[]','uuid','text'],
  'create_social_post accepts p_session_token');
select has_function('public', 'add_post_comment',
  array['uuid','uuid','text','uuid','text'],
  'add_post_comment accepts p_session_token');
select has_function('public', 'toggle_post_reaction',
  array['uuid','uuid','text','text'],
  'toggle_post_reaction accepts p_session_token');
select has_function('public', 'toggle_save_post',
  array['uuid','uuid','text'],
  'toggle_save_post accepts p_session_token');
select has_function('public', 'share_post',
  array['uuid','uuid','text','uuid'],
  'share_post accepts p_session_token + p_community_id');
select has_function('public', 'toggle_follow_learner',
  array['uuid','uuid','text'],
  'toggle_follow_learner accepts p_session_token');
select has_function('public', 'block_learner',
  array['uuid','uuid','text','text'],
  'block_learner accepts p_session_token');
select has_function('public', 'unblock_learner',
  array['uuid','uuid','text'],
  'unblock_learner accepts p_session_token');
select has_function('public', 'mute_learner',
  array['uuid','uuid','text','text'],
  'mute_learner accepts p_session_token');
select has_function('public', 'unmute_learner',
  array['uuid','uuid','text'],
  'unmute_learner accepts p_session_token');
select has_function('public', 'get_blocked_learners',
  array['uuid','text'],
  'get_blocked_learners accepts p_session_token');
select has_function('public', 'get_muted_learners',
  array['uuid','text'],
  'get_muted_learners accepts p_session_token');
select has_function('public', 'mute_community',
  array['uuid','uuid','text'],
  'mute_community accepts p_session_token');
select has_function('public', 'unmute_community',
  array['uuid','uuid','text'],
  'unmute_community accepts p_session_token');
select has_function('public', 'report_social_content',
  array['uuid','text','uuid','text','text','text'],
  'report_social_content accepts p_session_token');
select has_function('public', 'submit_moderation_appeal',
  array['uuid','uuid','text','text'],
  'submit_moderation_appeal accepts p_session_token');
select has_function('public', 'attach_media_to_post',
  array['uuid','uuid','uuid','text'],
  'attach_media_to_post accepts p_session_token');
select has_function('public', 'prepare_social_media_upload',
  array['uuid','text','text'],
  'prepare_social_media_upload accepts p_session_token');
select has_function('public', 'join_community',
  array['uuid','uuid','text'],
  'join_community accepts p_session_token');
select has_function('public', 'leave_community',
  array['uuid','uuid','text'],
  'leave_community accepts p_session_token');
select has_function('public', 'send_channel_message',
  array['uuid','uuid','text','text'],
  'send_channel_message accepts p_session_token');
select has_function('public', 'get_social_media_signed_path',
  array['text','uuid','text'],
  'signed media path gate accepts viewer + token');
select has_function('public', 'can_upload_social_media_object',
  array['text','text'],
  'token-aware upload helper exists');
select has_function('public', 'can_upload_social_media_object',
  array['text'],
  'original 1-arg upload helper preserved for storage policies');

-- Anon EXECUTE (session learners call PostgREST as anon; bodies authorize).
select ok(has_function_privilege('anon',
  'public.create_social_post(uuid,text,text,text,uuid,uuid,text[],uuid,text)', 'EXECUTE'),
  'anon can execute session-token create_social_post');
select ok(has_function_privilege('anon',
  'public.toggle_follow_learner(uuid,uuid,text)', 'EXECUTE'),
  'anon can execute session-token toggle_follow_learner');
select ok(has_function_privilege('anon',
  'public.get_social_media_signed_path(text,uuid,text)', 'EXECUTE'),
  'anon can execute signed media gate (edge re-verifies)');

-- Tokenless media helper must deny an unknown learner (no table access).
select ok(not public.can_upload_social_media_object(
    'learners/00000000-0000-0000-0000-000000000000/none.png'),
  'upload helper denies unknown pending paths');

-- Old parent-only overloads dropped (no ambiguous resolution).
select ok((select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and proname='toggle_follow_learner' and pg_get_function_identity_arguments(p.oid) = 'p_follower_learner_id uuid, p_target_learner_id uuid') = 0,
  'old toggle_follow_learner overload dropped');
select ok((select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and proname='create_social_post' and pg_get_function_identity_arguments(p.oid) not like '%p_session_token%') = 0,
  'old create_social_post overload dropped');

select * from finish();
rollback;
