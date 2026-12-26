#!/usr/bin/env bash
set -euo pipefail

# Guarded LearnTZ staging deployment helper.
#
# This script intentionally does NOT link the repository's default Supabase
# project. Use --remote=<staging-ref> for database/function operations so the
# production project linked in supabase/.temp remains untouched.
#
# Required environment variables (never commit these values):
#   STAGING_SUPABASE_PROJECT_REF        20-character staging project ref
#   STAGING_SUPABASE_URL                https://<ref>.supabase.co
#   STAGING_SUPABASE_PUBLISHABLE_KEY    sb_publishable_...
#   SUPABASE_ACCESS_TOKEN               Supabase CLI access token (local shell only)
#   STAGING_DB_PASSWORD                 Staging Postgres password (local shell only)
#
# Optional:
#   STAGING_AUTH_REDIRECT_URL           Defaults to <SUPABASE_URL>/auth/v1/callback
#   STAGING_APP_ENV                     Defaults to staging
#
# Modes:
#   --dry-run       Validate inputs and print the commands that would run.
#   --migrations    Apply pending migrations to the staging remote.
#   --functions     Deploy verify-social-media to the staging remote.
#   --verify        List staging migrations/functions after deployment.
#   --build-web     Build the Flutter web app with config/staging.json.
#   --build-apk     Build an unsigned/debug-quality staging APK artifact.

PRODUCTION_REF="jmllsuohmllklzhmhiva"
MODE="dry-run"

if [[ $# -gt 1 ]]; then
  echo "Usage: $0 [--dry-run|--migrations|--functions|--verify|--build-web|--build-apk]" >&2
  exit 2
fi
if [[ $# -eq 1 ]]; then
  MODE="${1#--}"
fi

case "$MODE" in
  dry-run|migrations|functions|verify|build-web|build-apk) ;;
  *)
    echo "Unsupported mode: --$MODE" >&2
    exit 2
    ;;
esac

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

require_var() {
  local name="$1"
  if [[ -z "${!name:-}" ]]; then
    echo "Missing required environment variable: $name" >&2
    exit 1
  fi
}

require_var STAGING_SUPABASE_PROJECT_REF
require_var STAGING_SUPABASE_URL
require_var STAGING_SUPABASE_PUBLISHABLE_KEY

EXPECTED_URL="https://${STAGING_SUPABASE_PROJECT_REF}.supabase.co"
if [[ "$STAGING_SUPABASE_URL" != "$EXPECTED_URL" ]]; then
  echo "STAGING_SUPABASE_URL must match https://<project-ref>.supabase.co" >&2
  exit 1
fi
if [[ "$STAGING_SUPABASE_PROJECT_REF" == "$PRODUCTION_REF" ]]; then
  echo "Refusing to deploy staging: project ref is the production project." >&2
  exit 1
fi
if [[ ! "$STAGING_SUPABASE_PROJECT_REF" =~ ^[a-z]{20}$ ]]; then
  echo "STAGING_SUPABASE_PROJECT_REF must be a 20-character lowercase project ref." >&2
  exit 1
fi
if [[ ! "$STAGING_SUPABASE_PUBLISHABLE_KEY" =~ ^sb_publishable_ ]]; then
  echo "STAGING_SUPABASE_PUBLISHABLE_KEY must be a Supabase publishable key." >&2
  exit 1
fi

# Keep the real staging Dart config out of Git. Regenerate it for every
# non-dry-run mode so local builds always match the validated environment.
if [[ "$MODE" != "dry-run" ]]; then
  mkdir -p config
  APP_ENV_VALUE="${STAGING_APP_ENV:-staging}"
  REDIRECT_VALUE="${STAGING_AUTH_REDIRECT_URL:-${STAGING_SUPABASE_URL}/auth/v1/callback}"
  python3 - "$APP_ENV_VALUE" "$STAGING_SUPABASE_URL" "$STAGING_SUPABASE_PUBLISHABLE_KEY" "$REDIRECT_VALUE" <<'PY'
import json
import sys
from pathlib import Path

app_env, url, key, redirect = sys.argv[1:5]
Path("config/staging.json").write_text(
    json.dumps(
        {
            "APP_ENV": app_env,
            "SUPABASE_URL": url,
            "SUPABASE_PUBLISHABLE_KEY": key,
            "SUPABASE_AUTH_REDIRECT_URL": redirect,
        },
        indent=2,
    )
    + "\n",
    encoding="utf-8",
)
PY
fi

run() {
  printf '+ %s\n' "$*"
  if [[ "$MODE" != "dry-run" ]]; then
    "$@"
  fi
}

case "$MODE" in
  dry-run)
    run supabase migration list --remote="$STAGING_SUPABASE_PROJECT_REF"
    run supabase db push --remote="$STAGING_SUPABASE_PROJECT_REF" --dry-run --yes
    run supabase functions deploy verify-social-media --remote="$STAGING_SUPABASE_PROJECT_REF"
    run supabase functions list --remote="$STAGING_SUPABASE_PROJECT_REF"
    run flutter build web --release --dart-define-from-file=config/staging.json
    ;;
  migrations)
    require_var STAGING_DB_PASSWORD
    run supabase migration list --remote="$STAGING_SUPABASE_PROJECT_REF"
    run supabase db push --remote="$STAGING_SUPABASE_PROJECT_REF" --password "$STAGING_DB_PASSWORD" --dry-run --yes
    run supabase db push --remote="$STAGING_SUPABASE_PROJECT_REF" --password "$STAGING_DB_PASSWORD" --yes
    run supabase migration list --remote="$STAGING_SUPABASE_PROJECT_REF"
    ;;
  functions)
    run supabase functions deploy verify-social-media --remote="$STAGING_SUPABASE_PROJECT_REF"
    run supabase functions list --remote="$STAGING_SUPABASE_PROJECT_REF"
    ;;
  verify)
    run supabase migration list --remote="$STAGING_SUPABASE_PROJECT_REF"
    run supabase functions list --remote="$STAGING_SUPABASE_PROJECT_REF"
    ;;
  build-web)
    run flutter build web --release --dart-define-from-file=config/staging.json
    ;;
  build-apk)
    run flutter build apk --release --dart-define-from-file=config/staging.json
    ;;
esac
