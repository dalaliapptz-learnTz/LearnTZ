# Social Network — Phase 1 Implementation Notes

**Date:** 10 December 2026
**Status:** Implemented locally on `release/annual-learner-progression` (commit
`b080ed9` for Phase 1; Phase 1.1 on top, uncommitted at time of writing).
**Scope:** People‑You‑May‑Know discovery, the connection‑request lifecycle, and
the Phase 1.1 privacy/country readiness follow‑up (configurable geography,
default‑OFF discovery, parent‑only hashed contact matching).

This document is the implementation companion to
`docs/social_network_phase0_audit.md` (which contains the Phase 0 inventory,
Phase 1 delivery record in §5, and the Phase 1.1 audit delta in §6).

---

## 1. Phase 1 — discovery & connection lifecycle

Migration: `supabase/migrations/20261210000000_phase1_discovery_and_connection_lifecycle.sql`

### 1.1 Data model

| Object | Purpose |
|---|---|
| `social_discovery_preferences` | One row per learner: `show_me_in_discovery`, `allow_recommendations`, `max_recommendations`, timestamps. |
| `social_connection_requests` | Request lifecycle with `normalized_pair_key` + partial unique index (one pending row per unordered pair). |
| `social_rate_limits` | Fixed‑window counters keyed by (learner, action, window). |

### 1.2 RPCs

| RPC | Behavior |
|---|---|
| `get_people_you_may_know(p_viewer_learner_id, p_session_token, p_limit)` | Scores candidates (shared communities ×3, shared grade ×2, shared school ×2, shared country ×1, shared interests ×1); excludes blocked/followed/requested pairs; requires `can_view_social_profile_as_learner`. |
| `request_social_connection(...)` | Self/duplicate/blocked/visibility checks + rate limit (10 per aligned 300s bucket). |
| `approve_social_connection` / `reject_social_connection` / `cancel_social_connection` | Lifecycle transitions; approval inserts mutual `learner_follows` rows atomically. |
| `get_pending_connection_requests` / `get_sent_connection_requests` | Inbox/outbox lists. |
| `get_social_discovery_preferences` / `update_social_discovery_preferences` | Preference read/write (null = keep current). |
| `enforce_social_rate_limit(learner, action, max, window_seconds)` | Internal fixed‑window limiter (aligned epoch buckets). |

### 1.3 Flutter surface

- **Models** (`social_models.dart`): `SocialDiscoveryPreferences`,
  `DiscoverySignals`, `SuggestedLearner`, `SocialConnectionRequest`.
- **Repository** (`social_repository.dart`): 9 RPC wrappers, all
  session‑token aware with `?param` null‑omission for PostgREST.
- **Providers** (`social_providers.dart`): `socialDiscoveryPreferencesProvider`,
  `peopleYouMayKnowProvider`, `pendingConnectionRequestsProvider`,
  `sentConnectionRequestsProvider`.
- **Screen**: `PeopleYouMayKnowScreen` at `/social/people` (Suggested /
  Requests / Discovery tabs); session‑based learners are read‑only.

### 1.4 Validation (Phase 1, as recorded)

- pgTAP `phase1_discovery_and_connections` (42) + identity/challenge suites → 96/96.
- `flutter test` → 342/342.

---

## 2. Phase 1.1 — privacy & country readiness

Migration: `supabase/migrations/20261211000000_phase1_1_privacy_country_readiness.sql`
(on top of `b080ed9`; local only — not pushed, not applied to hosted).

### 2.1 Task A — configurable administrative geography (DB‑driven)

- `administrative_area_levels(country_code, level_code, display_name,
  parent_level_code, depth, is_discovery_level, is_enabled)` — seeded for
  TZ/KE/UG/RW/BI/SS (3 levels each). **Flutter never hardcodes hierarchies**;
  it renders whatever levels the DB returns for the learner's country.
- `administrative_areas` — parent‑child tree; a `BEFORE INSERT/UPDATE` trigger
  enforces: root levels have no parent, child levels require a parent, parent
  country must match, parent level must be the configured parent level, parent
  depth exactly one above child.
- `schools.administrative_area_id` (optional) with a same‑country trigger.
- `learner_administrative_assignments` — one row per (learner, level), set
  **only by an authorized parent/guardian or super‑admin** via
  `set_learner_administrative_assignment`. Learner session tokens are rejected
  (after `can_access_social_learner` validation, then an explicit 42501).
- Helpers: `administrative_area_ancestor_ids`, `learner_administrative_area_ids`
  (explicit assignments ∪ school area ∪ ancestors — never device/GPS derived).
- Read RPCs `get_administrative_area_levels` / `get_administrative_areas` are
  granted to `anon` + `authenticated` (public reference data, `is_enabled` only).
- Assignment read-back (follow-up migration
  `20261212000000_phase1_1_geography_assignment_read.sql`):
  `get_learner_administrative_assignments(learner_id, session_token)` guarded
  by `can_access_social_learner`, authenticated-only; returns each explicit
  assignment **with its ancestor chain** so the picker preloads every level
  (e.g. a saved district also shows its region). Writes remain parent-only.
### 2.2 Task B — default‑OFF district/regional discovery

- `social_discovery_preferences` gains `allow_district_discovery` /
  `allow_regional_discovery` (default `false`); existing rows are flipped to
  `show_me_in_discovery = false, allow_recommendations = false` and those
  columns' defaults become `false`.
