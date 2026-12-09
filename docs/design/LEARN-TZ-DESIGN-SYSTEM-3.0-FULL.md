# LearnTZ Design System 3.0 — Calm & Modern
## Full Product UI/UX Standards | Light Blue Edition

**Status:** Approved visual direction; implementation specification  
**Version:** 3.0  
**Product:** LearnTZ — Learn Anywhere, Anytime  
**Reference:** User-provided Alibaba mobile product-detail screenshot, interpreted for an education and social-learning product  
**Platforms:** Flutter Android/iOS, tablet, web and administration interfaces  
**Audience:** Learners, parents/guardians, teachers, country teams and platform administrators

---

# 1. Purpose and design vision

LearnTZ Design System 3.0 establishes one coherent visual language for the complete LearnTZ ecosystem. It replaces visually noisy, overly colourful interfaces with a calm, modern, content-first experience.

The product should feel like a polished international technology platform: approachable for children, reassuring for parents, efficient for teachers and credible for administrators.

**Core principle: Let the content bring the colour; let the interface bring the calm.**

The interface must help users understand where they are, what matters, and what action to take next. It must not compete with lessons, learner work, photos, videos, posts or progress information.

## 1.1 Design goals

1. Reduce visual fatigue caused by excessive saturated colours, gradients, shadows and competing cards.
2. Establish predictable layouts and reusable components across every product area.
3. Make learning content and social participation the primary visual focus.
4. Improve readability, accessibility and one-handed mobile use.
5. Preserve LearnTZ's academic identity while adopting a lighter, friendlier blue accent.
6. Support country-specific curriculum and family contexts without creating separate visual systems.
7. Provide a practical design and engineering contract that all contributors can follow.

## 1.2 Non-goals

- This is not a backend, database or business-logic redesign.
- It does not author curriculum content or grant rights to third-party curriculum materials.
- It does not require every screen to use cards.
- It does not imitate another platform pixel-for-pixel.
- It does not introduce new product features merely to make a screen look busy.

---

# 2. Visual identity

## 2.1 Brand personality

LearnTZ should feel:

- Calm, not dull.
- Friendly, not childish.
- Premium, not decorative.
- Educational, not institutional.
- Social, not noisy.
- Confident, not visually aggressive.
- Consistent, not repetitive.

## 2.2 Reference interpretation

The Alibaba reference provides useful layout lessons:

- White-dominant page surfaces.
- Clear top-level navigation and action placement.
- Compact information groups separated by whitespace and subtle dividers.
- Strong product/content imagery.
- Simple typography hierarchy.
- Clear primary action.
- Secondary information presented without competing for attention.

LearnTZ adapts these patterns to learning journeys, social posts, lessons, Shorts, family progress and teacher communities. Commerce-specific patterns such as supplier details, order protection and purchase bars are not copied.

## 2.3 Visual hierarchy

Use this order of importance:

1. The user's current task or learning content.
2. The primary action for that task.
3. Supporting context and progress.
4. Secondary actions.
5. Decorative details (only when they communicate useful meaning).

Do not make every section equally prominent.

---

# 3. Colour system — Light Blue Edition

## 3.1 Colour strategy

The interface is neutral-first. White and very light grey form the majority of the screen. Blue identifies LearnTZ and important interactive elements. Supporting colours communicate semantic states only.

Recommended visual balance:
- Approximately 85–90% neutral surfaces.
- Approximately 8–12% brand and interactive accents.
- A small remainder for semantic status indicators and meaningful media accents.

These percentages are design guidance, not a per-screen technical quota.

## 3.2 Brand and neutral tokens

| Token | Hex | Usage |
|---|---|---|
| Brand blue / primary accent | #3B82D6 | Active navigation, links, focus and selected controls |
| Accessible action blue | #2563EB | Filled primary actions when white text is used |
| Deep academic blue | #0F4C81 | Occasional brand emphasis and high-contrast brand detail |
| Pale blue surface | #EAF2FF | Selected/active soft backgrounds |
| Very pale blue | #F4F8FF | Subtle information or selected surfaces |
| Page canvas | #F7F8FA | Main app background |
| Surface | #FFFFFF | Cards, sheets, dialogs and content surfaces |
| Border/divider | #E5E7EB | Quiet separation |
| Primary text | #172033 | Main headings and body text |
| Secondary text | #64748B | Metadata, captions and helper text |

