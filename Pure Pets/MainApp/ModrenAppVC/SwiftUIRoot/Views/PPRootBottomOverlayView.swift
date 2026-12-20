//
//  PPRootBottomOverlayView.swift
//  PurePetsSwiftUIRefactor
//
//  Created for PurePets Platform SwiftUI Root Architecture.
//

import SwiftUI
import UIKit

/// Keep the originating surface together with the geometry when delivery
/// moves to the next main queue turn.
private struct PPRootBottomOverlayMeasurement: Equatable {
    var height: CGFloat = 0
    var safeAreaBottom: CGFloat = 0
    var isCart = false
}

private struct PPRootBottomOverlayHeightKey: PreferenceKey {
    static let defaultValue = PPRootBottomOverlayMeasurement()

    static func reduce(
        value: inout PPRootBottomOverlayMeasurement,
        nextValue: () -> PPRootBottomOverlayMeasurement
    ) {
        value = nextValue()
    }
}

private struct PPRootBottomOverlayInteractiveFramesKey: PreferenceKey {
    static var defaultValue: [CGRect] = []

    static func reduce(value: inout [CGRect], nextValue: () -> [CGRect]) {
        value.append(contentsOf: nextValue())
    }
}

private enum PPRootBottomOverlayCoordinateSpace {
    static let name = "pp.root.bottom-overlay"
}

private extension View {
    func reportsBottomOverlayInteractiveFrame() -> some View {
        background {
            GeometryReader { proxy in
                Color.clear.preference(
                    key: PPRootBottomOverlayInteractiveFramesKey.self,
                    value: [
                        proxy.frame(
                            in: .named(PPRootBottomOverlayCoordinateSpace.name)
                        )
                    ]
                )
            }
        }
    }
}

/// The Command Deck and the cart share one bottom edge and never overlap.
public struct PPRootBottomOverlayView: View {
    @ObservedObject public var store: PPRootStore
    private let interactiveFramesDidChange: ([CGRect]) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    public init(
        store: PPRootStore,
        interactiveFramesDidChange: @escaping ([CGRect]) -> Void = { _ in }
    ) {
        self.store = store
        self.interactiveFramesDidChange = interactiveFramesDidChange
    }

