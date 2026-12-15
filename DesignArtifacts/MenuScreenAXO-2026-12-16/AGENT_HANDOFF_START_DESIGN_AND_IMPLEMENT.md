# PURE PETS — USER MENU / IMMEDIATE DESIGN + IMPLEMENTATION HANDOFF

**Purpose:** This is an execution-ready handoff for the next local coding agent. Read this file and START creative design work and implementation immediately. Do not restart discovery, do not run a repository audit, and do not ask the user to repeat the brief.

**Mode:** AXO / maximum creative design judgment + native iOS engineering. Local repositories only.
**Target:** Pure Pets Users iOS app — iPhone User Menu screen.
**Priority:** Replace the current menu with a clearly new, high-quality, intentional design. Do not merely polish the previous layout.

---

## 1. Exact execution target

Repository root:
`/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/Pure Pets Users IOS`

Primary source to change:
`Pure Pets/MainApp/UserFiles/PPUserMenuScreen.swift`

Phone view:
`PPUserMenuPhoneView`

UIKit host / action routing owner (preserve; change only if a concrete routing defect is found while implementing):
`Pure Pets/MainApp/UserFiles/PPUserMenuViewController.m`

The user specifically complained that the app continued showing the old User Menu. A previous pass made only small styling changes and was incorrectly treated as a redesign. The source has since been materially changed once, but the user now wants the next agent to take ownership of the actual creative redesign and apply it.

## 2. Current source state — known facts, no rediscovery needed

The current phone menu source has a new interim composition:
1. `profileHeaderBar`
2. optional `offlineStatusBanner`
3. `PPUserMenuIdentityHeader` compact identity entry
4. `profileActionRail` with Edit Profile / Saved Addresses / My Pets
5. optional account summary (currently controlled by `temporarilyHidesPersonalInformationSection`)
6. `activitySection` as a continuous grouped list
7. `quickAccessMatrix`
8. `toolsSection`

The former phone 2×2 activity tile grid and its unused phone-only tile component have been removed. The old large phone profile-vitrine implementation has been removed. The iPad workbench is a separate layout in the same Swift file and must remain intact.

Current phone actions already route through `PPUserMenuHostingDelegate` / `onAction`. Preserve existing action enum cases and their behavior. Relevant actions include profile, login, favorites, myAds, cart, purchased, orders, production, settings, support, logout, pureLens, toggleAppearance, switchLanguage, requestNotifications, requestLocation, setBrandAccentColors, setCategoryAccentColors, savedAddresses, pets, notificationsInbox, home and profileCountry.

The state model is `PPUserMenuState` and already exposes login identity, avatar, verification, profile completion, counts, offline state, order telemetry, appearance/language, notifications, location and accent mode. Reuse this model; do not invent duplicate state or backend fields.

Typography is Beiruti via `PPUserMenuFont`. Shared palette and geometry tokens already exist (`Color.pp…`, `PPSpace`, `PPCorner`, `PPMenuPhoneSurfaceTokens`). Reuse the system rather than introducing a competing design system.

Localization helper: `loc(_:)`. Preserve Arabic and English support. Do not hardcode user-facing strings.

Deployment target is iOS 15.0, Swift 5.0. Avoid APIs newer than iOS 15 unless availability-gated.

## 3. Creative brief — what to design and implement now

Create a distinctly new User Menu experience, not a variation of the existing list. Start with composition and hierarchy, then visual language and motion. Use professional product judgment; do not ask the user to choose a direction.

Design objectives:
- One unmistakable visual anchor and a clear reading path.
- A compact, premium account identity area that does not dominate the screen.
- Make high-frequency destinations immediately discoverable; give each item a clear label, purposeful supporting context and meaningful count/status only when available.
- Create a coherent distinction between account actions, shopping/activity destinations, preferences and support/account utilities.
- Avoid excessive nested cards, decorative gradients, arbitrary colored icons, badges and ornamental shadows.
- Use brand color as a signature for selection, focus, primary actions and meaningful status only.
- Invent a memorable but restrained interaction detail that improves navigation, not decoration for its own sake.
- The result must look unmistakably different from the old menu and from the interim layout described above.

