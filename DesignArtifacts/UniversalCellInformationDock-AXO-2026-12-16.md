# AXO Research & Creative Direction — Universal Cell Information Dock

**Date:** 2026-12-16  
**Target:** the information area BELOW the existing media container in `PPUniversalCell` / `PPUniversalCardRenderer`  
**Scope:** title, subtitle/identity, metadata, price, availability, variant facts, discount, bottom action and lower card silhouette.  
**Explicitly out of scope:** media container/image/video behavior, provider header, favorite/owner controls, collection layout, feed architecture, data/backend behavior.

## 1. User brief and reference interpretation

The three uploaded screenshots are Home and Ads browsing references, not isolated card mockups. They establish the current Pure Pets visual language: Beiruti, Arabic RTL, warm near-white canvas, white cards, deep ink typography, controlled PP pink, clean rounded surfaces, and an unobtrusive five-tab dock. The relevant reference is the lower card area immediately after the photo.

The user asks for creative direction and a new idea for the bottom information area of the shared Universal Cell. They specifically call out the title and price area. Preserve the existing media container and universal cell identity; redesign only the lower information composition.

## 2. Authoritative source ownership

### Rendering owner

`Pure Pets/MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift`

- `PPUniversalCardRenderer` is the shared renderer.
- `discoveryInformation` selects content by card type.
- `foodInformation` / `foodPurchaseInformation` render catalog commerce and medicine.
- `petAdvertisementInformation` renders pet advertisements/adoption-like listing facts.
- `discoveryTitle`, `discoveryPrice`, `discoveryAmount`, `discoveryCurrency` define discovery-mode typography and price.
- `titleContent`, `subtitleContent`, `priceRow` define legacy information rendering.
- `homeVerticalInformation`, `homePriceRow`, `homeCurrentPrice`, `homeOriginalPrice`, `homeMetadata` define Home compact composition.
- `information`, `bottomAnchoredInformation`, `focusInformation`, `bottomBadgesRow`, `detailsFooter`, `bottomCTA`, `foodPrimaryAction`, `primaryAction` coordinate lower content and action placement.
- `decoratedCard` owns outer surface, border, clipping, selection and tap behavior.

### Model and data mapping

`Pure Pets/MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellViewModel.h/.m`

The Objective-C view model is the canonical conversion layer from existing domain objects. Do not re-derive prices, stock, identity, or availability in SwiftUI.

Relevant fields:
- identity: `ModelID`, `title`, `subtitle`, `modelType`, `modelContext`, `cellSection`.
- price: `price`, `finalPrice`, `priceText`, `currencyCode`, `discountPercent`, `discountAmount`, `discountText`.
- status: `availabilityText`, `stockStatusText`, `itemQuantitiy`, `publiclyVisible`, `isOwner`, `isNew`, `hasOffer`.
- descriptive facts: `location`, `badgeText`, `contextualReasonText`, `contextualReasonIconName`, `variantInfoText`, `variantInfoIconName`, `hasVariants`, `requiresVariantSelection`.
- media facts (do not redesign here): `imageURL`, `videoURL`, `videoThumbnailURL`, `mediaMetadata`, `blurHash`, `imageSize`, `preferredAspectRatio`.
- model object: `ModelObject` retains `PetAccessory`, `PetAd`, `AdoptPetModel`, `ServiceModel` or `VetModel`.

Constructor behavior observed:
- `PetAccessory`: title/subtitle; base/final price; formatted range when `hasVariablePrice`; currency; stock availability and low-stock wording; badge/type; new/promoted context; variant family/option data; image/video metadata; product-family requires variant selection.
- `PetAd`: title, location-aware subtitle, price/final price, sold/available state, badge, promoted/new reason, owner state, image/video metadata.
- `AdoptPetModel`: name/details/location, no price, adoption badge and availability.
- `ServiceModel`: title, category scope subtitle, service price/currency, availability, type badge and owner.
- `VetModel`: clinic title/description, vet cost, availability and clinic badge.

### Compatibility and bridge

- `PPUniversalCell.h/.m` preserves the Objective-C `PPUniversalCell` API and delegate contract.
- `PPUniversalCell.m` dynamically registers/dequeues the SwiftUI `PPUniversalCardHostingCell` as the universal collection cell.
- `PPUniversalCellSwiftUI.swift` hosts the card renderer and exposes Objective-C-compatible layout/height APIs.
- `PPUniversalCellHelper.h/.m` supplies domain semantics: context classification, availability/metadata, stock/quantity, favorite, variant, owner and stock notification behavior.
- Keep the UIKit `PPUniversalCellDelegate` and every action route intact. The visual task must not rewrite business behavior.

