-- ============================================================================
-- Migration: 20261209000700_learner_progression_dashboards_and_admin_analytics.sql
-- Description: Single source of truth for learner progression.
--   - get_parent_dashboard_overview: genuine topic-mastery % (same weighted
--     formula as get_learner_learning_summary), real gamification streak,
--     XP/badge counts, per-subject topic mastery, recent activity, and
--     improvement areas. Active parent/guardian links only, country-aware.
--   - get_learner_dashboard_data: same genuine streak (no greatest(1,...))
--     plus XP / earned badge count. Embedded summary is already genuine.
--   - get_admin_progression_analytics: secured progression, engagement,
--     completion, mastery-distribution and at-risk analytics, country-scoped.
-- No subscription entitlement logic is changed.
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- 1. get_parent_dashboard_overview (replacement)
-- ----------------------------------------------------------------------------
create or replace function public.get_parent_dashboard_overview()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_learners_overview jsonb := '[]'::jsonb;
begin
  if v_user_id is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'learner_id', l.id,
        'first_name', l.first_name,
        'last_name', l.last_name,
        'full_name', btrim(l.first_name || ' ' || coalesce(l.middle_name || ' ', '') || l.last_name),
        'country_code', l.country_code,
        'status', l.status,
        'grade_name', coalesce(g.name, 'N/A'),
        'level_name', coalesce(lvl.name, 'N/A'),
        'curriculum_name', coalesce(c.name, 'N/A'),
        'system_name', coalesce(s.name, 'N/A'),
        'school_name', coalesce(sch.name, 'Independent Learner'),
        'middle_name', l.middle_name,
        'education_system_id', l.education_system_id,
        'curriculum_id', l.curriculum_id,
        'education_level_id', l.education_level_id,
        'grade_id', l.grade_id,
        'school_id', l.school_id,
        'total_lessons', coalesce(metrics.total_lessons, 0),
        'completed_lessons', coalesce(metrics.completed_lessons, 0),
        'in_progress_lessons', coalesce(metrics.in_progress_lessons, 0),
        'average_quiz_score_percent', coalesce(metrics.avg_quiz_score, 0),
        'mastery_percent', coalesce(metrics.mastery_pct, 0),
        'readiness_index', coalesce(metrics.mastery_pct, 0),
        'overall_accuracy_rate', coalesce(metrics.overall_accuracy, 0),
        'total_topics', coalesce(metrics.total_topics, 0),
        'mastered_topics', coalesce(metrics.mastered_topics, 0),
        'proficient_topics', coalesce(metrics.proficient_topics, 0),
        'in_progress_topics', coalesce(metrics.in_progress_topics, 0),
        'streak_days', coalesce(metrics.streak_days, 0),
        'xp', coalesce(metrics.xp, 0),
        'badge_count', coalesce(metrics.badge_count, 0),
        'last_accessed_at', metrics.last_activity,
        'last_lesson_accessed', metrics.last_lesson,
        'subjects_overview', coalesce(metrics.subjects_arr, '[]'::jsonb),
        'recent_activity', coalesce(metrics.recent_activity, '[]'::jsonb),
        'improvement_areas', coalesce(metrics.improvement_areas, '[]'::jsonb)
      ) order by l.created_at
    ),
    '[]'::jsonb
  )
  into v_learners_overview
  from public.learners l
  join public.parent_learners pl
    on pl.learner_id = l.id
   and pl.parent_user_id = v_user_id
   and pl.relationship_status = 'active'
  join public.account_status account_state
    on account_state.user_id = v_user_id
   and account_state.status = 'active'
  left join public.education_grades g on g.id = l.grade_id
  left join public.education_levels lvl on lvl.id = l.education_level_id
  left join public.curricula c on c.id = l.curriculum_id
  left join public.education_systems s on s.id = l.education_system_id
  left join public.schools sch on sch.id = l.school_id
  left join lateral (
    select
      lp_agg.total_lessons,
      lp_agg.completed_lessons,
      lp_agg.in_progress_lessons,
      lp_agg.avg_quiz_score,
      lp_agg.last_activity,
      tm_agg.total_topics,
      tm_agg.mastered_topics,
      tm_agg.proficient_topics,
      tm_agg.in_progress_topics,
      tm_agg.overall_accuracy,
      case when coalesce(tm_agg.total_topics, 0) > 0 then
        least(100, greatest(0, round((
          coalesce(tm_agg.mastered_topics, 0)::numeric
          + coalesce(tm_agg.proficient_topics, 0) * 0.7
          + coalesce(tm_agg.in_progress_topics, 0) * 0.3
        ) / tm_agg.total_topics * 100)::integer))
      else 0 end as mastery_pct,
      coalesce(gp.current_streak, 0) as streak_days,
      coalesce(gp.total_xp, 0) as xp,
      (select count(*)::int from public.learner_badges lb where lb.learner_id = l.id) as badge_count,
      lp_agg.last_lesson,
      lp_agg.subjects_arr,
      lp_agg.recent_activity,
      lp_agg.improvement_areas
    from (
      select
        count(distinct case when les.id is not null then les.id end)::int as total_lessons,
        count(distinct case when lp.status = 'completed' then les.id end)::int as completed_lessons,
        count(distinct case when lp.status = 'in_progress' then les.id end)::int as in_progress_lessons,
        round(coalesce(avg(lp.best_quiz_score_percent), 0))::int as avg_quiz_score,
        max(lp.last_accessed_at) as last_activity,
        (
          select jsonb_build_object(
            'lesson_id', les_sub.id,
            'lesson_title', les_sub.title,
            'subject_name', subj_sub.name,
            'topic_title', top_sub.title,
            'reading_progress_percent', lp_sub.reading_progress_percent,
            'is_completed', (lp_sub.status = 'completed'),
            'last_accessed_at', lp_sub.last_accessed_at
          )
          from public.learner_progress lp_sub
          join public.lessons les_sub on les_sub.id = lp_sub.lesson_id
          join public.topics top_sub on top_sub.id = les_sub.topic_id
          join public.subjects subj_sub on subj_sub.id = top_sub.subject_id
          where lp_sub.learner_id = l.id
            and subj_sub.country_code = l.country_code
            and subj_sub.curriculum_id = l.curriculum_id
          order by lp_sub.last_accessed_at desc
          limit 1
        ) as last_lesson,

        (
          select coalesce(
            jsonb_agg(
              jsonb_build_object(
                'subject_id', subj_agg.id,
                'subject_name', subj_agg.name,
                'total_lessons', subj_agg.tot_lessons,
                'completed_lessons', subj_agg.comp_lessons,
                'average_quiz_score', subj_agg.avg_score,
                'total_topics', subj_agg.tot_topics,
                'mastered_topics', subj_agg.mast_topics,
                'proficient_topics', subj_agg.prof_topics,
                'in_progress_topics', subj_agg.prog_topics,
                'mastery_percent', subj_agg.mastery_pct,
                'status', subj_agg.status_label
              ) order by subj_agg.subj_order
            ),
            '[]'::jsonb
          )
          from (
            select
              sb.id,
              sb.name,
              sb.display_order as subj_order,
              count(distinct ls.id)::int as tot_lessons,
              count(distinct case when prg.status = 'completed' then ls.id end)::int as comp_lessons,
              round(coalesce(avg(prg.best_quiz_score_percent), 0))::int as avg_score,
              count(distinct tp.id)::int as tot_topics,
              count(distinct case when m.mastery_status = 'mastered' then tp.id end)::int as mast_topics,
              count(distinct case when m.mastery_status = 'proficient' then tp.id end)::int as prof_topics,
              count(distinct case when m.mastery_status = 'in_progress' then tp.id end)::int as prog_topics,
              case when count(distinct tp.id) = 0 then 0 else least(100, greatest(0, round((
                count(distinct case when m.mastery_status = 'mastered' then tp.id end)::numeric
                + count(distinct case when m.mastery_status = 'proficient' then tp.id end) * 0.7
                + count(distinct case when m.mastery_status = 'in_progress' then tp.id end) * 0.3
              ) / count(distinct tp.id) * 100)::integer)) end as mastery_pct,
              case
                when count(distinct case when m.mastery_status = 'mastered' then tp.id end) > 0
                  and round(coalesce(avg(prg.best_quiz_score_percent), 0)) >= 80 then 'excelling'
                when (round(coalesce(avg(prg.best_quiz_score_percent), 0)) < 60
                       and count(distinct case when prg.status = 'completed' then ls.id end) > 0)
                  or (count(distinct tp.id) > 0
                       and count(distinct case when m.mastery_status = 'mastered' then tp.id end) = 0
                       and count(distinct case when prg.status = 'completed' then ls.id end) > 0)
                  then 'needs_practice'
                else 'on_track'
              end as status_label
            from public.subjects sb
            join public.topics tp on tp.subject_id = sb.id and tp.is_published
            join public.lessons ls on ls.topic_id = tp.id and ls.is_published and ls.status = 'published'
            left join public.learner_progress prg on prg.lesson_id = ls.id and prg.learner_id = l.id
            left join public.learner_topic_mastery m on m.topic_id = tp.id and m.learner_id = l.id
            where sb.is_published
              and sb.country_code = l.country_code
              and sb.curriculum_id = l.curriculum_id
              and sb.education_level_id = l.education_level_id
              and (sb.grade_id is null or sb.grade_id = l.grade_id)
            group by sb.id, sb.name, sb.display_order
          ) subj_agg
        ) as subjects_arr,

        (
          select coalesce(jsonb_agg(hist_obj order by hist_obj ->> 'activity_at' desc), '[]'::jsonb)
          from (
            select jsonb_build_object(
              'lesson_id', les_h.id,
              'lesson_title', les_h.title,
              'subject_name', subj_h.name,
              'status', lp_h.status,
              'reading_progress_percent', lp_h.reading_progress_percent,
              'best_quiz_score_percent', lp_h.best_quiz_score_percent,
              'activity_at', lp_h.last_accessed_at
            ) as hist_obj
            from public.learner_progress lp_h
            join public.lessons les_h on les_h.id = lp_h.lesson_id
            join public.topics top_h on top_h.id = les_h.topic_id
            join public.subjects subj_h on subj_h.id = top_h.subject_id
            where lp_h.learner_id = l.id
              and subj_h.country_code = l.country_code
              and subj_h.curriculum_id = l.curriculum_id
            order by lp_h.last_accessed_at desc
            limit 10
          ) recent_hist
        ) as recent_activity,
        (
          select coalesce(jsonb_agg(imp_obj order by (imp_obj ->> 'accuracy_rate')::numeric asc), '[]'::jsonb)
          from (
            select jsonb_build_object(
              'topic_id', tp_i.id,
              'topic_title', tp_i.title,
              'subject_id', sb_i.id,
              'subject_name', sb_i.name,
              'accuracy_rate', coalesce(m_i.accuracy_rate, 0),
              'mastery_status', coalesce(m_i.mastery_status, 'not_started'),
              'quizzes_attempted', coalesce(m_i.quizzes_attempted, 0)
            ) as imp_obj
            from public.topics tp_i
            join public.subjects sb_i on sb_i.id = tp_i.subject_id
            left join public.learner_topic_mastery m_i
              on m_i.topic_id = tp_i.id and m_i.learner_id = l.id
            where tp_i.is_published and sb_i.is_published
              and sb_i.country_code = l.country_code
              and sb_i.curriculum_id = l.curriculum_id
              and sb_i.education_level_id = l.education_level_id
              and (sb_i.grade_id is null or sb_i.grade_id = l.grade_id)
              and (m_i.mastery_status is null or m_i.mastery_status <> 'mastered')
            order by coalesce(m_i.accuracy_rate, 0) asc, tp_i.display_order asc
            limit 5
          ) improvements
        ) as improvement_areas
      from public.subjects sub
      join public.topics top on top.subject_id = sub.id and top.is_published
      join public.lessons les on les.topic_id = top.id and les.is_published and les.status = 'published'
      left join public.learner_progress lp on lp.lesson_id = les.id and lp.learner_id = l.id
      where sub.is_published
        and sub.country_code = l.country_code
        and sub.curriculum_id = l.curriculum_id
        and sub.education_level_id = l.education_level_id
        and (sub.grade_id is null or sub.grade_id = l.grade_id)
    ) lp_agg
    cross join lateral (
      select
        count(tp.id)::int as total_topics,
        count(*) filter (where m.mastery_status = 'mastered')::int as mastered_topics,
        count(*) filter (where m.mastery_status = 'proficient')::int as proficient_topics,
        count(*) filter (where m.mastery_status = 'in_progress')::int as in_progress_topics,
        round(coalesce(avg(m.accuracy_rate), 0), 2) as overall_accuracy
      from public.topics tp
      join public.subjects sb on sb.id = tp.subject_id
      left join public.learner_topic_mastery m
        on m.topic_id = tp.id and m.learner_id = l.id
      where tp.is_published and sb.is_published
        and sb.country_code = l.country_code
        and sb.curriculum_id = l.curriculum_id
        and sb.education_level_id = l.education_level_id
        and (sb.grade_id is null or sb.grade_id = l.grade_id)
    ) tm_agg
    left join public.learner_gamification_profiles gp on gp.learner_id = l.id
  ) metrics on true;

  return v_learners_overview;
