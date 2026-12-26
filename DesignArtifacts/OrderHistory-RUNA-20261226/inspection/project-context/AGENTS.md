# AGENTS.md — Pure Pets Platform Brain Bootloader

> Firebase project: `pure-pets-49199`  
> Primary language: Arabic (RTL) · Secondary: English (LTR)

This file is intentionally small. Do **not** rebuild platform understanding by recursively scanning every repository. Use the persistent Project Brain under `docs/agent/` and inspect source incrementally.

## Required Boot Sequence

Before substantive work:

1. Read `docs/agent/INDEX.md`.
2. Read `docs/agent/governance/GOVERNANCE.md`.
3. Select the affected domain in `docs/agent/maps/FEATURE_MAP.md`.
4. Select the delivery surface in `docs/agent/maps/SKILL_ROUTING.md` and activate its entry skill before editing source.
5. Read `docs/agent/maps/DATA_SECURITY_MAP.md` for Firebase/security/data-sensitive work.
6. Read `docs/agent/state/CURRENT_STATE.md` only when freshness matters.
7. Inspect only the source/tests/rules necessary for the selected domain.

Machine-readable routing and observed heads are in `docs/agent/brain-manifest.json`.

## UX Command Triggers

Before routing a native UI/UX request, check `docs/agent/ux-protocols/TRIGGER_ROUTING.md`. `AXO Target: <screen or component>` invokes AXIOM OMEGA 1.3.0 with the full prompt in `docs/agent/ux-protocols/AXO_FULL_PROMPT.md`. For an actual target invocation, start the first visible response exactly with `OK SAM AXO STARTING`. Pass the target and constraints to AXIOM. Other explicit UX triggers and the default route remain governed by the routing document.

For `lum <target>`, `LUM Target: <target>` or `/lum <target>` (case-insensitive), use LUMA 1.0.0 for that request. Start a real invocation with `OK SAM LUM STARTING` before tools, then load `docs/agent/ux-protocols/LUM_FULL_PROMPT.md` and `docs/agent/ux-protocols/TRIGGER_ROUTING.md`. Preserve scope and attachments. A clear current attachment can supply the target. Quoting or configuring the command does not activate it.

For `runa <target>`, `RUNA Target: <target>` or `/runa <target>` (case-insensitive), use RUNA 1.0.0 for that request. Start a real invocation with `OK SAM RUNA STARTING` before tools, then load `docs/agent/ux-protocols/RUNA_FULL_PROMPT.md` and `docs/agent/ux-protocols/TRIGGER_ROUTING.md`. Preserve scope and attachments. A clear current attachment can supply the target. Quoting or configuring the command does not activate it.

## Source of Truth

For the affected concern:

1. current executable source / Firestore & Storage rules / runtime configuration;
2. tests and CI contracts;
3. this file + `docs/agent/governance/GOVERNANCE.md`;
4. repo-local `AGENTS.md` and approved architecture contracts;
5. verified canonical memory;
6. generated/derived maps;
7. historical handoffs, audits and conversations.

Concern-specific authority:

- **Pure Pets Infra** wins Firebase schema, rules, functions, indexes, storage, server authorization and backend lifecycle conflicts.
- **Pure Pets iOS** is the default consumer UX/behavior parity reference unless an explicit platform-specific decision differs.
- **pure-pets-command-center** is the Console shell/navigation/workspace authority.
- Repo-local guidance may tighten these rules; it may not silently weaken security, permissions, audit or approval boundaries.

## Skill Routing

Bind the work to one entry skill before reviewing or editing source. Full routing, precedence and binding rules live in `docs/agent/maps/SKILL_ROUTING.md`; the machine-readable form is `skill_routing` in `docs/agent/brain-manifest.json`.

| Surface | Entry skill |
|---|---|
| Native iOS/Android performance (all app variants) | volt → measured native performance engineering |
| Consumer iOS UI/UX (`Pure Pets IOS/`) | `orion` → nine ORION v1.0 — ABSOLUTE OMEGA specialists |
| Pro iOS UI (`Pure Pets Pro/`) | `orion` → nine ORION specialists |
| Consumer Android UI (`Pure Pets Android/`) | `orion` → native Android lane |
| Pro Android UI (`Pure Pets Pro Android/`) | `orion` → native Android lane |
| Admin Android UI (`Pure Pets Admin Android/`) | `orion` → native Android lane; staff contracts unchanged |
| Console (`Pure Pets Console/`) | `command-center-nextgen-v1-dispatch` → `-console` (+ installed `pure-pets-command-center`) |
| Admin iOS UI (`Pure Pets Admin/`) | `orion` (Command Center retains staff contract authority) |
| Console + Admin, one behavior | `command-center-nextgen-v1-dispatch` → `-parity` |
| Backend for any platform | `pure-pets-firebase-mission-control-v3` |
| Cross-repository platform review | Full workspace, multi-app journey, platform security/architecture or release-readiness review | `pure-pets-platform-review` → existing domain specialists; read-only by default |

