begin;
select plan(32);

select has_function('public','get_parent_social_feed',array['integer','timestamp with time zone','uuid']);
select has_function('public','publish_parent_social_post',array['text','text','text','text']);
select has_function('public','add_parent_social_comment',array['uuid','text','uuid']);
select has_function('public','toggle_parent_post_reaction',array['uuid','text']);
select has_function('public','toggle_parent_social_share',array['uuid']);
select has_function('public','toggle_parent_social_follow',array['text','uuid']);
select has_function('public','get_parent_social_people',array['integer']);
select has_function('public','prepare_parent_social_media_upload',array['text']);
select has_function('public','attach_parent_social_media',array['uuid','uuid']);
select has_function('public','get_public_parent_social_profile',array['uuid']);
select has_function('public','get_parent_social_public_profile',array['text','uuid']);

select ok(not has_function_privilege('anon','public.get_parent_social_feed(integer,timestamp with time zone,uuid)','execute'), 'anonymous cannot execute Parent feed');
select ok(not has_function_privilege('anon','public.publish_parent_social_post(text,text,text,text)','execute'), 'anonymous cannot publish as Parent');
select ok(not has_function_privilege('anon','public.add_parent_social_comment(uuid,text,uuid)','execute'), 'anonymous cannot comment as Parent');
select ok(has_function_privilege('authenticated','public.get_parent_social_feed(integer,timestamp with time zone,uuid)','execute'), 'authenticated role can call Parent feed');

select ok((select prosecdef and coalesce(proconfig,array[]::text[]) @> array['search_path=""']::text[] from pg_proc where oid='public.get_parent_social_feed(integer,timestamptz,uuid)'::regprocedure), 'Parent feed is SECURITY DEFINER with locked search path');
select matches(pg_get_functiondef('public.get_parent_social_feed(integer,timestamptz,uuid)'::regprocedure), 'can_parent_use_social\(v_parent\)', 'feed verifies authenticated Parent account');
select matches(pg_get_functiondef('public.get_parent_social_feed(integer,timestamptz,uuid)'::regprocedure), 'profile_visibility=''public''', 'feed filters public profiles');
select matches(pg_get_functiondef('public.get_parent_social_feed(integer,timestamptz,uuid)'::regprocedure), 'post\.visibility=''public''', 'feed excludes other parents private posts');
select matches(pg_get_functiondef('public.get_parent_social_feed(integer,timestamptz,uuid)'::regprocedure), 'viewer\.country_code=learner\.country_code', 'learner posts preserve same-country privacy while parent and teacher posts are global');
select matches(pg_get_functiondef('public.can_verify_parent_social_media(text)'::regprocedure), 'parent_user_id=auth\.uid\(\)', 'media verifier only accepts the authenticated parent owner');
select matches(pg_get_functiondef('public.attach_parent_social_media(uuid,uuid)'::regprocedure), 'author_parent_user_id=v_parent', 'media can attach only to the authenticated parent own post');
select matches(pg_get_functiondef('public.prepare_parent_social_media_upload(text)'::regprocedure), 'v_path:=''parents/''\|\|v_parent', 'upload slot path uses the authenticated parent account id');
select matches(pg_get_functiondef('public.publish_parent_social_post(text,text,text,text)'::regprocedure), 'author_parent_user_id', 'publishing assigns Parent account actor');
select matches(pg_get_functiondef('public.get_public_parent_social_profile(uuid)'::regprocedure), 'profile_visibility=''public''', 'public Parent profile lookup excludes private profiles');
select matches(pg_get_functiondef('public.get_parent_social_public_profile(text,uuid)'::regprocedure), 'viewer\.country_code=l\.country_code', 'learner public profile lookup preserves same-country privacy');
select matches(pg_get_functiondef('public.add_parent_social_comment(uuid,text,uuid)'::regprocedure), 'parent_user_id', 'comments assign Parent account actor');
select matches(pg_get_functiondef('public.toggle_parent_post_reaction(uuid,text)'::regprocedure), 'parent_user_id', 'reactions assign Parent account actor');
select matches(pg_get_functiondef('public.can_parent_view_social_post(uuid)'::regprocedure), 'profile_visibility=''public''', 'post visibility follows author public setting');
select matches(pg_get_functiondef('public.prepare_parent_social_media_upload(text)'::regprocedure), '''parents/''\|\|v_parent', 'media upload paths are owned by authenticated Parent');
select ok((select relrowsecurity from pg_class where oid='public.parent_social_follows'::regclass), 'Parent follow records have RLS enabled');

set local role authenticated;
select throws_ok($$select public.get_parent_social_feed()$$,'42501','Parent account required','authenticated non-Parent cannot enter Parent feed');
reset role;

select * from finish();
rollback;
