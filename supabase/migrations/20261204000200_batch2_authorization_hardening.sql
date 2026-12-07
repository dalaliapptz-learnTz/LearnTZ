begin;

create or replace function public.require_content_studio_country(
  p_country_code text default null
)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_country text := nullif(upper(btrim(coalesce(p_country_code, ''))), '');
  v_is_global boolean;
  v_countries text[];
begin
  if v_user_id is null then
    raise exception 'Authentication is required for Content Studio'
      using errcode = '42501';
  end if;

  select
    exists (
      select 1
      from public.user_roles role_assignment
      where role_assignment.user_id = v_user_id
        and role_assignment.country_code is null
        and role_assignment.role = any(array[
          'super_admin', 'content_admin', 'curriculum_admin',
          'curriculum_editor', 'curriculum_reviewer',
          'curriculum_approver'
        ])
    )
    or exists (
      select 1
      from public.admin_profiles profile
      join public.admin_user_roles assignment on assignment.admin_id = profile.id
      join public.admin_roles role on role.id = assignment.role_id
      where profile.auth_user_id = v_user_id
        and profile.account_status = 'ACTIVE'
        and assignment.approval_status = 'APPROVED'
        and assignment.country_code is null
        and role.role_name in ('SUPER_ADMIN', 'CONTENT_ADMIN', 'COUNTRY_ADMIN')
    )
  into v_is_global;

  select array_agg(scope.country_code order by scope.country_code)
  into v_countries
  from (
    select distinct upper(role_assignment.country_code) as country_code
    from public.user_roles role_assignment
    where role_assignment.user_id = v_user_id
      and role_assignment.country_code is not null
      and role_assignment.role = any(array[
        'country_admin', 'content_admin', 'curriculum_admin',
        'curriculum_editor', 'curriculum_reviewer',
        'curriculum_approver', 'content_author', 'academic_reviewer'
      ])
    union
    select distinct upper(assignment.country_code) as country_code
    from public.admin_profiles profile
    join public.admin_user_roles assignment on assignment.admin_id = profile.id
    join public.admin_roles role on role.id = assignment.role_id
    where profile.auth_user_id = v_user_id
      and profile.account_status = 'ACTIVE'
      and assignment.approval_status = 'APPROVED'
      and assignment.country_code is not null
      and role.role_name in ('SUPER_ADMIN', 'CONTENT_ADMIN', 'COUNTRY_ADMIN')
    union
    select distinct upper(organization.country_code) as country_code
    from public.organization_memberships membership
    join public.organizations organization
      on organization.id = membership.organization_id
    where membership.user_id = v_user_id
      and membership.status::text = 'active'
      and organization.status::text = 'active'
      and membership.role::text in (
        'institutional_admin', 'school_principal', 'head_of_department',
        'teacher', 'curriculum_analyst'
      )
  ) scope;

  if v_country is not null then
    if not v_is_global and not (v_country = any(coalesce(v_countries, array[]::text[]))) then
      raise exception 'Content Studio access is not authorized for country %', v_country
        using errcode = '42501';
    end if;
    return v_country;
  end if;

  if v_is_global then
    return null;
  end if;

  if cardinality(v_countries) = 1 then
    return v_countries[1];
  end if;

  if cardinality(v_countries) > 1 then
    raise exception 'Select a country authorized for Content Studio'
      using errcode = '42501';
  end if;

  raise exception 'Content Studio access is not authorized'
    using errcode = '42501';
end;
$$;

revoke all on function public.require_content_studio_country(text)
  from public, anon, authenticated;

alter function public.get_content_studio_metrics(text)
  rename to batch2_unchecked_get_content_studio_metrics;
alter function public.get_content_studio_catalog(text, text)
  rename to batch2_unchecked_get_content_studio_catalog;
alter function public.get_content_studio_hierarchy(text)
  rename to batch2_unchecked_get_content_studio_hierarchy;
alter function public.get_subject_workspace_detail(uuid)
  rename to batch2_unchecked_get_subject_workspace_detail;
alter function public.studio_upsert_topic(uuid, text, text, integer, text, integer, uuid)
  rename to batch2_unchecked_studio_upsert_topic;
alter function public.studio_update_subject_workflow_status(uuid, text, text)
  rename to batch2_unchecked_studio_update_subject_workflow_status;
alter function public.upsert_studio_lesson(uuid, text, text, text, integer, boolean, text, jsonb, uuid)
  rename to batch2_unchecked_upsert_studio_lesson;
alter function public.submit_lesson_review(uuid, text, text)
  rename to batch2_unchecked_submit_lesson_review;

