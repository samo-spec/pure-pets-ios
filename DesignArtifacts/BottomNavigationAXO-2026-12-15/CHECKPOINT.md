> **Superseded follow-up (2026-12-16):** The earlier changes modified the legacy UIKit UITabBar, but the active iOS 17+ screen was rendering SwiftUI PPCommandDeckTabBar, so the screenshot remained on the old floating capsule. The duplicate أضف label was caused by simultaneous SwiftUI and UIKit Create controls. The authoritative correction and current handoff are in DesignArtifacts/BottomNavigationAXO-2026-12-16/. Do not treat the 2026-12-15 source-only change as completion of the visible dock redesign.

# AXO Checkpoint — Pure Pets Users iOS Bottom Dock

**Date:** 2026-12-15  
**Status:** Source implementation applied; Xcode build and physical-device verification pending.  
**Approved direction:** User selected the Recommended dock concept.

## Implemented

- Replaced the translucent/floating tab-bar material with an opaque, full-width native UITabBar surface and retired the old root-dock gradient fade (the separate cart floating-bar fade remains untouched).
- Added a fine separator and removed the heavy tab-bar shadow.
- Added a soft-pink rounded selection image; selected icon and title use the Pure Pets accent, while inactive items remain neutral.
- Renamed only the bottom destination to **Inbox / الوارد** using new localization keys. The hub's existing chatsTitle key and other chat copy remain untouched.
- Changed the inbox symbol to tray.full / tray.full.fill.
- Simplified Order History to bag / bag.fill.
- Activated the dedicated center Create control: 44 pt pink plus disc, 64 × 64 pt hit area, localized Add / أضف title, existing presentBottomSheet action.
- Kept the center native tab slot reserved and disabled, preserving five-column geometry and the existing tab indices.
- Preserved the profile avatar, unread-count owner (updateUnreads / ChManager.liveUnreadCounts), navigation stacks, authentication gating, notification routing and hub controller.
- Preserved the existing Nova visibility behavior and kept any legacy root Nova control anchored to the trailing safe area rather than the new center Create control.
- Added Arabic and English VoiceOver labels/hints for the unified Inbox and an accurate Create-action hint for the existing ad/item/community-report sheet.
- Reused existing Reduce Motion-aware Create touch feedback; the tab selection background is native UITabBarAppearance.

## Files changed by this task

1. Pure Pets/MainApp/ModrenAppVC/PPRootTabBarController.m
2. Pure Pets/ar.lproj/Localizable.strings
3. Pure Pets/en.lproj/Localizable.strings

No backend, Firestore, cloud function, permission, analytics or deployment files were changed.

## Source validation

- Targeted git diff --check for the three files: **PASS**.
- plutil -lint for Arabic and English strings: **PASS**.
- New localization key counts: each of root_tab_inbox, a11y_tab_inbox, a11y_tab_inbox_hint, and a11y_root_create_hint appears exactly once per language.
- AXO Objective-C source audit: **STATIC_HINT**, not certification. Its lexical hints are outside the task's changed dock sections; the new Create control uses the existing Reduce Motion-aware touch handlers.
- AXO execution plan: **BLOCKED/UNVERIFIED** because native execution is user-owned through the Xcode GUI. It explicitly prohibits CLI builds/simulators.
- Native build: **NOT RUN**.
- Device runtime: **NOT RUN**.
- A repository-wide git diff --check also reports unrelated trailing whitespace in MyFrames/PureLensPackage/Sources/PureLensCore/LensModels.swift; that file was not touched.

## Preserved worktree state

The repository already contained many unrelated uncommitted changes. The task baseline copies and pre-existing target diff are saved under baseline/ and baseline/pre-existing-worktree-diff.patch. Do not reset, clean, stage, or overwrite unrelated work.

## Next verification

Open Pure Pets.xcworkspace, scheme Pure Pets, in Xcode GUI and verify on the connected physical device:

1. Arabic RTL order (right-to-left): Home, Order History, Create, Inbox, Profile; then English LTR.
2. Inbox selection pill, tray symbol, and unread badge including the 99+ case.
3. Create plus opens the existing action sheet without changing selected tab.
4. Order History still opens its existing route; profile avatar/menu remains unchanged.
5. Nova remains at the trailing safe-area position and does not overlap Create.
6. VoiceOver labels/hints, 44 pt control minimum, Dynamic Type and Reduce Motion.
7. Light/dark appearance, Reduce Transparency and compact-width layout.

Do not claim production certification until those native checks are complete.
