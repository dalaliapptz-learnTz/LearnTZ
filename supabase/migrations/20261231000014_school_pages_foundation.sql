-- Incremental School Pages foundation. Schools remain catalogue records;
-- public pages are created only by an administrator-approved application.
begin;

create table public.school_verification_applications (
  id uuid primary key default gen_random_uuid(),
  applicant_user_id uuid not null references auth.users(id) on delete restrict,
  school_id uuid references public.schools(id) on delete restrict,
  country_code text not null references public.countries(country_code) on delete restrict,
  official_school_name text not null check (char_length(btrim(official_school_name)) between 2 and 200),
  display_name text not null check (char_length(btrim(display_name)) between 2 and 120),
  public_details jsonb not null default '{}'::jsonb check (jsonb_typeof(public_details)='object'),
  applicant_details jsonb not null default '{}'::jsonb check (jsonb_typeof(applicant_details)='object'),
  status text not null default 'draft' check (status in ('draft','submitted','under_review','information_requested','approved','rejected','suspended')),
  decision_reason text,
  reviewed_by uuid references auth.users(id) on delete restrict,
  decided_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint school_application_review_fields_check check (
    (status in ('approved','rejected','suspended') and reviewed_by is not null and decided_at is not null)
    or status not in ('approved','rejected','suspended'))
);
create index school_application_review_idx on public.school_verification_applications(country_code,status,created_at desc);
create index school_application_applicant_idx on public.school_verification_applications(applicant_user_id,created_at desc);
create unique index school_application_active_name_idx
  on public.school_verification_applications(country_code, lower(regexp_replace(btrim(official_school_name),'[[:space:]]+',' ','g')))
  where status in ('draft','submitted','under_review','information_requested','approved','suspended');
create unique index school_application_active_school_idx on public.school_verification_applications(school_id)
  where school_id is not null and status in ('draft','submitted','under_review','information_requested','approved','suspended');

