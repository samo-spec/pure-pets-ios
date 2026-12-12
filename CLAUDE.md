# CLAUDE.md — Pure Pets Project Brain Satellite: Consumer iOS

This repository is the Consumer iOS reference implementation for Pure Pets (`pure-pets-49199`).

## Brain Boot Contract
1. For cross-repository context, locate sibling `PurePetsProjects` and read `AGENTS.md` and `docs/agent/INDEX.md`.
2. `pure-pets-infra` is authoritative for backend schema, rules, Cloud Functions, and lifecycle.
3. Pure Pets iOS is the default consumer UX/parity reference for all other clients.
4. Machine pointer: `project-brain.json`.

## Execution Policy
> **CRITICAL:** Every iOS build and test must run only through Xcode's graphical interface on the user's currently connected physical iPhone/iPad. Never use Terminal/CLI, scripts, `xcodebuild`, `xcrun`, simulators, or external runners. If the device is not visible in Xcode, stop and report the blocker. `QIBPayment.framework` is physical-device only. See the umbrella `docs/agent/governance/IOS_XCODE_GUI_ONLY.md`.

## Build & Setup

- Dependency installation (for example, after an approved Podfile change) is separate from app build/test verification.
- Open `Pure Pets.xcworkspace` from Xcode's Open dialog or Finder; never open the `.xcodeproj` directly.
- Select the user's currently connected physical iPhone/iPad in Xcode's destination selector.
- Use Xcode's graphical Build and Run controls for app builds, and Xcode's Test Navigator for XCTest/UI tests on that same device.
- Never run an iOS build/test, install, or launch from Terminal or a script. Do not use a simulator, generic destination, `xcodebuild`, `xcrun`, or another build route.
- If the connected device is unavailable in Xcode, stop and report the blocker.

Minimum deployment target: **iOS 15.0** (pods are pinned to 13.0 for compatibility).

## Architecture

### Language Split
The codebase is primarily **Objective-C** with targeted Swift additions bridged back via `Pure Pets-Bridging-Header.h`. Every Swift file that needs to be called from ObjC must use `@objc`. The bridging header currently only exposes `CartItem.h`.

### Global Singletons — AppManager & GM
- **`AppManager`** (`AppManager.h/.m`) — shared instance (`AppManager.sharedInstance` / `AppMgr` macro). Owns the Firestore reference (`dF`), user session, URL image cache, audio upload, and app-wide snack-bar presentation.
- **`GM`** — stateless utility class of `+` class methods for image loading, Firebase Storage, media compression, font access, color helpers, analytics, and miscellaneous UI helpers (shadows, shimmer, haptics, price formatting). All color accessors on `GM` mirror the named-color macros.

Both are imported globally via `PrefixHeader.pch` — they are available in every `.m` file without a local import.

### Layer Separation
```
Pure Pets/
├── MainApp/          ← Feature view controllers and feature-scoped helpers
├── FireData/         ← Firestore/RTDB listeners (AppDataListenerManager, CagesManager, TrashManager)
├── DataClasses/      ← Model objects and their managers
│   ├── BasicDataClassess/   ← MainKinds hierarchy (categories / sub-kinds)
│   ├── BirdsCardsDataClassess/  ← Card, Cage, Child, Buyer, Archive models
│   └── HelperClassess/      ← FileUploadManager, PPAuditLogger, BarcodeGenerator, Watermark
├── DesignFiles/      ← Reusable UI library (no business logic)
│   ├── PP/PPStyles/  ← Design tokens, Styling helpers, PPThemeRefresh, PPFunc
│   ├── PP/PPComponent/ ← Reusable components (PPProductCard, PPRatingView, PPTextField, PPS, etc.)
│   ├── PP/PPNAV/     ← Navigation chrome (PPBottomBar, PPNavigationController, UIViewController+PPNavBar)
│   └── MostUsed/     ← Language, XLForm, DZNEmptyDataSet, utility categories
├── Bridges/          ← Swift/ObjC interop (PPCoreBridge.swift, HXPHPickerBridge, UnifiedBlurHash)
└── Resources/        ← Beiruti font, JSON data, localization strings
```

