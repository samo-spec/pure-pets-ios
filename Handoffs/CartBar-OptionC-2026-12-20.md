# Pure Pets Users iOS cart bar

The approved layout is C, with F for larger text and insufficient width. This change is local to the SwiftUI cart and the marketplace feedback path. It leaves the product cards, order flow, legacy overlay, tab deck and CartManager operations intact.

## Layout

The full-width surface has a 26 pt curve at the upper corners. The review action keeps its 58 pt minimum height and 18 pt continuous corners. The controls sit 20 pt from the sides and at least 32 pt above the physical edge. A larger system inset reserves its own space plus 8 pt. The host already forwards the part of the safe area missing from SwiftUI. That existing work has been preserved. Only the extra lift contributes to the scrolling clearance above the guide.

## Confirmation

The marketplace completion tags the existing notification after a successful increase with a matching final quantity. The root checks the current source and the session. The button remains available while the glyph draws a check and the label confirms the add for 1.1 seconds. An intervening quantity change clears the old confirmation. Repeated accepted updates replace the pending reset. The total comes from CartManager. Local acceptance uses the app's existing completion contract and does not imply server delivery.

## Checks

The modified Swift sources passed syntax parsing. The edited Objective-C method passed an isolated syntax check with stand-in declarations. Git whitespace checks passed. A geometry model covered 2,601 paired UIKit and SwiftUI inset values from 0 through 50 pt. New parity tests cover the spacing floor and source-specific confirmation. XCTest and device execution are pending.

On device, inspect Arabic and English, large text and long amounts, VoiceOver and Reduce Motion. Check first add, rapid changes, cancellation, rejection, provider handoff, review tap, return and removal of the last item. Scroll to the last product and verify its controls clear the bar.

## Source files

- Pure Pets/MainApp/ModrenAppVC/SwiftUIRoot/Views/PPCartFloatingBarView.swift
- Pure Pets/MainApp/ModrenAppVC/SwiftUIRoot/Views/PPRootBottomOverlayView.swift
- Pure Pets/MainApp/ModrenAppVC/SwiftUIRoot/Coordinator/PPRootStore.swift
- Pure Pets/MainApp/ModrenAppVC/SwiftUIRoot/Tests/PPRootParityTests.swift
- Pure Pets/MainApp/ModrenAppVC/PPDataView/PPMarketplaceDataViewBridge.m