**Accessibility note:** #3B82D6 is the light brand accent, not an automatic white-text button colour. Use #2563EB or another verified darker action token when white text is required. Do not reduce contrast to preserve a colour preference.

## 3.3 Neutral scale

| Token | Hex |
|---|---|
| Neutral 50 | #F7F8FA |
| Neutral 100 | #F1F3F5 |
| Neutral 200 | #E5E7EB |
| Neutral 300 | #D1D5DB |
| Neutral 400 | #9CA3AF |
| Neutral 500 | #6B7280 |
| Neutral 600 | #4B5563 |
| Neutral 700 | #374151 |
| Neutral 800 | #1F2937 |
| Neutral 900 | #172033 |
| White | #FFFFFF |

## 3.4 Semantic supporting colours

| Meaning | Foreground | Soft background | Approved use |
|---|---|---|---|
| Success | #15803D | #DCFCE7 | Correct answers, completed tasks, successful operations |
| Warning | #B7791F | #FEF3C7 | Pending actions, caution, approaching deadlines |
| Error/danger | #DC2626 | #FEE2E2 | Errors, failed actions, destructive warnings |
| Information | #2563EB | #DBEAFE | Helpful guidance, tips and informational messages |
| Achievement | #B7791F | #FFF8E7 | Earned milestones, trophies and exceptional recognition |

Purple and teal are not part of the everyday interface palette. They may only be introduced through a documented product need and design-system review.

## 3.5 Colour governance

- Never assign a different saturated colour to each dashboard card.
- Never use semantic colours as decoration.
- Do not use gradients for ordinary buttons, cards or page backgrounds.
- Do not use bright coloured containers behind every icon.
- Use pale semantic backgrounds with readable foreground text.
- Colour must not be the only way to communicate a state; add labels, icons or text.
- Keep country branding in country metadata and approved identity areas. Country configuration must not recolour the entire interface unpredictably.
- Avoid arbitrary opacity changes that make text or controls inaccessible.

---

# 4. Typography

## 4.1 Font families

Preferred:
- Headings: Plus Jakarta Sans.
- Body and dense interface text: Inter.

If a font cannot be loaded reliably, use a consistent platform sans-serif fallback. Do not mix multiple decorative font families.

## 4.2 Type scale

| Style | Size | Weight | Typical use |
|---|---:|---:|---|
| Display | 30–32 px | 700 | Rare page hero or major welcome |
| H1 | 26–28 px | 700 | Page title |
| H2 | 22–24 px | 700 | Main section heading |
| H3 | 18–20 px | 600–700 | Card/section title |
| Body large | 16–18 px | 400–500 | Important content |
| Body | 14–16 px | 400 | Default reading text |
| Label | 13–14 px | 500–600 | Controls and metadata |
| Caption | 12 px minimum target | 400–500 | Supporting metadata |

Use line height around 1.45–1.6 for body text and around 1.2–1.3 for headings. Do not shrink text merely to fit a crowded layout. Allow wrapping and responsive layout.

## 4.3 Typography rules

- Use sentence case for headings and buttons.
- Use boldness and spacing—not colour—to establish most hierarchy.
- Avoid long paragraphs in dashboard cards.
- Avoid all-caps labels except short, deliberate metadata.
- Support system text scaling and large accessibility text.
- Do not truncate essential learning instructions or assessment content.

---

# 5. Layout, spacing and surfaces

## 5.1 Spacing scale

Use an 8-point base grid.

| Token | Value |
|---|---:|
| XS | 4 px |
| SM | 8 px |
| MD | 12 px |
| LG | 16 px |
| XL | 24 px |
| 2XL | 32 px |
| 3XL | 48 px |

The 8-point grid is the alignment foundation; 4 px is allowed for fine adjustments.

## 5.2 Screen margins

- Mobile content margin: normally 16 px.
- Wider mobile/tablet: 20–24 px where appropriate.
- Desktop content: use a readable max-width rather than stretching paragraphs across the full screen.
- Respect device safe areas, system bars, keyboard insets and navigation bars.

## 5.3 Corner radii

