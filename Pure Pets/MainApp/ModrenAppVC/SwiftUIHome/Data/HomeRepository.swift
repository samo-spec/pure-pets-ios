import CoreLocation
import FirebaseAuth
import Foundation
import Network

private enum HomeRepositoryError: LocalizedError {
    case marketplaceCategoryRequired

    var errorDescription: String? {
        switch self {
        case .marketplaceCategoryRequired:
            return "A selected main category is required for this count."
        }
    }
}

enum HomeRepositoryEvent {
    case mainKinds([NSObject])
    case promotions([NSObject], ownerUID: String?)
    case accessories([PetAccessory])
    case food([PetAccessory])
    case medicines([PetAccessory])
    case advertisements([PetAd])
    case nearbyAdvertisements([PetAd], showingRecentFallback: Bool)
    case services([ServiceModel])
    case petProfiles([NSObject], ownerUID: String?)
    case petReminders([NSObject], ownerUID: String?)
    case orders([NSObject], ownerUID: String?)
    case homeConfig(
        sections: [[AnyHashable: Any]],
        titleViewMode: String,
        premiumCareVisible: Bool,
        novaFloatingVisible: Bool,
        backgroundGlowsFaded: Bool,
        pureLensVisible: Bool,
        useLivingCompanion: Bool,
        fromCache: Bool
    )
    case location(
        state: PPHomeBridgeLocationState,
        areaName: String,
        coordinate: CLLocationCoordinate2D?,
        manual: Bool
    )
    case connectivity(HomeConnectivityState)
    case failure(sourceRawValue: Int, error: Error)

    // A callback may outlive its account in either the async drain or the scroll buffer.
    func belongs(to currentUID: String?) -> Bool {
        switch self {
        case let .promotions(_, owner), let .orders(_, owner),
             let .petProfiles(_, owner), let .petReminders(_, owner):
            return owner == currentUID
        default:
            return true
        }
    }
}

@MainActor
final class HomeRepository {
    var onEvents: (([HomeRepositoryEvent]) -> Void)?
    var onRefreshAccepted: (() -> Void)?
    private var queuedBridgeEvents: [HomeRepositoryEvent] = []

    private let bridge: PPHomeDataBridge
    private var pathMonitor: NWPathMonitor?
    private let pathQueue = DispatchQueue(
        label: "com.purepets.home.network-path",
        qos: .utility
    )
    private var isStarted = false

    init(
        bridge: PPHomeDataBridge = PPHomeDataBridge(),
        pathMonitor: NWPathMonitor = NWPathMonitor()
    ) {
        self.bridge = bridge
        self.pathMonitor = pathMonitor
        bindBridge()
    }

    isolated deinit {
        pathMonitor?.cancel()
        bridge.stop()
    }

    func updatePromotionContext(petType: String) {
        bridge.updatePromotionContext(petType: petType)
    }

    func refreshPromotions() {
        bridge.refreshPromotions()
    }

    func start() {
        guard !isStarted else { return }
        isStarted = true

        let monitor = pathMonitor ?? NWPathMonitor()
        pathMonitor = monitor
        monitor.pathUpdateHandler = { [weak self, weak monitor] path in
            DispatchQueue.main.async { [weak self, weak monitor] in
                guard let self, self.isStarted, let monitor, self.pathMonitor === monitor else { return }
                self.onEvents?([
                    .connectivity(path.status == .satisfied ? .online : .offline)
                ])
            }
        }
        monitor.start(queue: pathQueue)
        bridge.start()
    }

    @discardableResult
    func refresh() -> Bool {
        bridge.refresh()
    }

    func stop() {
        guard isStarted else { return }
        isStarted = false
        queuedBridgeEvents.removeAll()
        pathMonitor?.cancel()
        pathMonitor = nil
        bridge.stop()
    }

    func setManualLocation(
        latitude: CLLocationDegrees,
        longitude: CLLocationDegrees,
        title: String
    ) {
        bridge.setManualLocationLatitude(
            latitude,
            longitude: longitude,
            title: title
        )
    }

    func useAutomaticLocation() {
        bridge.useAutomaticLocation()
    }

    func requestLocationAuthorization() {
        bridge.requestLocationAuthorization()
    }

    func resolveAccessories(
        ids: [String],
        completion: @escaping ([PetAccessory]) -> Void
    ) {
        bridge.fetchAccessories(ids: ids, completion: completion)
    }

    enum ScopedItems {
        case inventory([PetAccessory])
        case advertisements([PetAd])
        case services([ServiceModel])
    }

    func loadShelf(source: PPHomeBridgeSource, categoryID: Int,
                   completion: @escaping (Result<ScopedItems, Error>) -> Void) {
        if source == .advertisements {
            bridge.fetchPublicAds(categoryID: categoryID) { items, error in
                if let error { completion(.failure(error)) }
                else { completion(.success(.advertisements(items))) }
            }
        } else if source == .services {
            bridge.fetchPublicServices(categoryID: categoryID) { items, error in
                if let error { completion(.failure(error)) }
                else { completion(.success(.services(items))) }
            }
        } else {
            bridge.fetchInventory(categoryID: categoryID, source: source) { items, error in
                if let error { completion(.failure(error)) }
                else { completion(.success(.inventory(items))) }
            }
        }
    }

