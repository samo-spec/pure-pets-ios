# AXO OMEGA — Source Review Continuation (2026-12-16)

## Scope and safety

Continued from `FULL_HANDOFF.md` without repeating repository discovery. Existing changes are preserved. No source file was changed in this continuation pass. No Xcode GUI, `run ios users`, CLI build, simulator, install, app launch or device test was invoked.

## Current source authority, refreshed

The current target hashes and sizes are in `inspection/continuation-audit.json`. The three source owners are:

- `PPUserMenuPhoneView` / `PPUserMenuState` — menu composition and state presentation.
- `PPUserMenuViewController` — UIKit hosting boundary and route/action owner.
- `PPRootTabBarController` — persistent five-tab dock and its visibility/clearance coordination.

The menu is tab index 4 (`PPRootTabIndexMenu`); order/settings aliases point to that index in the current root controller. The menu must not add another dock or route owner.

## Four earlier static hints re-evaluated against exact source

1. `accessibility-name-missing` near the quick-access tile icon: **false positive for the tile's button**. The SF Symbol is explicitly `.accessibilityHidden(true)` and the enclosing Button has `.accessibilityLabel(Text(verbatim: title))`, `.accessibilityValue(Text(verbatim: subtitle))`, and an accessibility hint. No edit required for this hint.
2. `hardcoded-user-facing-string` near the badge count: **false positive**. The literal is interpolated numeric badge text (`Text("\\(badgeCount)")`), not an authored sentence or untranslated copy; the badge is hidden from VoiceOver because the count is exposed as the button's accessibility value. No edit required.
3. `physical-direction-layout` near the profile summary: **intentional bidirectional isolation**, not a general layout-direction override. `forceLeftToRight` is used for phone-number/identifier content while surrounding layout uses logical leading/trailing. Keep isolation local to identifiers; verify actual mixed-script behavior on device.
4. `excessive-compositing` near the order tracker: **shared source-region hint, not a confirmed menu defect**. It identifies a rounded surface with border and subtle shadow in an existing component; no profiler evidence exists. Do not remove it based on a lexical hint alone.

These classifications are source review only, not runtime accessibility, RTL or rendering proof.

## Interaction and adaptation facts

- The menu scrolls vertically; it has no text input or keyboard-owned task in the main menu itself. Search/input may exist in destination screens, not this view.
- `usesStackedLayout` switches at `.xxLarge` and above. This includes large text before the accessibility categories; it is intentionally conservative but must be checked for layout stability and loss of useful grid glanceability.
- At normal sizes, four high-frequency activity routes remain in a 2×2 grid, while purchased items and optional production use full-width rows. At `.xxLarge+`, activity routes reflow to full-width rows.
- Quick preferences remain rows because each action has a different owner: app appearance, language, OS notifications authorization, and location authorization/country. Do not turn these into generic local toggles.
- Marketplace accent choice is a separate two-option selection control and remains persisted through the existing UIKit/state owner.
- Offline banner retry currently routes through the existing profile action. This is an observed implementation detail; do not silently change its semantics without tracing the Objective-C route and retry meaning.
- Logout is a destructive terminal row and only appears when logged in. Verify confirmation/session cleanup behavior in the existing UIKit owner before changing it.
- Menu action forwarding is centralized through `PPUserMenuHostingDelegate`; route mapping remains in `userMenuDidSelectAction:`.

## Dock and scroll-clearance caution

The root tab controller owns the bottom dock. It also contains separate dynamic bottom-clearance coordination for the floating cart surface and premium tab visibility. The menu's 168pt bottom padding is a fixed menu-content allowance; it is not proven to equal the root dock's live measured overlap. Do not increase it further based on guesswork. Native screenshots must establish whether the last support/settings/logout row has comfortable clearance without leaving an unnecessarily large blank tail. If dynamic clearance is required, integrate through the existing root-owned inset/clearance contract rather than creating a competing SwiftUI dock owner.

## Motion policy — current recommendation

The only intentional menu motion in scope is a user-initiated change between the two marketplace accent modes and the standard press feedback on tappable rows. The selector's state transition is useful feedback; it is not spatial navigation and should not introduce a staged entrance, bounce, matched geometry or looping ambient animation. Keep one animation owner in the selector, preserve interruption/retargeting from the current state, and make Reduce Motion immediate/static. Haptics are supplemental only and must never carry selection meaning. Actual frame profile and Reduce Motion behavior remain runtime-unverified.

## Remaining implementation and QA risks

- Actual bottom-dock clearance and scroll end position.
- Arabic/English visual balance at compact widths and with long translated subtitles.
- AX5 behavior, VoiceOver grouping/reading order and non-color selection cues.
- Dark appearance, increased contrast and Reduce Transparency fallback.
- Haptic behavior with VoiceOver and Reduce Motion.
- Persistence of accent choice after leaving the menu and after relaunch.
- Offline retry and logged-out route recovery.
- Performance/compositing cost of the complete menu on a real device.

## Specialist lane

`inspection/continuation-audit.json` includes the current valid nine-role specialist plan and criteria. No separate independent specialist contexts are exposed in this host session. Do not create nine self-authored records or claim independent review. The current lane is sequential/advisory only; the independent Proof and Visual Lab gates remain open.

## Next source-only task

Before further source edits, finish the evidence-bound 11-domain Native UX contract and the V10 motion contract from the current source records. Keep unknown/runtime-dependent claims explicitly unverified. Only after those contracts identify a source-level defect should implementation continue. Native visual selection and target QA still require the user's Xcode GUI and device.


## User-reported stale UI — corrective implementation

The user reported that the app still displayed the old menu. Inspection confirmed the previous pass had only small styling/spacing refinements and no build/install had occurred. The phone source was therefore materially re-composed rather than claiming the old binary had changed:

- `PPUserMenuIdentityHeader` now owns the compact account identity entry.
- A separate adaptive profile-action rail contains Edit Profile, Saved Addresses and My Pets. It switches to stacked actions at accessibility Dynamic Type sizes and falls back to stacked when horizontal content does not fit.
- The phone activity 2×2 grid was replaced with one continuous grouped list for Cart, Orders, Favorites, My Ads, Purchased Items and conditional Production.
- The obsolete phone-only profile-vitrine/grid presentation code and unused activity tile component were removed.
- iPad composition, UIKit action routing, root tab bar, backend, localization keys and permission owners remain unchanged.

The updated Swift file passes `xcrun swiftc -frontend -parse` and `git diff --check`. No Xcode build, install or launch was performed, per the user's instruction. The currently installed app cannot reflect source edits until rebuilt and installed.