| Token | Value | Use |
|---|---:|---|
| Small | 6 px | Small tags and compact controls |
| Medium | 8 px | Inputs and standard buttons |
| Large | 12–16 px | Content cards and media |
| Extra large | 20 px | Sheets and major feature surfaces |
| Full | 999 px | Avatars and pills |

Avoid excessive pill-shaped controls. Use full rounding only when it helps identify a chip, avatar or compact status.

## 5.4 Borders and shadows

- Prefer a 1 px neutral border over a visible shadow.
- Default card elevation is zero.
- Use a subtle shadow only when elevation communicates layering, such as a floating menu or bottom sheet.
- Avoid nested cards. Do not put a card inside another card unless the content relationship genuinely requires it.
- Use whitespace and dividers to group content.

## 5.5 Card policy

Cards are optional layout tools, not the default wrapper for every item.

Use a card when:
- A group needs a clear boundary.
- An item is independently actionable.
- Content needs separation from a busy background.

Prefer a plain section with heading and divider when:
- Items are part of one continuous list.
- A card would add visual weight without improving comprehension.
- Several cards would create a mosaic of boxes.

---

# 6. Iconography and imagery

## 6.1 Icons

- Use one consistent Lucide-style icon family.
- Standard sizes: 16, 20, 24 and 28 px.
- Keep stroke weight consistent.
- Use brand blue for active/selected icons; neutral grey for inactive icons.
- Use semantic colours only when the icon communicates a semantic state.
- Pair unfamiliar icons with text labels.
- Do not use emoji as a replacement for core interface icons.

## 6.2 Images and media

- Images and video are allowed to provide the visual energy of the product.
- Use consistent aspect ratios within each content type.
- Crop images intentionally; do not stretch.
- Preserve faces and key learning objects when cropping.
- Use neutral placeholders and skeletons while media loads.
- Avoid decorative stock illustrations on every screen.
- Use illustrations for onboarding, empty states or meaningful learning explanations—not as filler.

---

# 7. Components and interaction standards

## 7.1 Buttons

**Primary**
- Accessible blue fill.
- Verified text contrast.
- Clear action label.
- Minimum mobile height 48 px.

**Secondary**
- White or neutral surface.
- Subtle border.
- Dark readable text.

**Text/tertiary**
- No heavy container.
- Brand blue text for links and low-emphasis actions.

**Destructive**
- Semantic red, used only for destructive actions.
- Require confirmation for consequential operations.

Avoid multiple competing primary buttons in one section.

## 7.2 Inputs

- White fill on neutral canvas.
- Subtle border at rest.
- Brand blue focus indicator.
- Clear labels above or within the field.
- Visible validation text and error state.
- Support large text, keyboard navigation and screen readers.
- Do not rely on placeholder text as the only label.

## 7.3 Chips and badges

- Use pale neutral or pale blue surfaces.
- Keep labels short.
- Use status colours only for status.
- Achievement gold is reserved for earned recognition.
- Avoid rainbow badge collections in ordinary navigation.

## 7.4 Progress indicators

- Use blue for neutral progress.
- Use green only when indicating success or completion.
- Always show a numeric or textual equivalent where meaningful.
- Do not use a different progress colour for every subject.

## 7.5 Dialogs and bottom sheets

- Use white surfaces in light mode.
- Clear title, concise explanation and explicit actions.
- Keep destructive action visually distinct.
- Respect keyboard and safe-area insets.
- Avoid unnecessarily tall modal forms.

## 7.6 Loading, empty and error states

- Loading: neutral skeletons or understated progress indicators.
- Empty: concise explanation and one useful next action.
- Error: plain-language explanation, recovery action and semantic error styling.
- Offline: persistent but unobtrusive connectivity status and clear sync state.
- Never leave a blank screen without context.

---

# 8. Navigation architecture and visual rules

The visual system must respect the established centralized AppNavigator architecture.

- Use AppNavigator for forward and back navigation.
- Push for ordinary in-app forward navigation.
- Back pops exactly one route.
- Use fallback only at a stack root.
- Reserve stack-reset navigation for intentional completed-flow transitions such as authentication, onboarding, role changes and sign-out.
- Do not create feature-specific competing navigation systems.

## 8.1 Mobile navigation

- Use a compact top app bar for page identity and global actions.
- Use a stable bottom navigation for the main destinations appropriate to the active role.
- Keep active state blue and inactive states neutral.
- Keep labels visible where space allows.
- Do not give every navigation destination a different colour.
- Keep navigation consistent across screens within a role.

