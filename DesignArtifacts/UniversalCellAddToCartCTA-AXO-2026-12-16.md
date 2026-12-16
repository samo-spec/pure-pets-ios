# AXO Handoff — Universal Cell Add-to-Cart CTA

**Date:** 2026-12-16  
**Project:** Pure Pets Users iOS  
**Workstream:** Universal Cell — Add to Cart CTA only  
**Status:** CTA source implementation in progress; quantity-plus tap-routing fix applied and static regression verified. Native build/device QA pending.  
**Next owner:** High-reasoning design/engineering agent. It should continue from this handoff without repeating discovery.

---

## 0. Mission and scope lock

The user explicitly narrowed the previous Universal Cell information-area task to the **Add to Cart button only**, separately. The next agent must invent a distinctive, premium interaction and execute it in the real iOS app.

### In scope

- Add-to-cart CTA visual design and composition.
- Press, loading, success, failure/retry and disabled states.
- Transition from initial add CTA to quantity stepper.
- Increment/decrement/remove interactions and micro-motion.
- Variant-family CTA (`Choose options` / `Review options`).
- Out-of-stock CTA (`Notify me`, pending and success states).
- Saved-for-later CTA only to the extent that its existing Move to Cart / Check Stock / Notify behavior shares the CTA presentation.
- RTL/LTR, accessibility, Dynamic Type, reduced motion, haptics and hit targets.
- CTA geometry and integration with Universal Cell's existing bottom action slot.
- Correctness of the action's visual success/failure relative to the actual cart mutation.

### Explicitly out of scope

- Product title, subtitle, price, discount display, metadata or availability layout except where their existing state determines CTA behavior.
- Media container, image/video rendering, provider header, favorite/owner controls, card shell, collection layout or feed architecture.
- General cart screen redesign, checkout redesign, backend redesign or unrelated screens.

Do not change these out-of-scope elements to make the CTA look better. Preserve their geometry and behavior.

---

## 1. User references and intended product character

The current conversation includes three screenshots of Pure Pets Home and Ads browsing. They establish the visual language: warm near-white surfaces, white rounded cards, restrained PP pink, deep ink typography, Beiruti, Arabic RTL and clean spacing. The visible commerce action uses a pale pink full-width surface, pink icon and Arabic label.

The new CTA should feel like a signature commerce interaction: clear, tactile, fast, confident, delightful but not childish. The CTA is a functional control, not a decorative sticker. Do not add random gradients, glass, glow, large shadows or excessive badges. Use PP pink as a signature accent and selected/confirmation state, not as paint across every state.

The agent should form its own best creative direction after reading this handoff. Do not merely reproduce the existing button or make a color-only adjustment. Make a decisive concept, then implement it.

---

## 2. Exact source ownership and dependencies

### A. Universal Cell composition / business state

`Pure Pets/MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift`

Important locations/symbols (line numbers are approximate to this inspected snapshot; search symbols again before editing):

- `PPUniversalCardStore` — card state, cart quantity, availability, stock, authentication, variant selection, mutation routing.
- `handlePrimaryAction()` — standard action route.
- `addFirstQuantityFromAnimatedControl()` — async bridge called by the animated CTA.
- `changeQuantity(by:)` — quantity +/- route.
- `setQuantity(_:animated:notifyDelegate:)` — clamps local quantity and sends the mutation through the closure/delegate.
- `refreshCartQuantity()` — reads cart quantity back from `PPUniversalCellSwiftUIBridge.cartQuantity(for:)`.
- `requiresVariantSelection`, `isOutOfStock`, `canIncreaseQuantity` — business gates.
- `foodPrimaryAction` — commerce Home/discovery action wrapper.
- `primaryAction` — chooses animated cart action or standard action.
- `animatedCartAction` — constructs `AnimatedAddToCartButton` and its `QuantityMode`.
- `standardPrimaryAction` / `standardPrimaryActionLabel` — fallback for variants, out-of-stock, saved-for-later, non-animated and other cases.
- `primaryActionTitle`, `primaryActionIcon`, `primaryActionAccent` — semantic copy and icon/tint decisions.
- `homeCartActionHeight`, `universalCardActionHeight`, `standardActionHeight` — layout metrics.
- `PPUniversalCardRenderer` uses the CTA in several layout paths. Do not assume one host or one renderer branch.

