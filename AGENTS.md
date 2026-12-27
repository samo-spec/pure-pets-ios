# Pure Pets Project Brain Satellite — Consumer iOS

This repository is a core Pure Pets platform repository. These instructions make the Project Brain active when Consumer iOS is opened independently.

## Brain Boot Contract

1. Locate the umbrella PurePetsProjects checkout when available and read its bootloader, Project Brain index, governance, affected feature-map entry, skill-routing map and security map when applicable.
2. If unavailable, use current iOS source as local truth and do not invent backend or cross-platform contracts.
3. pure-pets-infra is authoritative for Firebase schema, security, Cloud Functions and backend lifecycle.
4. Pure Pets iOS is the default consumer UX/behavior parity reference for all other clients.
5. Performance diagnosis and optimization use $volt; native visual redesign defaults to RUNA.
6. Do not recursively inspect every Pure Pets repository by default.

Machine pointer: `project-brain.json`.

## Local Authority

Consumer iOS owns the consumer experience: Objective-C/Swift UIKit architecture, layout, motion, design tokens, and local cache/presentation.

Performance authority: $volt owns measured native client-side performance diagnosis, optimization and regression evidence. Use FIRECORE by default for backend work under Infra.

## Architecture Invariants

- **Code-only UIKit** — no Storyboards/XIBs except the legacy `Main.storyboard` splash entry point.
- Do NOT convert to SwiftUI unless explicitly requested.
- Objective-C primary with Swift bridges (`Pure Pets-Bridging-Header.h`, `@objc` required for Swift callable from ObjC).
- Always use `kLang(@"key")` for user-facing strings — never hardcode. Add entries to `ar.lproj/Localizable.strings` and `en.lproj/Localizable.strings`.
- Use leading/trailing Auto Layout anchors — never left/right (RTL safety).
- `AppManager` (`AppMgr` macro) is the global singleton — owns Firestore ref (`dF`), user session.
- `GM` is the stateless utility class — fonts, colors, image loading, shadows.
- Design tokens in `PPDesignTokens.h` — use macros (`PPSpaceBase`, `PPCornerCard`, `AppPrimaryClr`, etc.), never magic numbers.
- `QIBPayment.framework` is **device-only** — the simulator cannot link it.

## Security & Approval

- UI permission visibility is not server authorization.
- Never ingest `.env`, Firebase credentials, API keys, private keys, signing material or auth tokens into memory.
- Canonical/historical memory never grants current deployment, production or destructive approval.

## Execution Boundary

Use the approved local CLI shortcuts for the six named Pure Pets Debug rebuild/install/launch workflows. All other iOS builds/tests retain the Xcode GUI policy in `docs/agent/governance/IOS_XCODE_GUI_ONLY.md`.

## UX Command Triggers

For explicit `Apex UX` / `UXDesign Apex` requests, use the local APEX protocol and mandatory opening in the umbrella `docs/agent/ux-protocols/TRIGGER_ROUTING.md`; invoke `$apex` for that task only. For explicit `Orion UX` requests, invoke `$orion`. The local protocol documents and installed plugin skill contracts are authoritative. Preserve all supplied targets and constraints. Use RUNA by default for UI and FIRECORE for backend work under Infra.

## Freshness

When the umbrella brain is available, compare this repository HEAD with the recorded iOS snapshot and inspect only task-relevant changed ranges on mismatch.

## Native Build/Run Routing — User-approved CLI shortcuts

**This section is authoritative and supersedes any earlier blanket Xcode-GUI-only prohibition, but only for the six named Pure Pets Debug rebuild/install/launch workflows.** An agent may execute a build only when the user explicitly invokes one of these shortcut names in the current turn. Do not open Xcode.app or Android Studio for these actions.

- `run ios users` → `$HOME/bin/run-ios-users`
- `ios admin` → `$HOME/bin/ios-admin`
- `ios pro` → `$HOME/bin/ios-pro`
- `android pro` → `$HOME/bin/android-pro`
- `android users` → `$HOME/bin/android-users`
- `android admin` → `$HOME/bin/android-admin`

Run the matching wrapper; do not reconstruct commands manually. The shared dispatcher uses `xcodebuild` + `devicectl` for iOS and Gradle + ADB for Android. Use the matching `.agents/skills/<shortcut>/SKILL.md` for the exact project target. `--dry-run` is non-executing; `--build-only` skips install/launch.

**Authorization boundary:** This covers Debug rebuild, install, and launch only. It does not authorize XCTest/UI tests, Android tests, archives, release signing/export, publishing, backend deployment, Firebase changes, or source edits. Generic requests to fix, audit, review, verify, or finish code do not automatically trigger a build.

**Execution safety:** Use a paired physical iPhone/iPad or authorized ADB device. If the device is unavailable or a command fails, report the blocker and preserve the log; never claim a build/install/launch step succeeded without its actual success result. Run one native build at a time. Do not clean, delete DerivedData/Gradle caches, or remove build databases. Apple provisioning updates require separate authorization.

All other iOS/iPadOS targets and workflows retain the existing Xcode GUI policy unless the user explicitly changes it.
