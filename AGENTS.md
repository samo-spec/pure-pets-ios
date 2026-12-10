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

Builds are strictly allowed ONLY on the connected physical device (**iPhone 13 Pro Max**), strictly using default DerivedData path `/Users/mohammedahmed/Library/Developer/Xcode/`. Never use simulator SDK. Code review is sufficient for Obj-C / Swift verification.

## UX Command Triggers

For explicit `Apex UX` / `UXDesign Apex` requests, use the local APEX protocol and mandatory opening in the umbrella `docs/agent/ux-protocols/TRIGGER_ROUTING.md`; invoke `$apex` for that task only. For explicit `Orion UX` requests, invoke `$orion`. The local protocol documents and installed plugin skill contracts are authoritative. Preserve all supplied targets and constraints. Unqualified native UI work retains default ORION routing.

## Freshness

When the umbrella brain is available, compare this repository HEAD with the recorded iOS snapshot and inspect only task-relevant changed ranges on mismatch.

## Mandatory iOS build authority — Xcode only

For every iOS build, rebuild, clean build, test build, archive, signing/export, install-and-run workflow, use Apple Xcode exclusively (Xcode IDE or its official `xcodebuild` tool). Use Xcode's native project/workspace, scheme, configuration and destination. Never substitute SwiftPM CLI builds, direct `swiftc` compilation, third-party build systems, remote/cloud build services, or other build wrappers. If Xcode is unavailable or fails, stop and report the blocker; do not fall back to another build system. This rule applies to Users, Pro, Admin and all future iOS targets, all agents and delegated tasks. Android builds are unaffected.
