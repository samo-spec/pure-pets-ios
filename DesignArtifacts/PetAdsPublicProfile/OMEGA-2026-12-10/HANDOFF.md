# Pure Pets — Pet Ad Public Profile / APEX OMEGA Handoff

**Mission:** Add advertiser identity to Universal Cell pet ads only when both provider settings are enabled, and create a dedicated public other-user profile viewer with public pet-ad posts.

**Current phase:** Six concept architectures reviewed; identity-first selected as the leading direction; native prototype captures are pending.

## User-approved execution

- GPT-6.2 inspection.
- Highest available reasoning effort for creative exploration, architecture, implementation and review.

## Scope lock

- Universal Cell → real PetAd mode → both provider flags ON.
- Preserve all current behavior when either flag is OFF.
- Preserve product cards and every other Universal Cell context.
- New public read-only user profile viewer; never reuse the editable self-profile or provider storefront.
- Public identity comes only from `PublicUserProfiles`.
- Public pet-ad posts only.
- No backend, rules, index or deployment changes.

## Source ownership

The working tree was already dirty before this task. In particular, `PPUniversalCellSwiftUI.swift`, `PPUniversalCellHelper.m`, localization files, `PPCommunityScreens.swift` and other features contain existing edits. Preserve them. Do not reset or revert the worktree.

## Verified architecture

- Existing product provider row: `productProviderEntryRow`.
- Existing pet-ad owner identity: `ownerDetailsRow` + `PetAd.ownerID`.
- Existing user preference gates: `PPShowProductProviders` and `PPUserShowProductProviders`.
- Public identity collection: `PublicUserProfiles`; private `UsersCol` is excluded from the new viewer.
- Public ad policy: `PPPublicPetAdsQuery` + `PPPubliclyVisibleNonExpiredAds`.
- Canonical ad viewer route: `PPPetAdViewerLegacyBridge.openPetAd(_:from:)`.

## Creative exploration

Six concepts across three rounds:
1. Identity-first trust profile.
2. Catalog-first compact identity.
3. Editorial identity narrative.
4. Chronological activity stream.
5. Category-sliced pet portfolio.
6. Featured latest listing.

The APEX invention portfolio and Supreme advisory review are structurally valid. The selected concept is **identity-first trust profile**; catalog-first remains the only other eligible alternative. The editorial concept failed the performance/scroll gate; chronological, category-sliced and featured concepts failed their respective task/product fit gates.

The APEX review is advisory only. It explicitly reports no independent-agent lane, no verified reviewer provenance, no rendered-quality verification, no source-evidence resolution and no target certification. No independent review is claimed.

## Selected direction

- Compact public identity masthead: avatar, display name, country and short public biography.
- Immediately followed by a two-column gallery of eligible public pet advertisements.
- No ratings, follower counts, reviews, phone, email, address, verification or unsupported actions.
- Originating pet-ad card uses the exact product-provider header geometry with advertiser identity and public-profile route.
- The disabled mode keeps the existing outer owner row and media geometry unchanged.

## Device

Xcode 27.2; connected iPhone 13 Pro Max (`00008110-00046D640EB8401E`); installed app `com.PB.Pure-Bird`, build 250.

## Evidence

- `mission-request.json`
- `mission-plans.json`
- `source-snapshot.md`
- `behavior-ledger.md`
- `context-validation.md`
- `acceptance-criteria.md`
- `model-confirmation.md`
- `concepts/*.json` (six concepts)
- `exploration-log.json` (three rounds)
- `art-direction.md`
- `portfolio.json`
- `synthesis.json`
- `portfolio-review.json`
- `checkpoints/inspect-context.json`
- `checkpoints/explore.json`
- `checkpoints/art-direction.json`
- `captures/device-baseline.png` (environment capture only)

## Next steps

1. Render six native concepts on the connected iPhone at the same viewport and inspect the actual pixels.
2. Record comparative review and synthesis.
3. Complete APEX architecture checkpoint.
4. Implement the narrow Universal Cell gate and dedicated public profile viewer.
5. Build, run static/behavior tests and verify on the connected iPhone.
6. Review source diff and device captures; correct and retest defects.
7. Update this handoff after each phase; report any proof gates that remain unverified.

## Execution update — 2026-12-10, native preview build

- User confirmed GPT-6.2 inspection and highest available reasoning effort for creative exploration, architecture, implementation and review.
- The six-concept native preview source is included in the app target and its Objective-C debug launch route is present.
- Resolved the workspace's existing Swift package graph using the pinned Package.resolved versions; no package versions were changed.
- Native Debug build **succeeded** for arm64 / iOS 27.2 SDK. Build output: /tmp/PurePetsProfileOmegaCapture2/Build/Products/Debug-iphoneos/Pure Pets.app.
- Installed com.PB.Pure-Bird on the connected iPhone. Launch was denied by iOS because the phone was locked. **No prototype screenshots or motion captures have been claimed yet.**
- Temporary build-only workaround: removed the invalid read-only accessibilityReduceTransparency environment assignment from the Command Deck SwiftUI Preview block so the Debug target could compile. Original source is preserved at PPCommandDeckTabBar.swift.pre-omega-build and must be restored after preview capture. This does not alter runtime UI behavior.
- The project file is restored to its pre-task contents. The preview-only Swift source visibility change and SceneDelegate route are temporary and must be removed after prototype capture.
- No production feature implementation, Firestore changes, deployment or unrelated UI changes have been made yet.

### Immediate next action

Unlock the connected iPhone, then capture all six concepts at one identical viewport, inspect the images, and record the comparative selection before production implementation.
