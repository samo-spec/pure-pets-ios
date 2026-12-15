# FULL HANDOFF — AXO OMEGA / Pure Pets Users iOS Menu

**Handoff revision:** 1.2  
**Prepared:** 2026-12-16  
**Project:** Pure Pets Users iOS  
**Feature:** Full phone User Menu / Account Menu  
**Target view:** `PPUserMenuPhoneView`  
**Implementation file:** `Pure Pets/MainApp/UserFiles/PPUserMenuScreen.swift`  
**AXO profile:** OMEGA — SOVEREIGN  
**State:** Partial source implementation complete; native build/runtime and final certification are still pending.

> This is the authoritative continuation brief. A new agent/account should read this file first, then `HANDOFF.md`, `CHECKPOINT.md`, `DESIGN_DECISION.md`, `mission.json`, and the inspection evidence before doing anything else.

---

## 1. Exact repository and working location

Repository root:

`/Users/mohammedahmed/Desktop/PurePets/PurePetsProjects/Pure Pets Users IOS`

Workspace:

`Pure Pets.xcworkspace`

Xcode scheme:

`Pure Pets`

Primary source:

`Pure Pets/MainApp/UserFiles/PPUserMenuScreen.swift`

UIKit host/action owner:

`Pure Pets/MainApp/UserFiles/PPUserMenuViewController.m`

AXO artifact directory:

`DesignArtifacts/MenuScreenAXO-2026-12-16/`

The user asked for a complete handoff so work can resume from another account/session without repeating discovery or losing source ownership, decisions, evidence, or remaining work.

## 2. User objective and acceptance target

Redesign and finish the complete Pure Pets Users iOS phone menu based on the supplied screenshots and existing implementation. The menu is a consumer pet-marketplace navigation surface. It should make the common marketplace/account jobs immediately discoverable while remaining calm, readable, native, accessible, and trustworthy.

The established visual reading order is:

