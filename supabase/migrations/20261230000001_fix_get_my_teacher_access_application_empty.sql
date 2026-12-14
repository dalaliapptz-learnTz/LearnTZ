-- ============================================================================
-- Fix: get_my_teacher_access_application() returned an all-null composite
-- (PostgREST serializes it as {"id":null,...}) instead of a JSON null for a
-- signed-in user who has never applied. The Flutter client treated only a
-- JSON null as "never applied", so the Become Teacher screen crashed into
-- its load-error state. Change the return type to jsonb: PostgREST emits a
-- literal `null` body for a NULL jsonb, and to_jsonb(row) otherwise. (A NULL
-- composite still serializes as an object of nulls over /rpc, which is why
-- the Dart client also defends against that shape.)
-- ============================================================================

begin;

-- Return type changes composite -> jsonb, so the old signature must go first.
drop function if exists public.get_my_teacher_access_application();

create function public.get_my_teacher_access_application()
returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_actor uuid := auth.uid();
  v_application public.teacher_access_applications;
begin
  if v_actor is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  select * into v_application from public.teacher_access_applications
   where applicant_user_id = v_actor
   order by created_at desc limit 1;
  if not found then
    return null;
  end if;
  return to_jsonb(v_application);
end; $$;
revoke all on function public.get_my_teacher_access_application() from public, anon;
grant execute on function public.get_my_teacher_access_application() to authenticated;

notify pgrst, 'reload schema';

commit;