## 3. Consumers — why this must remain context-aware

The shared cell is used in several product surfaces, including:

1. Home feed and featured/product shelves (`SwiftUIHome`, `HomeUniversalCard`).
2. Ads Browser (`PPAdsBrowser`).
3. Search results (`PPSearchViewController`).
4. My Items / My Ads (`MyItemsViewControllerr`).
5. Pet Care (`PPPetCareViewController`).
6. Cart (`CartViewController`).
7. My Services (`MyServicesViewController`).
8. Nova product message results (`PPNovaProductMessageCell`).
9. Related product/ad sections (`PPPetAdRelatedSection`).
10. Marketplace data/search compatibility surfaces (`PPMarketplaceCompatibilityCard` and `PPMarketplaceDataViewComponents`).

Observed layout differences:
- Several UIKit hosts use `.pinterest` with `showsSubtitle = YES` and context-specific discount modes.
- Home uses a bounded fixed media height and a separately measured information area; current baseline product/ad media height is 134pt, service media 116pt, with measured/scaled information heights.
- Horizontal/row, focus, Pinterest, vertical, market and full-width layouts have different constraints.
- `usesIntrinsicDiscoveryHeight` exists for selected hosts, while fixed hosts allocate media first and constrain/scroll information when it overflows.
- `isHomePresentation`, `isHomeFeedShelf`, dynamic type, layout direction and provider identity change the card geometry.

Do not make a one-off Home-only redesign that breaks Ads Browser, Search, Cart, My Items or service/vet contexts. Do not assume every card has a price or add-to-cart action.

## 4. Current information-area anatomy and pain points

### Catalog commerce / food / medicine

Current stack:
1. `commerceIdentity`: title + optional subtitle.
2. `foodPurchaseInformation`: price + availability, then variant facts and metadata.
3. optional `foodPrimaryAction`.

Price and availability attempt a horizontal `ViewThatFits`, then fall back to vertical. Variant info and metadata appear after. The information region is measured for Home shelf alignment.

### Pet ads

Current stack:
1. title.
2. identity/status fact.
3. location.
4. gender/sold facts.
5. metadata.
6. price.

The ordering is data-rich but can feel like a list of unrelated lines rather than a composed lower panel. Some facts can be semantically conflated if compressed.

### Legacy discovery / other contexts

`information`, `bottomAnchoredInformation` and `focusInformation` duplicate variants of title, subtitle, price, badges and CTA. The same facts can therefore land differently across layout modes. `titleContent` and `discoveryTitle` also have different line/scale rules.

### Home

Home has its own compact title/price/metadata/action composition. `HomeUniversalCardSizing` and `HomeProductInformationRegion` coordinate card heights. The product info height is measured and shared across shelves; fixed media is preserved. Do not break this measurement contract.

### Specific design opportunities

- Title and price do not yet read as one deliberate, cohesive lower-card composition across every layout.
- Price hierarchy differs between Home and non-Home; currency and original price are not always composed as one intentional price cluster.
- Availability, variant information, location, gender and badges need a clearer semantic hierarchy and a controlled density policy.
- Lower action may compete with the title/price block or move with content length; in Home, CTA footprint is intentionally pinned.
- Long Arabic/English titles and Dynamic Type can cause awkward line allocation; avoid shrinking text to preserve a fixed height.
- Different information variants duplicate layout rules, making consistency hard to maintain.
- Do not remove useful facts simply to make the card shorter.

## 5. Proposed creative direction — “PP Information Dock”

A distinctive lower-card composition that feels like a small editorial product label rather than a generic stack of labels.

### Visual concept

- The media remains untouched and visually dominant.
- The lower area becomes a calm, structured information dock with a deliberate top transition: no heavy separator, no new nested card inside the card.
- **Title zone:** strong Beiruti title, leading-aligned, two lines at standard sizes where space allows, natural expansion at accessibility sizes. Optional subtitle/identity is a quieter secondary line.
- **Fact zone:** only the two or three most useful context facts appear in a compact, semantically grouped row/cluster. Availability uses semantic success/warning/error tones; location/gender/variant use neutral secondary ink. Avoid a row of decorative pills.
- **Price zone:** one confident price cluster. Large amount, small but legible currency, original price struck through only when meaningful, discount treated as supporting evidence rather than a competing badge. Keep number and currency directionally isolated for Arabic/English.
- **Action zone:** when a commerce action exists, give it a stable, clearly separated footprint. Add/quantity/notify/variant-selection states all retain the existing action implementation and its async feedback. For ads or no-action contexts, do not reserve dead CTA space unnecessarily.
- **Bottom silhouette:** consistent lower inset and corner rhythm, with a quiet finish that visually anchors the card. No unnecessary gradient, inset panel, thick border, or giant CTA.

