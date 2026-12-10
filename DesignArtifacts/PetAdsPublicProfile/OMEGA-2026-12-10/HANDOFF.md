# Pure Pets — Pet Ad Public Profile / APEX OMEGA Handoff

**Mission:** Add advertiser identity to Universal Cell pet ads only when both provider settings are enabled, and create a dedicated public other-user profile viewer with public pet-ad posts.

**Current phase:** Identity-first direction implemented in the production Universal Cell and public profile viewer; Debug build installed and launched on the connected iPhone. Feature-path visual QA remains pending.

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

1. Open the Ads listing on the connected iPhone and inspect the advertiser header on a real PetAd.
2. Tap the advertiser header and verify the public profile viewer loads the public identity and public-only ad gallery.
3. Verify both settings ON/OFF behavior, Arabic RTL and English LTR on-device.
4. Review Firestore query behavior against the deployed public visibility rules; no rules, index or deployment changes were made in this task.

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


## Production implementation update — 2026-12-10

- Implemented the advertiser identity row inside the existing Universal Cell, above the media, for real PetAd models in advertisement contexts only when both PPShowProductProviders and PPUserShowProductProviders are enabled.
- The new header reuses the product-provider row's spacing, type, avatar size, media inset and card geometry. The product-provider storefront route is unchanged.
- When either setting is OFF, the new header is absent and the original outer owner-row/media layout remains the fallback.
- PetAd owner identity is fetched through the allowlisted PublicUserProfiles/{uid} projection only. The public profile fetch does not fall back to UsersCol and returns only UID, display name, public bio, avatar URL and country fields.
- Added PPPublicUserProfileHostingController: compact identity masthead plus two-column public pet-ad gallery. It has independent loading/error/retry/empty states, Dynamic Type support, RTL/LTR layout and navigation-bar state restoration.
- Profile posts query pet_ads using PPPublicPetAdsQuery plus ownerID and reapply PPPubliclyVisibleNonExpiredAds. No Firestore rules, indexes, backend, deployment or project-file changes were made.
- Added Arabic and English profile strings and a source contract regression test: 17/17 passed; git diff --check passed.
- Final Debug build succeeded for iPhoneOS arm64 / iOS 27.2. Build log: /tmp/purepets-public-advertiser-build-final.log.
- Installed com.PB.Pure-Bird on the connected iPhone 13 Pro Max and launched it successfully. The device process was observed running. Screenshot: /tmp/pp-public-advertiser-after-launch.png (1284x2778), showing the existing Arabic home screen.
- Important proof boundary: the app launch is verified, but the Ads listing and advertiser-profile tap were not manually exercised in this device session. Do not claim feature-path visual verification. The next step is to open a real PetAd, inspect its header, tap through, and verify the public gallery in Arabic and English.
- The pre-existing native concept preview route and build-only Command Deck workaround described above remain preserved; no unrelated worktree changes were reset or overwritten.
