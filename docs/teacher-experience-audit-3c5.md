# Teacher Experience Audit — Increment 3C.5

Localization, accessibility & release-readiness audit of the Teacher
Experience (onboarding, Home, My Lessons, Profile). This is a
stabilization increment: no new teacher functionality, no backend or
schema changes, no migrations.

## Baseline (verified before editing)

- Branch: `release/annual-learner-progression`
- HEAD includes `defb64b` (Increment 3C.4 closure) as ancestor.
- 3C.2 (workflow clarity), 3C.3 (multi-scope authoring), 3C.4
  (dashboard aggregation) artefacts present and untouched in behavior.
- Pre-existing unrelated modifications/untracked artefacts preserved
  (`.widget_preview/`, `third_party/video_thumbnail/android/.gradle/`).
- No commit, push, deploy, or production access.

## Method

Empirical audit: widget probes at 320px width with 2.0× text scale in
EN/SW, hit-target measurement of `AppButton` sizes, WCAG contrast
computation for every teacher text/background pair, semantics-tree
inspection, and ARB key parity checks (EN/SW placeholders verified).

## Defects found and fixed

| # | Defect | Evidence | Fix |
|---|--------|----------|-----|
| 1 | Lesson "updated" dates always rendered English months (`05 Mar 2026`) even in Kiswahili | Probe: SW lessons showed `05 Mar 2026`, never `05 Mac 2026` | `DateFormat.yMMMd(locale)` in `teacher_lessons_screen.dart` + `teacher_dashboard_sections.dart` (3C.5) |
| 2 | Onboarding overflowed by 264px at 320px / 2.0× scale (EN and SW) | Probe P7/P10/P11: overflow only at 2.0×, locale-independent | `AppProgressBar` label wrapped in `Flexible` (`app_progress.dart`) |
| 3 | `AppDialog` action row overflowed horizontally at 320px / 2.0× | Probe P12: 17px … 706px overflows (h+v) | Actions `Row` → `Wrap`; dialog body wrapped in `SingleChildScrollView` (`app_dialog.dart`) |
| 4 | `AppButton.sm` (36dp) / `md` (44dp) hit areas below the 48dp WCAG 2.5.8 minimum; the previous wrapper enforced layout height only, not the tap area | Probe P3: InkWell heights ≤36/44dp despite the comment claiming 48dp | Transparent 48dp hit container around the visual token-height box (`app_button.dart`) |
| 5 | `AppTextField` hint at 0.7 alpha measured 2.72:1 (AA fail) | Contrast computation | Full-strength `textSecondary` (4.76:1 on white) (`app_text_field.dart`) |
| 6 | Password visibility toggle had no accessibility label | Code inspection (unlabelled `IconButton`) | State-following tooltip `Show/Hide password` (`app_text_field.dart`) |
| 7 | Profile avatar announced initials only to screen readers | Semantics probe P8 | Optional `semanticLabel` on `AppAvatar`; teacher full name passed at the profile call site (`app_avatar.dart`, `teacher_profile_screen.dart`) |

## Verified clean (no change needed)

- Home, Lessons, Profile (incl. edit mode): no overflow at 320px / 2.0×
  in EN or SW (probes P4–P6, P9 + permanent tests).
- Scope picker and specialisation tiles: no overflow at 320px / 2.0×
  with longest SW catalogue names.
- All badge/button text pairs pass WCAG AA (≥4.5:1): primary 8.86,
  secondary 5.02, destructive 4.83, success 8.30, warning 8.15,
  error 8.20, info 8.24, neutral 9.45.
- `textSecondary` on white/background passes (4.76 / 4.55); tinted
  surfaces in teacher UI use `textPrimary`/`errorText`/`primary700`
  (all ≥8:1), so no token changes were required.
- Disabled-state `neutral400` text (2.56:1) is exempt under WCAG 1.4.3.
- No hardcoded user-facing strings in teacher lib code; all visible
  text flows through `AppLocalizations`. EN/SW ARB placeholder types
  match for every teacher key.
- No app-level textScaler clamp: system font scaling is honored.
- Existing semantics already present and retained: status badges,
  suspended banner container label, lesson-row container labels,
  capability-gated actions, loading-state label, onboarding progress
  label (`Step X of Y: …`).

## Tests added (3C.5 group)

- `teacher_screen_states_test.dart` (+12 tests): localized dates
  EN/SW (lessons + dashboard), 320px/2.0× no-overflow for onboarding
  (EN/SW + profile step), Home, Lessons, Profile + edit (SW),
  `AppButton` sm/md hit height ≥48dp, avatar full-name semantics.
- `components_test.dart` (+2 tests): `AppDialog` wrap + scroll at
  320px/2.0× (confirm still tappable after scroll), password-toggle
  tooltip follows state.
- One legacy assertion updated: `contains('05')` →
  `contains('Mar 5, 2026')` for the new `yMMMd` format.

## Verification

- `dart analyze` on all touched files: no issues. (3 pre-existing
  infos in `lib/features/enterprise/` are unrelated and untouched.)
- Teacher + design-system suites: 150/150 passed.
- Full app suite: **742/742 passed**.

## Known limitations (documented, out of scope)

- `DateFormat.yMMMd('sw')` relies on intl's bundled `sw` data; a
  defensive `en` fallback guards against a missing locale bundle.
- Dark/high-contrast themes: `themeMode` is pinned to light in
  `app.dart` (pre-existing); contrast figures above are for the light
  canonical palette.
- `AppButton` long labels still shrink via `FittedBox.scaleDown`
  (pre-existing behavior, unchanged).