### Suggested hierarchy by context

**Catalog product / food / medicine**
1. Product title.
2. Optional subtitle/short product identity.
3. Price cluster + availability as one commerce row where it fits; stack gracefully otherwise.
4. Variant/packaging metadata only if meaningful.
5. Stable add/quantity/notify action.

**Pet advertisement**
1. Pet/listing title.
2. Identity/age/breed or relevant status.
3. Location + gender facts, grouped compactly.
4. Price as the lower visual anchor.
5. Existing action only where that host/context currently supports it; never invent an add-to-cart action.

**Adoption**
1. Pet name.
2. Adoption state and location/details.
3. No artificial price block.

**Service / veterinary**
Retain the specialized `PPUniversalServiceCard` information architecture; align its lower typography/action language with the new dock only if it can be done without collapsing service-specific rating, availability, category and booking semantics.

### Interaction detail

A subtle state transition should occur only when a real state changes (e.g. add → adding → added, quantity change, availability change). Keep existing `AnimatedAddToCartButton` / `PPProductCardActionLabel` behavior; do not add an independent animation layer that fights it. Respect Reduce Motion. Use haptics only through the existing haptic utility and only for meaningful actions.

## 6. Hard invariants

- Preserve `PPUniversalCell` public API and registration/dequeue behavior.
- Preserve `PPUniversalCellDelegate` callbacks and all action routes.
- Preserve `PPUniversalCellViewModel` source-of-truth mapping; do not format prices differently in each host.
- Preserve price range, variable price, discount, currency, stock, sold, availability, variants and family-selection semantics.
- Preserve favorite, owner menu, provider identity, video, image, and media geometry.
- Preserve Home fixed media height and measured information-region contract.
- Preserve focus, Pinterest, vertical, market, full-width and horizontal layouts.
- Preserve iOS 15 compatibility and current Swift language version.
- Preserve Arabic RTL, English LTR, Beiruti typography, light/dark and increased contrast.
- Preserve accessibility: VoiceOver grouping, price/availability labels, >=44pt controls, Dynamic Type without clipping.
- Preserve cell reuse stability and avoid state leaking between view models.

## 7. Implementation strategy for next pass

1. Implement a small set of reusable information primitives inside `PPUniversalCellSwiftUI.swift` (e.g. title identity, context facts, price cluster, action dock) rather than creating a second card renderer.
2. Introduce a single context-aware information composition used by discovery and legacy layouts where safe; keep Home's measurement and pinned-action contract as an explicit adapter.
3. Avoid broad edits to media, store, view model, Objective-C helper or host controllers unless a visual integration requirement proves necessary.
4. Keep context differences explicit. No price for adoption; no add-to-cart for ads; preserve service/vet semantics.
5. Make long text content-driven. Use `ViewThatFits`/adaptive vertical arrangement only where it genuinely improves fit; do not use `minimumScaleFactor` to squeeze long names.
6. Keep price amount and currency in one accessible combined element; support localized decimal separators and RTL isolation.
7. Keep optional facts from creating empty spacers or false separators.
8. Update measurement cache inputs if information height/content identity changes. Verify Home's shelf equalization and fixed media behavior.
9. Validate all consumer layouts, not only Home.

## 8. Verification checklist

- Swift parse and full target build.
- Home product shelf: long title, short title, price, no price, discount, low stock, variants, CTA progress/success, cart quantity.
- Ads Browser/Search/My Items: title/location/gender/price/sold/discount, no CTA, owner controls.
- Cart/saved-for-later: price/quantity and move-to-cart state.
- Services/vets: title/category/rating/availability/price/booking action.
- Nova product result and related section.
- Arabic RTL and English LTR; mixed numbers/currency.
- Compact widths and all Dynamic Type sizes through AX5.
- Light/dark, increased contrast, Reduce Motion.
- Long title + long subtitle + large price + original price + discount + multiple metadata facts.
- Missing title/image/price/availability and skeleton state.
- Cell reuse: rapidly scroll and verify title, price, availability, quantity, favorite and action state do not bleed between cards.
- Verify the media container and image frame are pixel-identical in geometry before/after, unless a user explicitly expands scope.

## 9. Evidence and current change status

This is a research/creative-direction pass only. No source files were modified. The three uploaded reference screenshots were inspected. The shared renderer, model mapping, bridge, helper semantics, Home sizing contract and major consumers were inspected at source level.

The implementation target is the information dock inside `PPUniversalCardRenderer` in `PPUniversalCellSwiftUI.swift`. Start design and implementation from this document; do not repeat discovery.
