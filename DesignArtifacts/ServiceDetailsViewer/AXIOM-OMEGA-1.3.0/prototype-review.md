# Prototype Review — Six Mechanisms / Three Rounds

## Render conditions
- Static browser-rendered design prototypes, not SwiftUI runtime captures.
- Same 430×844 CSS viewport; device content 390×844; 2× PNG output.
- Arabic RTL, Beiruti font files from the project, same user-supplied service image crop and same sample service facts.
- A separate 360-point device-width render was produced for the selected direction. It is a static responsive mockup, not native Dynamic Type evidence.

## Round 1
### 01 — Offer Ledger
**Mechanism:** price/type first, then image and provider.
**Strength:** fast transactional scanning.
**Defect:** price becomes the opening anchor and pushes service imagery/provider proof lower.
**Decision:** reject as the base; borrow compact fact grouping only.

### 02 — Service Portrait
**Mechanism:** image-first editorial identity.
**Strength:** strong emotional recognition and service context.
**Defect:** too close to the current screen and delays the offer facts.
**Decision:** reject as the base; keep the single image as a supporting visual anchor.

## Round 2
### 03 — Provider Dossier
**Mechanism:** provider identity/verification before offer facts.
**Strength:** trust information is prominent.
**Defect:** overweights provider data; signed-out privacy gating makes this ordering less useful.
**Decision:** reject.

### 04 — Chaptered Brief
**Mechanism:** overview/provider/reviews section navigation.
**Strength:** direct section access.
**Defect:** adds a second navigation model and hides content behind tabs; contact remains separate.
**Decision:** reject.

## Round 3
### 05 — Decision Dock
**Mechanism:** one fixed contact action with truthful state transitions.
**Strength:** stable action location, no duplicate sign-in/contact path.
**Defect:** by itself it does not improve the facts/provider composition enough.
**Decision:** keep as the action architecture.

### 06 — Service Manifest
**Mechanism:** structured compact facts panel with responsive reflow.
**Strength:** efficient scanning and less card repetition.
**Defect:** standalone specification-sheet styling risks an administrative feel and long Arabic labels can strain the grid.
**Decision:** borrow compact reflow, not the entire page structure.

## Synthesis
**Offer Passport + Decision Dock** combines the service image/identity reading path with one integrated offer/provider panel and one persistent contact action. This removes the current separate facts and provider cards and the duplicate signed-out CTA while preserving all source-owned data and actions.

## Remaining visual uncertainty
- The six PNGs are HTML/CSS design prototypes, not native SwiftUI screenshots.
- Dark appearance, native LTR, VoiceOver, AX5, actual unavailable/error states, interrupted motion and device performance are not proven.
- No independent reviewer or user task study was available.
- The 1,000-point benchmark must remain incomplete until native build/test/runtime and accessibility evidence are collected.
