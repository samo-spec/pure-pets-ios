import SwiftUI
import UIKit

private struct PPAccessoryWarningBannerHeightPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(
        value: inout CGFloat,
        nextValue: () -> CGFloat
    ) {
        value = max(value, nextValue())
    }
}

private struct PPAccessoryInquiryScope: Equatable {
    let productID: String
    let sellerID: String
    let accountID: String?
}

private enum PPAccessoryViewerMotion {
    static let phaseTransition = Animation.easeInOut(duration: 0.18)

    static let entrance = Animation.easeOut(duration: 0.28)
}

@available(iOS 16.0, *)
struct PPAccessoryViewerScreen: View {
    @StateObject var store: PPAccessoryViewerStore

    @State private var inquiryPanel: PPAccessoryPetPanel?
    @State private var draftText = ""
    @State private var draftScope: PPAccessoryInquiryScope?
    @State private var pendingInquiry: (panel: PPAccessoryPetPanel, text: String)?

    @State private var showsNavigationTitlePill = false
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
                PPAccessoryViewerLegacyBridge.isRTL() ? .rightToLeft : .leftToRight
            )
            .task { await store.load() }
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
                Color.ppForeground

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
        let horizontalPadding: CGFloat = compact ? PPSpace.screenMargin : PPCorner.hero
        let heroHeight = PPAccessoryPetCheckLayout.heroHeight(
            width: contentWidth, height: proxy.size.height, compact: compact
        )
        let topInset = topChromeInset(proxy)
        let bottomInset = bottomChromeInset(proxy)
        // During the initial push the host can have zero width. A negative
        // threshold would treat the resting offset (zero) as a scroll.
        let titleRevealOffset = heroHeight > topInset
            ? heroHeight - topInset + PPSpace.lg
            : CGFloat.infinity
        let clearance = warningClearance(compact: compact)

        // UIKit owns the push. Its completion only animates the product and
        // starts remote work. Neither scene activation nor a delayed animation
        // may hide navigation or keep the loaded product from receiving taps.
        return ZStack(alignment: .top) {
            VStack(spacing: 0) {
                ScrollViewReader { scrollProxy in
                    ScrollView {
                        VStack(spacing: 0) {
                            PPAccessoryShorelineGallery(
                                snapshot: snapshot,
                                height: heroHeight,
                                mediaLoadingEnabled: store.shouldLoadRemoteMedia,
                                onShare: store.share,
                                onCompare: { presentPanel(for: snapshot, comparing: true, selected: $0) }
                            )
                            .padding(.top, clearance)
                            .padding(.bottom, -PPAccessoryPetCheckLayout.overlap)
                            .opacity(store.hostTransitionDidComplete || reduceMotion ? 1 : 0.82)
                            .animation(
                                reduceMotion ? nil : PPAccessoryViewerMotion.entrance,
                                value: store.hostTransitionDidComplete
                            )

                            productSheet(
                                snapshot, compact: compact, narrow: contentWidth < 390,
                                horizontalPadding: horizontalPadding
                            ) { section in
                                scrollProxy.scrollTo(section, anchor: .center)
                            }
                            .padding(.bottom, PPSpace.base)
                        }
                        .frame(maxWidth: contentWidth)
                        .frame(maxWidth: .infinity)
                        .background(alignment: .top) {
                            if #unavailable(iOS 18.0) {
                                PPAccessoryViewerScrollOffsetReader()
                            }
                        }
                        .animation(
                            reduceMotion
                                ? nil
                                : .spring(response: 0.32, dampingFraction: 0.88),
                            value: clearance
                        )
                    }
                    .modifier(PPAccessoryTitleReveal(
                        threshold: titleRevealOffset,
                        isVisible: $showsNavigationTitlePill
                    ))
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

                // Use the bar's intrinsic height so expanded rows always scroll
                // above the real controls, including at accessibility sizes.
                if store.hasLoadedInitialState {
                    PPAccessoryPersistentDecisionBar(
                        store: store,
                        snapshot: snapshot,
                        compact: compact,
                        bottomInset: bottomInset
                    )
                } else {
                    PPAccessoryPersistentDecisionBarLoading(compact: compact, bottomInset: bottomInset)
                }
            }

            if showsNavigationTitlePill || store.bannerMessage != nil {
                topFadeOverlay(proxy: proxy, clearance: clearance)
            }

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
            .background(showsNavigationTitlePill ? Color.ppForeground : Color.clear)
            .overlay(alignment: .bottom) {
                if showsNavigationTitlePill { Divider() }
            }
            .animation(
                reduceMotion
                    ? nil
                    : .spring(response: 0.32, dampingFraction: 0.88),
                value: store.bannerMessage
            )
            .ignoresSafeArea(.container, edges: .top)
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
            .zIndex(100)
        }
        .sheet(item: $inquiryPanel, onDismiss: finishInquiry) { panel in
            PPAccessoryInquirySheet(
                store: store, snapshot: snapshot, panel: panel, draft: $draftText
            ) { text in
                pendingInquiry = (panel, text)
                inquiryPanel = nil
            }
        }
        .onChange(of: snapshot.id) { _ in resetInquiry() }
        .onChange(of: snapshot.accessory.ownerID) { _ in resetInquiry() }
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
            if draftScope?.accountID != PPAccessoryViewerLegacyBridge.currentUserID() {
                resetInquiry()
            }
            store.resume()
        }
    }

    private func productSheet(
        _ snapshot: PPAccessoryViewerSnapshot,
        compact: Bool,
        narrow: Bool,
        horizontalPadding: CGFloat,
        revealSection: @escaping (String) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            PPAccessoryProductIdentity(store: store, snapshot: snapshot)
                .padding(.bottom, PPSpace.lg)
            PPAccessoryVariantSelectorSection(store: store, snapshot: snapshot, compact: compact)
                .padding(.bottom, store.optionDefinitions.isEmpty && store.variants.isEmpty ? 0 : PPSpace.lg)
            PPAccessoryPetFitCard(store: store, snapshot: snapshot, narrow: narrow) {
                presentPanel(for: snapshot, comparing: false, selected: 0)
            }
            .padding(.bottom, PPSpace.lg)
            PPAccessoryPetCheckDetails(store: store, snapshot: snapshot, revealSection: revealSection)
                .id(snapshot.id)
            PPAccessorySuggestionShore(
                store: store, compact: compact, horizontalPadding: horizontalPadding
            )
            .padding(.top, PPSpace.xl)
            .id("accessory-recommendations")
        }
        .padding(.horizontal, horizontalPadding)
        .padding(.top, PPSpace.base)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.ppForeground, in: RoundedRectangle(
            cornerRadius: PPAccessoryPetCheckLayout.overlap, style: .continuous
        ))
        .offset(y: store.hostTransitionDidComplete || reduceMotion ? 0 : PPSpace.xs)
        .animation(
            reduceMotion ? nil : PPAccessoryViewerMotion.entrance,
            value: store.hostTransitionDidComplete
        )
    }

    private func presentPanel(for snapshot: PPAccessoryViewerSnapshot, comparing: Bool, selected: Int) {
        guard comparing ? snapshot.comparisonAvailable : store.canPreparePetInquiry else { return }
        let accountID = PPAccessoryViewerLegacyBridge.currentUserID()
        let scope = PPAccessoryInquiryScope(
            productID: snapshot.id, sellerID: snapshot.accessory.ownerID, accountID: accountID
        )
        if draftScope != scope {
            draftText = store.defaultPetInquiry(for: snapshot)
            draftScope = scope
        }
        inquiryPanel = PPAccessoryPetPanel(
            comparing: comparing, selectedIndex: selected, productID: scope.productID,
            sellerID: scope.sellerID, accountID: accountID
        )
    }

    private func resetInquiry() {
        pendingInquiry = nil
        draftText = ""
        draftScope = nil
        inquiryPanel = nil
    }

    private func finishInquiry() {
        guard let pending = pendingInquiry else { return }
        pendingInquiry = nil
        store.continuePetInquiry(
            pending.text, productID: pending.panel.productID,
            sellerID: pending.panel.sellerID, accountID: pending.panel.accountID
        )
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
}

@available(iOS 16.0, *)
private struct PPAccessoryTitleReveal: ViewModifier {
    let threshold: CGFloat
    @Binding var isVisible: Bool

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            // The resting offset is -contentInsets.top. Observe only crossings
            // of the threshold, independent of the gallery's layout and loading.
            content.onScrollGeometryChange(for: Bool.self) { geometry in
                let distance = geometry.contentOffset.y + geometry.contentInsets.top
                return geometry.containerSize.height > 0 && distance > threshold
            } action: { _, revealed in
                isVisible = revealed
            }
        } else {
            content
                .coordinateSpace(name: PPAccessoryViewerScrollMetrics.coordinateSpace)
                .onPreferenceChange(PPAccessoryViewerScrollOffsetPreferenceKey.self) { distance in
                    let revealed = distance > threshold
                    if isVisible != revealed { isVisible = revealed }
                }
        }
    }
}

enum PPAccessoryPetCheckLayout {
    static let overlap: CGFloat = 28

    static func heroHeight(width: CGFloat, height: CGFloat, compact: Bool) -> CGFloat {
        if compact {
            return min(width * 0.945, max(268, height * 0.48), 460)
        }
        return min(max(width * 0.54, 420), 560)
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
