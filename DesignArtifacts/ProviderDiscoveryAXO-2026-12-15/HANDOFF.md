# Provider Discovery — AXIOM OMEGA Handoff

**Target:** Pure Pets Users iOS — `PPProviderCompaniesScreen`  
**Date:** 2026-12-15  
**AXO version:** 1.3.0  
**Current phase:** Prototype — BLOCKED / UNVERIFIED  
**Source implementation:** NOT STARTED  
**Selected concept:** NONE

## Requested scope

Rebuild the provider-discovery screen chrome and supporting views from scratch while preserving the existing provider results collection and its cells byte-for-byte.

The target is `Pure Pets/MainApp/Accessories/AccessFiles/PPProviderCompaniesSwiftUI.swift`, specifically `PPProviderCompaniesScreen`.

The user phrase “collection view and cells” maps to the existing SwiftUI `LazyVGrid` and `PPProviderCompanySwiftUICard` cells. This screen does not use a UIKit `UICollectionView`.

### Immutable boundary

- `PPProviderCompaniesScreen.content` result rendering and its `LazyVGrid` block.
- `PPProviderCompanySwiftUICard` and the provider-card media/content layout.
- `PPProviderCompaniesStore` state ownership.
- `PPProviderStorefrontDataBridge` API and fetch/hydration behavior.
- `PPHomeViewController` entry route.
- `ProviderCompaniesViewController` navigation ownership and provider-storefront destination.
- Existing category identifiers, search matching, discovery modes, favorites, loading/error/empty behavior and localization system.
- No backend, Firebase, schema, rules, index, permission or dependency changes.

The redesign surface is the navigation/header chrome, marketplace hero, pet-category rail, search control, discovery-mode controls, result heading/count, and non-grid loading/empty/no-results/error/retry views.

## Source findings

1. The screen is already a SwiftUI surface hosted by the existing UIKit controller.
2. `PPProviderCompaniesStore` is the sole owner of records, search, selected pet category, discovery mode, compact layout, favorites and load phase.
3. Provider search matches display name, about text and city. It is not a product-title or inventory search.
4. The four current modes are Recommended, Featured, Most Products and Newest. Featured filters verified providers; Most Products sorts by `productCount`, not sales rank.
5. The search control's Menu and the separate discovery-mode rail currently expose the same four modes. This is a duplicated affordance worth resolving in the redesign.
6. Pet categories are a meaningful primary context for this marketplace and should remain discoverable; do not turn them into unsupported product filters.
7. The provider bridge groups public inventory by `ownerID`, hydrates provider profiles and rating summaries, then returns records to the store.
8. The bridge only surfaces a profile error when the resolved record list is empty. A non-empty partial result is returned without a distinct partial-data state. This is an existing limitation and was not changed.
9. The supplied 710×1536 screenshot includes an iOS notification banner. That banner is system UI and must not be recreated as part of the app.

## Six concepts explored in three adaptive rounds

All six concepts have eight structural signature axes, three bounded source-backed mechanisms, a hypothesis, counterfactual, cross-domain transfer and falsification test. Pairwise structural audit found all six concepts different on all eight signature axes. This is a conceptual divergence check only, not a visual comparison.

| Round | Concept | Core mechanism |
|---|---|---|
| 1 | Search-first command deck | Provider search becomes the dominant action; pet category remains a visible refinement. |
| 1 | Pet-first context atlas | Pet species becomes the primary orientation anchor and is echoed in the result heading. |
| 2 | Progressive refine sheet | One Refine doorway contains the existing pet and discovery-mode choices. |
| 2 | Sticky discovery dock | Compact controls stay reachable while the provider results scroll. |
| 3 | Signal-first directory | Existing discovery modes lead, with truthful explanations of Featured and Most Products. |
| 3 | Collapsing context hero | Expanded orientation condenses to a compact context/search header during scrolling. |

The six concepts were not rendered side-by-side, so there is no pixel-benchmark winner. After the user explicitly requested direct local application, Search-first Command Deck was selected as the reasoned default and implemented; this is not represented as a visually benchmarked winner.

## Applied local direction — Search-first Command Deck

The applied direction is a **search-first pet-context command deck**:

