-- ============================================================================
-- LearnTZ Learner Profile: Stars & Badges Visibility
-- Migration: 20261208000100_learner_profile_achievements_visibility.sql
--
-- The learner profile is a personal achievement showcase, not an achievement
-- catalogue: only earned and in-progress achievements are surfaced there
-- (see ProfileAchievementsView in the Flutter client). This migration hardens
-- the supporting data access without introducing a duplicate achievement
-- system:
--
--   1. Covering index for the per-learner (`learner_id`, `badge_key`) lookup
--      performed by `get_learner_gamification_overview` on every profile load.
--   2. Tighten `public.learner_badges` RLS from `using (true)` to
--      authorized-parent / super-admin only, so one family can never read
--      another learner's earned badges through the table.
--
-- No schema duplication, no new achievement table, and no change to the
-- awarding engine (`_gamification_evaluate_badges`). The RPC already derives
-- `earned` / `in_progress` / `locked` statuses from `learner_badges` +
-- verified progress counts, and the client filters to earned/in-progress.
-- ============================================================================

begin;

-- 1. Covering index for per-learner badge joins
create index if not exists learner_badges_learner_key_idx
  on public.learner_badges (learner_id, badge_key);

-- 2. Learner-specific RLS on earned badges (was: any authenticated reader)
drop policy if exists "Authenticated users can read learner badges"
  on public.learner_badges;

drop policy if exists "Parents and admins read learner badges"
  on public.learner_badges;

create policy "Parents and admins read learner badges"
  on public.learner_badges for select to authenticated
  using (
    public.is_authorized_learner_parent(learner_id)
    or public.has_role('super_admin')
  );

commit;
