-- ============================================================================
-- LearnTZ Batch 6A-1S: Security Corrections
-- ============================================================================
-- Corrective migration (ordered after 009 & 010):
--   1. Admin session revocation: require revoked_at is null in
--      assert_admin_mfa_verified() and add revoke_admin_sessions().
--   2. Complete administrative MFA enforcement across all remaining privileged
--      SECURITY DEFINER administrative RPCs granted to authenticated.
--   3. Close per-learner progression bypasses in get_lesson_practice_quiz,
--      get_lesson_interactive_content, get_lesson_interactive_content_for_learner,
--      and can_access_learning_lesson_for_learner.
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- 1. Admin Session Revocation & Hardened assert_admin_mfa_verified()
-- ----------------------------------------------------------------------------
create or replace function public.assert_admin_mfa_verified()
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_admin_id uuid;
begin
  -- Preserve legitimate backend/service_role workflows.
  if auth.role() = 'service_role' then
    return;
  end if;

  if v_uid is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;

  select ap.id into v_admin_id
  from public.admin_profiles ap
  where ap.auth_user_id = v_uid
    and ap.account_status = 'ACTIVE'
  limit 1;

  if v_admin_id is null then
    raise exception 'Active administrator profile required' using errcode = '42501';
  end if;

  if coalesce(auth.jwt() ->> 'aal', '') = 'aal2' then
    return;
  end if;

  if exists (
    select 1
    from public.admin_sessions s
    where s.admin_id = v_admin_id
      and s.mfa_verified = true
      and s.revoked_at is null
      and s.expires_at > now()
  ) then
    return;
  end if;

  raise exception 'Administrator MFA verification (AAL2) is required'
    using errcode = '42501';
end;
$$;

revoke all on function public.assert_admin_mfa_verified() from public, anon, authenticated;

create or replace function public.revoke_admin_sessions()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_admin_id uuid;
  v_revoked_count integer := 0;
begin
  if v_uid is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;

  select ap.id into v_admin_id
  from public.admin_profiles ap
  where ap.auth_user_id = v_uid
  limit 1;

  if v_admin_id is null then
    return 0;
  end if;

  update public.admin_sessions
  set revoked_at = now()
  where admin_id = v_admin_id
    and revoked_at is null;

  get diagnostics v_revoked_count = row_count;

  if v_revoked_count > 0 then
    insert into public.admin_audit_logs (
      admin_id,
      action,
      resource_type,
      resource_id,
      metadata
    )
    values (
      v_admin_id,
      'REVOKE_ADMIN_SESSIONS',
      'admin_sessions',
      v_admin_id::text,
      jsonb_build_object(
        'revoked_count', v_revoked_count,
        'timestamp', now()
      )
    );
  end if;

  return v_revoked_count;
end;
$$;

revoke all on function public.revoke_admin_sessions() from public, anon;
grant execute on function public.revoke_admin_sessions() to authenticated;

-- ----------------------------------------------------------------------------
-- 2. Complete Administrative MFA Enforcement on Remaining Privileged RPCs
-- ----------------------------------------------------------------------------

-- 2.1 assign_user_role
create or replace function public.assign_user_role(
  p_user_id uuid,
  p_role text,
  p_country_code text default null
)
returns public.user_roles
language plpgsql
security definer
set search_path = ''
as $$
declare
  target_profile public.profiles;
  assignment_record public.user_roles;
  normalized_country text := nullif(upper(btrim(coalesce(p_country_code, ''))), '');
begin
  perform public.assert_admin_mfa_verified();

  if auth.role() is distinct from 'service_role' and not public.has_role('super_admin') then
    raise exception 'Super administrator authorization is required' using errcode = '42501';
  end if;

  select * into target_profile
  from public.profiles
  where id = p_user_id;
  if not found then
    raise exception 'Target user profile % was not found', p_user_id using errcode = '22023';
  end if;

  if p_role not in (
    'super_admin', 'country_admin', 'content_admin',
    'finance_admin', 'support_admin', 'parent', 'learner',
    'curriculum_editor', 'curriculum_reviewer',
    'curriculum_approver', 'curriculum_admin'
  ) then
    raise exception 'Invalid role: %', p_role using errcode = '22023';
  end if;

  if p_role in ('country_admin', 'curriculum_editor', 'curriculum_reviewer', 'curriculum_approver', 'curriculum_admin') then
    if normalized_country is null then
      raise exception 'A country code is required for country-scoped role %', p_role using errcode = '22023';
    end if;
    if not exists (
      select 1 from public.countries
      where country_code = normalized_country and is_enabled
    ) then
      raise exception 'Country code % is not a valid enabled country', normalized_country using errcode = '22023';
    end if;
  else
    if normalized_country is not null and p_role in ('super_admin', 'parent', 'learner') then
      raise exception 'Country code must be null for role %', p_role using errcode = '22023';
    end if;
  end if;

  insert into public.user_roles (user_id, role, country_code)
  values (p_user_id, p_role, normalized_country)
  on conflict (user_id, role, coalesce(country_code, ''))
  do update set updated_at = now()
  returning * into assignment_record;

  return assignment_record;
end;
$$;

revoke all on function public.assign_user_role(uuid, text, text) from public, anon;
grant execute on function public.assign_user_role(uuid, text, text) to authenticated, service_role;

