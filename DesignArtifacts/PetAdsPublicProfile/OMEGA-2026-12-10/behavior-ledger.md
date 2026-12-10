# APEX OMEGA — Existing Behavior Ledger

## Universal Cell

1. `PPUniversalCellRenderer` owns the current SwiftUI card composition and reads existing `PPUniversalCardStore` state.
2. `showsProductProviderEntry` is currently the product-card-only provider header gate. It excludes advertisement mode.
3. Product provider identity is rendered by `productProviderEntryRow` inside the card, above the media canvas, in both intrinsic and fixed discovery layouts.
4. Product provider media inset, provider header height, image bottom radius and media bottom radius are coupled to `showsProductProviderEntry`.
5. The existing pet-ad owner row is `ownerDetailsRow`, placed above the card in the outer VStack when `store.showsOwnerRow` is true and product provider entry is false.
6. The owner row data is loaded by `fetchOwnerIfNeeded()` through `PPUniversalCellSwiftUIBridge.fetchOwnerProfile(forUID:viewModel:completion:)`.
7. The owner identity is derived from `PetAd.ownerID`; owner fetch completion is guarded by model/context/owner identity to protect reusable-cell stability.
8. Product provider row tap uses `openProductProviderProfile` and the provider storefront route. That route must remain product-only.
9. Existing preference gates are `PPShowProductProviders` and `PPUserShowProductProviders`; both are independent.
10. When either preference is false, current pet-ad owner-row placement and card/media geometry must remain unchanged.
11. All non-pet-ad card modes and existing product-provider behavior are regression-protected.

## Public user profile

1. No dedicated public other-user profile viewer was found in the iOS app.
2. `ProfileVC` is the current-user editable profile and must not be reused.
3. `PPSellerProfileSwiftUI` / provider storefront is a seller commerce experience and must not be used as the general public user profile.
4. The canonical public identity document is `PublicUserProfiles/{uid}`; direct public read is allowed.
5. Existing `getOtherUserModelFromFirestoreWithUID` can return a full `UsersCol` model for signed-in users. The new public screen must not use it.
6. Public profile fields used by the new screen: display name, about, avatar and country only.
7. Profile posts are public pet advertisements belonging to the same `ownerID`, filtered by the existing public visibility/expiry policy.
8. A profile post tap must use `PPPetAdViewerLegacyBridge.openPetAd(_:from:)`, not a newly invented ad-detail route.

## Loading and recovery

- Profile identity loading, post loading, post-empty and post-error states must be independent.
- A failed profile read is not an empty profile.
- A failed post read is not an empty post list.
- Retry must re-run only the failed or stale load without duplicating navigation or stale callback updates.
- A stale asynchronous result must not replace the profile for a different UID.
- Cell owner data must be reset when the reusable model identity changes.
