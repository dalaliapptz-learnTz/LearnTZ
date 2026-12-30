-- Teacher verification evidence: deletion integrity hardening.
--
-- Background: public.can_delete_teacher_verification_object (20261220000001)
-- denied owner deletion only for evidence referenced by an approved or
-- rejected application. Evidence referenced by a submitted, under_review or
-- withdrawn application could still be deleted by its owner, leaving the
-- immutable teacher_verification_applications.evidence_storage_paths pointing
-- at a missing storage object. Because that column can never be rewritten
-- after submission, a dangling reference permanently breaks the audit trail
-- for that application.
--
-- Fix: deny owner deletion for ANY object referenced by ANY application,
-- regardless of status. Unreferenced objects in the owner's own folder
-- remain deletable (failed-upload cleanup). The evidence RETENTION period
-- itself stays an open product/security/legal decision: this migration
-- invents no retention period and no automatic deletion; referenced
-- evidence is simply never owner-deletable.

begin;

create or replace function public.can_delete_teacher_verification_object(p_storage_path text)
returns boolean language plpgsql stable security definer set search_path = '' as $$
begin
  if (storage.foldername(p_storage_path))[1] <> 'teachers' then return false; end if;
  return not exists (
    select 1 from public.teacher_verification_applications a
    where p_storage_path = any (a.evidence_storage_paths)
  ) and public.can_upload_teacher_verification_object(p_storage_path);
end;
$$;

revoke all on function public.can_delete_teacher_verification_object(text) from public, anon;
grant execute on function public.can_delete_teacher_verification_object(text) to authenticated;

commit;
