#!/usr/bin/env bash
# Uploads (or with --remove, deletes) the demo media objects referenced by
# seed_learntz_demo.sql in the PRIVATE `social-media` bucket.
#
# Usage:
#   supabase/demo/upload_demo_media.sh [--remove] [--remote]
#   --remote  targets the linked project instead of local (requires
#             `supabase link`); default is the local stack.
#
# Objects are generated, license-clean assets committed under
# supabase/demo/assets/ (see generate_demo_video.swift). Paths match the
# seed rows: learners/<demo learner id>/demo_*.
set -euo pipefail

cd "$(dirname "$0")/../.."
ASSETS="supabase/demo/assets"

remove=0
remote_flag=()
for arg in "$@"; do
  case "$arg" in
    --remove) remove=1 ;;
    --remote) remote_flag=(--remote) ;;
    *) echo "unknown arg: $arg" >&2; exit 2 ;;
  esac
done

# storage_path -> local file
pairs=(
  "learners/40000000-0000-4000-8000-000000000002/demo_fraction_numberline.jpg|$ASSETS/demo_fraction_numberline.jpg"
  "learners/40000000-0000-4000-8000-000000000001/demo_reading_corner.jpg|$ASSETS/demo_fraction_practice.jpg"
  "learners/40000000-0000-4000-8000-000000000001/demo_reading_aloud.jpg|$ASSETS/demo_fraction_numberline.jpg"
  "learners/40000000-0000-4000-8000-000000000010/demo_fractions.mp4|$ASSETS/demo_fractions.mp4"
  "learners/40000000-0000-4000-8000-000000000010/demo_fractions_poster.jpg|$ASSETS/demo_fractions_poster.jpg"
)

for pair in "${pairs[@]}"; do
  path="${pair%%|*}"
  file="${pair##*|}"
  if [[ "$remove" == 1 ]]; then
    if [[ ${#remote_flag[@]} -gt 0 ]]; then
      supabase storage rm --experimental "ss:///social-media/$path" "${remote_flag[@]}" || true
    else
      supabase storage rm --experimental "ss:///social-media/$path" || true
    fi
    echo "removed $path"
  else
    [[ -f "$file" ]] || { echo "missing asset: $file (run generate_demo_video.swift first)" >&2; exit 1; }
    if [[ ${#remote_flag[@]} -gt 0 ]]; then
      supabase storage cp --experimental "$file" "ss:///social-media/$path" "${remote_flag[@]}"
    else
      supabase storage cp --experimental "$file" "ss:///social-media/$path"
    fi
    echo "uploaded $path"
  fi
done

echo "done."