### B. Shared CTA component / visual and motion engine

`Pure Pets/DesignFiles/PP/PPComponent/AnimatedAddToCartButton.swift`

This file owns:

- `PPProductCardActionMetrics` — Dynamic Type heights: default 44pt; accessibility sizes increase to 60, 68, 80, 92 and 104pt.
- `PPProductCardActionLabel` — full-width visual label used by the Universal Cell and other compatibility surfaces.
- `PPProductCardButtonStyle` / `PPProductCardPressFeedback` — press response.
- `AnimatedAddToCartOutcome` — returned cart count and added quantity.
- `AnimatedAddToCartButton` — async state machine and motion.
- `QuantityMode` — externally owned quantity binding and callbacks.
- `.productCard` presentation style — compact Home/card presentation.
- `quantityControl`, `quantityActionButton`, `quantityStatus` — +/-/quantity rail.
- `beginAdd()` — async action lifecycle.
- `playSignatureSuccess`, `playCausalSuccess`, `playReducedSuccess` — success paths.
- `handleQuantityChange(_:)` — animated displayed quantity.
- `currentTitle`, `accessibilityHint`, `quantityControlTransitionAnimation`, `quantityNumberTransition` — state semantics and animation.

This component is shared and must be treated as a public interaction contract even though some implementation types are internal.

### C. Cart manager

`Pure Pets/MainApp/PAYMENTS/Manager/Cart/CartManager.h/.m`

Relevant APIs:

- `addItem:` — local cart mutation; returns a Boolean.
- `addItem:presentingViewController:completion:` — may require provider-switch confirmation and returns `(success, didCancel)`.
- `addItemAndWaitForSync:` — waits for Firestore sync and can roll back local changes if sync fails.
- `quantityForAccessory:` — current accessory cart quantity.
- `updateQuantity:forItem:completion:` — update existing cart line.

The manager enforces login, item validity, positive quantity, valid price, provider compatibility, lock state and stock limits. It can reject a mutation. Do not assume a button tap always succeeds.

### D. UIKit delegate contract

`Pure Pets/MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCell.h`

- `PPUniversalCell_changeQuantity:quantity:` is the quantity mutation contract.
- `PPUniversalCell_tapMoveToCart:` is the saved-for-later move route.
- Existing tap/navigation/delegate methods must remain intact.

### E. Related component consumers

Search found:

- `AnimatedAddToCartButton` used in `PPUniversalCellSwiftUI.swift` and `PPCommerceCartHolder.swift`.
- `PPProductCardActionLabel` used by Universal Cell, `HomeUniversalCard.swift`, `PPMarketplaceCompatibilityCard.swift`, and internally by `AnimatedAddToCartButton.swift`.

A global visual change in `AnimatedAddToCartButton.swift` or `PPProductCardActionLabel` can affect the commerce holder, Home compatibility card and marketplace compatibility card. Scope changes with `presentationStyle == .productCard`, a new opt-in style, or a carefully isolated reusable primitive. Do not accidentally redesign PPCommerceCartHolder.

---

## 3. Current behavior — observed from source

### 3.1 Which control appears

`primaryAction` currently selects `animatedCartAction` only when:

- context is not `.savedForLater`;
- model uses quantity control;
- item is not out of stock;
- variant selection is not required.

Otherwise it uses `standardPrimaryAction`.