    public var body: some View {
        GeometryReader { proxy in
            // The outer geometry reads the system inset before the deck extends
            // its layout into that region. Reserve it exactly once, as empty space.
            let dockBottomSpacing = store.shouldShowDock ? max(0, proxy.safeAreaInsets.bottom) : 0
            // Apply only the portion of the UIKit safeAreaLayoutGuide bottom inset
            // not already consumed by SwiftUI's GeometryReader so the cart bar
            // clears the home indicator once without ever double-insetting.
            let cartSafeAreaBottomPadding = store.shouldShowCartBar
                ? max(0, store.hostSafeAreaBottom - proxy.safeAreaInsets.bottom)
                : 0
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                    .passthroughTouches(true)

                ZStack(alignment: .bottomTrailing) {
                    if store.shouldShowDock {
                        if #available(iOS 17.0, *) {
                            VStack(spacing: 0) {
                                PPRootCommandDeck(store: store)
                                    .reportsBottomOverlayInteractiveFrame()
                                    .padding(.horizontal, PPCommandDeckTabBar.hostHorizontalInset)
                                    .padding(.top, PPCommandDeckTabBar.hostTopInset)
                                    .padding(.bottom, PPCommandDeckTabBar.hostBottomInset)
                                    .frame(maxWidth: PPCommandDeckTabBar.hostMaximumWidth)
                                    .frame(maxWidth: .infinity, alignment: .center)

                                Color.clear
                                    .frame(height: dockBottomSpacing)
                                    .allowsHitTesting(false)
                                    .accessibilityHidden(true)
                            }
                            .frame(maxWidth: .infinity)
                            .background {
                                if reduceTransparency || contrast == .increased {
                                    Color.ppSurfaceElevated
                                } else {
                                    Rectangle()
                                        .fill(.regularMaterial)
                                        .overlay(
                                            Color.ppSurfaceElevated.opacity(
                                                colorScheme == .dark ? 0.88 : 0.94
                                            )
                                        )
                                }
                            }
                            .overlay(alignment: .top) {
                                Rectangle()
                                    .fill(
                                        Color.ppSurfaceBorder.opacity(
                                            contrast == .increased ? 1 : 0.55
                                        )
                                    )
                                    .frame(height: contrast == .increased ? 1 : 0.5)
                                    .accessibilityHidden(true)
                                    .allowsHitTesting(false)
                            }
                            .transition(
                                reduceMotion
                                    ? .opacity
                                    : .offset(y: 10).combined(with: .opacity)
                            )
                        }
                    }

                    // This content terminates at the safe-area guide. Its
                    // opaque background alone extends under the home indicator.
                    if store.shouldShowCartBar {
                        PPCartFloatingBarView(
                            state: store.cartState,
                            bottomSafeAreaInset: cartSafeAreaBottomPadding,
                            consumedSafeAreaInset: proxy.safeAreaInsets.bottom,
                            confirmingAddition: store.isConfirmingCartAddition
                        ) {
                            store.handleCartTapped()
                        }
                        .passthroughTouches(false)
                        .reportsBottomOverlayInteractiveFrame()
                        .transition(
                            reduceMotion ? .identity : .offset(y: 8).combined(with: .opacity)
                        )
                    }
                }
                .passthroughTouches(true)
                .background {
                    GeometryReader { geo in
                        Color.clear.preference(
                            key: PPRootBottomOverlayHeightKey.self,
                            value: store.shouldShowCartBar
                                ? PPRootBottomOverlayMeasurement(
                                    height: max(0, geo.size.height - cartSafeAreaBottomPadding),
                                    safeAreaBottom: max(proxy.safeAreaInsets.bottom, store.hostSafeAreaBottom),
                                    isCart: true
                                )
                                : PPRootBottomOverlayMeasurement(
                                    height: geo.size.height,
                                    safeAreaBottom: proxy.safeAreaInsets.bottom,
                                    isCart: false
                                )
                        )
                    }
                }
            }
            .frame(
                width: proxy.size.width,
                height: proxy.size.height + dockBottomSpacing,
                alignment: .bottom
            )
            .onPreferenceChange(PPRootBottomOverlayHeightKey.self) { measurement in
                DispatchQueue.main.async {
                    store.updateMeasuredBottomOverlayHeight(
                        measurement.height,
                        safeAreaBottom: measurement.safeAreaBottom,
                        isCart: measurement.isCart
                    )
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .passthroughTouches(true)
        .coordinateSpace(name: PPRootBottomOverlayCoordinateSpace.name)
        .onPreferenceChange(
            PPRootBottomOverlayInteractiveFramesKey.self,
            perform: interactiveFramesDidChange
        )
    }
}

@available(iOS 17.0, *)
private struct PPRootCommandDeck: View {
    @ObservedObject var store: PPRootStore
    var body: some View {
        PPCommandDeckTabBar(
            selection: Binding(
                get: { store.selectedTab.ppCommandDeckTab },
                set: { store.selectTab($0.ppRootTab) }
            ),
            unreadChats: store.unreadChatsCount,
            sessionState: store.sessionState,
            copy: PPCommandDeckCopy(
                navigationLabel: LocalizedStringKey(
                    localized("a11y_command_deck_navigation")
                ),
                createLabel: LocalizedStringKey(localized("Add")),
                createHint: LocalizedStringKey(
                    localized("a11y_root_create_hint")
                )
            )
        ) {
            // Create is intentionally an action, not a selected destination.
            store.selectTab(.create)
        }
        // Language owns both reading direction and localized label geometry.
        // Rebuild only the deck presentation so its selection namespace and
        // measurements reset while the store keeps the active route intact.
        .environment(
            \.layoutDirection,
            store.languageCode == "ar" ? .rightToLeft : .leftToRight
        )
        .id(store.languageCode)
    }

    private func localized(_ key: String) -> String {
        Language.get(key, alter: key) ?? key
    }
}

@available(iOS 17.0, *)
private extension PPRootTab {
    var ppCommandDeckTab: PPCommandDeckTab {
        switch self {
        case .home:
            .home
        case .myAds:
            .myAds
        case .chats:
            .chats
        case .menu:
            .menu
        case .create:
            // Create never owns selection; retain the existing destination.
            .home
        }
    }
}

@available(iOS 17.0, *)
private extension PPCommandDeckTab {
    var ppRootTab: PPRootTab {
        switch self {
        case .home:
            .home
        case .myAds:
            .myAds
        case .chats:
            .chats
        case .menu:
            .menu
        }
    }
}
