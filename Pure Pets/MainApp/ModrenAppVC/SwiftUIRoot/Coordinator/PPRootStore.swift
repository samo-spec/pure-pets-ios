//
//  PPRootStore.swift
//  PurePetsSwiftUIRefactor
//
//  Created for PurePets Platform SwiftUI Root Architecture.
//

import Combine
import SwiftUI
import UIKit

/// SwiftUI lists own their trailing space instead of relying on UIKit's
/// collection/table inset traversal. Notify only the active cart source.
@MainActor
protocol PPCartBarInsetUpdating: AnyObject {
    func pp_updateBottomNavigationInsetsIfNeeded()
}

/// Single source of truth for the SwiftUI Root hierarchy owning reactive states,
/// cart visibility, notification subscriptions, and action dispatches via typed handler protocol.
@MainActor
public final class PPRootStore: ObservableObject {
    @Published public private(set) var selectedTab: PPRootTab = .home
    @Published public private(set) var lastSelectedTab: PPRootTab = .home
    @Published public private(set) var unreadChatsCount: Int = 0
    @Published public private(set) var sessionState: PPRootSessionState = .init()
    @Published public private(set) var cartState: PPCartFloatingBarState = .init()
    @Published private(set) var isConfirmingCartAddition = false
    @Published public private(set) var novaState: PPRootNovaState = .init()
    @Published public private(set) var blockedState: PPBlockedAccountState = .init()
    
    @Published public private(set) var isDockHidden: Bool = false
    @Published public private(set) var isExternallyHidden: Bool = false
    @Published public private(set) var usesLegacyBar: Bool = true
    @Published public private(set) var bottomOverlayHeight: CGFloat = 0.0
    @Published public private(set) var activeSafeAreaBottom: CGFloat = 0.0
    @Published public private(set) var hostSafeAreaBottom: CGFloat = 0.0
    @Published public private(set) var customAccentColor: Color? = nil
    @Published public private(set) var customAccentUIColor: UIColor? = nil
    /// Published so the hosted SwiftUI command deck invalidates immediately
    /// when the app's custom Language bundle changes at runtime.
    @Published public private(set) var languageCode: String =
        Language.currentLanguageCode() ?? "ar"
    
    public private(set) weak var actionHandler: PPRootActionHandling?
    
    private var notificationTokens: [NSObjectProtocol] = []
    private var measuredCart = false
    private weak var activeSourceViewController: UIViewController?
    private var cartOpenHandler: (() -> Void)?
    private var cartConfirmationTask: Task<Void, Never>?
    private var isStarted = false
    
    public init(actionHandler: PPRootActionHandling? = nil) {
        self.actionHandler = actionHandler
    }
    
    deinit {
        Task { @MainActor [weak self] in
            self?.stop()
        }
    }
    
    public func setActionHandler(_ handler: PPRootActionHandling) {
        self.actionHandler = handler
    }
    
    public func start() {
        guard !isStarted else { return }
        isStarted = true
        
        installNotificationObservers()
        refreshAllState()
        
        if let handler = actionHandler {
            handler.handleShowIntroIfNeeded()
        }
    }
    
    public func stop() {
        clearCartConfirmation()
        notificationTokens.forEach { NotificationCenter.default.removeObserver($0) }
        notificationTokens.removeAll()
        isStarted = false
    }
    
    // MARK: - Reactive Visibility Rules
    
    public var shouldShowDock: Bool {
        !usesLegacyBar
            && !cartState.isVisible
            && !isDockHidden
            && !isExternallyHidden
            && !sessionState.isAnyBlocked
    }
    
    public var shouldShowCartBar: Bool {
        cartState.isVisible && !sessionState.isAnyBlocked
    }
    
    public var shouldShowNovaButton: Bool {
        novaState.isEffectivelyVisible && !isExternallyHidden && !isDockHidden && !sessionState.isAnyBlocked
    }
    
    public var shouldShowBottomOverlay: Bool {
        shouldShowDock || shouldShowCartBar || shouldShowNovaButton
    }
    
    /// Safe-area-aware content clearance for a custom deck hosted over UIKit.
    public var computedBottomContentClearance: CGFloat {
        if shouldShowCartBar {
            // The list already respects the system inset. The measured cart
            // ends at that guide, unlike the deck's explicit safe-area spacer.
            let bottom = measuredCart ? activeSafeAreaBottom : max(activeSafeAreaBottom, hostSafeAreaBottom)
            let minimum = PPCartBarLayout.minimumHeight(above: bottom)
            return ceil(max(minimum, measuredCart ? bottomOverlayHeight : 0))
        }

        guard shouldShowDock else {
            return 0.0
        }

        if #available(iOS 17.0, *) {
            // Measured full-width dock height includes its vertical breathing
            // margins and the separate empty bottom safe-area spacer. Only the
            // pre-measurement fallback adds the physical inset.
            let fallbackClearance =
                PPCommandDeckTabBar.minimumBottomContentClearance + activeSafeAreaBottom
            return ceil(max(measuredCart ? 0 : bottomOverlayHeight, fallbackClearance))
        }

