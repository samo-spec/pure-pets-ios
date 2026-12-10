# APEX OMEGA — Art Direction / Selected Hypothesis

## Direction

**Identity-first trust profile**: a compact, truthful public identity masthead followed immediately by a two-column gallery of the advertiser's active public pet ads.

The screen is not a social network profile and not a provider storefront. It is a public advertiser identity and pet-inventory viewer.

## Composition and reading path

1. A quiet top bar with one 44pt back target and centered public-profile title.
2. One identity masthead: 72–78pt avatar, Beiruti display name, public country, and a short two-line public biography.
3. A simple “Public ads” section heading.
4. A two-column gallery of public active PetAd records; each tile contains a square-ish photo, title, concise animal metadata and price.
5. No follow, message, edit, phone, rating, verification, review, follower, join-date or address controls because those capabilities/fields are not part of the verified public contract.

The advertiser header on the originating Universal Cell is a separate, much shorter entry row: reuse the existing product provider row geometry exactly, change its identity label to “Advertiser”, and route to this public profile.

## Visual system

- Canvas: `Color.ppBackground`.
- Identity and listing surfaces: `Color.ppSurface` / `Color.ppForeground`.
- Main text: `Color.ppTextPrimary`; supporting text: `Color.ppTextSecondary` and `Color.ppTextTertiary`.
- Dividers and borders: `Color.ppSeparator` and `Color.ppSurfaceBorder`.
- Brand color: `Color.ppPrimary` only for a small meaningful accent, selected states, focus and retry action.
- Typography: existing Beiruti family with relative text styles; name 23–25pt, body 15–16pt, metadata 12–14pt.
- Geometry: 18pt horizontal page inset, 12pt gallery gutter, 14pt vertical gallery rhythm, 20–22pt identity surface radius, 16–18pt image radius.
- No gradients, glass, glow, decorative badges, redundant cards or heavy shadows.

## Motion

- The advertiser row enters with a restrained opacity transition and no layout jump.
- Profile identity resolves with a short 180–220ms fade/low-distance settle.
- Listing cells load independently; no large stagger or parallax.
- Reduce Motion replaces transitions with identity changes and immediate state updates.
- Repeated taps are guarded by the route owner; the cell's model/UID identity remains stable through reuse.

## State design

- Loading: identity skeleton and listing image placeholders with stable dimensions.
- Profile error/missing public document: explicit unavailable state and retry; never fall back to private UsersCol.
- Posts error: retain loaded public identity and show a separate retryable posts state.
- Empty: a calm paw mark, “No public ads yet”, and no fabricated counts.
- Loaded: public identity plus eligible listings.
- Missing optional avatar/about/country: collapse the field or use a neutral avatar; do not render empty labels.

## Accessibility and localization

- Minimum 44pt hit areas for back, advertiser header and every listing entry.
- VoiceOver: “{advertiser name}, open public profile”; listing label includes title, public animal metadata and price.
- Beiruti uses Dynamic Type relative styles; at accessibility sizes the gallery changes to one column and names/bio can wrap.
- Use semantic leading/trailing alignment and `chevron.backward`; do not hard-code Arabic-only row ordering.
- Test Arabic RTL and English LTR, light and dark system appearances, and increased contrast.

## Native integration

- Universal Cell gate: real PetAd + `PPShowProductProviders` + `PPUserShowProductProviders`.
- When disabled, the existing outer `ownerDetailsRow` and every current media/radius/height path remain untouched.
- Public identity source: `PublicUserProfiles/{uid}` only.
- Public listings: `PetAdManager` public policy; try owner-scoped public query and fall back to existing public catalogue query if a missing-index error occurs, then filter by ownerID.
- Listing detail: `PPPetAdViewerLegacyBridge.openPetAd(_:from:)`.
- Profile route: dedicated `PPPublicUserProfileHostingController`; never `ProfileVC` or seller storefront.

## External comparisons

- Airbnb's host profile positions the host identity and trust context where a guest arrives from a listing; borrow the identity-to-listing continuity, but omit years hosted, ratings and reviews because Pure Pets does not expose those fields in its public projection. Source: https://www.airbnb.com/resources/hosting-homes/a/unlock-the-power-of-your-host-profile-615
- Etsy's About section supports deeper seller storytelling and optional media/team content; reject a separate About tab and extra media because Pure Pets currently publishes only a concise public biography and country. Source: https://help.etsy.com/hc/en-us/articles/115015628487-How-to-Edit-Your-Shop-s-About-Section?segment=selling
- Instagram's profile-grid reordering/pinning favors curated creator portfolios; reject manual pinning because pet ads have availability/expiry semantics and no pinned-order field. Keep the public pet-ad sequence newest-first under the existing manager policy. Source: https://www.theverge.com/tech/946458/instagram-is-finally-letting-everyone-reorganize-their-grid

## Selection hypothesis to falsify in native renders

Identity-first should win if the advertiser is immediately recognizable, the first public listing remains visible within the first viewport, and the layout does not waste vertical space compared with catalog-first. The six native concept captures will decide; this document is not a claim of visual proof.
