import SwiftUI
import UIKit

// Only the deck and canopy subscribe to scroll progress; the feed does not.
@available(iOS 15.0, *)
@MainActor
enum PPMarketplaceRuntimeMotion {
    /// `PPMarketplaceDataViewScreen` runs inside UIKit's `UIHostingController`
    /// without a SwiftUI `App` scene, where `@Environment(\.scenePhase)` stays
    /// `.inactive` even while foregrounded. Check `UIApplication` so active taps
    /// animate while backgrounding still halts motion.
    static func isHostSceneInactive(_ scenePhase: ScenePhase) -> Bool {
        scenePhase != .active && UIApplication.shared.applicationState != .active
    }
}

@available(iOS 15.0, *)
@MainActor
private final class PPMarketplaceSeamLifetime {
    let driver = PPMarketplaceSeamDriver()
}

@available(iOS 15.0, *)
struct PPMarketplaceScrollActivityProbe: UIViewRepresentable {
    let onChange: (Bool) -> Void

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.isUserInteractionEnabled = false
        view.onChange = onChange
        return view
    }

    func updateUIView(_ view: ProbeView, context: Context) {
        view.onChange = onChange
        view.attachIfNeeded()
    }

    static func dismantleUIView(_ view: ProbeView, coordinator: ()) {
        view.detach()
    }

    final class ProbeView: UIView {
        var onChange: ((Bool) -> Void)?
        private weak var scroll: UIScrollView?
        private var settleWork: DispatchWorkItem?
        private var active = false

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window == nil { detach() }
            else { attachIfNeeded() }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            attachIfNeeded()
        }

        func attachIfNeeded() {
            guard window != nil else { return }
            var ancestor = superview
            while let view = ancestor {
                if let candidate = view as? UIScrollView {
                    guard scroll !== candidate else { return }
                    detach()
                    scroll = candidate
                    candidate.panGestureRecognizer.addTarget(self, action: #selector(panChanged(_:)))
                    return
                }
                ancestor = view.superview
            }
        }

        @objc private func panChanged(_ gesture: UIPanGestureRecognizer) {
            switch gesture.state {
            case .began:
                settleWork?.cancel()
                publish(true)
            case .ended, .cancelled, .failed:
                scheduleSettle()
            default: break
            }
        }

        private func scheduleSettle() {
            settleWork?.cancel()
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                if let scroll = self.scroll, scroll.isTracking || scroll.isDragging || scroll.isDecelerating {
                    self.scheduleSettle()
                } else {
                    self.publish(false)
                }
            }
            settleWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.10, execute: work)
        }

        private func publish(_ value: Bool) {
            guard active != value else { return }
            active = value
            // Avoid mutating SwiftUI state during representable layout/teardown.
            DispatchQueue.main.async { [weak self] in
                guard let self, self.active == value else { return }
                self.onChange?(value)
            }
        }

        func detach() {
            settleWork?.cancel()
            settleWork = nil
            scroll?.panGestureRecognizer.removeTarget(self, action: #selector(panChanged(_:)))
            scroll = nil
            publish(false)
        }
    }
}

