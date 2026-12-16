# AXIOM OMEGA — Universal Cell Non-Media Experience

**Date:** 2026-12-16
**Target:** Textual labels below the media plus passive detail-navigation tap targets; media visuals, nested controls, cart actions and all other controls are protected.
**Stage:** F approved. Home/Ads label work and Universal Cell detail-tap routing applied; command-line regressions passed. Native/device QA remains pending.
**Latest scope:** labels below the media and passive detail taps on media/information surfaces; action controls remain protected.
**Backend/data contract changes:** NONE. Ads Browser’s existing cell-detail delegate now has a direct fallback when no external delegate is supplied.

---

## 0. Latest scope lock — below-media labels only

The user's latest instruction supersedes the earlier broader brief. Work only on textual labels/information below the media.

### Protected — do not edit

1. **Media container and all its subviews:** image/video/artwork rendering, dimensions/aspect ratio, crop/focus, placeholders, playback, overlays, favorite/save/owner-menu controls, play controls, media notices, measurement overlays and media-specific animation/layout.
2. **Bottom action slot and all action states:** Add to Cart, stock-notification/Notify Me, quantity stepper, plus/minus/remove, loading, success, failure/retry, stock ceiling, button styling, height, corner radius, hit area, haptics, animation, state machine and backend/delegate integration.
3. **Above-media identity:** provider, advertiser, seller and owner rows/controls.
4. **Other controls/actions:** buttons, tap targets, utility controls and non-cart navigation actions below the media.
5. **Geometry contracts:** outer card structure, media measurement/geometry and CTA slot measurement/geometry.

### In scope

Only textual information below the media: title, subtitle/description, availability and stock wording, location/age/gender facts, package/variant information, price/currency/original price/discount, and service description/rating/terms when those labels are below the media. Preserve existing model mapping, localization, accessibility semantics and backend contracts. Do not invent or derive new business data.

The stock-notification button visible on unavailable products is an action, not a label; it remains protected exactly like Add to Cart.

---

## 1. Nine specialist reviews

The nine roles were applied as independent review lenses to the source, six mechanisms, rendered prototypes and selected direction. These are structured design reviews, not claims that nine external agents ran.

1. **iOS Product Architect:** preserve type-specific meaning; do not force product, pet ad, adoption and service into one fixed template.
2. **UIKit / SwiftUI Architect:** keep PPUniversalCardRenderer and PPUniversalServiceCard as rendering owners; use small shared information primitives and preserve UIKit host contracts.
3. **Visual Design Director:** one reading path, clear title hierarchy, restrained PP pink, no nested-card clutter, no decorative pill wall.
4. **Interaction Designer:** retain current navigation and action destinations; ensure information groups do not create nested buttons or conflicting hit regions.
5. **Motion Designer:** animate only meaningful non-media state changes; no card-wide entrance or layout motion that competes with protected media/CTA.
6. **Arabic RTL Specialist:** use semantic leading/trailing alignment, proper mixed number/currency isolation, native layout direction and Arabic line wrapping.
7. **Design-System Engineer:** reuse Beiruti, PP semantic palette, spacing/corner tokens and reusable fact/value primitives; do not create one-off colors.
8. **Accessibility Specialist:** preserve header semantics, combine related facts appropriately, expose explicit labels/values, respect Dynamic Type and contrast, and avoid icon-only meaning.
9. **Performance & QA Lead:** no new network lookups, per-cell timers, expensive geometry measurement or state tied to reused view identity; keep Home shelf measurement stable.

---

## 2. Source inspection and ownership

Primary source:
Pure Pets/MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift

### Universal renderer