## 8.2 Tablet and desktop

- Use navigation rail or sidebar when it improves navigation clarity.
- Keep content width readable.
- Use multi-column layouts only when they improve task completion.
- Avoid simply stretching mobile cards across a desktop screen.

---

# 9. Role-based experience standards

The visual language is shared; the information architecture adapts to role and permissions.

## 9.1 Learner experience

Key screens:
- Home dashboard.
- Subject and curriculum navigation.
- Lesson detail and lesson player.
- Practice Centre.
- Revision Centre.
- Mock Exams.
- Study Library.
- Shorts.
- Achievements and progress.
- Learner profile.
- Social feed and communities.

Learner home hierarchy:
1. Greeting and current learner identity.
2. One clear continue-learning action.
3. Small progress summary.
4. Recommended learning content.
5. Current tasks or upcoming activities.
6. Achievements and community highlights.

Avoid turning the learner home into a grid of brightly coloured feature cards.

## 9.2 Parent experience

Key screens:
- Family dashboard.
- Child switcher.
- Child progress and learning history.
- Recommendations and areas for improvement.
- Family members and guardian access.
- Subscription and billing.
- Notifications and settings.

Parent dashboard hierarchy:
1. Family identity and learner switcher.
2. Selected child's progress overview.
3. Learning activity and completion.
4. Areas needing support.
5. Recommended next steps.
6. Family and subscription information.

Respect cross-country learner context and the existing single family billing-country rules. The visual redesign must not alter entitlement or billing logic.

## 9.3 Teacher experience

Key screens:
- Teacher dashboard.
- Teacher profile.
- Communities.
- Posts and discussions.
- Resource creation and submission.
- Resource review status.
- Learner/community engagement.

Use the same neutral surfaces and blue actions. Review states should use semantic labels and status colours, not decorative colour blocks.

## 9.4 Social network

Key screens:
- Feed.
- Post composer.
- Comments and reactions.
- Learner and teacher profiles.
- Communities and groups.
- Following and followers.
- Notifications.
- Challenges and leaderboards.
- Shared learning resources.

Social feed principles:
- Neutral background and white post surface.
- User identity and timestamp are compact.
- Text is easy to read.
- Photos/video receive visual priority.
- Like, comment and share controls are restrained.
- Reaction colours belong to reaction semantics, not the whole post card.
- Avoid bright background colours for ordinary posts.
- Moderation and child-safety actions must remain clear and accessible.

## 9.5 Shorts

- Media is the primary surface.
- Keep controls legible and minimal.
- Provide clear creator identity and follow action.
- Provide an obvious link to the parent lesson and approved curriculum competency.
- Preserve links from lesson to Shorts and Shorts to lesson.
- Show practice or continue-learning actions without cluttering the video.
- Track learning progress consistently with the existing product model.
- Use neutral controls with brand blue for selected or primary actions.

## 9.6 Lesson player and learning activities

- Present lesson title, subject and competency clearly.
- Keep learning content central.
- Use clear progression between explanation, practice and assessment.
- Use green for correct/completed feedback, red for incorrect/error feedback and blue for neutral guidance.
- Do not decorate every learning block with a different colour.
- Preserve offline support and existing lesson/assessment data contracts.

## 9.7 Revision and mock exams

- Prioritise legibility and focus.
- Keep question content on neutral surfaces.
- Use restrained progress indicators.
- Use semantic feedback after submission.
- Clearly distinguish unanswered, answered, marked and submitted states.
- Avoid distracting motion or decorative backgrounds during timed assessments.

## 9.8 Content Studio and Super Admin

- Use a neutral workspace with structured tables, filters and panels.
- Use blue for primary actions and selected navigation.
- Use semantic colours for review, publication, errors and operational states.
- Prefer compact, information-dense layouts with adequate whitespace.
- Preserve permission boundaries, audit trails, approval workflow and curriculum rights controls.
- Do not redesign backend workflows as part of a visual-only change.

---

# 10. Country and curriculum adaptability

LearnTZ must remain a multi-country product within one shared design system.

