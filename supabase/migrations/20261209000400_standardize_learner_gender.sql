-- Standardize learner gender: optional, only 'female' / 'male' / NULL.
-- Migration: 20261209000400_standardize_learner_gender.sql
--
-- Requirements:
--   * gender is optional (NULL allowed) and never auto-selected
--   * 'prefer_not_to_say' is removed as a selectable option and as a default
--   * whenever a gender is selected, the only values are 'female' and 'male'
--   * existing 'other' / 'prefer_not_to_say' values are migrated to NULL
--     before the CHECK constraint is tightened; all other learner data
--     and RLS policies are preserved
--   * Rafiki avatar defaults on creation (only when no avatar was
--     explicitly supplied): female -> 'owl_scholar', male -> 'lion_reader',
--     unspecified -> 'owl_scholar' (the existing default). An explicitly
--     selected avatar is never overwritten, and edits never touch the avatar.
--
-- This migration is idempotent: every statement is safe to re-run.

begin;

-- 1. Normalize legacy values BEFORE tightening the constraint.
--    Runs inside this transaction, so the constraint swap below can never
--    observe un-normalized rows. Only the gender column is touched.
update public.learners
set gender = null
where gender in ('other', 'prefer_not_to_say');

-- 2. Tighten the CHECK constraint: allow only 'female', 'male', or NULL.
alter table public.learners
  drop constraint if exists learners_gender_check;

alter table public.learners
  add constraint learners_gender_check
    check (gender is null or gender in ('female', 'male'));

-- 3. create_learner: accept only 'female', 'male', or NULL.
--    Identical to the Stage 2 definition except for the gender validation
--    and the avatar default derived from gender when no avatar is supplied.
create or replace function public.create_learner(
  p_registration_request_id uuid,
  p_first_name text,
  p_middle_name text,
  p_last_name text,
  p_date_of_birth date,
  p_gender text,
  p_country_code text,
  p_education_system_id uuid,
  p_curriculum_id uuid,
  p_education_level_id uuid,
  p_grade_id uuid,
  p_school_id uuid default null
)
returns public.learners
language plpgsql
security definer
set search_path = ''
as $$
declare
  requesting_parent uuid := auth.uid();
  learner_record public.learners;
  v_avatar text;
begin
  if requesting_parent is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;
  if not exists (
    select 1 from public.parent_accounts account
    join public.account_status account_state on account_state.user_id = account.user_id
    join public.user_roles role_assignment on role_assignment.user_id = account.user_id
    where account.user_id = requesting_parent
      and account_state.status = 'active'
      and role_assignment.role = 'parent'
  ) then
    raise exception 'An active parent account is required' using errcode = '42501';
  end if;
  if p_registration_request_id is null then
    raise exception 'A registration request identifier is required'
      using errcode = '22023';
  end if;
  if p_date_of_birth is null or p_date_of_birth > current_date then
    raise exception 'A valid date of birth is required' using errcode = '22023';
  end if;
  if p_gender is not null and p_gender not in ('female', 'male') then
    raise exception 'The selected gender value is invalid'
      using errcode = '22023';
  end if;

  perform public.validate_learner_education(
    p_country_code, p_education_system_id, p_curriculum_id,
    p_education_level_id, p_grade_id, p_school_id
  );

  -- Rafiki avatar default derived from gender (column default remains
  -- 'owl_scholar'); an explicit value in the column is never overwritten.
  -- female -> 'owl_scholar', male -> 'lion_reader', unset -> 'owl_scholar'.
  v_avatar := case p_gender
    when 'male' then 'lion_reader'
    else 'owl_scholar'
  end;

  insert into public.learners (
    first_name, middle_name, last_name, date_of_birth, gender,
    country_code, education_system_id, curriculum_id,
    education_level_id, grade_id, school_id, avatar_preset,
    created_by_parent_user_id, registration_request_id
  )
  values (
    btrim(p_first_name), nullif(btrim(coalesce(p_middle_name, '')), ''),
    btrim(p_last_name), p_date_of_birth, p_gender,
    upper(btrim(p_country_code)), p_education_system_id, p_curriculum_id,
    p_education_level_id, p_grade_id, p_school_id, v_avatar,
    requesting_parent, p_registration_request_id
  )
  on conflict (created_by_parent_user_id, registration_request_id) do nothing
  returning * into learner_record;

  if not found then
    select * into learner_record
    from public.learners learner
    where learner.created_by_parent_user_id = requesting_parent
      and learner.registration_request_id = p_registration_request_id;
    if not found then
      raise exception 'The learner registration could not be completed'
        using errcode = '55000';
    end if;
    return learner_record;
  end if;

  insert into public.parent_learners (
    learner_id, parent_user_id, relationship_role,
    relationship_status, created_by_parent_user_id
  )
  values (
    learner_record.id, requesting_parent, 'parent', 'active', requesting_parent
  );
  return learner_record;
