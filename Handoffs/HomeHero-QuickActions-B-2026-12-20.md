# Pure Pets iOS Users · Home hero shortcuts · 20 December 2026

The approved option B now uses Stores, Services and Care. In Arabic these are المتاجر، الخدمات، الرعاية. The user requested Care in the former Accessories position. Search, the greeting, browsing scope, pet pass, order panel and personal reminders keep their previous behavior.

## Ownership

- HomeView.swift uses the same column layout for two or three actions, with one top rule. Each column has a 38 pt illustration, a 4 pt gap, a 16 pt scaling Beiruti label and an 80 pt minimum height. XXLarge and greater use stacked actions with descriptions and directional chevrons. Reduce Motion keeps press shading and removes scaling.
- Replace each vector separately in Assets.xcassets/HomeHero. The image sets are homeQuickStores, homeQuickServices and homeQuickCare. Preserve their original color intent and transparent 40 × 40 view boxes.
- PPHomePresentationPlan.swift removes Stores from the shortcuts when it is the primary action. The public careDirectory action can coexist with a private care reminder.
- HomeStore.swift checks the category shown at tap time. Care reuses openPetCareDirectory with the selected main kind. The existing Pet Care screen initially shows medicines and also offers doctors and clinics. The personal reminder still checks the user and pet ID before editing a pet. Accessories remain available elsewhere in the app.
- Both languages use home_living_destination_care and the existing Pet Care accessibility action and summary. The new accessibility identifier is home.livingCompanion.explore.careDirectory.

## Checks and remaining verification

The modified Swift files passed parsing. Both localization files passed property list validation. The SVGs and manifests passed structural checks. The design preview used the same three vectors as the catalog. The primary hero section is byte-identical to the local source before this change.

The four source suites ran 21 checks, 16 passing. The five existing failures still refer to marketplace geometry, top spacing or earlier primary panel code. A separate legacy motion script still stops while looking for visibleCompanionStages in the order tracker. No new failures appeared. The policy and UI test sources now cover the directory. Native builds, on-device testing and VoiceOver verification remain pending.

For device verification, check guest and signed-in Home, each animal filter, a profile with Stores primary and a visible care reminder. Open Care and return. Check the category and that the reminder opens the pet editor. Repeat with large text, RTL, dark appearance and Reduce Motion.