- `pure-pets-platform-review` coordinates whole-platform reviews but never overrides Infra, Command Center, ORION/APEX, VOLT or other repository authorities.
- The backend slice of a client task always routes to Mission Control V3. A UI skill never defines a server contract.
- Native iOS/Android performance diagnosis and optimization route to $volt; ORION remains the visual design authority, and backend slices always escalate to Mission Control V3.
- Command Center retains staff contract authority; ORION v1.0 — ABSOLUTE OMEGA owns native UI design.
- Pro iOS UI is owned by ORION v1.0 — ABSOLUTE OMEGA for user experience and native design craft. Consumer Android UI is routed to the ORION native Android lane; Pro Android and Admin Android use ORION under repo-local authority. Android migrations preserve iOS as a read-only reference and existing Activity navigation.
- Skill routing selects the driver, not the authority. Repository authority in this file and `governance/GOVERNANCE.md` still wins.

## Universal Invariants

- Never remove an existing feature merely because it appears unused.
- Never guess Firebase structure when Infra can establish it.
- Never rename existing Firestore collection identities casually; `PermisstionsCol` is intentionally historical.
- Never bypass App Check, authentication, ownership/scope or permission layers.
- Never weaken Firestore/Storage rules to make a client flow pass.
- Never hardcode user-facing product strings when the platform localization mechanism exists.
- Arabic RTL and English LTR must remain behaviorally supported.
- Sensitive writes preserve: `authenticate -> authorize -> validate -> business logic -> persist -> audit`.
- UI permission visibility is not server authorization.
- Never ingest `.env` contents, credentials, signing material, API keys, private keys or auth tokens into project memory.
- Canonical/historical memory never counts as live approval.
- Do not deploy, publish, release, mutate production or perform destructive migration unless explicitly authorized for the current task.

## Platform-Specific Hard Rules

### iOS Consumer

- Primarily code-only UIKit; do not migrate to SwiftUI unless explicitly requested.
- Preserve Objective-C/Swift bridging requirements (`@objc` and bridging-header exposure where needed).
- Use existing PP design tokens and reusable primitives before introducing replacements.
- Use logical leading/trailing layout behavior and the existing localization mechanism for RTL safety.
- `AppManager`/`AppMgr` remains the global state/Firebase singleton; `GM` remains the stateless utility layer.
- Keep business/Firebase logic out of reusable design-only layers.
- QIB integration is physical-device constrained.

### Console

- React/Vite/TypeScript architecture and existing session/permission/route contracts must be preserved unless the task explicitly changes them.
- Use the existing dynamic Firebase import pattern.
- Do not introduce `writeBatch` where the platform contract forbids it.
- Reuse Command Center/shared `pp-*` primitives before creating competing shell/design systems.
- A route is not “migrated” until it is actually integrated with behavior, permissions, states, RTL/LTR and verification evidence.

### Android

- Kotlin + Jetpack Compose architecture.
- Preserve Activity-based navigation; do not migrate to Navigation Compose without an explicit architecture decision.
- Reuse existing theme/design/cache/network facilities before adding parallel systems.
- Firestore remains authoritative remote state even when memory/Room caches are used.

### Admin / Pro

- Preserve UIKit/Objective-C-heavy architecture, existing singleton managers, permission models and callable mutation boundaries.
- Do not replace authorization with dashboard visibility or client-side role checks.

### Cloud Functions / Infra

For sensitive writes, preserve the server chain:

`validateAuth() -> requirePermission(...) -> validate input -> business logic -> writeAuditLog(...)`

Missing required audit evidence is a defect.

## Execution Policy

Repository READMEs may document commands without granting an agent permission to run them.

- **iOS/Admin/Pro:** follow `docs/agent/governance/IOS_XCODE_GUI_ONLY.md`. Every iOS build and test must run through Xcode's graphical interface on the user's currently connected physical device only; no command-line or simulator route.
- **Console:** `npm run build` is the normal build gate when execution is authorized.
- **Android:** Gradle compile/build checks are normal when execution is authorized.
- **Infra:** loading/tests/emulators are preferred verification; Firebase deploy is a release action and requires explicit approval.

ArmorCodex additionally requires approval for Firebase deploy, git push and production mutations, and denies agent `.env` reads/writes.