-- 2.2 revoke_user_role
create or replace function public.revoke_user_role(
  p_user_id uuid,
  p_role text,
  p_country_code text default null
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  normalized_country text := nullif(upper(btrim(coalesce(p_country_code, ''))), '');
  deleted_count integer := 0;
begin
  perform public.assert_admin_mfa_verified();

  if auth.role() is distinct from 'service_role' and not public.has_role('super_admin') then
    raise exception 'Super administrator authorization is required' using errcode = '42501';
  end if;

  if p_role = 'super_admin' then
    if (
      select count(*)
      from public.user_roles
      where role = 'super_admin' and user_id <> p_user_id
    ) < 1 then
      raise exception 'Cannot revoke the last super administrator' using errcode = '55000';
    end if;
  end if;

  delete from public.user_roles
  where user_id = p_user_id
    and role = p_role
    and (country_code is not distinct from normalized_country);

  get diagnostics deleted_count = row_count;
  return deleted_count > 0;
end;
$$;

revoke all on function public.revoke_user_role(uuid, text, text) from public, anon;
grant execute on function public.revoke_user_role(uuid, text, text) to authenticated, service_role;

-- 2.3 create_admin_invitation
create or replace function public.create_admin_invitation(
  p_email text,
  p_full_name text,
  p_role_name text,
  p_country_scope text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  inviting_admin public.admin_profiles;
  token_secret text;
  token_hash text;
  role_rec public.admin_roles;
  new_invitation public.admin_invitations;
  normalized_country text := nullif(upper(btrim(coalesce(p_country_scope, ''))), '');
  normalized_email text := lower(btrim(p_email));
begin
  perform public.assert_admin_mfa_verified();

  select ap.* into inviting_admin
  from public.admin_profiles ap
  join public.admin_user_roles aur on aur.admin_id = ap.id
  join public.admin_roles ar on ar.id = aur.role_id
  where ap.auth_user_id = auth.uid()
    and ap.account_status = 'ACTIVE'
    and ar.role_name in ('SUPER_ADMIN', 'SECURITY_ADMIN')
    and aur.approval_status = 'APPROVED';

  if inviting_admin.id is null and not public.is_current_super_admin() then
    raise exception 'Administrative authorization required to issue admin invitations' using errcode = '42501';
  end if;

  select * into role_rec
  from public.admin_roles
  where role_name = p_role_name;
  if not found then
    raise exception 'Invalid administrative role: %', p_role_name using errcode = '22023';
  end if;

  if p_role_name = 'COUNTRY_ADMIN' and normalized_country is null then
    raise exception 'Country code is required for COUNTRY_ADMIN role' using errcode = '22023';
  end if;

  token_secret := encode(extensions.gen_random_bytes(32), 'hex');
  token_hash := encode(extensions.digest(token_secret, 'sha256'), 'hex');

  insert into public.admin_invitations (
    email,
    full_name,
    role_name,
    country_scope,
    token_hash,
    invited_by,
    expires_at
  )
  values (
    normalized_email,
    btrim(p_full_name),
    p_role_name,
    normalized_country,
    token_hash,
    inviting_admin.id,
    now() + interval '72 hours'
  )
  returning * into new_invitation;

  insert into public.admin_audit_logs (
    admin_id,
    action,
    resource_type,
    resource_id,
    metadata
  )
  values (
    inviting_admin.id,
    'CREATE_ADMIN_INVITATION',
    'admin_invitations',
    new_invitation.id::text,
    jsonb_build_object(
      'invited_email', normalized_email,
      'role', p_role_name,
      'country_scope', normalized_country,
      'expires_at', new_invitation.expires_at
    )
  );

  return jsonb_build_object(
    'invitation_id', new_invitation.id,
    'email', new_invitation.email,
    'role', new_invitation.role_name,
    'country_scope', new_invitation.country_scope,
    'token', token_secret,
    'expires_at', new_invitation.expires_at
  );
end;
$$;

revoke all on function public.create_admin_invitation(text, text, text, text) from public, anon;
grant execute on function public.create_admin_invitation(text, text, text, text) to authenticated;

-- 2.4 revoke_admin_invitation
create or replace function public.revoke_admin_invitation(
  p_invitation_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  inv_rec public.admin_invitations;
  acting_admin public.admin_profiles;
begin
  perform public.assert_admin_mfa_verified();

  select ap.* into acting_admin
  from public.admin_profiles ap
  where ap.auth_user_id = auth.uid();

  if not public.is_current_super_admin() then
    raise exception 'Super administrator authorization required to revoke invitations' using errcode = '42501';
  end if;

  update public.admin_invitations
  set revoked_at = now()
  where id = p_invitation_id
    and accepted_at is null
    and revoked_at is null
  returning * into inv_rec;

  if not found then
    return false;
  end if;

  insert into public.admin_audit_logs (
    admin_id,
    action,
    resource_type,
    resource_id,
    metadata
  )
  values (
    acting_admin.id,
    'REVOKE_ADMIN_INVITATION',
    'admin_invitations',
    p_invitation_id::text,
    jsonb_build_object('email', inv_rec.email, 'role', inv_rec.role_name)
  );

  return true;
end;
$$;

revoke all on function public.revoke_admin_invitation(uuid) from public, anon;
grant execute on function public.revoke_admin_invitation(uuid) to authenticated;

-- 2.5 resolve_admin_account_request
create or replace function public.resolve_admin_account_request(
  p_user_id uuid,
  p_new_status text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.assert_admin_mfa_verified();

  if auth.uid() is null or (
    not public.has_role('super_admin')
    and not public.has_role('support_admin')
  ) then
    raise exception 'Support or super administrator authorization is required'
      using errcode = '42501';
  end if;

  if p_new_status not in ('active', 'deactivated', 'deleted') then
    raise exception 'Invalid target account status: %', p_new_status
      using errcode = '22023';
  end if;

  update public.account_status
  set status = p_new_status,
      updated_at = now()
  where user_id = p_user_id
    and status in ('deactivation_requested', 'deletion_requested');

  if not found then
    raise exception 'No pending account request found for user %', p_user_id
      using errcode = '22023';
  end if;

  perform public.write_audit_log(
    auth.uid(),
    p_user_id,
    'account_status.resolved',
    jsonb_build_object('new_status', p_new_status)
  );
end;
$$;

revoke all on function public.resolve_admin_account_request(uuid, text) from public, anon;
grant execute on function public.resolve_admin_account_request(uuid, text) to authenticated;

-- 2.6 restrict_teacher_social
create or replace function public.restrict_teacher_social(
  p_teacher_user_id uuid,
  p_kind text,
  p_reason text,
  p_expires_at timestamptz default null
)
returns public.teacher_restrictions
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_profile public.teacher_profiles;
  v_result public.teacher_restrictions;
begin
  if v_actor is null and auth.role() is distinct from 'service_role' then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  perform public.assert_admin_mfa_verified();

  if p_kind not in ('suspended','posting_banned') then
    raise exception 'Invalid teacher social restriction kind' using errcode = '22023';
  end if;
  if char_length(btrim(coalesce(p_reason, ''))) = 0
     or char_length(btrim(p_reason)) > 500 then
    raise exception 'A valid restriction reason is required' using errcode = '22023';
  end if;
  if p_expires_at is not null and p_expires_at <= now() then
    raise exception 'Restriction expiry must be in the future' using errcode = '22023';
  end if;
  select * into v_profile from public.teacher_profiles where user_id = p_teacher_user_id;
  if not found then
    raise exception 'Teacher profile not found' using errcode = '22023';
  end if;
  if v_actor = p_teacher_user_id then
    raise exception 'Teachers cannot restrict their own social access' using errcode = '42501';
  end if;
  if not public.can_admin_education_country(v_profile.country_code) then
    raise exception 'Not authorized to restrict teachers for this country' using errcode = '42501';
  end if;

  insert into public.teacher_restrictions (
    teacher_user_id, kind, reason, starts_at, expires_at, created_by
  ) values (
    p_teacher_user_id, p_kind, btrim(p_reason), now(), p_expires_at, v_actor
  ) returning * into v_result;

  perform public.write_audit_log(
    v_actor, p_teacher_user_id, 'teacher.social_restriction_created',
    jsonb_build_object('restriction_id', v_result.id, 'kind', p_kind,
      'country_code', v_profile.country_code, 'reason', btrim(p_reason),
      'expires_at', p_expires_at,
      'verification_status', v_profile.verification_status)
  );
  return v_result;
end;
$$;

revoke all on function public.restrict_teacher_social(uuid, text, text, timestamptz) from public, anon;
grant execute on function public.restrict_teacher_social(uuid, text, text, timestamptz) to authenticated;

-- 2.7 lift_teacher_social_restriction
create or replace function public.lift_teacher_social_restriction(
  p_restriction_id uuid,
  p_reason text default null
)
returns public.teacher_restrictions
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor uuid := auth.uid();
  v_restriction public.teacher_restrictions;
  v_profile public.teacher_profiles;
  v_result public.teacher_restrictions;
begin
  if v_actor is null and auth.role() is distinct from 'service_role' then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  perform public.assert_admin_mfa_verified();

  if char_length(btrim(coalesce(p_reason, ''))) > 500 then
    raise exception 'Restriction lift reason is too long' using errcode = '22023';
  end if;
  select * into v_restriction from public.teacher_restrictions
   where id = p_restriction_id for update;
  if not found then
    raise exception 'Teacher social restriction not found' using errcode = '22023';
  end if;
  select * into v_profile from public.teacher_profiles where user_id = v_restriction.teacher_user_id;
  if v_actor = v_restriction.teacher_user_id then
    raise exception 'Teachers cannot lift their own social restriction' using errcode = '42501';
  end if;
  if not public.can_admin_education_country(v_profile.country_code) then
    raise exception 'Not authorized to lift restrictions for this country' using errcode = '42501';
  end if;
  if v_restriction.lifted_at is not null then
    raise exception 'Teacher social restriction is already lifted' using errcode = '23514';
  end if;

  update public.teacher_restrictions
     set lifted_at = now(), lifted_by = v_actor
   where id = p_restriction_id returning * into v_result;

  perform public.write_audit_log(
    v_actor, v_restriction.teacher_user_id, 'teacher.social_restriction_lifted',
    jsonb_build_object('restriction_id', p_restriction_id, 'kind', v_restriction.kind,
      'country_code', v_profile.country_code, 'reason', nullif(btrim(coalesce(p_reason, '')), ''),
      'verification_status', v_profile.verification_status)
  );
  return v_result;
end;
$$;

revoke all on function public.lift_teacher_social_restriction(uuid, text) from public, anon;
grant execute on function public.lift_teacher_social_restriction(uuid, text) to authenticated;

-- 2.8 review_exam_question
create or replace function public.review_exam_question(
  p_question_id uuid,
  p_decision text,
  p_notes text default null
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_current record;
  v_new_status text;
begin
  perform public.assert_admin_mfa_verified();

  if v_uid is null then
    raise exception 'Authentication required';
  end if;

  if not (
    public.has_role('super_admin')
    or exists (
      select 1 from public.user_roles
      where user_id = auth.uid()
        and role in ('curriculum_admin', 'content_admin')
    )
  ) then
    raise exception 'Curriculum reviewer privileges required';
  end if;

  select * into v_current
  from public.exam_extracted_questions
  where id = p_question_id;

  if not found then
    raise exception 'Exam question not found';
  end if;

  if p_decision = 'verified' then
    v_new_status := 'verified';
    update public.exam_extracted_questions
    set verification_status = v_new_status,
        verified_by = v_uid,
        updated_at = now()
    where id = p_question_id;

  elsif p_decision = 'approved' then
    if v_current.verified_by is not null and v_current.verified_by = v_uid and not public.has_role('super_admin') then
      raise exception 'Two-party governance violation: Question must be approved by a distinct staff member from the verifier.';
    end if;

    v_new_status := 'approved';
    update public.exam_extracted_questions
    set verification_status = v_new_status,
        approved_by = v_uid,
        updated_at = now()
    where id = p_question_id;

  elsif p_decision in ('rejected', 'changes_requested') then
    v_new_status := 'rejected';
    update public.exam_extracted_questions
    set verification_status = v_new_status,
        updated_at = now()
    where id = p_question_id;
  else
    raise exception 'Invalid review decision: %', p_decision;
  end if;

  insert into public.exam_question_reviews (
    question_id,
    reviewer_id,
    decision,
    notes
  ) values (
    p_question_id,
    v_uid,
    p_decision,
    p_notes
  );

  return jsonb_build_object(
    'question_id', p_question_id,
    'verification_status', v_new_status,
    'reviewer_id', v_uid,
    'decision', p_decision,
    'reviewed_at', now()
  );
end;
$$;

revoke all on function public.review_exam_question(uuid, text, text) from public, anon;
grant execute on function public.review_exam_question(uuid, text, text) to authenticated;

-- 2.9 review_curriculum_source_rights
create or replace function public.review_curriculum_source_rights(
  p_source_id uuid,
  p_status text,
  p_note text,
  p_evidence_url text default null
)
returns public.curriculum_sources
language plpgsql
security definer
set search_path = ''
as $$
declare
  source_record public.curriculum_sources;
  source_country text;
begin
  if auth.uid() is null and auth.role() is distinct from 'service_role' then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  perform public.assert_admin_mfa_verified();

  if p_status is null or p_status not in (
    'permission_pending', 'authorized', 'public_domain', 'restricted'
  ) or char_length(btrim(coalesce(p_note, ''))) not between 1 and 2000 then
    raise exception 'A valid rights decision and review note are required'
      using errcode = '22023';
  end if;
  if p_evidence_url is not null
     and p_evidence_url !~ '^https://[^[:space:]]+$' then
    raise exception 'The rights evidence URL must use HTTPS'
      using errcode = '22023';
  end if;

  select authority.country_code into source_country
  from public.curriculum_sources source
  join public.curriculum_authorities authority
    on authority.id = source.authority_id
  where source.id = p_source_id;
  if not found then
    raise exception 'The curriculum source is unavailable'
      using errcode = '22023';
  end if;
  if not public.has_curriculum_role(
    source_country,
    array['curriculum_reviewer', 'curriculum_admin']
  ) then
    raise exception 'Curriculum reviewer authorization is required'
      using errcode = '42501';
  end if;

  update public.curriculum_sources
  set usage_rights_status = p_status,
      usage_rights_reviewed_by = auth.uid(),
      usage_rights_reviewed_at = now(),
      usage_rights_evidence_url = p_evidence_url,
      usage_rights_note = btrim(p_note)
  where id = p_source_id
    and verification_status = 'verified'
    and verified_by <> auth.uid()
    and (created_by is null or created_by <> auth.uid())
  returning * into source_record;
  if not found then
    raise exception 'Only a source verified by another user can receive a rights decision'
      using errcode = '55000';
  end if;

  insert into public.curriculum_source_rights_history (
    source_id, usage_rights_status, reviewer_user_id, evidence_url, note
  )
  values (
    p_source_id, p_status, auth.uid(), p_evidence_url, btrim(p_note)
  );
  perform public.write_audit_log(
    auth.uid(),
    null,
    'curriculum.source_rights_reviewed',
    jsonb_build_object(
      'source_id', p_source_id,
      'usage_rights_status', p_status
    )
  );
  return source_record;
end;
$$;

revoke all on function public.review_curriculum_source_rights(uuid, text, text, text) from public, anon;
grant execute on function public.review_curriculum_source_rights(uuid, text, text, text) to authenticated;

-- 2.10 review_curriculum_import_item
create or replace function public.review_curriculum_import_item(
  p_item_id uuid,
  p_decision text,
  p_note text default null
)
returns public.curriculum_import_items
language plpgsql
security definer
set search_path = ''
as $$
declare
  item_record public.curriculum_import_items;
  job_record public.curriculum_import_jobs;
  actor_country text;
begin
  if auth.uid() is null and auth.role() is distinct from 'service_role' then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  perform public.assert_admin_mfa_verified();

  if p_decision is null or p_decision not in ('approved', 'rejected')
     or char_length(coalesce(p_note, '')) > 2000 then
    raise exception 'A valid review decision is required'
      using errcode = '22023';
  end if;

  select item.* into item_record
  from public.curriculum_import_items item
  where item.id = p_item_id
  for update;
  if not found then
    raise exception 'The curriculum item is unavailable'
      using errcode = '22023';
  end if;
  select job.* into job_record
  from public.curriculum_import_jobs job
  where job.id = item_record.job_id
  for update;
  actor_country := public.curriculum_version_country(item_record.version_id);
  if not public.has_curriculum_role(
    actor_country, array['curriculum_reviewer', 'curriculum_admin']
  ) then
    raise exception 'Curriculum reviewer authorization is required'
      using errcode = '42501';
  end if;
  if job_record.status <> 'in_review'
     or item_record.review_status <> 'pending'
     or item_record.created_by = auth.uid() then
    raise exception 'Only another user''s pending item in an in-review job can be reviewed'
      using errcode = '55000';
  end if;
  if p_decision = 'rejected'
     and char_length(btrim(coalesce(p_note, ''))) = 0 then
    raise exception 'A rejection note is required'
      using errcode = '22023';
  end if;

  update public.curriculum_import_items
  set review_status = p_decision,
      reviewed_by = auth.uid(),
      reviewed_at = now(),
      review_note = nullif(btrim(coalesce(p_note, '')), '')
  where id = p_item_id
  returning * into item_record;

  insert into public.curriculum_import_item_review_history (
    item_id, decision, reviewer_user_id, note
  )
  values (
    p_item_id, p_decision, auth.uid(),
    nullif(btrim(coalesce(p_note, '')), '')
  );
  if not exists (
    select 1
    from public.curriculum_import_items item
    where item.job_id = job_record.id
      and item.review_status = 'pending'
  ) then
    update public.curriculum_import_jobs
    set status = 'reviewed', completed_at = now()
    where id = job_record.id;
    insert into public.curriculum_import_job_history (
      job_id, from_status, to_status, actor_user_id, note
    )
    values (
      job_record.id, 'in_review', 'reviewed', auth.uid(),
      'All extracted items have a human decision'
    );
  end if;
  perform public.write_audit_log(
    auth.uid(),
    null,
    'curriculum.import_item_reviewed',
    jsonb_build_object(
      'item_id', p_item_id,
      'decision', p_decision,
      'job_id', job_record.id
    )
  );
  return item_record;
end;
$$;

revoke all on function public.review_curriculum_import_item(uuid, text, text) from public, anon;
grant execute on function public.review_curriculum_import_item(uuid, text, text) to authenticated;

-- 2.11 get_super_admin_control_centre_stats
create or replace function public.get_super_admin_control_centre_stats()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  total_learners integer := 0;
  total_parents integer := 0;
  total_subscriptions integer := 0;
  total_exams integer := 0;
  total_admins integer := 0;
  active_countries integer := 0;
  open_tickets integer := 0;
  country_breakdown jsonb;
  recent_audits jsonb;
begin
  perform public.assert_admin_mfa_verified();

  if not public.is_current_super_admin() then
    raise exception 'Super administrator authorization required to access Control Centre metrics' using errcode = '42501';
  end if;

  select count(*) into total_learners from public.learners where not is_demo;
  select count(*) into total_parents from public.parent_accounts where not is_demo;
  select count(*) into active_countries from public.countries where is_enabled = true;
  select count(*) into total_admins from public.admin_profiles where account_status = 'ACTIVE' and not is_demo;

  if exists (select 1 from information_schema.tables where table_schema = 'public' and table_name = 'parent_subscriptions') then
    select count(*) into total_subscriptions from public.parent_subscriptions where status = 'active' and not is_demo;
  end if;

  if exists (select 1 from information_schema.tables where table_schema = 'public' and table_name = 'national_exams') then
    select count(*) into total_exams from public.national_exams;
  end if;

  if exists (select 1 from information_schema.tables where table_schema = 'public' and table_name = 'support_tickets') then
    select count(*) into open_tickets from public.support_tickets where status in ('open', 'pending');
  end if;

  select jsonb_agg(
    jsonb_build_object(
      'country_code', c.country_code,
      'country_name', c.display_name,
      'currency_code', c.currency_code,
      'is_enabled', c.is_enabled,
      'learner_count', coalesce(l_cnt.cnt, 0),
      'parent_count', coalesce(p_cnt.cnt, 0)
    ) order by c.country_code
  ) into country_breakdown
  from public.countries c
  left join (
    select country_code, count(*) as cnt from public.learners where not is_demo group by country_code
  ) l_cnt on l_cnt.country_code = c.country_code
  left join (
    select country_code, count(*) as cnt from public.parent_accounts where not is_demo group by country_code
  ) p_cnt on p_cnt.country_code = c.country_code;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'id', a.id,
        'action_type', a.action_type,
        'target_entity', a.target_entity,
        'target_id', a.target_id,
        'created_at', a.created_at,
        'admin_name', coalesce(p.full_name, 'System')
      ) order by a.created_at desc
    ),
    '[]'::jsonb
  ) into recent_audits
  from (
    select * from public.admin_audit_logs order by created_at desc limit 10
  ) a
  left join public.admin_profiles p on p.id = a.admin_id;

  return jsonb_build_object(
    'total_learners', total_learners,
    'total_parents', total_parents,
    'total_subscriptions', total_subscriptions,
    'total_exams', total_exams,
    'total_admins', total_admins,
    'active_countries', active_countries,
    'open_tickets', open_tickets,
    'system_health', 'OPERATIONAL',
    'country_breakdown', coalesce(country_breakdown, '[]'::jsonb),
    'recent_audits', coalesce(recent_audits, '[]'::jsonb)
  );
end;
$$;

revoke all on function public.get_super_admin_control_centre_stats() from public, anon;
grant execute on function public.get_super_admin_control_centre_stats() to authenticated;

-- 2.12 get_admin_dashboard_stats
create or replace function public.get_admin_dashboard_stats()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  acting_user uuid := auth.uid();
  is_global boolean := false;
  allowed_countries text[];
  countries_count integer := 0;
  parents_count integer := 0;
  learners_count integer := 0;
  account_requests_count integer := 0;
  imports_count integer := 0;
begin
  perform public.assert_admin_mfa_verified();

  if acting_user is null or not exists (
    select 1 from public.user_roles r
    where r.user_id = acting_user and r.role not in ('parent', 'learner')
  ) then
    raise exception 'Administrative authorization is required' using errcode = '42501';
  end if;

  is_global := public.has_role('super_admin')
    or exists (
      select 1 from public.user_roles r
      where r.user_id = acting_user
        and r.role in ('support_admin', 'finance_admin', 'content_admin')
        and r.country_code is null
    );

  if not is_global then
    select array_agg(distinct r.country_code)
    into allowed_countries
    from public.user_roles r
    where r.user_id = acting_user and r.country_code is not null;
  end if;

  select count(*) into countries_count
  from public.countries c
  where c.is_enabled
    and (is_global or c.country_code = any(coalesce(allowed_countries, '{}'::text[])));

  select count(*) into parents_count
  from public.parent_accounts p
  where is_global or p.country_code = any(coalesce(allowed_countries, '{}'::text[]));

  select count(*) into learners_count
  from public.learners l
  where l.status = 'active'
    and (is_global or l.country_code = any(coalesce(allowed_countries, '{}'::text[])));

  if public.has_role('super_admin') or public.has_role('support_admin') or public.has_role('country_admin') then
    select count(*) into account_requests_count
    from public.account_status s
    join public.parent_accounts p on p.user_id = s.user_id
    where s.status in ('deactivation_requested', 'deletion_requested')
      and (is_global or p.country_code = any(coalesce(allowed_countries, '{}'::text[])));
  end if;

  select count(*) into imports_count
  from public.curriculum_import_jobs j
  join public.curricula cur on cur.id = j.curriculum_id
  where j.status in ('queued', 'processing', 'in_review')
    and (is_global or cur.country_code = any(coalesce(allowed_countries, '{}'::text[])));

  return jsonb_build_object(
    'enabled_countries', countries_count,
    'parent_accounts', parents_count,
    'active_learners', learners_count,
    'pending_account_requests', account_requests_count,
    'pending_curriculum_imports', imports_count
  );
end;
$$;

revoke all on function public.get_admin_dashboard_stats() from public, anon;
grant execute on function public.get_admin_dashboard_stats() to authenticated;

-- 2.13 list_admin_account_requests
create or replace function public.list_admin_account_requests()
returns table (
  user_id uuid,
  full_name text,
  country_code text,
  status text,
  request_reason text,
  requested_at timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform public.assert_admin_mfa_verified();

  if auth.uid() is null or (
    not public.has_role('super_admin')
    and not public.has_role('support_admin')
  ) then
    raise exception 'Support or super administrator authorization is required'
      using errcode = '42501';
  end if;

  return query
  select
    s.user_id,
    p.full_name,
    pa.country_code,
    s.status,
    s.request_reason,
    s.requested_at
  from public.account_status s
  join public.profiles p on p.id = s.user_id
  join public.parent_accounts pa on pa.user_id = s.user_id
  where s.status in ('deactivation_requested', 'deletion_requested')
  order by s.requested_at asc nulls last;
end;
$$;

revoke all on function public.list_admin_account_requests() from public, anon;
grant execute on function public.list_admin_account_requests() to authenticated;

-- 2.14 list_admin_audit_logs
create or replace function public.list_admin_audit_logs(
  p_limit integer default 50,
  p_offset integer default 0,
  p_action_filter text default null
)
returns table (
  id uuid,
  actor_user_id uuid,
  target_user_id uuid,
  action text,
  metadata jsonb,
  created_at timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  safe_limit integer := least(greatest(coalesce(p_limit, 50), 1), 200);
  safe_offset integer := greatest(coalesce(p_offset, 0), 0);
begin
  perform public.assert_admin_mfa_verified();

  if auth.uid() is null or (
    not public.has_role('super_admin')
    and not public.has_role('support_admin')
  ) then
    raise exception 'Support or super administrator authorization is required'
      using errcode = '42501';
  end if;

  return query
  select
    a.id,
    a.actor_user_id,
    a.target_user_id,
    a.action,
    a.metadata,
    a.created_at
  from public.audit_logs a
  where p_action_filter is null or a.action ilike ('%' || p_action_filter || '%')
  order by a.created_at desc
  limit safe_limit
  offset safe_offset;
end;
$$;

revoke all on function public.list_admin_audit_logs(integer, integer, text) from public, anon;
grant execute on function public.list_admin_audit_logs(integer, integer, text) to authenticated;

-- 2.15 get_admin_progression_analytics
create or replace function public.get_admin_progression_analytics(p_country_code text default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_country text := nullif(btrim(coalesce(p_country_code, '')), '');
  v_effective_country text;
  v_total_learners int := 0;
  v_active_learners_7d int := 0;
  v_active_learners_30d int := 0;
  v_avg_mastery numeric := 0;
  v_completion_rate numeric := 0;
  v_avg_streak numeric := 0;
  v_at_risk_count int := 0;
  v_mastery_distribution jsonb := '{}'::jsonb;
  v_engagement_trend jsonb := '[]'::jsonb;
  v_subject_mastery jsonb := '[]'::jsonb;
  v_at_risk_learners jsonb := '[]'::jsonb;
  v_generated_at timestamptz := now();
  v_is_global_analytics boolean := false;
  v_analytics_countries text[] := '{}';
begin
  if v_user_id is null and auth.role() is distinct from 'service_role' then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  perform public.assert_admin_mfa_verified();

  select
    exists (
      select 1 from public.admin_profiles ap
      join public.admin_user_roles aur on aur.admin_id = ap.id
      join public.admin_roles ar on ar.id = aur.role_id
      left join public.admin_role_permissions arp on arp.role_id = ar.id
      left join public.admin_permissions aperm on aperm.id = arp.permission_id
      where ap.auth_user_id = v_user_id
        and ap.account_status = 'ACTIVE'
        and aur.approval_status = 'APPROVED'
        and aur.country_code is null
        and (ar.role_name = 'ANALYTICS_ADMIN' or aperm.permission_key = 'analytics:view')
    ),
    coalesce(array_agg(distinct upper(aur.country_code)) filter (where aur.country_code is not null), '{}')
  into v_is_global_analytics, v_analytics_countries
  from public.admin_profiles ap
  left join public.admin_user_roles aur on aur.admin_id = ap.id
  left join public.admin_roles ar on ar.id = aur.role_id
  left join public.admin_role_permissions arp on arp.role_id = ar.id
  left join public.admin_permissions aperm on aperm.id = arp.permission_id
  where ap.auth_user_id = v_user_id
    and ap.account_status = 'ACTIVE'
    and aur.approval_status = 'APPROVED'
    and (ar.role_name = 'ANALYTICS_ADMIN' or aperm.permission_key = 'analytics:view');

  if public.has_role('super_admin', null) then
    v_effective_country := v_country;
  elsif public.has_role('country_admin', v_country) and v_country is not null then
    v_effective_country := v_country;
  elsif v_country is not null and public.has_role('country_admin', v_country) then
    v_effective_country := v_country;
  else
    if v_country is not null then
      if not (
        public.has_role('country_admin', v_country)
        or public.can_admin_education_country(v_country)
        or v_is_global_analytics
        or upper(v_country) = any(v_analytics_countries)
      ) then
        raise exception 'Not authorized for country %', v_country using errcode = '42501';
      end if;
      v_effective_country := v_country;
    else
      if v_is_global_analytics
         or public.has_role('super_admin', null) then
        v_effective_country := null;
      elsif coalesce(array_length(v_analytics_countries, 1), 0) > 0 then
        v_effective_country := v_analytics_countries[1];
      else
        select ur.country_code into v_effective_country
        from public.user_roles ur
        where ur.user_id = v_user_id
          and ur.role = 'country_admin'
          and ur.country_code is not null
        order by ur.created_at
        limit 1;
        if v_effective_country is null then
          raise exception 'Not authorized' using errcode = '42501';
        end if;
      end if;
    end if;
  end if;

  select count(*)::int into v_total_learners
  from public.learners ln
  where ln.status = 'active'
    and (v_effective_country is null or ln.country_code = v_effective_country);

  select
    count(distinct case when da.activity_date >= (current_date - interval '7 days') then da.learner_id end)::int,
    count(distinct da.learner_id)::int
  into v_active_learners_7d, v_active_learners_30d
  from public.learner_daily_activity da
  join public.learners ln on ln.id = da.learner_id
  where da.activity_date >= (current_date - interval '30 days')
    and (v_effective_country is null or ln.country_code = v_effective_country);

  with learner_mastery as (
    select
      ln.id as learner_id,
      case when count(tp.id) = 0 then 0 else least(100, greatest(0, round((
        count(*) filter (where m.mastery_status = 'mastered')::numeric
        + count(*) filter (where m.mastery_status = 'proficient') * 0.7
        + count(*) filter (where m.mastery_status = 'in_progress') * 0.3
      ) / count(tp.id) * 100)::numeric)) end as mastery_pct
    from public.learners ln
    left join public.subjects sb
      on sb.is_published
     and sb.country_code = ln.country_code
     and sb.curriculum_id = ln.curriculum_id
     and sb.education_level_id = ln.education_level_id
     and (sb.grade_id is null or sb.grade_id = ln.grade_id)
    left join public.topics tp on tp.subject_id = sb.id and tp.is_published
    left join public.learner_topic_mastery m
      on m.topic_id = tp.id and m.learner_id = ln.id
    where ln.status = 'active'
      and (v_effective_country is null or ln.country_code = v_effective_country)
    group by ln.id
  ),
  lesson_totals as (
    select
      count(distinct ls.id)::numeric as total_lessons,
      count(distinct case when lp.status = 'completed' then ls.id end)::numeric as completed_lessons
    from public.subjects sb
    join public.topics tp on tp.subject_id = sb.id and tp.is_published
    join public.lessons ls on ls.topic_id = tp.id and ls.is_published and ls.status = 'published'
    left join public.learner_progress lp on lp.lesson_id = ls.id
    left join public.learners ln on ln.id = lp.learner_id
    where sb.is_published
      and (v_effective_country is null or sb.country_code = v_effective_country)
      and (ln.id is null or ln.status = 'active')
  )
  select
    coalesce(round(avg(lm.mastery_pct), 2), 0),
    coalesce(case when max(lt.total_lessons) > 0
      then round(max(lt.completed_lessons) / max(lt.total_lessons) * 100, 2) else 0 end, 0)
  into v_avg_mastery, v_completion_rate
  from learner_mastery lm
  cross join lesson_totals lt;

  select coalesce(round(avg(gp.current_streak)::numeric, 2), 0) into v_avg_streak
  from public.learner_gamification_profiles gp
  join public.learners ln on ln.id = gp.learner_id
  where ln.status = 'active'
    and (v_effective_country is null or ln.country_code = v_effective_country);

  with learner_mastery as (
    select
      ln.id as learner_id,
      case when count(tp.id) = 0 then 0 else least(100, greatest(0, round((
        count(*) filter (where m.mastery_status = 'mastered')::numeric
        + count(*) filter (where m.mastery_status = 'proficient') * 0.7
        + count(*) filter (where m.mastery_status = 'in_progress') * 0.3
      ) / count(tp.id) * 100)::numeric)) end as mastery_pct
    from public.learners ln
    left join public.subjects sb
      on sb.is_published
     and sb.country_code = ln.country_code
     and sb.curriculum_id = ln.curriculum_id
     and sb.education_level_id = ln.education_level_id
     and (sb.grade_id is null or sb.grade_id = ln.grade_id)
    left join public.topics tp on tp.subject_id = sb.id and tp.is_published
    left join public.learner_topic_mastery m
      on m.topic_id = tp.id and m.learner_id = ln.id
    where ln.status = 'active'
      and (v_effective_country is null or ln.country_code = v_effective_country)
    group by ln.id
  )
  select jsonb_build_object(
    'not_started', count(*) filter (where lm.mastery_pct = 0),
    'beginning', count(*) filter (where lm.mastery_pct > 0 and lm.mastery_pct < 40),
    'developing', count(*) filter (where lm.mastery_pct >= 40 and lm.mastery_pct < 70),
    'proficient', count(*) filter (where lm.mastery_pct >= 70 and lm.mastery_pct < 90),
    'mastered', count(*) filter (where lm.mastery_pct >= 90)
  ) into v_mastery_distribution
  from learner_mastery lm;

  select coalesce(jsonb_agg(day_obj order by day_obj ->> 'date'), '[]'::jsonb)
  into v_engagement_trend
  from (
    select jsonb_build_object(
      'date', d::text,
      'active_learners', count(distinct da.learner_id)
    ) as day_obj
    from generate_series(current_date - interval '13 days', current_date, interval '1 day') d
    left join public.learner_daily_activity da
      on da.activity_date = d::date
    left join public.learners ln on ln.id = da.learner_id
    where (v_effective_country is null or ln.country_code = v_effective_country
           or ln.id is null)
    group by d
  ) trend;

  select coalesce(jsonb_agg(subj_obj order by (subj_obj ->> 'average_mastery_percent')::numeric desc), '[]'::jsonb)
  into v_subject_mastery
  from (
    select jsonb_build_object(
      'subject_id', sb.id,
      'subject_name', sb.name,
      'average_mastery_percent',
        case when count(distinct tp.id) = 0 then 0 else least(100, greatest(0, round((
          count(distinct case when m.mastery_status = 'mastered' then m.topic_id end)::numeric
          + count(distinct case when m.mastery_status = 'proficient' then m.topic_id end) * 0.7
          + count(distinct case when m.mastery_status = 'in_progress' then m.topic_id end) * 0.3
        ) / greatest(count(distinct (ln.id, tp.id)), 1) * 100)::numeric)) end,
      'learners_count', count(distinct ln.id),
      'mastered_topics', count(distinct case when m.mastery_status = 'mastered' then tp.id end)
    ) as subj_obj
    from public.subjects sb
    join public.topics tp on tp.subject_id = sb.id and tp.is_published
    left join public.learners ln
      on ln.status = 'active'
     and ln.country_code = sb.country_code
     and ln.curriculum_id = sb.curriculum_id
     and ln.education_level_id = sb.education_level_id
     and (sb.grade_id is null or sb.grade_id = ln.grade_id)
    left join public.learner_topic_mastery m
      on m.topic_id = tp.id and m.learner_id = ln.id
    where sb.is_published
      and (v_effective_country is null or sb.country_code = v_effective_country)
    group by sb.id, sb.name
  ) subjects_agg;

  with learner_stats as (
    select
      ln.id as learner_id,
      ln.first_name,
      ln.last_name,
      ln.country_code,
      ln.created_at,
      max(da.activity_date) as last_activity_date,
      case when count(distinct tp.id) = 0 then 0 else least(100, greatest(0, round((
        count(*) filter (where m.mastery_status = 'mastered')::numeric
        + count(*) filter (where m.mastery_status = 'proficient') * 0.7
        + count(*) filter (where m.mastery_status = 'in_progress') * 0.3
      ) / count(distinct tp.id) * 100)::numeric)) end as mastery_pct
    from public.learners ln
    left join public.learner_daily_activity da
      on da.learner_id = ln.id
     and da.activity_date >= (current_date - interval '60 days')
    left join public.subjects sb
      on sb.is_published
     and sb.country_code = ln.country_code
     and sb.curriculum_id = ln.curriculum_id
     and sb.education_level_id = ln.education_level_id
     and (sb.grade_id is null or sb.grade_id = ln.grade_id)
    left join public.topics tp on tp.subject_id = sb.id and tp.is_published
    left join public.learner_topic_mastery m
      on m.topic_id = tp.id and m.learner_id = ln.id
    where ln.status = 'active'
      and (v_effective_country is null or ln.country_code = v_effective_country)
    group by ln.id, ln.first_name, ln.last_name, ln.country_code, ln.created_at
  ),
  at_risk as (
    select
      ls.*,
      case
        when ls.last_activity_date is null
          and ls.created_at < now() - interval '14 days' then 'inactive_14d_never_active'
        when ls.last_activity_date < current_date - interval '14 days' then 'inactive_14d'
        when ls.mastery_pct < 20
          and ls.last_activity_date >= current_date - interval '14 days' then 'low_mastery'
        else null
      end as risk_reason
    from learner_stats ls
  )
  select
    count(*) filter (where risk_reason is not null)::int,
    coalesce(jsonb_agg(
      jsonb_build_object(
        'learner_id', ar.learner_id,
        'first_name', ar.first_name,
        'last_name', ar.last_name,
        'country_code', ar.country_code,
        'mastery_percent', ar.mastery_pct,
        'last_activity_date', ar.last_activity_date,
        'risk_reason', ar.risk_reason
      ) order by ar.mastery_pct asc
    ) filter (where risk_reason is not null), '[]'::jsonb)
  into v_at_risk_count, v_at_risk_learners
  from at_risk ar;

  return jsonb_build_object(
    'country_code', v_effective_country,
    'generated_at', v_generated_at,
    'total_learners', v_total_learners,
    'active_learners_7d', v_active_learners_7d,
    'active_learners_30d', v_active_learners_30d,
    'average_mastery_percent', v_avg_mastery,
    'completion_rate_percent', v_completion_rate,
    'average_streak_days', v_avg_streak,
    'at_risk_count', v_at_risk_count,
    'mastery_distribution', v_mastery_distribution,
    'engagement_trend', v_engagement_trend,
    'subject_mastery', v_subject_mastery,
    'at_risk_learners', v_at_risk_learners
  );
end;
$$;

revoke all on function public.get_admin_progression_analytics(text) from public, anon;
grant execute on function public.get_admin_progression_analytics(text) to authenticated;

-- ----------------------------------------------------------------------------
-- 3. Close Per-Learner Progression Bypasses
-- ----------------------------------------------------------------------------

-- 3.1 can_access_learning_lesson_for_learner: enforce per-learner unlock
create or replace function public.can_access_learning_lesson_for_learner(
  p_lesson_id uuid,
  p_learner_id uuid,
  p_session_token text default null
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.lessons l
    join public.topics t on t.id = l.topic_id
    join public.subjects s on s.id = t.subject_id
    where l.id = p_lesson_id
      and (
        (
          auth.uid() is not null
          and (
            (l.author_id = auth.uid() and public.can_author_lesson(s.country_code))
            or public.can_review_lesson(s.country_code)
            or public.can_publish_lesson(s.country_code)
            or public.has_role('content_admin', s.country_code)
            or public.has_role('curriculum_admin', s.country_code)
            or public.has_role('super_admin')
          )
        )
        or (
          l.is_published = true
          and l.status = 'published'
          and t.is_published = true
          and s.is_published = true
          and (
            (
              auth.uid() is not null
              and public.is_authorized_learner_access(p_learner_id, p_session_token)
              and (
                l.is_free_preview
                or (
                  public.has_active_parent_subscription(auth.uid())
                  and coalesce(
                    (public._evaluate_lesson_unlock(p_learner_id, l.id) ->> 'unlocked')::boolean,
                    false
                  ) = true
                )
              )
            )
            or (
              public.is_active_learner_session_for(p_learner_id, p_session_token)
              and (
                l.is_free_preview
                or (
                  public.has_active_learner_subscription_for_session(p_learner_id, p_session_token)
                  and coalesce(
                    (public._evaluate_lesson_unlock(p_learner_id, l.id) ->> 'unlocked')::boolean,
                    false
                  ) = true
                )
              )
            )
          )
        )
      )
  );
$$;

revoke all on function public.can_access_learning_lesson_for_learner(uuid, uuid, text)
  from public, anon;
grant execute on function public.can_access_learning_lesson_for_learner(uuid, uuid, text)
  to authenticated;

-- 3.2 get_lesson_interactive_content(p_lesson_id): restrict legacy no-learner
--     endpoint so paid non-preview lessons require learner-scoped RPC.
create or replace function public.get_lesson_interactive_content(
  p_lesson_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_lesson public.lessons;
  v_topic public.topics;
  v_subject public.subjects;
  v_blocks jsonb;
  v_is_staff boolean := false;
begin
  if auth.uid() is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;

  select l.* into v_lesson
  from public.lessons l
  where l.id = p_lesson_id;

  if not found then
    raise exception 'Lesson not found or not published' using errcode = '22023';
  end if;

  select t.* into v_topic from public.topics t where t.id = v_lesson.topic_id;
  select s.* into v_subject from public.subjects s where s.id = v_topic.subject_id;

  v_is_staff := (
    (v_lesson.author_id = auth.uid() and public.can_author_lesson(v_subject.country_code))
    or public.can_review_lesson(v_subject.country_code)
    or public.can_publish_lesson(v_subject.country_code)
    or public.has_role('content_admin', v_subject.country_code)
    or public.has_role('curriculum_admin', v_subject.country_code)
    or public.has_role('super_admin')
  );

  if not v_is_staff then
    if not (
      v_lesson.is_published
      and v_lesson.status = 'published'
      and v_topic.is_published
      and v_subject.is_published
      and v_lesson.is_free_preview
    ) then
      raise exception 'Learner-scoped lesson access is required for non-preview lessons'
        using errcode = '42501';
    end if;
  end if;

  if v_lesson.content_blocks is null or jsonb_array_length(v_lesson.content_blocks) = 0 then
    v_blocks := jsonb_build_array(
      jsonb_build_object(
        'type', 'markdown',
        'body', v_lesson.body_markdown
      )
    );
  else
    v_blocks := v_lesson.content_blocks;
  end if;

  return jsonb_build_object(
    'id', v_lesson.id,
    'topic_id', v_lesson.topic_id,
    'title', v_lesson.title,
    'summary', v_lesson.summary,
    'estimated_minutes', v_lesson.estimated_minutes,
    'is_free_preview', v_lesson.is_free_preview,
    'body_markdown', v_lesson.body_markdown,
    'content_blocks', v_blocks
  );
end;
$$;

revoke all on function public.get_lesson_interactive_content(uuid) from public, anon;
grant execute on function public.get_lesson_interactive_content(uuid) to authenticated;

-- 3.3 get_lesson_interactive_content_for_learner(p_learner_id, p_lesson_id)
create or replace function public.get_lesson_interactive_content_for_learner(
  p_learner_id uuid,
  p_lesson_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_lesson public.lessons;
  v_blocks jsonb;
begin
  if auth.uid() is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;

  if not public.is_authorized_learner_access(p_learner_id) then
    raise exception 'Authorized access is required for this learner' using errcode = '42501';
  end if;

  if not public.can_access_learning_lesson_for_learner(p_lesson_id, p_learner_id, null) then
    raise exception 'Complete previous lessons or activate subscription before accessing this lesson'
      using errcode = '42501';
  end if;

  select l.* into v_lesson
  from public.lessons l
  join public.topics t on t.id = l.topic_id
  join public.subjects s on s.id = t.subject_id
  where l.id = p_lesson_id
    and l.is_published
    and l.status = 'published'
    and t.is_published
    and s.is_published;

  if not found then
    raise exception 'Lesson not found or not published' using errcode = '22023';
  end if;

  if v_lesson.content_blocks is null or jsonb_array_length(v_lesson.content_blocks) = 0 then
    v_blocks := jsonb_build_array(
      jsonb_build_object(
        'type', 'markdown',
        'body', v_lesson.body_markdown
      )
    );
  else
    v_blocks := v_lesson.content_blocks;
  end if;

  return jsonb_build_object(
    'id', v_lesson.id,
    'topic_id', v_lesson.topic_id,
    'title', v_lesson.title,
    'summary', v_lesson.summary,
    'estimated_minutes', v_lesson.estimated_minutes,
    'is_free_preview', v_lesson.is_free_preview,
    'body_markdown', v_lesson.body_markdown,
    'content_blocks', v_blocks
  );
end;
$$;

revoke all on function public.get_lesson_interactive_content_for_learner(uuid, uuid) from public, anon;
grant execute on function public.get_lesson_interactive_content_for_learner(uuid, uuid) to authenticated;

-- 3.4 get_lesson_practice_quiz(p_learner_id, p_lesson_id): enforce per-learner unlock
create or replace function public.get_lesson_practice_quiz(
  p_learner_id uuid,
  p_lesson_id uuid
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_quiz public.quizzes;
  v_sanitized jsonb;
begin
  if auth.uid() is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  if not public.is_authorized_learner_parent(p_learner_id) then
    raise exception 'Authorized parent access is required for this learner' using errcode = '42501';
  end if;
  if not public.can_access_learning_lesson_for_learner(p_lesson_id, p_learner_id, null) then
    raise exception 'Complete previous lessons or activate subscription before accessing this practice quiz'
      using errcode = '42501';
  end if;

  select * into v_quiz
  from public.quizzes
  where lesson_id = p_lesson_id
    and is_published;

  if not found then
    return null;
  end if;

  select coalesce(jsonb_agg(
    jsonb_build_object(
      'id', q ->> 'id',
      'prompt', q ->> 'prompt',
      'options', q -> 'options'
    )
  ), '[]'::jsonb)
  into v_sanitized
  from jsonb_array_elements(v_quiz.questions) q;

  return jsonb_build_object(
    'id', v_quiz.id,
    'lesson_id', v_quiz.lesson_id,
    'title', v_quiz.title,
    'pass_score_percent', v_quiz.pass_score_percent,
    'questions', v_sanitized
  );
end;
$$;

revoke all on function public.get_lesson_practice_quiz(uuid, uuid) from public, anon;
grant execute on function public.get_lesson_practice_quiz(uuid, uuid) to authenticated;

commit;