- One clear reading path: marketplace context → headline → provider search → pet category → one discovery-mode selector → result count → unchanged grid.
- Provider search is the primary action; pet category remains visible.
- The four discovery modes appear once, not in two competing controls.
- Beiruti typography and existing Pure Pets semantic tokens remain authoritative.
- Brand color is reserved for selected/primary states.
- No decorative gradients, glass, blobs, extra promotional cards, fake popularity metrics or entrance choreography.
- Only a short, source-token selection response is proposed; Reduce Motion receives a static equivalent.
- Arabic RTL and English LTR must be designed and verified as first-class layouts.

The brief was used as the local implementation basis after the user's explicit instruction. Six candidate pixels were not compared, and device-level visual proof remains outstanding.

## External pattern references

- Chewy dog-category filters: https://www.chewy.com/b/dog-288
- Petco pet-first taxonomy: https://www.petco.com/webapp/wcs/stores/servlet/TopCategoriesDisplay
- Amazon Pet Supplies browse hierarchy: https://www.commercedna.com/amazon.com/browseNodeLookup/2619534011.html

These references support category clarity and grouped refinement. They do not justify adding breed-size, product-type, lifestage, price, location or sales-rank filters that the inspected Pure Pets provider contract does not support.

## AXO evidence status

- Inspection checkpoint: PASS.
- Context and acceptance checkpoint: PASS.
- Six-concept / three-round exploration checkpoint: PASS.
- Art-direction checkpoint: PASS, provisional only.
- Behavior ledger: 29 domains, structurally valid; runtime-dependent rows remain unverified.
- Source evidence bundle: 13 bounded source ranges resolved with current file hashes and excerpt hashes. Target binding and external attestation remain unverified.
- Brand brief: structurally valid; implementation readiness remains false.
- Motion contract: structurally valid and source-bound; runtime motion is not proven.
- Native UX contract: 11 domains, structurally valid; Studio readiness and target binding remain false.
- Nine specialist reviews: BLOCKED / UNVERIFIED with explicit open defects.
- Visual Lab preflight: BLOCKED / UNVERIFIED for native visual evidence because no simulator screenshot or connected-device capture was taken; runtime accessibility, motion/interruption and device performance remain unverified.
- Prototype checkpoint: BLOCKED because six distinct rendered candidate artifacts are missing.

## Execution and repository safety

- Local production UI source was changed in PPProviderCompaniesSwiftUI.swift under explicit user instruction.
- The full provider screen source intentionally differs from its snapshot; the results renderer and PPProviderCompanySwiftUICard remain byte-for-byte identical to the snapshot.
- The provider bridge, home route, design tokens and design system were not modified.
- The arm64 iOS Simulator build was run successfully (exit code 0). No simulator launch, app install or physical-device launch was performed.
- The repository's Xcode workspace is `Pure Pets.xcworkspace`; deployment target is iOS 15.0.
- Xcode is treated as user-owned GUI.
- Existing dirty work was preserved. In particular, pre-existing changes in marketplace DataView files, Nova, project/scheme files, Podfile, camera/PureLens sources and both localization files were not overwritten.
- No backend or Firebase deployment is required for the planned UI-only scope.

## Exact next gate

The original AXO gate required six distinct candidate renders at a common native viewport. The user later explicitly instructed direct local implementation without waiting for those renders, so that gate was bypassed for the source change. The six concepts remain unrendered and there is no pixel-comparison result.

The arm64 simulator build passed, but final native proof still requires rendered-screen review of Arabic/English, light/dark, VoiceOver, keyboard, Reduce Motion, interruption and performance. No installed app was overwritten or launched on the connected iPhone.

## Evidence directory

`.axiom/evidence/provider-discovery-axo-20261215/`

This contains the source snapshot, behavior ledger, orchestration checkpoints, six concept files, structural-divergence audit, art direction, brand/motion/native-UX contracts, visual/execution plans, specialist records and the prototype blocker.

## Figma destination created — editing quota blocked