end;
$$;

revoke all on function public.create_learner(
  uuid, text, text, text, date, text, text, uuid, uuid, uuid, uuid, uuid
) from public, anon;
grant execute on function public.create_learner(
  uuid, text, text, text, date, text, text, uuid, uuid, uuid, uuid, uuid
) to authenticated;

-- 4. update_learner: accept only 'female', 'male', or NULL.
--    Identical to the Stage 2 definition except for the gender validation.
--    The avatar is intentionally never touched here (req 10).
create or replace function public.update_learner(
  p_learner_id uuid,
  p_first_name text,
  p_middle_name text,
  p_last_name text,
  p_date_of_birth date,
  p_gender text,
  p_country_code text,
  p_education_system_id uuid,
  p_curriculum_id uuid,
  p_education_level_id uuid,
  p_grade_id uuid,
  p_school_id uuid default null
)
returns public.learners
language plpgsql
security definer
set search_path = ''
as $$
declare
  learner_record public.learners;
begin
  if auth.uid() is null
     or not public.is_authorized_learner_parent(p_learner_id) then
    raise exception 'You are not authorized to manage this learner'
      using errcode = '42501';
  end if;
  if p_date_of_birth is null or p_date_of_birth > current_date then
    raise exception 'A valid date of birth is required' using errcode = '22023';
  end if;
  if p_gender is not null and p_gender not in ('female', 'male') then
    raise exception 'The selected gender value is invalid'
      using errcode = '22023';
  end if;
  perform public.validate_learner_education(
    p_country_code, p_education_system_id, p_curriculum_id,
    p_education_level_id, p_grade_id, p_school_id
  );

  update public.learners
  set first_name = btrim(p_first_name),
      middle_name = nullif(btrim(coalesce(p_middle_name, '')), ''),
      last_name = btrim(p_last_name),
      date_of_birth = p_date_of_birth,
      gender = p_gender,
      country_code = upper(btrim(p_country_code)),
      education_system_id = p_education_system_id,
      curriculum_id = p_curriculum_id,
      education_level_id = p_education_level_id,
      grade_id = p_grade_id,
      school_id = p_school_id
  where id = p_learner_id and status = 'active'
  returning * into learner_record;

  if not found then
    raise exception 'The learner is not active'
      using errcode = '55000';
  end if;
  return learner_record;
end;
$$;

revoke all on function public.update_learner(
  uuid, text, text, text, date, text, text, uuid, uuid, uuid, uuid, uuid
) from public, anon;
grant execute on function public.update_learner(
  uuid, text, text, text, date, text, text, uuid, uuid, uuid, uuid, uuid
) to authenticated;

