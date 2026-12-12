# Pure Pets Project Brain Satellite — Consumer iOS

This repository is a core Pure Pets platform repository. These instructions make the Project Brain active when Consumer iOS is opened independently.

## Brain Boot Contract

1. Locate the umbrella PurePetsProjects checkout when available and read its bootloader, Project Brain index, governance, affected feature-map entry, skill-routing map and security map when applicable.
2. If unavailable, use current iOS source as local truth and do not invent backend or cross-platform contracts.
3. pure-pets-infra is authoritative for Firebase schema, security, Cloud Functions and backend lifecycle.
4. Pure Pets iOS is the default consumer UX/behavior parity reference for all other clients.
5. Performance diagnosis and optimization use $volt; native visual redesign remains on ORION.
6. Do not recursively inspect every Pure Pets repository by default.

Machine pointer: `project-brain.json`.

## Local Authority

Consumer iOS owns the consumer experience: Objective-C/Swift UIKit architecture, layout, motion, design tokens, and local cache/presentation.

Performance authority: $volt owns measured native client-side performance diagnosis, optimization and regression evidence. Firebase/backend contracts remain owned by Mission Control V3.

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

All iOS builds and tests must use Xcode's graphical interface on the user's currently connected physical device only. No Terminal/CLI, scripts, simulators, generic destinations, or external runners. See the umbrella `docs/agent/governance/IOS_XCODE_GUI_ONLY.md`.

## UX Command Triggers

For explicit `Apex UX` / `UXDesign Apex` requests, use the local APEX protocol and mandatory opening in the umbrella `docs/agent/ux-protocols/TRIGGER_ROUTING.md`; invoke `$apex` for that task only. For explicit `Orion UX` requests, invoke `$orion`. The local protocol documents and installed plugin skill contracts are authoritative. Preserve all supplied targets and constraints. Unqualified native UI work retains default ORION routing.

## Freshness

When the umbrella brain is available, compare this repository HEAD with the recorded iOS snapshot and inspect only task-relevant changed ranges on mismatch.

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