- Country, currency, curriculum and language are data/configuration—not separate visual themes.
- Shared UI tokens remain consistent across Tanzania, Kenya, Uganda, Rwanda, Burundi, South Sudan and future supported markets.
- Country-specific identity may appear in country selection, curriculum context and relevant labels.
- Do not recolour the whole application for each country.
- Support English and Swahili layouts and text expansion.
- Avoid hardcoded country names, currency symbols or curriculum labels in reusable components.

---

# 11. Light mode, dark mode and accessibility

## 11.1 Light mode

Default direction:
- Canvas: #F7F8FA.
- Surface: #FFFFFF.
- Text: #172033.
- Secondary text: #64748B.
- Borders: #E5E7EB.
- Blue accents: #3B82D6 and pale blue surfaces.

## 11.2 Dark mode

Use a designed charcoal/navy palette, not a mechanical inversion.

| Token | Hex |
|---|---|
| Background | #121A28 |
| Surface | #202B3B |
| Elevated surface | #273548 |
| Border | #354357 |
| Primary text | #F8FAFC |
| Secondary text | #A8B4C5 |
| Blue accent | #8AB4F8 |

Dark mode should preserve semantic meaning and readable contrast.

## 11.3 Accessibility requirements

Target WCAG 2.2 AA where applicable.

- Normal text contrast: at least 4.5:1.
- Large text contrast: at least 3:1.
- Meaningful UI boundaries and graphical indicators: at least 3:1 where required.
- Minimum touch target: 48 logical px on mobile as the LearnTZ design standard.
- Support text scaling.
- Support screen readers and semantic labels.
- Provide visible keyboard focus on web.
- Do not communicate status by colour alone.
- Respect reduced-motion preferences where available.
- Test light and dark modes.
- Ensure disabled controls remain understandable.

Accessibility contrast must take precedence over using a preferred shade with unreadable text.

---

# 12. Motion and feedback

Motion should be purposeful and restrained.

| Motion | Target duration |
|---|---:|
| Fast feedback | 150 ms |
| Standard transition | 250 ms |
| Larger transition | 400 ms |

Rules:
- Prefer fade, subtle scale and short slide transitions.
- Avoid continuous pulsing, bouncing and decorative animations.
- Do not animate every card when a screen loads.
- Avoid motion that delays a user's task.
- Provide reduced-motion alternatives.
- Preserve existing approved Rafiki/Rive and learning animation requirements where relevant; this design system governs surrounding UI, not the educational character's authored animation style.

---

# 13. Responsive behaviour

## 13.1 Breakpoint guidance

| Layout | Width |
|---|---:|
| Compact mobile | up to 359 px |
| Standard mobile | 360–599 px |
| Tablet | 600–1023 px |
| Desktop | 1024 px and above |

These are starting points. Components should respond to available space, not rely only on device labels.

## 13.2 Responsive rules

- Mobile: single-column content, compact navigation and clear primary actions.
- Tablet: use two columns only when the content benefits.
- Desktop: use a sidebar or navigation rail and constrained content width.
- Forms must not become excessively wide.
- Tables should provide responsive alternatives on small screens.
- Media should preserve aspect ratio.
- Avoid horizontal scrolling for primary content.

---

# 14. Design tokens and Flutter implementation contract

## 14.1 Single source of truth

Flutter features must use central design tokens and the central AppTheme. Do not add local palettes or one-off theme files.

Expected areas:
- `lib/core/design_system/tokens/colors.dart`
- Related typography, spacing, radius and component tokens.
- `lib/core/theme/app_theme.dart`
- Shared reusable component library.

The repository's actual directory structure should be verified before creating or moving files.

## 14.2 Engineering rules

- Use theme and semantic tokens rather than hardcoded hex values in feature widgets.
- Keep light and dark themes centrally defined.
- Keep country identity available through existing configuration/extensions without recolouring all controls.
- Preserve Supabase integration and database contracts.
- Preserve Riverpod and existing state management.
- Preserve GoRouter and centralized AppNavigator rules.
- Preserve authentication, role access, entitlements and subscription logic.
- Do not remove or bypass existing curriculum permission gates.
- Avoid unrelated refactors during the visual rollout.
- Do not claim a screen is redesigned until its actual Flutter implementation has changed and been verified.

## 14.3 Component API expectations