- PPUniversalCardRenderer selects the shared card presentation.
- discoveryInformation selects care-medicine, food/product commerce or pet-advertisement information.
- commerceIdentity, foodPurchaseInformation, commerceAvailabilityLine, commerceMetadataLine, discoveryTitle, discoveryPrice, discoveryFact, petAdvertisementInformation and petAdvertisementFacts own the modern discovery information composition.
- information, bottomAnchoredInformation, focusInformation, homeVerticalInformation, homePriceRow, homeAvailabilityAndOptionsRow, homeMetadata, titleContent, subtitleContent, priceRow, bottomBadgesRow, detailsFooter and compactMetadata own legacy/context-specific information variants.
- cardIdentityEntryRow, productProviderEntryRow, petAdAdvertiserEntryRow and ownerDetailsRow own identity/provenance presentations outside the media.
- detailsAction and detailsFooter own non-cart navigation in applicable card contexts.
- PPUniversalServiceCard is a distinct service-specific composition and must not be flattened into the catalog product template.

### Model and semantics

PPUniversalCellViewModel.h/.m remains the canonical data mapping from existing domain objects. Preserve it as the source of truth. PPUniversalCellHelper.h/.m remains the semantic bridge for context, availability, stock, variant, favorite, owner and action behavior.

Existing content types include:
- PetAccessory / catalog product / food / medicine.
- PetAd / advertisement.
- AdoptPetModel / adoption.
- ServiceModel / service.
- VetModel / veterinary.

Do not re-derive or invent stock, price, currency, seller status, ratings, availability, location or identity in SwiftUI. Use the already mapped PPUniversalCardModel and existing view-model values.

### Layout and consumers

The shared cell is consumed by Home, Search, Ads Browser, My Items, Pet Care, Cart, My Services, Nova, related-product/ad sections and Marketplace compatibility paths.

Important existing constraints:
- Home product shelves use HomeProductInformationRegion measurements and HomeProductMediaCredit.
- The media area can be fixed-height while the information region adapts.
- Focus, Pinterest, vertical, market, horizontal and full-width layouts have different constraints.
- Service cards have a separate artwork and information composition.
- Provider row visibility depends on admin/user settings and owner identity.
- Owner/provider data is fetched asynchronously and checked against model identity before publication.

Do not replace this with a single rigid height or a single layout that works only in Home.

---

## 3. Three adaptive creative rounds — six mechanisms

### Round 01 — Structural hierarchy

**A. Editorial Stack — 812/1000**
- Title first, supporting subtitle second.
- Relevant facts form one quiet line.
- Price becomes the closing value signature.
- Rejected as the final universal system because price can become visually subordinate and important facts can drift too far down.

**B. Dual-Anchor Rail — 846/1000**
- Price and availability share a horizontal axis.
- Title and secondary facts remain above.
- Rejected as the universal system because long Arabic values, currency, stock wording and narrow layouts make the rail brittle. Keep the idea only where a ViewThatFits decision proves it fits.

### Round 02 — Semantic organization

**C. Context Matrix — 861/1000**
- Facts appear in a label/value matrix rather than unlabelled pills.
- Strong for location, age, gender, package, service duration and similar named facts.
- Rejected as the default because a table-like grid over-structures small retail cards and consumes vertical space. Use explicit labels only where ambiguity warrants them.

**D. Provenance First — 833/1000**
- Provider / advertiser identity becomes the dominant first reading layer.
- Useful for marketplace trust and seller context.
- Rejected as the main hierarchy because it overweights the provider and spends vertical space before the media. Keep a compact identity row with the current provider-profile action.

### Round 03 — Adaptive synthesis

**E. Value Anchor — 879/1000**
- The strongest value changes by context: price for retail, availability/location for ads, rating/booking for services.
- Strong visual focus, but risks allowing price to compete with title and can become misleading if applied uniformly.
- Retain context-sensitive value emphasis, not price-first everywhere.

**F. Adaptive Editorial Ledger — 923/1000 — selected**
- One shared reading grammar, with content order adapting to the meaning of the card.
- Identity/source → title/description → named facts → context-appropriate value/status → existing non-cart navigation.
- Product: price and availability are the value anchor.
- Pet ad: identity, location, age/gender/status and optional price.
- Adoption: pet identity and adoption state; no artificial empty price slot.
- Service/vet: category, title, description, rating/reviews, terms, availability and service actions.
- Selected because it balances hierarchy, context fidelity, RTL and maintainable source ownership without creating a generic data table or decorative pill wall.

