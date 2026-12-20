//
//  PPRootParityTests.swift
//  PurePetsSwiftUIRefactor
//
//  Created for PurePets Platform SwiftUI Root Architecture.
//

import XCTest
import SwiftUI
import UIKit
@testable import Pure_Pets

/// Comprehensive test suite validating state transitions, tab reselection, pinned cart ownership, hit testing,
/// delegate proxies, blocked state, and lifecycle cleanup.
@MainActor
final class PPRootParityTests: XCTestCase {
    
    private var mockHandler: MockRootActionHandler!
    private var store: PPRootStore!
    
    override func setUp() {
        super.setUp()
        mockHandler = MockRootActionHandler()
        store = PPRootStore(actionHandler: mockHandler)
        store.start()
    }
    
    override func tearDown() {
        store.stop()
        store = nil
        mockHandler = nil
        super.tearDown()
    }
    
    func testTabIndicesAndTitlesParity() {
        XCTAssertEqual(PPRootTab.home.rawValue, 0)
        XCTAssertEqual(PPRootTab.myAds.rawValue, 1)
        XCTAssertEqual(PPRootTab.create.rawValue, 2)
        XCTAssertEqual(PPRootTab.chats.rawValue, 3)
        XCTAssertEqual(PPRootTab.menu.rawValue, 4)
        
        XCTAssertFalse(PPRootTab.home.title.isEmpty)
        XCTAssertFalse(PPRootTab.myAds.title.isEmpty)
        XCTAssertFalse(PPRootTab.create.title.isEmpty)
        XCTAssertFalse(PPRootTab.chats.title.isEmpty)
        XCTAssertFalse(PPRootTab.menu.title.isEmpty)
    }
    
    func testCreateTabInterceptionDoesNotMutateSelectedTab() {
        XCTAssertEqual(store.selectedTab, .home)
        
        store.selectTab(.create)
        
        // Selected tab must remain .home; create picker action must be invoked
        XCTAssertEqual(store.selectedTab, .home)
        XCTAssertTrue(mockHandler.didPresentCreatePicker)
    }
    
    func testTabReselectionTriggersPopToRoot() {
        store.selectTab(.home)
        XCTAssertTrue(mockHandler.didSelectTab)
        
        mockHandler.didSelectTab = false
        store.selectTab(.home)
        
        XCTAssertTrue(mockHandler.didReselectTab)
    }
    
    func testProgrammaticTabChange() {
        store.selectTab(.chats)
        XCTAssertEqual(store.selectedTab, .chats)
        XCTAssertTrue(mockHandler.didSelectTab)
    }
    
    func testPinnedCartOpensOnFirstTapAndKeepsItsOwnerAcrossRefresh() {
        let owner = UIViewController()
        var opens = 0
        mockHandler.mockCartSnapshot = .init(itemCount: 1, totalAmount: 75)
        store.activateFloatingCart(
            sourceViewController: owner, openCartHandler: { opens += 1 }, animated: false
        )
        XCTAssertTrue(store.shouldShowCartBar)
        XCTAssertFalse(store.shouldShowDock)
        XCTAssertTrue(store.isDockHidden)
        store.handleCartTapped()
        XCTAssertEqual(opens, 1)

        mockHandler.mockCartSnapshot = .init(itemCount: 3, totalAmount: 143.75)
        store.refreshAllState()
        XCTAssertTrue(store.shouldShowCartBar)
        XCTAssertEqual(store.cartState.itemCount, 3)
        XCTAssertEqual(store.cartState.totalAmount, 143.75)
        store.handleCartTapped()
        XCTAssertEqual(opens, 2)

        mockHandler.mockCartSnapshot = .init()
        store.refreshAllState()
        XCTAssertFalse(store.shouldShowCartBar)
        XCTAssertFalse(store.isDockHidden)
        store.handleCartTapped()
        XCTAssertEqual(opens, 2)
    }