Do **not** put business logic or Firebase calls inside `DesignFiles/`. Do **not** put UI code inside `FireData/`.

### Design System
All tokens live in `PPDesignTokens.h` (spacing 8pt grid, corner radii, typography, touch targets, shadows, animation durations). Macros are globally available via `PrefixHeader.pch`.

Key macros to use:
- Spacing: `PPSpaceSM` (8), `PPSpaceBase` (16), `PPScreenMargin` (20)
- Corners: `PPCornerCard` (22), `PPCornerHero` (32), `PPCornerPill` (9999)
- Colors: `AppPrimaryClr`, `AppBackgroundClr`, `AppForgroundColr`, `AppSurfColor`, `AppPrimaryTextClr`, `AppSecondaryTextClr`
- Apply shadow helpers: `PPApplyCardShadow(view)`, `PPApplyContinuousCorners(view, radius)`
- Tap animation: `PPTapFeedbackDown(view)` / `PPTapFeedbackUp(view)`
- Typography: `[GM boldFontWithSize:PPFontHeadline]` (adds +1pt internally)

### Navigation
`PPBottomBar` / `PPBottomBarManager` owns the custom tab bar (`PPBar` macro). Nav bar chrome is applied through `UIViewController+PPNavBar` (imported in `PrefixHeader.pch`). Use `PPNavigationController` for push navigation.

`PPOverlayCoordinator` manages full-screen overlay transitions. `DeepLinkRouter` handles universal and in-app deep links.

### Feature Modules (MainApp/)
| Folder | Responsibility |
|---|---|
| `ModrenAppVC/` | Home feed (`PPHomeViewController`), root tab controller (`PPRootTabBarController`), overlay coordinator |
| `AdsViewer Files/` | Pet listing viewer (`ViewerVC`) with pills and title views |
| `PetsAdsFiles/` | Pet ad model/manager (`PetAd`, `PetAdManager`), ad browser, ad creation coordinator |
| `BirdsCards/` | Bird-specific listing flow (cards, sales, archive, cages) |
| `PAYMENTS/` | Cart, checkout (`PPCheckoutCoordinator`), order manager, QIB payment manager, payment method selection |
| `NewChats/` | Real-time messaging (`PPMessagingViewController`, `PPMessagingScreen`, `ChManager`, `ChatThreadModel`) |
| `UserFiles/` | Auth (`PPUserSigningController`), profile, settings, addresses, pet profiles |
| `VeterinarianFiles/` | Vet listings and viewer |
| `Accessories/` | Pet accessories listing |
| `PetsServices/` | Services listing, service viewer, add-service form |
| `AdoptPet/` | Pet adoption flow |
| `Search Controllers/` | Cross-entity search (`AppSearchHelper`, `AppSearchResultsVC`) |
| `Banners/` | Home banner carousel (`PPBannersManager`, `PPBannerCollectionCell`) |

### Payments / Checkout
The checkout flow uses a coordinator pattern (`PPCheckoutCoordinator`). All debug logs use the `[PPORDER]` prefix. `QIBPayment.framework` is device-only — never attempt to build/test the online payment path in the simulator. See `ORDER_CHECKOUT_AUDIT_README.md` inside `MainApp/PAYMENTS/` for the full flow contract.

### Localization
Strings live in `Pure Pets/ar.lproj/Localizable.strings` and `Pure Pets/en.lproj/Localizable.strings`. RTL/LTR is controlled globally by `Language.isRTL` and semantic-content macros (`PPSemanticAuto`, `PPSemanticRightToLeft`). All user-facing strings must have both Arabic and English entries.

### Firebase
- Firestore reference: `AppMgr.dF`
- Auth: `PPCurrentFIRAuthUser` (macro for `[FIRAuth auth].currentUser`)
- Current user model: `PPCurrentUser` (macro for `UserManager.sharedManager.currentUser`)
- All Firestore listeners must be retained and removed on `dealloc`/`viewDidDisappear` to avoid memory leaks.

