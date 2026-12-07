begin;

create or replace function public.get_content_studio_hierarchy(
  p_country_code text default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_is_global boolean;
  v_countries text[];
  v_country text;
  v_result jsonb := '[]'::jsonb;
begin
  if p_country_code is not null then
    return public.batch2_unchecked_get_content_studio_hierarchy(
      public.require_content_studio_country(p_country_code)
    );
  end if;

  if v_user_id is null then
    perform public.require_content_studio_country(null);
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

  if v_is_global then
    return public.batch2_unchecked_get_content_studio_hierarchy(null);
  end if;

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

  if coalesce(cardinality(v_countries), 0) = 0 then
    perform public.require_content_studio_country(null);
  end if;

  foreach v_country in array v_countries loop
    v_result := v_result
      || public.batch2_unchecked_get_content_studio_hierarchy(v_country);
  end loop;

  return v_result;
end;
$$;

commit;
