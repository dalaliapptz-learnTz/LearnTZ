-- ============================================================================
-- Phase 2 Audit Remediation (P2-AUD-01 .. P2-AUD-05 Backend Hardening)
-- ============================================================================
-- Additive remediation migration building on 20270101000022 and 20270101000023:
--   1. P2-AUD-01: Adds calendar_events.last_modified_by, enforces separation
--      between creator, last editor, and verifier in two-person verification,
--      and requires calendar:import for stage_draft_update / stage_as_new.
--   2. P2-AUD-02: Makes all 10 conflict categories reachable & deterministic
--      (including conflicting_regional_scope, conflicting_source_evidence, and
--      existing_verified_or_published) and updates all mutable draft fields,
--      classifications, and scopes during stage_draft_update.
--   3. P2-AUD-03: Hardens admin_import_calendar_batch_v1 against malformed
--      boolean, UUID, enum, and foreign-key values so invalid rows log into
--      calendar_import_records without aborting valid rows in the batch.
--   4. P2-AUD-04: Extends get_applicable_calendar_feed_v1 with authorized
--      learner school/administrative-area context auto-resolution and
--      cross-New-Year date-overlap filtering.
--   5. P2-AUD-05: Exposes last_modified_by, attached_sources, and import_batches
--      in admin_get_calendar_workspace_v1 for complete Admin Studio controls.
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- 1. P2-AUD-01: Track last_modified_by on public.calendar_events
-- ----------------------------------------------------------------------------
alter table public.calendar_events
  add column if not exists last_modified_by uuid references auth.users(id) on delete set null;

update public.calendar_events
set last_modified_by = coalesce(last_modified_by, created_by)
where last_modified_by is null;