### Logging
- Debug builds: `DLog(...)` and `PPShortNSLog(label, token, keepChars)` from `PrefixHeader.pch`.
- Payment flow: `[PPORDER]` prefix via `NSLog`.
- Structured levels: `LOG_DEBUG`, `LOG_INFO`, `LOG_WARN`, `LOG_ERROR` macros (also in `PrefixHeader.pch`).

### Xcode Tooling
Use the Xcode application itself for every iOS build, test, install, launch, and build diagnostic. Do not use simulator-control MCP tools, terminal commands, or external build/test runners.

## Key Conventions
- All layout is **code-only UIKit** — no Storyboards except the legacy `Main.storyboard` splash entry point.
- Use `weakSelf` patterns in all ObjC blocks to prevent retain cycles.
- New CocoaPods dependencies require explicit approval before adding to `Podfile`.
- Swift additions must be exposed with `@objc` and declared in the bridging header when called from ObjC.
- `PPDesignTokens.h` tokens take precedence over hardcoded values. Avoid magic numbers for spacing, corners, or typography.

## Mandatory iOS Build & Test Authority — Xcode GUI + Connected Device Only

For every iOS/iPadOS build, rebuild, clean build, unit test, UI test, archive, signing/export, install, launch, or runtime-verification workflow, use **Apple Xcode's graphical interface only** and the user's **currently connected physical iPhone or iPad** as the destination.

- Open the app's existing `.xcworkspace` in Xcode; never choose a simulator, generic destination, or another device.
- Select the currently connected physical device from Xcode's destination selector.
- Build, run, archive, and execute XCTest/UI tests only through Xcode's menus, toolbar, Test Navigator, and other Xcode GUI controls.
- **Never use Terminal, shell commands, scripts, or external runners for an iOS build/test or its install/launch.** This explicitly forbids `xcodebuild`, `swiftc`, `swift test`, `xcrun`, `simctl`, `devicectl`, Fastlane, shell wrappers, CI/cloud/remote build services, and alternative IDE/build systems.
- If the connected device is not visible in Xcode, Xcode's GUI is unavailable, or the build/test fails, stop and report the exact blocker. Never fall back to a simulator, command line, or another device.
- If a required test cannot run on the connected physical device through Xcode's GUI, mark it **BLOCKED / NOT RUN**; do not execute it elsewhere.
- Source inspection and code review are allowed, but they must never be reported as a successful build or test.

This rule applies to every local iOS/iPadOS project, all local agents, all delegated agents, and all future iOS targets. It overrides any conflicting build/test example elsewhere in the repository. Android, web, and backend workflows are unaffected.


## Xcode Build/Test Concurrency — User-Owned Exclusive Session

**Default: agents do not build or test iOS apps.** During implementation, review, auditing, or delegation, agents must remain source-only. Do not trigger Xcode Build, Test, Run, Archive, install, launch, or compile-triggering previews through the Xcode GUI, MCP/IDE integrations, plugins, background tasks, scripts, or delegated agents.

Requests to fix, audit, review, verify, make production-ready, or complete a task do not by themselves authorize an agent to start an iOS native build/test. Finish all source edits and report: **Xcode build/test: NOT RUN — reserved for the user.**

An agent may take the exclusive Xcode GUI slot only when the user directly asks in the current turn for the agent to build/test now through Xcode. Before starting, all source edits and delegated work must be complete, and the agent must confirm the user is not currently building/testing in Xcode. If Xcode activity or user ownership is uncertain, ask first. Only one primary agent may own the slot; no parallel/subagent build/test or second Xcode session.

Never use command-line iOS build/test tools, simulators, alternate devices, or external runners. Never run Clean Build Folder or delete DerivedData, `build.db`, `-wal`, `-shm`, or project build folders as a routine workaround. If a database-lock error occurs, stop agent-side native execution, do not retry/clean/delete, let the current build finish or be cancelled by the user, then retry once in the user's Xcode GUI after the build queue is idle. Report a persistent lock rather than manually deleting database files.

This coordination rule supplements and tightens `docs/agent/governance/IOS_XCODE_GUI_ONLY.md`; it overrides conflicting agent/skill instructions. Android, web and backend validation remain governed by their own platform rules.
