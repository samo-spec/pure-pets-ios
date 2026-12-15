# AXO — Pure Pets Users iOS Menu

Date: 2026-12-16  
Target: `PPUserMenuPhoneView` in `Pure Pets/MainApp/UserFiles/PPUserMenuScreen.swift`  
Mission profile: OMEGA / SOVEREIGN  
Status: phone composition materially redesigned in source; native render and runtime gates remain open.

## Product DNA

The menu is a navigation surface for a consumer pet marketplace, not a dashboard for monitoring. Its recurring jobs are to reach cart/order/favorites/ads, inspect purchases, change a small set of app preferences, choose marketplace color behavior, and reach support/account settings. Its value is fast recognition, stable routes, and trustworthy state—not decorative personalization.

## Perceptual autopsy of supplied screenshots

- Reading order: activity matrix → purchase history → quick preferences → marketplace color mode → support/settings → logout.
- Dominant visual grammar: quiet light surface, grouped white panels, Beiruti Arabic typography, compact semantic icon plates, a restrained pink brand signature.
- Positive: clear 2×2 activity grouping; full-width purchase history route; preference rows expose the action/value; the two accent choices communicate selection with both shape and checkmark; support is separated from destructive logout.
- Risks: one-line activity labels can shrink or truncate Arabic; the accent selection uses a weak ease transition; scroll clearance at the bottom can be insufficient when the persistent dock occupies the lower viewport; card nesting/borders must not become the hierarchy itself.
- The screenshots are a partial scroll state, not evidence that profile content or the top of the page is absent.

## Concept competition

Six structurally different candidates were recorded in `inspection/concept-competition.json`: activity launchpad, task ledger, contextual control deck, profile-first workspace, adaptive two-plane, and single-surface command map.

Selected direction (superseded after user reported the old UI remained): **Account Rail + Activity List**. The phone screen now uses a compact identity entry, a separate three-action account rail, and one continuous activity list. The old large profile-vitrine composition and 2×2 activity grid are no longer used by the phone view. The iPad workbench is untouched. Purchases remain a first-class row; permission/system-setting actions remain explicit rows; marketplace accent choice remains two explicit options; support/settings/logout remain in the terminal tools group.

Rejected: the earlier profile-vitrine + 2×2 grid composition because it retained too much of the previous screen and made the phone layout appear unchanged. Also rejected direct inline permission toggles because they would misrepresent system-owned permission behavior.

## Source refinements applied

1. Replaced the phone's large profile-vitrine card with `PPUserMenuIdentityHeader`, reducing the dominant profile block to a compact identity entry.
2. Moved Edit Profile, Saved Addresses and My Pets into a separate adaptive action rail; it uses a horizontal layout when it fits and a stacked layout for accessibility sizes or constrained widths.
3. Replaced the phone's 2×2 activity tile matrix with one continuous grouped activity list: Cart, Orders, Favorites, My Ads, Purchased Items and conditional Production. Each route retains its existing action owner and count state.
4. Removed the now-unused phone-only hero/grid presentation code and tile component. The iPad workbench and shared UIKit navigation owner were not changed.
5. Activity tile copy wrapping, marketplace accent spring/press feedback and bottom content clearance refinements from the earlier pass remain in source; the old grid tile component itself is no longer used.

No new routes, data, permissions, persistence keys, backend behavior, dependencies, or user-facing localization keys were introduced.

## Design system and behavior

- Typography: existing Beiruti font family and PPUserMenuFont roles.
- Color: existing PP semantic tokens; brand pink only for selection/focus/confirmation; existing semantic tints remain on category/activity icons.
- Surfaces: existing `Color.ppMenuCardSurface`, PP corner tokens and dividers; no new shadow, glass, gradient, or background treatment.
- State owner: `PPUserMenuState`.
- Action/navigation owner: `PPUserMenuViewController` through `PPUserMenuHostingDelegate`.
- Dock owner: `PPRootTabBarController` / existing bottom-bar architecture; not modified.
- Motion: only selection feedback and press response; no entrance animation or decorative loops. Reduce Motion equivalent is immediate state update.
- Empty/offline/logged-out: preserve existing source-owned states and account gates.

## Accessibility and localization

- Existing semantic Button controls and labels retained.
- Activity copy now wraps instead of compressing to tiny text; large Dynamic Type path still switches to stacked rows.
- Arabic RTL and English LTR continue to use logical SwiftUI layout direction; no new physical left/right layout code.
- No new localization keys; all existing content remains through `loc(...)`.
- VoiceOver focus order, AX5 behavior, touch geometry, increased contrast, dark appearance and dock overlap require actual device verification.

## Evidence boundaries

- AXIOM OMEGA planning and strategy: valid; minimum six concepts and three rounds.
- Concept comparison: model-authored, sequential fallback; no independent agent/reviewer was available.
- Native Swift syntax: `PARSED_SYNTAX_ONLY`, zero parse errors after the new composition. This is parser evidence only, not a full typecheck or build.
- AXO source audit: four `STATIC_HINT` findings in unrelated/shared regions; see `inspection/source-audit.json`. They are not target certification.
- Xcode workspace/scheme: `Pure Pets.xcworkspace` / `Pure Pets` confirmed by read-only execution planning.
- Native build, XCTest, device runtime, screenshot comparison, VoiceOver and performance: not run. The previously installed/running app binary therefore still displays its old compiled UI until a new build is installed and launched. Repository policy requires user-owned Xcode GUI; the current request did not invoke the approved `run ios users` shortcut.
- Native renderer and independent specialist contexts were unavailable. No competing native renders were fabricated; full OMEGA prototype/independent-review gates remain open.