- New Figma Design file: https://www.figma.com/design/ViA6LixBV3O1Uxz2BpDaY7
- File name: Pure Pets — Provider Discovery Concepts (AXO)
- Figma account plan returned: Pure Pets's team / Starter / seat View / role admin.
- The file was created successfully and a Figma session was opened.
- Three pages were created successfully: 00 — Foundations & Tokens (0:1), 01 — Six Concepts (2:4), and 02 — Comparison Overview (2:5). The pages are empty; no tokens, components or concept prototypes were added.
- An initial attempt to create seven pages hit the Starter three-page cap; it was corrected to a three-page structure and all three pages were created. The subsequent Figma edit was blocked by the Starter Figma MCP tool-call limit. The plan lookup confirmed the account is still on Starter.
- The first foundations script failed during JavaScript parsing before any mutation. The later write attempt was rejected by the tool-call quota before execution. No partial design mutation is claimed.
- Figma design-system search found no provider-directory composite. Search-field matches were from macOS/visionOS 26 and were rejected for the iOS 15 target. Filter-chip matches were Material 3; no Pure Pets library was found. Use the verified source tokens and Beiruti typeface rather than transplanting incompatible library components.
- Beiruti Regular, Medium and Bold were confirmed available in Figma before the quota block.
- No Figma AI image-generation credits were used.
- Resume by obtaining additional Figma MCP editing quota or an eligible higher plan/seat, then continue in the same file and session if Figma still accepts it. Respect the three-page Starter limit if the plan remains Starter; use one Foundations page, one Concepts page and one Overview page.


### Final build result — 2026-12-15

- The arm64 iOS Simulator build completed successfully: Xcode process exit code 0, scheme Pure Pets UI Only, Debug, generic iOS Simulator, CODE_SIGNING_ALLOWED=NO.
- Build log: /tmp/pp-provider-discovery-build.log.
- Xcode emitted existing warnings from unrelated legacy sources and two deprecation warnings in PPProviderCompaniesSwiftUI.swift (existing onChange(of:perform:) call sites). It also emitted a missing optional Metal toolchain search-path warning; none prevented the build.
- Provider category contract checks: 14/14 passed.
- plutil lint: Arabic and English Localizable.strings passed.
- Swift parser: passed.
- Scoped git diff whitespace check: passed.
- Results renderer and provider card remain byte-for-byte identical to the captured source snapshot.
- Native device visual QA has not been performed. The build was for the simulator; the connected iPhone was not overwritten or relaunched. A simulator/device capture is still needed to verify actual rendered Arabic/English, light/dark, VoiceOver, keyboard and loading/error/empty states.
- The two unrelated legacy static scripts remain outside this implementation and were not repaired: their current failures originate in pre-existing dirty seller-profile and marketplace-card source files.



## Full AXO screen redesign — 2026-12-15

The user's 15:27 screenshot showed that the first local Search-first pass still looked too close to the old screen. The screenshot was traced to PPProviderCompaniesScreen itself; the problem was the composition, not a different route. The user explicitly requested completion of the full view.

### Applied synthesis: Pet-first Context Atlas

- Replaced the search-first order with pet species as the first contextual decision.
- Added an explicit All Pets chip mapped to the store's existing nil category (presentation ID 0 only; no backend category).
- Replaced the underline-only species row with selected-state-aware, 44pt chips.
- Rebuilt the hero with a compact category eyebrow, headline and supporting line.
- Rebuilt the search field with a restrained neutral border, a clear primary affordance and accessible clear action.
- Removed the large four-way sort rail from the main page; the four existing modes now live in one compact native Menu in the results toolbar.
- Results heading echoes the selected species and shows the live provider count.
- Added one clear-discovery recovery action that resets query, category and sort; fixed active-mode detection to include Newest and Largest catalog.
- Reworked loading, empty, error and no-results state presentation.
- Added Arabic and English copy for All Pets, Choose a pet and the species-context results heading.

### Protected implementation boundary

- PPProviderCompaniesScreen.content results renderer remains byte-for-byte identical to its pre-redesign checkpoint.
- PPProviderCompanySwiftUICard remains byte-for-byte identical.
- Store/data bridge ownership, existing mode semantics, provider fetch, favorites, navigation and storefront opening remain intact.
- No backend, Firebase, admin app, schema, rules, index or function changes.

### Source validation

