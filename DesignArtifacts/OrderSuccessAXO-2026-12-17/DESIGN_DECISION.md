# AXIOM OMEGA 1.3.0 — Order Success Redesign Dossier (`PPOrderSuccessViewController`)

- **Target:** `Pure Pets Users IOS/Pure Pets/MainApp/PAYMENTS/CartAndOrdersFiles/PPOrderDetailsRouter.m` (`PPOrderSuccessViewController`)
- **Platform / Architecture:** Native iOS UIKit (Objective-C), preserving `PPOrderDetailsRouter.h` public ObjC + Swift (`NS_SWIFT_NAME`) bridging contract.
- **Evidence Root:** `Pure Pets Users IOS/DesignArtifacts/OrderSuccessAXO-2026-12-17/`
- **Baseline Screenshot:** `baseline/current-order-success-rtl.png` (user-supplied iOS Arabic RTL Light capture)
- **Baseline Source SHA-256 (`PPOrderDetailsRouter.m`):** `229ef6b9e82f1307f4cbf9c2498821d7d110666aea746522bb8d98d8f7298173`

## 1. Perceptual & Forensic Autopsy (Baseline Defects)

1. **[CRITICAL] Broken RTL Journey Rail Alignment (`pp_journeyRow`, lines 183–199):** `iconColumn` lacked an explicit width constraint and had lower horizontal content hugging priority (250) than `label` (251), causing `UIStackView` to stretch `iconColumn` differently on every row based on text width. Visible in user screenshot: green checkmark, burgundy cube, and gray car sit on three different vertical axes and their 2pt connectors fail to connect.
2. **[CRITICAL] Orphaned Confetti Layers Snapping Back Over Checkmark (`pp_playConfetti`, lines 611–638):** Six `CAShapeLayer` particles were added at `origin` with model `opacity = 1.0`, animated to `0` with `removedOnCompletion = YES`, and never removed from superlayer on completion. Once the animation finished, all 6 crimson shapes snapped back onto the checkmark vertex (visible red dot blotch in user screenshot).
3. **[CRITICAL] Bottom Action Clipping Above the Fold (`viewDidLoad`, lines 276, 530–553):** Boxed 160pt pink hero container + stacked bulky cards pushed `متابعة التسوق` half off-screen and buried `العودة للرئيسية` completely below the fold on 393×852.
4. **[MAJOR] Disconnected Reference Alignment (lines 431–450):** `caption` aligned right (RTL) while `reference` forced `NSTextAlignmentLeft`, creating a diagonal gap across the row.
5. **[MAJOR] Unbounded Motion & Incomplete Trait Refresh (`audit-source`):** Repeating aura animation (`repeatCount = 2`, `0.72s`) lacked scene-background stop boundaries; `traitCollectionDidChange:` did not refresh card/button borders & shadows; rapid copy taps raced uncancelled `dispatch_after` resets.
6. **[MAJOR] Underutilized Confirmed Model Facts:** `PPOrder` already carries authoritative `totalAmount`, `currency`, and `items` count, yet customers were not shown confirmed total/item count on the receipt.

## 2. Nine-Specialist Contract Summary