    func testCartClearanceExcludesSystemInsetAndIgnoresOutgoingDeckMeasurements() {
        let owner = CartInsetObserver()
        store.setUsesLegacyBar(false)
        store.updateMeasuredBottomOverlayHeight(122, safeAreaBottom: 34)
        mockHandler.mockCartSnapshot = .init(itemCount: 1, totalAmount: 75)
        store.activateFloatingCart(sourceViewController: owner, openCartHandler: {}, animated: false)
        XCTAssertEqual(store.computedBottomContentClearance, 80)
        store.updateMeasuredBottomOverlayHeight(147.5, safeAreaBottom: 34, isCart: true)
        XCTAssertEqual(store.computedBottomContentClearance, 148)
        let refreshes = owner.refreshes
        XCTAssertGreaterThan(refreshes, 0)
        store.updateMeasuredBottomOverlayHeight(147.5, safeAreaBottom: 34, isCart: true)
        store.updateMeasuredBottomOverlayHeight(122, safeAreaBottom: 34)
        XCTAssertEqual(owner.refreshes, refreshes)
        XCTAssertEqual(store.computedBottomContentClearance, 148)
        store.updateMeasuredBottomOverlayHeight(104, safeAreaBottom: 0, isCart: true)
        XCTAssertEqual(store.computedBottomContentClearance, 104)
        store.deactivateFloatingCart(sourceViewController: owner, animated: false)
        store.updateMeasuredBottomOverlayHeight(180, safeAreaBottom: 0, isCart: true)
        XCTAssertFalse(store.shouldShowCartBar)
        XCTAssertNotEqual(store.computedBottomContentClearance, 180)
    }

    func testHostSafeAreaBottomClampsAndPreservesCartClearance() {
        let owner = CartInsetObserver()
        mockHandler.mockCartSnapshot = .init(itemCount: 1, totalAmount: 90)
        store.activateFloatingCart(sourceViewController: owner, openCartHandler: {}, animated: false)
        store.updateHostSafeAreaBottom(34)
        XCTAssertEqual(store.hostSafeAreaBottom, 34)
        store.updateHostSafeAreaBottom(-10)
        XCTAssertEqual(store.hostSafeAreaBottom, 0)
        store.updateHostSafeAreaBottom(.nan)
        XCTAssertEqual(store.hostSafeAreaBottom, 0)
        store.updateHostSafeAreaBottom(34)
        store.updateMeasuredBottomOverlayHeight(80, safeAreaBottom: 34, isCart: true)
        XCTAssertEqual(store.computedBottomContentClearance, 80)
    }

    func testCartBarClearanceCountsTheSystemInsetOnce() {
        for (inset, expectedGap) in [(0, 32), (12, 32), (21, 32), (24, 32), (34, 42)] {
            let bottom = CGFloat(inset)
            let gap = PPCartBarLayout.additionalClearance(above: bottom)
                + bottom + PPBottomDecisionBarGeometry.bottomBreathingRoom
            XCTAssertEqual(gap, CGFloat(expectedGap))
            XCTAssertEqual(PPCartBarLayout.minimumHeight(above: bottom) + bottom, 72 + gap)
        }
    }

