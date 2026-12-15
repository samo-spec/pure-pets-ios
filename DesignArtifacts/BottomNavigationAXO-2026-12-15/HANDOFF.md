> **Superseded follow-up (2026-12-16):** The earlier changes modified the legacy UIKit UITabBar, but the active iOS 17+ screen was rendering SwiftUI PPCommandDeckTabBar, so the screenshot remained on the old floating capsule. The duplicate أضف label was caused by simultaneous SwiftUI and UIKit Create controls. The authoritative correction and current handoff are in DesignArtifacts/BottomNavigationAXO-2026-12-16/. Do not treat the 2026-12-15 source-only change as completion of the visible dock redesign.

# Handoff — Pure Pets Bottom Dock AXO

## Current state

The user-approved Recommended dock concept has been applied to the iOS Users app source. No build, test, simulator launch, device launch, backend deployment or production mutation was performed.

## Start here

- Workspace: Pure Pets.xcworkspace
- Scheme: Pure Pets
- Main source: Pure Pets/MainApp/ModrenAppVC/PPRootTabBarController.m
- Localization: Pure Pets/ar.lproj/Localizable.strings, Pure Pets/en.lproj/Localizable.strings
- Task evidence: DesignArtifacts/BottomNavigationAXO-2026-12-15/

## What changed

The dock is now a full-width opaque shelf with a fine separator, a rounded soft-pink selected state, a dedicated raised pink Create plus, and a unified Inbox tab titled الوارد / Inbox with tray.full / tray.full.fill. The old root-dock gradient fade is retired; the independent cart floating-bar fade is untouched. Order History uses a simpler bag symbol. The five tab indices and controller order are unchanged.

The center Create action still calls presentBottomSheet and announces the localized Add label with a hint describing the ad, used-item and community-report options. The profile avatar, unread message count owner, chat and notification routing, authentication gates, and existing destination controllers remain in place. Nova visibility is preserved; any legacy root Nova control remains trailing-safe-area anchored.

## Verification boundary

Static checks passed for the changed source diff and both .strings files. AXO source audit returned lexical hints elsewhere in the controller and is not a certification. AXO's execution plan is BLOCKED/UNVERIFIED because Xcode is user-owned and the project policy requires GUI execution. Native build and device runtime are still unverified.

## Required next action

Use Xcode GUI on the connected physical device. Check Arabic and English layouts, Inbox selection, unread badge, Create action sheet, Order History route, profile avatar, Nova placement, VoiceOver, Dynamic Type, Reduce Motion, light/dark and compact widths. Update this handoff and CHECKPOINT.md with the actual build and device evidence afterward.

## Recovery / preservation

- baseline/ contains byte-for-byte copies of the three target files as they existed before this task (including any pre-existing local edits).
- baseline-source-hashes.json records those starting hashes.
- baseline/pre-existing-worktree-diff.patch records the pre-existing tracked changes in the target files.
- implementation-only.patch contains only the delta introduced by this task relative to those baseline copies.
- post-change-source-hashes.json records the resulting hashes.

If rollback is needed before further edits, first confirm the three target files have not received newer changes, then restore only those three files from baseline/. Do not use git reset --hard, git clean, or whole-repository checkout: the worktree contains unrelated user work.