| Specialist | Mandate & Binding Decision |
|---|---|
| **1. AXIOM Orchestrator** | Froze scope to `PPOrderSuccessViewController` + additive `order_success_*` AR/EN keys + contract tests. Enforced user-owned Xcode GUI build/test boundary (source-only; no `xcodebuild`/simulator). |
| **2. Parity** | Froze all routes (`presentCheckoutSuccessFrom:order:message:`), checkout-success-only trigger (`state == 1`), payment-truth logic (`isCashOnDelivery` + `hasCapturedPayment`), single-dismiss `_finishing` idempotency, and all existing localization keys. |
| **3. Brand Steward** | Bound strictly to `PPDesignTokens.h` and `PurePets-DesignSystem.swift` (`#CB2654` primary, `#E05A7E` dark accentText, `#F8F8F9`/`#0E0B0C` canvas, `#FFFFFF`/`#171214` card, `#F7F1ED`/`#2B2024` warm porcelain, `#F6E2E8`/`#2B2024` soft rose, Beiruti via `GM`). |
| **4. Creative Director** | Directed 6 distinct causal mechanisms across 3 rounds (`C1`–`C6`), rejecting box-in-box heroes, floating stock sparkles, and redundant card clutter. Selected **C6-v2 (Atelier Confirmation Sanctuary)**. |
| **5. Native UX Intelligence** | Defined tap-anywhere reference copy with generation-counted reset, fixed 36pt leading timeline rail + continuous hairline connector, pinned bottom action dock on standard sizes that smoothly joins the scroll stack at `UIContentSizeCategoryIsAccessibilityCategory` (AX1–AX5), full VoiceOver headers/hints/announcements, and RTL/LTR bidi isolation (`ForceLeftToRight` + `Language.alignmentForCurrentLanguage`). |
| **6. Motion Director** | Replaced repeating aura and orphaned confetti with bounded single-shot causal choreography (ring draw `0.28s`, checkmark draw `0.24s`, spring medallion settle `0.36s`, 6 crisp self-removing micro-burst particles via `CATransaction` completion block + `opacity = 0` model state), halted cleanly on `viewWillDisappear`, `UIApplicationWillResignActiveNotification`, and `UIAccessibilityReduceMotionStatusDidChangeNotification`. Reduce Motion renders complete crisp seal immediately with haptic + VoiceOver focus intact. |
| **7. Visual Lab** | Rendered all 6 candidates (`C1`–`C6`) at `393×852 @2x` (`786×1704`) plus `C6` Dark, EN Paid, Copied, and AX5. Caught 5 concrete pixel issues on `C6-v1` (EN journey header wrapping, L-shaped total pill wrap, RTL reference alignment drift, dark-mode `#CB2654` text contrast on tinted pill, AX5 viewport pressure) and verified fixes in `C6-v2` renders. |
| **8. Studio** | Engineered modular, clean Objective-C UIKit implementation inside `PPOrderDetailsRouter.m` with `PPThemeRefresh` (`pp_resolveLayerColorsRecursively`), dynamic `UIButtonConfiguration`, cancellable copy token, zero third-party dependencies, and zero Swift/ObjC bridging breaks. |
| **9. Proof** | Enforces strict score boundary: static audit, contract tests, and prototype renders are verified; native Xcode build, physical device runtime, VoiceOver hardware pass, and ProMotion frame timing remain explicitly **UNVERIFIED / BLOCKED (Xcode build/test: NOT RUN — reserved for the user)**. |

## 3. Six Mechanisms Across Three Adaptive Rounds (Rendered Prototype Comparison)

| Round | ID | Mechanism | Key Strength | Falsifier / Why Rejected or Selected |
|---|---|---|---|---|
| **R1** | `C1-wax-seal-ticket` | Perforated boutique dispatch ticket unifying hero + receipt + journey inside one notched card | High single-artifact cohesion | Empty bottom slack inside ticket; skeuomorphic dashes clash with Pure Pets Mission Control cards |
| **R1** | `C2-editorial-ribbon` | Edge-to-edge atmospheric wash + horizontal 3-node stepper | Eliminated box-in-box hero; spacious vertical rhythm | Shortening stage labels to 1 word weakens payment/preparation honesty copy |
| **R2** | `C3-care-passport` | Compact horizontal hero band + bold copy CTA + fixed-rail journey | Saves vertical height; crisp rail | Two solid `#CB2654` primary buttons compete visually; utilitarian hero lowers celebration |
| **R2** | `C4-bento-folio` | 2-column Bento total/payment tiles + collapsed next-step disclosure | Fast numeric glance | Hides Stage 3 (`ثم: التوصيل والتسليم`); tight Arabic half-cards at large Dynamic Type |
| **R3** | `C5-minimal-control` | Stripped-down native HIG inset-grouped confirmation (control) | Familiar baseline | Zero Pure Pets identity; collapses 3-step journey into dense unreadable inline text |
| **R3** | **`C6-v2-atelier-sanctuary`** | **Open atmospheric crown + sculpted paw-hallmark medallion + unified receipt card (tap-anywhere flush-leading ref + single-line confirmed ledger + semantic payment pill) + pixel-locked 36pt rail + adaptive bottom action dock** | **Fixes every baseline bug, preserves full honest copy, fits all 3 CTAs above the fold in AR/EN Light & Dark, reflows cleanly to scrollable stack at AX5** | **SELECTED WINNER** (verified across `C6-v2-ar-light.png`, `C6-v2-ar-dark.png`, `C6-v2-en-light-paid.png`, `C6-v2-ar-copied.png`) |
