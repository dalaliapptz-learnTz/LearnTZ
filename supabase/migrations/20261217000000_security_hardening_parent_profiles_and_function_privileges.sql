-- ============================================================================
-- Security hardening remediation (2026-12-10 audit) -- MEDIUM findings M1+M2.
--
-- M1: public.parent_profiles view ran with OWNER privileges (no
-- security_invoker), bypassing the own-row RLS policies on profiles/
-- parent_accounts and exposing every parent phone_number + auth email.
-- Also drifted to full arwdDxtm for anon/authenticated (Supabase default
-- privileges) despite 20261115000100 granting SELECT to authenticated only.
-- Fix: recreate WITH (security_invoker = true), drop the auth.users join
-- (app roles hold no grants on auth.users, so email cannot survive invoker
-- rights; the sole app reader already restricts to its own row and tolerates
-- absence), and trim ACLs to authenticated SELECT.
--
-- M2: 152 public functions carried PUBLIC/anon EXECUTE, largely from the
-- Supabase default-privileges rule (postgres/public/f grants anon+authenticated
-- EXECUTE on every new function). Reviewed permission matrix
-- (docs/security_hardening_20261210/) classifies 47 signatures PUBLIC-REQUIRED
-- (pre-auth learner-session bridge validated by p_session_token inside the
-- body, parent OTP flow, admin invitation/MFA acceptance, policy-helper
-- predicates evaluated as anon on public-read policies, catalog reads
-- get_exam_v2_countries + get_administrative_area_levels proven pre-login by
-- app code and the pgTAP suite, activation-code device linking) and revokes
-- anon/PUBLIC on the remaining 105. Authenticated retains EXECUTE everywhere
-- it had it; internal authorization checks and pinned search_path are
-- unchanged. Default privileges for postgres in public are reset FIRST so
-- the recreated view does not inherit anon/authenticated grants, and future
-- functions are owner/service-only until explicitly granted.
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- M2 (pre): default-privileges hardening FIRST (prevents grant inheritance
-- on objects created below, notably the recreated view).
-- ----------------------------------------------------------------------------
alter default privileges for role postgres in schema public revoke execute on functions from public, anon, authenticated;
alter default privileges for role postgres in schema public grant execute on functions to service_role;
alter default privileges for role postgres in schema public revoke all on tables from public, anon, authenticated;
alter default privileges for role postgres in schema public grant select, insert, update, delete on tables to service_role;
alter default privileges for role postgres in schema public revoke all on sequences from public, anon, authenticated;
alter default privileges for role postgres in schema public grant usage, select on sequences to service_role;

-- ----------------------------------------------------------------------------
-- M1: parent_profiles -> security_invoker view (email removed; see header)
-- ----------------------------------------------------------------------------
revoke all on public.parent_profiles from public, anon, authenticated;
drop view public.parent_profiles;
create view public.parent_profiles with (security_invoker = true) as
select
  p.id as user_id,
  p.full_name,
  pa.phone_number,
  pa.country_code,
  c.display_name as country_name,
  c.currency_code,
  pa.onboarding_status,
  p.created_at,
  p.updated_at
from public.profiles p
join public.parent_accounts pa on pa.user_id = p.id
join public.countries c on c.country_code = pa.country_code;
-- belt-and-braces: strip any inherited grants regardless of default-privileges state
revoke all on public.parent_profiles from public, anon;
revoke insert, update, delete, truncate, references, trigger on public.parent_profiles from authenticated;
grant select on public.parent_profiles to authenticated;

