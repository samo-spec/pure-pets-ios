# APEX OMEGA — Acceptance Criteria

## Universal Cell advertiser header

- [ ] Render only for a real `PetAd` in pet-ad mode when both `PPShowProductProviders` and `PPUserShowProductProviders` are true.
- [ ] Header is inside the card, above the media container, and matches the existing product-provider row's height, avatar scale, typography, spacing, separator and hit area.
- [ ] Header content is the pet-ad owner/advertiser, not a product provider/storefront.
- [ ] Header tap opens the public profile viewer for the same `ownerID`.
- [ ] When either setting is false, the original pet-ad owner row, card height, media geometry, radii, image insets, actions and spacing are unchanged.
- [ ] Product cards retain their existing provider header and storefront route.
- [ ] Used accessories, services, food, adoption, home, saved and all other Universal Cell contexts remain unchanged.
- [ ] Cell reuse does not show the previous owner's name/avatar or open the wrong UID.

## Public other-user profile

- [ ] Dedicated read-only viewer, distinct from `ProfileVC` and provider storefront.
- [ ] Read identity only from `PublicUserProfiles`.
- [ ] Show only display name, avatar, about and country from the public projection.
- [ ] Never show email, phone, address, private profile fields, claims, role, permissions or admin state.
- [ ] Posts are public active approved visible ads only; exclude deleted, blocked, sold, hidden, reported, shadow-banned and expired ads.
- [ ] Every post opens through `PPPetAdViewerLegacyBridge.openPetAd(_:from:)`.
- [ ] Profile and posts have independent loading, empty and error states; retry is available.
- [ ] Stale callbacks cannot overwrite a newer UID.
- [ ] Back navigation works whether the profile is pushed or presented.

## Design and engineering

- [ ] One clear identity anchor, one reading path, one content grid and no duplicate profile actions.
- [ ] Existing PP semantic color tokens and Beiruti typography; no decorative gradients or unnecessary glass/shadows.
- [ ] Arabic RTL and English LTR preserve logical alignment and chevrons.
- [ ] Dynamic Type reflows without clipped names or inaccessible controls.
- [ ] All interactive targets are at least 44 × 44 pt and VoiceOver labels are meaningful.
- [ ] Reduce Motion uses identity/no-motion alternatives; transitions do not block repeated navigation.
- [ ] Loading skeletons, profile error, posts error, empty posts and loaded states are visually coherent.
- [ ] Image work uses the existing image loader/cache; LazyVGrid keeps offscreen posts lazy.
- [ ] Xcode build succeeds; existing Universal Cell regression scripts pass; new public-profile and gate tests pass.
- [ ] Physical iPhone capture verifies the target card and public profile in Arabic RTL and English LTR, light and dark.
- [ ] No backend, rules, indexes, deployments, unrelated files or existing dirty changes are altered.