@available(iOS 15.0, *)
@MainActor
struct PPMarketplaceDataViewScreen: View {
    @ObservedObject var store: PPMarketplaceDataViewStore

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControlEnabled
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.scenePhase) private var scenePhase
    @State private var hasPresentedEntrance = false
    @State private var hasCompletedInitialEntrance = false
    @State private var cellRevealLedger = PPMarketplaceCellRevealLedger()
    @State private var dockIsPinned = false
    @State private var retainedScrollContentHeight: CGFloat = 0
    @State private var seamLifetime = PPMarketplaceSeamLifetime()
    private var seamDriver: PPMarketplaceSeamDriver { seamLifetime.driver }

    // A swipe dismisses only the filter draft. The other two routes retain
    // their full-screen presentation and the same store-owned selection.
    private var filtersPresented: Binding<Bool> {
        Binding(
            get: { store.activeSheet == .filters },
            set: { presented in
                if !presented && store.activeSheet == .filters {
                    store.cancelFilterEditing()
                }
            }
        )
    }

    private var fullScreenSheet: Binding<PPMarketplaceSheet?> {
        Binding(
            get: { store.activeSheet == .filters ? nil : store.activeSheet },
            set: { sheet in
                if store.activeSheet != .filters { store.activeSheet = sheet }
            }
        )
    }

    var body: some View {
        GeometryReader { proxy in
            let artWidth = PPMarketplaceHeroControlLayoutPolicy.artworkWidth(
                availableWidth: proxy.size.width,
                typeSize: dynamicTypeSize
            )
            ZStack(alignment: .top) {
                ScrollViewReader { scrollProxy in
                    ScrollView(.vertical, showsIndicators: false) {
                        LazyVStack(
                            alignment: .leading,
                            spacing: 0,
                            pinnedViews: [.sectionHeaders]
                        ) {
                            Color.clear
                                .frame(width: 1, height: 1)
                                .id("pp.marketplace.top.anchor")
                                .accessibilityHidden(true)

                            PPMarketplaceHero(
                                store: store,
                                availableWidth: proxy.size.width,
                                artWidth: artWidth,
                                showsBackControl: !dockIsPinned
                            )
                            .ppMarketplaceEntrance(
                                isPresented: hasPresentedEntrance,
                                stage: .heroShell
                            )
                            .zIndex(contextForegroundZIndex)

                            Section {
                                PPMarketplaceContent(
                                    store: store,
                                    availableWidth: proxy.size.width,
                                    availableHeight: proxy.size.height,
                                    hasCompletedInitialEntrance: hasCompletedInitialEntrance,
                                    cellRevealLedger: cellRevealLedger
                                )
                                .padding(
                                    .horizontal,
                                    store.layout == .mosaic || store.layout == .pinterest
                                        ? PPMarketplaceContentGeometry.mosaicCellSpacing
                                        : horizontalContentInset
                                )
                                .padding(.top, PPSpace.base)
                                .opacity(
                                    isAwaitingRetainedReplacement ? 0.54 : 1
                                )
                                .offset(
                                    x: isAwaitingRetainedReplacement ? contentReplacementOffset.width : 0,
                                    y: isAwaitingRetainedReplacement ? contentReplacementOffset.height : 0
                                )
                                .scaleEffect(
                                    isAwaitingRetainedReplacement ? 0.985 : 1,
                                    anchor: .top
                                )
                                .animation(
                                    contentMotionIsDisabled
                                        ? nil
                                        : .spring(response: 0.28, dampingFraction: 0.88),
                                    value: isAwaitingRetainedReplacement
                                )
                                .allowsHitTesting(!store.isReplacingContext)
                                .accessibilityHidden(store.isReplacingContext)
                                .overlay(alignment: .top) {
                                    if store.isReplacingContext,
                                       !store.records.isEmpty {
                                        PPMarketplaceReplacementStatus(
                                            accent: store.accentColor
                                        )
                                        .padding(.top, PPSpace.md)
                                        .transition(
                                            contentMotionIsDisabled
                                                ? .identity
                                                : .opacity
                                                    .combined(with: .scale(scale: 0.90))
                                                    .combined(with: .offset(y: -6))
                                        )
                                    }
                                }
                                .ppMarketplaceEntrance(
                                    isPresented: hasPresentedEntrance,
                                    stage: .content
                                )

                                Color.clear
                                    .frame(
                                        height: resolvedBottomBreathingRoom(
                                            availableHeight: proxy.size.height
                                        )
                                    )
                                    .accessibilityHidden(true)
                            } header: {
                                PPMarketplaceCurrentDock(
                                    store: store,
                                    showsPinnedBackControl: dockIsPinned,
                                    availableWidth: proxy.size.width,
                                    statusBarHeight: proxy.safeAreaInsets.top,
                                    seamDriver: seamDriver,
                                    artWidth: artWidth
                                )
                                .ppMarketplaceEntrance(
                                    isPresented: hasPresentedEntrance,
                                    stage: .dockShell
                                )
                                .background {
                                    PPMarketplaceScrollStabilityController(
                                        isReplacingContext: store.isReplacingContext,
                                        contentTransitionIntent: store.contentTransitionIntent,
                                        contentRevision: store.contentRevision,
                                        onRestorationCompleted: releaseRetainedHeightIfIdle
                                    )
                                    .accessibilityHidden(true)
                                }
                                .background {
                                    GeometryReader { dockProxy in
                                        Color.clear.preference(
                                            key: PPMarketplaceDockMinYPreferenceKey.self,
                                            value: dockProxy.frame(
                                                in: .named("pp.marketplace.scroll")
                                            ).minY
                                        )
                                    }
                                }
                                .anchorPreference(
                                    key: PPMarketplaceTopDeckBoundsPreferenceKey.self,
                                    value: .bounds
                                ) { $0 }
                                .zIndex(6)
                            }
                        }
                        .background {
                            PPMarketplaceScrollActivityProbe(onChange: updateBridgeScrollInteraction)
                                .allowsHitTesting(false)
                        }
                        .background {
                            GeometryReader { contentProxy in
                                Color.clear
                                    .preference(
                                        key: PPMarketplaceScrollContentHeightPreferenceKey.self,
                                        value: store.isReplacingContext ? contentProxy.size.height : 0
                                    )
                                    .preference(
                                        key: PPMarketplaceScrollStackMinYPreferenceKey.self,
                                        value: PPMarketplaceScrollGeometry.seamMinY(
                                            contentProxy.frame(in: .named("pp.marketplace.scroll")).minY
                                        )
                                    )
                            }
                        }
                        .frame(
                            minHeight: retainedScrollContentHeight,
                            alignment: .top
                        )
                        .padding(.bottom, PPSpace.sm)
                    }
                    .coordinateSpace(name: "pp.marketplace.scroll")
                    .onPreferenceChange(
                        PPMarketplaceDockMinYPreferenceKey.self
                    ) { minY in
                        seamDriver.update(dockMinY: minY)
                        let pinThreshold: CGFloat = dockIsPinned ? 4 : 1
                        let nextPinned = minY <= pinThreshold
                        guard dockIsPinned != nextPinned else { return }
                        dockIsPinned = nextPinned
                    }
                    .onPreferenceChange(
                        PPMarketplaceScrollStackMinYPreferenceKey.self
                    ) { stackMinY in
                        seamDriver.update(stackMinY: stackMinY)
                    }
                    .onPreferenceChange(
                        PPMarketplaceScrollContentHeightPreferenceKey.self
                    ) { height in
                        // Lazy stacks refine their height during ordinary scrolling.
                        // Only a live context handoff needs a retained height.
                        guard store.isReplacingContext, height.isFinite, height > 0 else { return }
                        let floor = PPMarketplaceScrollGeometry.replacementFloor(
                            content: height, viewport: proxy.size.height
                        )
                        guard floor > retainedScrollContentHeight else { return }
                        let revision = store.contentRevision
                        DispatchQueue.main.async {
                            guard store.isReplacingContext, store.contentRevision == revision,
                                  floor > retainedScrollContentHeight else { return }
                            retainedScrollContentHeight = floor
                        }
                    }
                    .onChange(of: store.isReplacingContext) { isReplacing in
                        if isReplacing {
                            store.dismissQuickFilterMenu()
                            retainedScrollContentHeight = max(
                                retainedScrollContentHeight,
                                proxy.size.height
                            )
                        } else {
                            seamDriver.triggerPulse()
                            releaseRetainedHeightIfIdle()
                        }
                    }
                    .onChange(of: store.currentSection.rawValue) { _ in
                        store.dismissQuickFilterMenu()
                        seamDriver.resetScroll()
                        dockIsPinned = false
                        seamDriver.triggerPulse()
                        scrollProxy.scrollTo("pp.marketplace.top.anchor", anchor: .top)
                    }
                    .onChange(of: store.contentRevision) { _ in
                        seamDriver.triggerPulse()
                    }
                    .refreshable {
                        await store.refresh()
                    }

                }
            }
            .backgroundPreferenceValue(PPMarketplaceTopDeckBoundsPreferenceKey.self) { bounds in
                deckBackground(
                    dockBounds: bounds,
                    topInset: max(0, proxy.safeAreaInsets.top)
                )
            }
            .overlay(alignment: .bottom) {
                bottomNavigationFade
            }
        }
        .background {
            PPMarketplaceAtmosphere(
                accent: store.accentColor,
                usesBrandAccent: store.usesBrandAccent
            )
                .ignoresSafeArea()
        }
        .environment(
            \.layoutDirection,
            store.isRightToLeft ? .rightToLeft : .leftToRight
        )
        .sheet(isPresented: filtersPresented, onDismiss: store.sheetDidDismiss) {
            if #available(iOS 16.0, *) {
                PPMarketplaceFilterSheet(store: store)
                    .presentationDetents(
                        dynamicTypeSize.isAccessibilitySize || (store.filterDraft?.groups.count ?? 0) > 3
                            ? [.large] : [.fraction(0.62), .large]
                    )
                    .presentationDragIndicator(.visible)
            } else {
                PPMarketplaceFilterSheet(store: store)
            }
        }
        .fullScreenCover(item: fullScreenSheet, onDismiss: store.sheetDidDismiss) { sheet in
            switch sheet {
            case .category:
                PPMarketplaceCategorySheet(store: store)
            case .providers:
                PPMarketplaceProviderSheet(store: store)
            case .filters:
                EmptyView()
            }
        }
        .overlay(alignment: .top) {
            if let message = store.updateErrorMessage {
                PPMarketplaceUpdateErrorBanner(
                    message: message,
                    retry: store.retry,
                    dismiss: store.dismissUpdateError
                )
                .padding(.horizontal, horizontalContentInset)
                .padding(.top, PPSpace.sm)
                .transition(contentMotionIsDisabled ? .identity : .opacity)
                .zIndex(10)
            }
        }
        .animation(contentMotionIsDisabled ? nil : .easeInOut(duration: 0.20), value: store.updateErrorMessage)
        .task {
            await presentEntranceIfNeeded()
        }
        .onChange(of: reduceMotion) { isReduced in
            if isReduced {
                hasPresentedEntrance = true
                hasCompletedInitialEntrance = true
            }
        }
        .onChange(of: scenePhase) { phase in
            if PPMarketplaceRuntimeMotion.isHostSceneInactive(phase) {
                hasPresentedEntrance = true
                hasCompletedInitialEntrance = true
            }
        }
        .onDisappear {
            endScrollGestureIfNeeded()
            store.dismissQuickFilterMenu(animated: false)
            retainedScrollContentHeight = 0
            store.cancelMarketplacePrefetch()
        }
    }

    private var horizontalContentInset: CGFloat {
        horizontalSizeClass == .regular ? PPSpace.xxl : PPSpace.screenMargin
    }

    private var contextForegroundZIndex: Double {
        5
    }

    private var isAwaitingRetainedReplacement: Bool {
        store.isReplacingContext
            && store.isRefreshing
            && !store.records.isEmpty
            && !contentMotionIsDisabled
    }

    private var contentReplacementOffset: CGSize {
        guard store.isReplacingContext,
              !reduceMotion,
              !switchControlEnabled,
              !voiceOverEnabled,
              !PPMarketplaceRuntimeMotion.isHostSceneInactive(scenePhase) else { return .zero }
        switch store.contentPresentationIntent {
        case .sectionChange(let direction), .navigation(let direction):
            let outgoingLogicalOffset: CGFloat = direction >= 0 ? -18 : 18
            let outgoingPhysicalOffset = store.isRightToLeft
                ? -outgoingLogicalOffset
                : outgoingLogicalOffset
            return CGSize(width: outgoingPhysicalOffset, height: 4)
        case .refinement:
            return CGSize(width: 0, height: 8)
        case .initial:
            return .zero
        }
    }

    private func releaseRetainedHeightIfIdle() {
        DispatchQueue.main.async {
            guard !store.isReplacingContext, retainedScrollContentHeight > 0 else { return }
            retainedScrollContentHeight = 0
        }
    }

    private func endScrollGestureIfNeeded() {
        guard cellRevealLedger.scrollActive else { return }
        cellRevealLedger.scrollActive = false
        store.setMarketplaceScrollActive(false)
        store.bridge.userDidEndScrolling()
    }

    private func updateBridgeScrollInteraction(isActive: Bool) {
        guard cellRevealLedger.scrollActive != isActive else { return }
        cellRevealLedger.scrollActive = isActive
        store.setMarketplaceScrollActive(isActive)
        if isActive {
            store.bridge.userDidBeginScrolling()
        } else {
            store.bridge.userDidEndScrolling()
        }
    }

    // Resolve the dock outside the scroll view's clip. The same paper runs from
    // the screen edge to the moving dock, including the pull-to-refresh area.
    private func deckBackground(
        dockBounds: Anchor<CGRect>?,
        topInset: CGFloat
    ) -> some View {
        GeometryReader { proxy in
            let dock = dockBounds.map { proxy[$0] }
            ZStack(alignment: .top) {
                if let dock {
                    PPMarketplaceTopDeckCanopyView(
                        isRightToLeft: store.isRightToLeft,
                        seamDriver: seamDriver
                    )
                    .frame(width: proxy.size.width, height: topInset + max(0, dock.maxY))
                    .ppMarketplaceEntrance(isPresented: hasPresentedEntrance, stage: .canopy)
                }
                if dockIsPinned {
                    Color.ppSurface.frame(height: topInset + 1)
                } else {
                    // At large text sizes the lazy dock may still be below the viewport.
                    PPMarketplaceHeroPaper()
                        .frame(height: topInset + max(0, dock?.minY ?? proxy.size.height))
                }
            }
            .offset(y: -topInset)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func resolvedBottomBreathingRoom(
        availableHeight: CGFloat
    ) -> CGFloat {
        if store.bottomClearance > 0 {
            let clearancePadding: CGFloat = dynamicTypeSize.isAccessibilitySize ? PPSpace.base : PPSpace.md
            return store.bottomClearance + clearancePadding
        } else {
            return dynamicTypeSize.isAccessibilitySize ? PPSpace.xl : PPSpace.base
        }
    }

    private var bottomNavigationFade: some View {
        GeometryReader { proxy in
            let extraFade: CGFloat = store.bottomClearance > 0 ? PPSpace.xs : 0
            let fadeHeight = max(
                store.bottomClearance,
                proxy.safeAreaInsets.bottom
            ) + extraFade

            if fadeHeight > 0 {
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.0),
                        .init(color: Color.ppBackground.opacity(0.12), location: 0.35),
                        .init(color: Color.ppBackground.opacity(0.55), location: 0.70),
                        .init(color: Color.ppBackground, location: 1.0),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: fadeHeight)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .ignoresSafeArea(edges: .bottom)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var entranceMotionIsDisabled: Bool {
        reduceMotion || switchControlEnabled || voiceOverEnabled
    }

    private var contentMotionIsDisabled: Bool {
        reduceMotion || switchControlEnabled || voiceOverEnabled
            || PPMarketplaceRuntimeMotion.isHostSceneInactive(scenePhase)
    }

    @MainActor
    private func presentEntranceIfNeeded() async {
        guard !hasPresentedEntrance else { return }

        if entranceMotionIsDisabled || PPMarketplaceRuntimeMotion.isHostSceneInactive(scenePhase) {
            hasPresentedEntrance = true
            hasCompletedInitialEntrance = true
        } else {
            // Allow one display frame so initial staged transforms commit
            // before interpolating each band's spring cascade.
            try? await Task.sleep(nanoseconds: 16_000_000)
            guard !Task.isCancelled else { return }
            hasPresentedEntrance = true
            try? await Task.sleep(nanoseconds: 480_000_000)
            guard !Task.isCancelled else { return }
            hasCompletedInitialEntrance = true
        }
    }
}

@available(iOS 15.0, *)
private enum PPMarketplaceEntranceStage {
    case canopy
    case heroShell
    case dockShell
    case content

    var delay: Double {
        switch self {
        case .canopy: return 0.00
        case .heroShell: return 0.01
        case .dockShell: return 0.055
        case .content: return 0.105
        }
    }

    var verticalOffset: CGFloat {
        switch self {
        case .canopy: return -8
        case .heroShell: return 4
        case .dockShell: return 6
        case .content: return 18
        }
    }

    var initialScale: CGFloat {
        switch self {
        case .canopy, .heroShell, .dockShell: return 1.0
        case .content: return 0.988
        }
    }

    var response: Double {
        switch self {
        case .canopy: return 0.36
        case .heroShell: return 0.40
        case .dockShell: return 0.42
        case .content: return 0.46
        }
    }
}

@available(iOS 15.0, *)
private struct PPMarketplaceEntranceModifier: ViewModifier {
    let isPresented: Bool
    let stage: PPMarketplaceEntranceStage

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControlEnabled
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        let isResolved = entranceMotionIsDisabled || isPresented
        content
            .opacity(isResolved ? 1 : 0)
            .scaleEffect(isResolved ? 1 : stage.initialScale, anchor: .top)
            .offset(y: isResolved ? 0 : stage.verticalOffset)
            .allowsHitTesting(isResolved)
            .accessibilityHidden(!isResolved)
            .animation(
                entranceMotionIsDisabled
                    ? nil
                    : .spring(response: stage.response, dampingFraction: 0.85)
                        .delay(stage.delay),
                value: isPresented
            )
    }

    private var entranceMotionIsDisabled: Bool {
        reduceMotion || switchControlEnabled || voiceOverEnabled
            || PPMarketplaceRuntimeMotion.isHostSceneInactive(scenePhase)
    }
}

@available(iOS 15.0, *)
private extension View {
    func ppMarketplaceEntrance(
        isPresented: Bool,
        stage: PPMarketplaceEntranceStage = .content
    ) -> some View {
        modifier(
            PPMarketplaceEntranceModifier(
                isPresented: isPresented,
                stage: stage
            )
        )
    }
}

@available(iOS 15.0, *)
private struct PPMarketplaceDockMinYPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = .greatestFiniteMagnitude

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = min(value, nextValue())
    }
}

