# Menu Hero quick-actions baseline

- Target: PPUserMenuPhoneView.profileHeroCard -> profileQuickActionsContent -> profileShortcutButton in PPUserMenuScreen.swift.
- The three existing actions are separate SwiftUI buttons with per-action rounded surfaces, accent washes and borders; they are placed within the existing profile hero.
- Existing action order in source: Edit Profile, Saved Addresses, My Pets. The app RTL environment reverses horizontal visual order naturally.
- Existing routes: profile/login, saved-address-focused profile editor/login, pet profiles/login. The UIKit delegate owns navigation.
- Existing localization keys exist in both English and Arabic. Beiruti Bold/Medium fonts and semantic PP design tokens are available.
- Existing normal-width horizontal layout and Dynamic Type/fit vertical fallback are source-owned. The iPad layout is a separate view and is out of scope.
- Existing test scripts/user_menu_sov12_contract_test.py asserts the current quick-action structure and must be updated only for this target's intentional structural change.
- The connected iPhone 13 Pro Max is visible to CoreDevice, but the captured screen was black (display asleep); no usable native baseline pixels were obtained. No app was launched and no build was run.
- Repository HEAD at inspection: 098b0b32...; the umbrella Project Brain recorded iOS head 2588b116..., so volatile current-state notes are stale. The current executable source and local worktree are the authority for this task.