-- 5. complete_parent_onboarding: accept only 'female', 'male', or NULL.
--    Identical to the Parent Onboarding definition except for the gender
--    validation and the avatar default: an explicitly supplied
--    avatar_preset is preserved; otherwise it is derived from gender
--    (female -> 'owl_scholar', male -> 'lion_reader', unset -> 'owl_scholar').
create or replace function public.complete_parent_onboarding(
  p_learners jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_learner_obj jsonb;
  v_created_learners jsonb := '[]'::jsonb;
  v_new_learner public.learners;
  v_req_id uuid;
  v_dob date;
  v_first_name text;
  v_middle_name text;
  v_last_name text;
  v_gender text;
  v_country_code text;
  v_sys_id uuid;
  v_cur_id uuid;
  v_lvl_id uuid;
  v_grd_id uuid;
  v_sch_id uuid;
  v_avatar text;
begin
  if v_user_id is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;

  if jsonb_array_length(coalesce(p_learners, '[]'::jsonb)) = 0 then
    raise exception 'At least one child profile is required to complete onboarding'
      using errcode = '22023';
  end if;

  -- Create each learner transactionally
  for v_learner_obj in select * from jsonb_array_elements(p_learners) loop
    v_req_id := coalesce(
      (v_learner_obj->>'registration_request_id')::uuid,
      gen_random_uuid()
    );
    v_first_name := btrim(coalesce(v_learner_obj->>'first_name', ''));
    v_middle_name := nullif(btrim(coalesce(v_learner_obj->>'middle_name', '')), '');
    v_last_name := btrim(coalesce(v_learner_obj->>'last_name', ''));
    v_dob := (v_learner_obj->>'date_of_birth')::date;
    v_gender := v_learner_obj->>'gender';
    v_country_code := upper(btrim(v_learner_obj->>'country_code'));
    v_sys_id := (v_learner_obj->>'education_system_id')::uuid;
    v_cur_id := (v_learner_obj->>'curriculum_id')::uuid;
    v_lvl_id := (v_learner_obj->>'education_level_id')::uuid;
    v_grd_id := (v_learner_obj->>'grade_id')::uuid;
    v_sch_id := (v_learner_obj->>'school_id')::uuid;
    -- Explicit avatar wins; otherwise derive from gender.
    v_avatar := nullif(btrim(coalesce(v_learner_obj->>'avatar_preset', '')), '');
    if v_avatar is null then
      v_avatar := case v_gender
        when 'male' then 'lion_reader'
        else 'owl_scholar'
      end;
    end if;

    if v_first_name = '' or v_last_name = '' then
      raise exception 'Child first name and last name are required'
        using errcode = '22023';
    end if;

    if v_dob is null or v_dob > current_date then
      raise exception 'Valid date of birth is required'
        using errcode = '22023';
    end if;

    if v_gender is not null and v_gender not in ('female', 'male') then
      raise exception 'The selected gender value is invalid'
        using errcode = '22023';
    end if;

    -- Validate education structure
    perform public.validate_learner_education(
      v_country_code, v_sys_id, v_cur_id, v_lvl_id, v_grd_id, v_sch_id
    );

    -- Insert learner record
    insert into public.learners (
      first_name,
      middle_name,
      last_name,
      date_of_birth,
      gender,
      country_code,
      education_system_id,
      curriculum_id,
      education_level_id,
      grade_id,
      school_id,
      avatar_preset,
      created_by_parent_user_id,
      registration_request_id
    ) values (
      v_first_name,
      v_middle_name,
      v_last_name,
      v_dob,
      v_gender,
      v_country_code,
      v_sys_id,
      v_cur_id,
      v_lvl_id,
      v_grd_id,
      v_sch_id,
      v_avatar,
      v_user_id,
      v_req_id
    )
    on conflict (created_by_parent_user_id, registration_request_id) do update
      set updated_at = now()
    returning * into v_new_learner;

    -- Link in parent_learners
    insert into public.parent_learners (
      learner_id,
      parent_user_id,
      relationship_role,
      relationship_status,
      created_by_parent_user_id
    ) values (
      v_new_learner.id,
      v_user_id,
      'parent',
      'active',
      v_user_id
    )
    on conflict (learner_id, parent_user_id) do nothing;

    -- Update avatar in learner_social_profiles if created
    update public.learner_social_profiles
    set avatar_preset = v_avatar
    where learner_id = v_new_learner.id;

    v_created_learners := v_created_learners || jsonb_build_object(
      'id', v_new_learner.id,
      'learner_code', v_new_learner.learner_code,
      'full_name', v_first_name || ' ' || v_last_name,
      'grade_id', v_new_learner.grade_id
    );
  end loop;

  -- Update parent account to COMPLETED
  update public.parent_accounts
  set
    onboarding_status = 'COMPLETED',
    updated_at = now()
  where user_id = v_user_id;

  -- Record audit and onboarding event
  perform public.record_onboarding_event(
    'onboarding.completed',
    jsonb_build_object(
      'children_count', jsonb_array_length(p_learners),
      'learners', v_created_learners
    )
  );

  return jsonb_build_object(
    'success', true,
    'status', 'COMPLETED',
    'created_learners', v_created_learners
  );
end;
$$;

revoke all on function public.complete_parent_onboarding(jsonb) from public, anon;
grant execute on function public.complete_parent_onboarding(jsonb)
  to authenticated;

commit;
