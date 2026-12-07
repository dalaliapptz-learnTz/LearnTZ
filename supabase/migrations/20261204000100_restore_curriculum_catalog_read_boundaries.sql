begin;

-- Migration 20261116000100 made curriculum sources and versions publicly readable.
-- Restore source provenance restrictions while keeping published versions public.

drop policy if exists "Anyone can read curriculum sources" on public.curriculum_sources;
drop policy if exists "Curriculum staff can read source provenance" on public.curriculum_sources;

revoke select on public.curriculum_sources from anon;
grant select on public.curriculum_sources to authenticated;

create policy "Curriculum staff can read source provenance"
  on public.curriculum_sources for select to authenticated
  using (exists (
    select 1
    from public.curriculum_authorities authority
    where authority.id = curriculum_sources.authority_id
      and public.has_curriculum_role(
        authority.country_code,
        array[
          'curriculum_editor', 'curriculum_reviewer',
          'curriculum_approver', 'curriculum_admin', 'country_admin'
        ]
      )
  ));

drop policy if exists "Anyone can read curriculum versions" on public.curriculum_versions;
drop policy if exists "Published versions and curriculum staff can read versions"
  on public.curriculum_versions;

create policy "Published versions and curriculum staff can read versions"
  on public.curriculum_versions for select to anon, authenticated
  using (
    curriculum_versions.status = 'published'
    or (
      auth.uid() is not null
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
    )
  );

commit;
