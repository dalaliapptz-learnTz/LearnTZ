# LearnTZ staging deployment

Last prepared: 2026-12-10 (local preparation; remote deployment pending staging project details)

This runbook stages the current `release/annual-learner-progression` code in a **separate Supabase project**. It must not be used against the production project `jmllsuohmllklzhmhiva`.

## Safety model

- `scripts/deploy_staging.sh` refuses the production project ref.
- Database and Edge Function commands use an explicit `--remote=<staging-ref>` instead of changing the repository's linked project.
- The generated `config/staging.json` is ignored by Git and must never be committed.
- `SUPABASE_ACCESS_TOKEN` and the staging database password are shell-only secrets. Do not paste them into chat, Git, issues, or CI logs.
- The publishable key is a client key, but keep staging config local to avoid accidental cross-environment builds.
- Deployment order is deliberate:
  1. inspect the empty/partial staging migration history;
  2. run a migration dry-run;
  3. apply migrations;
  4. deploy only `verify-social-media`;
  5. verify migration/function state;
  6. build the staging-labelled Flutter app.

## 1. Provide a dedicated staging project

Create or identify a separate Supabase project in the same organization. Its dashboard settings should provide:

- Project ref;
- Project URL, normally `https://<ref>.supabase.co`;
- Publishable (anon/client) key;
- Database password set locally in your shell;
- Auth redirect URLs for the staging web origin and, for Android, `learntz://login-callback/`;
- Email/SMTP settings appropriate for staging.

Do not reuse the production database password, service-role key, or access token.

## 2. Authenticate locally and export staging variables

Authenticate the Supabase CLI outside the repository/evidence trail:

```bash
supabase login
```

Export only the staging values in the same terminal session:

```bash
export STAGING_SUPABASE_PROJECT_REF='<staging-ref>'
export STAGING_SUPABASE_URL="https://${STAGING_SUPABASE_PROJECT_REF}.supabase.co"
export STAGING_SUPABASE_PUBLISHABLE_KEY='<staging-publishable-key>'
export STAGING_DB_PASSWORD='<staging-database-password>'
# Optional, only when the staging web callback differs:
# export STAGING_AUTH_REDIRECT_URL='https://staging.example.com/auth/callback'
```

Never commit `.env` files or `config/staging.json`. `config/staging.example.json` is the tracked placeholder template.

## 3. Validate without changing anything

```bash
scripts/deploy_staging.sh --dry-run
```

Expected: the script prints the staging commands but does not execute them or rewrite `config/staging.json`.

## 4. Inspect the staging migration baseline

```bash
supabase migration list --remote="$STAGING_SUPABASE_PROJECT_REF"
```

For a genuinely new staging project, the remote history should be empty and all local migrations pending. If some—but not all—remote histories exist, stop and reconcile manually; do not force the push.

## 5. Apply staging migrations

```bash
scripts/deploy_staging.sh --migrations
```

The helper performs a dry-run first, then the real push, then lists the resulting migration history. It does not use `supabase db reset` and does not include seed data. The local Supabase config has `[db.seed] enabled = false`.

Review `supabase db push` output carefully. Migrations are applied as a sequence; a failure part-way through is not automatically rolled back as one transaction. Stop on any error and inspect the failing migration before retrying.

### Staging scheduler note

The migration sequence includes the guarded annual-progression scheduler. On a fresh staging database, migration `20261209000800` installs `pg_cron` and registers `annual-learner-progression-daily`. Country progression policies are not created or enabled by that migration. For an empty staging environment with no policies/enrolments, the job has no learners to progress; nevertheless, confirm the job state during verification and do not enable policies unless staging intentionally needs them.

If staging must remain completely cron-free, pause that job in the staging dashboard/SQL editor immediately after migration—this is a staging-only operational choice and should be recorded in the deployment evidence.

## 6. Deploy the media-verification Edge Function

```bash
scripts/deploy_staging.sh --functions
```

Expected: only `verify-social-media` is deployed. The helper does not pass `--prune`, so unrelated remote functions are not deleted by this command.

The function expects the platform-provided `SUPABASE_URL` and `SUPABASE_SERVICE_ROLE_KEY` environment variables on the staging project. It uses the private `social-media` bucket created by migration `20261214000000` and the `register_social_media_upload` / `reject_social_media_upload` RPCs.

Do not deploy `mobile-money-webhook` as part of this staging pass unless its provider secrets and callback verification have been separately prepared for staging.

## 7. Verify backend state

```bash
scripts/deploy_staging.sh --verify
```

Expected:

- every local migration has the staging ref in the remote column;
- `verify-social-media` appears as ACTIVE in the function list.

Run additional read-only checks in the staging SQL editor as needed:

```sql
select id, name, public, file_size_limit, allowed_mime_types
from storage.buckets
where id = 'social-media';
```

Expected: one private bucket named `social-media`, with a 10 MiB limit and PNG/JPEG/WebP MIME types.

## 8. Configure staging Auth safely

In the staging project dashboard:

- set Site URL to the staging web origin (or localhost only for local web testing);
- add only the exact staging callback URLs required;
- for Android testing, add `learntz://login-callback/`;
- configure staging SMTP and rate limits;
- do not copy production redirect allowlists blindly.

The generated Dart config defaults `SUPABASE_AUTH_REDIRECT_URL` to `<staging URL>/auth/v1/callback`. Override `STAGING_AUTH_REDIRECT_URL` before running the helper when the deployed staging web app uses a different origin.

## 9. Build the staging app

Web:

```bash
scripts/deploy_staging.sh --build-web
```

Android (unsigned-by-default release-mode artifact; configure signing separately before distribution):

```bash
scripts/deploy_staging.sh --build-apk
```

Artifacts remain under `build/` and are ignored by Git.

## 10. Smoke-test staging

Minimum checks:

1. Launch the staging-labelled web or Android build.
2. Confirm it connects to the staging Supabase URL, not production.
3. Sign up/in with a staging-only account.
4. Create/open a learner profile.
5. Open Communities → create/join a test community if the staging seed/global data supports it.
6. Publish a harmless educational post.
7. Optionally attach a small PNG/JPEG/WebP and confirm `verify-social-media` approves it and the image renders.
8. Confirm comments, challenges, leaderboard, and notifications load without production data.

Do not use real learner accounts or personal data for staging smoke tests.

## 11. Record evidence

Record only non-secret evidence after deployment:

- staging project ref and URL host;
- Git commit deployed;
- migration dry-run result;
- migration push result;
- function deployment name/status;
- build artifact names;
- smoke-test outcomes;
- any staging-only follow-ups (SMTP, cron pause, signing).

Never record access tokens, DB passwords, service-role keys, or full publishable keys in evidence.

## Rollback

- **App:** stop distributing the staging build and rebuild from the previous commit.
- **Edge Function:** redeploy the previous function version or remove staging access to it; schema/RPCs from the migration remain inert without the new client.
- **Database:** migrations are additive and historically difficult to reverse safely. Do not run `supabase db reset` against a shared staging project. Prefer a corrective forward migration. If the staging project is disposable, recreate it and replay migrations from empty.
