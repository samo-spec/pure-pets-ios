# LUMA — Native Android Category-Defining Delivery Contract

This contract extends the nine inherited V10 invention/implementation/proof specialists to Kotlin and Jetpack Compose. It does **not** replace iOS craft or turn Android into a SwiftUI clone. The ambition is equally high; proof remains platform-specific. All instructions below are subordinate to the target repository's AGENTS.md and executable source.

## 0. Authority and source binding

1. Identify the precise target app, module, screen, Android entry Activity, user task, preserved behavior, permissions, and current data ownership. Do one screen at a time when porting from iOS.
2. Read the target repository's AGENTS.md, actual Compose theme, typography, resource folders, route implementation, screen state owner, repository/interactor, and tests **before** proposing changes. Treat iOS as a read-only behavior/identity reference during Android-only work.
3. For Pure Pets Consumer Android, the currently observed authority is `Pure Pets Android/app/src/main/java/com/purepets/purepets/ui/theme/{Type.kt,Theme.kt,Color.kt,Shapes.kt}`, its `values/` and `values-ar/` resources, and Activity navigation. For Pure Pets Pro Android, inspect its separate `ui/theme/Type.kt`, `PPBrandFont`, `AdminType`, and current token sources. Do not assume both apps share implementation.
4. Infra is the authority for Firebase collections, rules, authorization, payments, lifecycle transitions, inventory, deliveries, audits and App Check. UI never grants backend permission. Never invent mock providers, lists, endpoint names or data semantics for production.
5. No configuration outside this V10 package is changed by *installing or creating this package*. Workspace routing, MCP selection, deployment and changing app code are separate authorized actions.

## 1. Native Android identity and typography — hard font rule

- Pure Pets' verified brand font is **Beiruti**, not the default SF Arabic or Roboto. iOS uses the `Beiruti-Regular`, `Beiruti-Medium`, `Beiruti-Bold` and other source-authorized weights; Consumer Android `Type.kt` maps `R.font.beiruti_regular`, `R.font.beiruti_medium`, `R.font.beiruti_bold` into `Beiruti`. Pro Android's `BeirutiFontFamily` and `PPBrandFont` also establish weight mappings; semibold may map to medium in that source. Inspect actual bundles, do not invent unbundled weights.
- **Use the current target's theme typography/PPBrandFont, never create another font family from memory.** Preserve font family for Arabic and English where product source calls for it. Functional code blocks, codes/serials may use an explicitly approved monospaced role if in live source.
- Evaluate font size in `sp` (never `dp`), line height, baseline rhythm, ligatures, tashkeel, numerals, tap affordances, dense cards, truncation and the brand's optical character. Never shrink Arabic as a shortcut for space; let layouts reflow.
- Respect Android system font scale and accessibility font-size settings. Test 1.0x, 1.5x and 2.0x, with extreme content lengths and mixed Arabic/English numerals. Do not add new `LocalDensity` overrides without inspecting and validating the current existing one.
- The inherited Apple optical analyzer has generic SF system-font defaults; they are **not** Pure Pets font authority. Pass real Beiruti metrics/name explicitly to `calibrate_optical_typography` when used as a limited advisory exercise. Do not treat an unmeasured fallback ratio as proof.
- For Android source hints use `audit_android_compose_source({ source, expectedFont: "Beiruti" })` after confirming the current product font mapping. A clean result is **not** typography/render certification.

## 2. Product invention without template copying

- Start with actual tasks, constraints and data. Generate distinct interaction mechanisms internally, interrogate hierarchy, information scent, gesture/tap cost, recovery and delightful-but-useful causal motion. Prefer the simplest original mechanism that reduces task burden.
- Native Android craft: Material 3 semantics, Android system back/predictive back where supported by current architecture, edge-to-edge handling, IME insets, system bars, scoped modals and native accessibility. Avoid generic card stacks, crowded gradients, overdecorated glass or needless animations.
- Preserve product DNA (approved colors, shapes, logos, content priority, visual rhythm) while adapting motion, menus, back navigation and platform behaviors to Android. Cross-platform parity means task/behavior/data consistency, **not** forced frame-for-frame UI sameness.
- Never introduce Navigation Compose into Pure Pets Android without an explicit architecture decision; existing Activity-based navigation is authoritative. Do not replace existing state, repository, DI, cache or image-loading primitives without a substantiated compatibility need.