end;
$$;

revoke all on function public.get_parent_dashboard_overview() from public, anon;
grant execute on function public.get_parent_dashboard_overview() to authenticated;

-- ----------------------------------------------------------------------------
-- 2. get_learner_dashboard_data (replacement: genuine streak, XP, badges)
-- ----------------------------------------------------------------------------
create or replace function public.get_learner_dashboard_data(p_learner_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_result jsonb;
begin
  if auth.uid() is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;

  if not public.is_authorized_learner_access(p_learner_id) then
    raise exception 'Authorized parent access is required for this learner' using errcode = '42501';
  end if;

  select jsonb_build_object(
    'learner_id', l.id,
    'first_name', l.first_name,
    'last_name', l.last_name,
    'full_name', btrim(l.first_name || ' ' || coalesce(l.middle_name || ' ', '') || l.last_name),
    'avatar_preset', l.avatar_preset,
    'learner_code', l.learner_code,
    'country_code', l.country_code,
    'status', l.status,
    'grade_name', coalesce(grade.name, 'Grade'),
    'system_name', coalesce(s.name, 'National System'),
    'curriculum_name', coalesce(c.name, 'Curriculum'),
    'school_name', coalesce(sch.name, 'Independent Learner'),
    'system_code', coalesce(s.name, ''),
    'curriculum_code', coalesce(c.name, ''),
    'level_code', coalesce(lvl.name, ''),
    'grade_code', coalesce(grade.name, ''),
    'product_name', '',
    'currency_code', '',
    'streak_days', coalesce(gp.current_streak, 0),
    'daily_target_lessons', 1,
    'today_completed_lessons', coalesce((select count(*)::int from public.learner_progress lp_today where lp_today.learner_id = l.id and lp_today.completed_at >= current_date), 0),
    'daily_target_minutes', 20,
    'academic_calendar', public.get_active_academic_calendar(l.country_code, l.education_system_id, current_date),
    'resume_lesson', (
      select jsonb_build_object(
        'lesson_id', les.id, 'lesson_title', les.title, 'subject_name', s.name,
        'topic_title', t.title, 'reading_progress_percent', lp.reading_progress_percent,
        'is_completed', (lp.status = 'completed'), 'last_accessed_at', lp.last_accessed_at
      )
      from public.learner_progress lp
      join public.lessons les on les.id = lp.lesson_id
      join public.topics t on t.id = les.topic_id
      join public.subjects s on s.id = t.subject_id
      where lp.learner_id = l.id
      order by (lp.status != 'completed') desc, lp.last_accessed_at desc
      limit 1
    ),
    'xp', coalesce(gp.total_xp, 0),
    'badge_count',
      (select count(*)::int from public.learner_badges b where b.learner_id = l.id),
    'summary', public.get_learner_learning_summary(l.id),
    'subjects_overview', coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'subject_id', subj_agg.id,
          'subject_name', subj_agg.name,
          'completed_lessons', subj_agg.comp_lessons,
          'total_lessons', subj_agg.tot_lessons,
          'mastery_percent', subj_agg.mastery_pct,
          'mastered_topics', subj_agg.mast_topics,
          'total_topics', subj_agg.tot_topics
        ) order by subj_agg.subj_order
      )
      from (
        select
          sb.id,
          sb.name,
          sb.display_order as subj_order,
          count(distinct case when prg.status = 'completed' then ls.id end)::int as comp_lessons,
          count(distinct ls.id)::int as tot_lessons,
          count(distinct tp.id)::int as tot_topics,
          count(distinct case when m.mastery_status = 'mastered' then tp.id end)::int as mast_topics,
          case when count(distinct tp.id) = 0 then 0 else least(100, greatest(0, round((
            count(distinct case when m.mastery_status = 'mastered' then tp.id end)::numeric
            + count(distinct case when m.mastery_status = 'proficient' then tp.id end) * 0.7
            + count(distinct case when m.mastery_status = 'in_progress' then tp.id end) * 0.3
          ) / count(distinct tp.id) * 100)::integer)) end as mastery_pct
        from public.subjects sb
        join public.topics tp on tp.subject_id = sb.id and tp.is_published
        join public.lessons ls on ls.topic_id = tp.id and ls.is_published and ls.status = 'published'
        left join public.learner_progress prg on prg.lesson_id = ls.id and prg.learner_id = l.id
        left join public.learner_topic_mastery m on m.topic_id = tp.id and m.learner_id = l.id
        where sb.is_published
          and sb.country_code = l.country_code
          and sb.curriculum_id = l.curriculum_id
          and sb.education_level_id = l.education_level_id
          and (sb.grade_id is null or sb.grade_id = l.grade_id)
        group by sb.id, sb.name, sb.display_order
      ) subj_agg
    ), '[]'::jsonb)
  )
  into v_result
  from public.learners l
  left join public.education_systems s on s.id = l.education_system_id
  left join public.curricula c on c.id = l.curriculum_id
  left join public.education_levels lvl on lvl.id = l.education_level_id
  left join public.education_grades grade on grade.id = l.grade_id
  left join public.schools sch on sch.id = l.school_id
  left join public.learner_gamification_profiles gp on gp.learner_id = l.id
  where l.id = p_learner_id;

  if v_result is null then
    raise exception 'Learner not found' using errcode = 'P0002';
  end if;

  return v_result;