## Memory & Freshness

- Do not persist raw chat transcripts as project truth.
- Store durable facts/decisions with source provenance.
- Current-state snapshots must be refreshed when the relevant repository HEAD changes.
- A HEAD mismatch invalidates only affected volatile context, not the entire project brain.
- Generated/vendor/build/archive/binary paths are excluded from semantic indexing unless directly relevant.
- `PPAgent` is experimental artifact/tooling storage, not runtime product authority.

Canonical memory lives at `docs/agent/canonical-memory/`. Validate the local brain with:

```bash
python3 tools/project-brain/brain_check.py
```

When the Canonical Memory Verifier skill is available locally, its verifier is the stronger conformance gate for the bundle.

## Nova Core Rule

Nova is a dynamic platform agent, not a scripted chatbot.

- Never hardcode Nova answers or fixed business/support decisions into product UI.
- Teach responsibilities, permissions, workflows and platform rules.
- Runtime answers must come from real runtime context/tools/data according to authorization.

## Completion Standard

Do not call work “100/100”, “world-class” or complete from implementation presence alone. Require evidence appropriate to the changed surface: integration, behavior, negative/error/loading/empty states, permissions/security, RTL/LTR, accessibility/responsiveness for UI, and passing build/tests when execution is authorized.

## Redesign Trigger Rule

Whenever the user attaches screenshot(s) / image(s) and includes the keyword "Redsign" or "Redesign" (case-insensitive) in any chat prompt, immediately and unconditionally adopt the following design mandate as your core directive for that screen:

> "Reinvent this screen from absolute first principles—preserve only its essential purpose, data, workflows, and product constraints; reject the existing composition and all generic SaaS/UI conventions; use maximum creative, product, UX, visual, spatial, interaction, motion, behavioral, and systems intelligence to create a category-defining interface beyond FAANG and flagship app-grade standards: alive, joyful, tactile, emotionally engaging, unexpectedly intelligent, unmistakably original, studio-crafted to obsessive pixel-level detail, structurally elegant, responsive, accessible, scalable, implementation-realistic, production/build-grade, and coherent with the product’s design language—every surface, transition, state, hierarchy, microinteraction, empty state, feedback mechanism, and spatial relationship must feel intentionally authored, useful, delightful, and years ahead of today’s best products, while avoiding decoration without purpose, gimmicks, template aesthetics, visual noise, and concept-art ideas that cannot actually ship.  Do not stop at the first good solution: internally explore multiple radically different design directions, challenge your own assumptions, combine the strongest ideas, and only implement the direction that represents the highest-quality, most original, most intelligent, and most buildable solution you can produce."

## Redesign iPad Trigger Rule

Whenever the user attaches screenshot(s) / image(s) and includes the keyword "Redsign ipad" or "Redesign ipad" (case-insensitive) in any chat prompt, immediately and unconditionally adopt the following design mandate as your core directive for that screen:

> "Reinvent this screen for ipad only from absolute first principles—preserve only ios layout and  its essential purpose, data, workflows, and product constraints; reject the existing composition and all generic SaaS/UI conventions; use maximum creative, product, UX, visual, spatial, interaction, motion, behavioral, and systems intelligence to create a category-defining interface beyond FAANG and flagship app-grade standards: alive, joyful, tactile, emotionally engaging, unexpectedly intelligent, unmistakably original, studio-crafted to obsessive pixel-level detail, structurally elegant, responsive, accessible, scalable, implementation-realistic, production/build-grade, and coherent with the product’s design language—every surface, transition, state, hierarchy, microinteraction, empty state, feedback mechanism, and spatial relationship must feel intentionally authored, useful, delightful, and years ahead of today’s best products, while avoiding decoration without purpose, gimmicks, template aesthetics, visual noise, and concept-art ideas that cannot actually ship.  Do not stop at the first good solution: internally explore multiple radically different design directions, challenge your own assumptions, combine the strongest ideas, and only implement the direction that represents the highest-quality, most original, most intelligent, and most buildable solution you can produce."

## Redesign Both (iPad & iPhone) Trigger Rule

Whenever the user attaches screenshot(s) / image(s) and includes the keyword "Redsign both" or "Redesign both" (case-insensitive) in any chat prompt, immediately and unconditionally adopt the following design mandate as your core directive for that screen:

