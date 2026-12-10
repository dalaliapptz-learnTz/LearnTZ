# LearnTZ Social Network — Phase 1 Implementation Notes

**Branch:** `feature/social-phase1-identity-privacy`  
**Scope:** Identity, privacy, safe discovery, approved connection requests and rate limiting  
**Status:** Implementation branch created; validation and review required  
**Production:** Not deployed; no production database or main-branch changes

## Delivered in this branch

### Database migration

`supabase/migrations/20261210000100_social_phase1_discovery_connections_rate_limits.sql`

Adds:

- `social_discovery_preferences`: opt-in discovery and guardian-controlled connection preferences.
- `social_rate_limit_buckets`: private fixed-window counters.
- Parent-only preference update RPC.
- Session/parent-authorized preference read RPC.
- `get_people_you_may_know`: same-country, opted-in, school/subject-based suggestions.
- Explicit pending connection request lifecycle:
  - `request_social_connection`
  - `get_social_connection_requests`
  - `approve_social_connection`
  - `reject_social_connection`
  - `cancel_social_connection_request`
  - `remove_social_connection`
- Compatibility behavior for `toggle_follow_learner`: a new follow creates a pending request rather than silently activating a follow.
- Internal atomic rate limiter for discovery and outbound connection requests.

### Privacy and authorization decisions

- Discovery is disabled by default for existing and new learners.
- Only an authorized parent/guardian or Super Admin can change discovery preferences.
- Learner sessions can read preferences and use discovery/request RPCs only when the server validates the session.
- A suggested learner must independently opt into discovery.
- Suggestions are limited to the same country and permitted school/subject overlap.
- Only minimal display identity is returned.
- Private profiles are not suggested.
- Same-school profile visibility is enforced through the existing social visibility helper.
- Blocks in either direction suppress suggestions and prevent connection requests.
- Both learners must have connection requests enabled; the existing profile-level follower-request control must also permit requests.
- Connection requests remain pending until approved by the target learner or authorized parent/guardian.
- No phone contacts, phone numbers, exact GPS coordinates or continuous location are used.
- Direct reads of discovery preferences and rate-limit buckets are revoked from API roles.

### Flutter

Added:

- `social_discovery_models.dart`
- Repository methods for preference read/update, discovery, connection requests, approvals, rejections and cancellations.
- Riverpod providers for preferences, suggestions and incoming/outgoing requests.
- `SocialDiscoveryScreen` with guardian-controlled settings, suggestions and request management.
- `/social/discover` route registration. The in-app navigation entry point is intentionally deferred until it can be wired through the established AppNavigator rather than introducing a feature-level GoRouter push.
- Child-session routing allowance for the discovery screen; privacy settings remain read-only in child session mode.

### Tests

Added:

- `supabase/tests/social_phase1_discovery_connections.test.sql`
- Repository fake-server tests for new RPC request/response contracts.

The pgTAP test currently contains 21 structural, privilege and unauthenticated-denial assertions. It does not replace full positive-path tests using parent, guardian and independent learner fixtures.

## Validation still required

The GitHub connector used to author this branch cannot run the project's local Flutter or Supabase test commands. No test is represented as passing solely because its file was committed.

Before merge:

1. Run `supabase db reset` against a disposable local database and confirm all migrations apply.
2. Run the new pgTAP file and existing Phase 1–3 social security suites.
3. Add positive-path pgTAP fixtures covering parent and learner-session discovery, both-party opt-in, same-school visibility, subject-interest matching, blocks, pending/approve/reject/cancel, and rate-limit exhaustion.
4. Run `flutter analyze`.
5. Run `flutter test test/features/social/social_repository_test.dart`.
6. Run social widget tests and verify the new discovery screen in parent-managed and independent learner modes.
7. Wire the discovery route into the established AppNavigator and verify push/pop behavior; this branch deliberately does not add a feature-local navigation push.
8. Compare live schema only in a read-only operation before any deployment.

## Known follow-up items

- Add notification events for incoming connection requests and decisions, after verifying the existing notification event schema and parent delivery preferences.
- Define a retention/cleanup job for expired rate-limit buckets.
- Add an atomic lock/serialization strategy for concurrent duplicate requests if production load testing shows contention or race conditions.
- Add abuse monitoring and moderation escalation for repeated unwanted requests.
- Add positive-path and adversarial pgTAP tests before merge.
- Confirm existing production follow relationships are not unintentionally treated as mutual friendships; the model remains a one-way follow requiring target approval.

## Deployment safety

This branch contains source files only. It has not been merged, deployed, or applied to hosted Supabase. Do not run `supabase db push --linked` or otherwise apply the migration to production without a separate explicit deployment authorization and successful staging validation.
