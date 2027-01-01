import UIKit

@objc(PPAuthPendingRoute)
public enum PPAuthPendingRoute: Int {
    case none = 0
    case notificationsInbox = 1
    case petProfiles = 2
    case petEditor = 3
    case cart = 4
    case orderHistory = 5
}

@objc(PPAuthGateCoordinator)
@objcMembers
public final class PPAuthGateCoordinator: NSObject {

    public static let shared = PPAuthGateCoordinator()

    public private(set) var pendingTabIndex: Int = NSNotFound
    public private(set) var pendingRoute: PPAuthPendingRoute = .none
    public private(set) var pendingPetProfile: PPPetProfile?
    private var isPresentingAuth: Bool = false

    private override init() {
        super.init()
    }

    public func clearPendingDestination() {
        pendingTabIndex = NSNotFound
        pendingRoute = .none
        pendingPetProfile = nil
    }

    @objc(requireAuthForTabIndex:from:)
    public func requireAuth(forTabIndex tabIndex: Int, from presenter: UIViewController?) -> Bool {
        if UserManager.shared().isUserLoggedIn() {
            return true
        }
        pendingTabIndex = tabIndex
        pendingRoute = .none
        pendingPetProfile = nil
        presentAuthSheet(from: presenter)
        return false
    }

    @objc(requireAuthForRoute:petProfile:from:)
    public func requireAuth(
        forRoute route: PPAuthPendingRoute,
        petProfile: PPPetProfile?,
        from presenter: UIViewController?
    ) -> Bool {
        if UserManager.shared().isUserLoggedIn() {
            return true
        }
        pendingTabIndex = NSNotFound
        pendingRoute = route
        pendingPetProfile = petProfile
        presentAuthSheet(from: presenter)
        return false
    }

    @objc(consumePendingDestinationOn:)
    public func consumePendingDestination(on rootTabBar: PPRootTabBarController) {
        guard UserManager.shared().isUserLoggedIn() else {
            return
        }
        let targetTab = pendingTabIndex
        let targetRoute = pendingRoute
        let targetPet = pendingPetProfile
        guard targetTab != NSNotFound || targetRoute != .none else {
            return
        }

        clearPendingDestination()

        DispatchQueue.main.async {
            if targetTab != NSNotFound {
                rootTabBar.pp_executePendingAuthTabIndex(targetTab)
            } else if targetRoute != .none {
                rootTabBar.pp_executePendingAuthRoute(targetRoute.rawValue, petProfile: targetPet)
            }
        }
    }

    private func presentAuthSheet(from presenter: UIViewController?) {
        guard !isPresentingAuth else { return }
        guard let host = resolvePresenter(presenter) else {
            clearPendingDestination()
            return
        }

        isPresentingAuth = true
        let countryCode = PPUserSigningManager.shared().defaultCountryCode

        PPUserSigningManager.presentSignIn(
            from: host,
            withCountryCode: countryCode,
            presentationStyle: .sheet,
            autoDismissOnSuccess: true,
            success: { [weak self] _ in
                guard let self else { return }
                self.isPresentingAuth = false
                DispatchQueue.main.async {
                    PPRootTabBarController.pp_reloadAppUIAfterSignIn()
                }
            },
            failure: { [weak self] _ in
                guard let self else { return }
                self.isPresentingAuth = false
                self.clearPendingDestination()
            },
            cancelled: { [weak self] in
                guard let self else { return }
                self.isPresentingAuth = false
                self.clearPendingDestination()
            }
        )
    }

    private func resolvePresenter(_ presenter: UIViewController?) -> UIViewController? {
        var current = presenter ?? activeRootViewController()
        while let presented = current?.presentedViewController, !presented.isBeingDismissed {
            current = presented
        }
        return current
    }

    private func activeRootViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
        let activeScene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        let keyWindow = activeScene?.windows.first { $0.isKeyWindow } ?? activeScene?.windows.first
        return keyWindow?.rootViewController
    }
}