1. Account/profile identity area (existing content above the screenshot's visible scroll region).
2. Activity shortcuts in a 2×2 matrix at normal text sizes.
3. Full-width purchase-history route.
4. Quick preference actions.
5. Marketplace accent/color mode selector with two explicit choices.
6. Support/settings actions.
7. Logout as a visually separate destructive terminal action.

The screenshots supplied earlier show a partial scroll state. Do not infer that the profile/header is missing; do not delete or replace the existing upper content.

### Product principles

- Fast recognition beats decoration.
- One clear reading path and clear section hierarchy.
- Existing Beiruti typography and PP semantic tokens are the design system.
- Brand pink is an accent for selection/focus/confirmation, not a general background fill.
- No gratuitous gradients, glass, blur, shadows, decorative animation, or new iconography.
- No feature invention that changes backend or permission semantics.
- Native interaction feedback must respect Reduce Motion and existing app behavior.

## 3. Architecture and protected contracts

The following ownership was inspected and must remain intact:

| Concern | Existing owner | Rule |
|---|---|---|
| Phone menu composition | `PPUserMenuPhoneView` in SwiftUI | Keep the existing view and its established sections; improve in place. |
| Menu state | `PPUserMenuState` | Do not create a parallel source of truth. |
| SwiftUI-to-UIKit boundary | `PPUserMenuHostingController` / `PPUserMenuHostingDelegate` | Keep this as the single action boundary. |
| Navigation and business actions | `PPUserMenuViewController.m` | Do not duplicate route/Firebase logic in SwiftUI. |
| Bottom tab dock | Existing root tab-bar architecture (`PPRootTabBarController`) | Do not redesign or replace as part of this task. Menu scrolls behind/above its existing safe-area/dock arrangement. |
| Marketplace accent persistence | Existing accent state and persistence owner | Preserve existing UserDefaults/state keys and broadcast/refresh behavior. |
| Theme and language | Existing app settings/state owners | Preserve current persistence and refresh behavior. |
| Location and notifications | Existing system permission owners | Do not represent permission prompts as simple local toggles. |
| Authentication | Existing logged-in/logged-out gates | Preserve all route guards and login behavior. |
| Backend | Existing services | No backend change is authorized or required for this UI task. |

Preserve all existing action routes: cart, order history, favorites, ads, purchased items, production, settings, support, logout, login, notifications, theme, language, location, and marketplace accent actions. Do not invent counts, account values, location, permission status, or network data.

## 4. Selected design direction

**Name:** Calm Command Map.

This is a restrained synthesis of three candidates:

- Activity launchpad: preserve a spatial 2×2 shortcut matrix for the four frequent activity routes.
- Adaptive two-plane: at large Dynamic Type sizes, reflow the matrix into stacked rows rather than shrinking text.
- Single-surface command map: maintain clear semantic groups without excessive nested-card decoration.

Six structurally different candidates and their tradeoffs are documented in `inspection/concept-competition.json`:

1. Activity launchpad.
2. Task ledger.
3. Contextual control deck.
4. Profile-first workspace.
5. Adaptive two-plane.
6. Single-surface command map.

Rejected directions:

- Profile-first as the dominant default hierarchy: it adds vertical cost before common marketplace actions.
- All-row task ledger: less glanceable for frequently used shortcuts.
- Inline permission toggles: they can misrepresent OS-owned notification/location permission behavior.

Three reasoning rounds and their unresolved issues are documented in `inspection/invention-round-packets.json`. This was a model-authored sequential fallback, not evidence of independent parallel agents or a live prototype competition.

## 5. Changes already applied

Only this source file was modified by the current implementation pass:

`Pure Pets/MainApp/UserFiles/PPUserMenuScreen.swift`

Exact source refinements:

1. **Activity tile readability**
   - Title and subtitle may each wrap to two lines.
   - Removed aggressive minimum-scale shrinking and single-line truncation.
   - Tile vertical padding changed from 12pt to 13pt.
   - Tile minimum height changed from 78pt to 86pt.

2. **Marketplace accent selector feedback**
   - Existing ease animation changed to `.spring(response: 0.24, dampingFraction: 0.86)`.
   - Existing Reduce Motion condition remains respected.
   - The explicit selection button uses the existing `PPMenuCardButtonStyle(scaleAmount: 0.99)` for restrained press feedback.
   - No selection semantics, data, or persistence keys were changed.

3. **Bottom scroll clearance**
   - Phone menu content bottom padding changed from 140pt to 168pt to reduce the risk of the persistent bottom dock obscuring the final menu actions.
   - This is a conservative source adjustment; actual dock overlap still requires device testing.

No new navigation routes, user-facing strings, localization keys, models, backend operations, dependencies, permissions, persistence keys, or project configuration changes were introduced by this pass.

## 6. Exact current source revision

`PPUserMenuScreen.swift` SHA-256:

`ea18bc2f76b54dc1ce675ba24fce90d012bf599aea161cb14b2ff3acdb317668`

The same hash is recorded in `final-source-hash.txt` and `CHECKPOINT.md`.

The source baseline copied before edits is:

`baseline/PPUserMenuScreen.swift`

The UIKit owner baseline is:

`baseline/PPUserMenuViewController.m`

Pre-existing Arabic and English localization state was also preserved in:

- `baseline/Localizable.ar.strings`
- `baseline/Localizable.en.strings`
- `baseline/pre-existing-localization.patch`
- `baseline-source-hashes.txt`

These snapshots are for comparison/rollback only. Do not replace live localization files with the baseline snapshots.

## 7. AXO planning and evidence inventory

Read these files for detailed machine-readable evidence:

| File | Contents |
|---|---|
| `mission.json` | Full target, product intent, risk, capabilities, invariants and OMEGA profile. |
| `inspection/axiom-planning.json` | AXIOM OMEGA plan and initial execution-planning output. |
| `inspection/invention-round-packets.json` | Three invention/critique rounds. |
| `inspection/concept-competition.json` | Six candidate structures, tradeoffs, convergence and open issues. |
| `inspection/source-audit.json` | Swift syntax parse-only result, static hints and the later valid read-only Xcode workspace/scheme plan. |
| `inspection/continuation-audit.json` | Refreshed nine-role specialist plan, source hashes/byte counts for the three owners, and current Xcode execution boundary. |
| `SOURCE_REVIEW_CONTINUATION.md` | Re-evaluation of four static hints, interaction/adaptation facts, dock-clearance caution and remaining source/runtime risks. |
| `DESIGN_DECISION.md` | Human-readable design rationale, implementation and evidence limits. |
| `CHECKPOINT.md` | Completed and pending gate checklist. |
| `HANDOFF.md` | Short handoff and next action. |

AXO planning validated as OMEGA / SOVEREIGN. The strategy requires at least six concepts and three rounds; those artifacts are present. The strategy is not equivalent to final product certification.

## 8. Verification completed — and what it proves

### Completed

- AXIOM OMEGA plan validation succeeded.
- Invention strategy validation succeeded.
- Six different concept mechanisms were recorded.
- Three rounds of challenge and convergence were recorded.
- Swift compiler parse-only check completed with status `PARSED_SYNTAX_ONLY` and zero syntax errors.
- `git diff --check` passed for the changed Swift source.
- Eight scoped source/route/localization assertions passed, covering:
  - Activity title/subtitle wrapping.
  - Activity tile minimum height.
  - Spring transition.
  - Reduce Motion guard.
  - Bottom scroll clearance.
  - Existing UIKit action owner presence.
  - Existing accent-route owner cases.
  - Required menu localization keys in Arabic and English.
- Read-only AXO execution planning resolved the exact workspace `Pure Pets.xcworkspace` and scheme `Pure Pets` with no planning blockers for source-only inspection.

### Important limits

A parse-only syntax check does not typecheck the full app, link dependencies, build the target, execute code, or validate rendering. Static assertions do not prove correct UI behavior. The read-only execution plan is not a build receipt.

No Xcode build, XCTest, install, app launch, physical-device interaction, screenshots, VoiceOver pass, Dynamic Type AX5 pass, Reduce Motion runtime pass, performance measurement, or independent Proof review has been performed in this handoff state.

The repository's local execution policy identifies Xcode as user-owned GUI execution. Do not bypass that policy with CLI builds, simulator runs, parallel Xcode sessions, or DerivedData cleanup. Resume through the user's approved local shortcut/GUI workflow.

## 9. Static source-audit hints — handle carefully

`inspection/source-audit.json` reports four lexical `STATIC_HINT` findings:

- `hardcoded-user-facing-string` around line 757.
- `physical-direction-layout` around line 3245.
- `accessibility-name-missing` around line 350.
- `excessive-compositing` around line 2861.

These are bounded lexical hints, not confirmed defects and not target certification. The cited regions are outside the narrow source edits or may be false positives. Inspect their exact current source context before changing anything. Do not broaden this menu task into unrelated shared component/controller cleanup without a concrete reproduction and a separate scoped decision.

The large Arabic and English `.strings` files contain pre-existing duplicate keys. The scan found duplicates, but this pass introduced no new localization keys. Do not normalize or delete unrelated duplicate entries as part of the menu task.

## 10. Working-tree safety — critical for the next account

The repository already had many unrelated modified and untracked files before this menu task. The current task-scoped status is:

- Modified: `Pure Pets/MainApp/UserFiles/PPUserMenuScreen.swift` — this pass's intended source edit.
- Modified: `Pure Pets/ar.lproj/Localizable.strings` — pre-existing user work; not edited by this pass.
- Modified: `Pure Pets/en.lproj/Localizable.strings` — pre-existing user work; not edited by this pass.
- Untracked: `DesignArtifacts/MenuScreenAXO-2026-12-16/` — this pass's handoff/evidence folder.

There are additional unrelated modifications and untracked AXO/project files elsewhere in the repository. The overall working tree is intentionally dirty.

**Never run** `git reset --hard`, `git clean`, broad checkout/revert, mass formatting, pod install/update, project regeneration, dependency installation, or any operation that could overwrite or remove unrelated work. Do not assume this branch is clean. Do not revert files outside this task.

## 11. Required next execution sequence

### Gate A — resume without re-discovery

1. Read this file and all evidence paths in Section 7, including `SOURCE_REVIEW_CONTINUATION.md`.
2. Confirm the source SHA-256 in Section 6 before touching the file.
3. Confirm the existing dirty working tree; preserve unrelated changes.
4. Confirm the exact physical iPhone and that the approved `run ios users` shortcut is available.

### Gate B — build and run through approved local workflow

1. Open `Pure Pets.xcworkspace`.
2. Select scheme `Pure Pets`.
3. Select the user's connected physical iPhone (not a simulator).
4. Use the approved `run ios users` workflow or the user's Xcode GUI policy.
5. Record the exact result and any compile errors. Do not claim a build passed before it actually does.
6. If a compile error appears, fix only the owning source and preserve the current handoff/checkpoint after each meaningful task.

### Gate C — actual visual and interaction review

Capture actual device screenshots, not invented previews, at these states:

- Arabic RTL, normal text size, top and bottom menu positions.
- English LTR, normal text size, top and bottom menu positions.
- Arabic and English with large accessibility text (at least AX2 and AX5 where supported).
- Light and dark appearances.
- Marketplace accent choice before and after switching.
- Logged-in and logged-out account states where test data safely permits.
- Offline/loading/empty states that the existing app exposes.

Check:

- No text truncation, clipping, overlap or unexpected tile-height mismatch.
- Grid reflow at accessibility sizes.
- Mixed-direction text, numbers, badges, chevrons, country values and alignment.
- The final support/settings/logout actions remain reachable above the fixed dock.
- No content is obscured by the persistent bottom tab bar or home indicator.
- Every action opens the same existing destination and preserves authentication gates.
- Marketplace accent choice updates the same existing state and persists after navigation/relaunch as expected.

### Gate D — accessibility, motion and performance

- VoiceOver: meaningful labels, values, hints, reading order and no decorative icons announced as content.
- Dynamic Type through AX5: no clipped labels; stacked layout remains usable.
- Touch targets: minimum 44×44pt for all interactive controls.
- Increased Contrast and Reduce Transparency: verify actual visible boundaries.
- Reduce Motion: selector and pressed-state animations become immediate/appropriately reduced.
- RTL/LTR: use logical leading/trailing semantics; inspect bidirectional text.
- Performance: no repeated expensive compositing, layout loops, excessive view identity churn, or animation-driven scrolling jank.
- Reusable-cell stability: verify any reused menu cells/views retain correct action/state when account state changes.

### Gate E — final AXO Proof and closeout

1. Run the available focused source/native test suite permitted by the local execution policy.
2. Inspect the actual diff and verify no accidental changes.
3. Capture build logs and device screenshots as evidence.
4. Independently review hierarchy, spacing, typography, material/color, motion, interaction states, loading/empty/error/success, accessibility, RTL/LTR, performance, reusable-view stability and QA.
5. Update `CHECKPOINT.md`, `HANDOFF.md`, and this `FULL_HANDOFF.md` with exact results, dates, source hash, files changed, build/test outcome and unresolved issues.
6. Mark production-ready only if the native build, device runtime, visual QA, accessibility, regression and independent review gates pass. Otherwise leave the state explicitly blocked/unverified.

## 12. Rollback protocol

If rollback is explicitly requested, restore only the changed Swift source from:

`baseline/PPUserMenuScreen.swift`

to:

`Pure Pets/MainApp/UserFiles/PPUserMenuScreen.swift`

Before restoring, compare the current source and confirm no later user/agent changes have been added since this handoff. Do not restore the baseline UIKit controller or localization files unless a separately reviewed diff proves they were modified by this task (they were not modified by the current implementation pass). Never revert unrelated repository files.

## 13. Completion criteria

The menu task is complete only when all are true:

- The approved direction is implemented in the actual app and looks correct in native screenshots.
- Arabic RTL and English LTR are both correct.
- All existing routes, gates, state owners and persistence behaviors remain correct.
- Dynamic Type, VoiceOver, contrast, Reduce Motion and touch targets pass.
- Fixed bottom dock and scroll clearance work at real device dimensions.
- Native build and relevant tests pass on the approved target.
- No new performance regressions or reusable-view state leaks are found.
- AXO Proof review is complete and the handoff/checkpoint evidence is current.

**Current honest status:** source refinements are applied and bounded source checks pass. The four prior static hints have been re-evaluated against source; none justified a new edit. The refreshed nine-role plan is valid but no independent reviewer contexts are available. After the user reported stale UI, the phone screen source was materially re-composed into a compact identity entry, adaptive account-action rail and continuous activity list. The obsolete phone-only hero/grid code was removed. Swift parser and whitespace checks pass; no native build/install/launch occurred. Native UX/motion contract completion, native build/device QA and independent review are pending. Do not call this production-ready yet.

---

## 14. One-command resume prompt for another account

Use this exact instruction when continuing:

> Continue the AXO OMEGA handoff for the Pure Pets Users iOS full phone menu. Start by reading `DesignArtifacts/MenuScreenAXO-2026-12-16/FULL_HANDOFF.md`, then `HANDOFF.md`, `CHECKPOINT.md`, `DESIGN_DECISION.md`, `mission.json`, and all inspection evidence. Preserve all unrelated dirty working-tree changes. Do not repeat discovery or redesign from zero. Verify the recorded source hash, then continue with the approved `run ios users` / user-owned Xcode GUI build on the connected physical iPhone. Capture real Arabic/English and accessibility-size screenshots, test the existing routes and marketplace accent persistence, complete accessibility/motion/performance QA, run permitted tests, and update every handoff/checkpoint after each task. Do not claim build/runtime success without evidence and do not bypass the local Xcode execution policy.