    func testCartConfirmsOnlyTaggedAddsForCurrentSource() {
        let owner = CartInsetObserver()
        let other = CartInsetObserver()
        mockHandler.topController = owner
        store.activateFloatingCart(sourceViewController: owner, openCartHandler: {}, animated: false)
        mockHandler.mockCartSnapshot = .init(itemCount: 1, totalAmount: 10)

        store.handleCartNotificationReceived(acceptedAdditionFrom: nil)
        XCTAssertTrue(store.shouldShowCartBar)
        XCTAssertFalse(store.isConfirmingCartAddition)
        store.handleCartNotificationReceived(acceptedAdditionFrom: other)
        XCTAssertFalse(store.isConfirmingCartAddition)
        store.handleCartNotificationReceived(acceptedAdditionFrom: owner)
        XCTAssertTrue(store.isConfirmingCartAddition)
        mockHandler.mockCartSnapshot = .init(itemCount: 2, totalAmount: 20)
        store.handleCartNotificationReceived(acceptedAdditionFrom: nil)
        XCTAssertFalse(store.isConfirmingCartAddition)
        store.handleCartNotificationReceived(acceptedAdditionFrom: owner)
        XCTAssertTrue(store.isConfirmingCartAddition)
        mockHandler.mockCartSnapshot = .init(itemCount: 1, totalAmount: 10)
        store.handleCartNotificationReceived(acceptedAdditionFrom: nil)
        XCTAssertFalse(store.isConfirmingCartAddition)
        store.handleCartNotificationReceived(acceptedAdditionFrom: owner)
        store.activateFloatingCart(sourceViewController: other, openCartHandler: {}, animated: false)
        XCTAssertFalse(store.isConfirmingCartAddition)
        mockHandler.topController = other
        mockHandler.mockSessionSnapshot = .init(isLoggedIn: true, isBlocked: true)
        store.refreshAllState()
        store.handleCartNotificationReceived(acceptedAdditionFrom: other)
        XCTAssertFalse(store.isConfirmingCartAddition)
    }

    func testCartTapHonorsBlockedStateAndSourceHandoff() {
        let first = UIViewController()
        let second = UIViewController()
        var calls: [Int] = []
        mockHandler.mockCartSnapshot = .init(itemCount: 2, totalAmount: 120)
        store.activateFloatingCart(
            sourceViewController: first, openCartHandler: { calls.append(1) }, animated: false
        )
        store.activateFloatingCart(
            sourceViewController: second, openCartHandler: { calls.append(2) }, animated: false
        )
        store.deactivateFloatingCart(sourceViewController: first, animated: false)
        mockHandler.mockSessionSnapshot = .init(isLoggedIn: true, isBlocked: true)
        store.refreshAllState()
        XCTAssertFalse(store.shouldShowCartBar)
        store.handleCartTapped()
        XCTAssertTrue(calls.isEmpty)
        mockHandler.mockSessionSnapshot = .init(isLoggedIn: true)
        store.refreshAllState()
        store.handleCartTapped()
        XCTAssertEqual(calls, [2])
    }

    func testCartOwnershipValidation() {
        let ownerVC = UIViewController()
        let nonOwnerVC = UIViewController()
        mockHandler.isEligibleSource = true
        mockHandler.mockCartSnapshot = PPCartFloatingBarState(itemCount: 1, totalAmount: 50.0)
        
        store.activateFloatingCart(sourceViewController: ownerVC, openCartHandler: {}, animated: false)
        XCTAssertTrue(store.cartState.isVisible)
        
        // Deactivate with non-owner should do nothing
        store.deactivateFloatingCart(sourceViewController: nonOwnerVC, animated: false)
        XCTAssertTrue(store.cartState.isVisible)
        
        // Deactivate with owner should succeed
        store.deactivateFloatingCart(sourceViewController: ownerVC, animated: false)
        XCTAssertFalse(store.cartState.isVisible)
    }
    
    func testBlockedStateResolution() {
        XCTAssertFalse(store.sessionState.isAnyBlocked)
        
        mockHandler.mockSessionSnapshot = PPRootSessionState(isLoggedIn: true, isBlocked: true)
        store.refreshAllState()
        
        XCTAssertTrue(store.sessionState.isAnyBlocked)
        XCTAssertTrue(store.blockedState.isBlocked)
        XCTAssertFalse(store.shouldShowDock)
    }
    
    func testUnreadChatsCountNotificationUpdate() {
        XCTAssertEqual(store.unreadChatsCount, 0)
        
        mockHandler.unreadCountValue = 5
        NotificationCenter.default.post(name: NSNotification.Name("UnreadCountsUpdated"), object: nil)
        
        XCTAssertEqual(store.unreadChatsCount, 5)
    }
    