@available(iOS 15.0, *)
private struct PPMarketplaceTopDeckBoundsPreferenceKey: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? = nil

    static func reduce(
        value: inout Anchor<CGRect>?,
        nextValue: () -> Anchor<CGRect>?
    ) {
        value = value ?? nextValue()
    }
}

@available(iOS 15.0, *)
private struct PPMarketplaceScrollContentHeightPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

@available(iOS 15.0, *)
private struct PPMarketplaceScrollStackMinYPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = min(value, nextValue())
    }
}

/// Owns the brief Species/Breed handoff from the pinned dock, which remains
/// realized at deep offsets. The old SwiftUI height prevents an early clamp;
/// after the replacement lays out, this coordinator restores the logical dock
/// position, releases the floor, and clamps only when the new result set is
/// physically too short to preserve the previous offset.
@available(iOS 15.0, *)
private struct PPMarketplaceScrollStabilityController: UIViewRepresentable {
    let isReplacingContext: Bool
    let contentTransitionIntent: PPMarketplaceContentTransitionIntent
    let contentRevision: Int
    let onRestorationCompleted: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ marker: UIView, context: Context) {
        context.coordinator.update(
            anchorView: marker,
            isReplacingContext: isReplacingContext,
            contentTransitionIntent: contentTransitionIntent,
            contentRevision: contentRevision,
            onRestorationCompleted: onRestorationCompleted
        )
    }

    static func dismantleUIView(_ uiView: UIView, coordinator: Coordinator) {
        coordinator.dismantle()
    }

    final class Coordinator {
        private struct Capture {
            let offsetY: CGFloat
        }

        private weak var scrollView: UIScrollView?
        private var contentSizeObservation: NSKeyValueObservation?
        private var capture: Capture?
        private var wasReplacingContext = false
        private var lastHandledSectionChangeRevision: Int?
        private var restorationToken = 0
        private var previousScrollEnabled = true
        private var ownsScrollLock = false
        private var isDismantled = false
        private var latestRestorationCompletion: (() -> Void)?

        func update(
            anchorView: UIView,
            isReplacingContext: Bool,
            contentTransitionIntent: PPMarketplaceContentTransitionIntent,
            contentRevision: Int,
            onRestorationCompleted: @escaping () -> Void
        ) {
            isDismantled = false
            latestRestorationCompletion = onRestorationCompleted

            DispatchQueue.main.async { [weak self, weak anchorView] in
                guard let self,
                      !self.isDismantled,
                      let anchorView,
                      anchorView.window != nil,
                      let scrollView = self.enclosingScrollView(for: anchorView) else {
                    return
                }
                self.bind(to: scrollView)

                // Reset to the top once per major section revision
                // and clear any retained context offset.
                if case .sectionChange = contentTransitionIntent {
                    self.restorationToken &+= 1
                    self.unlockScrollViewIfNeeded()
                    self.capture = nil
                    self.wasReplacingContext = false
                    guard self.lastHandledSectionChangeRevision != contentRevision else { return }
                    self.lastHandledSectionChangeRevision = contentRevision
                    let minimumY = -scrollView.adjustedContentInset.top
                    if abs(scrollView.contentOffset.y - minimumY) > 0.5 {
                        UIView.performWithoutAnimation {
                            scrollView.setContentOffset(
                                CGPoint(x: scrollView.contentOffset.x, y: minimumY),
                                animated: false
                            )
                        }
                    }
                    self.latestRestorationCompletion?()
                    return
                } else {
                    self.lastHandledSectionChangeRevision = nil
                }

                if isReplacingContext {
                    if !self.wasReplacingContext {
                        self.restorationToken &+= 1
                        self.capture = Capture(offsetY: scrollView.contentOffset.y)
                        self.lockScrollView(scrollView)
                    }
                    if self.capture == nil {
                        self.capture = Capture(offsetY: scrollView.contentOffset.y)
                    }
                    self.wasReplacingContext = true
                } else {
                    if self.wasReplacingContext, let capture = self.capture {
                        self.scheduleRestoration(
                            capture,
                            scrollView: scrollView
                        )
                    } else {
                        self.unlockScrollViewIfNeeded()
                    }
                    self.wasReplacingContext = false
                }
                self.clampScrollOffset(in: scrollView)
            }
        }

        func dismantle() {
            isDismantled = true
            restorationToken &+= 1
            contentSizeObservation?.invalidate()
            contentSizeObservation = nil
            unlockScrollViewIfNeeded()
            capture = nil
            latestRestorationCompletion = nil
            scrollView = nil
        }

        private func bind(to scrollView: UIScrollView) {
            guard self.scrollView !== scrollView else { return }
            restorationToken &+= 1
            unlockScrollViewIfNeeded()
            contentSizeObservation?.invalidate()
            self.scrollView = scrollView
            capture = nil
            wasReplacingContext = false
            lastHandledSectionChangeRevision = nil
            contentSizeObservation = scrollView.observe(\.contentSize, options: [.new]) { [weak self] sv, _ in
                DispatchQueue.main.async { [weak self, weak sv] in
                    guard let self, let sv, !self.isDismantled, self.scrollView === sv else { return }
                    self.clampScrollOffset(in: sv)
                }
            }
        }

        private func enclosingScrollView(for view: UIView) -> UIScrollView? {
            var candidate = view.superview
            while let current = candidate {
                if let scrollView = current as? UIScrollView {
                    return scrollView
                }
                candidate = current.superview
            }
            return nil
        }

        private func lockScrollView(_ scrollView: UIScrollView) {
            guard !ownsScrollLock else { return }
            previousScrollEnabled = scrollView.isScrollEnabled
            scrollView.setContentOffset(scrollView.contentOffset, animated: false)
            scrollView.isScrollEnabled = false
            ownsScrollLock = true
        }

        private func unlockScrollViewIfNeeded() {
            guard ownsScrollLock else { return }
            scrollView?.isScrollEnabled = previousScrollEnabled
            ownsScrollLock = false
        }

        private func scheduleRestoration(
            _ capture: Capture,
            scrollView: UIScrollView
        ) {
            restorationToken &+= 1
            let token = restorationToken
            latestRestorationCompletion?()

            DispatchQueue.main.async { [weak self, weak scrollView] in
                guard let self,
                      !self.isDismantled,
                      let scrollView,
                      self.scrollView === scrollView,
                      self.restorationToken == token else {
                    return
                }
                scrollView.layoutIfNeeded()
                let minimumY = -scrollView.adjustedContentInset.top
                let maximumY = max(
                    minimumY,
                    scrollView.contentSize.height - scrollView.bounds.height +
                        scrollView.adjustedContentInset.bottom
                )
                let resolvedY = min(max(minimumY, capture.offsetY), maximumY)
                UIView.performWithoutAnimation {
                    scrollView.setContentOffset(
                        CGPoint(x: scrollView.contentOffset.x, y: resolvedY),
                        animated: false
                    )
                }
                self.capture = nil
                self.unlockScrollViewIfNeeded()
                self.clampScrollOffset(in: scrollView)
                if UIAccessibility.isVoiceOverRunning {
                    UIAccessibility.post(notification: .layoutChanged, argument: nil)
                }
            }
        }

        private func clampScrollOffset(in scrollView: UIScrollView) {
            guard !ownsScrollLock, !scrollView.isDragging, !scrollView.isDecelerating else { return }
            let minimumY = -scrollView.adjustedContentInset.top
            let maximumY = max(
                minimumY,
                scrollView.contentSize.height - scrollView.bounds.height +
                    scrollView.adjustedContentInset.bottom
            )
            if scrollView.contentOffset.y > maximumY + 1.0 {
                UIView.performWithoutAnimation {
                    scrollView.setContentOffset(
                        CGPoint(x: scrollView.contentOffset.x, y: maximumY),
                        animated: false
                    )
                }
            }
        }
    }
}

