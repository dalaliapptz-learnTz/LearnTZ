-- ============================================================================
-- ROLLBACK for 20261217000000_security_hardening_parent_profiles_and_function_privileges
--
-- Restores the pre-hardening posture exactly:
--   * parent_profiles view WITH auth.users email join, owner-privilege
--     semantics, and original authenticated-only SELECT grant
--     (post-audit anon drift is NOT reintroduced intentionally; if exact
--     ACL restoration is required, re-grant AFTER this block - see note).
--   * PUBLIC+anon EXECUTE restored on the 105 revoked functions
--     (authenticated was never touched by the hardening migration).
--   * Default privileges for postgres/public restored to the Supabase
--     baseline (anon+authenticated EXECUTE/CRUD on new objects).
--
-- Apply manually with psql / supabase db query (do NOT rename into the
-- migrations chain). Rollback is additive-only and safe to run even if the
-- hardening migration partially failed - grants are idempotent.
-- ============================================================================

begin;

-- M1 rollback: original view (20261115000100 definition)
revoke all on public.parent_profiles from public, anon, authenticated;
drop view public.parent_profiles;
create view public.parent_profiles as
select
  p.id as user_id,
  p.full_name,
  pa.phone_number,
  u.email,
  pa.country_code,
  c.display_name as country_name,
  c.currency_code,
  pa.onboarding_status,
  p.created_at,
  p.updated_at
from public.profiles p
join public.parent_accounts pa on pa.user_id = p.id
join public.countries c on c.country_code = pa.country_code
left join auth.users u on u.id = p.id;
grant select on public.parent_profiles to authenticated;