> "Reinvent this screen/s for ipad and iphone seperatelly from absolute first principles—preserve only ios layout and  its essential purpose, data, workflows, and product constraints; reject the existing composition and all generic SaaS/UI conventions; use maximum creative, product, UX, visual, spatial, interaction, motion, behavioral, and systems intelligence to create a category-defining interface beyond FAANG and flagship app-grade standards: alive, joyful, tactile, emotionally engaging, unexpectedly intelligent, unmistakably original, studio-crafted to obsessive pixel-level detail, structurally elegant, responsive, accessible, scalable, implementation-realistic, production/build-grade, and coherent with the product’s design language—every surface, transition, state, hierarchy, microinteraction, empty state, feedback mechanism, and spatial relationship must feel intentionally authored, useful, delightful, and years ahead of today’s best products, while avoiding decoration without purpose, gimmicks, template aesthetics, visual noise, and concept-art ideas that cannot actually ship.  Do not stop at the first good solution: internally explore multiple radically different design directions, challenge your own assumptions, combine the strongest ideas, and only implement the direction that represents the highest-quality, most original, most intelligent, and most buildable solution you can produce."

## Stock Trigger Rule

Whenever the user sends the keyword "stock" (case-insensitive, standalone or primary command) in any chat prompt, immediately and unconditionally execute:
`node "Pure Pets Infra/scripts/clear_stock_pos_accounting.js" both`
to safely and recursively wipe:
1. **Inventory / Stock Data:** `petAccessories` (including subcollections `inventoryUnits`, `pricingCommands`, `inventoryCommands`), `branchInventory`, `inventoryLots`, `inventoryLedger`, `inventoryAudits`, `inventoryDispositions`, `stockMovements`, `InventoryProjectionIntents`, `ProductCommerce`, `BranchProductCommerce`.
2. **POS Selling History:** `transactions` (including subcollections like `refunds`), `PosCustomers`.
3. **Orders & Orders-Related Data:** `Orders` (and subcollections: `events`, `systemNotifications`, etc.), `FulfillmentOrders` (and subcollections), `CheckoutCommands`, `OrderSupportCommands`, `ProviderOrderNotificationIntents`, `deliveryRequests`, `returnCases`, `livePetReturnCommands`, and customer subcollections under `UsersCol` (`orders`, `cartItems`, `savedForLater`).
4. **Payments History:** `transactions`, `qibSessions`, `ProviderLedger`.
5. **Accounting Data:** `AccountingDocuments`, `AccountingJournalEntries`, `AccountingDailySummaries`, `AccountingBalances`, `AccountingPeriods`, `AccountingBudgets`, `income`, `expenses`.
6. **Strict Invariant (Base Data):** Never touch or modify `UsersCol` (root profiles & addresses), `staff_users`, `PublicUserProfiles`, `branches`, `MainKindsCollection`, `AccountingAccounts`, `AccountingCategories`, `AccountingSettings`, `CommerceConfig`, `countries`, etc.

## Run Trigger Rule

Whenever the user sends the keyword "run" or the letter "r" (case-insensitive, standalone or primary command) in any chat prompt, immediately and unconditionally execute:
`./run_pro_android.sh` (or `cd "Pure Pets Pro Android" && ./gradlew clean assembleDebug && adb install -r app/build/outputs/apk/debug/app-debug.apk && adb shell am start -n com.purepets.pro/.MainActivity`)
to:
1. Clean previous build artifacts (`./gradlew clean`).
2. Rebuild the Debug APK (`./gradlew assembleDebug`).
3. Install the APK onto the connected Android device via ADB (`adb install -r -d app/build/outputs/apk/debug/app-debug.apk`).
4. Launch the Pure Pets Pro application on the device (`adb shell am start -n com.purepets.pro/.MainActivity`).

## ORION v1.0 — ABSOLUTE OMEGA default native UI design driver

- ORION v1.0 ABSOLUTE OMEGA is the default native UI design driver for Consumer, Pro and Admin on iOS/iPadOS and Android. An explicit `Apex UX` / `UXDesign Apex` trigger selects APEX for that invocation only, as defined in `docs/agent/ux-protocols/TRIGGER_ROUTING.md`; it does not change the default ORION route. Use explicit OMEGA for material work; keep focused fixes narrow. Prior UI generations are retired from active discovery. Command Center retains staff route, session and permission contracts; Console web and backend authorities are unchanged.
- On the ORION route, require orion_plan, orion_review and current native evidence. Never claim 100,000/100,000 without independently authenticated target evidence.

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

## Model Role and Switch Gate

- Model 6 Luna Medium is limited to inspection and evidence/data gathering for every task.
- Do not perform deep analysis/synthesis, implementation, coding, backend work, or UI/design direction while Luna Medium is active.
- After inspection is complete, report the findings and pause. Resume deeper reasoning or work only after the user changes to a higher model and explicitly indicates readiness to continue.
- This gate applies across task types and persists until the user changes this preference.