    func retry(source: PPHomeBridgeSource) {
        bridge.retry(source: source)
    }

    func loadMarketplaceSignal(
        _ kind: HomeMarketplaceSignalKind,
        mainCategoryID: Int?,
        completion: @escaping (Result<Int, Error>) -> Void
    ) {
        guard let mainCategoryID, mainCategoryID > 0 else {
            completion(.failure(HomeRepositoryError.marketplaceCategoryRequired))
            return
        }
        let finish: (Int, Error?) -> Void = { count, error in
            if let error {
                completion(.failure(error))
            } else {
                completion(.success(max(0, count)))
            }
        }

        switch kind {
        case .marketplace:
            bridge.fetchMarketplaceItemCount(
                mainCategoryID: mainCategoryID,
                completion: finish
            )
        case .services:
            bridge.fetchServiceCount(
                mainCategoryID: mainCategoryID,
                completion: finish
            )
        case .advertisements:
            bridge.fetchAdvertisementCount(
                mainCategoryID: mainCategoryID,
                completion: finish
            )
        case .veterinarians:
            bridge.fetchVeterinarianCount(
                mainCategoryID: mainCategoryID,
                completion: finish
            )
        }
    }

    private func bindBridge() {
        bridge.refreshDidBegin = { [weak self] in
            self?.onRefreshAccepted?()
        }
        bridge.mainKindsDidChange = { [weak self] models in
            self?.forward(.mainKinds(models))
        }
        bridge.promotionsDidChange = { [weak self] models in
            self?.forward(.promotions(models, ownerUID: Auth.auth().currentUser?.uid))
        }
        bridge.accessoriesDidChange = { [weak self] models in
            self?.forward(.accessories(models))
        }
        bridge.foodDidChange = { [weak self] models in
            self?.forward(.food(models))
        }
        bridge.medicinesDidChange = { [weak self] models in
            self?.forward(.medicines(models))
        }
        bridge.advertisementsDidChange = { [weak self] models in
            self?.forward(.advertisements(models))
        }
        bridge.nearbyAdvertisementsDidChange = { [weak self] models, fallback in
            self?.forward(
                .nearbyAdvertisements(models, showingRecentFallback: fallback)
            )
        }
        bridge.servicesDidChange = { [weak self] models in
            self?.forward(.services(models))
        }
        bridge.petProfilesDidChange = { [weak self] models in
            self?.forward(.petProfiles(models, ownerUID: Auth.auth().currentUser?.uid))
        }
        bridge.petRemindersDidChange = { [weak self] models in
            self?.forward(.petReminders(models, ownerUID: Auth.auth().currentUser?.uid))
        }
        bridge.ordersDidChange = { [weak self] models in
            self?.forward(.orders(models, ownerUID: Auth.auth().currentUser?.uid))
        }
        bridge.homeConfigDidChange = {
            [weak self] sections,
            titleViewMode,
            premiumCareVisible,
            novaFloatingVisible,
            backgroundGlowsFaded,
            pureLensVisible,
            useLivingCompanion,
            fromCache in
            self?.forward(
                .homeConfig(
                    sections: sections,
                    titleViewMode: titleViewMode,
                    premiumCareVisible: premiumCareVisible,
                    novaFloatingVisible: novaFloatingVisible,
                    backgroundGlowsFaded: backgroundGlowsFaded,
                    pureLensVisible: pureLensVisible,
                    useLivingCompanion: useLivingCompanion,
                    fromCache: fromCache
                )
            )
        }
        bridge.locationDidChange = {
            [weak self] state,
            areaName,
            coordinate,
            hasCoordinate,
            manual in
            self?.forward(
                .location(
                    state: state,
                    areaName: areaName,
                    coordinate: hasCoordinate ? coordinate : nil,
                    manual: manual
                )
            )
        }
        bridge.sourceDidFail = { [weak self] source, error in
            self?.forward(
                .failure(sourceRawValue: source.rawValue, error: error)
            )
        }
    }

    // Bridge callbacks already arrive on main. Preserve their order and the
    // existing asynchronous delivery boundary with one drain per burst.
    private func forward(_ event: HomeRepositoryEvent) {
        guard isStarted else { return }
        queuedBridgeEvents.append(event)
        guard queuedBridgeEvents.count == 1 else { return }
        DispatchQueue.main.async { [weak self] in
            self?.drainPendingEvents()
        }
    }

    func drainPendingEvents() {
        guard isStarted, !queuedBridgeEvents.isEmpty else { return }
        let events = queuedBridgeEvents
        queuedBridgeEvents = []
        onEvents?(events)
    }
}