The animated path passes:
- Add label: localized `addToCart`.
- Processing label: `accessory_view_adding_to_cart`.
- Success label: `AddedToCart` / formatted added quantity.
- Failure label: `Retry`.
- `isEnabled: store.canIncreaseQuantity`.
- `.productCard` presentation when `usesProductCardActionStyle` is true.
- `QuantityMode` with externally bound `store.quantity`, min 1, max stock, in-cart title, accessibility labels and +/-/remove callbacks.
- Add callback: `store.addFirstQuantityFromAnimatedControl()`.

### 3.2 State machine in AnimatedAddToCartButton

`Phase` states:

1. `idle` — initial add CTA or quantity rail when quantity is positive.
2. `processing` — request is running; interaction is locked.
3. `flying` — add-to-cart visual travels to cart anchor.
4. `success` — confirms added quantity; then returns to idle/quantity state.
5. `failure` — retry CTA with error tint/shake and accessibility announcement.

`beginAdd()` guards disabled/locked states, cancels prior action task, resets motion, sets processing, awaits caller `onAdd`, then runs reduced/signature/causal success. Failure sets failure phase and announces failure. Cancellation resets motion and returns to idle.

`playCausalSuccess` currently animates a flight, cart impact, success, announcement and toast. `playSignatureSuccess` uses a compact success transition without the same full flight. Reduced Motion uses a short opacity/ease path.

### 3.3 Quantity transition

When externally authoritative quantity becomes positive and phase is idle, `showsQuantityControl` switches from add CTA to a quantity rail. Product-card style has +/- actions with quantity in the center; Home shelf uses a compact numeric center. Increment/decrement and removal are emitted through `QuantityMode` callbacks. The CTA does not own cart authority.

### 3.4 Standard/fallback action semantics

`primaryActionTitle` currently maps:
- Saved for later: Check stock, Notify me, Move to cart, and progress titles.
- No quantity-control model: Details.
- Variant family: Choose options / Review options.
- Out of stock: Notify me / Saving alert / Alert saved.
- Positive quantity: In cart • N.
- Otherwise: Add to cart.

`primaryActionIcon` maps these to appropriate cart, slider, bell, detail or progress symbols. Preserve this semantic mapping.

### 3.5 Layout geometry

- `PPUniversalCardMetrics.actionCornerRadius = 14`.
- `PPProductCardActionMetrics`: 44pt default, larger accessibility heights.
- Home presentation may use 38pt standard action height for non-product-card styles; product-card style uses the shared Dynamic Type metrics.
- Home feed shelf and product-card styles pin the CTA height so all card states keep the same geometry.
- The product action surface is full width.
- Do not change card/media size or the outer card geometry as a side effect of CTA work.

---

## 4. Critical correctness finding — do not ignore

### Current optimistic-success gap in Universal Cell bridge

In `PPUniversalCardStore.addFirstQuantityFromAnimatedControl()` the current sequence is:

1. Capture `model.id`.
2. Check authentication.
3. Reject unresolved variant families.
4. Check quantity-control eligibility, stock and current quantity.
5. Call `setQuantity(1, animated: true, notifyDelegate: true)`.
6. `await Task.yield()`.
7. Check cancellation, model identity and whether local `quantity > 0`.
8. Return `AnimatedAddToCartOutcome(cartCount: quantity, addedQuantity: 1)`.

But `setQuantity` updates local SwiftUI quantity immediately and then calls `PPUniversalCell_changeQuantity` (or another closure). It does not await the host's real mutation result. Thus the current `onAdd` success condition is based on the optimistic local state, not on a success result from CartManager.

### Confirmed host example: PPHomeViewController

`PPHomeViewController.m` implements `PPUniversalCell_changeQuantity:quantity:` and calls:

`[cart addItem:item presentingViewController:self completion:^(BOOL didAdd, BOOL didCancel) { ... }]`

That completion can be asynchronous when provider-switch confirmation is required. It can also reject the add. The host's `didCancel` branch posts cart update; the `!didAdd` branch shows an error and returns without publishing the cart update. Therefore the Universal CTA can enter success animation before the provider confirmation/rejection result is known, and a rejected add may leave optimistic local quantity visually stale until a later refresh/reuse/reappearance.