- `get_social_discovery_preferences`: missing row ⇒ all OFF (never discoverable).
- `update_social_discovery_preferences` is now 7‑arg
  `(uuid, boolean, boolean, integer, boolean, boolean, text)`; null = keep
  current (or OFF on first insert). The Phase 1 5‑arg version is dropped.
- `get_people_you_may_know` rewritten:
  - missing viewer prefs or `allow_recommendations = false` ⇒ `[]`;
  - candidates require an explicit prefs row with `show_me_in_discovery = true`
    (inner join — no COALESCE‑to‑visible);
  - same‑country isolation preserved;
  - **district signal** (depth ≥ 1 discovery level): +2 score and
    `signals.shared_district` name only when **both** parties opted in;
  - **region signal** (depth 0): +1 and `signals.shared_region` only when both
    opted in. Only display names are ever returned — no addresses, no GPS.

### 2.3 Task C — parent‑only hashed phone contact matching

- **Consent‑first, revocable:** `parent_contact_matching_consent`
  (`not_given`/`granted`/`withdrawn`). `get_my_contact_matching_consent`
  defaults to `not_given`; `grant_contact_matching_consent(version)`;
  `withdraw_contact_matching_consent()` **deletes** the caller's uploaded
  hashes and all suggestions in both directions.
- **Server‑side account index:** `parent_phone_hashes` is populated by trigger
  from `parent_accounts.phone_number` via `normalize_and_hash_phone`
  (digits‑only SHA‑256 hex). The table has **no grants** — hashes are never
  exposed to any API role.
- **Client sync:** `sync_contact_hashes(p_hashes text[])` requires consent and
  rejects anything that is not `^[0-9a-f]{64}$` (raw numbers ⇒ 22023). Only
  digests leave the device; entry is **manual only** — no address‑book access,
  permission, plugin, or harvesting anywhere.
- **Opaque suggestions:** matches join uploads → `parent_phone_hashes` →
  consented parents in the same country (self excluded). Stored in
  `parent_contact_match_suggestions`; `get_contact_match_suggestions` returns
  only `matched_parent_user_id`, `matched_country_code`, `match_type`,
  `created_at` — no phone numbers, hashes, or names.
- All contact RPCs require an active parent (`assert_active_parent()`:
  `has_role('parent')` + `parent_accounts` row). Learner sessions have no
  parent auth and cannot participate.

### 2.4 Task D — no GPS guarantee

Verified and test‑enforced: no latitude/longitude/GPS/geohash/coordinate
columns in the geography/social schema; Android manifest declares only
`INTERNET`; no iOS target dir, location plugin, permission, or code path was
added. Geography is parent‑provided administrative names only.
### 2.5 Flutter surface (Phase 1.1)

- `SocialDiscoveryPreferences`: district/regional flags (defaults OFF everywhere,
  missing JSON keys ⇒ false).
- `DiscoverySignals.sharedDistrict/sharedRegion` → “Same district: …” /
  “Same region: …” labels.
- `normalizePhoneForHashing` / `hashPhoneForContactMatching` (SHA‑256 hex;
  parity vectors pinned in tests:
  `sha256('255711000001') = 8700a89f…ec6f`,
  `sha256('254712345678') = 7132104d…9090`).
- Repository: geography + consent/sync/suggestions/withdraw methods;
  `updateDiscoveryPreferences` is 7‑arg (null = keep/OFF);
  `setLearnerAdministrativeAssignment` deliberately exposes **no** session‑token
  parameter. `syncContactHashes` validates `^[0-9a-f]{64}$` client‑side and
  throws `ArgumentError` before any server call.
- Providers: `administrativeAreaLevelsProvider`, `administrativeAreasProvider`
  (per country/level/parent), `contactMatchingConsentProvider`,
  `contactMatchSuggestionsProvider`.
- UI: district/regional opt‑in switches + generic DB‑driven area picker in the
  Discovery tab; parent‑only `ContactMatchingScreen` at
  `/social/contact-matching` (manual entry, on‑device hashing, consent switch,
  opaque suggestions).

### 2.6 Validation (Phase 1.1)

- `supabase db reset`: clean (local).
- pgTAP `phase1_1_privacy_country_readiness` — **68/68 pass**, covering schema,
  RLS/grants, seeded levels, defaults‑OFF, hierarchy/cross‑country validation,
  learner‑token rejection, missing‑prefs behaviour, both‑party district gating
  and opt‑out suppression, contact consent/sync/withdrawal (incl. deletion),
  raw‑number rejection, suggestion opacity, and hash parity. (Debugging note:
  learner fixtures must upsert `profile_visibility` — the auto‑provisioning
  trigger creates profiles with the `school_only` default, which correctly
  fails cross‑learner visibility.)
- Phase 1 pgTAP updated for the 7‑arg signature; identity suite passes.
- Dart: `social_models_phase1_1_test.dart` + `social_repository_phase1_1_test.dart`
  (client‑side hash‑only guard proven — no server call with raw numbers).
- Full totals reported in the delivery summary / audit §6.

### 2.7 Explicit non‑goals / constraints honoured

- No GPS/precise location/address collection of any kind.
- No hardcoded country hierarchies in Dart.
- No address‑book access or contact harvesting; manual entry only.
- Discovery defaults OFF end‑to‑end (DB, RPC, Dart models, UI).
- No weakening of RLS/RPC grants/session‑token auth.
- Nothing deployed to hosted Supabase; nothing pushed; secrets untouched;
  `b080ed9` preserved as the parent commit.