# GEMINI.md — Pure Pets Project Brain Satellite: Consumer iOS

This repository is the Consumer iOS reference implementation for Pure Pets (`pure-pets-49199`).

## Brain Boot Contract
1. For cross-repository context, locate sibling `PurePetsProjects` and read `AGENTS.md` and `docs/agent/INDEX.md`.
2. `pure-pets-infra` is authoritative for backend schema, rules, Cloud Functions, and lifecycle.
3. Pure Pets iOS is the default consumer UX/parity reference for all other clients.
4. Machine pointer: `project-brain.json`.

## Local Architecture Invariants
- Code-only UIKit (no Storyboards/XIBs except splash).
- Objective-C primary with Swift bridges (`Pure Pets-Bridging-Header.h`, `@objc`).
- Design tokens in `PPDesignTokens.h`.
- RTL leading/trailing layout, `kLang(@"key")` localization.
- `AppManager` (`AppMgr`) global singleton, `GM` stateless utility.
- All iOS builds/tests: Xcode GUI only on the user's currently connected physical iPhone/iPad. Never CLI, scripts, simulators, or external runners.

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
