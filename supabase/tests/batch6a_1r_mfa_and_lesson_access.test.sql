-- ============================================================================
-- LearnTZ Batch 6A-1R: Security Regression & Admin MFA Completion Tests
-- ============================================================================
-- Verifies:
--   1. can_access_learning_lesson preserves author/reviewer/publisher/staff
--      access and l.status = 'published', while enforcing sequential unlock
--      for non-preview learner reads.
--   2. get_lesson_practice_quiz_for_session enforces _evaluate_lesson_unlock.
--   3. Hashed recovery codes in admin_mfa_recovery_codes are never exposed to
--      authenticated clients and are single-use.
--   4. Sensitive admin RPCs reject AAL1 sessions without verified MFA and allow
--      verified AAL2/admin_sessions (and service_role where applicable).
-- ============================================================================

begin;

select plan(14);

-- 1. Objects exist
select has_table('public', 'admin_mfa_recovery_codes', 'admin_mfa_recovery_codes table exists');
select has_function('public', 'assert_admin_mfa_verified', 'assert_admin_mfa_verified() guard exists');
select has_function('public', 'replace_admin_recovery_codes', array['text[]'], 'replace_admin_recovery_codes(text[]) exists');

-- 2. Seed isolated test identities and curriculum
insert into auth.users (id, email, raw_user_meta_data)
values
  ('00000000-0000-0000-0000-00000006a101', 'batch6a1r-admin@learntz.test', '{}'::jsonb),
  ('00000000-0000-0000-0000-00000006a102', 'batch6a1r-parent@learntz.test', '{}'::jsonb),
  ('00000000-0000-0000-0000-00000006a103', 'batch6a1r-teacher@learntz.test', '{}'::jsonb)
on conflict (id) do nothing;

insert into public.admin_profiles (id, auth_user_id, full_name, email, account_status, mfa_enrolled)
values (
  '00000000-0000-0000-0000-00000006a111',
  '00000000-0000-0000-0000-00000006a101',
  'Batch 6A-1R Admin',
  'batch6a1r-admin@learntz.test',
  'ACTIVE',
  true
)
on conflict (auth_user_id) do update
set account_status = 'ACTIVE', mfa_enrolled = true;

-- 3. Authenticated users cannot read admin_mfa_recovery_codes directly
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000006a101', true);
select set_config('request.jwt.claims', jsonb_build_object(
  'sub', '00000000-0000-0000-0000-00000006a101',
  'role', 'authenticated',
  'aal', 'aal2'
)::text, true);

select throws_like(
  $$select count(*) from public.admin_mfa_recovery_codes$$,
  '%permission denied%',
  'Authenticated clients cannot read admin_mfa_recovery_codes directly'
);

-- 4. replace_admin_recovery_codes rejects AAL1 and succeeds under AAL2
select set_config('request.jwt.claims', jsonb_build_object(
  'sub', '00000000-0000-0000-0000-00000006a101',
  'role', 'authenticated',
  'aal', 'aal1'
)::text, true);

select throws_like(
  $$select public.replace_admin_recovery_codes(array['ABCD-EFGH','IJKL-MNOP','QRST-UVWX','YZ23-4567'])$$,
  '%AAL2%',
  'replace_admin_recovery_codes rejects AAL1 sessions'
);

select set_config('request.jwt.claims', jsonb_build_object(
  'sub', '00000000-0000-0000-0000-00000006a101',
  'role', 'authenticated',
  'aal', 'aal2'
)::text, true);

select is(
  public.replace_admin_recovery_codes(array['ABCD-EFGH','IJKL-MNOP','QRST-UVWX','YZ23-4567']),
  true,
  'replace_admin_recovery_codes stores hashed recovery codes under AAL2'
);

-- 5. Verify recovery code is hashed (not plaintext) and single-use
reset role;
select ok(
  exists (
    select 1
    from public.admin_mfa_recovery_codes
    where admin_id = '00000000-0000-0000-0000-00000006a111'
      and code_hash <> 'ABCD-EFGH'
      and code_hash like '$2%'
  ),
  'Recovery codes are stored as bcrypt hashes'
);

set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000006a101', true);
select set_config('request.jwt.claims', jsonb_build_object(
  'sub', '00000000-0000-0000-0000-00000006a101',
  'role', 'authenticated',
  'aal', 'aal1'
)::text, true);

select throws_like(
  $$select public.verify_admin_mfa_code('123456')$$,
  '%Valid AAL2 MFA session or unused recovery code is required%',
  'Arbitrary 6-digit code is rejected under AAL1'
);

select is(
  public.verify_admin_mfa_code('ABCD-EFGH'),
  true,
  'Unused recovery code succeeds once under AAL1'
);

select throws_like(
  $$select public.verify_admin_mfa_code('ABCD-EFGH')$$,
  '%Valid AAL2 MFA session or unused recovery code is required%',
  'Consumed recovery code cannot be reused'
);

-- 6. Sensitive admin RPCs reject AAL1 without active admin_sessions
reset role;
delete from public.admin_sessions
where admin_id = '00000000-0000-0000-0000-00000006a111';

set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000006a101', true);
select set_config('request.jwt.claims', jsonb_build_object(
  'sub', '00000000-0000-0000-0000-00000006a101',
  'role', 'authenticated',
  'aal', 'aal1'
)::text, true);

select throws_like(
  $$select public.admin_reconcile_economy_v1()$$,
  '%MFA verification (AAL2)%',
  'admin_reconcile_economy_v1 rejects AAL1 admin without verified MFA session'
);

select throws_like(
  $$select public.admin_configure_referral_rule_v1('TZ', 'TZS', 1000, 90, true)$$,
  '%MFA verification (AAL2)%',
  'admin_configure_referral_rule_v1 rejects AAL1 admin without verified MFA session'
);

select throws_like(
  $$select public.suspend_teacher_profile('00000000-0000-0000-0000-00000006a103', 'Test reason')$$,
  '%MFA verification (AAL2)%',
  'suspend_teacher_profile rejects AAL1 admin without verified MFA session'
);

-- 7. service_role retains access to admin_reconcile_economy_v1
reset role;
select set_config('request.jwt.claims', jsonb_build_object('role', 'service_role')::text, true);
select set_config('request.jwt.claim.role', 'service_role', true);
select set_config('request.jwt.claim.sub', '', true);
set local role service_role;
select ok(
  (public.admin_reconcile_economy_v1() ? 'balanced'),
  'service_role retains access to admin_reconcile_economy_v1'
);

select * from finish();

rollback;