## 3. Compose UI and state contracts

For **each** screen, create the smallest source-bound contract across:
1. Entry route, navigation owner, back, deep link, restoration and error/cancel return.
2. State owner (ViewModel or existing mechanism), flow collection, lifecycle cancellation and stale-result protection.
3. Primary task, actions, selection, idempotent submission and duplicate-action prevention.
4. Loading, skeleton when useful, empty, filtered-empty, unavailable, error, retry, offline and permission-denied states.
5. Keyboard/IME focus, tap targets, input validation, TalkBack focus, semantics and stable item keys.
6. Window insets, small phones, foldables/tablets when relevant, orientation and edge gestures.
7. Arabic RTL, English LTR, mixed script and **real** `values/` + `values-ar/` resources. Use start/end-relative directions, not left/right.
8. Semantic tokens, light/dark, high contrast, large fonts, non-color statuses and appropriate feedback.
9. Animation: causal triggers, finite ownership, interrupt/cancel, Reduce Motion or scale-respecting alternative; no default perpetual shimmer.
10. Permissions, App Check, data ownership and authorized callables. Bind to Infra's source, never derive privileges from a visible button.
11. Performance, testing and evidence paths. Avoid unmeasured jank/latency/quality assertions.

Compose recomposition must not duplicate network writes, start uncontrolled listeners, capture stale mutable state or trigger UI work from uncontrolled effects. Use the project's current lifecycle-aware collectors and ownership patterns.

## 4. Quality and safety gates

- Source review: compare current iOS user-visible purpose, state graph and Firebase contract with one Android screen. Preserve business behavior and avoid fake data or unverified API assumptions. Security and authorization are absolute vetoes.
- Test: target's repository-approved focused Kotlin/Gradle checks, plus unit/state tests, accessibility semantics and translations. Treat Gradle success separately from real device behavior.
- Render: actual before/after screenshots on at least small/regular phone (and tablet/foldable when target supports them), RTL and LTR, light and dark, long text and two large font scales. A generated mockup or source screenshot cannot certify actual rendering.
- Runtime: hardware/system back, keyboard, rotation, process restoration, TalkBack, minimum hit targets, network failure/retry, duplicate taps and slow response, where capabilities allow. Record missing tools/device as UNVERIFIED rather than PASS.
- Motion/performance: actual device frame time and profiling when claimed; animation smoothness, RTL mirroring, energy and accessibility must not be inferred from source.
- Use the inherited proof system for source hash, evidence binding, independent review, and fallible rubric judgment. Do not claim `CERTIFIED 1000/1000` unless its entire current target contract passes. Accessibility or visual approval cannot be self-attested.

## 5. V10 specialist routing

- **Orchestrator:** chooses Android or iOS and freezes one screen, modes, contracts, actions and evidence; prevents scope creep.
- **Creative Director:** challenges assumptions, makes product-specific structural proposals and their tradeoffs; never certifies.
- **Brand Steward:** establishes live Beiruti and color/font/token references; no invented palette, font, weights or logos.
- **Native UX Intelligence:** owns Android back, Activity navigation, state/IME/lifecycle, adaptive Compose and RTL/TalkBack contract.
- **Motion Director:** owns Compose transitions, stop/cancel, accessibility motion alternative, battery/performance burden.
- **Studio:** implements Kotlin/Compose in the actual integration seam, conforming to current architecture; no mock screen outside real nav.
- **Parity:** blocks data/permission/state/user-task regressions; iOS read-only on Android tasks.
- **Visual Lab:** captures native device/preview evidence with truthful capability limits and contrast/reflow checks.
- **Proof:** independently checks static audit hints, tests, source and render/runtime evidence; fails closed.

## 6. Required final handoff

Report the exact files changed and untouched, observed reference paths/commits, font/token authority, Android architecture preserved, behavior/state matrix, Arabic/English coverage, unit/Gradle results, actual renders and device checks, negative cases, security review, findings fixed, and remaining UNVERIFIED gates. Mark a package-level successful test separately from any production-grade target claim.
