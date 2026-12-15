# Handoff — Pure Pets Users iOS Dock Repair

## Current state

The screenshot issue has been traced to the active SwiftUI command dock, and the source repair is applied. Native build, unit tests and device runtime are still unverified.

## Start here

- Workspace: Pure Pets.xcworkspace
- Scheme: Pure Pets
- Active visible dock: Pure Pets/MainApp/ModrenAppVC/SwiftUIRoot/Views/ PPCommandDeckTabBar.swift
- Full-width surface host: Pure Pets/MainApp/ModrenAppVC/SwiftUIRoot/Views/PPRootBottomOverlayView.swift
- UIKit/SwiftUI ownership bridge: Pure Pets/MainApp/ModrenAppVC/PPRootTabBarController.m
- Regression tests: Pure Pets/MainApp/ModrenAppVC/SwiftUIRoot/Tests/PPRootParityTests.swift
- Evidence folder: DesignArtifacts/BottomNavigationAXO-2026-12-16/

## Root cause

The SwiftUI root is enabled in AppManager.m; PPRootSwiftCoordinator hides the native UITabBar and renders the SwiftUI PPCommandDeckTabBar. The previous 2026-12-15 changes only modified the hidden native bar. Separately, the UIKit leadingTabButton was also created while the SwiftUI dock rendered its own Create action. The coordinator's early return on the SwiftUI path did not remove the UIKit button, so its label persisted across pushed-screen hide/restore and duplicated أضف.

## Implementation

The actual SwiftUI dock is now full width with a material surface and hairline, a rounded selected plate matching the Admin dock geometry, Inbox/tray identity, and one Create action. pp_removeLegacyCenterCreateControl is called at SwiftUI setup and during coordinator hide/restore transitions. The UIKit Create button remains available for iOS 15/16 and explicit legacy mode. The 16pt bottom breathing space and one-time safe-area clearance are preserved.

## Validation boundary

- Targeted diff hygiene: PASS.
- Arabic/English strings parse: PASS.
- Structural source contract: 20/20 PASS.
- ORION source audits: static hints only; not compilation or runtime proof.
- Xcode build: NOT RUN.
- Unit tests: UPDATED, NOT RUN.
- Physical-device capture: NOT RUN.
- No backend/deployment changes.

## Next action

Run run ios users only when explicitly requested/authorized. Then verify the runtime acceptance list in CHECKPOINT.md, especially the push/return cycle and single Create label. Update this handoff and checkpoint with actual build/device evidence. Do not claim that the current screenshot has been replaced until a new app binary is installed and captured.

## Preservation / rollback

- baseline/ contains task-start copies of all five changed files.
- baseline-source-hashes.json records their task-start hashes.
- implementation-only.patch contains only this follow-up's changes relative to those copies.
- baseline/pre-existing-target-diff.patch records unrelated edits already present before this follow-up.
- current-target-diff-including-preexisting.patch includes both existing and current target diffs.
- Do not use git reset --hard, git clean, or whole-repository checkout. The worktree contains unrelated user changes.
