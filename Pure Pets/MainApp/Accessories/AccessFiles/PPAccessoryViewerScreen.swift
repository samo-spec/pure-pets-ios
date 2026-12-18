import SwiftUI
import UIKit

private struct PPAccessoryDecisionBarHeightPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(
        value: inout CGFloat,
        nextValue: () -> CGFloat
    ) {
        value = max(value, nextValue())
    }
}

private struct PPAccessoryWarningBannerHeightPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(
        value: inout CGFloat,
        nextValue: () -> CGFloat
    ) {
        value = max(value, nextValue())
    }
}




private enum PPAccessoryViewerMotion {
    static let phaseTransition = Animation.easeInOut(duration: 0.18)
}

@available(iOS 16.0, *)
struct PPAccessoryViewerScreen: View {
    @StateObject var store: PPAccessoryViewerStore

    @State private var showsNavigationTitlePill = false
    @State private var decisionBarHeight: CGFloat = 0
    @State private var warningBannerHeight: CGFloat = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    private let bottomScreenSpacing = PPSpace.base

    private var accentTheme: PPAccessoryAccentTheme {
        PPAccessoryAccentTheme(
            accent: store.accentColor,
            isUsingBrandAccent: store.isUsingBrandAccent,
            colorScheme: colorScheme,
            colorSchemeContrast: colorSchemeContrast
        )
    }

    var body: some View {
        // AccessViewerVC is already pushed by the UIKit navigation controller.
        // A second NavigationStack adds an unnecessary navigation host and a
        // competing transition owner to this full-screen detail surface.
        screenBody
            .background(Color.ppBackground)
            .ignoresSafeArea(.all, edges: .bottom)
            .tint(accentTheme.ink)
            .environment(\.ppAccessoryAccentTheme, accentTheme)
        .environment(
            \.layoutDirection,
            PPAccessoryViewerLegacyBridge.isRTL()
                ? .rightToLeft
                : .leftToRight
        )
        .task {
            await store.load()
        }
    }

    private var visiblePhaseIdentity: String {
        switch store.phase {
        case .loading: return "loading"
        case .loaded: return "loaded"
        case .failed: return "failed"
        }
    }

    private var screenBody: some View {
        GeometryReader { proxy in
            ZStack(alignment: .top) {
                PPAccessoryBeachCanvas()

                phaseContent(proxy: proxy)
            }
            .ignoresSafeArea(.container, edges: [.top, .bottom])
        }
    }

    @ViewBuilder
    private func phaseContent(proxy: GeometryProxy) -> some View {
        Group {
            switch store.phase {
            case .loading:
                loadingState(proxy: proxy)
                    .transition(.opacity)
            case let .failed(message):
                PPAccessoryViewerErrorState(message: message, retry: store.retry, close: store.close)
                    .transition(.opacity)
            case .loaded:
                if let snapshot = store.snapshot {
                    loaded(snapshot: snapshot, proxy: proxy)
                        .transition(.opacity)
                } else {
                    PPAccessoryViewerErrorState(
                        message: PPAccessoryViewerL10n.text("accessory_view_unavailable_message"),
                        retry: store.retry, close: store.close
                    )
                    .transition(.opacity)
                }
            }
        }
        .animation(
            reduceMotion ? nil : PPAccessoryViewerMotion.phaseTransition,
            value: visiblePhaseIdentity
        )
    }

    private func loadingState(proxy: GeometryProxy) -> some View {
        PPAccessoryViewerLoadingState(
            topInset: topChromeInset(proxy),
            compact: proxy.size.width < 700 ||
                dynamicTypeSize.isAccessibilitySize,
            bottomInset: bottomChromeInset(proxy),
            viewportHeight: proxy.size.height,
            viewportWidth: proxy.size.width,
            close: store.close
        )
    }