This is a high-priority correctness issue to investigate before polishing success animation. Do not silently claim it is fixed by redesigning the button.

### Required next-agent decision

Trace every host's quantity mutation contract. Decide on the smallest safe architecture that allows the animated CTA to distinguish:
- mutation accepted (and what “accepted” means: local cart mutation vs remote sync);
- provider switch confirmation pending;
- user cancellation;
- stock/login/provider/validation rejection;
- sync failure/rollback if the host uses wait-for-sync semantics.

Possible direction: introduce an explicit async mutation result for the CTA path while retaining the existing Objective-C delegate compatibility for other quantity-stepper callers. Do not add a second independent cart write. Do not call CartManager directly from the generic view unless the ownership/host semantics are proven. Do not treat `Task.yield()` or optimistic `quantity > 0` as proof of success.

For Home, the CTA should not display “Added” / flight / success toast until the provider-switch confirmation has completed and CartManager has accepted the item. Cancellation/failure must restore the authoritative quantity and show a restrained retry/error state. If the project intentionally defines local optimistic acceptance as success before Firestore sync, document that contract explicitly; still distinguish provider confirmation and local rejection.

---

## 5. Creative brief — build a signature CTA, not a generic button

The next agent must explore and choose one best interaction concept. A strong starting direction is **“One continuous cart control”**:

- At quantity zero: one obvious Add to Cart action.
- On tap: the same surface changes into a deliberate in-progress state; avoid layout jumps.
- After confirmed add: a concise success acknowledgement morphs into a quantity rail.
- Quantity positive: one stable control with minus / count / plus, with the center count readable and stable.
- At quantity one, minus becomes remove with clear destructive semantics (or use the existing current behavior if product policy says otherwise).
- At stock ceiling: plus becomes unavailable with an understandable accessibility state; never silently accept more.
- At variant family: use Choose options / Review options, never direct-add an unresolved family.
- Out of stock: Notify me with pending and registered states.
- Saved-for-later: preserve Move to Cart / Check Stock / Notify semantics.

This is a direction, not a requirement to use every flourish. The final interaction should be simple enough to understand immediately and distinctive enough to feel intentionally designed.

### Visual hierarchy

- One clear action label and one meaningful icon; do not use icon + label + redundant badge + quantity count all at once.
- Strong contrast for the primary action, calm surface for non-primary or already-added states.
- Pink should indicate the action/selected state; success green only for actual success; error red only for retry/failure or destructive remove.
- Avoid permanent heavy shadow or gradient. Use surface/outline/tint discipline.
- Match 14pt continuous card/action geometry unless the design has a compelling and tested reason to adjust it.
- Arabic label must read naturally. Avoid awkward compressed text or English fallback leakage.

### Motion hierarchy

Motion must explain causality:
1. Press response: short, restrained, immediate.
2. Processing: inline progress replaces or accompanies the icon; button width and card height remain stable.
3. Confirmed success: one purposeful acknowledgement (flight or morph, not multiple competing animations) then transition into quantity rail.
4. Quantity update: animate only the changed digit/action, not the entire card.
5. Failure: clear retry state; no celebratory motion.
6. Reduce Motion: no flight or spring travel; use a quick opacity/state change while retaining status clarity.

Audit whether the existing cart flight is actually meaningful in the Universal Cell host: the component's overlay looks for anchors and should not be assumed to target the app's global tab-bar cart. If the flight has no real destination anchor in this presentation, either supply a stable semantic cart anchor or replace it with a local, causal confirmation. Never animate toward an invented coordinate.

### Interaction state table (minimum coverage)