create table public.school_pages (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null unique references public.schools(id) on delete restrict,
  application_id uuid not null unique references public.school_verification_applications(id) on delete restrict,
  status text not null default 'active' check(status in ('active','suspended')),
  display_name text not null check(char_length(btrim(display_name)) between 2 and 120),
  description text check(description is null or char_length(description)<=2000),
  motto text check(motto is null or char_length(motto)<=240),
  history text check(history is null or char_length(history)<=5000),
  mission text check(mission is null or char_length(mission)<=1000),
  vision text check(vision is null or char_length(vision)<=1000),
  established_year integer check(established_year is null or established_year between 1800 and extract(year from now())::integer),
  logo_storage_path text,
  cover_storage_path text,
  region text,
  district text,
  locality text,
  physical_address text,
  postal_address text,
  official_email text,
  official_phone text,
  website text,
  official_links jsonb not null default '{}'::jsonb check(jsonb_typeof(official_links)='object'),
  education_levels text[] not null default '{}',
  grades text[] not null default '{}',
  curriculum_ids uuid[] not null default '{}',
  instruction_languages text[] not null default '{}',
  school_category text not null,
  ownership_category text not null,
  verified_at timestamptz not null default now(),
  verified_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index school_pages_public_status_idx on public.school_pages(status,created_at desc);
create index school_pages_location_filter_idx on public.school_pages(status,region,district,school_category);
create index school_pages_education_levels_gin_idx on public.school_pages using gin(education_levels);
create index school_pages_curricula_gin_idx on public.school_pages using gin(curriculum_ids);

create table public.school_managers (
  school_page_id uuid not null references public.school_pages(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete restrict,
  manager_role text not null check(manager_role in ('owner','administrator','communications_manager')),
  permissions text[] not null default '{}',
  granted_by uuid not null references auth.users(id) on delete restrict,
  granted_at timestamptz not null default now(),
  revoked_at timestamptz,
  primary key(school_page_id,user_id),
  check ((manager_role='communications_manager') or cardinality(permissions)=0)
);
create unique index school_page_single_active_owner_idx on public.school_managers(school_page_id)
  where manager_role='owner' and revoked_at is null;
create index school_managers_user_idx on public.school_managers(user_id) where revoked_at is null;

create table public.school_verification_documents (
  id uuid primary key default gen_random_uuid(),
  application_id uuid not null references public.school_verification_applications(id) on delete cascade,
  storage_path text not null unique,
  document_kind text not null check(document_kind in ('registration','authorization','identity','address','other')),
  uploaded_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now()
);
create index school_verification_documents_application_idx on public.school_verification_documents(application_id,created_at);

create table public.school_page_audit_logs (
  id uuid primary key default gen_random_uuid(),
  application_id uuid references public.school_verification_applications(id) on delete restrict,
  school_page_id uuid references public.school_pages(id) on delete restrict,
  actor_user_id uuid not null references auth.users(id) on delete restrict,
  action text not null,
  previous_status text,
  new_status text,
  reason text,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
create index school_page_audit_application_idx on public.school_page_audit_logs(application_id,created_at desc);

create table public.school_teacher_associations (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools(id) on delete restrict,
  teacher_user_id uuid not null references public.teacher_profiles(user_id) on delete restrict,
  status text not null default 'pending' check(status in ('pending','active','rejected','cancelled','terminated')),
  requested_by uuid not null references auth.users(id) on delete restrict,
  decided_by uuid references auth.users(id) on delete restrict,
  decision_reason text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  decided_at timestamptz
);
create unique index school_teacher_one_active_association_idx on public.school_teacher_associations(teacher_user_id) where status='active';
create unique index school_teacher_one_pending_association_idx on public.school_teacher_associations(teacher_user_id) where status='pending';
create index school_teacher_school_status_idx on public.school_teacher_associations(school_id,status);

create table public.school_page_followers (
  school_page_id uuid not null references public.school_pages(id) on delete cascade,
  follower_user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key(school_page_id,follower_user_id)
);
create index school_page_followers_user_idx on public.school_page_followers(follower_user_id,created_at desc);

create table public.school_events (
  id uuid primary key default gen_random_uuid(),
  school_page_id uuid not null references public.school_pages(id) on delete cascade,
  title text not null check(char_length(btrim(title)) between 2 and 160),
  description text not null default '' check(char_length(description)<=5000),
  event_category text not null,
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  location text,
  cover_storage_path text,
  registration_url text,
  status text not null default 'draft' check(status in ('draft','published','cancelled','archived')),
  created_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check(ends_at>starts_at)
);
create index school_events_public_idx on public.school_events(school_page_id,starts_at) where status='published';

alter table public.school_verification_applications enable row level security;
alter table public.school_pages enable row level security;
alter table public.school_managers enable row level security;
alter table public.school_verification_documents enable row level security;
alter table public.school_page_audit_logs enable row level security;
alter table public.school_teacher_associations enable row level security;
alter table public.school_page_followers enable row level security;
alter table public.school_events enable row level security;

create or replace function public.is_current_school_page_manager(p_school_page_id uuid,p_roles text[] default null)
returns boolean language sql stable security definer set search_path='' as $$
  select exists(select 1 from public.school_managers m where m.school_page_id=p_school_page_id
    and m.user_id=auth.uid() and m.revoked_at is null and (p_roles is null or m.manager_role=any(p_roles)))
$$;
revoke all on function public.is_current_school_page_manager(uuid,text[]) from public,anon;
grant execute on function public.is_current_school_page_manager(uuid,text[]) to authenticated;
create or replace function public.can_admin_school_page(p_school_page_id uuid)
returns boolean language sql stable security definer set search_path='' as $$
  select exists(select 1 from public.school_pages p join public.schools s on s.id=p.school_id
    where p.id=p_school_page_id and public.can_admin_education_country(s.country_code))
$$;
revoke all on function public.can_admin_school_page(uuid) from public,anon;
grant execute on function public.can_admin_school_page(uuid) to authenticated;

create policy school_application_read_owner_or_admin on public.school_verification_applications for select to authenticated
  using(applicant_user_id=(select auth.uid()) or public.can_admin_education_country(country_code));
create policy school_pages_public_read on public.school_pages for select to anon,authenticated using(status='active');
create policy school_pages_manager_read on public.school_pages for select to authenticated
  using(public.is_current_school_page_manager(id));
create policy school_managers_read_self_or_admin on public.school_managers for select to authenticated
  using(user_id=(select auth.uid()) or public.can_admin_school_page(school_page_id));
create policy school_verification_documents_read_owner_or_admin on public.school_verification_documents for select to authenticated
  using(exists(select 1 from public.school_verification_applications a where a.id=application_id and (a.applicant_user_id=(select auth.uid()) or public.can_admin_education_country(a.country_code))));
create policy school_page_audit_read_manager_or_admin on public.school_page_audit_logs for select to authenticated
  using((application_id is not null and exists(select 1 from public.school_verification_applications a where a.id=application_id and public.can_admin_education_country(a.country_code)))
    or (school_page_id is not null and public.can_admin_school_page(school_page_id))
    or public.is_current_school_page_manager(school_page_id,array['owner']));
create policy school_teacher_association_read_parties on public.school_teacher_associations for select to authenticated
  using(teacher_user_id=(select auth.uid()) or public.is_current_school_page_manager((select p.id from public.school_pages p where p.school_id=school_teacher_associations.school_id)));
create policy school_followers_read_own_or_page_manager on public.school_page_followers for select to authenticated
  using(follower_user_id=(select auth.uid()) or public.is_current_school_page_manager(school_page_id));
create policy school_events_public_read on public.school_events for select to anon,authenticated
  using(status='published' and exists(select 1 from public.school_pages p where p.id=school_page_id and p.status='active'));
create policy school_events_manager_read on public.school_events for select to authenticated
  using(public.is_current_school_page_manager(school_page_id));

revoke all on public.school_verification_applications,public.school_pages,public.school_managers,
  public.school_verification_documents,public.school_page_audit_logs,public.school_teacher_associations,
  public.school_page_followers,public.school_events from public,anon,authenticated;
grant select on public.school_verification_applications,public.school_pages,public.school_managers,
  public.school_verification_documents,public.school_page_audit_logs,public.school_teacher_associations,
  public.school_page_followers,public.school_events to authenticated;
grant select on public.school_pages,public.school_events to anon;

-- Private evidence uploads use applicant/application-scoped paths. Public read
-- is never granted; admin access follows country authorization through RLS.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('school-verification-evidence','school-verification-evidence',false,15728640,
  array['application/pdf','image/jpeg','image/png'])
on conflict(id) do update set public=false,file_size_limit=15728640,
  allowed_mime_types=array['application/pdf','image/jpeg','image/png'];
create policy school_evidence_read on storage.objects for select to authenticated
  using(bucket_id='school-verification-evidence' and exists(
    select 1 from public.school_verification_applications a
    where a.id::text=(storage.foldername(name))[2]
      and (a.applicant_user_id=(select auth.uid()) or public.can_admin_education_country(a.country_code))));
create policy school_evidence_insert on storage.objects for insert to authenticated
  with check(bucket_id='school-verification-evidence' and (storage.foldername(name))[1]=(select auth.uid())::text and exists(
    select 1 from public.school_verification_applications a where a.id::text=(storage.foldername(name))[2]
      and a.applicant_user_id=(select auth.uid()) and a.status in ('draft','information_requested')));
create policy school_evidence_delete on storage.objects for delete to authenticated
  using(bucket_id='school-verification-evidence' and (storage.foldername(name))[1]=(select auth.uid())::text and exists(
    select 1 from public.school_verification_applications a where a.id::text=(storage.foldername(name))[2]
      and a.applicant_user_id=(select auth.uid()) and a.status in ('draft','information_requested')));

create or replace function public.create_school_verification_draft(p_application jsonb)
returns uuid language plpgsql security definer set search_path='' as $$
declare v_user uuid:=auth.uid(); v_id uuid; v_school uuid; v_country text; v_name text;
begin
  if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
  if jsonb_typeof(p_application)<>'object' then raise exception 'Invalid application' using errcode='22023'; end if;
  v_country:=upper(btrim(p_application->>'country_code'));
  v_name:=btrim(p_application->>'official_school_name');
  if v_country is null or v_name is null or char_length(v_name) not between 2 and 200 then raise exception 'Country and official school name are required' using errcode='22023'; end if;
  if not exists(select 1 from public.countries c where c.country_code=v_country and c.is_enabled) then raise exception 'Unsupported country' using errcode='22023'; end if;
  if nullif(p_application->>'school_id','') is not null then
    v_school:=(p_application->>'school_id')::uuid;
    if not exists(select 1 from public.schools s where s.id=v_school and s.country_code=v_country and s.is_enabled) then raise exception 'School catalogue record is invalid' using errcode='22023'; end if;
  end if;
  insert into public.school_verification_applications(applicant_user_id,school_id,country_code,official_school_name,display_name,public_details,applicant_details)
  values(v_user,v_school,v_country,v_name,coalesce(nullif(btrim(p_application->>'display_name'),''),v_name),
    coalesce(p_application->'public_details','{}'::jsonb),coalesce(p_application->'applicant_details','{}'::jsonb)) returning id into v_id;
  return v_id;
end; $$;
revoke all on function public.create_school_verification_draft(jsonb) from public,anon;
grant execute on function public.create_school_verification_draft(jsonb) to authenticated;

create or replace function public.save_school_verification_draft(
  p_application_id uuid,p_public_details jsonb,p_applicant_details jsonb
) returns void language plpgsql security definer set search_path='' as $$
begin
  if jsonb_typeof(p_public_details)<>'object' or jsonb_typeof(p_applicant_details)<>'object' then raise exception 'Invalid application details' using errcode='22023'; end if;
  update public.school_verification_applications set public_details=p_public_details,applicant_details=p_applicant_details,updated_at=now()
  where id=p_application_id and applicant_user_id=auth.uid() and status in ('draft','information_requested');
  if not found then raise exception 'Application not found or not editable' using errcode='42501'; end if;
end; $$;
revoke all on function public.save_school_verification_draft(uuid,jsonb,jsonb) from public,anon;
grant execute on function public.save_school_verification_draft(uuid,jsonb,jsonb) to authenticated;

create or replace function public.submit_school_verification_application(p_application_id uuid)
returns void language plpgsql security definer set search_path='' as $$
declare v_app public.school_verification_applications%rowtype;
begin
  select * into v_app from public.school_verification_applications where id=p_application_id and applicant_user_id=auth.uid() for update;
  if not found then raise exception 'Application not found' using errcode='42501'; end if;
  if v_app.status not in ('draft','information_requested') then raise exception 'Application cannot be submitted in its current state' using errcode='23514'; end if;
  if char_length(coalesce(v_app.applicant_details->>'full_name',''))<3
    or char_length(coalesce(v_app.applicant_details->>'designation',''))<2
    or char_length(coalesce(v_app.applicant_details->>'relationship',''))<2
    or char_length(coalesce(v_app.applicant_details->>'contact_email',''))<5
    or char_length(coalesce(v_app.applicant_details->>'contact_phone',''))<6
    or coalesce(v_app.applicant_details->>'authority_confirmed','false')<>'true'
    or not exists(select 1 from public.school_verification_documents d where d.application_id=v_app.id) then
    raise exception 'Applicant details, authority confirmation and verification evidence are required' using errcode='23514';
  end if;
  update public.school_verification_applications set status='submitted',updated_at=now() where id=v_app.id;
end; $$;
revoke all on function public.submit_school_verification_application(uuid) from public,anon;
grant execute on function public.submit_school_verification_application(uuid) to authenticated;

create or replace function public.register_school_verification_document(
  p_application_id uuid,p_storage_path text,p_document_kind text
) returns uuid language plpgsql security definer set search_path='' as $$
declare v_user uuid:=auth.uid(); v_id uuid; v_meta jsonb;
begin
  if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
  if p_document_kind not in ('registration','authorization','identity','address','other') then raise exception 'Invalid document kind' using errcode='22023'; end if;
  if split_part(p_storage_path,'/',1)<>v_user::text or split_part(p_storage_path,'/',2)<>p_application_id::text then raise exception 'Evidence path must belong to this applicant and application' using errcode='42501'; end if;
  if not exists(select 1 from public.school_verification_applications a where a.id=p_application_id and a.applicant_user_id=v_user and a.status in ('draft','information_requested')) then raise exception 'Application is not editable' using errcode='42501'; end if;
  select metadata into v_meta from storage.objects where bucket_id='school-verification-evidence' and name=p_storage_path;
  if not found then raise exception 'Uploaded evidence was not found' using errcode='22023'; end if;
  if coalesce((v_meta->>'size')::bigint,0)>15728640 or coalesce(v_meta->>'mimetype','') not in ('application/pdf','image/jpeg','image/png') then raise exception 'Evidence file type or size is not permitted' using errcode='22023'; end if;
  insert into public.school_verification_documents(application_id,storage_path,document_kind,uploaded_by)
  values(p_application_id,p_storage_path,p_document_kind,v_user) returning id into v_id;
  return v_id;
end; $$;
revoke all on function public.register_school_verification_document(uuid,text,text) from public,anon;
grant execute on function public.register_school_verification_document(uuid,text,text) to authenticated;

create or replace function public.review_school_verification_application(
  p_application_id uuid,p_decision text,p_reason text,p_education_system_id uuid default null,
  p_initial_owner_user_id uuid default null
) returns jsonb language plpgsql security definer set search_path='' as $$
declare v_actor uuid:=auth.uid(); v_app public.school_verification_applications%rowtype; v_school_id uuid; v_page_id uuid;
begin
  if v_actor is null then raise exception 'Authentication required' using errcode='28000'; end if;
  if p_decision not in ('under_review','information_requested','approved','rejected','suspended') then raise exception 'Invalid decision' using errcode='22023'; end if;
  select * into v_app from public.school_verification_applications where id=p_application_id for update;
  if not found then raise exception 'Application not found' using errcode='22023'; end if;
  if v_actor=v_app.applicant_user_id or not public.can_admin_education_country(v_app.country_code) then raise exception 'Not authorized to review this application' using errcode='42501'; end if;
  if v_app.status not in ('submitted','under_review','information_requested') then raise exception 'Application is not reviewable' using errcode='23514'; end if;
  if p_decision in ('information_requested','rejected') and char_length(btrim(coalesce(p_reason,'')))<5 then raise exception 'A decision reason is required' using errcode='22023'; end if;
  if p_decision='approved' then
    if p_initial_owner_user_id is distinct from v_app.applicant_user_id then raise exception 'An explicitly authorized initial school owner must be selected from the applicant' using errcode='22023'; end if;
    v_school_id:=v_app.school_id;
    if v_school_id is null then
      if p_education_system_id is null or not exists(select 1 from public.education_systems e where e.id=p_education_system_id and e.country_code=v_app.country_code) then raise exception 'A matching education system is required' using errcode='22023'; end if;
      insert into public.schools(country_code,education_system_id,name) values(v_app.country_code,p_education_system_id,v_app.official_school_name) returning id into v_school_id;
    end if;
    insert into public.school_pages(school_id,application_id,display_name,description,motto,history,mission,vision,established_year,
      region,district,locality,physical_address,postal_address,official_email,official_phone,website,official_links,
      education_levels,grades,curriculum_ids,instruction_languages,school_category,ownership_category,verified_by)
    values(v_school_id,v_app.id,v_app.display_name,nullif(v_app.public_details->>'description',''),nullif(v_app.public_details->>'motto',''),
      nullif(v_app.public_details->>'history',''),nullif(v_app.public_details->>'mission',''),nullif(v_app.public_details->>'vision',''),
      nullif(v_app.public_details->>'established_year','')::integer,nullif(v_app.public_details->>'region',''),nullif(v_app.public_details->>'district',''),
      nullif(v_app.public_details->>'locality',''),nullif(v_app.public_details->>'physical_address',''),nullif(v_app.public_details->>'postal_address',''),
      nullif(v_app.public_details->>'official_email',''),nullif(v_app.public_details->>'official_phone',''),nullif(v_app.public_details->>'website',''),
      coalesce(v_app.public_details->'official_links','{}'::jsonb),coalesce(array(select jsonb_array_elements_text(v_app.public_details->'education_levels')),'{}'),
      coalesce(array(select jsonb_array_elements_text(v_app.public_details->'grades')),'{}'),
      coalesce(array(select value::uuid from jsonb_array_elements_text(v_app.public_details->'curriculum_ids') value),'{}'),
      coalesce(array(select jsonb_array_elements_text(v_app.public_details->'instruction_languages')),'{}'),
      coalesce(v_app.public_details->>'school_category','other'),coalesce(v_app.public_details->>'ownership_category','other'),v_actor)
    returning id into v_page_id;
    insert into public.school_managers(school_page_id,user_id,manager_role,granted_by) values(v_page_id,p_initial_owner_user_id,'owner',v_actor);
  end if;
  update public.school_verification_applications set status=p_decision,decision_reason=nullif(btrim(p_reason),''),reviewed_by=v_actor,
    decided_at=case when p_decision in ('approved','rejected','suspended') then now() else null end,updated_at=now() where id=v_app.id;
  insert into public.school_page_audit_logs(application_id,school_page_id,actor_user_id,action,previous_status,new_status,reason)
    values(v_app.id,v_page_id,v_actor,'verification_decision',v_app.status,p_decision,nullif(btrim(p_reason),''));
  return jsonb_build_object('application_id',v_app.id,'school_page_id',v_page_id,'status',p_decision);
end; $$;
revoke all on function public.review_school_verification_application(uuid,text,text,uuid,uuid) from public,anon;
grant execute on function public.review_school_verification_application(uuid,text,text,uuid,uuid) to authenticated;

create or replace function public.set_school_page_suspension(p_school_page_id uuid,p_suspended boolean,p_reason text)
returns void language plpgsql security definer set search_path='' as $$
declare v_actor uuid:=auth.uid(); v_page public.school_pages%rowtype; v_country text; v_old text; v_new text;
begin
  select p.* into v_page from public.school_pages p where p.id=p_school_page_id for update;
  if not found then raise exception 'School page not found' using errcode='22023'; end if;
  select s.country_code into v_country from public.schools s where s.id=v_page.school_id;
  if not found or not public.can_admin_education_country(v_country) then raise exception 'Not authorized to change school status' using errcode='42501'; end if;
  if char_length(btrim(coalesce(p_reason,'')))<5 then raise exception 'A reason is required' using errcode='22023'; end if;
  v_old:=v_page.status; v_new:=case when p_suspended then 'suspended' else 'active' end;
  update public.school_pages set status=v_new,updated_at=now() where id=p_school_page_id;
  insert into public.school_page_audit_logs(school_page_id,actor_user_id,action,previous_status,new_status,reason)
  values(p_school_page_id,v_actor,case when p_suspended then 'suspend_page' else 'reinstate_page' end,v_old,v_new,btrim(p_reason));
end; $$;
revoke all on function public.set_school_page_suspension(uuid,boolean,text) from public,anon;
grant execute on function public.set_school_page_suspension(uuid,boolean,text) to authenticated;

create or replace function public.set_school_page_manager(
  p_school_page_id uuid,p_target_user_id uuid,p_manager_role text,p_grant boolean
) returns void language plpgsql security definer set search_path='' as $$
declare v_actor uuid:=auth.uid(); v_actor_role text; v_school_id uuid;
begin
  select school_id into v_school_id from public.school_pages where id=p_school_page_id and status='active';
  if v_school_id is null then raise exception 'Active school page not found' using errcode='22023'; end if;
  select manager_role into v_actor_role from public.school_managers where school_page_id=p_school_page_id and user_id=v_actor and revoked_at is null;
  if v_actor_role is null then raise exception 'School manager permission required' using errcode='42501'; end if;
  if p_manager_role not in ('administrator','communications_manager') then raise exception 'Owner role cannot be assigned through manager invitations' using errcode='22023'; end if;
  if v_actor_role<>'owner' and (v_actor_role<>'administrator' or p_manager_role<>'communications_manager') then raise exception 'Insufficient manager permissions' using errcode='42501'; end if;
  if p_target_user_id=v_actor and p_grant then raise exception 'Managers cannot grant permissions to themselves' using errcode='42501'; end if;
  if p_grant then
    if exists(select 1 from public.school_managers m where m.school_page_id=p_school_page_id and m.user_id=p_target_user_id and m.manager_role='owner' and m.revoked_at is null) then raise exception 'Ownership cannot be changed through manager invitations' using errcode='42501'; end if;
    insert into public.school_managers(school_page_id,user_id,manager_role,granted_by)
    values(p_school_page_id,p_target_user_id,p_manager_role,v_actor)
    on conflict(school_page_id,user_id) do update set manager_role=excluded.manager_role,granted_by=v_actor,granted_at=now(),revoked_at=null;
  else
    update public.school_managers set revoked_at=now() where school_page_id=p_school_page_id and user_id=p_target_user_id and revoked_at is null and manager_role=p_manager_role;
    if not found then raise exception 'Active manager record not found' using errcode='22023'; end if;
  end if;
  insert into public.school_page_audit_logs(school_page_id,actor_user_id,action,details)
  values(p_school_page_id,v_actor,case when p_grant then 'manager_granted' else 'manager_revoked' end,
    jsonb_build_object('target_user_id',p_target_user_id,'manager_role',p_manager_role));
end; $$;
revoke all on function public.set_school_page_manager(uuid,uuid,text,boolean) from public,anon;
grant execute on function public.set_school_page_manager(uuid,uuid,text,boolean) to authenticated;

create or replace function public.request_school_teacher_association(p_school_id uuid)
returns uuid language plpgsql security definer set search_path='' as $$
declare v_teacher public.teacher_profiles%rowtype; v_id uuid;
begin
  select * into v_teacher from public.teacher_profiles where user_id=auth.uid() and verification_status='verified';
  if not found then raise exception 'Verified teacher account required' using errcode='42501'; end if;
  if not exists(select 1 from public.school_pages p join public.schools s on s.id=p.school_id where s.id=p_school_id and s.country_code=v_teacher.country_code and p.status='active') then raise exception 'Active school page in the teacher country required' using errcode='22023'; end if;
  insert into public.school_teacher_associations(school_id,teacher_user_id,requested_by)
  values(p_school_id,auth.uid(),auth.uid()) returning id into v_id;
  return v_id;
end; $$;
revoke all on function public.request_school_teacher_association(uuid) from public,anon;
grant execute on function public.request_school_teacher_association(uuid) to authenticated;

create or replace function public.review_school_teacher_association(p_association_id uuid,p_approve boolean,p_reason text default null)
returns void language plpgsql security definer set search_path='' as $$
declare v_actor uuid:=auth.uid(); v_assoc public.school_teacher_associations%rowtype; v_school public.schools%rowtype; v_role text;
begin
  select * into v_assoc from public.school_teacher_associations where id=p_association_id for update;
  if not found then raise exception 'Association request not found' using errcode='22023'; end if;
  select m.manager_role into v_role from public.school_pages p join public.school_managers m on m.school_page_id=p.id
    where p.school_id=v_assoc.school_id and p.status='active' and m.user_id=v_actor and m.revoked_at is null;
  if v_role is null or v_assoc.status<>'pending' then raise exception 'Not authorized or request is not pending' using errcode='42501'; end if;
  select * into v_school from public.schools where id=v_assoc.school_id;
  if p_approve then
    update public.teacher_profiles set school_id=v_school.id,education_system_id=v_school.education_system_id,updated_at=now()
      where user_id=v_assoc.teacher_user_id and country_code=v_school.country_code and verification_status='verified';
    if not found then raise exception 'Teacher and school academic scopes do not match' using errcode='23514'; end if;
  end if;
  update public.school_teacher_associations set status=case when p_approve then 'active' else 'rejected' end,
    decided_by=v_actor,decision_reason=nullif(btrim(p_reason),''),decided_at=now(),updated_at=now() where id=v_assoc.id;
  insert into public.school_page_audit_logs(school_page_id,actor_user_id,action,previous_status,new_status,reason,details)
    select p.id,v_actor,'teacher_association_decision',v_assoc.status,case when p_approve then 'active' else 'rejected' end,p_reason,jsonb_build_object('teacher_user_id',v_assoc.teacher_user_id)
      from public.school_pages p where p.school_id=v_assoc.school_id;
end; $$;
revoke all on function public.review_school_teacher_association(uuid,boolean,text) from public,anon;
grant execute on function public.review_school_teacher_association(uuid,boolean,text) to authenticated;

create or replace function public.toggle_school_page_follow(p_school_page_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_user uuid:=auth.uid(); v_exists boolean;
begin
  if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
  if not (public.can_parent_use_social(v_user) or exists(select 1 from public.teacher_profiles t where t.user_id=v_user and t.verification_status not in ('suspended'))) then raise exception 'Parent or active teacher account required' using errcode='42501'; end if;
  if not exists(select 1 from public.school_pages p where p.id=p_school_page_id and p.status='active') then raise exception 'School page not found' using errcode='22023'; end if;
  select exists(select 1 from public.school_page_followers f where f.school_page_id=p_school_page_id and f.follower_user_id=v_user) into v_exists;
  if v_exists then delete from public.school_page_followers where school_page_id=p_school_page_id and follower_user_id=v_user; return jsonb_build_object('action','unfollowed'); end if;
  insert into public.school_page_followers(school_page_id,follower_user_id) values(p_school_page_id,v_user);
  return jsonb_build_object('action','followed');
end; $$;
revoke all on function public.toggle_school_page_follow(uuid) from public,anon;
grant execute on function public.toggle_school_page_follow(uuid) to authenticated;

create or replace function public.get_parent_social_school_pages(p_limit integer default 50)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare v_parent uuid:=auth.uid(); v_pages jsonb;
begin
  if not public.can_parent_use_social(v_parent) then raise exception 'Parent account required' using errcode='42501'; end if;
  select coalesce(jsonb_agg(to_jsonb(page) order by page.country_name,page.display_name),'[]'::jsonb) into v_pages
  from (select p.id,p.display_name,p.description,s.country_code,c.display_name country_name,s.name official_school_name,
    p.education_levels,p.grades,p.school_category,(select count(*)::integer from public.school_page_followers f where f.school_page_id=p.id) followers_count,
    exists(select 1 from public.school_page_followers f where f.school_page_id=p.id and f.follower_user_id=v_parent) viewer_is_following
    from public.school_pages p join public.schools s on s.id=p.school_id join public.countries c on c.country_code=s.country_code
    where p.status='active' and s.is_enabled and c.is_enabled order by c.display_name,p.display_name
    limit greatest(1,least(coalesce(p_limit,50),100))) page;
  return v_pages;
end; $$;
revoke all on function public.get_parent_social_school_pages(integer) from public,anon;
grant execute on function public.get_parent_social_school_pages(integer) to authenticated;

create or replace function public.search_school_pages(
  p_search text default null,p_country_code text default null,p_region text default null,
  p_district text default null,p_education_level text default null,p_curriculum_id uuid default null,
  p_school_category text default null,p_page integer default 0,p_page_size integer default 20
) returns table(
  id uuid,school_id uuid,display_name text,description text,country_code text,country_name text,
  region text,district text,locality text,school_category text,education_levels text[],grades text[],
  followers_count bigint,total_count bigint
) language sql stable security definer set search_path='' as $$
  with filtered as (
    select p.id,p.school_id,p.display_name,p.description,s.country_code,c.display_name country_name,
      p.region,p.district,p.locality,p.school_category,p.education_levels,p.grades,
      (select count(*) from public.school_page_followers f where f.school_page_id=p.id) followers_count
    from public.school_pages p join public.schools s on s.id=p.school_id
    join public.countries c on c.country_code=s.country_code
    where p.status='active' and s.is_enabled and c.is_enabled
      and (nullif(btrim(coalesce(p_search,'')),'') is null or p.display_name ilike '%'||btrim(p_search)||'%' or s.name ilike '%'||btrim(p_search)||'%')
      and (p_country_code is null or s.country_code=upper(p_country_code))
      and (nullif(btrim(coalesce(p_region,'')),'') is null or p.region ilike '%'||btrim(p_region)||'%')
      and (nullif(btrim(coalesce(p_district,'')),'') is null or p.district ilike '%'||btrim(p_district)||'%')
      and (nullif(btrim(coalesce(p_education_level,'')),'') is null or p_education_level=any(p.education_levels))
      and (p_curriculum_id is null or p_curriculum_id=any(p.curriculum_ids))
      and (nullif(btrim(coalesce(p_school_category,'')),'') is null or p.school_category=p_school_category)
  )
  select f.id,f.school_id,f.display_name,f.description,f.country_code,f.country_name,f.region,f.district,f.locality,
    f.school_category,f.education_levels,f.grades,f.followers_count,count(*) over()::bigint
  from filtered f order by f.country_name,f.display_name
  limit greatest(1,least(coalesce(p_page_size,20),50)) offset greatest(coalesce(p_page,0),0)*greatest(1,least(coalesce(p_page_size,20),50))
$$;
revoke all on function public.search_school_pages(text,text,text,text,text,uuid,text,integer,integer) from public;
grant execute on function public.search_school_pages(text,text,text,text,text,uuid,text,integer,integer) to anon,authenticated;

create or replace function public.get_school_page_public_profile(p_school_page_id uuid)
returns jsonb language sql stable security definer set search_path='' as $$
  select jsonb_build_object('id',p.id,'school_id',p.school_id,'display_name',p.display_name,
    'description',p.description,'motto',p.motto,'history',p.history,'mission',p.mission,'vision',p.vision,
    'established_year',p.established_year,'region',p.region,'district',p.district,'locality',p.locality,
    'physical_address',p.physical_address,'official_email',p.official_email,'official_phone',p.official_phone,
    'website',p.website,'official_links',p.official_links,'education_levels',p.education_levels,'grades',p.grades,
    'curriculum_ids',p.curriculum_ids,'instruction_languages',p.instruction_languages,'school_category',p.school_category,
    'ownership_category',p.ownership_category,'country_code',s.country_code,'country_name',c.display_name,
    'official_school_name',s.name,'followers_count',(select count(*) from public.school_page_followers f where f.school_page_id=p.id),
    'viewer_is_following',exists(select 1 from public.school_page_followers f where f.school_page_id=p.id and f.follower_user_id=auth.uid()),
    'verified_at',p.verified_at)
  from public.school_pages p join public.schools s on s.id=p.school_id join public.countries c on c.country_code=s.country_code
  where p.id=p_school_page_id and p.status='active' and s.is_enabled and c.is_enabled
$$;
revoke all on function public.get_school_page_public_profile(uuid) from public;
grant execute on function public.get_school_page_public_profile(uuid) to anon,authenticated;

commit;
