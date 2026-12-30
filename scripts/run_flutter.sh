#!/usr/bin/env bash
set -euo pipefail

# Convenient Flutter launcher/builder for LearnTZ / LearnKE.
# Usage:
#   ./scripts/run_flutter.sh [production|staging|local] [web|android|build-web|build-apk]

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

ENV_NAME="${1:-production}"
TARGET="${2:-web}"

case "$ENV_NAME" in
  production)
    CONFIG_FILE="config/production.json"
    ;;
  local)
    CONFIG_FILE="config/development.json"
    ;;
  staging)
    CONFIG_FILE="config/staging.json"
    if [[ ! -f "$CONFIG_FILE" ]]; then
      echo "Missing $CONFIG_FILE. Copy config/staging.example.json to config/staging.json and set staging values." >&2
      exit 1
    fi
    if grep -q "REPLACE_WITH_STAGING" "$CONFIG_FILE"; then
      echo "$CONFIG_FILE still contains placeholder values. Update it with your staging URL and publishable key." >&2
      exit 1
    fi
    ;;
  *)
    echo "Usage: $0 [production|staging|local] [web|android|build-web|build-apk]" >&2
    exit 2
    ;;
esac

if [[ "$ENV_NAME" == "local" ]]; then
  if ! curl -fsS "http://127.0.0.1:54321/auth/v1/health" >/dev/null 2>&1; then
    echo "Warning: Local Supabase Auth is not responding at http://127.0.0.1:54321." >&2
    echo "Run 'supabase start' first if authentication is needed." >&2
  fi
fi

case "$TARGET" in
  web)
    exec flutter run -d chrome --web-port=3000 --dart-define-from-file="$CONFIG_FILE"
    ;;
  android)
    if [[ "$ENV_NAME" == "local" ]]; then
      exec flutter run \
        --dart-define=APP_ENV=development \
        --dart-define=SUPABASE_URL=http://10.0.2.2:54321 \
        --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_ACJWlzQHlZjBrEguHvfOxg_3BJgxAaH \
        --dart-define=SUPABASE_AUTH_REDIRECT_URL=learntz://login-callback/
    else
      exec flutter run \
        --dart-define-from-file="$CONFIG_FILE" \
        --dart-define=SUPABASE_AUTH_REDIRECT_URL=learntz://login-callback/
    fi
    ;;
  build-web)
    exec flutter build web --dart-define-from-file="$CONFIG_FILE"
    ;;
  build-apk)
    if [[ "$ENV_NAME" == "local" ]]; then
      exec flutter build apk --debug \
        --dart-define=APP_ENV=development \
        --dart-define=SUPABASE_URL=http://10.0.2.2:54321 \
        --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_ACJWlzQHlZjBrEguHvfOxg_3BJgxAaH \
        --dart-define=SUPABASE_AUTH_REDIRECT_URL=learntz://login-callback/
    else
      exec flutter build apk --debug \
        --dart-define-from-file="$CONFIG_FILE" \
        --dart-define=SUPABASE_AUTH_REDIRECT_URL=learntz://login-callback/
    fi
    ;;
  *)
    echo "Unsupported target: $TARGET (expected web|android|build-web|build-apk)" >&2
    exit 2
    ;;
esac