- Provider discovery source contract: 16/16 passed.
- Arabic and English localization lint: passed.
- Swift frontend parse: passed.
- Scoped diff whitespace check: passed.
- Immutable results renderer and provider card: exact SHA-256 matches to pre-redesign checkpoint.
- Generic arm64 iOS device-target Xcode build: succeeded, exit code 0; log: /tmp/pp-provider-discovery-device-build-final.log.
- Final app bundle from the earlier generic device build is unsigned because CODE_SIGNING_ALLOWED=NO. The latest devicectl check reports SAM iPhone unavailable to Xcode; the only matching provisioning profile expired 2022-02-09 and contains zero devices, and there is no Apple Development identity for team 9J4UK6N4AU. No app was installed or overwritten.
- The user has approved refreshing/creating the Apple Development provisioning profile and registering SAM iPhone to team 9J4UK6N4AU. Execution is blocked by the invalid saved Xcode account credential and unavailable phone; no successful developer-account or profile change is confirmed.
- No iOS simulator runtime is installed on this Mac, so native screenshot QA cannot be substituted with Simulator.

Evidence: .axiom/evidence/provider-discovery-axo-20261215/synthesis/pet-first-compact-atlas.json.


### Final full-screen source and build verification — 2026-12-15

- Final provider source contract: 19/19 passed.
- Arabic and English Localizable.strings lint: passed.
- Swift frontend parse: passed.
- Scoped git diff whitespace check: passed.
- The original results renderer and provider card match the pre-redesign hashes byte-for-byte.
- Final generic arm64 iOS device build: BUILD SUCCEEDED, process exit code 0; log /tmp/pp-provider-discovery-device-build-final.log.
- The prior generic device build is unsigned. On the latest signing check, SAM iPhone was unavailable to Xcode; the existing matching development profile is expired (2022-02-09), excludes the device, and there is no Apple Development identity for the configured team. The installed app remains untouched.
- Device signing/install is the only immediate gate before live screen capture and interaction QA. Evidence: .axiom/evidence/provider-discovery-axo-20261215/synthesis/device-signing-blocker.json.


## Device signing continuation — 2026-12-15 evening

The user approved refreshing the Apple Development provisioning profile and registering SAM iPhone. The Mac-side checks found blockers before any Apple Developer Portal change could be completed:

- SAM iPhone (iPhone 13 Pro Max) is currently unavailable to Xcode. devicectl reports it is browsing on the local network; recovery is to unlock and connect by USB, or keep it on the same LAN, with Developer Mode enabled for wireless development.
- The target app is configured for bundle ID com.PB.Pure-Bird, team 9J4UK6N4AU, Automatic signing.
- The only installed profile for that bundle ID is Pure Bets, expired 2022-02-09, and has zero registered devices.
- The local keychain has a valid Developer ID Application identity for team 9J4UK6N4AU, but no Apple Development identity for that team. The Apple Development identities present belong to a different team, so they cannot sign this app.
- Xcode has one saved Apple developer account record, but xcodebuild reports its keychain credentials are invalid/incomplete (missing Xcode-Username). It cannot authenticate to refresh the team profile or create a team development certificate.
- A generic iOS build with -allowProvisioningUpdates -allowProvisioningDeviceRegistration was started under the user's approval, then stopped once the invalid Xcode credentials and offline device state were confirmed. No successful signing/profile refresh or device registration is claimed. The profile inventory remained unchanged at the last check.
- No Apple Developer account, team membership, certificates, profiles, or device records were intentionally changed by this attempt. The existing app installation on SAM iPhone was not touched.

### User action needed to resume

1. On the Mac, open Xcode → Settings → Accounts and sign in again with the Apple Account that has access to team 9J4UK6N4AU; if the stale account entry remains invalid, remove/re-add it only after confirming the correct Apple Account. Never share passwords or verification codes in chat.
2. Connect SAM iPhone by USB, unlock it, accept Trust This Computer if prompted, and enable Settings → Privacy & Security → Developer Mode. Wireless pairing is acceptable only when the Mac and iPhone are on the same LAN and Developer Mode is enabled.
3. Tell the assistant when those steps are complete. Then re-check the available team, create/refresh the Apple Development certificate and development profile through Xcode automatic signing, register SAM iPhone, build, install, launch and capture the Provider Discovery screen.