| State | Expected behavior | Visual feedback |
|---|---|---|
| Idle, stock available, qty 0 | Add action enabled | Clear brand action |
| Pressed | No duplicate tap | Tactile press response |
| Authentication required | Existing auth flow | No false success |
| Processing | Lock duplicate add | Inline progress, stable geometry |
| Provider switch pending | Await decision | Still processing, no success |
| Provider switch cancelled | Restore true cart state | Return to idle / prior quantity |
| Add rejected | Restore true cart state | Retry/error, announcement |
| Add accepted | Show success once | Confirmed micro-motion |
| Qty 1+ | +/- control | Stable count, digit transition |
| Qty max stock | Prevent increment | Disabled plus, accessible hint |
| Qty 1 decrement | Remove line | Confirm state, correct haptic |
| Variant family | Open variant picker | Choose/review options |
| Out of stock | Register notification | Notify / pending / registered |
| Saved for later | Move/check/notify | Existing route and progress |
| Skeleton/reuse | No action on placeholder | No stale state leakage |
| Offscreen/disappear | Cancel animation tasks safely | Reconcile quantity on return |

---

## 6. Required design/engineering review matrix

### 6.1 Visual hierarchy and composition

- Decide whether add action should be filled PP pink, pale-pink outlined/surface, or a two-tone surface; justify based on card hierarchy and Home references.
- Define icon and label placement for RTL and LTR. Avoid relying on manual left/right assumptions.
- Keep CTA full-width where the host currently expects it.
- Maintain visual balance when CTA label is long (Arabic/English, Review options, Notify me, Moving to cart).
- Ensure the control reads as one surface, not a button assembled from disconnected pieces.

### 6.2 Spacing and typography

- Use Beiruti consistently with the app's existing typography.
- Keep default label comfortably legible; do not solve width with aggressive minimumScaleFactor.
- Define vertical/horizontal insets and internal icon-label spacing.
- Keep quantity digits monospaced or stable-width to avoid horizontal jitter.
- Test currency/CTA coexistence only for layout collisions; do not redesign price.

### 6.3 Color/material discipline

- Use semantic palette tokens (`ppPrimary`, `ppSuccess`, `ppError`, secondary surfaces, contrast-aware border) rather than hardcoded RGB.
- Verify light/dark and increased contrast.
- No shadow by default unless it materially improves separation.

### 6.4 Motion

- Audit existing animation durations, springs, flight, quantity morph and failure shake.
- Avoid two animations on the same property from nested ButtonStyles and parent transitions.
- Use Reduce Motion environment consistently.
- Avoid animating the entire collection cell or causing scroll/height relayout.
- Cancel tasks on disappear and when model identity changes; ensure no stale async completion mutates a reused cell.

### 6.5 Accessibility

- All action controls have at least 44pt hit targets; respect Dynamic Type and current larger `PPProductCardActionMetrics`.
- VoiceOver label/value/hint reflect the actual current state and quantity.
- Increase/decrease/remove controls have distinct labels and adjustable action semantics.
- Do not announce success before confirmed mutation.
- Respect Reduce Motion and increased contrast.
- Do not make disabled stock/unknown-stock state look enabled.

### 6.6 RTL/LTR

- Use SwiftUI `layoutDirection`, semantic stacks and SF Symbols that naturally mirror when appropriate.
- Test Arabic and English, mixed Arabic/Latin digits, and quantities.
- Ensure the quantity rail order is intentional in both directions (e.g. decrement/count/increment semantics) rather than accidental mirroring.

### 6.7 Performance and reuse

- Keep the action's body cheap; no new timers or GeometryReaders unless required.
- Avoid creating unbounded animation tasks per cell.
- Key state to stable model identity; reset task/state on identity change.
- Rapid scroll/reuse must not carry processing/success/failure state to a different product.
- Avoid re-rendering all cells on one quantity mutation.

---

## 7. Execution plan — do the work, do not stop at a proposal

