# Checkpoint — Pure Pets Users iOS Recommended Dock

**Date:** 2026-12-16  
**Status:** Source repair applied; native build and physical-device verification are still pending.  
**Target:** Pure Pets Users iOS, active SwiftUI root command dock.

## Why the previous result did not appear

The 2026-12-15 patch changed the UIKit UITabBarAppearance, but AppManager.m enables the SwiftUI root. On iOS 17+, PPRootSwiftCoordinator hides the native tab bar and PPRootBottomOverlayView displays PPCommandDeckTabBar. The old floating capsule and Chats label therefore remained untouched.

The doubled أضف label had a separate, confirmed cause: the SwiftUI dock rendered its Create button while PPRootTabBarController also created a UIKit leadingTabButton. The coordinator hid/revealed only the SwiftUI dock during pushed-screen navigation, leaving the UIKit button behind.

## Applied changes

- Rebuilt the actual PPCommandDeckTabBar presentation as a full-width dock. The parent overlay now owns a full-width regular-material surface, a thin top separator, and the safe-area fill; there is no outer floating capsule or heavy shadow.
- Added the Admin dock's selected-plate language: 15pt continuous plate, 20×2pt accent rail, subtle accent fill, stronger contrast border, and a value-scoped spring. Reduce Motion removes matched-geometry travel.
- Kept the accepted 8pt top inset and 16pt bottom breathing space. The physical home-indicator inset remains reserved once; normal content clearance remains 88pt plus the measured safe-area inset.
- Changed the visible communication tab to Inbox / الوارد, with tray.full and tray.full.fill.
- Preserved the five actions and their existing order: Home, Order History, Create, Inbox, Profile. The content row is centered and capped at 600pt on wider layouts while its surface remains full width.
- Kept the existing Create picker route (PPRootStore.selectTab(.create) → handlePresentCreateOptionPicker()) but made SwiftUI the sole Create owner on iOS 17+. UIKit Create remains only for iOS 15/16 and the explicit legacy path.
- Added idempotent pp_removeLegacyCenterCreateControl; it runs during SwiftUI setup and every coordinator hide/restore transition so a stale UIKit plus cannot remain when returning from a pushed screen.
- Updated Inbox VoiceOver label/hint and Create VoiceOver label/hint to match the actual destinations and multi-option picker.
- Preserved the profile avatar, unread-count source/badge, tab indices, UIKit navigation stacks, route/reselection behavior, RTL/LTR owner, and independent floating cart surface.
- Updated PPRootParityTests for full-width geometry and Inbox identity/accessibility.

## Files changed in this follow-up

1. Pure Pets/MainApp/ModrenAppVC/SwiftUIRoot/Views/ PPCommandDeckTabBar.swift
2. Pure Pets/MainApp/ModrenAppVC/SwiftUIRoot/Views/PPRootBottomOverlayView.swift
3. Pure Pets/MainApp/ModrenAppVC/PPRootTabBarController.m
4. Pure Pets/MainApp/ModrenAppVC/SwiftUIRoot/Tests/PPRootParityTests.swift
5. Pure Pets/MainApp/ModrenAppVC/SwiftUIRoot/Coordinator/PPRootStore.swift (comment only)

## Validation

- Targeted git diff --check: **PASS**.
- Arabic and English .strings files via plutil -lint: **PASS**.
- Localization keys (root_tab_inbox, a11y_tab_inbox, a11y_tab_inbox_hint, a11y_root_create_hint): exactly one per language.
- Source structural contract: **20/20 PASS**.
- ORION audit-source outputs are advisory static hints only. The remaining SwiftUI frame hint is lexical (the frame is fixed while only the selection plate animates); the overlay hint does not resolve the explicit Reduce Motion conditional; Objective-C hints are outside the changed dock methods.
- Xcode build: **NOT RUN**.
- Unit tests: **UPDATED, NOT RUN**.
- Physical-device runtime / screenshot capture: **NOT RUN**.
- Backend/deployment changes: **NONE**.

## Runtime acceptance still required

On the connected device, build/install through the authorized run ios users workflow and verify:

1. Arabic RTL and English LTR order and labels.
2. Full-width surface reaches both screen edges and fills the home-indicator area.
3. Selected plate follows Home, Orders, Inbox and Profile without changing route ownership.
4. Inbox unread badge remains correct, including 99+.
5. Create opens the existing option picker exactly once.
6. Push another screen and return repeatedly: no ghost UIKit plus and no doubled أضف.
7. Order History, Inbox, Profile and tab-reselection routes remain correct.
8. VoiceOver labels/hints, 44pt minimum touch regions, Dynamic Type through AX5, Reduce Motion, Reduce Transparency, dark mode and increased contrast.

Do not claim runtime completion until those checks are observed.
