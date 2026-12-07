begin;

drop policy if exists "Published versions and curriculum staff can read versions"
  on public.curriculum_versions;

create policy "Anyone can read published curriculum versions"
  on public.curriculum_versions for select to anon, authenticated
  using (status = 'published');

create policy "Curriculum staff can read unpublished curriculum versions"
  on public.curriculum_versions for select to authenticated
  using (
    status <> 'published'
    and auth.uid() is not null
    and exists (
      select 1
      from public.curricula curriculum
      where curriculum.id = curriculum_versions.curriculum_id
        and public.has_curriculum_role(
          curriculum.country_code,
          array[
            'curriculum_editor', 'curriculum_reviewer',
            'curriculum_approver', 'curriculum_admin', 'country_admin'
          ]
        )
    )
  );

commit;