1. Read this handoff and the prior information-area brief `DesignArtifacts/UniversalCellInformationDock-AXO-2026-12-16.md`. This CTA task is narrower and takes precedence for scope.
2. Inspect only the CTA-related exact source regions named above. Do not repeat broad Universal Cell discovery.
3. Trace all host mutation delegates (Home, PetCare, My Items/Favorites, Nova, Marketplace bridge, Ads Browser forwarding). Determine which contexts truly use commerce CTA and their mutation completion semantics.
4. Resolve the optimistic-success gap before designing final success behavior. Define a typed result contract or safe adapter that keeps existing delegate consumers compatible.
5. Create one concise creative concept and state storyboard in a local design note or source preview; choose the best direction autonomously. Do not ask the user to choose between multiple routine alternatives.
6. Implement the visual/interaction changes in the smallest correct source ownership. Prefer opt-in product-card presentation changes over global component changes.
7. Preserve `PPCommerceCartHolder`, `HomeUniversalCard`, `PPMarketplaceCompatibilityCard` and accessory-viewer styles unless explicitly intended and verified.
8. Add/extend focused source regression tests in `Pure Pets Users IOS/scripts/` (do not put temporary scripts at repository root). Test contracts for confirmed success, failure/cancel rollback, state transition, quantity ceiling, variant route, saved-for-later and shared-consumer isolation.
9. Run the existing test `python3 'Pure Pets Users IOS/scripts/universal_cell_pure_commerce_test.py'` and relevant cart manager / CTA regression tests.
10. Build the Users iOS target with the repository's command-line build workflow. Do not launch Xcode GUI unless required. If a connected test device is available, install/launch using the existing `run ios users` workflow and capture screenshots/video for states.
11. Test Home shelf, Search, Pet Care and any other real CTA host. Test Arabic RTL and English LTR, light/dark, Dynamic Type through AX5, Reduce Motion, VoiceOver, low/unknown stock, cancellation, provider switch, rapid taps and fast scrolling/reuse.
12. Inspect actual UI; fix clipping, layout shifts, wrong state, false success, repeated toasts/haptics and visual noise. Do not report completion without a build and meaningful runtime verification.
13. Update the project checkpoint and this handoff with files changed, test/build results, device evidence, known limitations and exact next step.

---

## 8. Existing test baseline

Executed during this inspection:

`python3 'Pure Pets Users IOS/scripts/universal_cell_pure_commerce_test.py'`

Result: **11 tests passed** (`Ran 11 tests`, `OK`).

Relevant existing assertions include:
- shared product commerce image/info ordering;
- Home commerce facts measurement contract;
- price/availability adaptive reflow;
- CTA action corner radius 14;
- full-width action label and quantity path;
- `store.addFirstQuantityFromAnimatedControl()` integration;
- `store.changeQuantity(by: 1)` and `store.changeQuantity(by: -1)` callbacks;
- skeleton action placement and minimum touch target.

This is a static source-contract test, not a runtime UI or cart correctness test. Passing it does not verify the async mutation result gap described above.

---

## 9. Files and exact paths to open first

1. `Pure Pets/DesignFiles/PP/PPComponent/AnimatedAddToCartButton.swift`
2. `Pure Pets/MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift`
3. `Pure Pets/MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCell.h`
4. `Pure Pets/MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellHelper.m`
5. `Pure Pets/MainApp/PAYMENTS/Manager/Cart/CartManager.h`
6. `Pure Pets/MainApp/PAYMENTS/Manager/Cart/CartManager.m`
7. `Pure Pets/MainApp/ModrenAppVC/PPHomeViewController.m` (Universal Cell quantity delegate around `PPUniversalCell_changeQuantity:quantity:`)
8. `Pure Pets/MainApp/ModrenAppVC/PetCare/PPPetCareViewController.m` (medicine quantity delegate)
9. `Pure Pets/MainApp/UserFiles/MyItemsViewControllerr.m` (favorites quantity delegate)
10. `Pure Pets/MainApp/GEMENI/PPNovaProductMessageCell.m` (Nova product card quantity delegate)
11. `Pure Pets/MainApp/ModrenAppVC/PPDataView/PPMarketplaceDataViewBridge.m` (marketplace bridge)
12. `Pure Pets/MainApp/ModrenAppVC/SwiftUIRoot/Views/PPCommerceCartHolder.swift` (shared component isolation check)
13. `Pure Pets/MainApp/ModrenAppVC/SwiftUIHome/Views/HomeUniversalCard.swift` and `PPMarketplaceCompatibilityCard.swift` (shared action label isolation check)
14. `scripts/universal_cell_pure_commerce_test.py`