@available(iOS 15.0, *)
private struct PPMarketplaceReplacementStatus: View {
    let accent: UIColor

    var body: some View {
        HStack(spacing: PPSpace.sm) {
            ProgressView()
                .tint(Color(uiColor: accent))
            Text(PPMarketplaceText.localized("marketplace_loading_title"))
                .font(HomeFont.bold(13))
                .foregroundStyle(Color.ppMarketplaceTextPrimary)
        }
        .padding(.horizontal, PPSpace.base)
        .frame(minHeight: 44)
        .background(
            .regularMaterial,
            in: Capsule(style: .continuous)
        )
        .overlay {
            Capsule(style: .continuous)
                .strokeBorder(
                    Color.ppMarketplaceSeparator.opacity(0.28),
                    lineWidth: 1
                )
        }
        .shadow(color: Color.black.opacity(0.06), radius: 8, y: 3)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            PPMarketplaceText.localized("marketplace_loading_title")
        )
    }
}

@available(iOS 15.0, *)
private struct PPMarketplaceContent: View {
    @ObservedObject var store: PPMarketplaceDataViewStore
    let availableWidth: CGFloat
    let availableHeight: CGFloat
    let hasCompletedInitialEntrance: Bool

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControlEnabled
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.scenePhase) private var scenePhase
    @State private var pinterestPartition = PPMarketplacePinterestPartition()
    let cellRevealLedger: PPMarketplaceCellRevealLedger
    @State private var stageArrivalOffset: CGSize = .zero
    @State private var stageArrivalScale: CGFloat = 1.0
    @State private var stageArrivalOpacity: Double = 1.0
    @State private var stageArrivalToken: Int = 0

    var body: some View {
        Group {
            switch store.loadState {
            case .loading:
                PPMarketplaceLoadingState(
                    layout: store.layout,
                    availableWidth: availableWidth
                )
                .transition(stateTransition)

            case .content:
                content
                    // Keep the catalog subtree mounted so Lazy stacks/grids can
                    // diff stable product IDs instead of rebuilding every card
                    // whenever a section or content revision changes.
                    .transition(contentTransition)
                    .opacity(store.isRefreshing && !store.isReplacingContext ? 0.94 : 1)

            case .empty:
                PPMarketplaceEmptyState(
                    hasFilters: store.activeFilterCount > 0,
                    accent: store.accentColor,
                    clearAction: store.clearAllFilters,
                    retryAction: store.retry
                )
                .ppMarketplaceCellEntrance(
                    recordID: "empty-\(store.currentSection.rawValue)-\(store.cellEntranceWave)",
                    ordinal: 0,
                    columnCount: 1,
                    waveID: store.cellEntranceWave,
                    intent: store.contentPresentationIntent,
                    isRightToLeft: store.isRightToLeft,
                    initialLeadIn: cellInitialLeadIn,
                    ledger: cellRevealLedger
                )
                .transition(stateTransition)

            case .offline(let message):
                PPMarketplaceRecoveryState(
                    kind: .offline,
                    message: message,
                    accent: store.accentColor,
                    retryAction: store.retry
                )
                .ppMarketplaceCellEntrance(
                    recordID: "offline-\(store.currentSection.rawValue)-\(store.cellEntranceWave)",
                    ordinal: 0,
                    columnCount: 1,
                    waveID: store.cellEntranceWave,
                    intent: store.contentPresentationIntent,
                    isRightToLeft: store.isRightToLeft,
                    initialLeadIn: cellInitialLeadIn,
                    ledger: cellRevealLedger
                )
                .transition(stateTransition)

            case .failed(let message):
                PPMarketplaceRecoveryState(
                    kind: .failed,
                    message: message,
                    accent: store.accentColor,
                    retryAction: store.retry
                )
                .ppMarketplaceCellEntrance(
                    recordID: "failed-\(store.currentSection.rawValue)-\(store.cellEntranceWave)",
                    ordinal: 0,
                    columnCount: 1,
                    waveID: store.cellEntranceWave,
                    intent: store.contentPresentationIntent,
                    isRightToLeft: store.isRightToLeft,
                    initialLeadIn: cellInitialLeadIn,
                    ledger: cellRevealLedger
                )
                .transition(stateTransition)
            }
        }
        .opacity(contentMotionIsDisabled ? 1 : stageArrivalOpacity)
        .scaleEffect(contentMotionIsDisabled ? 1 : stageArrivalScale, anchor: .top)
        .offset(contentMotionIsDisabled ? .zero : stageArrivalOffset)
        .environment(\.marketplaceThumbnailSize, thumbnailSize)
        .environment(\.homeImageTransitionsDisabled, true)
        .onChange(of: store.cellEntranceWave) { newWave in
            cellRevealLedger.prepare(for: newWave)
            triggerStageArrivalTransition()
        }
        .onChange(of: contentMotionIsDisabled) { disabled in
            if disabled {
                stageArrivalToken &+= 1
                stageArrivalOffset = .zero
                stageArrivalScale = 1.0
                stageArrivalOpacity = 1.0
            }
        }
        .animation(
            contentMotionIsDisabled
                ? nil
                : contentRevisionAnimation,
            value: store.contentRevision
        )
        .animation(
            contentMotionIsDisabled
                ? nil
                : contentRevisionAnimation,
            value: store.loadState
        )
        .animation(
            contentMotionIsDisabled
                ? nil
                : .easeOut(duration: 0.16),
            value: store.isRefreshing
        )
        .transaction { transaction in
            if reduceMotion || switchControlEnabled || voiceOverEnabled
                || PPMarketplaceRuntimeMotion.isHostSceneInactive(scenePhase) {
                transaction.animation = nil
                transaction.disablesAnimations = true
            }
        }
        .frame(
            maxWidth: .infinity,
            minHeight: contentMinHeight,
            alignment: .top
        )
    }

    private var contentMinHeight: CGFloat? {
        if store.isReplacingContext {
            // Retain surface height during active context transitions (refinement or section change)
            // to keep the pinned section header stable before new items settle.
            return max(availableHeight, 1)
        }
        // Allow content, skeleton loading, and empty states to size naturally
        // without creating an excessive blank void at the bottom of the screen.
        return nil
    }

    private var contentMotionIsDisabled: Bool {
        reduceMotion || switchControlEnabled || voiceOverEnabled
            || PPMarketplaceRuntimeMotion.isHostSceneInactive(scenePhase)
    }

    private var cellInitialLeadIn: Double {
        hasCompletedInitialEntrance ? 0 : 0.08
    }

    private func triggerStageArrivalTransition() {
        guard !contentMotionIsDisabled else {
            stageArrivalOffset = .zero
            stageArrivalScale = 1.0
            stageArrivalOpacity = 1.0
            return
        }

        let stagedOffset: CGSize
        let stagedScale: CGFloat
        let stagedOpacity: Double
        let settleAnimation: Animation

        switch store.contentPresentationIntent {
        case .sectionChange(let direction):
            let logicalDirection: CGFloat = direction >= 0 ? 1 : -1
            let physicalDirection = store.isRightToLeft ? -logicalDirection : logicalDirection
            stagedOffset = CGSize(width: physicalDirection * 22, height: 6)
            stagedScale = 0.988
            stagedOpacity = 0.76
            settleAnimation = .spring(response: 0.38, dampingFraction: 0.85)

        case .navigation(let direction):
            let logicalDirection: CGFloat = direction >= 0 ? 1 : -1
            let physicalDirection = store.isRightToLeft ? -logicalDirection : logicalDirection
            stagedOffset = CGSize(width: physicalDirection * 14, height: 4)
            stagedScale = 0.992
            stagedOpacity = 0.82
            settleAnimation = .spring(response: 0.36, dampingFraction: 0.87)

        case .refinement:
            stagedOffset = CGSize(width: 0, height: 10)
            stagedScale = 0.99
            stagedOpacity = 0.84
            settleAnimation = .spring(response: 0.34, dampingFraction: 0.88)

        case .initial:
            stagedOffset = CGSize(width: 0, height: 10)
            stagedScale = 0.992
            stagedOpacity = 0.88
            settleAnimation = .spring(response: 0.40, dampingFraction: 0.86)
        }

        stageArrivalToken &+= 1
        let token = stageArrivalToken
        var reset = Transaction()
        reset.animation = nil
        reset.disablesAnimations = true
        withTransaction(reset) {
            stageArrivalOffset = stagedOffset
            stageArrivalScale = stagedScale
            stageArrivalOpacity = stagedOpacity
        }
        DispatchQueue.main.async {
            guard stageArrivalToken == token else { return }
            withAnimation(settleAnimation) {
                stageArrivalOffset = .zero
                stageArrivalScale = 1.0
                stageArrivalOpacity = 1.0
            }
        }
    }

    private var catalogCardTransition: AnyTransition {
        guard !contentMotionIsDisabled else { return .identity }

        switch store.contentPresentationIntent {
        case .sectionChange(let direction), .navigation(let direction):
            let logicalDirection: CGFloat = direction >= 0 ? 1 : -1
            let physicalDirection = store.isRightToLeft ? -logicalDirection : logicalDirection
            let incomingOffset = physicalDirection * 14
            return .asymmetric(
                insertion: .opacity
                    .combined(with: .offset(x: incomingOffset))
                    .combined(with: .scale(scale: 0.99, anchor: .top)),
                removal: .opacity
                    .combined(with: .offset(x: -incomingOffset))
                    .combined(with: .scale(scale: 0.997, anchor: .top))
            )

        case .refinement:
            return .asymmetric(
                insertion: .opacity
                    .combined(with: .offset(y: 8))
                    .combined(with: .scale(scale: 0.99, anchor: .top)),
                removal: .opacity
                    .combined(with: .offset(y: -4))
                    .combined(with: .scale(scale: 0.997, anchor: .top))
            )

        case .initial:
            return .opacity
        }
    }

    private var contentRevisionAnimation: Animation {
        switch store.contentPresentationIntent {
        case .sectionChange(_), .navigation(_):
            return .spring(response: 0.28, dampingFraction: 0.92)
        case .refinement:
            return .spring(response: 0.28, dampingFraction: 0.90)
        case .initial:
            return .easeOut(duration: 0.18)
        }
    }

    private var stateTransition: AnyTransition {
        guard !contentMotionIsDisabled else { return .identity }
        switch store.contentPresentationIntent {
        case .sectionChange(let direction), .navigation(let direction):
            let logicalDirection: CGFloat = direction >= 0 ? 1 : -1
            let physicalDirection = store.isRightToLeft ? -logicalDirection : logicalDirection
            let incomingOffset = physicalDirection * 12
            return .asymmetric(
                insertion: .opacity.combined(with: .offset(x: incomingOffset)),
                removal: .opacity.combined(with: .offset(x: -incomingOffset))
            )
        case .refinement, .initial:
            return .opacity
        }
    }

    private var contentTransition: AnyTransition {
        guard !contentMotionIsDisabled else { return .identity }
        switch store.contentPresentationIntent {
        case .sectionChange(let direction), .navigation(let direction):
            let logicalDirection: CGFloat = direction >= 0 ? 1 : -1
            let physicalDirection = store.isRightToLeft ? -logicalDirection : logicalDirection
            let incomingOffset = physicalDirection * 22
            return .asymmetric(
                insertion: .opacity
                    .combined(with: .offset(x: incomingOffset))
                    .combined(with: .scale(scale: 0.992, anchor: .top)),
                removal: .opacity
                    .combined(with: .offset(x: -incomingOffset))
                    .combined(with: .scale(scale: 0.996, anchor: .top))
            )
        case .refinement:
            // A category/filter change should feel like the same catalog
            // resolving into a new state, not a hard replacement.
            return .asymmetric(
                insertion: .opacity
                    .combined(with: .offset(y: 12))
                    .combined(with: .scale(scale: 0.985, anchor: .top)),
                removal: .opacity
                    .combined(with: .offset(y: -4))
                    .combined(with: .scale(scale: 0.995, anchor: .top))
            )
        case .initial:
            return .opacity
        }
    }

    @ViewBuilder
    private var content: some View {
        switch store.layout {
        case .pinterest:
            pinterestContent

        case .compact:
            LazyVStack(spacing: PPSpace.md) {
                ForEach(store.records) { record in
                    PPMarketplaceUniversalCard(
                        record: record,
                        section: record.section,
                        layout: .compact,
                        bridge: store.bridge
                    )
                    .ppMarketplaceCellEntrance(
                        recordID: record.id,
                        ordinal: record.ordinal,
                        columnCount: 1,
                        waveID: store.cellEntranceWave,
                        intent: store.contentPresentationIntent,
                        isRightToLeft: store.isRightToLeft,
                        initialLeadIn: cellInitialLeadIn,
                        ledger: cellRevealLedger
                    )
                    .transition(catalogCardTransition)
                    .onAppear {
                        store.prefetchMarketplaceImages(after: record, targetSize: thumbnailSize)
                    }
                }
            }

        case .showcase:
            LazyVStack(spacing: PPSpace.lg) {
                ForEach(store.records) { record in
                    PPMarketplaceUniversalCard(
                        record: record,
                        section: record.section,
                        layout: .showcase,
                        bridge: store.bridge
                    )
                    .ppMarketplaceCellEntrance(
                        recordID: record.id,
                        ordinal: record.ordinal,
                        columnCount: 1,
                        waveID: store.cellEntranceWave,
                        intent: store.contentPresentationIntent,
                        isRightToLeft: store.isRightToLeft,
                        initialLeadIn: cellInitialLeadIn,
                        ledger: cellRevealLedger
                    )
                    .transition(catalogCardTransition)
                    .onAppear {
                        store.prefetchMarketplaceImages(after: record, targetSize: thumbnailSize)
                    }
                }
            }

        case .mosaic:
            let columnCount = mosaicColumnCount
            VStack(alignment: .leading, spacing: PPMarketplaceContentGeometry.mosaicLineSpacing) {
                LazyVGrid(
                    columns: mosaicColumns,
                    spacing: PPMarketplaceContentGeometry.mosaicLineSpacing
                ) {
                    ForEach(store.records) { record in
                        PPMarketplaceUniversalCard(
                            record: record,
                            section: record.section,
                            layout: .mosaic,
                            bridge: store.bridge
                        )
                        .ppMarketplaceCellEntrance(
                            recordID: record.id,
                            ordinal: record.ordinal,
                            columnCount: columnCount,
                            waveID: store.cellEntranceWave,
                            intent: store.contentPresentationIntent,
                            isRightToLeft: store.isRightToLeft,
                            initialLeadIn: cellInitialLeadIn,
                            ledger: cellRevealLedger
                        )
                        .transition(catalogCardTransition)
                        .onAppear {
                            store.prefetchMarketplaceImages(after: record, targetSize: thumbnailSize)
                        }
                    }
                }
            }

        case .focus:
            VStack(alignment: .leading, spacing: PPSpace.base) {
                PPMarketplaceFocusCarousel(
                    records: store.records,
                    revision: store.recordsRevision,
                    bridge: store.bridge,
                    loadMore: { store.prefetchMarketplaceImages(after: $0, targetSize: thumbnailSize) }
                )
                .ppMarketplaceCellEntrance(
                    recordID: "focus-\(store.currentSection.rawValue)-\(store.cellEntranceWave)",
                    ordinal: 0,
                    columnCount: 1,
                    waveID: store.cellEntranceWave,
                    intent: store.contentPresentationIntent,
                    isRightToLeft: store.isRightToLeft,
                    initialLeadIn: cellInitialLeadIn,
                    ledger: cellRevealLedger
                )
            }
        }
    }

    private var mosaicColumnCount: Int {
        PPMarketplaceContentGeometry.mosaicColumnCount(
            availableWidth: availableWidth,
            horizontalSizeClass: horizontalSizeClass,
            isAccessibilitySize: dynamicTypeSize.isAccessibilitySize
        )
    }

    private var mosaicColumns: [GridItem] {
        Array(
            repeating: GridItem(.flexible(), spacing: PPMarketplaceContentGeometry.mosaicCellSpacing),
            count: mosaicColumnCount
        )
    }

    private var thumbnailSize: CGSize {
        let width = store.layout == .pinterest || store.layout == .mosaic
            ? pinterestColumnWidth : availableWidth
        let dimension: CGFloat = [CGFloat(256), 384, 512, 768, 1024].first { $0 >= width * 1.2 } ?? 1024
        return CGSize(width: dimension, height: dimension)
    }

    private var pinterestColumnCount: Int {
        PPMarketplaceContentGeometry.mosaicColumnCount(
            availableWidth: availableWidth,
            horizontalSizeClass: horizontalSizeClass,
            isAccessibilitySize: dynamicTypeSize.isAccessibilitySize
        )
    }

    private var pinterestColumnWidth: CGFloat {
        let spacing = PPMarketplaceContentGeometry.mosaicCellSpacing
        let usableWidth = max(1, availableWidth - spacing * 2)
        return max(1, (usableWidth - CGFloat(pinterestColumnCount - 1) * spacing) / CGFloat(pinterestColumnCount))
    }

    private var pinterestContent: some View {
        let columnWidth = pinterestColumnWidth
        let partitionSectionRawValue = store.records.first?.section.rawValue
            ?? store.currentSection.rawValue
        let columns = pinterestPartition.columns(
            records: store.records,
            revision: store.recordsRevision,
            count: pinterestColumnCount,
            width: columnWidth,
            context: "\(partitionSectionRawValue)|\(pinterestContentSizeCategory.rawValue)|\(Language.currentLanguageCode() ?? "en")",
            height: { record in pinterestHeight(for: record, width: columnWidth) }
        )
        return HStack(alignment: .top, spacing: PPMarketplaceContentGeometry.mosaicCellSpacing) {
            ForEach(columns.indices, id: \.self) { column in
                LazyVStack(spacing: PPMarketplaceContentGeometry.mosaicLineSpacing) {
                    ForEach(columns[column]) { item in
                        PPMarketplaceUniversalCard(
                            record: item.record,
                            section: item.record.section,
                            layout: .pinterest,
                            bridge: store.bridge
                        )
                        .ppMarketplaceCellEntrance(
                            recordID: item.record.id,
                            ordinal: item.sourceIndex,
                            columnCount: pinterestColumnCount,
                            waveID: store.cellEntranceWave,
                            intent: store.contentPresentationIntent,
                            isRightToLeft: store.isRightToLeft,
                            initialLeadIn: cellInitialLeadIn,
                            ledger: cellRevealLedger
                        )
                        .transition(catalogCardTransition)
                        .accessibilitySortPriority(-Double(item.sourceIndex))
                        .onAppear {
                            store.prefetchMarketplaceImages(after: item.record, targetSize: thumbnailSize)
                        }
                    }
                }
                .frame(width: columnWidth, alignment: .top)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    private func pinterestHeight(for record: PPMarketplaceItemRecord, width: CGFloat) -> CGFloat {
        // Packing is an estimate only. The card itself retains its native
        // intrinsic height; no offscreen UIHostingController is constructed.
        let model = record.viewModel
        let ratio = model.preferredAspectRatio.isFinite && model.preferredAspectRatio > 0
            ? min(max(model.preferredAspectRatio, 0.84), 1.20) : 1
        let charsPerLine = max(10, Int(width / (dynamicTypeSize.isAccessibilitySize ? 12 : 8)))
        let titleLines = max(1, (model.title.count + charsPerLine - 1) / charsPerLine)
        let lines = dynamicTypeSize.isAccessibilitySize ? titleLines : min(2, titleLines)
        return width * ratio + (dynamicTypeSize.isAccessibilitySize ? 280 : 125)
            + CGFloat(lines) * (dynamicTypeSize.isAccessibilitySize ? 32 : 22)
    }

    private var pinterestContentSizeCategory: UIContentSizeCategory {
        switch dynamicTypeSize {
        case .xSmall: return .extraSmall
        case .small: return .small
        case .medium: return .medium
        case .large: return .large
        case .xLarge: return .extraLarge
        case .xxLarge: return .extraExtraLarge
        case .xxxLarge: return .extraExtraExtraLarge
        case .accessibility1: return .accessibilityMedium
        case .accessibility2: return .accessibilityLarge
        case .accessibility3: return .accessibilityExtraLarge
        case .accessibility4: return .accessibilityExtraExtraLarge
        case .accessibility5: return .accessibilityExtraExtraExtraLarge
        @unknown default: return .large
        }
    }
}

/// Non-publishing per-wave reveal ledger so already-seen cards stay settled
/// when scrolling back up without triggering parent view invalidations.
@available(iOS 15.0, *)
@MainActor
final class PPMarketplaceCellRevealLedger {
    // Read on mount, never publish a view-tree update for a pan.
    var scrollActive = false
    private var activeWaveID: Int = -1
    private var revealedIDs: Set<String> = []

    func prepare(for waveID: Int) {
        guard activeWaveID != waveID else { return }
        activeWaveID = waveID
        revealedIDs.removeAll(keepingCapacity: true)
    }

    func hasRevealed(_ id: String, in waveID: Int) -> Bool {
        prepare(for: waveID)
        return revealedIDs.contains(id)
    }

    func startsVisible(_ id: String, in waveID: Int) -> Bool {
        scrollActive || hasRevealed(id, in: waveID)
    }

    func markRevealed(_ id: String, in waveID: Int) {
        prepare(for: waveID)
        revealedIDs.insert(id)
    }
}

@available(iOS 15.0, *)
private struct PPMarketplaceCellEntranceModifier: ViewModifier {
    let recordID: String
    let ordinal: Int
    let columnCount: Int
    let waveID: Int
    let intent: PPMarketplaceContentTransitionIntent
    let isRightToLeft: Bool
    let initialLeadIn: Double
    let ledger: PPMarketplaceCellRevealLedger

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControlEnabled
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.scenePhase) private var scenePhase

    private static let entranceLimit = 8
    @State private var isRevealed: Bool
    @State private var revealGeneration: Int = 0

    init(
        recordID: String,
        ordinal: Int,
        columnCount: Int,
        waveID: Int,
        intent: PPMarketplaceContentTransitionIntent,
        isRightToLeft: Bool,
        initialLeadIn: Double,
        ledger: PPMarketplaceCellRevealLedger
    ) {
        self.recordID = recordID
        self.ordinal = max(0, ordinal)
        self.columnCount = max(1, columnCount)
        self.waveID = waveID
        self.intent = intent
        self.isRightToLeft = isRightToLeft
        self.initialLeadIn = max(0, initialLeadIn)
        self.ledger = ledger
        // A scroll-created card should use its cached pixels on the first frame.
        _isRevealed = State(initialValue: ordinal >= Self.entranceLimit || ledger.startsVisible(recordID, in: waveID))
    }

    func body(content: Content) -> some View {
        let resolved = !isViewportWaveCard || isRevealed || ledger.scrollActive || cellMotionIsDisabled
        content
            .opacity(resolved ? 1 : 0)
            .scaleEffect(resolved ? 1 : stagedScale, anchor: .top)
            .offset(resolved ? .zero : stagedOffset)
            .animation(!isViewportWaveCard || ledger.scrollActive || cellMotionIsDisabled ? nil : entranceAnimation, value: isRevealed)
            .onAppear {
                triggerReveal(forceReplay: false)
            }
            .onChange(of: waveID) { _ in
                triggerReveal(forceReplay: true)
            }
            .onChange(of: cellMotionIsDisabled) { disabled in
                if disabled && isViewportWaveCard {
                    revealGeneration &+= 1
                    ledger.markRevealed(recordID, in: waveID)
                    isRevealed = true
                }
            }
            .onDisappear {
                if !isRevealed {
                    revealGeneration &+= 1
                    isRevealed = true
                }
            }
    }

    private var cellMotionIsDisabled: Bool {
        reduceMotion || switchControlEnabled || voiceOverEnabled
            || PPMarketplaceRuntimeMotion.isHostSceneInactive(scenePhase)
    }

    private var isViewportWaveCard: Bool {
        ordinal < Self.entranceLimit
    }

    private var stagedOffset: CGSize {
        switch intent {
        case .sectionChange(let direction):
            let logicalDirection: CGFloat = direction >= 0 ? 1 : -1
            let physicalDirection = isRightToLeft ? -logicalDirection : logicalDirection
            return CGSize(width: physicalDirection * 22, height: 14)

        case .navigation(let direction):
            let logicalDirection: CGFloat = direction >= 0 ? 1 : -1
            let physicalDirection = isRightToLeft ? -logicalDirection : logicalDirection
            return CGSize(width: physicalDirection * 15, height: 12)

        case .refinement:
            return CGSize(width: 0, height: 14)

        case .initial:
            return CGSize(width: 0, height: 22)
        }
    }

    private var stagedScale: CGFloat {
        switch intent {
        case .sectionChange(_):
            return 0.956
        case .navigation(_):
            return 0.964
        case .refinement:
            return 0.968
        case .initial:
            return 0.952
        }
    }

    private var staggerDelay: Double {
        let base: Double
        if columnCount > 1 {
            let row = ordinal / columnCount
            let column = ordinal % columnCount
            base = (Double(row) * 0.044) + (Double(column) * 0.026)
        } else {
            base = Double(min(ordinal, 6)) * 0.036
        }
        switch intent {
        case .refinement:
            return initialLeadIn + (base * 0.78)
        default:
            return initialLeadIn + base
        }
    }

    private var entranceAnimation: Animation {
        let spring: Animation
        switch intent {
        case .sectionChange(_):
            spring = .spring(response: 0.42, dampingFraction: 0.83, blendDuration: 0.05)
        case .navigation(_):
            spring = .spring(response: 0.40, dampingFraction: 0.85, blendDuration: 0.05)
        case .refinement:
            spring = .spring(response: 0.38, dampingFraction: 0.86, blendDuration: 0.04)
        case .initial:
            spring = .spring(response: 0.45, dampingFraction: 0.82, blendDuration: 0.05)
        }
        return staggerDelay > 0 ? spring.delay(staggerDelay) : spring
    }

    private func triggerReveal(forceReplay: Bool) {
        guard isViewportWaveCard else {
            if !isRevealed {
                revealGeneration &+= 1
                isRevealed = true
            }
            return
        }
        ledger.markRevealed(recordID, in: waveID)
        if !forceReplay && isRevealed { return }
        if ledger.scrollActive || cellMotionIsDisabled {
            guard !isRevealed else { return }
            revealGeneration &+= 1
            var settled = Transaction()
            settled.disablesAnimations = true
            withTransaction(settled) { isRevealed = true }
            return
        }

        revealGeneration &+= 1
        let token = revealGeneration

        if forceReplay && isRevealed {
            var reset = Transaction()
            reset.animation = nil
            reset.disablesAnimations = true
            withTransaction(reset) {
                isRevealed = false
            }
        }

        DispatchQueue.main.async {
            guard revealGeneration == token else { return }
            isRevealed = true
        }
    }
}

@available(iOS 15.0, *)
extension View {
    func ppMarketplaceCellEntrance(
        recordID: String,
        ordinal: Int,
        columnCount: Int,
        waveID: Int,
        intent: PPMarketplaceContentTransitionIntent,
        isRightToLeft: Bool,
        initialLeadIn: Double,
        ledger: PPMarketplaceCellRevealLedger
    ) -> some View {
        modifier(
            PPMarketplaceCellEntranceModifier(
                recordID: recordID,
                ordinal: ordinal,
                columnCount: columnCount,
                waveID: waveID,
                intent: intent,
                isRightToLeft: isRightToLeft,
                initialLeadIn: initialLeadIn,
                ledger: ledger
            )
        )
    }
}

@available(iOS 15.0, *)
private struct PPMarketplacePinterestItem: Identifiable {
    let record: PPMarketplaceItemRecord
    let sourceIndex: Int
    var id: String { record.id }
}

/// Layout bookkeeping retains existing columns on append and data refresh.
/// A reordered/filtered set or changed width/type/context starts a fresh pack.
/// It does not publish state or own product/navigation behavior.
@available(iOS 15.0, *)
private final class PPMarketplacePinterestPartition {
    private var geometryKey = ""
    private var recordIDs: [String] = []
    private var assignments: [String: Int] = [:]
    private var cachedRevision: UUID?
    private var cachedColumns: [[PPMarketplacePinterestItem]] = []

    func columns(
        records: [PPMarketplaceItemRecord],
        revision: UUID,
        count: Int,
        width: CGFloat,
        context: String,
        height: (PPMarketplaceItemRecord) -> CGFloat
    ) -> [[PPMarketplacePinterestItem]] {
        let key = "\(count)|\(width)|\(context)"
        if geometryKey == key, cachedRevision == revision { return cachedColumns }
        let incomingIDs = records.map(\.id)
        let extendsCurrentRecords = incomingIDs.starts(with: recordIDs)
        if geometryKey != key || !extendsCurrentRecords {
            assignments.removeAll(keepingCapacity: true)
        }
        geometryKey = key
        recordIDs = incomingIDs
        cachedRevision = revision

        var columns = Array(repeating: [PPMarketplacePinterestItem](), count: count)
        var heights = Array(repeating: CGFloat.zero, count: count)
        for (sourceIndex, record) in records.enumerated() {
            let measuredHeight = height(record)
            let safeHeight = measuredHeight.isFinite && measuredHeight > 0 ? measuredHeight : width + 160
            let column = assignments[record.id] ?? heights.indices.min {
                heights[$0] < heights[$1]
            } ?? 0
            assignments[record.id] = column
            columns[column].append(PPMarketplacePinterestItem(record: record, sourceIndex: sourceIndex))
            heights[column] += safeHeight + PPMarketplaceContentGeometry.mosaicLineSpacing
        }
        cachedColumns = columns
        return columns
    }
}
