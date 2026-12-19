# Pinned cart review bar

## Scope

The Arabic Accessories screenshots show both states of the shared SwiftUI cart. The root feature flag defaults to SwiftUI. The marketplace and seller storefront now use the pinned bar whenever the existing bottom surface coordinator selects the cart. The legacy Objective-C flag override, viewer bars, product cell actions, backend and checkout remain separate.

CartManager continues to provide the item count and total. The current owner handles a single review tap. No idle timer runs. The bar hides when the cart empties or the session is blocked. An invalid amount uses the existing review prompt. The localized label and complete accessible value remain one VoiceOver action. Numeric changes use a short transition on iOS 17 and later unless Reduce Motion is enabled.

## Layout and evidence

Six alternatives were rendered at the same width across three rounds. The split total and review action kept the product controls visible and retained the total label. The separate full-width action below the summary works as a fallback when the measured text will not fit. One-line combined actions crowd long prices, arrow-only controls divide attention, and a destination row is hard to distinguish from product metadata.

The elevated surface extends under the home indicator. Controls use a minimum 58 pt height, 16 pt side margins and 8 pt clearance above the safe-area guide. Only the measured content above that guide contributes to the scroll inset. Product feeds use their existing inset callbacks. The tab dock keeps its own safe-area measurement.

## Checks on the local Mac

- All nine edited Swift files parsed. The diff passed whitespace checks.
- A standalone macOS SwiftUI harness compiled the cart, overlay and store with stand-ins for UIKit, app services and the unrelated tab deck. It used the project fonts, geometry tokens, localization and sample cart values. At 390 pt width the bar measured 78 pt. At 320 pt a long total used 119 pt. The minimum button height was 58 pt with bottom gaps of 8, 29 and 42 pt for simulated insets of 0, 21 and 34 pt. Both bottom corners were filled.
- Host checks covered notifications, refresh, owner replacement, blocked and empty states, a first tap after 6.3 seconds, stale measurements and 9,000 repeated measurements.
- Cart manager checks passed 148 of 148. Storefront motion checks passed 11 of 11. The projection harness passed with 1,000 records and 500 repeated layouts.
- The root dock source script still stops on its existing 16 pt floating inset assertion. Evaluating each assertion individually showed the same eight unrelated dock failures at HEAD and in the working tree after updating the cart assertions. All new cart checks passed in that comparison. The marketplace header script has three failures and the menu script has three failures and three errors. All were reproduced on the original 2065df9e revision.

## Remaining validation

The design comparison was sequential. The advisory implementation review did not pass its full assessment and independent evidence requirements. No certified score is claimed. The repo requires an explicit run shortcut for native builds. No iOS app build, XCTest run, simulator or physical iPhone session was performed. The Mac previews are component renders. Verify the safe-area and touch boundary on iPhone, first add and final removal, the last product row, seller handoff, returning from cart, largest text sizes, VoiceOver and Reduce Motion. The explicitly disabled SwiftUI root continues to use the previous Objective-C design.

The working tree includes earlier storefront and unrelated changes. Keep them intact.