-- ----------------------------------------------------------------------------
-- 2. Internal Validation & Signature Helpers (search_path = '', unexposed)
-- ----------------------------------------------------------------------------
create or replace function public._try_parse_calendar_bool(
  p_val jsonb,
  p_default boolean,
  out ok boolean,
  out val boolean
)
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_txt text;
begin
  if p_val is null or jsonb_typeof(p_val) = 'null' then
    ok := true;
    val := p_default;
    return;
  end if;

  if jsonb_typeof(p_val) = 'boolean' then
    ok := true;
    val := (p_val #>> '{}')::boolean;
    return;
  end if;

  if jsonb_typeof(p_val) = 'string' then
    v_txt := lower(btrim(p_val #>> '{}'));
    if v_txt = '' then
      ok := true;
      val := p_default;
    elsif v_txt in ('true', '1', 'yes') then
      ok := true;
      val := true;
    elsif v_txt in ('false', '0', 'no') then
      ok := true;
      val := false;
    else
      ok := false;
      val := p_default;
    end if;
    return;
  end if;

  ok := false;
  val := p_default;
end;
$$;

revoke all on function public._try_parse_calendar_bool(jsonb, boolean)
  from public, anon, authenticated;

create or replace function public._normalize_calendar_scopes_sig(p_scopes jsonb)
returns text
language sql
immutable
set search_path = ''
as $$
  select coalesce(
    string_agg(
      btrim(coalesce(elem ->> 'scope_type', '')) || ':' ||
      lower(btrim(coalesce(
        nullif(elem ->> 'administrative_area_id', ''),
        nullif(elem ->> 'organization_id', ''),
        nullif(elem ->> 'school_id', ''),
        nullif(elem ->> 'education_system_id', ''),
        nullif(elem ->> 'curriculum_id', ''),
        ''
      ))),
      '|'
      order by
        btrim(coalesce(elem ->> 'scope_type', '')),
        lower(btrim(coalesce(
          nullif(elem ->> 'administrative_area_id', ''),
          nullif(elem ->> 'organization_id', ''),
          nullif(elem ->> 'school_id', ''),
          nullif(elem ->> 'education_system_id', ''),
          nullif(elem ->> 'curriculum_id', ''),
          ''
        )))
    ),
    ''
  )
  from jsonb_array_elements(
    case when jsonb_typeof(p_scopes) = 'array' then p_scopes else '[]'::jsonb end
  ) elem;
$$;

revoke all on function public._normalize_calendar_scopes_sig(jsonb)
  from public, anon, authenticated;

create or replace function public._existing_event_scopes_sig(p_event_id uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    string_agg(
      ces.scope_type || ':' ||
      lower(coalesce(
        ces.administrative_area_id::text,
        ces.organization_id::text,
        ces.school_id::text,
        ces.education_system_id::text,
        ces.curriculum_id::text,
        ''
      )),
      '|'
      order by
        ces.scope_type,
        lower(coalesce(
          ces.administrative_area_id::text,
          ces.organization_id::text,
          ces.school_id::text,
          ces.education_system_id::text,
          ces.curriculum_id::text,
          ''
        ))
    ),
    ''
  )
  from public.calendar_event_scopes ces
  where ces.event_id = p_event_id;
$$;

revoke all on function public._existing_event_scopes_sig(uuid)
  from public, anon, authenticated;

create or replace function public._normalize_calendar_cls_sig(p_classifications jsonb)
returns text
language sql
immutable
set search_path = ''
as $$
  select coalesce(
    string_agg(
      btrim(coalesce(elem ->> 'classification', '')) || ':' ||
      btrim(coalesce(elem ->> 'national_subcategory', '')) || ':' ||
      btrim(coalesce(
        nullif(elem ->> 'tone_profile', ''),
        case
          when btrim(coalesce(elem ->> 'national_subcategory', '')) = 'remembrance_day'
            then 'solemn_remembrance'
          else 'standard'
        end
      )),
      '|'
      order by btrim(coalesce(elem ->> 'classification', ''))
    ),
    ''
  )
  from jsonb_array_elements(
    case when jsonb_typeof(p_classifications) = 'array' then p_classifications else '[]'::jsonb end
  ) elem;
$$;

revoke all on function public._normalize_calendar_cls_sig(jsonb)
  from public, anon, authenticated;

create or replace function public._existing_event_cls_sig(p_event_id uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    string_agg(
      cec.classification || ':' ||
      coalesce(cec.national_subcategory, '') || ':' ||
      cec.tone_profile,
      '|'
      order by cec.classification
    ),
    ''
  )
  from public.calendar_event_classifications cec
  where cec.event_id = p_event_id;
$$;

revoke all on function public._existing_event_cls_sig(uuid)
  from public, anon, authenticated;

create or replace function public._validate_calendar_classifications_and_scopes(
  p_country text,
  p_classifications jsonb,
  p_scopes jsonb
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_errs jsonb := '[]'::jsonb;
  v_elem jsonb;
  v_cls text;
  v_sub text;
  v_tone text;
  v_bool_ok boolean;
  v_bool_val boolean;
  v_sc_type text;
  v_area_txt text;
  v_org_txt text;
  v_sch_txt text;
  v_sys_txt text;
  v_cur_txt text;
  v_non_null_targets int;
  v_target_txt text;
  v_target_country text;
  v_national_count int := 0;
  c_uuid_re constant text := '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$';
begin
  if jsonb_typeof(p_classifications) <> 'array' or jsonb_array_length(p_classifications) = 0 then
    return jsonb_build_array('At least one classification is required');
  end if;

  for v_elem in select * from jsonb_array_elements(p_classifications)
  loop
    if jsonb_typeof(v_elem) <> 'object' then
      v_errs := v_errs || jsonb_build_array('Each classification entry must be a JSON object');
      continue;
    end if;

    v_cls := btrim(coalesce(v_elem ->> 'classification', ''));
    v_sub := nullif(btrim(coalesce(v_elem ->> 'national_subcategory', '')), '');
    v_tone := coalesce(
      nullif(btrim(coalesce(v_elem ->> 'tone_profile', '')), ''),
      case when v_sub = 'remembrance_day' then 'solemn_remembrance' else 'standard' end
    );

    if v_cls not in (
      'school_holiday',
      'school_term_milestone',
      'exam_period',
      'public_holiday',
      'observed_public_holiday',
      'national_holiday',
      'national_commemoration',
      'religious_holiday',
      'religious_observance',
      'cultural_observance',
      'international_observance',
      'emergency_closure'
    ) then
      v_errs := v_errs || jsonb_build_array('Unsupported classification: ' || coalesce(v_cls, '<empty>'));
    end if;

    if v_sub is not null then
      if v_sub not in (
        'independence_day',
        'union_day',
        'republic_day',
        'constitution_day',
        'heroes_day',
        'unity_day',
        'liberation_day',
        'founders_day',
        'labour_day',
        'remembrance_day',
        'flag_identity_day',
        'civic_commemoration'
      ) then
        v_errs := v_errs || jsonb_build_array('Unsupported national_subcategory: ' || v_sub);
      elsif v_cls not in ('national_holiday', 'national_commemoration', 'public_holiday') then
        v_errs := v_errs || jsonb_build_array('national_subcategory is only valid on national/public holiday classifications');
      end if;
    end if;

    if v_tone not in ('standard', 'celebratory', 'solemn_remembrance', 'educational_neutral', 'urgent_notice') then
      v_errs := v_errs || jsonb_build_array('Unsupported tone_profile: ' || v_tone);
    elsif v_sub = 'remembrance_day' and v_tone <> 'solemn_remembrance' then
      v_errs := v_errs || jsonb_build_array('remembrance_day requires tone_profile=solemn_remembrance');
    end if;

    select ok, val into v_bool_ok, v_bool_val
    from public._try_parse_calendar_bool(v_elem -> 'is_primary', false);
    if not v_bool_ok then
      v_errs := v_errs || jsonb_build_array('Invalid boolean in classification.is_primary');
    end if;
  end loop;

  if jsonb_typeof(p_scopes) <> 'array' or jsonb_array_length(p_scopes) = 0 then
    v_errs := v_errs || jsonb_build_array('At least one scope is required');
    return v_errs;
  end if;

  for v_elem in select * from jsonb_array_elements(p_scopes)
  loop
    if jsonb_typeof(v_elem) <> 'object' then
      v_errs := v_errs || jsonb_build_array('Each scope entry must be a JSON object');
      continue;
    end if;

    v_sc_type := btrim(coalesce(v_elem ->> 'scope_type', ''));
    v_area_txt := nullif(btrim(coalesce(v_elem ->> 'administrative_area_id', '')), '');
    v_org_txt := nullif(btrim(coalesce(v_elem ->> 'organization_id', '')), '');
    v_sch_txt := nullif(btrim(coalesce(v_elem ->> 'school_id', '')), '');
    v_sys_txt := nullif(btrim(coalesce(v_elem ->> 'education_system_id', '')), '');
    v_cur_txt := nullif(btrim(coalesce(v_elem ->> 'curriculum_id', '')), '');

    v_non_null_targets :=
      (case when v_area_txt is not null then 1 else 0 end) +
      (case when v_org_txt is not null then 1 else 0 end) +
      (case when v_sch_txt is not null then 1 else 0 end) +
      (case when v_sys_txt is not null then 1 else 0 end) +
      (case when v_cur_txt is not null then 1 else 0 end);

    if v_sc_type not in ('national', 'administrative_area', 'organization', 'school', 'education_system', 'curriculum') then
      v_errs := v_errs || jsonb_build_array('Unsupported scope_type: ' || coalesce(v_sc_type, '<empty>'));
      continue;
    end if;

    if v_sc_type = 'national' then
      v_national_count := v_national_count + 1;
      if v_national_count > 1 then
        v_errs := v_errs || jsonb_build_array('Duplicate national scope entry on single event');
      end if;
      if v_non_null_targets <> 0 then
        v_errs := v_errs || jsonb_build_array('national scope must not specify target UUIDs');
      end if;
      continue;
    end if;

    if v_non_null_targets <> 1 then
      v_errs := v_errs || jsonb_build_array(format('Scope %s requires exactly one matching target UUID', v_sc_type));
      continue;
    end if;

    v_target_txt := case v_sc_type
      when 'administrative_area' then v_area_txt
      when 'organization' then v_org_txt
      when 'school' then v_sch_txt
      when 'education_system' then v_sys_txt
      when 'curriculum' then v_cur_txt
    end;

    if v_target_txt is null or v_target_txt !~ c_uuid_re then
      v_errs := v_errs || jsonb_build_array(format('Invalid or missing target UUID for scope_type %s', v_sc_type));
      continue;
    end if;

    v_target_country := null;
    if v_sc_type = 'administrative_area' then
      select a.country_code into v_target_country from public.administrative_areas a where a.id = v_target_txt::uuid;
    elsif v_sc_type = 'organization' then
      select o.country_code into v_target_country from public.organizations o where o.id = v_target_txt::uuid;
    elsif v_sc_type = 'school' then
      select s.country_code into v_target_country from public.schools s where s.id = v_target_txt::uuid;
    elsif v_sc_type = 'education_system' then
      select es.country_code into v_target_country from public.education_systems es where es.id = v_target_txt::uuid;
    elsif v_sc_type = 'curriculum' then
      select c.country_code into v_target_country from public.curricula c where c.id = v_target_txt::uuid;
    end if;

    if v_target_country is null then
      v_errs := v_errs || jsonb_build_array(format('Target UUID %s not found for scope_type %s', v_target_txt, v_sc_type));
    elsif v_target_country is distinct from p_country then
      v_errs := v_errs || jsonb_build_array(format('Target UUID for scope_type %s belongs to %s, expected %s', v_sc_type, v_target_country, p_country));
    end if;
  end loop;

  return v_errs;
end;
$$;

revoke all on function public._validate_calendar_classifications_and_scopes(text, jsonb, jsonb)
  from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 3. P2-AUD-01: Harden Two-Person Verification Across Stage, Transition & Resolve
-- ----------------------------------------------------------------------------
create or replace function public.admin_stage_calendar_event_v1(
  p_country_code text,
  p_canonical_code text,
  p_academic_year smallint,
  p_names jsonb,
  p_starts_on date,
  p_ends_on date,
  p_classifications jsonb,
  p_scopes jsonb default '[{"scope_type":"national"}]'::jsonb,
  p_descriptions jsonb default '{}'::jsonb,
  p_historical_context jsonb default '{}'::jsonb,
  p_alt_names jsonb default '{}'::jsonb,
  p_observed_on date default null,
  p_is_movable boolean default false,
  p_calendar_basis text default 'gregorian',
  p_is_public_holiday boolean default false,
  p_school_closure_policy text default 'none',
  p_date_certainty text default 'confirmed',
  p_primary_source_id uuid default null,
  p_school_closure_source_id uuid default null,
  p_academic_calendar_id uuid default null,
  p_academic_term_id uuid default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_country text := upper(btrim(coalesce(p_country_code, '')));
  v_code text := upper(btrim(coalesce(p_canonical_code, '')));
  v_existing public.calendar_events;
  v_event_id uuid;
  v_cls jsonb;
  v_sc jsonb;
  v_is_prim boolean;
  v_prim_ok boolean;
begin
  perform public.assert_admin_mfa_verified();

  if not public.has_calendar_permission('calendar:import', v_country) then
    raise exception 'calendar:import permission required for country %', v_country
      using errcode = '42501';
  end if;

  if jsonb_typeof(p_classifications) <> 'array' or jsonb_array_length(p_classifications) = 0 then
    raise exception 'At least one event classification is required'
      using errcode = '22023';
  end if;

  if jsonb_typeof(p_scopes) <> 'array' or jsonb_array_length(p_scopes) = 0 then
    raise exception 'At least one applicability scope is required'
      using errcode = '22023';
  end if;

  select * into v_existing
  from public.calendar_events
  where country_code = v_country
    and canonical_code = v_code
  for update;

  if v_existing.id is not null then
    if v_existing.lifecycle_status <> 'draft' then
      raise exception 'Cannot overwrite % event % via draft staging; use publish/correct/supersede workflow',
        v_existing.lifecycle_status, v_code
        using errcode = '40900';
    end if;

    perform set_config('learntz.calendar_change_reason', 'Draft updated', true);

    update public.calendar_events
    set
      academic_year = p_academic_year,
      names = p_names,
      alt_names = coalesce(p_alt_names, '{}'::jsonb),
      descriptions = coalesce(p_descriptions, '{}'::jsonb),
      historical_context = coalesce(p_historical_context, '{}'::jsonb),
      starts_on = p_starts_on,
      ends_on = p_ends_on,
      observed_on = p_observed_on,
      is_movable = coalesce(p_is_movable, false),
      calendar_basis = coalesce(p_calendar_basis, 'gregorian'),
      is_public_holiday = coalesce(p_is_public_holiday, false),
      school_closure_policy = coalesce(p_school_closure_policy, 'none'),
      date_certainty = coalesce(p_date_certainty, 'confirmed'),
      primary_source_id = p_primary_source_id,
      school_closure_source_id = p_school_closure_source_id,
      academic_calendar_id = p_academic_calendar_id,
      academic_term_id = p_academic_term_id,
      last_modified_by = v_uid
    where id = v_existing.id
    returning id into v_event_id;

    delete from public.calendar_event_classifications where event_id = v_event_id;
    delete from public.calendar_event_scopes where event_id = v_event_id;
  else
    perform set_config('learntz.calendar_change_reason', 'Draft created', true);

    insert into public.calendar_events (
      country_code, canonical_code, academic_year, names, alt_names,
      descriptions, historical_context, starts_on, ends_on, observed_on,
      is_movable, calendar_basis, is_public_holiday, school_closure_policy,
      date_certainty, lifecycle_status, primary_source_id,
      school_closure_source_id, academic_calendar_id, academic_term_id,
      created_by, last_modified_by
    )
    values (
      v_country, v_code, p_academic_year, p_names, coalesce(p_alt_names, '{}'::jsonb),
      coalesce(p_descriptions, '{}'::jsonb), coalesce(p_historical_context, '{}'::jsonb),
      p_starts_on, p_ends_on, p_observed_on,
      coalesce(p_is_movable, false), coalesce(p_calendar_basis, 'gregorian'),
      coalesce(p_is_public_holiday, false), coalesce(p_school_closure_policy, 'none'),
      coalesce(p_date_certainty, 'confirmed'), 'draft', p_primary_source_id,
      p_school_closure_source_id, p_academic_calendar_id, p_academic_term_id,
      v_uid, v_uid
    )
    returning id into v_event_id;
  end if;

  for v_cls in select * from jsonb_array_elements(p_classifications)
  loop
    select ok, val into v_prim_ok, v_is_prim
    from public._try_parse_calendar_bool(v_cls -> 'is_primary', false);

    insert into public.calendar_event_classifications (
      event_id,
      classification,
      national_subcategory,
      is_primary,
      tone_profile
    )
    values (
      v_event_id,
      v_cls ->> 'classification',
      nullif(v_cls ->> 'national_subcategory', ''),
      coalesce(v_is_prim, false),
      coalesce(
        nullif(v_cls ->> 'tone_profile', ''),
        case
          when (v_cls ->> 'national_subcategory') = 'remembrance_day' then 'solemn_remembrance'
          else 'standard'
        end
      )
    )
    on conflict (event_id, classification) do nothing;
  end loop;

  for v_sc in select * from jsonb_array_elements(p_scopes)
  loop
    insert into public.calendar_event_scopes (
      event_id,
      country_code,
      scope_type,
      administrative_area_id,
      organization_id,
      school_id,
      education_system_id,
      curriculum_id
    )
    values (
      v_event_id,
      v_country,
      v_sc ->> 'scope_type',
      nullif(v_sc ->> 'administrative_area_id', '')::uuid,
      nullif(v_sc ->> 'organization_id', '')::uuid,
      nullif(v_sc ->> 'school_id', '')::uuid,
      nullif(v_sc ->> 'education_system_id', '')::uuid,
      nullif(v_sc ->> 'curriculum_id', '')::uuid
    );
  end loop;

  if p_primary_source_id is not null then
    insert into public.calendar_event_sources (event_id, source_id, evidence_role, added_by)
    values (v_event_id, p_primary_source_id, 'primary', v_uid)
    on conflict (event_id, source_id) do nothing;
  end if;

  perform public._write_calendar_admin_audit(
    'calendar_event_staged',
    'calendar_events',
    v_event_id::text,
    jsonb_build_object('country_code', v_country, 'canonical_code', v_code, 'last_modified_by', v_uid)
  );

  return v_event_id;
end;
$$;

revoke all on function public.admin_stage_calendar_event_v1(
  text, text, smallint, jsonb, date, date, jsonb, jsonb, jsonb, jsonb, jsonb,
  date, boolean, text, boolean, text, text, uuid, uuid, uuid, uuid
) from public, anon;
grant execute on function public.admin_stage_calendar_event_v1(
  text, text, smallint, jsonb, date, date, jsonb, jsonb, jsonb, jsonb, jsonb,
  date, boolean, text, boolean, text, text, uuid, uuid, uuid, uuid
) to authenticated, service_role;

create or replace function public.admin_transition_calendar_event_v1(
  p_event_id uuid,
  p_action text,
  p_reason text default null,
  p_starts_on date default null,
  p_ends_on date default null,
  p_observed_on date default null,
  p_date_certainty text default null,
  p_superseded_by_event_id uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_ev public.calendar_events;
  v_src public.calendar_sources;
  v_target_status text;
begin
  perform public.assert_admin_mfa_verified();

  if p_action not in ('verify', 'publish', 'correct', 'cancel', 'supersede') then
    raise exception 'Unsupported calendar transition action: %', p_action
      using errcode = '22023';
  end if;

  select * into v_ev
  from public.calendar_events
  where id = p_event_id
  for update;

  if v_ev.id is null then
    raise exception 'Calendar event not found' using errcode = 'P0002';
  end if;

  if p_action = 'verify' then
    if not public.has_calendar_permission('calendar:verify', v_ev.country_code) then
      raise exception 'calendar:verify permission required for country %', v_ev.country_code
        using errcode = '42501';
    end if;
    if v_ev.created_by = v_uid or v_ev.last_modified_by = v_uid then
      raise exception 'Two-person rule violation: event creator or last editor cannot verify their own event'
        using errcode = '42501';
    end if;
    v_target_status := 'verified';
  else
    if not public.has_calendar_permission('calendar:publish', v_ev.country_code) then
      raise exception 'calendar:publish permission required for country %', v_ev.country_code
        using errcode = '42501';
    end if;
    v_target_status := case p_action
      when 'publish' then 'published'
      when 'correct' then 'corrected'
      when 'cancel' then 'cancelled'
      when 'supersede' then 'superseded'
    end;
  end if;

  if v_target_status in ('verified', 'published', 'corrected') then
    if v_ev.primary_source_id is not null then
      select * into v_src
      from public.calendar_sources
      where id = v_ev.primary_source_id;

      if v_src.verification_status <> 'verified'
         and coalesce(p_date_certainty, v_ev.date_certainty) = 'confirmed' then
        raise exception 'Confirmed calendar event requires a verified primary_source_id'
          using errcode = '22023';
      end if;
    elsif v_ev.academic_term_id is null
          and coalesce(p_date_certainty, v_ev.date_certainty) = 'confirmed' then
      raise exception 'Confirmed calendar event requires either a verified primary_source_id or academic_term_id'
        using errcode = '22023';
    end if;
  end if;

  if p_action = 'publish' and v_ev.lifecycle_status not in ('verified', 'published', 'corrected') then
    raise exception 'Calendar event must be verified before publication (current: %)', v_ev.lifecycle_status
      using errcode = '22023';
  end if;

  perform set_config(
    'learntz.calendar_change_reason',
    coalesce(nullif(btrim(coalesce(p_reason, '')), ''), 'Transition: ' || p_action),
    true
  );

  update public.calendar_events
  set
    lifecycle_status = v_target_status,
    starts_on = coalesce(p_starts_on, starts_on),
    ends_on = coalesce(p_ends_on, ends_on),
    observed_on = coalesce(p_observed_on, observed_on),
    date_certainty = coalesce(p_date_certainty, date_certainty),
    superseded_by_event_id = case
      when p_action = 'supersede' then p_superseded_by_event_id
      else superseded_by_event_id
    end,
    last_modified_by = case when p_action in ('correct', 'cancel', 'supersede') then v_uid else last_modified_by end,
    verified_by = case when p_action = 'verify' then v_uid else verified_by end,
    verified_at = case when p_action = 'verify' then now() else verified_at end,
    published_by = case when p_action in ('publish', 'correct') then v_uid else published_by end,
    published_at = case when p_action in ('publish', 'correct') then now() else published_at end
  where id = p_event_id
  returning * into v_ev;

  perform public._write_calendar_admin_audit(
    'calendar_event_' || v_target_status,
    'calendar_events',
    p_event_id::text,
    jsonb_build_object(
      'country_code', v_ev.country_code,
      'canonical_code', v_ev.canonical_code,
      'version_no', v_ev.version_no,
      'sync_version', v_ev.sync_version
    )
  );

  return jsonb_build_object(
    'event_id', v_ev.id,
    'lifecycle_status', v_ev.lifecycle_status,
    'version_no', v_ev.version_no,
    'sync_version', v_ev.sync_version
  );
end;
$$;

revoke all on function public.admin_transition_calendar_event_v1(uuid, text, text, date, date, date, text, uuid)
  from public, anon;
grant execute on function public.admin_transition_calendar_event_v1(uuid, text, text, date, date, date, text, uuid)
  to authenticated, service_role;

-- ----------------------------------------------------------------------------
-- 4. P2-AUD-02 & P2-AUD-03: Hardened Batch Import & All 10 Conflict Categories
-- ----------------------------------------------------------------------------
create or replace function public.admin_import_calendar_batch_v1(
  p_country_code text,
  p_idempotency_key text,
  p_format text,
  p_records jsonb,
  p_source_id uuid default null,
  p_file_name text default null,
  p_file_size_bytes integer default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_country text := upper(btrim(coalesce(p_country_code, '')));
  v_idem text := btrim(coalesce(p_idempotency_key, ''));
  v_existing_batch public.calendar_import_batches;
  v_batch_id uuid;
  v_src public.calendar_sources;
  v_rec jsonb;
  v_idx integer := 0;
  v_total integer := 0;
  v_staged integer := 0;
  v_invalid integer := 0;
  v_duplicates integer := 0;
  v_conflicts integer := 0;
  v_errors jsonb;
  v_sub_errors jsonb;
  v_rec_country text;
  v_code text;
  v_series text;
  v_year smallint;
  v_name_en text;
  v_names jsonb;
  v_alt_names jsonb;
  v_descriptions jsonb;
  v_hist_ctx jsonb;
  v_starts date;
  v_ends date;
  v_observed date;
  v_bool_ok boolean;
  v_is_pub boolean;
  v_closure text;
  v_certainty text;
  v_basis text;
  v_movable boolean;
  v_classifications jsonb;
  v_scopes jsonb;
  v_record_id uuid;
  v_existing_ev public.calendar_events;
  v_similar_ev public.calendar_events;
  v_conflict_type text;
  v_conflict_details jsonb;
  v_staged_ev_id uuid;
  v_seen_codes text[] := '{}'::text[];
  v_seen_name_dates text[] := '{}'::text[];
  v_cls jsonb;
  v_sc jsonb;
  v_is_prim boolean;
  v_existing_scopes_sig text;
  v_incoming_scopes_sig text;
  v_existing_cls_sig text;
  v_incoming_cls_sig text;
  v_conflicts_summary jsonb := '[]'::jsonb;
begin
  perform public.assert_admin_mfa_verified();

  if not public.has_calendar_permission('calendar:import', v_country) then
    raise exception 'calendar:import permission required for country %', v_country
      using errcode = '42501';
  end if;

  if not exists (select 1 from public.countries where country_code = v_country and is_enabled = true) then
    raise exception 'Unsupported or disabled country_code: %', v_country using errcode = '22023';
  end if;

  if char_length(v_idem) < 4 or char_length(v_idem) > 120 then
    raise exception 'idempotency_key must be 4..120 characters' using errcode = '22023';
  end if;

  if p_format not in ('json', 'csv', 'manual') then
    raise exception 'Unsupported import format: %', p_format using errcode = '22023';
  end if;

  if p_file_size_bytes is not null and (p_file_size_bytes < 0 or p_file_size_bytes > 5242880) then
    raise exception 'Import file exceeds 5 MB limit' using errcode = '22023';
  end if;

  if jsonb_typeof(p_records) <> 'array' or jsonb_array_length(p_records) = 0 then
    raise exception 'p_records must be a non-empty JSON array' using errcode = '22023';
  end if;

  if jsonb_array_length(p_records) > 500 then
    raise exception 'Import batch exceeds 500 records maximum per batch' using errcode = '22023';
  end if;

  select * into v_existing_batch
  from public.calendar_import_batches
  where country_code = v_country and idempotency_key = v_idem;

  if v_existing_batch.id is not null then
    return jsonb_build_object(
      'batch_id', v_existing_batch.id,
      'country_code', v_existing_batch.country_code,
      'idempotent_replay', true,
      'status', v_existing_batch.status,
      'total_records', v_existing_batch.total_records,
      'staged_count', v_existing_batch.staged_count,
      'invalid_count', v_existing_batch.invalid_count,
      'duplicate_count', v_existing_batch.duplicate_count,
      'conflict_count', v_existing_batch.conflict_count,
      'conflicts', v_existing_batch.conflicts_json
    );
  end if;

  if p_source_id is not null then
    select * into v_src from public.calendar_sources where id = p_source_id;
    if v_src.id is null or v_src.country_code is distinct from v_country then
      raise exception 'source_id does not exist for country %', v_country using errcode = '22023';
    end if;
  end if;

  v_total := jsonb_array_length(p_records);

  insert into public.calendar_import_batches (
    country_code, idempotency_key, source_id, format, file_name, file_size_bytes,
    total_records, status, created_by
  )
  values (
    v_country, v_idem, p_source_id, p_format,
    nullif(btrim(coalesce(p_file_name, '')), ''), p_file_size_bytes,
    v_total, 'staged', v_uid
  )
  returning id into v_batch_id;

  for v_rec in select * from jsonb_array_elements(p_records)
  loop
    v_idx := v_idx + 1;
    v_errors := '[]'::jsonb;
    v_conflict_type := null;
    v_conflict_details := '{}'::jsonb;
    v_staged_ev_id := null;
    v_existing_ev := null;
    v_similar_ev := null;

    if jsonb_typeof(v_rec) <> 'object' then
      v_invalid := v_invalid + 1;
      insert into public.calendar_import_records (
        batch_id, country_code, row_number, raw_record, validation_status, validation_errors
      )
      values (
        v_batch_id, v_country, v_idx, jsonb_build_object('raw', v_rec),
        'invalid', jsonb_build_array('Record must be a JSON object')
      );
      continue;
    end if;

    v_rec_country := upper(btrim(coalesce(v_rec ->> 'country_code', v_country)));
    v_code := upper(btrim(coalesce(v_rec ->> 'canonical_code', '')));
    v_series := nullif(upper(btrim(coalesce(v_rec ->> 'series_code', ''))), '');

    if v_rec_country <> v_country then
      v_errors := v_errors || jsonb_build_array(
        format('Record country_code %s does not match batch country %s', v_rec_country, v_country)
      );
    end if;

    if v_code !~ '^[A-Z0-9][A-Z0-9_-]{2,80}$' then
      v_errors := v_errors || jsonb_build_array('Invalid or missing canonical_code');
    end if;

    if v_series is not null and v_series !~ '^[A-Z0-9][A-Z0-9_-]{2,80}$' then
      v_errors := v_errors || jsonb_build_array('Invalid series_code format');
    end if;

    begin
      v_starts := (v_rec ->> 'starts_on')::date;
      v_ends := coalesce(nullif(v_rec ->> 'ends_on', '')::date, v_starts);
      v_observed := nullif(v_rec ->> 'observed_on', '')::date;
    exception when others then
      v_starts := null;
      v_ends := null;
      v_observed := null;
      v_errors := v_errors || jsonb_build_array('Invalid ISO date in starts_on, ends_on, or observed_on');
    end;

    if v_starts is null or v_ends is null or v_ends < v_starts then
      v_errors := v_errors || jsonb_build_array('starts_on and ends_on are required and ends_on must be >= starts_on');
    end if;

    begin
      if v_rec -> 'academic_year' is not null and jsonb_typeof(v_rec -> 'academic_year') <> 'null'
         and btrim(coalesce(v_rec ->> 'academic_year', '')) <> '' then
        v_year := (v_rec ->> 'academic_year')::smallint;
      elsif v_starts is not null then
        v_year := extract(year from v_starts)::smallint;
      else
        v_year := null;
      end if;
    exception when others then
      v_year := null;
      v_errors := v_errors || jsonb_build_array('Invalid academic_year');
    end;

    if v_year is null or v_year < 2024 or v_year > 2100 then
      v_errors := v_errors || jsonb_build_array('academic_year must be between 2024 and 2100');
    end if;

    if v_rec ? 'names' and jsonb_typeof(v_rec -> 'names') not in ('object', 'null') then
      v_names := '{}'::jsonb;
      v_errors := v_errors || jsonb_build_array('names must be a JSON object');
    elsif jsonb_typeof(v_rec -> 'names') = 'object' then
      v_names := v_rec -> 'names';
    elsif nullif(btrim(coalesce(v_rec ->> 'name_en', '')), '') is not null then
      v_names := jsonb_strip_nulls(jsonb_build_object(
        'en', btrim(v_rec ->> 'name_en'),
        'sw', nullif(btrim(coalesce(v_rec ->> 'name_sw', '')), '')
      ));
    else
      v_names := '{}'::jsonb;
    end if;

    v_name_en := btrim(coalesce(v_names ->> 'en', ''));
    if char_length(v_name_en) < 2 or char_length(v_name_en) > 200 then
      v_errors := v_errors || jsonb_build_array('English event name (names.en or name_en) is required');
    end if;

    if v_rec ? 'alt_names' and jsonb_typeof(v_rec -> 'alt_names') not in ('object', 'null') then
      v_errors := v_errors || jsonb_build_array('alt_names must be a JSON object');
      v_alt_names := '{}'::jsonb;
    else
      v_alt_names := case when jsonb_typeof(v_rec -> 'alt_names') = 'object' then v_rec -> 'alt_names' else '{}'::jsonb end;
    end if;

    if v_rec ? 'descriptions' and jsonb_typeof(v_rec -> 'descriptions') not in ('object', 'null') then
      v_errors := v_errors || jsonb_build_array('descriptions must be a JSON object');
      v_descriptions := '{}'::jsonb;
    else
      v_descriptions := case when jsonb_typeof(v_rec -> 'descriptions') = 'object' then v_rec -> 'descriptions' else '{}'::jsonb end;
    end if;

    if v_rec ? 'historical_context' and jsonb_typeof(v_rec -> 'historical_context') not in ('object', 'null') then
      v_errors := v_errors || jsonb_build_array('historical_context must be a JSON object');
      v_hist_ctx := '{}'::jsonb;
    else
      v_hist_ctx := case when jsonb_typeof(v_rec -> 'historical_context') = 'object' then v_rec -> 'historical_context' else '{}'::jsonb end;
    end if;

    select ok, val into v_bool_ok, v_is_pub
    from public._try_parse_calendar_bool(v_rec -> 'is_public_holiday', false);
    if not v_bool_ok then
      v_errors := v_errors || jsonb_build_array('Invalid boolean value for is_public_holiday');
    end if;

    v_closure := coalesce(nullif(btrim(v_rec ->> 'school_closure_policy'), ''), 'none');
    if v_closure not in ('none', 'national_verified_closure', 'regional_verified_closure', 'school_discretion', 'full_school_holiday') then
      v_errors := v_errors || jsonb_build_array('Invalid school_closure_policy: ' || v_closure);
    end if;

    v_certainty := coalesce(nullif(btrim(v_rec ->> 'date_certainty'), ''), 'provisional');
    if v_certainty not in ('estimated_lunar', 'provisional', 'confirmed') then
      v_errors := v_errors || jsonb_build_array('Invalid date_certainty: ' || v_certainty);
    end if;

    v_basis := coalesce(nullif(btrim(v_rec ->> 'calendar_basis'), ''), 'gregorian');
    if v_basis not in ('gregorian', 'islamic_lunar', 'paschal', 'custom') then
      v_errors := v_errors || jsonb_build_array('Invalid calendar_basis: ' || v_basis);
    end if;

    select ok, val into v_bool_ok, v_movable
    from public._try_parse_calendar_bool(v_rec -> 'is_movable', v_basis <> 'gregorian');
    if not v_bool_ok then
      v_errors := v_errors || jsonb_build_array('Invalid boolean value for is_movable');
    end if;

    if v_rec ? 'classifications' and jsonb_typeof(v_rec -> 'classifications') not in ('array', 'null') then
      v_classifications := '[]'::jsonb;
      v_errors := v_errors || jsonb_build_array('classifications must be a JSON array');
    elsif jsonb_typeof(v_rec -> 'classifications') = 'array' and jsonb_array_length(v_rec -> 'classifications') > 0 then
      v_classifications := v_rec -> 'classifications';
    elsif nullif(btrim(coalesce(v_rec ->> 'classification', '')), '') is not null then
      v_classifications := jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
        'classification', btrim(v_rec ->> 'classification'),
        'national_subcategory', nullif(btrim(coalesce(v_rec ->> 'national_subcategory', '')), ''),
        'is_primary', true,
        'tone_profile', case
          when btrim(coalesce(v_rec ->> 'national_subcategory', '')) = 'remembrance_day' then 'solemn_remembrance'
          else coalesce(nullif(btrim(v_rec ->> 'tone_profile'), ''), 'standard')
        end
      )));
    else
      v_classifications := '[]'::jsonb;
    end if;

    if v_rec ? 'scopes' and jsonb_typeof(v_rec -> 'scopes') not in ('array', 'null') then
      v_scopes := '[]'::jsonb;
      v_errors := v_errors || jsonb_build_array('scopes must be a JSON array');
    elsif jsonb_typeof(v_rec -> 'scopes') = 'array' and jsonb_array_length(v_rec -> 'scopes') > 0 then
      v_scopes := v_rec -> 'scopes';
    else
      v_scopes := '[{"scope_type":"national"}]'::jsonb;
    end if;

    v_sub_errors := public._validate_calendar_classifications_and_scopes(
      v_country, v_classifications, v_scopes
    );
    v_errors := v_errors || v_sub_errors;

    if jsonb_array_length(v_errors) > 0 then
      v_invalid := v_invalid + 1;
      insert into public.calendar_import_records (
        batch_id, country_code, row_number, raw_record, canonical_code, academic_year,
        starts_on, ends_on, validation_status, validation_errors
      )
      values (
        v_batch_id, v_country, v_idx, v_rec, nullif(v_code, ''), v_year,
        v_starts, v_ends, 'invalid', v_errors
      );
      continue;
    end if;

    -- Within-batch duplicate check
    if v_code = any(v_seen_codes) or (lower(v_name_en) || '|' || v_starts::text) = any(v_seen_name_dates) then
      v_duplicates := v_duplicates + 1;
      v_conflicts := v_conflicts + 1;
      insert into public.calendar_import_records (
        batch_id, country_code, row_number, raw_record, canonical_code, academic_year,
        starts_on, ends_on, validation_status
      )
      values (
        v_batch_id, v_country, v_idx, v_rec, v_code, v_year,
        v_starts, v_ends, 'duplicate'
      )
      returning id into v_record_id;

      insert into public.calendar_import_conflicts (
        batch_id, import_record_id, country_code, conflict_type, conflict_details
      )
      values (
        v_batch_id, v_record_id, v_country, 'within_batch_duplicate',
        jsonb_build_object('canonical_code', v_code, 'name_en', v_name_en, 'starts_on', v_starts)
      );
      v_conflicts_summary := v_conflicts_summary || jsonb_build_array(
        jsonb_build_object('row_number', v_idx, 'canonical_code', v_code, 'conflict_type', 'within_batch_duplicate')
      );
      continue;
    end if;

    v_seen_codes := array_append(v_seen_codes, v_code);
    v_seen_name_dates := array_append(v_seen_name_dates, lower(v_name_en) || '|' || v_starts::text);

    -- Check against existing database events by canonical_code (all 10 conflict types deterministic)
    select * into v_existing_ev
    from public.calendar_events
    where country_code = v_country and canonical_code = v_code;

    if v_existing_ev.id is not null then
      v_existing_scopes_sig := public._existing_event_scopes_sig(v_existing_ev.id);
      v_incoming_scopes_sig := public._normalize_calendar_scopes_sig(v_scopes);
      v_existing_cls_sig := public._existing_event_cls_sig(v_existing_ev.id);
      v_incoming_cls_sig := public._normalize_calendar_cls_sig(v_classifications);

      if v_existing_ev.lifecycle_status in ('cancelled', 'superseded') then
        v_conflict_type := 'superseded_or_cancelled';
      elsif v_existing_ev.starts_on <> v_starts or v_existing_ev.ends_on <> v_ends or v_existing_ev.observed_on is distinct from v_observed then
        v_conflict_type := 'conflicting_date';
      elsif v_existing_ev.is_public_holiday <> v_is_pub then
        v_conflict_type := 'conflicting_public_holiday_status';
      elsif v_existing_ev.school_closure_policy <> v_closure then
        v_conflict_type := 'conflicting_school_closure_policy';
      elsif v_existing_scopes_sig <> v_incoming_scopes_sig then
        v_conflict_type := 'conflicting_regional_scope';
      elsif p_source_id is not null and v_existing_ev.primary_source_id is not null and v_existing_ev.primary_source_id <> p_source_id then
        v_conflict_type := 'conflicting_source_evidence';
      elsif v_existing_ev.date_certainty <> v_certainty
            or v_existing_ev.calendar_basis <> v_basis
            or v_existing_ev.names <> v_names
            or coalesce(v_existing_ev.series_code, '') <> coalesce(v_series, '')
            or v_existing_cls_sig <> v_incoming_cls_sig then
        if v_existing_ev.lifecycle_status in ('verified', 'published', 'corrected') then
          v_conflict_type := 'existing_verified_or_published';
        else
          v_conflict_type := 'similar_event';
        end if;
      else
        v_conflict_type := 'exact_duplicate';
      end if;

      v_conflict_details := jsonb_build_object(
        'existing_event_id', v_existing_ev.id,
        'existing_status', v_existing_ev.lifecycle_status,
        'existing_starts_on', v_existing_ev.starts_on,
        'incoming_starts_on', v_starts,
        'existing_is_public_holiday', v_existing_ev.is_public_holiday,
        'incoming_is_public_holiday', v_is_pub,
        'existing_school_closure_policy', v_existing_ev.school_closure_policy,
        'incoming_school_closure_policy', v_closure,
        'existing_scopes', v_existing_scopes_sig,
        'incoming_scopes', v_incoming_scopes_sig
      );
    else
      select * into v_similar_ev
      from public.calendar_events ce
      where ce.country_code = v_country
        and ce.academic_year = v_year
        and (
          lower(btrim(coalesce(ce.names ->> 'en', ''))) = lower(v_name_en)
          or (ce.starts_on = v_starts and ce.is_public_holiday = true and v_is_pub = true)
        )
      order by ce.created_at asc
      limit 1;

      if v_similar_ev.id is not null then
        v_existing_ev := v_similar_ev;
        if lower(btrim(coalesce(v_similar_ev.names ->> 'en', ''))) = lower(v_name_en)
           and v_similar_ev.starts_on <> v_starts then
          v_conflict_type := 'conflicting_date';
        else
          v_conflict_type := 'similar_event';
        end if;
        v_conflict_details := jsonb_build_object(
          'existing_event_id', v_similar_ev.id,
          'existing_status', v_similar_ev.lifecycle_status,
          'existing_canonical_code', v_similar_ev.canonical_code,
          'existing_name_en', v_similar_ev.names ->> 'en',
          'existing_starts_on', v_similar_ev.starts_on,
          'incoming_starts_on', v_starts
        );
      end if;
    end if;

    if v_conflict_type is not null then
      if v_conflict_type = 'exact_duplicate' then
        v_duplicates := v_duplicates + 1;
      end if;
      v_conflicts := v_conflicts + 1;

      insert into public.calendar_import_records (
        batch_id, country_code, row_number, raw_record, canonical_code, academic_year,
        starts_on, ends_on, validation_status
      )
      values (
        v_batch_id, v_country, v_idx, v_rec, v_code, v_year,
        v_starts, v_ends,
        case when v_conflict_type = 'exact_duplicate' then 'duplicate' else 'conflicted' end
      )
      returning id into v_record_id;

      insert into public.calendar_import_conflicts (
        batch_id, import_record_id, country_code, existing_event_id, conflict_type, conflict_details
      )
      values (
        v_batch_id, v_record_id, v_country, v_existing_ev.id, v_conflict_type, v_conflict_details
      );

      v_conflicts_summary := v_conflicts_summary || jsonb_build_array(
        jsonb_build_object('row_number', v_idx, 'canonical_code', v_code, 'conflict_type', v_conflict_type)
      );
      continue;
    end if;

    -- Defense-in-depth subtransaction: stage valid row as draft without ever aborting batch
    begin
      perform set_config('learntz.calendar_change_reason', 'Imported in batch ' || v_batch_id::text, true);

      insert into public.calendar_events (
        country_code, canonical_code, series_code, academic_year, names,
        alt_names, descriptions, historical_context, starts_on, ends_on, observed_on,
        is_movable, calendar_basis, is_public_holiday, school_closure_policy,
        date_certainty, lifecycle_status, primary_source_id, import_batch_id,
        created_by, last_modified_by
      )
      values (
        v_country, v_code, v_series, v_year, v_names,
        v_alt_names, v_descriptions, v_hist_ctx,
        v_starts, v_ends, v_observed,
        v_movable, v_basis, v_is_pub, v_closure,
        v_certainty, 'draft', p_source_id, v_batch_id,
        v_uid, v_uid
      )
      returning id into v_staged_ev_id;

      if p_source_id is not null then
        insert into public.calendar_event_sources (event_id, source_id, evidence_role, added_by)
        values (v_staged_ev_id, p_source_id, 'primary', v_uid)
        on conflict (event_id, source_id) do nothing;
      end if;

      for v_cls in select * from jsonb_array_elements(v_classifications)
      loop
        select ok, val into v_bool_ok, v_is_prim
        from public._try_parse_calendar_bool(v_cls -> 'is_primary', false);

        insert into public.calendar_event_classifications (
          event_id, classification, national_subcategory, is_primary, tone_profile
        )
        values (
          v_staged_ev_id,
          btrim(v_cls ->> 'classification'),
          nullif(btrim(coalesce(v_cls ->> 'national_subcategory', '')), ''),
          coalesce(v_is_prim, false),
          coalesce(
            nullif(btrim(coalesce(v_cls ->> 'tone_profile', '')), ''),
            case
              when btrim(coalesce(v_cls ->> 'national_subcategory', '')) = 'remembrance_day' then 'solemn_remembrance'
              else 'standard'
            end
          )
        )
        on conflict (event_id, classification) do nothing;
      end loop;

      for v_sc in select * from jsonb_array_elements(v_scopes)
      loop
        insert into public.calendar_event_scopes (
          event_id, country_code, scope_type, administrative_area_id,
          organization_id, school_id, education_system_id, curriculum_id
        )
        values (
          v_staged_ev_id,
          v_country,
          btrim(v_sc ->> 'scope_type'),
          nullif(btrim(coalesce(v_sc ->> 'administrative_area_id', '')), '')::uuid,
          nullif(btrim(coalesce(v_sc ->> 'organization_id', '')), '')::uuid,
          nullif(btrim(coalesce(v_sc ->> 'school_id', '')), '')::uuid,
          nullif(btrim(coalesce(v_sc ->> 'education_system_id', '')), '')::uuid,
          nullif(btrim(coalesce(v_sc ->> 'curriculum_id', '')), '')::uuid
        );
      end loop;

      v_staged := v_staged + 1;

      insert into public.calendar_import_records (
        batch_id, country_code, row_number, raw_record, canonical_code, academic_year,
        starts_on, ends_on, validation_status, staged_event_id
      )
      values (
        v_batch_id, v_country, v_idx, v_rec, v_code, v_year,
        v_starts, v_ends, 'staged', v_staged_ev_id
      );
    exception when others then
      v_invalid := v_invalid + 1;
      insert into public.calendar_import_records (
        batch_id, country_code, row_number, raw_record, canonical_code, academic_year,
        starts_on, ends_on, validation_status, validation_errors
      )
      values (
        v_batch_id, v_country, v_idx, v_rec, nullif(v_code, ''), v_year,
        v_starts, v_ends, 'invalid', jsonb_build_array(sqlerrm)
      );
    end;
  end loop;

  update public.calendar_import_batches
  set
    staged_count = v_staged,
    invalid_count = v_invalid,
    duplicate_count = v_duplicates,
    conflict_count = v_conflicts,
    conflicts_json = v_conflicts_summary,
    updated_at = now()
  where id = v_batch_id;

  perform public._write_calendar_admin_audit(
    'calendar_import_batch_staged',
    'calendar_import_batches',
    v_batch_id::text,
    jsonb_build_object(
      'country_code', v_country,
      'format', p_format,
      'total_records', v_total,
      'staged_count', v_staged,
      'invalid_count', v_invalid,
      'duplicate_count', v_duplicates,
      'conflict_count', v_conflicts
    )
  );

  return jsonb_build_object(
    'batch_id', v_batch_id,
    'country_code', v_country,
    'idempotent_replay', false,
    'status', 'staged',
    'total_records', v_total,
    'staged_count', v_staged,
    'invalid_count', v_invalid,
    'duplicate_count', v_duplicates,
    'conflict_count', v_conflicts,
    'conflicts', v_conflicts_summary
  );
end;
$$;

revoke all on function public.admin_import_calendar_batch_v1(text, text, text, jsonb, uuid, text, integer)
  from public, anon;
grant execute on function public.admin_import_calendar_batch_v1(text, text, text, jsonb, uuid, text, integer)
  to authenticated, service_role;

-- ----------------------------------------------------------------------------
-- 5. P2-AUD-01 & P2-AUD-02: Complete Conflict Resolution & Draft Update
-- ----------------------------------------------------------------------------
create or replace function public.admin_resolve_calendar_import_conflict_v1(
  p_conflict_id uuid,
  p_resolution text,
  p_note text default null,
  p_new_canonical_code text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_conf public.calendar_import_conflicts;
  v_rec public.calendar_import_records;
  v_batch public.calendar_import_batches;
  v_existing public.calendar_events;
  v_staged_id uuid;
  v_target_code text;
  v_raw jsonb;
  v_names jsonb;
  v_series text;
  v_observed date;
  v_bool_ok boolean;
  v_is_pub boolean;
  v_movable boolean;
  v_is_prim boolean;
  v_closure text;
  v_certainty text;
  v_basis text;
  v_classifications jsonb;
  v_scopes jsonb;
  v_cls jsonb;
  v_sc jsonb;
begin
  perform public.assert_admin_mfa_verified();

  if p_resolution not in ('keep_existing', 'stage_as_new', 'stage_draft_update', 'dismissed') then
    raise exception 'Unsupported conflict resolution: %', p_resolution using errcode = '22023';
  end if;

  select * into v_conf from public.calendar_import_conflicts where id = p_conflict_id for update;
  if v_conf.id is null then
    raise exception 'Import conflict not found' using errcode = 'P0002';
  end if;

  if p_resolution in ('stage_draft_update', 'stage_as_new') then
    if not public.has_calendar_permission('calendar:import', v_conf.country_code) then
      raise exception 'calendar:import permission required for % in country %',
        p_resolution, v_conf.country_code
        using errcode = '42501';
    end if;
  elsif not (
    public.has_calendar_permission('calendar:import', v_conf.country_code)
    or public.has_calendar_permission('calendar:verify', v_conf.country_code)
    or public.has_calendar_permission('calendar:publish', v_conf.country_code)
  ) then
    raise exception 'Calendar permission required for country %', v_conf.country_code
      using errcode = '42501';
  end if;

  if v_conf.resolution_status <> 'pending' then
    raise exception 'Conflict is already resolved (%s)', v_conf.resolution_status using errcode = '40900';
  end if;

  select * into v_rec from public.calendar_import_records where id = v_conf.import_record_id for update;
  select * into v_batch from public.calendar_import_batches where id = v_conf.batch_id;
  v_raw := coalesce(v_rec.raw_record, '{}'::jsonb);

  v_names := case
    when jsonb_typeof(v_raw -> 'names') = 'object' then v_raw -> 'names'
    when nullif(btrim(coalesce(v_raw ->> 'name_en', '')), '') is not null then
      jsonb_strip_nulls(jsonb_build_object(
        'en', btrim(v_raw ->> 'name_en'),
        'sw', nullif(btrim(coalesce(v_raw ->> 'name_sw', '')), '')
      ))
    else null
  end;

  v_classifications := case
    when jsonb_typeof(v_raw -> 'classifications') = 'array' and jsonb_array_length(v_raw -> 'classifications') > 0
      then v_raw -> 'classifications'
    when nullif(btrim(coalesce(v_raw ->> 'classification', '')), '') is not null
      then jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
        'classification', btrim(v_raw ->> 'classification'),
        'national_subcategory', nullif(btrim(coalesce(v_raw ->> 'national_subcategory', '')), ''),
        'is_primary', true,
        'tone_profile', case
          when btrim(coalesce(v_raw ->> 'national_subcategory', '')) = 'remembrance_day' then 'solemn_remembrance'
          else coalesce(nullif(btrim(v_raw ->> 'tone_profile'), ''), 'standard')
        end
      )))
    else null
  end;

  v_scopes := case
    when jsonb_typeof(v_raw -> 'scopes') = 'array' and jsonb_array_length(v_raw -> 'scopes') > 0
      then v_raw -> 'scopes'
    else null
  end;

  if p_resolution = 'stage_draft_update' then
    if v_conf.existing_event_id is null then
      raise exception 'No existing draft event linked to update' using errcode = '22023';
    end if;
    select * into v_existing from public.calendar_events where id = v_conf.existing_event_id for update;
    if v_existing.lifecycle_status <> 'draft' then
      raise exception 'Cannot overwrite % event via conflict resolution; only draft events may be updated directly',
        v_existing.lifecycle_status
        using errcode = '40900';
    end if;

    v_series := coalesce(nullif(upper(btrim(coalesce(v_raw ->> 'series_code', ''))), ''), v_existing.series_code);
    v_observed := case
      when v_raw ? 'observed_on' then nullif(btrim(coalesce(v_raw ->> 'observed_on', '')), '')::date
      else v_existing.observed_on
    end;
    select ok, val into v_bool_ok, v_is_pub
    from public._try_parse_calendar_bool(v_raw -> 'is_public_holiday', v_existing.is_public_holiday);
    v_closure := coalesce(nullif(btrim(v_raw ->> 'school_closure_policy'), ''), v_existing.school_closure_policy);
    v_certainty := coalesce(nullif(btrim(v_raw ->> 'date_certainty'), ''), v_existing.date_certainty);
    v_basis := coalesce(nullif(btrim(v_raw ->> 'calendar_basis'), ''), v_existing.calendar_basis);
    select ok, val into v_bool_ok, v_movable
    from public._try_parse_calendar_bool(v_raw -> 'is_movable', v_existing.is_movable);

    perform set_config('learntz.calendar_change_reason', coalesce(p_note, 'Updated draft via conflict resolution'), true);

    update public.calendar_events
    set
      series_code = v_series,
      academic_year = coalesce(v_rec.academic_year, academic_year),
      names = coalesce(v_names, names),
      alt_names = case when jsonb_typeof(v_raw -> 'alt_names') = 'object' then v_raw -> 'alt_names' else alt_names end,
      descriptions = case when jsonb_typeof(v_raw -> 'descriptions') = 'object' then v_raw -> 'descriptions' else descriptions end,
      historical_context = case when jsonb_typeof(v_raw -> 'historical_context') = 'object' then v_raw -> 'historical_context' else historical_context end,
      starts_on = coalesce(v_rec.starts_on, starts_on),
      ends_on = coalesce(v_rec.ends_on, ends_on),
      observed_on = v_observed,
      is_movable = v_movable,
      calendar_basis = v_basis,
      is_public_holiday = v_is_pub,
      school_closure_policy = v_closure,
      date_certainty = v_certainty,
      primary_source_id = coalesce(v_batch.source_id, primary_source_id),
      last_modified_by = v_uid
    where id = v_existing.id
    returning id into v_staged_id;

    if v_classifications is not null then
      delete from public.calendar_event_classifications where event_id = v_staged_id;
      for v_cls in select * from jsonb_array_elements(v_classifications)
      loop
        select ok, val into v_bool_ok, v_is_prim
        from public._try_parse_calendar_bool(v_cls -> 'is_primary', false);

        insert into public.calendar_event_classifications (
          event_id, classification, national_subcategory, is_primary, tone_profile
        )
        values (
          v_staged_id,
          btrim(v_cls ->> 'classification'),
          nullif(btrim(coalesce(v_cls ->> 'national_subcategory', '')), ''),
          coalesce(v_is_prim, false),
          coalesce(
            nullif(btrim(coalesce(v_cls ->> 'tone_profile', '')), ''),
            case
              when btrim(coalesce(v_cls ->> 'national_subcategory', '')) = 'remembrance_day' then 'solemn_remembrance'
              else 'standard'
            end
          )
        )
        on conflict (event_id, classification) do nothing;
      end loop;
    end if;

    if v_scopes is not null then
      delete from public.calendar_event_scopes where event_id = v_staged_id;
      for v_sc in select * from jsonb_array_elements(v_scopes)
      loop
        insert into public.calendar_event_scopes (
          event_id, country_code, scope_type, administrative_area_id,
          organization_id, school_id, education_system_id, curriculum_id
        )
        values (
          v_staged_id,
          v_conf.country_code,
          btrim(v_sc ->> 'scope_type'),
          nullif(btrim(coalesce(v_sc ->> 'administrative_area_id', '')), '')::uuid,
          nullif(btrim(coalesce(v_sc ->> 'organization_id', '')), '')::uuid,
          nullif(btrim(coalesce(v_sc ->> 'school_id', '')), '')::uuid,
          nullif(btrim(coalesce(v_sc ->> 'education_system_id', '')), '')::uuid,
          nullif(btrim(coalesce(v_sc ->> 'curriculum_id', '')), '')::uuid
        );
      end loop;
    end if;

    if v_batch.source_id is not null then
      insert into public.calendar_event_sources (event_id, source_id, evidence_role, added_by)
      values (v_staged_id, v_batch.source_id, 'primary', v_uid)
      on conflict (event_id, source_id) do nothing;
    end if;

    update public.calendar_import_records
    set validation_status = 'staged', staged_event_id = v_staged_id
    where id = v_rec.id;

  elsif p_resolution = 'stage_as_new' then
    v_target_code := upper(btrim(coalesce(nullif(p_new_canonical_code, ''), v_rec.canonical_code)));
    if exists (
      select 1 from public.calendar_events
      where country_code = v_conf.country_code and canonical_code = v_target_code
    ) then
      raise exception 'Canonical code % already exists in %; supply a distinct p_new_canonical_code',
        v_target_code, v_conf.country_code
        using errcode = '40900';
    end if;

    select ok, val into v_bool_ok, v_is_pub
    from public._try_parse_calendar_bool(v_raw -> 'is_public_holiday', false);
    select ok, val into v_bool_ok, v_movable
    from public._try_parse_calendar_bool(v_raw -> 'is_movable', false);

    v_staged_id := public.admin_stage_calendar_event_v1(
      v_conf.country_code,
      v_target_code,
      v_rec.academic_year,
      coalesce(v_names, jsonb_build_object('en', v_target_code)),
      v_rec.starts_on,
      v_rec.ends_on,
      coalesce(v_classifications, '[{"classification":"national_commemoration","is_primary":true}]'::jsonb),
      coalesce(v_scopes, '[{"scope_type":"national"}]'::jsonb),
      case when jsonb_typeof(v_raw -> 'descriptions') = 'object' then v_raw -> 'descriptions' else '{}'::jsonb end,
      case when jsonb_typeof(v_raw -> 'historical_context') = 'object' then v_raw -> 'historical_context' else '{}'::jsonb end,
      case when jsonb_typeof(v_raw -> 'alt_names') = 'object' then v_raw -> 'alt_names' else '{}'::jsonb end,
      nullif(btrim(coalesce(v_raw ->> 'observed_on', '')), '')::date,
      v_movable,
      coalesce(nullif(btrim(v_raw ->> 'calendar_basis'), ''), 'gregorian'),
      v_is_pub,
      coalesce(nullif(btrim(v_raw ->> 'school_closure_policy'), ''), 'none'),
      coalesce(nullif(btrim(v_raw ->> 'date_certainty'), ''), 'provisional'),
      v_batch.source_id
    );

    if nullif(upper(btrim(coalesce(v_raw ->> 'series_code', ''))), '') is not null then
      update public.calendar_events
      set series_code = upper(btrim(v_raw ->> 'series_code')),
          last_modified_by = v_uid
      where id = v_staged_id;
    end if;

    update public.calendar_import_records
    set validation_status = 'staged', staged_event_id = v_staged_id, canonical_code = v_target_code
    where id = v_rec.id;
  else
    update public.calendar_import_records
    set validation_status = 'skipped'
    where id = v_rec.id;
  end if;

  update public.calendar_import_conflicts
  set
    resolution_status = p_resolution,
    resolution_note = nullif(btrim(coalesce(p_note, '')), ''),
    resolved_by = v_uid,
    resolved_at = now()
  where id = p_conflict_id;

  perform public._write_calendar_admin_audit(
    'calendar_import_conflict_resolved',
    'calendar_import_conflicts',
    p_conflict_id::text,
    jsonb_build_object('resolution', p_resolution, 'country_code', v_conf.country_code, 'staged_event_id', v_staged_id)
  );

  return jsonb_build_object(
    'conflict_id', p_conflict_id,
    'resolution_status', p_resolution,
    'staged_event_id', v_staged_id
  );
end;
$$;

revoke all on function public.admin_resolve_calendar_import_conflict_v1(uuid, text, text, text)
  from public, anon;
grant execute on function public.admin_resolve_calendar_import_conflict_v1(uuid, text, text, text)
  to authenticated, service_role;

-- ----------------------------------------------------------------------------
-- 6. P2-AUD-04: Learner School/Area Auto-Resolution & Cross-Year Date Overlap
-- ----------------------------------------------------------------------------
drop function if exists public.get_applicable_calendar_feed_v1(text, integer, uuid, uuid);

create or replace function public.get_applicable_calendar_feed_v1(
  p_country_code text,
  p_academic_year integer default null,
  p_school_page_id uuid default null,
  p_administrative_area_id uuid default null,
  p_learner_id uuid default null,
  p_session_token text default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_country text := upper(btrim(coalesce(p_country_code, '')));
  v_year integer := coalesce(p_academic_year, extract(year from current_date)::int);
  v_tz text;
  v_effective_school_page_id uuid := p_school_page_id;
  v_school_id uuid;
  v_school_area_id uuid;
  v_education_system_id uuid;
  v_curriculum_id uuid;
  v_learner public.learners;
  v_area_ids uuid[] := '{}'::uuid[];
  v_national_events jsonb;
  v_school_events jsonb := '[]'::jsonb;
  v_academic_cal jsonb := null;
begin
  if not exists (select 1 from public.countries where country_code = v_country and is_enabled = true) then
    raise exception 'Unsupported or disabled country_code: %', v_country using errcode = '22023';
  end if;

  v_tz := public.country_default_timezone(v_country);

  if p_learner_id is not null then
    if not public.is_phase4_learner_actor(p_learner_id, p_session_token) then
      raise exception 'Unauthorized learner calendar context access' using errcode = '42501';
    end if;

    select * into v_learner from public.learners where id = p_learner_id;
    if v_learner.id is not null and v_learner.country_code = v_country then
      v_school_id := v_learner.school_id;
      v_education_system_id := v_learner.education_system_id;
      v_curriculum_id := v_learner.curriculum_id;

      select coalesce(array_agg(distinct area_id), '{}'::uuid[])
      into v_area_ids
      from public.learner_administrative_area_ids(p_learner_id) as area_id;

      if v_effective_school_page_id is null and v_school_id is not null then
        select sp.id into v_effective_school_page_id
        from public.school_pages sp
        where sp.school_id = v_school_id
          and sp.status = 'active'
        order by sp.verified_at desc nulls last, sp.created_at desc
        limit 1;
      end if;
    end if;
  end if;

  if p_administrative_area_id is not null then
    select coalesce(array_agg(distinct u.area_id), '{}'::uuid[])
    into v_area_ids
    from (
      select unnest(v_area_ids) as area_id
      union
      select area_id
      from public.administrative_area_ancestor_ids(p_administrative_area_id) as area_id
      join public.administrative_areas aa on aa.id = area_id and aa.country_code = v_country
    ) u;
  end if;

  if v_effective_school_page_id is not null then
    select sp.school_id, s.administrative_area_id
    into v_school_id, v_school_area_id
    from public.school_pages sp
    join public.schools s on s.id = sp.school_id
    where sp.id = v_effective_school_page_id
      and sp.status = 'active'
      and s.country_code = v_country;

    if v_school_id is null then
      -- School page belongs to a different country or is inactive; clear effective page
      v_effective_school_page_id := null;
    elsif v_school_area_id is not null then
      select coalesce(array_agg(distinct u.area_id), '{}'::uuid[])
      into v_area_ids
      from (
        select unnest(v_area_ids) as area_id
        union
        select area_id from public.administrative_area_ancestor_ids(v_school_area_id) as area_id
      ) u;
    end if;
  end if;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'id', ce.id,
        'country_code', ce.country_code,
        'canonical_code', ce.canonical_code,
        'series_code', ce.series_code,
        'academic_year', ce.academic_year,
        'names', ce.names,
        'descriptions', ce.descriptions,
        'starts_on', ce.starts_on,
        'ends_on', ce.ends_on,
        'observed_on', ce.observed_on,
        'is_movable', ce.is_movable,
        'calendar_basis', ce.calendar_basis,
        'is_public_holiday', ce.is_public_holiday,
        'school_closure_policy', ce.school_closure_policy,
        'date_certainty', ce.date_certainty,
        'lifecycle_status', ce.lifecycle_status,
        'version_no', ce.version_no,
        'sync_version', ce.sync_version,
        'classifications', coalesce((
          select jsonb_agg(
            jsonb_build_object(
              'classification', cec.classification,
              'national_subcategory', cec.national_subcategory,
              'is_primary', cec.is_primary,
              'tone_profile', cec.tone_profile
            )
            order by cec.is_primary desc, cec.classification asc
          )
          from public.calendar_event_classifications cec
          where cec.event_id = ce.id
        ), '[]'::jsonb),
        'scopes', coalesce((
          select jsonb_agg(
            jsonb_build_object(
              'scope_type', ces.scope_type,
              'administrative_area_id', ces.administrative_area_id,
              'school_id', ces.school_id,
              'education_system_id', ces.education_system_id,
              'curriculum_id', ces.curriculum_id
            )
          )
          from public.calendar_event_scopes ces
          where ces.event_id = ce.id
        ), '[]'::jsonb)
      )
      order by ce.starts_on asc, ce.canonical_code asc
    ),
    '[]'::jsonb
  )
  into v_national_events
  from public.calendar_events ce
  where ce.country_code = v_country
    and (
      ce.academic_year = v_year
      or (extract(year from ce.starts_on)::int <= v_year and extract(year from ce.ends_on)::int >= v_year)
    )
    and ce.lifecycle_status in ('published', 'corrected')
    and exists (
      select 1
      from public.calendar_event_scopes sc
      where sc.event_id = ce.id
        and (
          sc.scope_type = 'national'
          or (sc.scope_type = 'administrative_area' and sc.administrative_area_id = any(v_area_ids))
          or (sc.scope_type = 'school' and v_school_id is not null and sc.school_id = v_school_id)
          or (sc.scope_type = 'education_system' and v_education_system_id is not null and sc.education_system_id = v_education_system_id)
          or (sc.scope_type = 'curriculum' and v_curriculum_id is not null and sc.curriculum_id = v_curriculum_id)
        )
    );

  if v_effective_school_page_id is not null and v_school_id is not null then
    select coalesce(
      jsonb_agg(
        jsonb_build_object(
          'id', se.id,
          'school_page_id', se.school_page_id,
          'title', se.title,
          'description', se.description,
          'event_category', se.event_category,
          'starts_at', se.starts_at,
          'ends_at', se.ends_at,
          'location', se.location,
          'is_school_closure', se.is_school_closure,
          'affects_reopening', se.affects_reopening,
          'academic_year', se.academic_year,
          'status', se.status
        )
        order by se.starts_at asc
      ),
      '[]'::jsonb
    )
    into v_school_events
    from public.school_events se
    where se.school_page_id = v_effective_school_page_id
      and se.status = 'published'
      and (
        se.academic_year = v_year
        or (
          extract(year from (se.starts_at at time zone v_tz))::int <= v_year
          and extract(year from (se.ends_at at time zone v_tz))::int >= v_year
        )
      );
  end if;

  select jsonb_build_object(
    'id', ac.id,
    'name', ac.name,
    'starts_on', ac.starts_on,
    'ends_on', ac.ends_on,
    'terms', coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'id', at.id,
          'term_number', at.term_number,
          'term_kind', at.term_kind,
          'name', at.name,
          'starts_on', at.starts_on,
          'ends_on', at.ends_on,
          'is_break', at.is_break
        )
        order by at.sequence_no asc, at.term_number asc
      )
      from public.academic_terms at
      where at.academic_calendar_id = ac.id
    ), '[]'::jsonb)
  )
  into v_academic_cal
  from public.academic_calendars ac
  where ac.country_code = v_country
    and ac.is_enabled = true
    and extract(year from ac.starts_on)::int <= v_year
    and extract(year from ac.ends_on)::int >= v_year
  order by ac.starts_on desc
  limit 1;

  return jsonb_build_object(
    'country_code', v_country,
    'academic_year', v_year,
    'default_timezone', v_tz,
    'resolved_school_page_id', v_effective_school_page_id,
    'resolved_area_count', coalesce(array_length(v_area_ids, 1), 0),
    'academic_calendar', v_academic_cal,
    'calendar_events', v_national_events,
    'school_events', v_school_events
  );
