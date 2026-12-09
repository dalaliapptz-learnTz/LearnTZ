-- ============================================================================
-- Migration: 20261209000800_activate_annual_progression_schedule.sql
-- Purpose: Activate the guarded daily scheduler registered directionally by
--          migration 20261209000600.
--
-- Safety boundary:
--   * This migration installs pg_cron and registers exactly one daily job.
--   * It does NOT create or enable any country progression policy.
--   * It does NOT invoke run_annual_progression or progress_learner_for_year.
--   * run_annual_progression independently requires an enabled country policy,
--     an enabled academic calendar, and a due transition date before it can
--     select a learner.
-- ============================================================================

create extension if not exists pg_cron;

do $schedule$
declare
  v_existing_jobid bigint;
begin
  select jobid
    into v_existing_jobid
    from cron.job
   where jobname = 'annual-learner-progression-daily'
   limit 1;

  if v_existing_jobid is not null then
    perform cron.alter_job(
      job_id := v_existing_jobid,
      schedule := '15 2 * * *',
      command := $$select public.run_annual_progression(current_date, 500);$$
    );
  else
    perform cron.schedule(
      'annual-learner-progression-daily',
      '15 2 * * *',
      $$select public.run_annual_progression(current_date, 500);$$
    );
  end if;
end;
$schedule$;

comment on extension pg_cron is
  'Installed by migration 20261209000800 to run the annual learner progression scheduler. Country policies remain separately controlled.';