### Challenge / elimination record

- A: rejected as universal; price hierarchy can be lost.
- B: rejected as universal; horizontal fit is fragile with Arabic and long values.
- C: rejected as universal; excessive tabular structure and vertical density.
- D: rejected as dominant hierarchy; provider identity becomes too heavy.
- E: rejected as a universal price-first pattern; non-commerce contexts do not have price as the main value.
- F: selected with a mapping-risk condition: each context must map only semantically valid fields. No fabricated labels, no empty placeholders, no cross-context conflation.

---

## 4. 1,000-point comparative benchmark

Weights total exactly 1,000:

| Dimension | Weight |
|---|---:|
| Visual hierarchy / reading path | 150 |
| Semantic clarity / information meaning | 140 |
| Context adaptability | 130 |
| Arabic RTL / bilingual resilience | 110 |
| Accessibility / Dynamic Type | 110 |
| Reusable architecture / source ownership | 100 |
| Native interaction / behavior preservation | 100 |
| Performance / cell stability | 70 |
| Motion readiness / interruption recovery | 60 |
| Brand restraint / design-system fit | 30 |
| **Total** | **1,000** |

Weighted candidate scores:

| Candidate | Hierarchy | Semantics | Context | RTL | A11y | Reuse | Native | Perf | Motion | Brand | Total |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| A Editorial Stack | 132 | 122 | 92 | 94 | 88 | 82 | 85 | 58 | 36 | 23 | **812** |
| B Dual-Anchor Rail | 129 | 128 | 105 | 82 | 86 | 91 | 91 | 66 | 46 | 22 | **846** |
| C Context Matrix | 126 | 135 | 121 | 96 | 98 | 84 | 82 | 61 | 35 | 23 | **861** |
| D Provenance First | 134 | 118 | 108 | 91 | 91 | 85 | 78 | 61 | 44 | 23 | **833** |
| E Value Anchor | 140 | 126 | 122 | 100 | 96 | 87 | 84 | 62 | 38 | 24 | **879** |
| F Adaptive Editorial Ledger | 142 | 135 | 124 | 104 | 103 | 94 | 90 | 68 | 40 | 23 | **923** |

**Evidence level:** These are design-stage comparative scores based on source inspection, rendered HTML prototypes and the stated weighted rubric. They are not user-research results, native SwiftUI runtime measurements, VoiceOver certification or a production QA score. The prototype's static nature limits the motion score. The 923/1000 is a selection score, not a claim that the implementation is already excellent or production-ready.

---

## 5. Selected direction — F: Adaptive Editorial Ledger

### Visual hierarchy

1. **Source / identity:** compact provider, advertiser or service-provider row with existing avatar, role and profile navigation. It must not imply verification unless the source provides verified status.
2. **Primary identity:** title as the dominant text; subtitle/description is quieter and never competes with it.
3. **Facts:** named, semantically grouped facts. Use text and subtle separators first; icons only when they add real recognition. No arbitrary icon/pill collection.
4. **Context value:** price, adoption state, rating, availability or location depending on content type. Do not reserve a blank price area for adoption.
5. **Non-cart navigation:** existing detail/explore actions remain recognizable, with their current target and action preserved.

### Product / food / medicine
- Title and product identity first.
- Package/variant and stock facts have clear labels.
- Price amount and currency form one logical cluster.
- Original price and discount remain supporting information.
- Availability is explicit and semantically toned.
- Existing Add to Cart action and its entire footprint remain untouched.

### Pet advertisement
- Pet/listing title first.
- Identity/status, location, age, gender and sold/available facts use explicit meaning.
- Optional price appears only when the model supplies it.
- Advertiser profile entry remains available and correctly labelled.