---

## 10. Non-negotiable invariants

- No duplicate cart write; preserve one authoritative cart mutation path.
- No false success animation or success toast on a rejected/cancelled add.
- Do not bypass authentication, provider-switch confirmation, stock validation, family variant selection or CartManager lock rules.
- Do not treat unknown stock as unlimited.
- Do not directly add a variant family without a selected sellable variant.
- Do not break saved-for-later semantics.
- Do not change other shared `AnimatedAddToCartButton` consumers unintentionally.
- Do not alter media, card layout, product information or provider row.
- Preserve `PPUniversalCellDelegate` compatibility where feasible; if an async contract is introduced, bridge it without breaking existing callers.
- Keep Arabic/English localization keys and Beiruti font usage valid.
- Update checkpoint/handoff after execution and tests.

---

## 11. Current status and exact next action

**Completed:** isolated CTA investigation; inspected the Universal Cell action selection, store mutation/state gates, shared AnimatedAddToCartButton, PPProductCardActionLabel, quantity rail, success/failure animation, accessibility, sizing, host delegates, CartManager completion API, shared component consumers and existing source-contract tests.

**Verified:** the existing focused static regression suite passes 11/11.

**Important finding:** `addFirstQuantityFromAnimatedControl()` currently infers success from optimistic local quantity after `Task.yield()`. At least the Home host can require asynchronous provider confirmation or reject the add in its delegate completion. This must be resolved before claiming reliable success animation.

**Not done:** no source implementation changes; no build; no simulator/device visual QA. Only the research/handoff/checkpoint artifacts are changed.

**Next action:** proceed directly to typed async add result / host adapter design and implementation, then invent and implement the signature CTA, test, build and verify it in the Users iOS app. Do not redo general Universal Cell discovery.

---

## 12. Follow-up fix — quantity plus opens product details (2026-12-16)

**User-reported defect:** tapping the quantity + control in the Universal Cell opens product details instead of incrementing the cart quantity.

**Root cause from source:** PPUniversalCartControl.step(increment:) already creates a real SwiftUI Button for increment/decrement. However, PPUniversalCardView.decoratedCard(_:) previously attached a card-wide .onTapGesture { store.tapCard() } to the outer decorated card for non-Home hosts. That ancestor tap gesture competed with nested CTA/stepper buttons and routed the same touch to product details.

**Source fix applied:** in Pure Pets/MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift, decoratedCard(_:) now uses the existing Home pattern for all hosts: a transparent card-navigation Button sits behind the card content. The card-wide ancestor .onTapGesture was removed. Actual cart, favorite, save and provider buttons remain in front and retain their own action ownership. The card's accessibility action is preserved, and the Home-specific media tap behavior remains intact.

**Regression coverage:** added test_card_navigation_does_not_wrap_interactive_cart_controls to scripts/universal_cell_pure_commerce_test.py. The full source-contract suite passes 15/15; Python syntax check and git diff --check pass.

**Not yet verified:** native Xcode build, physical-device tap behavior, VoiceOver interaction and full host-by-host runtime QA. Project policy reserves native iOS build/test for the user's Xcode GUI session; no native build was run for this follow-up.

**Next action:** build/run the Users iOS app in the user's authorized Xcode session, then test the + and − controls in Home, Search, Marketplace and other non-Home Universal Cell hosts. Confirm a plus tap increments only and does not navigate; confirm tapping non-control card surface still opens details.
