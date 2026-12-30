-- Association termination is append-only history: it clears the teacher's
-- current school association without deleting the teacher profile or content.
begin;

create or replace function public.terminate_school_teacher_association(p_association_id uuid,p_reason text)
returns void language plpgsql security definer set search_path='' as $$
declare v_assoc public.school_teacher_associations%rowtype; v_actor uuid:=auth.uid(); v_page uuid;
begin
  select * into v_assoc from public.school_teacher_associations where id=p_association_id for update;
  if not found or v_assoc.status<>'active' then raise exception 'Active association not found' using errcode='22023'; end if;
  select p.id into v_page from public.school_pages p where p.school_id=v_assoc.school_id;
  if v_actor<>v_assoc.teacher_user_id and not public.is_current_school_page_manager(v_page) then raise exception 'Teacher or school manager required' using errcode='42501'; end if;
  if char_length(btrim(coalesce(p_reason,'')))<3 then raise exception 'A reason is required' using errcode='22023'; end if;
  update public.school_teacher_associations set status='terminated',decided_by=v_actor,decision_reason=btrim(p_reason),decided_at=now(),updated_at=now() where id=v_assoc.id;
  update public.teacher_profiles set school_id=null,updated_at=now() where user_id=v_assoc.teacher_user_id and school_id=v_assoc.school_id;
  insert into public.school_page_audit_logs(school_page_id,actor_user_id,action,previous_status,new_status,reason,details)
    values(v_page,v_actor,'teacher_association_terminated','active','terminated',btrim(p_reason),jsonb_build_object('teacher_user_id',v_assoc.teacher_user_id));
end; $$;
revoke all on function public.terminate_school_teacher_association(uuid,text) from public,anon;
grant execute on function public.terminate_school_teacher_association(uuid,text) to authenticated;

commit;