### Adoption
- Pet name/title first.
- Adoption state and relevant identity/location facts.
- No fake price row, placeholder, empty separator or artificial commerce treatment.

### Service / veterinary
- Preserve category and title semantics.
- Description remains readable, not collapsed into a generic metadata string.
- Rating and review count remain distinct and accessible.
- Price, terms and availability retain their current meaning.
- Existing favorite/menu utility actions and detail/explore route remain outside the artwork and are not nested inside conflicting buttons.
- Artwork/media stays untouched.

---

## 6. Motion and interaction proposal

This redesign is primarily about reading and information composition, not animation.

Allowed non-media motion:
- Provider profile loading: retain the existing inline progress state; do not animate the whole row.
- Favorite or service utility state: use a restrained state transition only if it already exists in that non-media control.
- Availability or status update: short opacity/color transition on the changed label only, with no card reflow if the text does not change.
- Optional facts entering/leaving: use a brief opacity transition and preserve layout stability; no staggered cascade.
- Reduced Motion: identity/no transition.

Forbidden:
- Any media animation, media entrance, media resizing, video behavior or overlay movement.
- Any Add to Cart CTA / stepper animation or state change.
- Card-wide parallax, scroll-linked movement, decorative shimmer, arbitrary spring bounce or entrance that causes feed jank.
- New async timers or animation state per reusable cell.

---

## 7. Engineering and QA constraints for the implementation phase

### Architecture
- Keep PPUniversalCardRenderer and PPUniversalServiceCard as the owners.
- Introduce a small set of reusable non-media primitives: identity header, title/description, named fact group, price/value cluster, status line and non-cart detail affordance.
- Share visual rules, not a universal data template. Keep context-specific adapters.
- Preserve PPUniversalCellViewModel and helper semantics.
- Preserve PPUniversalCellDelegate, UIKit registration/dequeue and all action routes.
- Preserve existing PPUniversalCartPhase, cart commit work and CTA source changes from the separate CTA task.

### Strict file boundaries
Likely implementation owner:
Pure Pets/MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift

Potential model/helper files are read-only unless a real data gap is proven:
- PPUniversalCellViewModel.h/.m
- PPUniversalCellHelper.h/.m

Do not touch:
- AnimatedAddToCartButton.swift
- PPUniversalCartControl / Add-to-Cart state path in PPUniversalCellSwiftUI.swift
- media rendering region (discoveryMedia, media, mediaContent, mediaOverlay, mediaPlayControl, media geometry helpers)
- media favorite/save/owner overlay controls
- Home media height/measurement contract
- backend / Firestore / CartManager / host delegate logic

### Required verification after approval
- Build Users iOS using the existing command-line workflow; do not launch Xcode GUI unless necessary.
- Verify Home, Search, Ads Browser, My Items, Pet Care, Cart, My Services, Nova and related cards.
- Verify product, food, medicine, pet ad, adoption, service and vet contexts.
- Arabic RTL and English LTR; mixed Arabic/Latin numbers, currency, long text.
- Compact and wide cards; focus, Pinterest, horizontal, vertical and full-width layouts.
- Dynamic Type through AX5; VoiceOver; Increase Contrast; light/dark; Reduce Motion.
- Empty optional values, no price, long title, long subtitle, multiple facts, no provider, loading provider, provider profile failure, owner row and cell reuse.
- Confirm Home shelf measurements remain stable and media dimensions are unchanged.
- Confirm Add to Cart CTA and all its states are behaviorally untouched by this workstream.
- Test rapid scroll, reuse, async owner profile response and context change.
- Add source regression tests that assert protected media and CTA code paths remain unchanged and the new non-media composition is correctly mapped.

---

## 8. Prototype artifacts

Created without changing production source:

- prototype-lab.html — interactive tabbed comparison of six mechanisms across three rounds and the 1,000-point benchmark.
- selected-direction.html — selected F direction across product, pet advertisement, adoption and service examples.
- round3-comparison-preview.png — rendered Round 03 comparison.
- selected-direction-preview.png — rendered selected direction and four content types.