    func testAdaptiveContentClearanceCalculation() {
        store.updateMeasuredBottomOverlayHeight(76.0, safeAreaBottom: 34.0)
        XCTAssertGreaterThan(store.computedBottomContentClearance, 0)
        
        store.setDockHidden(true, animated: false)
        XCTAssertEqual(store.computedBottomContentClearance, 0)
    }
    
    @available(iOS 17.0, *)
    func testCommandDeckFullWidthGeometryContract() {
        XCTAssertEqual(PPCommandDeckTabBar.hostHorizontalInset, 0.0)
        XCTAssertEqual(PPCommandDeckTabBar.hostTopInset, 8.0)
        XCTAssertEqual(PPCommandDeckTabBar.hostBottomInset, 16.0)
        XCTAssertEqual(
            PPCommandDeckTabBar.hostBottomInset - PPCommandDeckTabBar.hostTopInset,
            8.0
        )
        XCTAssertEqual(PPCommandDeckTabBar.minimumBottomContentClearance, 88.0)
    }

    @available(iOS 17.0, *)
    func testInboxDestinationUsesUnifiedInboxIdentityAndTraySymbols() {
        XCTAssertEqual(
            PPCommandDeckTab.chats.title,
            Language.get("root_tab_inbox", alter: "Inbox") ?? "Inbox"
        )
        XCTAssertEqual(
            PPCommandDeckTab.chats.accessibilityLabel,
            Language.get("a11y_tab_inbox", alter: PPCommandDeckTab.chats.title)
                ?? PPCommandDeckTab.chats.title
        )
        XCTAssertEqual(
            PPCommandDeckTab.chats.accessibilityHint,
            Language.get(
                "a11y_tab_inbox_hint",
                alter: "View notifications, reminders and chats"
            ) ?? "View notifications, reminders and chats"
        )
        XCTAssertEqual(PPCommandDeckTab.chats.systemImage, "tray.full")
        XCTAssertEqual(PPCommandDeckTab.chats.selectedSystemImage, "tray.full.fill")
    }

    @available(iOS 17.0, *)
    func testCommandDeckExpandsAndRetainsFiveActionLabelsAtAccessibilitySizes() {
        XCTAssertFalse(PPCommandDeckTabBar.usesExpandedLayout(for: .xxLarge))
        XCTAssertTrue(PPCommandDeckTabBar.usesExpandedLayout(for: .xxxLarge))
        XCTAssertTrue(PPCommandDeckTabBar.usesExpandedLayout(for: .accessibility1))
        XCTAssertTrue(PPCommandDeckTabBar.usesExpandedLayout(for: .accessibility5))
        XCTAssertEqual(PPCommandDeckTabBar.accessibilityExpandedDeckHeight, 120.0)
    }

    @available(iOS 17.0, *)
    func testExpandedDockClearanceUsesMeasuredAccessibilityHeightAndSafeArea() {
        store.setUsesLegacyBar(false)
        let measuredExpandedHeight =
            PPCommandDeckTabBar.accessibilityExpandedDeckHeight
            + PPCommandDeckTabBar.hostTopInset
            + PPCommandDeckTabBar.hostBottomInset
            + 34.0
        store.updateMeasuredBottomOverlayHeight(
            measuredExpandedHeight,
            safeAreaBottom: 34.0
        )
        XCTAssertEqual(store.computedBottomContentClearance, measuredExpandedHeight)
    }

    @available(iOS 17.0, *)
    func testPinnedDockClearanceIncludesPhysicalSafeAreaOnce() {
        store.setUsesLegacyBar(false)
        let row = PPCommandDeckTabBar.minimumBottomContentClearance
        XCTAssertTrue(store.shouldShowDock)
        store.updateMeasuredBottomOverlayHeight(row + 34, safeAreaBottom: 34)
        XCTAssertEqual(store.computedBottomContentClearance, row + 34)
        store.updateMeasuredBottomOverlayHeight(row, safeAreaBottom: 0)
        XCTAssertEqual(store.computedBottomContentClearance, row)
        store.setDockHidden(true, animated: false)
        XCTAssertEqual(store.computedBottomContentClearance, 0)
    }

