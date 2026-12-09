# LearnTZ Design System 3.0 — Calm & Modern

Status: Visual direction approved; shared foundation implementation started.
Reference: User-provided Alibaba mobile product-detail screenshot.
Product identity: Learn Anywhere, Anytime.

## Design intent
A premium, content-first social learning product. The interface should feel calm, clear, familiar and trustworthy. Learning media and user-generated content provide visual energy; interface chrome stays neutral.

## Core palette
- Primary brand blue: #1E3A8A
- Deep academic blue: #0F4C81
- Canvas: #F7F8FA
- Surface: #FFFFFF
- Border/divider: #E5E7EB
- Primary text: #172033
- Secondary text: #64748B

## Semantic accents
- Success: #15803D; pale surface #DCFCE7
- Warning: #B7791F; pale surface #FEF3C7
- Error: #DC2626; pale surface #FEE2E2
- Information: #2563EB; pale surface #DBEAFE
- Achievement gold: #B7791F; use only for earned milestones.
Purple and teal are not part of the everyday application palette.

## Usage rules
1. White and neutral grey dominate page and card surfaces.
2. Brand blue identifies primary actions, selected navigation and key links.
3. Supporting colours communicate status only; never assign a different bright colour to every dashboard card.
4. Avoid decorative gradients, coloured card mosaics, heavy shadows and nested card containers.
5. Prefer thin neutral dividers, whitespace and typography for hierarchy.
6. Keep media and learning artwork visually prominent.
7. Use consistent icon family, stroke, sizing and interaction states.
8. Keep touch targets at least 48 logical pixels on mobile.
9. Preserve accessible contrast; never communicate status by colour alone.
10. Dark mode uses charcoal/navy surfaces, not simple colour inversion.

## Shared layout guidance
- Mobile: compact top bar, scrollable content, stable bottom navigation with restrained selected state.
- Tablet/desktop: navigation rail or sidebar, constrained readable content width.
- Content sections use 16–24 px spacing; cards are flat or lightly outlined.
- Avoid multiple nested cards. Prefer a section heading, one surface and clear separators.

## Screen families
- Learner home: greeting, one clear continue-learning action, progress summary, recommended lessons, achievements.
- Social feed: composer, readable post cards, media-led content, neutral reaction/comment/share actions.
- Shorts: immersive video, restrained overlays, clear path to linked lesson and competency.
- Lesson player: media/content, competency, lesson/practice/quiz progression.
- Parent dashboard: child switcher, child progress, family overview and recommendations.
- Teacher/community: discoverable communities, teacher posts and approved resources.
- Revision, practice and mock exams: calm reading surfaces, clear progress and semantic feedback.
- Admin/content studio: neutral data workspace, blue primary actions, semantic status indicators.

## Technical governance
- Flutter token source: lib/core/design_system/tokens/colors.dart and related design token files.
- Central theme: lib/core/theme/app_theme.dart.
- Feature screens must consume tokens/theme; no new ad-hoc palettes.
- Preserve Supabase, Riverpod, go_router and centralized navigation architecture.
- Do not change backend contracts or curriculum rights gates as part of visual work.
- Country identity remains configurable, but ordinary UI chrome uses the shared design tokens.

## Rollout
1. Shared token and theme foundation.
2. Shared shells and reusable components.
3. Learner home and social feed as visual reference screens.
4. Lesson/Shorts, parent, teacher and revision/exam screens.
5. Admin/content studio and remaining account flows.
6. Accessibility, responsive and visual regression QA.