The prototypes use fixed placeholders to represent the protected media and Add to Cart regions. Example product/price/provider values are illustrative, not app data. The actual implementation must use existing model values and localized strings.

---

## 9. Approved implementation and follow-ups — 2026-12-16

Direction **F — Adaptive Editorial Ledger** is approved. Section 10 below adds the latest passive detail-navigation behavior and supersedes earlier statements that all card/media taps were out of scope.

### Home commerce follow-up

Home product cards use:
`discoveryCardLayout → homePinnedFoodInformation → foodInformation(showsAction: false) → foodPurchaseInformation`.
The Home screenshot retained the old price/availability rail because `foodPurchaseInformation` still rendered those values together horizontally.

In `PPUniversalCellSwiftUI.swift`:
- Added `hasCommerceFacts`, `commerceFactItems` and `commerceFactsRegion`.
- Home/shared commerce information reads title/subtitle → availability and named package/variant facts → price/value cluster.
- Facts use horizontal `ViewThatFits` when they fit and vertical fallback otherwise; accessibility Dynamic Type uses vertical layout.
- Thin separators group facts without decorative pills or nested card surfaces.

### Ads-mode screenshot diagnosis and follow-up

The supplied screenshot has the Ads filter selected and shows pet-ad cards. Ads does not use `foodPurchaseInformation`; it routes through `discoveryInformation → petAdvertisementInformation`. The old Ads branch still placed location and gender as isolated stacked rows, so the earlier Home-only change could not affect it.

The new `adsPetAdvertisementInformation` branch is gated strictly by `isAdsMode` and reads:
1. Pet name.
2. Existing identity/breed/age text.
3. Adaptive facts ledger: location, gender, sold state and existing metadata.
4. Asking price/value.

The facts row uses horizontal `ViewThatFits` when it fits, otherwise a vertical stack. Accessibility Dynamic Type always uses the vertical stack. Thin separators provide grouping without adding nested cards, pills or new controls. Values and localized labels remain bound to the existing model.

**Non-Ads pet/adoption presentation is preserved:** the original `petAdvertisementInformation` composition and `petAdvertisementFacts` helper remain in the non-Ads branch. The new ledger does not change adoption cards.

### Explicitly protected and untouched

- Media container visuals and every media subview, rendering path, measurement, overlay, playback and crop remain unchanged. Section 10 adds only a passive tap target to the existing image surface.
- Add to Cart, floating cart, Notify Me/stock-notification, quantity stepper, plus/minus/remove and every action state.
- Favorite, options and other action buttons; filters and sorting. Existing detail routing is preserved and its passive tap targets are expanded as documented in section 10.
- Provider/advertiser/owner rows above the media.
- Backend, Firestore, view-model mapping and localization contracts. The Ads Browser UI delegate now has a detail-route fallback when no external delegate exists.
- Outer card geometry and media/action slot dimensions.

### Command-line verification

- AXIOM ledger regression: **12/12 passed**.
- Pure commerce regression: **15/15 passed**.
- Variant information static regression: **8/8 passed**.
- Home discovery regression: **5/5 passed**.
- Home media first-load regression: **6/6 passed**.
- Universal product media canvas regression: **4/4 passed** (24 aspect-ratio cases plus 2 invalid-input cases).
- Adoption presentation regression: **5/5 passed**.
- Adoption unified deck regression: **7/7 passed**.
- Swift frontend parser: **passed**; `git diff --check`: **passed**.

### Not yet verified

Native full build/type-check, Ads/Home simulator or device screenshots, VoiceOver, runtime Dynamic Type, Reduce Motion, interruption/recovery and reusable-cell runtime behavior remain pending. Static checks do not prove the screenshot is fixed at runtime.

The local CLI run helper is available at `$HOME/bin/run-ios-users`; it must be invoked only when the user requests the `run ios users` shortcut. Current environment still reports `/Volumes/XCodeTemp` full and only 3.0 GiB available on the main data volume. Prior provisioning-profile and legacy IQKeyboardManager header-resolution blockers remain documented in `CHECKPOINT.md`.