-- ----------------------------------------------------------------------------
-- M2: revoke PUBLIC/anon EXECUTE on non-public-classified functions.
-- Authenticated EXECUTE is preserved on every function below.
-- ----------------------------------------------------------------------------
revoke execute on function public._check_guardian_capacity_trigger() from public, anon;
revoke execute on function public._check_learner_capacity_trigger() from public, anon;
revoke execute on function public._parent_account_free_subscription_trigger() from public, anon;
revoke execute on function public._plan_tier_rank(p_tier text) from public, anon;
revoke execute on function public.administrative_areas_validate_parent() from public, anon;
revoke execute on function public.approve_admin_user_role(p_user_role_id uuid) from public, anon;
revoke execute on function public.bootstrap_initial_super_admin(p_email text, p_full_name text, p_secret_token text) from public, anon;
revoke execute on function public.compute_mock_to_real_correlation(p_mock_paper_id uuid, p_real_paper_id uuid) from public, anon;
revoke execute on function public.create_admin_invitation(p_email text, p_full_name text, p_role_name text, p_country_scope text) from public, anon;
revoke execute on function public.create_organization_support_ticket(p_org_id uuid, p_subject text, p_description text, p_category text, p_priority text) from public, anon;
revoke execute on function public.export_anonymized_research_dataset(p_research_org_id uuid, p_dataset_key text) from public, anon;
revoke execute on function public.generate_automated_mock_exam(p_blueprint_id uuid, p_title text, p_academic_year integer) from public, anon;
revoke execute on function public.generate_learner_code() from public, anon;
revoke execute on function public.get_active_academic_calendar(p_country_code text, p_education_system_id uuid, p_reference_date date) from public, anon;
revoke execute on function public.get_administrative_areas(p_country_code text, p_level_code text, p_parent_id uuid) from public, anon;
revoke execute on function public.get_approved_exam_questions(p_paper_id uuid, p_subject_id uuid, p_topic_id uuid, p_bloom_level text, p_difficulty text, p_search text, p_limit integer, p_offset integer) from public, anon;
revoke execute on function public.get_curriculum_explorer_tree(p_country_code text, p_education_system_id uuid, p_education_level_id uuid, p_grade_id uuid) from public, anon;
revoke execute on function public.get_demo_accounts_overview() from public, anon;
revoke execute on function public.get_development_partner_workspace_kpis(p_partner_org_id uuid) from public, anon;
revoke execute on function public.get_exam_attempt_results(p_attempt_id uuid) from public, anon;
revoke execute on function public.get_exam_authority_workspace_kpis(p_authority_org_id uuid) from public, anon;
revoke execute on function public.get_exam_v2_academic_context_summary(p_country_code text, p_education_level_id uuid, p_grade_id uuid, p_subject_id uuid, p_examination_type_id uuid) from public, anon;
revoke execute on function public.get_exam_v2_dashboard(p_country_code text, p_education_level_id uuid, p_grade_id uuid, p_subject_id uuid) from public, anon;
revoke execute on function public.get_exam_v2_education_levels(p_country_code text) from public, anon;
revoke execute on function public.get_exam_v2_examination_detail(p_examination_id uuid) from public, anon;
revoke execute on function public.get_exam_v2_examination_types(p_country_code text, p_education_level_id uuid) from public, anon;
revoke execute on function public.get_exam_v2_grades(p_curriculum_id uuid, p_education_level_id uuid) from public, anon;
revoke execute on function public.get_exam_v2_paper_builder(p_examination_id uuid) from public, anon;
revoke execute on function public.get_exam_v2_subjects(p_curriculum_id uuid, p_education_level_id uuid, p_grade_id uuid) from public, anon;
revoke execute on function public.get_examination_paper_details(p_paper_id uuid) from public, anon;
revoke execute on function public.get_governance_office_workspace_kpis(p_office_org_id uuid) from public, anon;
revoke execute on function public.get_historical_topic_frequency(p_subject_id uuid, p_country_code text) from public, anon;
revoke execute on function public.get_learner_device_management(p_learner_id uuid) from public, anon;
revoke execute on function public.get_learner_exam_attempt(p_attempt_id uuid) from public, anon;
revoke execute on function public.get_learner_revision_drill_catalog(p_learner_id uuid) from public, anon;
revoke execute on function public.get_learner_revision_overview(p_learner_id uuid) from public, anon;
revoke execute on function public.get_learning_resources(p_country_code text, p_curriculum_id uuid, p_subject_id uuid, p_resource_type text, p_limit integer) from public, anon;
revoke execute on function public.get_lesson_authoring_capabilities(p_country_code text) from public, anon;
revoke execute on function public.get_ministry_workspace_kpis(p_ministry_org_id uuid) from public, anon;
revoke execute on function public.get_mock_intelligence_leaderboard(p_country_code text, p_year integer) from public, anon;
revoke execute on function public.get_national_examination_centre_catalog(p_country_code text) from public, anon;
revoke execute on function public.get_organization_details(p_org_id uuid) from public, anon;
revoke execute on function public.get_organization_subscription_status(p_org_id uuid) from public, anon;
revoke execute on function public.get_research_institution_workspace_kpis(p_research_org_id uuid) from public, anon;
revoke execute on function public.get_school_network_workspace_kpis(p_network_org_id uuid) from public, anon;
revoke execute on function public.get_super_admin_control_centre_stats() from public, anon;
revoke execute on function public.get_user_institutional_workspaces() from public, anon;
revoke execute on function public.invite_organization_member(p_org_id uuid, p_email text, p_role institutional_role, p_job_title text, p_department text) from public, anon;
revoke execute on function public.learner_admin_assignments_validate() from public, anon;
revoke execute on function public.list_academic_terms(p_academic_calendar_id uuid) from public, anon;
revoke execute on function public.list_exam_v2_examinations(p_country_code text, p_education_level_id uuid, p_grade_id uuid, p_subject_id uuid, p_examination_type_id uuid, p_status text, p_search text, p_limit integer, p_offset integer) from public, anon;
revoke execute on function public.list_exam_v2_grading_policies(p_country_code text) from public, anon;
revoke execute on function public.list_exam_v2_questions(p_country_code text, p_education_level_id uuid, p_grade_id uuid, p_subject_id uuid, p_specific_competence_id uuid, p_question_type text, p_difficulty_level text, p_review_status text, p_search text, p_limit integer, p_offset integer) from public, anon;
revoke execute on function public.list_examination_papers(p_country_code text, p_national_examination_id text, p_authority_id text, p_subject_name text, p_tier text, p_year integer, p_search text, p_limit integer, p_offset integer) from public, anon;
revoke execute on function public.list_organization_members(p_org_id uuid) from public, anon;
revoke execute on function public.list_organization_support_tickets(p_org_id uuid) from public, anon;
revoke execute on function public.list_organizations(p_country_code text, p_type organization_type, p_search text, p_status organization_status, p_limit integer, p_offset integer) from public, anon;
revoke execute on function public.list_subordinate_organizations(p_org_id uuid, p_type organization_type) from public, anon;
revoke execute on function public.maintain_organization_hierarchy() from public, anon;
revoke execute on function public.parent_accounts_sync_phone_hash() from public, anon;
revoke execute on function public.prevent_examination_review_event_mutation() from public, anon;
revoke execute on function public.prevent_invalid_learner_session() from public, anon;
revoke execute on function public.prevent_lesson_review_event_mutation() from public, anon;
revoke execute on function public.prevent_question_review_event_mutation() from public, anon;
revoke execute on function public.provision_demo_data(p_force_reset boolean) from public, anon;
revoke execute on function public.provision_learner_profile() from public, anon;
revoke execute on function public.provision_learner_social_profile() from public, anon;
revoke execute on function public.record_exam_response(p_attempt_id uuid, p_question_id uuid, p_answer text, p_is_flagged boolean) from public, anon;
revoke execute on function public.record_onboarding_event(p_event_type text, p_metadata jsonb) from public, anon;
revoke execute on function public.register_enterprise_organization(p_country_code text, p_name text, p_slug text, p_type organization_type, p_registration_number text, p_parent_organization_id uuid, p_website_url text, p_contact_email text, p_contact_phone text, p_brand_color text, p_settings jsonb) from public, anon;
revoke execute on function public.register_extracted_exam_question(p_paper_id uuid, p_section_code text, p_question_number integer, p_question_text text, p_marks numeric, p_sub_part text, p_diagram_url text, p_question_type text, p_options jsonb, p_correct_answer text, p_rubric_guide jsonb, p_subject_id uuid, p_topic_id uuid, p_bloom_level text, p_difficulty text) from public, anon;
revoke execute on function public.remove_organization_member(p_membership_id uuid) from public, anon;
revoke execute on function public.reset_demo_data() from public, anon;
revoke execute on function public.reset_learner_pin(p_learner_id uuid, p_new_pin text, p_credential_type text) from public, anon;
revoke execute on function public.resolve_exam_v2_grade_band(p_country_code text, p_education_level_code text, p_percentage numeric) from public, anon;
revoke execute on function public.respond_organization_invitation(p_invitation_id uuid, p_accept boolean) from public, anon;
revoke execute on function public.review_exam_question(p_question_id uuid, p_decision text, p_notes text) from public, anon;
revoke execute on function public.revoke_admin_invitation(p_invitation_id uuid) from public, anon;
revoke execute on function public.revoke_learner_device(p_learner_id uuid, p_device_id uuid) from public, anon;
revoke execute on function public.revoke_sessions_for_inactive_learner() from public, anon;
revoke execute on function public.revoke_sessions_for_suspended_access() from public, anon;
revoke execute on function public.schools_validate_administrative_country() from public, anon;
revoke execute on function public.screen_educational_content() from public, anon;
revoke execute on function public.set_learner_access_mode(p_learner_id uuid, p_access_mode text, p_username text, p_credential_type text, p_secret text) from public, anon;
revoke execute on function public.set_promotion_policy_approval() from public, anon;
revoke execute on function public.set_updated_at() from public, anon;
revoke execute on function public.setup_admin_mfa(p_totp_secret text, p_recovery_codes text[]) from public, anon;
revoke execute on function public.start_exam_v2_attempt(p_examination_id uuid, p_learner_id uuid) from public, anon;
revoke execute on function public.start_learner_exam_attempt(p_mock_exam_id uuid, p_learner_id uuid) from public, anon;
revoke execute on function public.submit_and_grade_exam_attempt(p_attempt_id uuid) from public, anon;
revoke execute on function public.suppress_muted_notification() from public, anon;
revoke execute on function public.sync_flashcard_deck_count() from public, anon;
revoke execute on function public.toggle_learner_access_status(p_learner_id uuid, p_suspend boolean) from public, anon;
revoke execute on function public.trg_gamification_on_assessment_attempt() from public, anon;
revoke execute on function public.trg_gamification_on_examination_attempt() from public, anon;
revoke execute on function public.trg_gamification_on_learner_progress() from public, anon;
revoke execute on function public.trg_notify_social_interaction() from public, anon;
revoke execute on function public.update_organization_member_role(p_membership_id uuid, p_new_role institutional_role, p_job_title text) from public, anon;
revoke execute on function public.update_parent_onboarding_status(p_status text, p_phone_number text) from public, anon;
revoke execute on function public.update_social_post_counters() from public, anon;
revoke execute on function public.update_social_post_shares_counter() from public, anon;
revoke execute on function public.upload_examination_paper(p_country_code text, p_authority_id text, p_title text, p_year integer, p_tier text, p_region text, p_district text, p_school_name text, p_file_url text, p_file_size_bytes bigint, p_notes text) from public, anon;
revoke execute on function public.upsert_learner_lesson_progress(p_learner_id uuid, p_lesson_id uuid, p_reading_progress_percent integer, p_mark_completed boolean) from public, anon;
revoke execute on function public.validate_lesson_curriculum_alignment() from public, anon;
revoke execute on function public.validate_question_bank_curriculum_alignment() from public, anon;

commit;