revoke all on function public.batch2_unchecked_get_content_studio_metrics(text)
  from public, anon, authenticated;
revoke all on function public.batch2_unchecked_get_content_studio_catalog(text, text)
  from public, anon, authenticated;
revoke all on function public.batch2_unchecked_get_content_studio_hierarchy(text)
  from public, anon, authenticated;
revoke all on function public.batch2_unchecked_get_subject_workspace_detail(uuid)
  from public, anon, authenticated;
revoke all on function public.batch2_unchecked_studio_upsert_topic(uuid, text, text, integer, text, integer, uuid)
  from public, anon, authenticated;
revoke all on function public.batch2_unchecked_studio_update_subject_workflow_status(uuid, text, text)
  from public, anon, authenticated;
revoke all on function public.batch2_unchecked_upsert_studio_lesson(uuid, text, text, text, integer, boolean, text, jsonb, uuid)
  from public, anon, authenticated;
revoke all on function public.batch2_unchecked_submit_lesson_review(uuid, text, text)
  from public, anon, authenticated;

create function public.get_content_studio_metrics(p_country_code text default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  return public.batch2_unchecked_get_content_studio_metrics(
    public.require_content_studio_country(p_country_code)
  );
end;
$$;

create function public.get_content_studio_catalog(
  p_country_code text default null,
  p_search text default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  return public.batch2_unchecked_get_content_studio_catalog(
    public.require_content_studio_country(p_country_code),
    p_search
  );
end;
$$;

create function public.get_content_studio_hierarchy(p_country_code text default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  return public.batch2_unchecked_get_content_studio_hierarchy(
    public.require_content_studio_country(p_country_code)
  );
end;
$$;

create function public.get_subject_workspace_detail(p_subject_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_country_code text;
begin
  select subject.country_code into v_country_code
  from public.subjects subject
  where subject.id = p_subject_id;

  if not found then
    raise exception 'Subject % was not found', p_subject_id using errcode = '22023';
  end if;

  perform public.require_content_studio_country(v_country_code);
  return public.batch2_unchecked_get_subject_workspace_detail(p_subject_id);
end;
$$;

create function public.studio_upsert_topic(
  p_subject_id uuid,
  p_title text,
  p_competency_code text default null,
  p_period_allocation integer default 30,
  p_assessment_criteria text default null,
  p_source_page integer default null,
  p_topic_id uuid default null
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_country_code text;
begin
  select subject.country_code into v_country_code
  from public.subjects subject
  where subject.id = p_subject_id;

  if not found then
    raise exception 'Subject % was not found', p_subject_id using errcode = '22023';
  end if;

  perform public.require_content_studio_country(v_country_code);
  if not public.can_author_lesson(v_country_code) then
    raise exception 'Lesson authoring permission is required'
      using errcode = '42501';
  end if;

  return public.batch2_unchecked_studio_upsert_topic(
    p_subject_id, p_title, p_competency_code, p_period_allocation,
    p_assessment_criteria, p_source_page, p_topic_id
  );
end;
$$;

create function public.studio_update_subject_workflow_status(
  p_subject_id uuid,
  p_status text,
  p_review_notes text default null
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_country_code text;
begin
  select subject.country_code into v_country_code
  from public.subjects subject
  where subject.id = p_subject_id;

  if not found then
    raise exception 'Subject % was not found', p_subject_id using errcode = '22023';
  end if;

  perform public.require_content_studio_country(v_country_code);
  if not public.can_publish_lesson(v_country_code) then
    raise exception 'Publishing permission is required'
      using errcode = '42501';
  end if;

  return public.batch2_unchecked_studio_update_subject_workflow_status(
    p_subject_id, p_status, p_review_notes
  );
end;
$$;

create function public.upsert_studio_lesson(
  p_topic_id uuid,
  p_title text,
  p_body_markdown text,
  p_summary text default null,
  p_estimated_minutes integer default 10,
  p_is_free_preview boolean default false,
  p_status text default 'draft',
  p_content_blocks jsonb default '[]'::jsonb,
  p_lesson_id uuid default null
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_country_code text;
begin
  select subject.country_code into v_country_code
  from public.topics topic
  join public.subjects subject on subject.id = topic.subject_id
  where topic.id = p_topic_id;

  if not found then
    raise exception 'Target topic % was not found', p_topic_id
      using errcode = '22023';
  end if;

  perform public.require_content_studio_country(v_country_code);
  return public.batch2_unchecked_upsert_studio_lesson(
    p_topic_id, p_title, p_body_markdown, p_summary, p_estimated_minutes,
    p_is_free_preview, p_status, p_content_blocks, p_lesson_id
  );
end;
$$;

create function public.submit_lesson_review(
  p_lesson_id uuid,
  p_action text,
  p_feedback text default null
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_country_code text;
begin
  select subject.country_code into v_country_code
  from public.lessons lesson
  join public.topics topic on topic.id = lesson.topic_id
  join public.subjects subject on subject.id = topic.subject_id
  where lesson.id = p_lesson_id;

  if not found then
    raise exception 'Lesson % was not found', p_lesson_id using errcode = '22023';
  end if;

  perform public.require_content_studio_country(v_country_code);

  if p_action = 'submit_for_review' then
    if not public.can_author_lesson(v_country_code) then
      raise exception 'Lesson authoring permission is required'
        using errcode = '42501';
    end if;
  elsif p_action = 'approve_and_publish' then
    if not public.can_publish_lesson(v_country_code) then
      raise exception 'Publishing permission is required'
        using errcode = '42501';
    end if;
  elsif p_action in ('reject_to_draft', 'archive') then
    if not (
      public.can_review_lesson(v_country_code)
      or public.has_role('content_admin', v_country_code)
    ) then
      raise exception 'Lesson review permission is required'
        using errcode = '42501';
    end if;
  else
    raise exception 'Invalid review action %', p_action using errcode = '22023';
  end if;

  return public.batch2_unchecked_submit_lesson_review(
    p_lesson_id, p_action, p_feedback
  );
end;
$$;

revoke all on function public.get_content_studio_metrics(text) from public, anon;
revoke all on function public.get_content_studio_catalog(text, text) from public, anon;
revoke all on function public.get_content_studio_hierarchy(text) from public, anon;
revoke all on function public.get_subject_workspace_detail(uuid) from public, anon;
revoke all on function public.studio_upsert_topic(uuid, text, text, integer, text, integer, uuid) from public, anon;
revoke all on function public.studio_update_subject_workflow_status(uuid, text, text) from public, anon;
revoke all on function public.upsert_studio_lesson(uuid, text, text, text, integer, boolean, text, jsonb, uuid) from public, anon;
revoke all on function public.submit_lesson_review(uuid, text, text) from public, anon;

grant execute on function public.get_content_studio_metrics(text) to authenticated;
grant execute on function public.get_content_studio_catalog(text, text) to authenticated;
grant execute on function public.get_content_studio_hierarchy(text) to authenticated;
grant execute on function public.get_subject_workspace_detail(uuid) to authenticated;
grant execute on function public.studio_upsert_topic(uuid, text, text, integer, text, integer, uuid) to authenticated;
grant execute on function public.studio_update_subject_workflow_status(uuid, text, text) to authenticated;
grant execute on function public.upsert_studio_lesson(uuid, text, text, text, integer, boolean, text, jsonb, uuid) to authenticated;
grant execute on function public.submit_lesson_review(uuid, text, text) to authenticated;

drop policy if exists "Curriculum staff read curriculum-documents"
  on storage.objects;
create policy "Curriculum staff read curriculum-documents"
  on storage.objects for select to authenticated
  using (
    bucket_id in ('curriculum-documents', 'curriculum-source-documents')
    and public.has_curriculum_role(
      split_part(name, '/', 1),
      array[
        'curriculum_editor', 'curriculum_reviewer',
        'curriculum_approver', 'curriculum_admin', 'country_admin'
      ]
    )
  );

drop policy if exists admin_audit_logs_insert on public.admin_audit_logs;
revoke insert on public.admin_audit_logs from public, anon, authenticated;

create or replace function public.has_active_parent_subscription(
  p_parent_user_id uuid default null
)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_parent_user_id uuid := coalesce(p_parent_user_id, auth.uid());
begin
  if auth.role() is distinct from 'service_role'
     and v_parent_user_id is distinct from auth.uid() then
    raise exception 'Cannot inspect another parent account subscription'
      using errcode = '42501';
  end if;

  if v_parent_user_id is null then
    return false;
  end if;

  return exists (
    select 1
    from public.parent_subscriptions subscription
    where subscription.parent_user_id = v_parent_user_id
      and subscription.status = 'active'
      and (
        subscription.current_period_end is null
        or subscription.current_period_end > now()
      )
  );
end;
$$;

revoke all on function public.has_active_parent_subscription(uuid)
  from public, anon;
grant execute on function public.has_active_parent_subscription(uuid)
  to authenticated, service_role;

commit;