### Next step

When the user requests the approved CLI run, build/install/launch on the requested test device, then inspect the Ads pet-ad grid shown in the screenshot. Verify the new label grouping and confirm the media, all media subviews, floating cart and every action are unchanged. Also regression-check Home “Buy again” and a non-Ads adoption card. If build/runtime access is blocked, report that honestly rather than claiming device verification.

## 10. Universal Cell detail navigation and tap ownership — 2026-12-16

### Expected interaction
- One tap on any passive Universal Cell information area opens the corresponding Product Details view.
- One tap on the passive media image opens the same detail view.
- Favorite, owner menu, video play, Add to Cart, quantity stepper, Notify Me, and floating cart keep their own actions and do not trigger detail navigation.
- Skeleton cells do not navigate. While video is actively playing, the native player keeps touch ownership.

### Root cause
`usesScopedCardTap` was true only for Home presentation. Therefore the `scopedCardNavigationTarget(mediaContent)` wrapper did not attach a tap target in non-Home hosts. The card-wide transparent Button was rendered behind the visible card and did not reliably receive taps on the image/text content.

Ads Browser had a second, host-specific gap: `PPAdsBrowser` was assigned as the Universal Cell delegate, but its `PPUniversalCell_tapCard:` implementation only forwarded to optional `externalCellDelegate`. No assignment to `externalCellDelegate` exists in the current source tree. When nil, the tap was silently dropped.

### Implementation

`PPUniversalCellSwiftUI.swift`:
- `usesScopedCardTap` now enables the scoped detail target for every non-skeleton card, not only Home.
- The existing media content is now tappable in every presentation through its existing wrapper. The media overlay remains a higher, separate layer; favorite, owner-menu and video-play controls remain independent.
- Discovery information labels already use the scoped target; legacy `information`, `bottomAnchoredInformation` and `focusInformation` now wrap only passive title/subtitle/price/fact content.
- CTA and details/action controls remain outside the passive tap wrappers. The bottom-anchored information order is unchanged: labels → CTA → facts.
- `PPUniversalCardStore.tapCard()` and its callback/delegate contract are unchanged.

`PPAdsBrowser.m`:
- External detail delegates still receive the tap first when supplied.
- If there is no external detail delegate, Ads Browser resolves `adManager.ParentVC` (or its window root presenter) and opens the original `ModelObject` through `PPOverlayCoordinator pp_openDetailForObject:fromVC:routingNav:`.
- No duplicate fallback runs after a successful external delegate handoff.

### Verification
- Universal Cell navigation/tap regression: **6/6 passed**.
- Pure commerce regression: **15/15 passed**.
- AXIOM editorial ledger regression: **12/12 passed**.
- Favorites/cart contract regression: **passed**.
- Home discovery regression: **5/5 passed**.
- Home media first-load regression: **6/6 passed**.
- Adoption presentation regression: **5/5 passed**.
- Swift frontend parser: **passed**; `git diff --check`: **passed**.
- Product-provider layout test was also attempted but currently fails 3 assertions because its expectations reference older `productProviderEntryRow` / `showsProductProviderEntry` identifiers not present in the current source. This is unrelated to the tap-routing diff and was not modified.

### Not yet verified
Native full build/type-check, Objective-C compilation of `PPAdsBrowser.m`, device/simulator navigation, nested-control hit testing, VoiceOver, Dynamic Type runtime and active-video playback remain pending. No app was built or launched in this pass. The current build cache volume is full, so runtime confirmation remains pending.

### Next QA
On the requested device via the approved CLI shortcut, tap the media image and passive text in Ads Browser, Home, Search and one legacy layout. Verify the expected detail viewer opens once. Then tap favorite, owner menu, video play, Add to Cart, plus/minus, Notify Me and floating cart separately; confirm none accidentally opens details and all existing actions remain intact.
