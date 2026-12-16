# Universal Cell Info OMEGA — Checkpoint

**2026-12-16 · F approved · Home commerce and Ads pet-label follow-ups applied; command-line regression suite passed**

## Latest scope lock — supersedes the earlier broader brief
Only textual labels and information below the media may be changed.

### Protected — do not edit
- Media container and every media subview, including image/video rendering, overlays, favorite/save/owner controls, playback, measurement, geometry, crop, focus and animation.
- Bottom action slot and every action state: Add to Cart, stock-notification/Notify Me, quantity stepper, loading, success, failure/retry, plus/minus/remove, styling, hit area, haptics, animation, state machine and backend/delegate integration.
- Provider/advertiser/owner identity rows above the media.
- Any buttons, tap targets, utility controls or navigation actions below the media.
- Outer card structure and media/CTA slot measurement or geometry.

### In scope
Textual information below the media only: title, subtitle/description, availability and stock wording, package/variant facts, location/age/gender facts where relevant, price/currency/original price/discount, and service description/rating/terms where those labels appear below the media. Keep existing data mapping and localized strings; never invent values.

## Root cause of the Home screenshot mismatch
Home product cards use the dedicated path:
`discoveryCardLayout → homePinnedFoodInformation → foodInformation(showsAction: false) → foodPurchaseInformation`.
The Home-specific commerce information helper still placed price and availability on the same horizontal row, which retained the old visual hierarchy despite the broader F pass. The screenshot therefore showed the old price/status arrangement.

## Ads-mode screenshot diagnosis and latest implementation
The supplied screenshot has the Ads filter selected and shows pet-ad cards. This renderer does not use the product/food `foodPurchaseInformation` helper changed in the earlier Home follow-up. It routes through:
`discoveryInformation → petAdvertisementInformation → adsPetAdvertisementInformation` (when `isAdsMode`).
That separate Ads branch still displayed location and gender as isolated stacked rows, leaving the old visual hierarchy visible.

Latest Ads-only change in `PPUniversalCellSwiftUI.swift`:
- Added a dedicated `adsPetAdvertisementInformation` label composition.
- Reading order: pet name → existing breed/age/identity text → adaptive facts region (location, gender, sold state and existing metadata) → asking price/value.
- Location/gender/status/metadata facts now share a restrained fact ledger with thin separators. They flow horizontally when they fit, otherwise vertically; accessibility Dynamic Type uses the vertical arrangement.
- All values and localization continue to come from the existing view model. No new category text or business facts were invented.
- The change is gated strictly by `isAdsMode`. The prior non-Ads pet/adoption information path and its original `petAdvertisementFacts` helper are retained.

## Latest implementation
Primary source:
`Pure Pets/MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift`

- Added `hasCommerceFacts`, `commerceFactItems` and `commerceFactsRegion` as label-only composition helpers.
- Reordered Home/shared commerce information to: title/subtitle → semantic availability and relevant facts → price/value cluster.
- Facts use a horizontal `ViewThatFits` arrangement when it fits and a vertical fallback when it does not; accessibility Dynamic Type uses the vertical arrangement.
- Added restrained separators around the facts region, not nested pills or a new card surface.
- Kept availability semantic tones and the existing price/currency/original-price/discount rendering.
- Did not change `homePinnedFoodInformation`, `foodPrimaryAction`, the bottom action slot, cart/notification actions, media views, media measurement, provider rows or navigation controls in this follow-up.

## Verification completed (command line only)
- [x] AXIOM ledger regression: 12/12 passed (includes Ads-only ordering and protected-action checks).
- [x] Pure commerce regression: 15/15 passed.
- [x] Variant information static regression: 8/8 passed.
- [x] `swiftc -frontend -parse PPUniversalCellSwiftUI.swift`: passed.
- [x] Home discovery regression: 5/5 passed.
- [x] Home media first-load regression: 6/6 passed.
- [x] Universal product media canvas regression: 4/4 passed (24 aspect-ratio cases plus 2 invalid-input cases).
- [x] Adoption presentation regression: 5/5 passed.
- [x] Adoption unified deck regression: 7/7 passed.
- [ ] Native full build/type-check: not completed.
- [ ] Ads-mode device/simulator visual verification: not completed.
- [ ] Home device/simulator visual verification: not completed.
- [ ] VoiceOver, Dynamic Type runtime, Reduce Motion, interruption/recovery and cell-reuse runtime QA: not completed.

No Xcode GUI was launched. Do not claim the screenshot is runtime-verified until the app is built/launched through the user's permitted command-line workflow and the Home shelf is inspected on-device.

## Existing environment blockers (from prior checkpoint)
- `/Volumes/XCodeTemp` was full.
- The normal signed build lacked a local Apple provisioning profile.
- An isolated unsigned build reached an unrelated legacy Objective-C compilation failure in `BirdsCards/CoubleFiles/selectChildViewController.m` due IQKeyboardManager header resolution; adding a pod header path directly caused duplicate declarations.
- No caches, build data or project settings were changed to hide those blockers.

## Artifacts
- `DesignArtifacts/UniversalCellInfo-OMEGA/selected-direction.html`
- `DesignArtifacts/UniversalCellInfo-OMEGA/prototype-lab.html`
- `DesignArtifacts/UniversalCellInfo-OMEGA/HANDOFF.md`
- `scripts/universal_cell_adaptive_editorial_ledger_test.py`

## Next step
Use the user's permitted command-line execution workflow only. When the user requests the approved CLI run, build/install/launch on the requested test device and inspect both the Ads filter pet-ad grid and Home “Buy again” shelf. Verify only below-media labels changed; confirm media, its subviews and every action are visually/behaviorally unchanged. If the build environment remains blocked, report that limitation rather than substituting static tests for runtime evidence.