end;
$$;

revoke all on function public.get_learner_dashboard_data(uuid) from public, anon;
grant execute on function public.get_learner_dashboard_data(uuid) to authenticated;

-- ----------------------------------------------------------------------------
-- 3. get_admin_progression_analytics (new, secured, country-scoped)
--    Country filter: null = all countries the caller may administer.
--    Super admin (global) may pass any country or null; country admins are
--    restricted to their own country (other/null requests are clamped/denied
--    via effective country = caller's country when they hold a scoped role).
--    Callers must hold ANALYTICS_ADMIN role, analytics:view permission, or
--    can_admin_education_country(effective country).
--    Aggregates use is_demo = false where present. Single source of truth:
--    topic mastery from learner_topic_mastery; activity/streak from
--    learner_daily_activity + learner_gamification_profiles.
-- ----------------------------------------------------------------------------
create or replace function public.get_admin_progression_analytics(p_country_code text default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_country text := nullif(btrim(coalesce(p_country_code, '')), '');
  v_effective_country text;
  v_total_learners int := 0;
  v_active_learners_7d int := 0;
  v_active_learners_30d int := 0;
  v_avg_mastery numeric := 0;
  v_completion_rate numeric := 0;
  v_avg_streak numeric := 0;
  v_at_risk_count int := 0;
  v_mastery_distribution jsonb := '{}'::jsonb;
  v_engagement_trend jsonb := '[]'::jsonb;
  v_subject_mastery jsonb := '[]'::jsonb;
  v_at_risk_learners jsonb := '[]'::jsonb;
  v_generated_at timestamptz := now();
  v_is_global_analytics boolean := false;
  v_analytics_countries text[] := '{}';
begin
  if v_user_id is null then
    raise exception 'Authentication is required' using errcode = '28000';
  end if;

  -- Legacy admin RBAC: ANALYTICS_ADMIN role or analytics:view permission
  -- via admin_profiles (user_roles has no analytics_admin value).
  select
    exists (
      select 1 from public.admin_profiles ap
      join public.admin_user_roles aur on aur.admin_id = ap.id
      join public.admin_roles ar on ar.id = aur.role_id
      left join public.admin_role_permissions arp on arp.role_id = ar.id
      left join public.admin_permissions aperm on aperm.id = arp.permission_id
      where ap.auth_user_id = v_user_id
        and ap.account_status = 'ACTIVE'
        and aur.approval_status = 'APPROVED'
        and aur.country_code is null
        and (ar.role_name = 'ANALYTICS_ADMIN' or aperm.permission_key = 'analytics:view')
    ),
    coalesce(array_agg(distinct upper(aur.country_code)) filter (where aur.country_code is not null), '{}')
  into v_is_global_analytics, v_analytics_countries
  from public.admin_profiles ap
  left join public.admin_user_roles aur on aur.admin_id = ap.id
  left join public.admin_roles ar on ar.id = aur.role_id
  left join public.admin_role_permissions arp on arp.role_id = ar.id
  left join public.admin_permissions aperm on aperm.id = arp.permission_id
  where ap.auth_user_id = v_user_id
    and ap.account_status = 'ACTIVE'
    and aur.approval_status = 'APPROVED'
    and (ar.role_name = 'ANALYTICS_ADMIN' or aperm.permission_key = 'analytics:view');

  -- Resolve effective country: country admins are pinned to their country.
  if public.has_role('super_admin', null) then
    v_effective_country := v_country;
  elsif public.has_role('country_admin', v_country) and v_country is not null then
    v_effective_country := v_country;
  elsif v_country is not null and public.has_role('country_admin', v_country) then
    v_effective_country := v_country;
  else
    -- Not super admin: caller must be country_admin for the requested
    -- country, or hold ANALYTICS_ADMIN / analytics:view (country-scoped
    -- analytics:view pins to the role's country when scoped).
    if v_country is not null then
      if not (
        public.has_role('country_admin', v_country)
        or public.can_admin_education_country(v_country)
        or v_is_global_analytics
        or upper(v_country) = any(v_analytics_countries)
      ) then
        raise exception 'Not authorized for country %', v_country using errcode = '42501';
      end if;
      v_effective_country := v_country;
    else
      -- No country requested: only a global analytics admin / super admin
      -- may see all countries; a scoped country admin sees only theirs.
      if v_is_global_analytics
         or public.has_role('super_admin', null) then
        v_effective_country := null;
      elsif coalesce(array_length(v_analytics_countries, 1), 0) > 0 then
        v_effective_country := v_analytics_countries[1];
      else
        select ur.country_code into v_effective_country
        from public.user_roles ur
        where ur.user_id = v_user_id
          and ur.role = 'country_admin'
          and ur.country_code is not null
        order by ur.created_at
        limit 1;
        if v_effective_country is null then
          raise exception 'Not authorized' using errcode = '42501';
        end if;
      end if;
    end if;
  end if;


  -- Learner population (country scope applied everywhere below).
  select count(*)::int into v_total_learners
  from public.learners ln
  where ln.status = 'active'
    and (v_effective_country is null or ln.country_code = v_effective_country);

  -- Active learners from daily activity (last 7 / 30 days).
  select
    count(distinct case when da.activity_date >= (current_date - interval '7 days') then da.learner_id end)::int,
    count(distinct da.learner_id)::int
  into v_active_learners_7d, v_active_learners_30d
  from public.learner_daily_activity da
  join public.learners ln on ln.id = da.learner_id
  where da.activity_date >= (current_date - interval '30 days')
    and (v_effective_country is null or ln.country_code = v_effective_country);

  -- Per-learner genuine mastery (weighted topic formula), then average.
  -- Completion rate: completed lessons / published lessons in scope.
  with learner_mastery as (
    select
      ln.id as learner_id,
      case when count(tp.id) = 0 then 0 else least(100, greatest(0, round((
        count(*) filter (where m.mastery_status = 'mastered')::numeric
        + count(*) filter (where m.mastery_status = 'proficient') * 0.7
        + count(*) filter (where m.mastery_status = 'in_progress') * 0.3
      ) / count(tp.id) * 100)::numeric)) end as mastery_pct
    from public.learners ln
    left join public.subjects sb
      on sb.is_published
     and sb.country_code = ln.country_code
     and sb.curriculum_id = ln.curriculum_id
     and sb.education_level_id = ln.education_level_id
     and (sb.grade_id is null or sb.grade_id = ln.grade_id)
    left join public.topics tp on tp.subject_id = sb.id and tp.is_published
    left join public.learner_topic_mastery m
      on m.topic_id = tp.id and m.learner_id = ln.id
    where ln.status = 'active'
      and (v_effective_country is null or ln.country_code = v_effective_country)
    group by ln.id
  ),
  lesson_totals as (
    select
      count(distinct ls.id)::numeric as total_lessons,
      count(distinct case when lp.status = 'completed' then ls.id end)::numeric as completed_lessons
    from public.subjects sb
    join public.topics tp on tp.subject_id = sb.id and tp.is_published
    join public.lessons ls on ls.topic_id = tp.id and ls.is_published and ls.status = 'published'
    left join public.learner_progress lp on lp.lesson_id = ls.id
    left join public.learners ln on ln.id = lp.learner_id
    where sb.is_published
      and (v_effective_country is null or sb.country_code = v_effective_country)
      and (ln.id is null or ln.status = 'active')
  )
  select
    coalesce(round(avg(lm.mastery_pct), 2), 0),
    coalesce(case when max(lt.total_lessons) > 0
      then round(max(lt.completed_lessons) / max(lt.total_lessons) * 100, 2) else 0 end, 0)
  into v_avg_mastery, v_completion_rate
  from learner_mastery lm
  cross join lesson_totals lt;


  -- Average current streak across gamification profiles in scope.
  select coalesce(round(avg(gp.current_streak)::numeric, 2), 0) into v_avg_streak
  from public.learner_gamification_profiles gp
  join public.learners ln on ln.id = gp.learner_id
  where ln.status = 'active'
    and (v_effective_country is null or ln.country_code = v_effective_country);

  -- Mastery distribution across learners (genuine per-learner %).
  with learner_mastery as (
    select
      ln.id as learner_id,
      case when count(tp.id) = 0 then 0 else least(100, greatest(0, round((
        count(*) filter (where m.mastery_status = 'mastered')::numeric
        + count(*) filter (where m.mastery_status = 'proficient') * 0.7
        + count(*) filter (where m.mastery_status = 'in_progress') * 0.3
      ) / count(tp.id) * 100)::numeric)) end as mastery_pct
    from public.learners ln
    left join public.subjects sb
      on sb.is_published
     and sb.country_code = ln.country_code
     and sb.curriculum_id = ln.curriculum_id
     and sb.education_level_id = ln.education_level_id
     and (sb.grade_id is null or sb.grade_id = ln.grade_id)
    left join public.topics tp on tp.subject_id = sb.id and tp.is_published
    left join public.learner_topic_mastery m
      on m.topic_id = tp.id and m.learner_id = ln.id
    where ln.status = 'active'
      and (v_effective_country is null or ln.country_code = v_effective_country)
    group by ln.id
  )
  select jsonb_build_object(
    'not_started', count(*) filter (where lm.mastery_pct = 0),
    'beginning', count(*) filter (where lm.mastery_pct > 0 and lm.mastery_pct < 40),
    'developing', count(*) filter (where lm.mastery_pct >= 40 and lm.mastery_pct < 70),
    'proficient', count(*) filter (where lm.mastery_pct >= 70 and lm.mastery_pct < 90),
    'mastered', count(*) filter (where lm.mastery_pct >= 90)
  ) into v_mastery_distribution
  from learner_mastery lm;

  -- Engagement trend: active learners per day, last 14 days.
  select coalesce(jsonb_agg(day_obj order by day_obj ->> 'date'), '[]'::jsonb)
  into v_engagement_trend
  from (
    select jsonb_build_object(
      'date', d::text,
      'active_learners', count(distinct da.learner_id)
    ) as day_obj
    from generate_series(current_date - interval '13 days', current_date, interval '1 day') d
    left join public.learner_daily_activity da
      on da.activity_date = d::date
    left join public.learners ln on ln.id = da.learner_id
    where (v_effective_country is null or ln.country_code = v_effective_country
           or ln.id is null)
    group by d
  ) trend;

  -- Per-subject average mastery across learners in scope.
  select coalesce(jsonb_agg(subj_obj order by (subj_obj ->> 'average_mastery_percent')::numeric desc), '[]'::jsonb)
  into v_subject_mastery
  from (
    select jsonb_build_object(
      'subject_id', sb.id,
      'subject_name', sb.name,
      'average_mastery_percent',
        case when count(distinct tp.id) = 0 then 0 else least(100, greatest(0, round((
          count(distinct case when m.mastery_status = 'mastered' then m.topic_id end)::numeric
          + count(distinct case when m.mastery_status = 'proficient' then m.topic_id end) * 0.7
          + count(distinct case when m.mastery_status = 'in_progress' then m.topic_id end) * 0.3
        ) / greatest(count(distinct (ln.id, tp.id)), 1) * 100)::numeric)) end,
      'learners_count', count(distinct ln.id),
      'mastered_topics', count(distinct case when m.mastery_status = 'mastered' then tp.id end)
    ) as subj_obj
    from public.subjects sb
    join public.topics tp on tp.subject_id = sb.id and tp.is_published
    left join public.learners ln
      on ln.status = 'active'
     and ln.country_code = sb.country_code
     and ln.curriculum_id = sb.curriculum_id
     and ln.education_level_id = sb.education_level_id
     and (sb.grade_id is null or sb.grade_id = ln.grade_id)
    left join public.learner_topic_mastery m
      on m.topic_id = tp.id and m.learner_id = ln.id
    where sb.is_published
      and (v_effective_country is null or sb.country_code = v_effective_country)
    group by sb.id, sb.name
  ) subjects_agg;


  -- At-risk learners: no activity in 14+ days (or never active after
  -- creation >14 days ago), or low mastery with recent activity.
  with learner_stats as (
    select
      ln.id as learner_id,
      ln.first_name,
      ln.last_name,
      ln.country_code,
      ln.created_at,
      max(da.activity_date) as last_activity_date,
      case when count(distinct tp.id) = 0 then 0 else least(100, greatest(0, round((
        count(*) filter (where m.mastery_status = 'mastered')::numeric
        + count(*) filter (where m.mastery_status = 'proficient') * 0.7
        + count(*) filter (where m.mastery_status = 'in_progress') * 0.3
      ) / count(distinct tp.id) * 100)::numeric)) end as mastery_pct
    from public.learners ln
    left join public.learner_daily_activity da
      on da.learner_id = ln.id
     and da.activity_date >= (current_date - interval '60 days')
    left join public.subjects sb
      on sb.is_published
     and sb.country_code = ln.country_code
     and sb.curriculum_id = ln.curriculum_id
     and sb.education_level_id = ln.education_level_id
     and (sb.grade_id is null or sb.grade_id = ln.grade_id)
    left join public.topics tp on tp.subject_id = sb.id and tp.is_published
    left join public.learner_topic_mastery m
      on m.topic_id = tp.id and m.learner_id = ln.id
    where ln.status = 'active'
      and (v_effective_country is null or ln.country_code = v_effective_country)
    group by ln.id, ln.first_name, ln.last_name, ln.country_code, ln.created_at
  ),
  at_risk as (
    select
      ls.*,
      case
        when ls.last_activity_date is null
          and ls.created_at < now() - interval '14 days' then 'inactive_14d_never_active'
        when ls.last_activity_date < current_date - interval '14 days' then 'inactive_14d'
        when ls.mastery_pct < 20
          and ls.last_activity_date >= current_date - interval '14 days' then 'low_mastery'
        else null
      end as risk_reason
    from learner_stats ls
  )
  select
    count(*) filter (where risk_reason is not null)::int,
    coalesce(jsonb_agg(
      jsonb_build_object(
        'learner_id', ar.learner_id,
        'first_name', ar.first_name,
        'last_name', ar.last_name,
        'country_code', ar.country_code,
        'mastery_percent', ar.mastery_pct,
        'last_activity_date', ar.last_activity_date,
        'risk_reason', ar.risk_reason
      ) order by ar.mastery_pct asc
    ) filter (where risk_reason is not null), '[]'::jsonb)
  into v_at_risk_count, v_at_risk_learners
  from at_risk ar;

  return jsonb_build_object(
    'country_code', v_effective_country,
    'generated_at', v_generated_at,
    'total_learners', v_total_learners,
    'active_learners_7d', v_active_learners_7d,
    'active_learners_30d', v_active_learners_30d,
    'average_mastery_percent', v_avg_mastery,
    'completion_rate_percent', v_completion_rate,
    'average_streak_days', v_avg_streak,
    'at_risk_count', v_at_risk_count,
    'mastery_distribution', v_mastery_distribution,
    'engagement_trend', v_engagement_trend,
    'subject_mastery', v_subject_mastery,
    'at_risk_learners', v_at_risk_learners
  );
end;
$$;

revoke all on function public.get_admin_progression_analytics(text) from public, anon;
grant execute on function public.get_admin_progression_analytics(text) to authenticated;

commit;