        return 0.0
    }
    
    // MARK: - State Mutations & Actions
    
    public func selectTab(_ tab: PPRootTab) {
        // Mirror the root tab-controller gate before any command changes
        // UIKit selection, preserving blocked-account and chat-login behavior.
        if sessionState.isAnyBlocked {
            refreshAllState()
            return
        }

        if (tab == .myAds || tab == .chats || tab == .create) && !sessionState.isLoggedIn {
            _ = PPAuthGateCoordinator.shared.requireAuth(
                forTabIndex: tab.rawValue,
                from: actionHandler?.topVisibleViewController()
            )
            return
        }

        if tab == .create {
            PPHaptics.softImpact()
            actionHandler?.handlePresentCreateOptionPicker()
            return
        }
        
        if selectedTab == tab {
            // Tab reselection -> pop to root on navigation stack
            actionHandler?.handleTabReselected(tab)
            PPHaptics.selection()
            return
        }
        
        lastSelectedTab = selectedTab
        selectedTab = tab
        PPHaptics.selection()
        
        actionHandler?.handleSelectTab(tab)
        refreshSurfaceForTopViewController()
    }
    
    public func updateMeasuredBottomOverlayHeight(
        _ height: CGFloat,
        safeAreaBottom: CGFloat,
        isCart: Bool = false
    ) {
        // A deferred preference from an outgoing surface must never resize
        // the next one, even when their heights happen to match.
        guard isCart == shouldShowCartBar,
              height.isFinite, height >= 0,
              safeAreaBottom.isFinite, safeAreaBottom >= 0 else { return }
        guard measuredCart != isCart
            || abs(bottomOverlayHeight - height) > 0.5
            || abs(activeSafeAreaBottom - safeAreaBottom) > 0.5 else { return }
        measuredCart = isCart
        bottomOverlayHeight = height
        activeSafeAreaBottom = safeAreaBottom
        actionHandler?.updateBottomNavigationClearance(computedBottomContentClearance)
        if isCart {
            refreshCartInsets()
        }
    }

    public func updateHostSafeAreaBottom(_ inset: CGFloat) {
        guard inset.isFinite else { return }
        let clamped = max(0.0, inset)
        guard abs(hostSafeAreaBottom - clamped) > 0.5 else { return }
        hostSafeAreaBottom = clamped
    }

    private func refreshCartInsets() {
        let source = activeSourceViewController as? PPCartBarInsetUpdating
        source?.pp_updateBottomNavigationInsetsIfNeeded()
    }

    public func setDockHidden(_ hidden: Bool, animated: Bool = true) {
        withAnimation(animated ? .spring(response: 0.35, dampingFraction: 0.85) : nil) {
            isDockHidden = hidden
        }
        actionHandler?.updateBottomNavigationClearance(computedBottomContentClearance)
    }
    
    public func setExternallyHidden(_ hidden: Bool, animated: Bool = true) {
        withAnimation(animated ? .spring(response: 0.35, dampingFraction: 0.85) : nil) {
            isExternallyHidden = hidden
            novaState.isHiddenByBottomNavigation = hidden
        }
        actionHandler?.updateBottomNavigationClearance(computedBottomContentClearance)
    }

    public func setUsesLegacyBar(_ enabled: Bool) {
        usesLegacyBar = enabled
    }

    /// Synchronizes visual selection after UIKit changes tabs programmatically
    /// (restoration, notifications, and legacy routes) without replaying a
    /// navigation action or haptic.
    public func synchronizeSelectedTab(with tab: PPRootTab) {
        guard tab != .create, selectedTab != tab else { return }
        lastSelectedTab = selectedTab
        selectedTab = tab
    }
    
    public func activateFloatingCart(
        sourceViewController: UIViewController,
        openCartHandler: @escaping () -> Void,
        animated: Bool
    ) {
        guard let handler = actionHandler,
              handler.isEligibleFloatingCartSource(sourceViewController) else { return }
        
        let sourceChanged = activeSourceViewController !== sourceViewController
        if sourceChanged { clearCartConfirmation() }
        activeSourceViewController = sourceViewController
        cartOpenHandler = openCartHandler
        let snapshot = handler.fetchCurrentCartSnapshot()
        let changed = presentCartSnapshot(snapshot, visible: snapshot.itemCount > 0, animated: animated)
        if sourceChanged || changed {
            handler.updateBottomNavigationClearance(computedBottomContentClearance)
            refreshCartInsets()
        }
    }

    /// Visibility belongs to this source, not to the data-only CartManager snapshot.
    @discardableResult
    private func presentCartSnapshot(
        _ snapshot: PPCartFloatingBarState,
        visible: Bool,
        animated: Bool
    ) -> Bool {
        var next = snapshot
        next.isVisible = visible && snapshot.itemCount > 0
        // An optimistic quantity change must not inherit the last successful
        // add's message or VoiceOver announcement while it awaits acceptance.
        if !next.isVisible || sessionState.isAnyBlocked || next.itemCount != cartState.itemCount {
            clearCartConfirmation()
        }
        guard cartState != next else { return false }
        let visibilityChanged = next.isVisible != cartState.isVisible
        let animate = visibilityChanged && animated && !UIAccessibility.isReduceMotionEnabled
        withAnimation(animate ? .easeOut(duration: 0.20) : nil) {
            cartState = next
            if visibilityChanged {
                isDockHidden = next.isVisible
            }
        }
        return true
    }

    public func deactivateFloatingCart(sourceViewController: UIViewController, animated: Bool) {
        guard activeSourceViewController === sourceViewController else { return }
        presentCartSnapshot(cartState, visible: false, animated: animated)
        refreshCartInsets()
        activeSourceViewController = nil
        cartOpenHandler = nil
        // PPBottomSurfaceCoordinator is already switching surfaces. Reapplying
        // it here would re-enter the outgoing controller's dismissal.
        actionHandler?.updateBottomNavigationClearance(computedBottomContentClearance)
    }

    public func handleCartTapped() {
        guard shouldShowCartBar, activeSourceViewController != nil,
              let open = cartOpenHandler else { return }
        clearCartConfirmation()
        PPHaptics.softImpact()
        open()
    }

    public func handleNovaTapped() {
        PPHaptics.softImpact()
        actionHandler?.handleOpenNovaChat()
    }
    
    public func handleBlockedContactSupportCall() {
        actionHandler?.handleBlockedContactSupportCall()
    }
    
    public func handleBlockedContactSupportWhatsApp() {
        actionHandler?.handleBlockedContactSupportWhatsApp()
    }
    
    public func handleBlockedSignOut() {
        actionHandler?.handleBlockedSignOut { [weak self] _ in
            Task { @MainActor in
                self?.refreshAllState()
            }
        }
    }
    
    public func refreshAllState() {
        guard let handler = actionHandler else { return }
        let wasVisible = shouldShowCartBar
        sessionState = handler.fetchCurrentSessionSnapshot()
        let hasSource = activeSourceViewController != nil && cartOpenHandler != nil
        presentCartSnapshot(
            handler.fetchCurrentCartSnapshot(),
            visible: cartState.isVisible && hasSource,
            animated: false
        )
        if wasVisible != shouldShowCartBar { refreshCartInsets() }
        unreadChatsCount = handler.fetchCurrentUnreadChatsCount()
        
        blockedState = PPBlockedAccountState(
            isBlocked: sessionState.isAnyBlocked,
            brandName: Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "Pure Pets"
        )
        
        handler.updateBottomNavigationClearance(computedBottomContentClearance)
    }
    
    public func refreshSurfaceForTopViewController() {
        guard let handler = actionHandler,
              let topVC = handler.topVisibleViewController() else { return }
        handler.applyBottomSurface(for: topVC, animated: true)
    }

    public func setCustomAccentColor(_ color: UIColor?) {
        guard customAccentUIColor != color else { return }
        customAccentUIColor = color
        customAccentColor = color.map { Color(uiColor: $0) }
    }
    
    // MARK: - Private Helpers & Observers
    
    private func installNotificationObservers() {
        let center = NotificationCenter.default

        let languageTokens = [
            "LanguageDidChangeNotification",
            "PPLanguageDidChangeNotification"
        ].map { name in
            center.addObserver(
                forName: NSNotification.Name(name),
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.languageCode = Language.currentLanguageCode() ?? "ar"
                    self?.refreshAllState()
                }
            }
        }
        
        let unreadToken = center.addObserver(
            forName: NSNotification.Name("UnreadCountsUpdated"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refreshAllState()
            }
        }
        
        let blockedToken = center.addObserver(
            forName: NSNotification.Name("PPUserManagerDidUpdateBlockedStateNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refreshAllState()
            }
        }
        
        let accessToken = center.addObserver(
            forName: NSNotification.Name("PPUserManagerDidUpdateUserAccessNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refreshAllState()
            }
        }
        
        let novaVisibilityToken = center.addObserver(
            forName: NSNotification.Name("PPNovaFloatingVisibilityDidChangeNotification"),
            object: nil,
            queue: .main
        ) { [weak self] note in
            Task { @MainActor in
                if let visible = note.userInfo?["visible"] as? Bool {
                    self?.novaState.isVisibleByConfig = visible
                }
            }
        }
        
        let cartNotificationNames = [
            "CartUpdated",
            "kCartUpdatedNotification",
            "PPCartDidChangeNotification",
            "CartManagerCartDidUpdateNotification"
        ]
        
        for name in cartNotificationNames {
            let token = center.addObserver(
                forName: NSNotification.Name(name),
                object: nil,
                queue: .main
            ) { [weak self] note in
                let source = note.userInfo?["PPCartAcceptedAdditionSource"] as? UIViewController
                Task { @MainActor [weak source] in
                    self?.handleCartNotificationReceived(acceptedAdditionFrom: source)
                }
            }
            notificationTokens.append(token)
        }
        
        let showTabBarToken = center.addObserver(
            forName: NSNotification.Name("PPShowSystemTabBarNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.setExternallyHidden(false)
            }
        }
        
        let hideTabBarToken = center.addObserver(
            forName: NSNotification.Name("PPHideSystemTabBarNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.setExternallyHidden(true)
            }
        }

        let homeAccentToken = center.addObserver(
            forName: NSNotification.Name("PPHomeCategoryAccentColorDidChangeNotification"),
            object: nil,
            queue: .main
        ) { [weak self] note in
            Task { @MainActor in
                let color = note.userInfo?["accentColor"] as? UIColor
                self?.setCustomAccentColor(color)
            }
        }

        let marketplaceAccentToken = center.addObserver(
            forName: NSNotification.Name("PPMarketplaceAccentColorPreferenceDidChangeNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                let usesCategoryColors = UserDefaults.standard.bool(
                    forKey: "pp.marketplace.usesMainKindAccentColors"
                )
                if !usesCategoryColors {
                    self?.setCustomAccentColor(nil)
                }
            }
        }
        
        notificationTokens.append(contentsOf: [
            unreadToken, blockedToken, accessToken,
            novaVisibilityToken, showTabBarToken, hideTabBarToken,
            homeAccentToken, marketplaceAccentToken
        ])
        notificationTokens.append(contentsOf: languageTokens)
    }
    
    private func clearCartConfirmation() {
        cartConfirmationTask?.cancel()
        cartConfirmationTask = nil
        if isConfirmingCartAddition { isConfirmingCartAddition = false }
    }

    private func showCartConfirmation() {
        // A burst of accepted additions extends a single confirmation. Never
        // allow an older delayed reset to hide the latest result.
        cartConfirmationTask?.cancel()
        if !isConfirmingCartAddition { isConfirmingCartAddition = true }
        cartConfirmationTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(nanoseconds: 1_100_000_000) } catch { return }
            guard !Task.isCancelled else { return }
            self?.isConfirmingCartAddition = false
            self?.cartConfirmationTask = nil
        }
    }

    func handleCartNotificationReceived(acceptedAdditionFrom source: UIViewController?) {
        guard isStarted, let handler = actionHandler,
              let topVC = handler.topVisibleViewController() else { return }

        // The surface coordinator already resolves the effective presenter,
        // eligibility and the correct weak open handler, including on handoff.
        let snapshot = handler.fetchCurrentCartSnapshot()
        let eligible = handler.isEligibleFloatingCartSource(topVC)
        let shouldPresent = eligible && snapshot.itemCount > 0
        if !shouldPresent || activeSourceViewController === topVC {
            let changed = presentCartSnapshot(
                snapshot,
                visible: shouldPresent && cartOpenHandler != nil,
                animated: true
            )
            if changed {
                handler.updateBottomNavigationClearance(computedBottomContentClearance)
                refreshCartInsets()
            }
        }
        if shouldPresent { PPHaptics.softImpact() }
        handler.applyBottomSurface(for: topVC, animated: true)
        // A first add can mount the cart during applyBottomSurface. Do not
        // replay the result on a different screen or a blocked session.
        if shouldPresent, shouldShowCartBar, let source, source === activeSourceViewController {
            showCartConfirmation()
        }
    }
}
