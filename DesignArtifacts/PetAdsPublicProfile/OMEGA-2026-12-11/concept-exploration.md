# ORION OMEGA — Public Pet Ad Owner Profile / Adoption Accent

## Scope
- Public other-user Pet Ad Owner profile: redesign the top bar and identity hero only.
- Add functional Message Owner and Rate Owner actions.
- Preserve the public pet-ad gallery and its existing card/viewer route.
- In the Create Adoption screen only, replace the global brand accent mapping with the existing adoption accent token.

## Round 1 — Primary interaction architecture
1. **Identity-first trust masthead** — avatar, name, location, short bio, verified trust signals, then clear actions.
2. **Conversation-first hero** — large message action dominates, with owner identity secondary.

## Round 2 — Trust and visual hierarchy
3. **Reputation ledger** — rating and review count dominate the hero, with identity and contact below.
4. **Editorial portrait cover** — large image-led cover with overlaid identity and action controls.

## Round 3 — Context and scope
5. **Activity timeline** — recent owner activity becomes the main hero and naturally flows into ads.
6. **Origin-ad contextual card** — owner identity is paired with the ad from which the profile was opened.

## Selection
**Identity-first trust masthead** was selected. It has one predictable reading path, preserves the owner's identity as the primary subject, and makes contact and rating actions immediately discoverable without turning the profile into a dashboard.

The final hero contains:
- Owner avatar, display name, owner role and country.
- Public bio.
- Public-ad count, only after the public-ad query resolves.
- Server-derived marketplace rating/review count, only when the authenticated summary call succeeds and real reviews exist.
- Primary **Message owner** and secondary **Rate owner** actions.
- A compact top bar with a clear back action and owner-profile title.

## Rejected directions
- Conversation-first: overweights the action and makes identity secondary; the same action is already clear in the hero.
- Reputation ledger: misleading when an owner has no ratings and gives an unearned score too much visual weight.
- Editorial portrait cover: requires a cover asset that is not part of the public identity projection and consumes too much vertical space.
- Activity timeline: expands the task into feed redesign and competes with the existing public-ad gallery.
- Origin-ad contextual card: requires the originating ad context to be carried into this profile controller; that contract is not present.

## Interaction and data contracts
- Message Owner uses the existing authenticated PPPetAdViewerLegacyBridge.fetchOwner + openChat path. It has loading, repeat-tap protection and recoverable failure feedback.
- Rate Owner uses getProviderReviewEligibility, getProviderReviewSummaries and submitProviderReview.
- Rating submission remains restricted to a verified marketplace purchase from that owner. Existing reviews can be updated. Self-rating is hidden.
- This is **not** a new generic rating system for off-platform pet-ad/adoption transactions. A separate pet-ad transaction review feature would need a new backend contract and is out of scope.
- No Add Owner, Follow Owner, phone, email or private profile fields were added.
- Public identity continues to come only from PublicUserProfiles; the existing direct-chat bridge resolves its recipient only after the explicit Message Owner action.

## Adoption form color decision
- AdoptFormChrome.accent now maps to UIColor.ppAdoptionAccent (light #D17F63, dark #DB9278) in AddAdoptPetScreen.swift only.
- accentInk uses the existing ppAdoptionInk for readable icons and text on neutral surfaces.
- onAccent uses #1B1B1B for readable text and activity indicators on terracotta fills.
- The progress rail uses the form surface as its track; no global design-system token was changed.

## Evidence boundary
This is a host-model concept selection and source implementation. ORION planning and nine-specialist planning packets are valid, but no independent reviewer lane or rendered capture was available in this session. No external review, target certification, device runtime proof or perfect score is claimed.
