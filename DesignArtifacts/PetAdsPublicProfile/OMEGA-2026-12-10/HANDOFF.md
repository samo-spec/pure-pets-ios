# Pure Pets — Pet Ad Public Profile / APEX OMEGA Handoff

**Mission:** Add advertiser identity to Universal Cell pet ads only when both provider settings are enabled, and create a dedicated public other-user profile viewer with public pet-ad posts.

**Current phase:** Inspection and context validation complete; preparing OMEGA concept exploration.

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

The working tree was already dirty before this task. In particular, `PPUniversalCellSwiftUI.swift`, `PPUniversalCellHelper.m`, `project.pbxproj`, `SceneDelegate.m`, `AppDelegate.m`, localization files and other features contain existing edits. Preserve them. Do not reset or revert the worktree.

## Verified architecture

- Existing product provider row: `productProviderEntryRow`.
- Existing pet-ad owner identity: `ownerDetailsRow` + `PetAd.ownerID`.
- Existing user preference gates: `PPShowProductProviders` and `PPUserShowProductProviders`.
- Public identity collection: `PublicUserProfiles`; private `UsersCol` is excluded from the new viewer.
- Public ad policy: `PPPublicPetAdsQuery` + `PPPubliclyVisibleNonExpiredAds`.
- Canonical ad viewer route: `PPPetAdViewerLegacyBridge.openPetAd(_:from:)`.

## Device

Xcode 27.2; connected iPhone 13 Pro Max (`00008110-00046D640EB8401E`); installed app `com.PB.Pure-Bird`, build 250.

## Current evidence

- `mission-request.json`
- `mission-plans.json`
- `source-snapshot.md`
- `behavior-ledger.md`
- `context-validation.md`
- `acceptance-criteria.md`
- `model-confirmation.md`
- `captures/device-baseline.png` (device environment capture, not the target screen baseline)

## Next steps

1. Complete APEX inspect/context checkpoint.
2. Generate six structurally distinct profile architectures over three invention rounds.
3. Render and compare real native prototypes at a common physical-device viewport.
4. Select one profile architecture and record art direction/interaction specification.
5. Implement the narrow Universal Cell gate and dedicated public profile viewer.
6. Build, run static/behavior tests and verify on the connected iPhone.
7. Review source diff and device captures; correct and retest defects.
8. Update this handoff after each phase; report any proof gates that remain unverified.
