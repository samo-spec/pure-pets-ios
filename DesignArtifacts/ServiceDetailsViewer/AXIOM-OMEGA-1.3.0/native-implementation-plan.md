# Native Implementation Plan — Applied Locally / Verification Pending

## Implementation status
- The native Offer Passport is applied in the working tree.
- The service title header no longer renders the redundant category-symbol tile.
- The separate facts and provider cards are composed into one integrated surface.
- The provider's duplicate sign-in button is removed; signed-out explanatory copy remains.
- The existing provider loading, error/retry and missing-contact states remain in the composed provider content.
- The persistent action bar, store, model, backend contracts, review flow and localization keys are unchanged.
- `git diff --check` passed.
- Both changed SwiftUI files entered Xcode's app-target SwiftCompile batch without a reported error. A complete app build was not reached because the Mac's main volume repeatedly fell below safe free space; the build was stopped to protect the machine.
- Device installation and live UI capture remain blocked: no iOS Simulator runtime is installed, and the local keychain has no Apple Development identity matching the app target's configured development team.


## Implemented scope
1. **PPServiceViewerComponents.swift**
   - Introduced PPServiceViewerOfferPassport as a single source-backed decision surface.
   - Refactored PPServiceViewerFacts and PPServiceViewerProvider so their inner content composes without separate outer cards.
   - Kept price, type, optional date, provider avatar/name and verified state bound to PPServiceViewerSnapshot.
   - Removed the provider card's secondary sign-in button while retaining explanatory signed-out copy. The persistent action bar remains the only sign-in/contact action.
   - Preserved owner-loading, owner-error/retry and contact-pending content.
2. **PPServiceViewerScreen.swift**
   - Replaced the stacked facts/provider cards in decision(snapshot) with the Offer Passport.
   - Kept current compact and wide geometry branches; wide layout retains the 300-point decision column.
   - Kept details, reviews, review composer, top bar, safeAreaInset, alerts, language refresh and scene lifecycle unchanged.
3. **Protected unchanged scope**
   - ServiceViewerViewController.swift
   - PPServiceViewerStore.swift
   - PPServiceViewerModels.swift
   - Firestore paths, payloads, rules, review transaction, authentication, provider eligibility and contact handoff
   - Localization keys.

## Native proof still required
- Complete Xcode build on the existing `Pure Pets` scheme and the app target's current iOS 17.0 deployment target.
- Existing unit/UI tests and targeted service viewer tests.
- Arabic RTL and English LTR physical captures, light/dark, compact/wide and AX5.
- Signed-out, provider loading/error/retry, unavailable service, missing contact, call handoff failure, reviews empty/error/pagination and composer retry.
- VoiceOver and Switch Control; Reduce Motion; interruption/background/return.
- Scroll/image performance and stable review-cell identity.
- Re-run source diff and backend contract audit after every correction.