Consider a stronger editorial/command-center composition with a compact identity masthead, a carefully prioritized action surface and clearly grouped secondary destinations. This is a creative starting hypothesis, not a rigid template. Make the design decision yourself and implement it in the source.

## 4. Non-negotiable engineering and design quality gates

Cover all of the following in the implementation:

1. **Hierarchy:** dominant anchor, clear section priority, one obvious primary route.
2. **Spacing:** consistent rhythm; intentional density; no clipping or awkward empty bands.
3. **Typography:** Beiruti; readable hierarchy; dynamic type; no forced shrinking to fit.
4. **Color/material:** existing semantic palette; restrained brand accent; light/dark mode; increased contrast.
5. **Motion:** purposeful entrance/selection/press transitions; respect Reduce Motion; avoid animation on every element.
6. **Interaction:** clear pressed/selected/disabled states; full-row hit areas; preserve action routes.
7. **States:** logged-in, guest, offline, zero counts, populated counts, conditional Production, loading if applicable, and error/empty states where the existing state supports them.
8. **Accessibility:** VoiceOver labels/values/hints, semantic headers, ≥44pt touch targets, Dynamic Type including accessibility sizes, sufficient contrast.
9. **RTL/LTR:** validate Arabic and English reading order; directional chevrons; keep phone numbers/handles in LTR where appropriate; avoid hard-coded left/right assumptions.
10. **Performance:** avoid expensive body recomputation, geometry churn, unnecessary async image work and broad implicit animations.
11. **Stability:** stable SwiftUI identity, no index-based unstable ForEach IDs, reusable rows must not leak state between items.
12. **QA:** Swift parse, full CLI build when feasible, install/run only when explicitly authorized or requested, inspect actual rendered screen if a simulator/device is available, and verify all routes remain wired.

## 5. Preserve these boundaries

- Work only in the local Pure Pets Users iOS repository.
- Do not modify Admin, Pro, Android, backend, Firebase rules, Cloud Functions, indexes, database schema or deployment configuration for this UI task.
- Do not redesign the iPad workbench as collateral damage.
- Do not replace or rewire the UIKit host/delegate without a demonstrated need.
- Do not add mock data or fake telemetry.
- Do not remove existing menu destinations or localization support.
- Keep changes in the actual source file, not runtime injection, external overlays or duplicate replacement files.
- Avoid broad repository inspection. The paths, current architecture, state model, routing and constraints in this handoff are authoritative starting context. Read the target source only as needed to make a precise edit; do not repeat discovery/audit work.

## 6. Execution sequence — begin immediately

1. Make the design decision from this brief and known source state. Do not ask for approval or present a concept-only response.
2. Implement the complete new phone menu composition in `PPUserMenuScreen.swift`.
3. Reuse current state, localization and action delegate. Keep iPad composition stable.
4. Add only the localization keys genuinely required; update Arabic and English together if needed.
5. Run Swift parser and whitespace/diff checks.
6. Build the iOS Users target from command line if the available local build workflow permits. Do not open Xcode GUI. If signing/device constraints block install, report the exact blocker rather than claiming runtime verification.
7. If the user has asked for build/run in the active task, use the existing local command-line workflow and verify the installed screen. Otherwise stop after a verified build and clearly state that install/runtime is still pending.
8. Update the checkpoint and this handoff with exact changed files, validation outcomes, source hash and any remaining blocker.

## 7. Definition of done

Done means the phone User Menu is visibly and structurally redesigned in the real source; not a concept, mockup, isolated component or minor spacing adjustment. Existing routes and account states remain functional. Arabic/English, light/dark, accessibility sizes and Reduce Motion are accounted for. Parser and diff checks pass; build/runtime status is reported honestly. The next agent must make progress immediately rather than asking the user to repeat context or starting another inspection phase.

## 8. Previous verification and current limitation

The interim source revision previously passed:
- `xcrun swiftc -frontend -parse` (syntax only)
- `git diff --check`

This did NOT establish a full typecheck, Xcode build, simulator/device render, installation or runtime success. The installed app will continue showing its previously compiled UI until a new binary is built and installed. Never claim the source edit has changed the installed app without doing that step.

## 9. Handoff ownership

After reading this file, proceed directly to creative decision + implementation. Do not respond with a plan asking permission. The user has already authorized the redesign and application. Report only work actually completed and verified.
