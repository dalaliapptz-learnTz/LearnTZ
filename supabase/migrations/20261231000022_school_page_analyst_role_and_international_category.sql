-- ============================================================================
-- Add 'analyst' role to school_managers and 'international' to
-- school_ownership_catalog.
-- ============================================================================

begin;

alter table public.school_managers
  drop constraint if exists school_managers_role_check,
  add constraint school_managers_role_check
    check (manager_role in ('owner', 'administrator', 'editor', 'moderator', 'analyst', 'communications_manager'));

insert into public.school_ownership_catalog (code, label_en, label_sw, sort_order)
values ('international', 'International School', 'Shule ya Kimataifa', 45)
on conflict (code) do update
set label_en = excluded.label_en,
    label_sw = excluded.label_sw,
    sort_order = excluded.sort_order,
    is_enabled = true,
    updated_at = now();

create or replace function public.manage_school_page_staff(
  p_school_page_id uuid,
  p_target_email_or_id text,
  p_manager_role text,
  p_grant boolean,
  p_reason text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_actor_role text;
  v_target_user_id uuid;
begin
  if v_actor is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;

  select manager_role into v_actor_role
  from public.school_managers
  where school_page_id = p_school_page_id and user_id = v_actor and revoked_at is null;

  if v_actor_role not in ('owner', 'administrator') then
    raise exception 'Only school page owners or administrators can manage staff' using errcode = '42501';
  end if;

  if p_manager_role not in ('administrator', 'editor', 'moderator', 'analyst', 'communications_manager') then
    raise exception 'Invalid staff role (use transfer_school_page_ownership for owner)' using errcode = '22023';
  end if;

  if p_manager_role = 'administrator' and v_actor_role <> 'owner' then
    raise exception 'Only the page owner can grant or revoke administrator role' using errcode = '42501';
  end if;

  if btrim(p_target_email_or_id) ~ '^[0-9a-fA-F-]{36}$' then
    v_target_user_id := btrim(p_target_email_or_id)::uuid;
  else
    select id into v_target_user_id
    from auth.users
    where lower(email) = lower(btrim(p_target_email_or_id))
    limit 1;
  end if;

  if v_target_user_id is null then
    raise exception 'User not found for staff assignment' using errcode = '22023';
  end if;

  if exists (
    select 1 from public.school_managers m
    where m.school_page_id = p_school_page_id and m.user_id = v_target_user_id
      and m.manager_role = 'owner' and m.revoked_at is null
  ) then
    raise exception 'Cannot modify page owner via staff assignment' using errcode = '42501';
  end if;

  if p_grant then
    insert into public.school_managers (school_page_id, user_id, manager_role, status, granted_by)
    values (p_school_page_id, v_target_user_id, p_manager_role, 'active', v_actor)
    on conflict (school_page_id, user_id) do update
    set manager_role = excluded.manager_role,
        status = 'active',
        granted_by = v_actor,
        granted_at = now(),
        revoked_at = null;
  else
    update public.school_managers
    set revoked_at = now(),
        status = 'revoked'
    where school_page_id = p_school_page_id
      and user_id = v_target_user_id
      and revoked_at is null;
  end if;

  insert into public.school_page_audit_logs (
    school_page_id, actor_user_id, action, reason, details
  ) values (
    p_school_page_id, v_actor,
    case when p_grant then 'staff_granted' else 'staff_revoked' end,
    nullif(btrim(coalesce(p_reason, '')), ''),
    jsonb_build_object('target_user_id', v_target_user_id, 'role', p_manager_role)
  );

  return jsonb_build_object('school_page_id', p_school_page_id, 'target_user_id', v_target_user_id, 'granted', p_grant);
end;
$$;
revoke all on function public.manage_school_page_staff(uuid, text, text, boolean, text) from public, anon;
grant execute on function public.manage_school_page_staff(uuid, text, text, boolean, text) to authenticated;

commit;