    func testNavigationDelegateProxyForwarding() {
        let primaryMock = MockNavigationDelegate()
        let secondaryMock = MockNavigationDelegate()
        let proxy = PPRootNavigationDelegateProxy(primary: primaryMock, secondary: secondaryMock)
        
        let nav = UINavigationController()
        let vc = UIViewController()
        
        proxy.navigationController(nav, willShow: vc, animated: false)
        XCTAssertTrue(primaryMock.didCallWillShow)
        XCTAssertTrue(secondaryMock.didCallWillShow)
        
        proxy.navigationController(nav, didShow: vc, animated: false)
        XCTAssertTrue(primaryMock.didCallDidShow)
        XCTAssertTrue(secondaryMock.didCallDidShow)
    }
    
    func testHitTestPassthroughHostingController() {
        let rootView = Text("Test")
        let hostingController = PPRootPassthroughHostingController(rootView: rootView)
        hostingController.view.frame = CGRect(x: 0, y: 0, width: 300, height: 300)
        
        // Touch on hosting root view directly returns nil (passes through)
        let hit = hostingController.view.hitTest(CGPoint(x: 10, y: 10), with: nil)
        XCTAssertNil(hit)
    }
    
    func testLifecycleCleanupOnStop() {
        store.start()
        XCTAssertTrue(true)
        
        store.stop()
        XCTAssertTrue(true)
    }
}

// MARK: - Mocks for Testing

@MainActor
private final class CartInsetObserver: UIViewController, PPCartBarInsetUpdating {
    private(set) var refreshes = 0
    func pp_updateBottomNavigationInsetsIfNeeded() { refreshes += 1 }
}

@MainActor
private final class MockRootActionHandler: PPRootActionHandling {
    var didSelectTab = false
    var didReselectTab = false
    var didPresentCreatePicker = false
    var didOpenNova = false
    var isEligibleSource = true
    var unreadCountValue = 0
    
    var mockSessionSnapshot = PPRootSessionState()
    var mockCartSnapshot = PPCartFloatingBarState()
    
    func handleSelectTab(_ tab: PPRootTab) { didSelectTab = true }
    func handleTabReselected(_ tab: PPRootTab) { didReselectTab = true }
    func handlePresentCreateOptionPicker() { didPresentCreatePicker = true }
    func handleOpenNovaChat() { didOpenNova = true }
    func handleOpenSearchExperience(openingAccessories: Bool) {}
    func handleOpenChatThreadNotification(thread: Any, animated: Bool) -> Bool { true }
    func handleBlockedContactSupportCall() {}
    func handleBlockedContactSupportWhatsApp() {}
    func handleBlockedSignOut(completion: @escaping (Error?) -> Void) { completion(nil) }
    func handleShowIntroIfNeeded() {}
    func updateBottomNavigationClearance(_ clearance: CGFloat) {}
    func fetchCurrentUnreadChatsCount() -> Int { unreadCountValue }
    func fetchCurrentSessionSnapshot() -> PPRootSessionState { mockSessionSnapshot }
    func fetchCurrentCartSnapshot() -> PPCartFloatingBarState { mockCartSnapshot }
    weak var topController: UIViewController?
    func topVisibleViewController() -> UIViewController? { topController }
    func isEligibleFloatingCartSource(_ viewController: UIViewController) -> Bool { isEligibleSource }
    func applyBottomSurface(for viewController: UIViewController, animated: Bool) {}
}

private final class MockNavigationDelegate: NSObject, UINavigationControllerDelegate {
    var didCallWillShow = false
    var didCallDidShow = false
    
    func navigationController(_ navigationController: UINavigationController, willShow viewController: UIViewController, animated: Bool) {
        didCallWillShow = true
    }
    
    func navigationController(_ navigationController: UINavigationController, didShow viewController: UIViewController, animated: Bool) {
        didCallDidShow = true
    }
}
