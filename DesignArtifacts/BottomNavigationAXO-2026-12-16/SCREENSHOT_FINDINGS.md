# Screenshot findings — 2026-12-16

## Observed

- The visible bottom navigation is still the rounded floating capsule.
- The communication destination still says المحادثات.
- The center أضف label is visibly doubled/overprinted.

## Confirmed source cause

1. AppManager.m enables PPRootFeatureFlag.shared.isSwiftUIRootEnabled.
2. PPRootSwiftCoordinator selects the SwiftUI command-deck path on iOS 17+ and hides the native tab bar.
3. The visible component is PPCommandDeckTabBar.swift; the previous 2026-12-15 patch mainly changed the hidden native UITabBar appearance, so it could not change the screenshot's capsule or Chats label.
4. PPCommandDeckTabBar already rendered its own SwiftUI Create button.
5. PPRootTabBarController.pp_setupPremiumBottomNavigation also created a UIKit leadingTabButton in SwiftUI mode. pp_setBottomNavigationHidden delegated to the SwiftUI coordinator and returned without removing that UIKit control. The UIKit label therefore survived while the SwiftUI dock hid/reappeared during navigation, producing the doubled أضف text.

## Correction

The active SwiftUI dock now owns the visible surface and the only Create action. The legacy UIKit Create button is retained only for iOS 15/16 and the explicit legacy-bar path, and is defensively removed on SwiftUI navigation hide/restore transitions.