end;
$$;

revoke all on function public.get_applicable_calendar_feed_v1(text, integer, uuid, uuid, uuid, text)
  from public;
grant execute on function public.get_applicable_calendar_feed_v1(text, integer, uuid, uuid, uuid, text)
  to anon, authenticated, service_role;

-- ----------------------------------------------------------------------------
-- 7. P2-AUD-05: Extend Admin Workspace RPC with last_modified_by, attached_sources & import_batches
-- ----------------------------------------------------------------------------
create or replace function public.admin_get_calendar_workspace_v1(
  p_country_code text,
  p_academic_year integer default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_country text := upper(btrim(coalesce(p_country_code, '')));
  v_year integer := coalesce(p_academic_year, extract(year from current_date)::int);
  v_sources jsonb;
  v_events jsonb;
  v_conflicts jsonb;
  v_batches jsonb;
begin
  perform public.assert_admin_mfa_verified();

  if not (
    public.has_calendar_permission('calendar:import', v_country)
    or public.has_calendar_permission('calendar:verify', v_country)
    or public.has_calendar_permission('calendar:publish', v_country)
    or public.has_calendar_permission('calendar:campaigns', v_country)
  ) then
    raise exception 'Calendar admin permission required for country %', v_country
      using errcode = '42501';
  end if;

  select coalesce(jsonb_agg(to_jsonb(cs) order by cs.created_at desc), '[]'::jsonb)
  into v_sources
  from public.calendar_sources cs
  where cs.country_code = v_country;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'id', ce.id,
        'country_code', ce.country_code,
        'canonical_code', ce.canonical_code,
        'series_code', ce.series_code,
        'academic_year', ce.academic_year,
        'names', ce.names,
        'descriptions', ce.descriptions,
        'starts_on', ce.starts_on,
        'ends_on', ce.ends_on,
        'observed_on', ce.observed_on,
        'is_movable', ce.is_movable,
        'calendar_basis', ce.calendar_basis,
        'is_public_holiday', ce.is_public_holiday,
        'school_closure_policy', ce.school_closure_policy,
        'date_certainty', ce.date_certainty,
        'lifecycle_status', ce.lifecycle_status,
        'primary_source_id', ce.primary_source_id,
        'version_no', ce.version_no,
        'sync_version', ce.sync_version,
        'created_by', ce.created_by,
        'last_modified_by', ce.last_modified_by,
        'verified_by', ce.verified_by,
        'published_by', ce.published_by,
        'classifications', coalesce((
          select jsonb_agg(to_jsonb(cec) order by cec.is_primary desc, cec.classification asc)
          from public.calendar_event_classifications cec
          where cec.event_id = ce.id
        ), '[]'::jsonb),
        'scopes', coalesce((
          select jsonb_agg(to_jsonb(ces))
          from public.calendar_event_scopes ces
          where ces.event_id = ce.id
        ), '[]'::jsonb),
        'attached_sources', coalesce((
          select jsonb_agg(
            jsonb_build_object(
              'source_id', es.source_id,
              'evidence_role', es.evidence_role,
              'note', es.note,
              'document_title', src.document_title,
              'issuing_authority', src.issuing_authority,
              'source_tier', src.source_tier,
              'verification_status', src.verification_status
            )
            order by src.source_tier asc, es.added_at asc
          )
          from public.calendar_event_sources es
          join public.calendar_sources src on src.id = es.source_id
          where es.event_id = ce.id
        ), '[]'::jsonb)
      )
      order by ce.starts_on asc, ce.canonical_code asc
    ),
    '[]'::jsonb
  )
  into v_events
  from public.calendar_events ce
  where ce.country_code = v_country
    and (
      ce.academic_year = v_year
      or (extract(year from ce.starts_on)::int <= v_year and extract(year from ce.ends_on)::int >= v_year)
    );

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'id', cic.id,
        'batch_id', cic.batch_id,
        'import_record_id', cic.import_record_id,
        'country_code', cic.country_code,
        'existing_event_id', cic.existing_event_id,
        'conflict_type', cic.conflict_type,
        'conflict_details', cic.conflict_details,
        'resolution_status', cic.resolution_status,
        'resolution_note', cic.resolution_note,
        'created_at', cic.created_at,
        'row_number', cir.row_number,
        'canonical_code', cir.canonical_code,
        'starts_on', cir.starts_on,
        'ends_on', cir.ends_on,
        'raw_record', cir.raw_record
      )
      order by cic.created_at desc
    ),
    '[]'::jsonb
  )
  into v_conflicts
  from public.calendar_import_conflicts cic
  join public.calendar_import_records cir on cir.id = cic.import_record_id
  where cic.country_code = v_country
    and cic.resolution_status = 'pending';

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'batch_id', b.id,
        'country_code', b.country_code,
        'idempotency_key', b.idempotency_key,
        'format', b.format,
        'file_name', b.file_name,
        'status', b.status,
        'total_records', b.total_records,
        'staged_count', b.staged_count,
        'invalid_count', b.invalid_count,
        'duplicate_count', b.duplicate_count,
        'conflict_count', b.conflict_count,
        'created_at', b.created_at
      )
      order by b.created_at desc
    ),
    '[]'::jsonb
  )
  into v_batches
  from (
    select *
    from public.calendar_import_batches
    where country_code = v_country
    order by created_at desc
    limit 25
  ) b;

  return jsonb_build_object(
    'country_code', v_country,
    'academic_year', v_year,
    'sources', v_sources,
    'events', v_events,
    'pending_conflicts', v_conflicts,
    'import_batches', v_batches
  );
end;
$$;

revoke all on function public.admin_get_calendar_workspace_v1(text, integer)
  from public, anon;
grant execute on function public.admin_get_calendar_workspace_v1(text, integer)
  to authenticated, service_role;

commit;