Reusable components should accept semantic intent, not arbitrary colour choices. For example:
- Primary/secondary/tertiary/destructive button variants.
- Standard/outlined/flat card variants.
- Success/warning/error/info status variants.
- Standard/compact/large density variants where needed.

Feature screens should not pass custom colours unless a documented exceptional use case has been approved.

---

# 15. Screen design acceptance checklist

A screen is compliant only when:

- [ ] It uses the shared LearnTZ theme and tokens.
- [ ] Neutral surfaces dominate.
- [ ] Blue is used for primary interaction and selected states.
- [ ] Supporting colours have semantic meaning.
- [ ] There are no decorative rainbow card groups.
- [ ] Typography hierarchy is clear.
- [ ] Spacing follows the design scale.
- [ ] Cards are used only when they add structure.
- [ ] Shadows and gradients are restrained.
- [ ] Icons are consistent.
- [ ] Primary actions are obvious.
- [ ] Touch targets meet the 48 px mobile standard.
- [ ] Loading, empty, offline and error states are designed.
- [ ] Light and dark themes are checked.
- [ ] Accessibility contrast is checked.
- [ ] Text scaling and narrow screens are checked.
- [ ] Existing navigation and business logic remain intact.
- [ ] Automated tests and relevant regression tests pass.

---

# 16. Implementation rollout plan

## Phase 0 — Audit and baseline
- Inventory screens, shared widgets and hardcoded colours.
- Identify duplicated themes and inconsistent components.
- Capture current screenshots at representative screen sizes.
- Record baseline tests and known defects.
- Do not remove existing functionality.

## Phase 1 — Design foundation
- Finalise tokens and theme.
- Add semantic colour mapping.
- Standardise typography, spacing, radii and elevation.
- Standardise buttons, inputs, cards, chips, dividers and navigation.
- Add theme previews and token documentation.

## Phase 2 — Reference screens
Redesign and approve:
1. Learner Home.
2. Social Feed.
3. Lesson Player.
4. Parent Dashboard.
5. Teacher/Communities.

These screens become the implementation references for the rest of the product.

## Phase 3 — Learning and social modules
- Subject and curriculum navigation.
- Practice and Revision Centres.
- Mock Exams.
- Study Library.
- Shorts.
- Profiles, posts, comments, reactions and notifications.
- Communities, challenges and achievements.

## Phase 4 — Parent, teacher and admin modules
- Family management and child progress.
- Teacher workspace and resource workflows.
- Content Studio.
- Super Admin.
- Billing and account settings.

## Phase 5 — Quality assurance
- Flutter analyze and test.
- Widget and integration tests.
- Light/dark theme checks.
- Accessibility checks.
- Responsive screenshot review.
- Navigation regression tests.
- Performance and offline-state checks.
- Final review against this document.

## Phase 6 — Controlled release
- Merge only reviewed changes.
- Deploy to staging first.
- Validate representative role and country flows.
- Check production monitoring and rollback readiness.
- Do not deploy a visual redesign directly to production without the established release checks.

---

# 17. Definition of done

The LearnTZ Design System 3.0 rollout is complete when:

1. The central theme and tokens are the single visual source of truth.
2. All major product screens follow the same visual language.
3. No feature module introduces an undocumented palette.
4. Light and dark themes work consistently.
5. Learner, parent, teacher, social and admin experiences have been reviewed.
6. Accessibility and responsive checks are documented.
7. Existing authentication, navigation, curriculum, billing and entitlement behaviour remains intact.
8. Flutter analysis and relevant automated tests pass.
9. Visual regression review has been completed.
10. Implementation documentation and screenshots are updated.

---

# 18. Governance and change control

- The design system is owned centrally, not by individual feature teams.
- A new colour requires a semantic reason and review.
- A new component must reuse existing tokens.
- Feature-specific exceptions must be documented.
- Changes to core tokens require a visual regression review of all major role experiences.
- Designers and developers must update examples and tests when shared components change.
- Product decisions and visual decisions must be kept distinct.
- This document is the authoritative visual standard until a later approved version supersedes it.

## Final design statement

**LearnTZ Calm & Modern — Light Blue Edition**

A bright, neutral-first and content-led social learning experience. White and soft grey create calm. Light academic blue creates identity and direction. Semantic colours communicate meaning. Typography, spacing and content—not decoration—create hierarchy.

**Learn Anywhere, Anytime.**
