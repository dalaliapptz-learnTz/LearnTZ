-- Read-only production verification for migration
-- 20261209000800_activate_annual_progression_schedule.sql.
-- This script never invokes progression execution.

select
  'pg_cron_extension' as check_name,
  case when exists (
    select 1 from pg_extension where extname = 'pg_cron'
  ) then 'INSTALLED:' || (
    select extversion from pg_extension where extname = 'pg_cron'
  ) else 'MISSING' end as result
union all
select
  'daily_job',
  case
    when not exists (
      select 1 from pg_namespace where nspname = 'cron'
    ) then 'MISSING_SCHEMA'
    when not exists (
      select 1
        from pg_catalog.pg_tables
       where schemaname = 'cron'
         and tablename = 'job'
    ) then 'MISSING_SCHEMA'
    else coalesce(
      (
        select jobname || '|' || schedule || '|' || command || '|active=' || active::text
          from cron.job
         where jobname = 'annual-learner-progression-daily'
         limit 1
      ),
      'MISSING_JOB'
    )
  end
union all
select
  'country_policies',
  (select count(*)::text from public.country_progression_policies)
    || ' total; '
    || (select count(*)::text from public.country_progression_policies where is_enabled)
    || ' enabled'
union all
select
  'enrolments',
  (select count(*)::text from public.learner_enrolments)
    || ' total; '
    || (select count(*)::text from public.learner_enrolments where status = 'active')
    || ' active'
union all
select
  'active_learners',
  (select count(*)::text from public.learners where status = 'active')
union all
select
  'progression_jobs',
  (select count(*)::text from public.progression_jobs)
union all
select
  'progression_events',
  (select count(*)::text from public.progression_events)
union all
select
  'parent_notifications',
  (select count(*)::text from public.parent_progression_notifications);