    private func loaded(
        snapshot: PPAccessoryViewerSnapshot,
        proxy: GeometryProxy
    ) -> some View {
        let contentWidth = min(proxy.size.width, 900)
        let compact = contentWidth < 700 || dynamicTypeSize.isAccessibilitySize
        let horizontalPadding: CGFloat = compact ? 16 : 34
        let heroHeight = compact
            ? min(max(proxy.size.height * 0.42, 370), 460)
            : min(max(contentWidth * 0.52, 420), 560)
        let topInset = topChromeInset(proxy)
        let bottomInset = snapshot.showsCart ? PPSpace.base : bottomChromeInset(proxy)
        let topBarHeight: CGFloat = topInset + (compact ? 56 : 64)
        let titleRevealOffset: CGFloat = compact ? 14 : 22
        let clearance = warningClearance(compact: compact)
        let usesRecoveryDock =
            !snapshot.isAvailableForPurchase ||
            store.livePhase != .current ||
            store.checkoutPhase == .routeFailed
        let decisionBarClearance: CGFloat = {
            if dynamicTypeSize.isAccessibilitySize {
                if snapshot.showsCart {
                    return usesRecoveryDock ? 240 : 220
                }
                return 160
            }
            if snapshot.showsCart {
                if usesRecoveryDock {
                    return compact ? 170 : 150
                }
                return compact ? 164 : 148
            }
            return 120
        }()
        let resolvedDecisionBarClearance: CGFloat = {
            guard decisionBarHeight > 0, decisionBarHeight < 720 else {
                return decisionBarClearance + bottomInset
            }
            return decisionBarHeight + PPSpace.base
        }()

        return ZStack(alignment: .top) {
            ScrollViewReader { scrollProxy in
                ScrollView {
                    PPAccessoryViewerScrollOffsetReader()

                    VStack(spacing: compact ? 14 : 22) {
                        PPAccessoryShorelineGallery(
                            snapshot: snapshot,
                            height: heroHeight,
                            compact: compact,
                            mediaLoadingEnabled: store.shouldLoadRemoteMedia,
                            onShare: store.share
                        )
                        .padding(.horizontal, horizontalPadding)
                        .padding(.top, topBarHeight + clearance)

                        PPAccessoryProductIdentity(
                            store: store,
                            snapshot: snapshot,
                            compact: compact
                        )
                        .padding(.horizontal, horizontalPadding)

                        // Directly under identity, above every other card: choosing an
                        // option changes which variant the whole screen describes, so it
                        // must be read before price, fit or stock are trusted. It
                        // self-hides for a standalone product.
                        PPAccessoryVariantSelectorSection(
                            store: store,
                            snapshot: snapshot,
                            compact: compact
                        )
                        .padding(.horizontal, horizontalPadding)

                        PPAccessoryPetFitCard(snapshot: snapshot)
                            .padding(.horizontal, horizontalPadding)

                        PPAccessoryDecisionRibbon(
                            store: store,
                            snapshot: snapshot
                        )
                            .padding(.horizontal, horizontalPadding)

                        VStack(spacing: compact ? 22 : 30) {
                            PPAccessorySourceIsland(
                                store: store,
                                snapshot: snapshot
                            )

                            PPAccessoryEditorialDescription(
                                text: snapshot.description
                            )

                            PPAccessoryDetailRail(
                                details: snapshot.details,
                                compactColumns: compact,
                                stockQuantity: snapshot.quantity
                            )

                            PPAccessorySuggestionShore(
                                store: store,
                                compact: compact,
                                horizontalPadding: horizontalPadding
                            )
                            .id("accessory-recommendations")
                        }
                        .padding(.horizontal, horizontalPadding)
                        // Keep measured purchase-dock clearance outside the
                        // entrance transaction so late geometry never animates layout.
                        .padding(
                            .bottom,
                            resolvedDecisionBarClearance
                        )
                    }
                    .frame(maxWidth: contentWidth)
                    .frame(maxWidth: .infinity)
                    .animation(
                        reduceMotion
                            ? nil
                            : .spring(response: 0.32, dampingFraction: 0.88),
                        value: clearance
                    )
                }
                .coordinateSpace(
                    name: PPAccessoryViewerScrollMetrics.coordinateSpace
                )

                .onPreferenceChange(
                    PPAccessoryViewerScrollOffsetPreferenceKey.self
                ) { scrollDistance in
                    setNavigationTitlePillVisible(
                        scrollDistance > titleRevealOffset
                    )
                }
                .onChange(of: store.scrollToSuggestionsToken) { token in
                    guard token > 0 else { return }
                    withAnimation(
                        reduceMotion
                            ? nil
                            : .easeInOut(duration: 0.38)
                    ) {
                        scrollProxy.scrollTo(
                            "accessory-recommendations",
                            anchor: .top
                        )
                    }
                }
            }

            topFadeOverlay(proxy: proxy, clearance: clearance)

            bottomFadeOverlay(
                snapshot: snapshot,
                bottomInset: bottomInset
            )

            VStack(spacing: 8) {
                PPAccessoryViewerTopBar(
                    store: store,
                    snapshot: snapshot,
                    showsSmartTitle: showsNavigationTitlePill
                )

                if let message = store.bannerMessage {
                    PPAccessoryViewerInlineBanner(
                        message: message,
                        dismiss: store.dismissBanner
                    )
                    .padding(.horizontal, 18)
                    .background {
                        GeometryReader { bannerProxy in
                            Color.clear.preference(
                                key: PPAccessoryWarningBannerHeightPreferenceKey.self,
                                value: bannerProxy.size.height
                            )
                        }
                    }
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .move(edge: .top).combined(with: .opacity)
                    )
                }
            }
            .padding(.top, topInset + 4)
            .padding(.bottom, 6)
            .frame(maxWidth: contentWidth)
            .frame(maxWidth: .infinity)
            .background(PPAccessorySubviewBackground.clear)
            .animation(
                reduceMotion
                    ? nil
                    : .spring(response: 0.32, dampingFraction: 0.88),
                value: store.bannerMessage
            )
            .ignoresSafeArea(.container, edges: .top)

            .zIndex(100)

            PPAccessoryPersistentDecisionBar(
                store: store,
                snapshot: snapshot,
                compact: compact,
                bottomInset: bottomInset
            )

            .background {
                GeometryReader { decisionProxy in
                    Color.clear.preference(
                        key: PPAccessoryDecisionBarHeightPreferenceKey.self,
                        value: decisionProxy.size.height
                    )
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
            .ignoresSafeArea(.container, edges: .bottom)
            .onPreferenceChange(
                PPAccessoryDecisionBarHeightPreferenceKey.self
            ) { measuredHeight in
                guard measuredHeight > 0, measuredHeight < 720 else { return }
                guard abs(measuredHeight - decisionBarHeight) > 0.5 else {
                    return
                }
                decisionBarHeight = measuredHeight
            }
            .onPreferenceChange(
                PPAccessoryWarningBannerHeightPreferenceKey.self
            ) { measuredHeight in
                guard measuredHeight > 0, measuredHeight < 500 else { return }
                guard abs(measuredHeight - warningBannerHeight) > 0.5 else {
                    return
                }
                warningBannerHeight = measuredHeight
            }
            .onChange(of: store.bannerMessage) { message in
                if message == nil {
                    warningBannerHeight = 0
                }
            }

            .zIndex(999)
        }
        .coordinateSpace(name: "accessory-viewer-root")
        .ignoresSafeArea(.all, edges: [.top, .bottom])
        .onAppear {
            store.resume()
        }
        .onDisappear {
            store.pause()
        }
        .onReceive(
            NotificationCenter.default.publisher(
                for: UIApplication.didBecomeActiveNotification
            )
        ) { _ in
            store.resume()
        }
    }

    private func warningClearance(compact: Bool) -> CGFloat {
        guard store.bannerMessage != nil else { return 0 }
        let measured = warningBannerHeight > 0
            ? warningBannerHeight
            : (compact ? 54 : 60)
        return measured + 20
    }

    private func topChromeInset(_ proxy: GeometryProxy) -> CGFloat {
        let resolved = proxy.safeAreaInsets.top
        if resolved > 1 {
            return resolved
        }
        let sceneTop = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first { $0.isKeyWindow }?
            .safeAreaInsets.top ?? 0
        return max(sceneTop, 24)
    }

    private func bottomChromeInset(_ proxy: GeometryProxy) -> CGFloat {
        let resolved = proxy.safeAreaInsets.bottom
        if resolved > 1 {
            return resolved
        }
        let sceneBottom = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first { $0.isKeyWindow }?
            .safeAreaInsets.bottom ?? 0
        return max(sceneBottom, bottomScreenSpacing)
    }

    private func topFadeOverlay(
        proxy: GeometryProxy,
        clearance: CGFloat = 0
    ) -> some View {
        let topColor = Color.ppBackground

        return LinearGradient(
            colors: [
                topColor.opacity(0.86),
                topColor.opacity(0.66),
                topColor.opacity(0.22),
                Color.clear
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .frame(height: proxy.safeAreaInsets.top + 80 + clearance)
        .ignoresSafeArea(edges: .top)
        .frame(maxHeight: .infinity, alignment: .top)
        .allowsHitTesting(false)
        .animation(
            reduceMotion
                ? nil
                : .spring(response: 0.32, dampingFraction: 0.88),
            value: clearance
        )
        .zIndex(80)
    }

    private func bottomFadeOverlay(
        snapshot: PPAccessoryViewerSnapshot,
        bottomInset: CGFloat
    ) -> some View {
        let fallbackHeight = dynamicTypeSize.isAccessibilitySize
            ? (snapshot.showsCart ? 220.0 : 140.0)
            : (snapshot.showsCart ? 164.0 : 112.0)
        let safeDecisionBarHeight = (decisionBarHeight > 0 && decisionBarHeight < 720)
            ? decisionBarHeight
            : (fallbackHeight + bottomInset)
        let totalOverlayHeight = safeDecisionBarHeight + PPSpace.base
        let bottomColor = Color.ppBackground

        return LinearGradient(
            colors: [
                Color.clear,
                bottomColor.opacity(0.12),
                bottomColor.opacity(0.38),
                bottomColor.opacity(0.62)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .frame(height: totalOverlayHeight)
        .ignoresSafeArea(edges: .bottom)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .allowsHitTesting(false)
        .zIndex(10)
    }

    private func setNavigationTitlePillVisible(_ isVisible: Bool) {
        guard isVisible != showsNavigationTitlePill else { return }
        showsNavigationTitlePill = isVisible
    }
}

public enum PPAccessoryViewerScrollMetrics {
    public static let coordinateSpace = "accessory-viewer-scroll"
}

public struct PPAccessoryViewerScrollOffsetPreferenceKey: PreferenceKey {
    public static var defaultValue: CGFloat = 0

    public static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

public struct PPAccessoryViewerScrollOffsetReader: View {
    public init() {}

    public var body: some View {
        GeometryReader { proxy in
            let minY = proxy.frame(
                in: .named(PPAccessoryViewerScrollMetrics.coordinateSpace)
            ).minY

            Color.clear.preference(
                key: PPAccessoryViewerScrollOffsetPreferenceKey.self,
                value: max(0, -minY)
            )
        }
        .frame(height: 1)
        .accessibilityHidden(true)
    }
}