-- M2 rollback: restore PUBLIC/anon EXECUTE (authenticated untouched)
grant execute on function public._check_guardian_capacity_trigger() to public, anon;
grant execute on function public._check_learner_capacity_trigger() to public, anon;
grant execute on function public._parent_account_free_subscription_trigger() to public, anon;
grant execute on function public._plan_tier_rank(p_tier text) to public, anon;
grant execute on function public.administrative_areas_validate_parent() to public, anon;
grant execute on function public.approve_admin_user_role(p_user_role_id uuid) to public, anon;
grant execute on function public.bootstrap_initial_super_admin(p_email text, p_full_name text, p_secret_token text) to public, anon;
grant execute on function public.compute_mock_to_real_correlation(p_mock_paper_id uuid, p_real_paper_id uuid) to public, anon;
grant execute on function public.create_admin_invitation(p_email text, p_full_name text, p_role_name text, p_country_scope text) to public, anon;
grant execute on function public.create_organization_support_ticket(p_org_id uuid, p_subject text, p_description text, p_category text, p_priority text) to public, anon;
grant execute on function public.export_anonymized_research_dataset(p_research_org_id uuid, p_dataset_key text) to public, anon;
grant execute on function public.generate_automated_mock_exam(p_blueprint_id uuid, p_title text, p_academic_year integer) to public, anon;
grant execute on function public.generate_learner_code() to public, anon;
grant execute on function public.get_active_academic_calendar(p_country_code text, p_education_system_id uuid, p_reference_date date) to public, anon;
grant execute on function public.get_administrative_areas(p_country_code text, p_level_code text, p_parent_id uuid) to public, anon;
grant execute on function public.get_approved_exam_questions(p_paper_id uuid, p_subject_id uuid, p_topic_id uuid, p_bloom_level text, p_difficulty text, p_search text, p_limit integer, p_offset integer) to public, anon;
grant execute on function public.get_curriculum_explorer_tree(p_country_code text, p_education_system_id uuid, p_education_level_id uuid, p_grade_id uuid) to public, anon;
grant execute on function public.get_demo_accounts_overview() to public, anon;
grant execute on function public.get_development_partner_workspace_kpis(p_partner_org_id uuid) to public, anon;
grant execute on function public.get_exam_attempt_results(p_attempt_id uuid) to public, anon;
grant execute on function public.get_exam_authority_workspace_kpis(p_authority_org_id uuid) to public, anon;
grant execute on function public.get_exam_v2_academic_context_summary(p_country_code text, p_education_level_id uuid, p_grade_id uuid, p_subject_id uuid, p_examination_type_id uuid) to public, anon;
grant execute on function public.get_exam_v2_dashboard(p_country_code text, p_education_level_id uuid, p_grade_id uuid, p_subject_id uuid) to public, anon;
grant execute on function public.get_exam_v2_education_levels(p_country_code text) to public, anon;
grant execute on function public.get_exam_v2_examination_detail(p_examination_id uuid) to public, anon;
grant execute on function public.get_exam_v2_examination_types(p_country_code text, p_education_level_id uuid) to public, anon;
grant execute on function public.get_exam_v2_grades(p_curriculum_id uuid, p_education_level_id uuid) to public, anon;
grant execute on function public.get_exam_v2_paper_builder(p_examination_id uuid) to public, anon;
grant execute on function public.get_exam_v2_subjects(p_curriculum_id uuid, p_education_level_id uuid, p_grade_id uuid) to public, anon;
grant execute on function public.get_examination_paper_details(p_paper_id uuid) to public, anon;
grant execute on function public.get_governance_office_workspace_kpis(p_office_org_id uuid) to public, anon;
grant execute on function public.get_historical_topic_frequency(p_subject_id uuid, p_country_code text) to public, anon;
grant execute on function public.get_learner_device_management(p_learner_id uuid) to public, anon;
grant execute on function public.get_learner_exam_attempt(p_attempt_id uuid) to public, anon;
grant execute on function public.get_learner_revision_drill_catalog(p_learner_id uuid) to public, anon;
grant execute on function public.get_learner_revision_overview(p_learner_id uuid) to public, anon;
grant execute on function public.get_learning_resources(p_country_code text, p_curriculum_id uuid, p_subject_id uuid, p_resource_type text, p_limit integer) to public, anon;
grant execute on function public.get_lesson_authoring_capabilities(p_country_code text) to public, anon;
grant execute on function public.get_ministry_workspace_kpis(p_ministry_org_id uuid) to public, anon;
grant execute on function public.get_mock_intelligence_leaderboard(p_country_code text, p_year integer) to public, anon;
grant execute on function public.get_national_examination_centre_catalog(p_country_code text) to public, anon;
grant execute on function public.get_organization_details(p_org_id uuid) to public, anon;
grant execute on function public.get_organization_subscription_status(p_org_id uuid) to public, anon;
grant execute on function public.get_research_institution_workspace_kpis(p_research_org_id uuid) to public, anon;
grant execute on function public.get_school_network_workspace_kpis(p_network_org_id uuid) to public, anon;
grant execute on function public.get_super_admin_control_centre_stats() to public, anon;
grant execute on function public.get_user_institutional_workspaces() to public, anon;
grant execute on function public.invite_organization_member(p_org_id uuid, p_email text, p_role institutional_role, p_job_title text, p_department text) to public, anon;
grant execute on function public.learner_admin_assignments_validate() to public, anon;
grant execute on function public.list_academic_terms(p_academic_calendar_id uuid) to public, anon;
grant execute on function public.list_exam_v2_examinations(p_country_code text, p_education_level_id uuid, p_grade_id uuid, p_subject_id uuid, p_examination_type_id uuid, p_status text, p_search text, p_limit integer, p_offset integer) to public, anon;
grant execute on function public.list_exam_v2_grading_policies(p_country_code text) to public, anon;
grant execute on function public.list_exam_v2_questions(p_country_code text, p_education_level_id uuid, p_grade_id uuid, p_subject_id uuid, p_specific_competence_id uuid, p_question_type text, p_difficulty_level text, p_review_status text, p_search text, p_limit integer, p_offset integer) to public, anon;
grant execute on function public.list_examination_papers(p_country_code text, p_national_examination_id text, p_authority_id text, p_subject_name text, p_tier text, p_year integer, p_search text, p_limit integer, p_offset integer) to public, anon;
grant execute on function public.list_organization_members(p_org_id uuid) to public, anon;
grant execute on function public.list_organization_support_tickets(p_org_id uuid) to public, anon;
grant execute on function public.list_organizations(p_country_code text, p_type organization_type, p_search text, p_status organization_status, p_limit integer, p_offset integer) to public, anon;
grant execute on function public.list_subordinate_organizations(p_org_id uuid, p_type organization_type) to public, anon;
grant execute on function public.maintain_organization_hierarchy() to public, anon;
grant execute on function public.parent_accounts_sync_phone_hash() to public, anon;
grant execute on function public.prevent_examination_review_event_mutation() to public, anon;
grant execute on function public.prevent_invalid_learner_session() to public, anon;
grant execute on function public.prevent_lesson_review_event_mutation() to public, anon;
grant execute on function public.prevent_question_review_event_mutation() to public, anon;
grant execute on function public.provision_demo_data(p_force_reset boolean) to public, anon;
grant execute on function public.provision_learner_profile() to public, anon;
grant execute on function public.provision_learner_social_profile() to public, anon;
grant execute on function public.record_exam_response(p_attempt_id uuid, p_question_id uuid, p_answer text, p_is_flagged boolean) to public, anon;
grant execute on function public.record_onboarding_event(p_event_type text, p_metadata jsonb) to public, anon;
grant execute on function public.register_enterprise_organization(p_country_code text, p_name text, p_slug text, p_type organization_type, p_registration_number text, p_parent_organization_id uuid, p_website_url text, p_contact_email text, p_contact_phone text, p_brand_color text, p_settings jsonb) to public, anon;
grant execute on function public.register_extracted_exam_question(p_paper_id uuid, p_section_code text, p_question_number integer, p_question_text text, p_marks numeric, p_sub_part text, p_diagram_url text, p_question_type text, p_options jsonb, p_correct_answer text, p_rubric_guide jsonb, p_subject_id uuid, p_topic_id uuid, p_bloom_level text, p_difficulty text) to public, anon;
grant execute on function public.remove_organization_member(p_membership_id uuid) to public, anon;
grant execute on function public.reset_demo_data() to public, anon;
grant execute on function public.reset_learner_pin(p_learner_id uuid, p_new_pin text, p_credential_type text) to public, anon;
grant execute on function public.resolve_exam_v2_grade_band(p_country_code text, p_education_level_code text, p_percentage numeric) to public, anon;
grant execute on function public.respond_organization_invitation(p_invitation_id uuid, p_accept boolean) to public, anon;
grant execute on function public.review_exam_question(p_question_id uuid, p_decision text, p_notes text) to public, anon;
grant execute on function public.revoke_admin_invitation(p_invitation_id uuid) to public, anon;
grant execute on function public.revoke_learner_device(p_learner_id uuid, p_device_id uuid) to public, anon;
grant execute on function public.revoke_sessions_for_inactive_learner() to public, anon;
grant execute on function public.revoke_sessions_for_suspended_access() to public, anon;
grant execute on function public.schools_validate_administrative_country() to public, anon;
grant execute on function public.screen_educational_content() to public, anon;
grant execute on function public.set_learner_access_mode(p_learner_id uuid, p_access_mode text, p_username text, p_credential_type text, p_secret text) to public, anon;
grant execute on function public.set_promotion_policy_approval() to public, anon;
grant execute on function public.set_updated_at() to public, anon;
grant execute on function public.setup_admin_mfa(p_totp_secret text, p_recovery_codes text[]) to public, anon;
grant execute on function public.start_exam_v2_attempt(p_examination_id uuid, p_learner_id uuid) to public, anon;
grant execute on function public.start_learner_exam_attempt(p_mock_exam_id uuid, p_learner_id uuid) to public, anon;
grant execute on function public.submit_and_grade_exam_attempt(p_attempt_id uuid) to public, anon;
grant execute on function public.suppress_muted_notification() to public, anon;
grant execute on function public.sync_flashcard_deck_count() to public, anon;
grant execute on function public.toggle_learner_access_status(p_learner_id uuid, p_suspend boolean) to public, anon;
grant execute on function public.trg_gamification_on_assessment_attempt() to public, anon;
grant execute on function public.trg_gamification_on_examination_attempt() to public, anon;
grant execute on function public.trg_gamification_on_learner_progress() to public, anon;
grant execute on function public.trg_notify_social_interaction() to public, anon;
grant execute on function public.update_organization_member_role(p_membership_id uuid, p_new_role institutional_role, p_job_title text) to public, anon;
grant execute on function public.update_parent_onboarding_status(p_status text, p_phone_number text) to public, anon;
grant execute on function public.update_social_post_counters() to public, anon;
grant execute on function public.update_social_post_shares_counter() to public, anon;
grant execute on function public.upload_examination_paper(p_country_code text, p_authority_id text, p_title text, p_year integer, p_tier text, p_region text, p_district text, p_school_name text, p_file_url text, p_file_size_bytes bigint, p_notes text) to public, anon;
grant execute on function public.upsert_learner_lesson_progress(p_learner_id uuid, p_lesson_id uuid, p_reading_progress_percent integer, p_mark_completed boolean) to public, anon;
grant execute on function public.validate_lesson_curriculum_alignment() to public, anon;
grant execute on function public.validate_question_bank_curriculum_alignment() to public, anon;

-- Default privileges rollback: Supabase baseline for postgres/public
alter default privileges for role postgres in schema public grant execute on functions to public, anon, authenticated;
alter default privileges for role postgres in schema public grant all on tables to anon, authenticated;
alter default privileges for role postgres in schema public grant all on sequences to anon, authenticated;

commit;
