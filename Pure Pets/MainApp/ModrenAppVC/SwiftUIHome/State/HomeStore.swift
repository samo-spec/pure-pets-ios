import Foundation
import FirebaseAuth
import os
import SwiftUI
import UIKit

/// Stable raw values from the legacy `PPHomeSection` contract. Swift imports
/// that Objective-C enum differently across toolchains, while HomeConfig
/// persists these exact numeric identifiers.
enum HomeLegacySectionID: Int, CaseIterable {
    case hero = 0
    case quickActions = 1
    case currentOrders = 2
    case carousel = 4
    case mainKinds = 5
    case suggestions = 6
    case accessories = 7
    case petProfile = 8
    case premiumCare = 9
    case lastFood = 10
    case nearbyServices = 11
    case adsNearby = 12
    case adopt = 13
    case buyAgain = 14
    case premiumSearch = 15
    case providerCategoryNav = 16
    case marketplaceHero = 17
    case suggestionAds = 18
    case suggestionAccessories = 19
    case pureLens = 20
    case medicines = 21
    case community = 22
}

/// Companion section identifier for suggested services separated from "From the marketplace" (suggestions 6).
/// Keeps rawConfigSectionID == 6 for config binding while ensuring a unique Identifiable ID for SwiftUI rendering.
let HomeSuggestedServicesCompanionSectionID: Int = 601

private enum HomeHeroPresentationMode {
    static let marketplaceHeroID = "home-marketplace-hero"
}

private enum HomeMarketplaceFeedKind {
    case recommendations
    case advertisements
    case accessorySuggestions
    case accessories
    case food
    case medicines
    case nearbyAdvertisements
    case services
}

private enum HomeMarketplaceAudience {
    case pet
    case category(String)
    case general
}

private struct HomeSectionCopy {
    let title: String
    let subtitle: String
}

// MARK: - Context hero selection policy
enum HomeContextHeroPaging {
    static func index(current: Int, pageIDs: [String], marketplaceID: String, focusMarketplace: Bool) -> Int {
        if focusMarketplace, let destination = pageIDs.firstIndex(of: marketplaceID) {
            return destination
        }
        return pageIDs.isEmpty ? 0 : min(max(current, 0), pageIDs.count - 1)
    }
}
// MARK: - End context hero selection policy

// MARK: - Promotion carousel paging policy
enum HomePromotionPaging {
    static func next(index: Int, direction: Int, count: Int) -> Int {
        guard count > 1 else { return 0 }
        let current = min(max(index, 0), count - 1)
        if direction > 0 { return current == count - 1 ? 0 : current + 1 }
        if direction < 0 { return current == 0 ? count - 1 : current - 1 }
        return current
    }

    static func direction(from current: Int, to target: Int, count: Int) -> Int {
        guard count > 1, (0..<count).contains(current),
              (0..<count).contains(target), current != target else { return 0 }
        let forward = target >= current ? target - current : count - (current - target)
        return forward <= count - forward ? 1 : -1
    }

    static func reconciledIndex(previousIDs: [String], newIDs: [String], selectedIndex: Int) -> Int {
        guard !newIDs.isEmpty else { return 0 }
        if previousIDs.indices.contains(selectedIndex),
           let preserved = newIDs.firstIndex(of: previousIDs[selectedIndex]) {
            return preserved
        }
        return min(max(selectedIndex, 0), newIDs.count - 1)
    }

    // Evaluate displacement symmetrically; a short flick must agree with
    // its final velocity. A vertical drag or canceled reversal never pages.
    static func swipeDirection(dx: Double, dy: Double, vx: Double, vy: Double, isRTL: Bool) -> Int {
        guard dx.isFinite, dy.isFinite, vx.isFinite, vy.isFinite,
              abs(dx) > abs(dy) * 1.2 else { return 0 }
        let deliberate = abs(dx) >= 30
        let flick = abs(dx) >= 16 && abs(vx) >= 420 &&
            abs(vx) > abs(vy) * 1.2 && (dx > 0) == (vx > 0)
        guard deliberate || flick else { return 0 }
        let physical = dx < 0 ? 1 : -1
        return isRTL ? -physical : physical
    }

    static func physicalSign(direction: Int, isRTL: Bool) -> Int {
        let sign = direction > 0 ? 1 : direction < 0 ? -1 : 0
        return isRTL ? -sign : sign
    }
}
// MARK: - End promotion carousel paging policy

/// An independently observed page cursor: timer ticks do not publish a new feed.
@MainActor
final class HomeCarouselSelection: ObservableObject {
    @Published private(set) var index = 0
    // Set before publishing the index so one cursor update owns the transition.
    private(set) var direction = 0

    func select(_ index: Int, direction: Int = 0) {
        self.direction = direction
        guard self.index != index else { return }
        self.index = index
    }

    func clamp(toCount count: Int) {
        select(count > 0 ? min(max(index, 0), count - 1) : 0)
    }
}

@MainActor
final class HomeStore: ObservableObject {
    // Publish a completed presentation snapshot, not every field mutation.
    @Published private(set) var committedState: HomeViewState {
        didSet { cachedPresentationPlan = nil }
    }
    private var cachedPresentationPlan: PPHomePresentationPlan?
    private var stagedState: HomeViewState?

    /// The plan depends on the committed snapshot, not scroll phase or the
    /// independently observed carousel cursor. Resolve once per snapshot.
    var presentationPlan: PPHomePresentationPlan {
        if let stagedState {
            return PPHomePresentationResolver.plan(for: stagedState)
        }
        if let cachedPresentationPlan { return cachedPresentationPlan }
        let plan = PPHomePresentationResolver.plan(for: committedState)
        cachedPresentationPlan = plan
        return plan
    }
    private(set) var state: HomeViewState {
        get {
            var snapshot = stagedState ?? committedState
            snapshot.selectedHeroIndex = heroSelection.index
            return snapshot
        }
        set {
            if stagedState != nil { stagedState = newValue }
            else { committedState = newValue }
        }
    }

    private func withStateBatch(_ work: () -> Void) {
        guard stagedState == nil else { work(); return }
        stagedState = committedState
        work()
        if let finalState = stagedState {
            stagedState = nil
            committedState = finalState
        }
    }
    @Published private(set) var scrollToTopGeneration = 0
    private var sectionDataRevisions: [Int: Int] { state.sectionDataRevisions }
    let heroSelection = HomeCarouselSelection()
    let promotionSelection = HomeCarouselSelection()
    var promotionIndex: Int { promotionSelection.index }

    let router: HomeRouter
    let notificationBadge = HomeNotificationBadgeStore()

    // Browsing position is local to this Home and deliberately unpublished.
    // A horizontal swipe must not invalidate the vertical feed.
    private struct ShelfContext: Equatable {
        let account: String
        let category: Int?
        let pet: String?
        let rtl: Bool
    }
    private var shelfContext: ShelfContext?
    private(set) var shelfGeneration: UInt = 0
    private(set) var shelfPositions: [Int: String] = [:]
    private var thumbnailTasks: [String: AppRemoteImageTask] = [:]
    private var thumbnailRequests = Set<String>()

    private struct CardViewModelCacheKey: Hashable {
        let objectID: ObjectIdentifier
        let contextRaw: Int
        let languageCode: String
        let isLoggedIn: Bool
    }

    private struct ProductFactsCacheKey: Hashable {
        let objectID: ObjectIdentifier
        let categoryID: Int?
        let categoryName: String?
        let categoryTitle: String?
        let languageCode: String
    }

    private var cardViewModelCache: [CardViewModelCacheKey: PPUniversalCellViewModel] = [:]
    private var productFactsCache: [ProductFactsCacheKey: HomeProductFacts?] = [:]
    private var relativeDateFormatters: [String: RelativeDateTimeFormatter] = [:]

    private let repository: HomeRepository
    private var mainKinds: [NSObject] = []
    private var promotions: [NSObject] = []
    private var accessories: [PetAccessory] = []
    private var food: [PetAccessory] = []
    private var medicines: [PetAccessory] = []
    private var advertisements: [PetAd] = []
    private var nearbyAdvertisements: [PetAd] = []
    private var services: [ServiceModel] = []
    private var petProfiles: [NSObject] = []
    private var petReminders: [NSObject] = []
    private var recentOrders: [NSObject] = []
    private var buyAgainAccessories: [PetAccessory] = []
    private var companionOrderOwnerUID: String?
    private static let categoryShelfSources: [PPHomeBridgeSource] = [.accessories, .food, .advertisements, .services]
    private var scopedShelves = HomeScopedShelfCache<HomeRepository.ScopedItems>()
    private var waitingForScopedRefresh = Set<Int>()
    private var marketplaceSignalRequestGenerations:
        [HomeMarketplaceSignalKind: Int] = [:]
    private var showingRecentNearbyFallback = false

    /// App launch session seed to ensure fresh product rotation across app relaunches
    private static let sessionLaunchSeed: Int = Int(Date().timeIntervalSince1970) ^ Int.random(in: 1...100_000)

    /// Per-category visit counter so that switching categories provides fresh product rotation
    private var categoryVisitCounters: [Int: Int] = [:]

    private var loadedSources = Set<Int>()
    private var sourceErrors: [Int: String] = [:]
    private var observers: [NSObjectProtocol] = []
    private var heroRotationTask: Task<Void, Never>?
    private var promotionRotationTask: Task<Void, Never>?
    private var categoryHeroFocusActive = false
    private var heroPauseGeneration = 0
    private var promotionPauseGeneration = 0
    private var promotionRotationGeneration = 0
    private var initialMainKindID: Int?
    private var orderResolutionGeneration = 0
    private var resolvingOrder: (owner: String, ids: [String])?
    private var started = false
    private static let visibilityRefreshInterval: TimeInterval = 60
    private var lastAcceptedRefresh: TimeInterval?
    private var pendingPublicEvents: [HomeRepositoryEvent] = []
    private var pendingPublicFlush: DispatchWorkItem?
    // Public snapshots and scoped shelf completions wait for the first idle
    // boundary. Never rebuild the Home presentation in the middle of a fling;
    // urgent/private events retain their immediate delivery path.
    private var pendingScopedSources = Set<HomeScopeKey>()
    private var hasPendingPublicWork: Bool {
        !pendingPublicEvents.isEmpty || !pendingScopedSources.isEmpty
    }
    private var shouldDeferPublicScrollBatch: Bool {
        guard verticalScrollActive, !refreshCompletionPending else { return false }
        switch state.phase {
        case .loaded, .partial: return true
        default: return false
        }
    }

    private var visible = false
    private var sceneActive = true
    private var verticalScrollActive = false
    private var heroInteractionActive = false
    private var promotionInteractionActive = false
    private var promotionStageVisible = false
    private var voiceOverRunning = UIAccessibility.isVoiceOverRunning
    private var switchControlRunning = UIAccessibility.isSwitchControlRunning
    private var reduceMotion = UIAccessibility.isReduceMotionEnabled
    private var hasPublishedLoadedState = false
    private var refreshRequestGeneration = 0
    private var refreshCompletionPending = false
    private var refreshPendingSources = Set<Int>()
    private var refreshUpdatedSectionIDs = Set<Int>()
    private var refreshTimeoutTask: Task<Void, Never>?
    private var refreshSignpostID: OSSignpostID?
    private var pendingCategoryNavigationWorkItem: DispatchWorkItem?

    private static let selectedMainKindKey = "PPHome.lastSelectedMainKindID.v1"
    private static let selectedPetKey = "pp.home.selectedPetID.v2"

    /// Content re-composition after a pet switch: a calm, non-bouncing settle.
    /// Springy motion would make inserted care rows overshoot while the reader
    /// is still scanning the newly scoped page.
    private static let petContextSwitchAnimation: Animation = .smooth(
        duration: 0.28
    )
    private static let refreshLog = OSLog(
        subsystem: "com.purepets.ios",
        category: "HomeReload"
    )
    private static let trackedRefreshSources: Set<Int> = [
        PPHomeBridgeSource.mainKinds.rawValue,
        PPHomeBridgeSource.promotions.rawValue,
        PPHomeBridgeSource.accessories.rawValue,
        PPHomeBridgeSource.food.rawValue,
        PPHomeBridgeSource.medicines.rawValue,
        PPHomeBridgeSource.advertisements.rawValue,
        PPHomeBridgeSource.nearbyAdvertisements.rawValue,
        PPHomeBridgeSource.services.rawValue,
        PPHomeBridgeSource.petProfiles.rawValue,
        PPHomeBridgeSource.petReminders.rawValue,
    ]

    init(
        owner: PPHomeViewController,
        repository: HomeRepository? = nil
    ) {
        let resolvedRepository = repository ?? HomeRepository()
        self.router = HomeRouter(owner: owner)
        self.repository = resolvedRepository

        var initial = HomeViewState.initial
        initial.languageCode = Language.currentLanguageCode() ?? "ar"
        initial.isRightToLeft = Language.isRTL()
        initial.cartCount = PPHomeDataBridge.currentCartItemCount()
        initial.isUserLoggedIn = UserManager.shared().isUserLoggedIn()
        initial.bottomContentClearance = router.bottomContentClearance()
        self.committedState = initial

        resolvedRepository.onRefreshAccepted = { [weak self] in
            // Includes notification-driven refreshes initiated inside the bridge.
            self?.lastAcceptedRefresh = ProcessInfo.processInfo.systemUptime
            self?.invalidateSettledShelves()
        }
        resolvedRepository.onEvents = { [weak self] events in
            self?.handleBridgeEvents(events)
        }
        installObservers()
        rebuildState()
    }

    deinit {
        heroRotationTask?.cancel()
        promotionRotationTask?.cancel()
        refreshTimeoutTask?.cancel()
        pendingPublicFlush?.cancel()
        pendingCategoryNavigationWorkItem?.cancel()
        thumbnailTasks.values.forEach { $0.cancel() }
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    func setInitialMainKindID(_ identifier: Int) {
        guard identifier > 0 else { return }
        initialMainKindID = identifier
        rebuildState()
    }

    func start() {
        guard !started else { return }
        started = true
        state.phase = state.config.cameFromCache ? .warmLoading : .coldLoading
        syncPromotionContext()
        repository.start()
        restartHeroRotation()
        restartPromotionRotation()
    }

    func setVisible(_ value: Bool) {
        guard visible != value else { return }
        heroPauseGeneration += 1
        promotionPauseGeneration += 1
        heroInteractionActive = false
        promotionInteractionActive = false
        if !value {
            pendingCategoryNavigationWorkItem?.cancel()
            pendingCategoryNavigationWorkItem = nil
        }
        visible = value
        notificationBadge.setActive(visible && sceneActive)
        if !value {
            cancelThumbnailWarmup()
            verticalScrollActive = false
            flushPublicEvents()
        }
        if value {
            state.bottomContentClearance = router.bottomContentClearance()
            syncPromotionContext()
            refreshOnVisibilityIfNeeded()
            broadcastActiveAccentColorIfNeeded()
        }
        restartHeroRotation()
        restartPromotionRotation()
    }

    func setSceneActive(_ active: Bool) {
        guard sceneActive != active else { return }
        sceneActive = active
        notificationBadge.setActive(visible && sceneActive)
        if !active {
            cancelThumbnailWarmup()
            verticalScrollActive = false
            flushPublicEvents()
        }
        if active && visible {
            syncPromotionContext()
            refreshOnVisibilityIfNeeded()
        }
        restartHeroRotation()
        restartPromotionRotation()
    }

    private func refreshOnVisibilityIfNeeded() {
        guard !refreshCompletionPending else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if let lastAcceptedRefresh, now - lastAcceptedRefresh < Self.visibilityRefreshInterval { return }
        repository.refresh()
    }

    func setReduceMotion(_ enabled: Bool) {
        guard reduceMotion != enabled else { return }
        reduceMotion = enabled
        restartHeroRotation()
        restartPromotionRotation()
    }

    func setVoiceOverRunning(_ enabled: Bool) {
        guard voiceOverRunning != enabled else { return }
        voiceOverRunning = enabled
        restartHeroRotation()
        restartPromotionRotation()
    }

    func setSwitchControlRunning(_ enabled: Bool) {
        guard switchControlRunning != enabled else { return }
        switchControlRunning = enabled
        restartHeroRotation()
        restartPromotionRotation()
    }

    func setVerticalScrollActive(_ active: Bool) {
        guard verticalScrollActive != active else { return }
        verticalScrollActive = active
        if !active { flushPublicEvents() }
        else if shouldDeferPublicScrollBatch, hasPendingPublicWork {
            pendingPublicFlush?.cancel()
            pendingPublicFlush = nil
            schedulePublicEventFlush()
        }
        restartHeroRotation()
        restartPromotionRotation()
    }

    func setHeroInteractionActive(_ active: Bool) {
        guard heroInteractionActive != active else { return }
        heroPauseGeneration += 1
        heroInteractionActive = active
        restartHeroRotation()
    }

    private(set) var promotionUserPaused = false
    private var promotionLookupActive = false
    private var promotionAccessibilitySize = false

    func setPromotionAccessibilitySize(_ active: Bool) {
        guard active != promotionAccessibilitySize else { return }
        promotionAccessibilitySize = active
        restartPromotionRotation()
    }

    func recordVisibleCampaign(_ page: HomeHeroPage) {
        guard visible, sceneActive, promotionStageVisible, !promotionInteractionActive, !promotionLookupActive,
              UIApplication.shared.applicationState == .active,
              state.promotionPages.indices.contains(promotionIndex),
              state.promotionPages[promotionIndex].campaignIdentity == page.campaignIdentity,
              case let .openPromotion(card, _) = page.action,
              page.campaignEnd.map({ $0 > Date() }) ?? true else { return }
        PPHomeDataBridge.recordPromotionExposure(for: card, visibleMilliseconds: 1000)
    }

    func setPromotionPaused(_ paused: Bool) {
        guard promotionUserPaused != paused else { return }
        promotionUserPaused = paused
        restartPromotionRotation()
    }

    func setPromotionStageVisible(_ active: Bool) {
        guard promotionStageVisible != active else { return }
        promotionStageVisible = active
        if !active {
            promotionPauseGeneration += 1
            promotionInteractionActive = false
        }
        restartPromotionRotation()
    }

    func setPromotionInteractionActive(_ active: Bool) {
        guard promotionInteractionActive != active else { return }
        promotionPauseGeneration += 1
        promotionInteractionActive = active
        restartPromotionRotation()
    }

    func refresh() async {
        guard !refreshCompletionPending,
              let generation = beginTrackedRefresh()
        else {
            return
        }

        repository.refreshPromotions()
        while refreshCompletionPending,
              generation == refreshRequestGeneration,
              !Task.isCancelled {
            try? await Task<Never, Never>.sleep(nanoseconds: 100_000_000)
        }
    }

    func retryPromotions() {
        guard started, state.showsPromotionRecovery, state.promotionRecovery == .failed else { return }
        state.promotionRecovery = .retrying
        repository.refreshPromotions()
    }

    func retryAll() {
        guard !refreshCompletionPending else { return }
        let previousErrors = sourceErrors
        sourceErrors.removeAll()
        rebuildState()
        guard beginTrackedRefresh() != nil else {
            sourceErrors = previousErrors
            rebuildState()
            return
        }
    }

    func retry(section: HomeSectionID) {
        for source in sourceIDs(for: section) {
            guard let sourceType = PPHomeBridgeSource(rawValue: source) else { continue }
            if let id = state.selectedMainKindID, Self.categoryShelfSources.contains(sourceType) {
                let key = HomeScopeKey(categoryID: id, source: source)
                if scopedShelves[key].failure != nil { scopedShelves.invalidate(key) }
            } else {
                guard sourceErrors.removeValue(forKey: source) != nil else { continue }
                loadedSources.remove(source)
                repository.retry(source: sourceType)
            }
        }
        rebuildState()
    }

    /// Fetches a fresh, uncapped public total for one ledger signal. Each signal
    /// owns its request generation so simultaneous reads do not cancel
    /// one another, while late replies from an earlier category are ignored.
    func loadMarketplaceSignal(_ kind: HomeMarketplaceSignalKind) {
        guard let categoryID = state.selectedMainKindID, categoryID > 0 else {
            synchronizeMarketplaceSignals(to: nil)
            state.marketplaceSignals.set(.failed, for: kind)
            return
        }
        synchronizeMarketplaceSignals(to: categoryID)

        if case .loading = state.marketplaceSignals.value(for: kind) {
            return
        }

        let generation = marketplaceSignalRequestGenerations[kind, default: 0] + 1
        marketplaceSignalRequestGenerations[kind] = generation
        state.marketplaceSignals.set(.loading, for: kind)

        repository.loadMarketplaceSignal(
            kind,
            mainCategoryID: categoryID
        ) { [weak self] result in
            guard let self,
                  self.marketplaceSignalRequestGenerations[kind] == generation,
                  self.state.selectedMainKindID == categoryID,
                  self.state.marketplaceSignals.categoryID == categoryID
            else {
                return
            }

            switch result {
            case let .success(count):
                self.state.marketplaceSignals.set(.available(count), for: kind)
            case .failure:
                self.state.marketplaceSignals.set(.failed, for: kind)
            }
        }
    }

    func handleReselection() {
        scrollToTopGeneration += 1
        guard !refreshCompletionPending else { return }
        repository.refresh()
    }

    func sectionDataRevision(for rawSectionID: Int) -> Int {
        sectionDataRevisions[rawSectionID, default: 0]
    }

    func selectHero(index: Int) {
        guard state.heroPages.indices.contains(index) else { return }
        categoryHeroFocusActive = false
        let direction = HomePromotionPaging.direction(
            from: heroSelection.index, to: index, count: state.heroPages.count
        )
        heroSelection.select(index, direction: direction)
        restartHeroRotation()
    }

    func advanceHero(direction: Int = 1) {
        guard state.heroPages.count > 1 else { return }
        categoryHeroFocusActive = false
        let next = HomePromotionPaging.next(
            index: heroSelection.index, direction: direction, count: state.heroPages.count
        )
        guard next != heroSelection.index else { return }
        heroSelection.select(next, direction: direction > 0 ? 1 : -1)
    }

    func selectPromotion(index: Int) {
        guard state.promotionPages.indices.contains(index),
              promotionIndex != index
        else {
            return
        }
        let direction = HomePromotionPaging.direction(
            from: promotionIndex, to: index, count: state.promotionPages.count
        )
        promotionSelection.select(index, direction: direction)
        restartPromotionRotation()
    }

    func advancePromotion(direction: Int = 1) {
        guard state.promotionPages.count > 1,
              state.promotionPages.indices.contains(promotionIndex) else { return }
        if !state.promotionPages[promotionIndex].campaignLoops,
           !state.promotionPages.indices.contains(promotionIndex + (direction < 0 ? -1 : 1)) { return }
        let next = HomePromotionPaging.next(
            index: promotionIndex, direction: direction, count: state.promotionPages.count
        )
        guard next != promotionIndex else { return }
        promotionSelection.select(next, direction: direction > 0 ? 1 : -1)
        restartPromotionRotation()
    }

    func performSelectedHeroAction() {
        guard state.heroPages.indices.contains(state.selectedHeroIndex) else {
            return
        }
        performHeroAction(state.heroPages[state.selectedHeroIndex])
    }

    func performSelectedHeroSecondaryAction() {
        guard state.heroPages.indices.contains(state.selectedHeroIndex) else {
            return
        }
        performHeroSecondaryAction(state.heroPages[state.selectedHeroIndex])
    }

    func performHeroAction(_ page: HomeHeroPage) {
        if page.kind == .pet || page.kind == .reminder || page.kind == .petOnboarding {
            guard UserManager.shared().isUserLoggedIn() else {
                router.openPetProfiles()
                return
            }
            // An action from an old render must not open a former account's pet.
            guard state.heroPages.contains(where: { $0.id == page.id }) else { return }
        }
        if case .promotion = page.kind {
            guard state.promotionPages.indices.contains(promotionIndex),
                  state.promotionPages[promotionIndex].campaignIdentity == page.campaignIdentity
            else { return }
            pausePromotionForNavigation()
        } else {
            pauseHeroForNavigation()
        }
        router.openHeroAction(page.action)
    }

    func performHeroSecondaryAction(_ page: HomeHeroPage) {
        switch page.kind {
        case .pet, .reminder:
            router.openAccessories(mainKind: selectedMainKind)
        case .promotion:
            if case let .openPromotion(card, _) = page.action {
                pauseHeroForNavigation()
                pausePromotionForNavigation()
                router.openHeroAction(
                    .openPromotion(card, interaction: "secondary")
                )
            }
        case .marketplace, .pharmacy:
            router.openServices(mainKind: selectedMainKind)
        case .petOnboarding:
            router.openAdvertisements(mainKind: selectedMainKind)
        }
    }

    var petCareCategoryTitle: String? {
        selectedCategory?.title
    }

    func openPetCareDirectory() {
        router.openPharmacy(mainKind: selectedMainKind)
    }

    func openProviderCategory(_ identifier: String) {
        switch identifier {
        case "veterinarians":
            router.openVeterinaryCare(mainKind: selectedMainKind)
        case "pharmacy":
            router.openProviderCategory(
                identifier: "pharmacy",
                titleKey: "provider_pharmacies_title",
                subtitleKey: "provider_pharmacies_subtitle"
            )
        default:
            router.openProviderCategory(
                identifier: identifier,
                titleKey: nil,
                subtitleKey: nil
            )
        }
    }

    func openAdoption() {
        router.openAdoption()
    }

    func openSmartShortcut(_ route: HomeSmartShortcut) {
        // Recheck current eligibility at tap time, not only at render time.
        switch route {
        case .trackOrder:
            guard state.isUserLoggedIn else { return }
            if let order = state.featuredOrder { openOrder(order) }
            else { router.openOrderHistory() }
        case .cart:
            guard state.isUserLoggedIn else { return }
            router.openCart()
        case .pets:
            guard state.isUserLoggedIn else { return }
            openPetProfiles()
        case .care:
            guard state.isUserLoggedIn else { return }
            openSelectedPetCare()
        case .orders:
            guard state.isUserLoggedIn else { return }
            router.openOrderHistory()
        case .search: router.openSearch()
        case .shop: exploreMarketplace()
        case .community: openCommunity()
        case .nearby: seeAll(.nearbyAdvertisements)
        case .services: seeAll(.services)
        case .categories: router.openAllCategories()
        }
    }

    func openCommunity() {
        router.openCommunity()
    }

    func selectCategory(_ category: HomeCategoryModel?) {
        applyCategorySelection(category, navigate: true)
    }

    /// Guest browsing changes Home's existing scope in place. A menu may have
    /// been opened before a sign-in or catalog refresh, so resolve it again.
    func browseGuestCategory(_ category: HomeCategoryModel?) {
        guard !state.isUserLoggedIn, !UserManager.shared().isUserLoggedIn(),
              state.config.useLivingCompanion else { return }
        if let category {
            guard let current = state.categories.first(where: { $0.id == category.id }),
                  HomeModelAdapter.mainKindID(current.raw) != state.selectedMainKindID else { return }
            applyCategorySelection(current, navigate: false)
        } else if state.selectedMainKindID != nil {
            applyCategorySelection(nil, navigate: false)
        }
    }

    /// Revalidate the OFF hero's category when a menu outlives a catalog or config refresh.
    func browseDohaCategory(_ category: HomeCategoryModel?) {
        guard PPHomeHeroFlags.UseHeroV2, !state.config.useLivingCompanion else { return }
        let selection: HomeCategoryModel?
        if let category {
            let identifier = HomeModelAdapter.mainKindID(category.raw)
            guard identifier > 0, identifier != state.selectedMainKindID,
                  let current = state.categories.first(where: {
                      $0.id == category.id && HomeModelAdapter.mainKindID($0.raw) == identifier
                  }) else { return }
            selection = current
        } else {
            guard state.selectedMainKindID != nil else { return }
            selection = nil
        }
        categoryHeroFocusActive = false
        applyCategorySelection(selection, navigate: false, focusMarketplace: false)
    }

    /// Resolve from the current scope on each swipe. Index zero is explicit All.
    func advanceDohaCategory(_ step: Int) {
        guard PPHomeHeroFlags.UseHeroV2, !state.config.useLivingCompanion, step != 0 else { return }
        var seen = Set<Int>()
        let categories = state.categories.filter { category in
            let id = HomeModelAdapter.mainKindID(category.raw)
            return id > 0 && seen.insert(id).inserted
        }
        guard !categories.isEmpty else { return }
        let current = categories.firstIndex {
            HomeModelAdapter.mainKindID($0.raw) == state.selectedMainKindID
        }.map { $0 + 1 } ?? 0
        let next = HomePromotionPaging.next(index: current, direction: step, count: categories.count + 1)
        browseDohaCategory(next == 0 ? nil : categories[next - 1])
    }

    private func applyCategorySelection(
        _ category: HomeCategoryModel?, navigate: Bool, focusMarketplace: Bool = true
    ) {
        let candidateSectionIDs = sectionIDsAffected(
            by: PPHomeBridgeSource.mainKinds.rawValue
        )
        let previousFingerprints = sectionPresentationFingerprints(
            for: candidateSectionIDs
        )

        // A direct MainKinds tap is newer than any launch/deep-link context.
        // Its selection is persisted before rebuilding so it remains the sole
        // marketplace scope through future Home refreshes.
        initialMainKindID = nil

        // Cancel any pending category push from rapid category switching
        pendingCategoryNavigationWorkItem?.cancel()
        pendingCategoryNavigationWorkItem = nil

        let marketplaceWasVisible = state.heroPages.indices.contains(heroSelection.index)
            && state.heroPages[heroSelection.index].kind == .marketplace
        let wasAlreadySelected: Bool
        if let category {
            let identifier = HomeModelAdapter.mainKindID(category.raw)
            guard identifier > 0 else { return }
            wasAlreadySelected = (state.selectedMainKindID == identifier)
            categoryVisitCounters[identifier, default: 0] += 1
            UserDefaults.standard.set(
                identifier,
                forKey: Self.selectedMainKindKey
            )
            rebuildState(focusMarketplace: focusMarketplace)
            queueOrPublishSectionDataReload(
                changedSectionIDs(
                    in: candidateSectionIDs,
                    comparedWith: previousFingerprints
                )
            )
            UISelectionFeedbackGenerator().selectionChanged()
            guard navigate else { return }

            // Allow the selection change spring animation (response: 0.30s - 0.32s)
            // to complete and settle before pushing to the category marketplace list.
            let delay: TimeInterval = reduceMotion ? 0.05 : (wasAlreadySelected && marketplaceWasVisible ? 0.08 : 0.32)
            let workItem = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.pendingCategoryNavigationWorkItem = nil
                self.router.openCategory(category)
            }
            pendingCategoryNavigationWorkItem = workItem
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: workItem)
        } else {
            // The explicit All selection is distinct from an unset scope. Its
            // sentinel must prevent a default pet from silently re-scoping Home.
            wasAlreadySelected = (state.selectedMainKindID == nil)
            categoryVisitCounters[0, default: 0] += 1
            UserDefaults.standard.set(-1, forKey: Self.selectedMainKindKey)
            rebuildState(focusMarketplace: focusMarketplace)
            queueOrPublishSectionDataReload(
                changedSectionIDs(
                    in: candidateSectionIDs,
                    comparedWith: previousFingerprints
                )
            )
            UISelectionFeedbackGenerator().selectionChanged()
            guard navigate else { return }

            let delay: TimeInterval = reduceMotion ? 0.05 : (wasAlreadySelected && marketplaceWasVisible ? 0.08 : 0.32)
            let workItem = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.pendingCategoryNavigationWorkItem = nil
                self.router.openAllCategories()
            }
            pendingCategoryNavigationWorkItem = workItem
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: workItem)
        }
    }

    func selectPet(_ pet: HomePetModel) {
        // A new pet intent supersedes a delayed category tap. Do not navigate
        // to the previous category after the user has already changed context.
        pendingCategoryNavigationWorkItem?.cancel()
        pendingCategoryNavigationWorkItem = nil
        guard state.pets.contains(where: { $0.id == pet.id }) else { return }
        categoryHeroFocusActive = false
        // Reuse the same section set and fingerprint gate as a backend pet
        // change so a user-driven switch animates through one owner instead of
        // a second, competing reload path.
        let candidateSectionIDs = sectionIDsAffected(
            by: PPHomeBridgeSource.petProfiles.rawValue
        )
        let previousFingerprints = sectionPresentationFingerprints(
            for: candidateSectionIDs
        )

        let applySelection = {
            // A Home pet tap is an explicit context action. It owns the same
            // MainKind scope as the rail, so Cats immediately drives only Cats
            // marketplace sections and ads until the user taps another context.
            self.initialMainKindID = nil
            self.state.selectedPetID = pet.id
            UserDefaults.standard.set(pet.id, forKey: Self.selectedPetKey)
            let categoryID = self.validCategoryID(for: pet)
            self.state.selectedMainKindID = categoryID
            let catKey = categoryID ?? 0
            self.categoryVisitCounters[catKey, default: 0] += 1
            UserDefaults.standard.set(
                categoryID ?? -1,
                forKey: Self.selectedMainKindKey
            )
            self.rebuildState()
        }

        // The re-composition is the causal story: the page just re-scoped to
        // this pet. Reduce Motion keeps the same outcome without movement.
        if UIAccessibility.isReduceMotionEnabled {
            applySelection()
        } else {
            withAnimation(Self.petContextSwitchAnimation) {
                applySelection()
            }
        }

        queueOrPublishSectionDataReload(
            changedSectionIDs(
                in: candidateSectionIDs,
                comparedWith: previousFingerprints
            )
        )

        UISelectionFeedbackGenerator().selectionChanged()
        UIAccessibility.post(
            notification: .announcement,
            argument: String(
                format: HomeModelAdapter.localized(
                    "home_pulse_pet_selected_a11y",
                    fallback: "%@ selected"
                ),
                pet.name
            )
        )
    }

    /// Removes the pet/category filter from marketplace-backed Home sections
    /// without changing the active companion profile. The explicit All sentinel
    /// prevents a later refresh from silently restoring the selected pet's category.
    func browseAllMarketplaceCategories() {
        pendingCategoryNavigationWorkItem?.cancel()
        pendingCategoryNavigationWorkItem = nil
        initialMainKindID = nil
        categoryHeroFocusActive = false

        let candidateSectionIDs = sectionIDsAffected(
            by: PPHomeBridgeSource.petProfiles.rawValue
        )
        let previousFingerprints = sectionPresentationFingerprints(
            for: candidateSectionIDs
        )

        categoryVisitCounters[0, default: 0] += 1
        UserDefaults.standard.set(-1, forKey: Self.selectedMainKindKey)

        let clearMarketplaceScope = {
            // Deliberately leave selectedPetID and its persisted profile untouched.
            self.state.selectedMainKindID = nil
            self.rebuildState()
        }

        if UIAccessibility.isReduceMotionEnabled {
            clearMarketplaceScope()
        } else {
            withAnimation(Self.petContextSwitchAnimation) {
                clearMarketplaceScope()
            }
        }

        queueOrPublishSectionDataReload(
            changedSectionIDs(
                in: candidateSectionIDs,
                comparedWith: previousFingerprints
            )
        )

        UISelectionFeedbackGenerator().selectionChanged()
        UIAccessibility.post(
            notification: .announcement,
            argument: HomeModelAdapter.localized(
                "home_context_browsing_all",
                fallback: "Browsing all animals"
            )
        )
    }

    func openPetProfiles() {
        router.openPetProfiles()
    }

    @objc func openPureLens() {
        let pet = selectedPet
        router.openPureLens(pet: pet)
    }

    func editSelectedPet() {
        guard let pet = selectedPet else {
            router.openPetProfiles()
            return
        }
        router.editPet(pet)
    }

    func performPriorityAction(_ action: HomePriorityAction) {
        let kind = selectedMainKind
        switch action.destination {
        case .shop:
            router.openAccessories(mainKind: kind)
        case .food:
            router.openFood(mainKind: kind)
        case .advertisements:
            router.openAdvertisements(mainKind: kind)
        case .veterinary:
            router.openVeterinaryCare(mainKind: kind)
        case .pharmacy:
            router.openPharmacy(mainKind: kind)
        case .services:
            router.openServices(mainKind: kind)
        case .petProfile:
            editSelectedPet()
        case .adopt:
            router.openAdoption()
        }
    }

    func exploreMarketplace() {
        router.openAccessories(mainKind: selectedMainKind)
    }

    func tapCard(_ card: HomeCardModel) {
        router.openDetails(for: card)
    }

    func setQuantity(_ quantity: Int, for card: HomeCardModel) {
        router.owner?.ppUniversalCell_changeQuantity(
            card.viewModel,
            quantity: quantity
        )
    }

    func openOrder(_ order: HomeOrderModel) {
        router.openOrder(order)
    }

    func seeAll(_ sectionID: HomeSectionID) {
        switch sectionID {
        case .currentOrder:
            router.openOrderHistory()
        case .buyAgain, .accessories, .recommendations:
            router.openAccessories(mainKind: selectedMainKind)
        case .advertisements:
            router.openAdvertisements(mainKind: selectedMainKind)
        case .food:
            router.openFood(mainKind: selectedMainKind)
        case .medicines:
            router.openPharmacy(mainKind: selectedMainKind)
        case .nearbyAdvertisements:
            if state.location.hasCoordinate {
                router.openNearbyAdvertisements()
            } else {
                router.openLocationPicker()
            }
        case .services:
            router.openServices(mainKind: selectedMainKind)
        }
    }

    func locationTapped() {
        switch state.location.presentation {
        case .notDetermined:
            repository.requestLocationAuthorization()
        case .denied, .restricted:
            router.openLocationSettings()
        case .failed:
            router.openLocationPicker()
        case .loading, .ready:
            router.presentLocationOptions()
        }
    }

    func requestAutomaticLocation() {
        repository.useAutomaticLocation()
    }

    func applyManualLocation(
        latitude: CLLocationDegrees,
        longitude: CLLocationDegrees,
        title: String
    ) {
        repository.setManualLocation(
            latitude: latitude,
            longitude: longitude,
            title: title
        )
    }

    private var selectedPet: HomePetModel? {
        if let selectedID = state.selectedPetID,
           let match = state.pets.first(where: { $0.id == selectedID }) {
            return match
        }
        return state.pets.first(where: \.isDefault) ?? state.pets.first
    }

    /// A pet's profile category can only scope Home when it still exists in the
    /// current visible MainKinds set. This prevents stale/deleted taxonomy IDs
    /// from leaking a prior category's content into a newly selected pet.
    private func validCategoryID(for pet: HomePetModel?) -> Int? {
        guard let pet,
              pet.categoryID > 0,
              state.categories.contains(where: {
                  HomeModelAdapter.mainKindID($0.raw) == pet.categoryID
              })
        else {
            return nil
        }
        return pet.categoryID
    }

    /// Read-only presentation seam for surfaces that decorate the existing
    /// My Pet action. Selection precedence remains centralized above so the UI
    /// and `editSelectedPet()` can never disagree about which pet is active.
    var selectedPriorityPet: HomePetModel? {
        selectedPet
    }

    /// Personalization is category matching, not a health or suitability claim.
    /// Explicitly browsing another species or All must stop pet-specific copy.
    var personalizedPetName: String? {
        guard let pet = selectedPet, let categoryID = validCategoryID(for: pet),
              categoryID == state.selectedMainKindID else { return nil }
        let name = pet.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nil : HomeModelAdapter.isolated(name)
    }

    var restorePetContextTitle: String? {
        guard personalizedPetName == nil, let pet = selectedPet,
              validCategoryID(for: pet) != nil, !pet.name.isEmpty else { return nil }
        return String(format: HomeModelAdapter.localized("home_restore_pet_context", fallback: "Show %@’s picks"), HomeModelAdapter.isolated(pet.name))
    }

    func restorePetContext() {
        guard let pet = selectedPet else { return }
        selectPet(pet)
    }

    var heroPetContextDetail: String {
        if let category = selectedCategory {
            return String(format: HomeModelAdapter.localized("home_context_browsing_format", fallback: "Browsing now: %@"), HomeModelAdapter.isolated(category.title))
        }
        return HomeModelAdapter.localized("home_context_browsing_all", fallback: "Browsing now: all animals")
    }

    var petContextSubtitle: String {
        if let name = personalizedPetName {
            return String(format: HomeModelAdapter.localized(
                "home_pet_context_active_format",
                fallback: "Home recommendations follow %@’s category"
            ), name)
        }
        guard selectedPet != nil else {
            return HomeModelAdapter.localized(
                "home_pet_context_browse",
                fallback: "Select a pet to browse its category"
            )
        }
        if let category = selectedCategory {
            return String(format: HomeModelAdapter.localized(
                "home_pet_context_other_category_format",
                fallback: "Browsing %@; your companion profile stays selected"
            ), HomeModelAdapter.isolated(category.title))
        }
        return HomeModelAdapter.localized(
            "home_pet_context_all_categories",
            fallback: "All categories are shown; your companion stays selected"
        )
    }

    var careContextSubtitle: String? {
        guard let pet = selectedPet, let reminder = nextReminder(for: pet) else { return nil }
        let title = PPHomeDataBridge.reminderPresentation(for: reminder)["title"] as? String ?? ""
        guard !title.isEmpty else { return nil }
        return [HomeModelAdapter.isolated(pet.name), title, reminderSubtitle(reminder)]
            .filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// A date-passed reminder is not described as completed, missed medication,
    /// or clinically urgent: only its enabled schedule is known here.
    var livingCompanionReminder: (timing: HomeLivingReminderTiming, detail: String)? {
        guard state.isUserLoggedIn, let pet = selectedPet else { return nil }
        let now = Date()
        let candidates = petReminders.compactMap { reminder -> (Date, HomeLivingReminderTiming, String)? in
            let value = PPHomeDataBridge.reminderPresentation(for: reminder)
            guard value["petID"] as? String == pet.id,
                  (value["enabled"] as? NSNumber)?.boolValue == true,
                  let date = value["fireDate"] as? Date,
                  let timing = HomeLivingReminderTiming.resolve(date: date, now: now),
                  let title = reminderLabel(value) else { return nil }
            return (date, timing, title)
        }
        // Prefer an imminent scheduled task; a recent past date is only a fallback.
        let past = candidates.filter { $0.1 == .datePassed }.max { $0.0 < $1.0 }
        let upcoming = candidates.filter { $0.1 == .upcoming }.min { $0.0 < $1.0 }
        guard let candidate = upcoming ?? past else { return nil }
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale(identifier: state.languageCode)
        formatter.unitsStyle = .full
        let dateText = formatter.localizedString(for: candidate.0, relativeTo: now)
        return (candidate.1, [candidate.2, dateText].filter { !$0.isEmpty }.joined(separator: " · "))
    }

    private func reminderLabel(_ value: [String: Any]) -> String? {
        for key in ["title", "typeText"] {
            if let label = (value[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !label.isEmpty { return label }
        }
        return nil
    }

    // Scheduled care beyond the priority window belongs in a secondary card.
    var scheduledCareDetail: String? {
        guard state.isUserLoggedIn, let pet = selectedPet else { return nil }
        let now = Date()
        var next: (date: Date, title: String)?
        for model in petReminders {
            let value = PPHomeDataBridge.reminderPresentation(for: model)
            guard value["petID"] as? String == pet.id,
                  (value["enabled"] as? NSNumber)?.boolValue == true,
                  let date = value["fireDate"] as? Date, date > now,
                  let label = reminderLabel(value) else { continue }
            if let current = next, current.date <= date { continue }
            next = (date, label)
        }
        guard let next else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: state.languageCode)
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return [next.title, formatter.string(from: next.date)].joined(separator: " · ")
    }

    var smartShortcutHasUpcomingCare: Bool {
        livingCompanionReminder?.timing == .upcoming
    }

    func livingCompanionPlan(reminderTiming: HomeLivingReminderTiming?) -> HomeLivingCompanionPlan {
        HomeLivingCompanionPolicy.resolve(signedIn: state.isUserLoggedIn,
            hasPet: selectedPet != nil, hasOrder: state.featuredOrder != nil,
            hasCart: state.cartCount > 0, reminder: reminderTiming,
            online: state.connectivity == .online)
    }

    /// Revalidate the identity that was actually rendered before opening a route.
    /// No new data write, query, navigation owner, or inferred medical action.
    func performLivingCompanionAction(_ action: HomeLivingCompanionAction,
                                      petID: String?, orderID: String?, categoryID: Int?) {
        if action == .shop || action == .stores || action == .services || action == .careDirectory {
            guard state.selectedMainKindID == categoryID else { return }
        }
        switch action {
        case .retry: retryAll()
        case .trackOrder:
            guard state.isUserLoggedIn, UserManager.shared().isUserLoggedIn(),
                  let order = state.featuredOrder, order.id == orderID else { return }
            openOrder(order)
        case .care:
            guard state.isUserLoggedIn, UserManager.shared().isUserLoggedIn(),
                  let pet = selectedPet, pet.id == petID else { return }
            router.editPet(pet)
        case .cart:
            guard state.isUserLoggedIn, UserManager.shared().isUserLoggedIn(), state.cartCount > 0 else { return }
            router.openCart()
        case .pets: openPetProfiles()
        case .shop: exploreMarketplace()
        case .stores:
            if let page = state.heroPages.first(where: { $0.kind == .marketplace }) {
                performHeroAction(page)
            } else {
                pauseHeroForNavigation()
                router.openHeroAction(.openMarketplace(selectedMainKind))
            }
        case .services:
            if let page = state.heroPages.first(where: { $0.kind == .marketplace }) {
                performHeroSecondaryAction(page)
            } else {
                router.openServices(mainKind: selectedMainKind)
            }
        case .careDirectory: openPetCareDirectory()
        }
    }

    func openSelectedPetCare() { editSelectedPet() }

    var usesCategoryAccentColors: Bool {
        UserDefaults.standard.bool(
            forKey: "pp.marketplace.usesMainKindAccentColors"
        )
    }

    var resolvedCategoryAccentColor: UIColor? {
        guard usesCategoryAccentColors else { return nil }
        guard let selectedID = state.selectedMainKindID,
              let category = state.categories.first(where: {
                  HomeModelAdapter.mainKindID($0.raw) == selectedID
              }) else {
            return nil
        }
        return category.accent
    }

    func broadcastActiveAccentColorIfNeeded() {
        let color = resolvedCategoryAccentColor
        var userInfo: [AnyHashable: Any] = [:]
        if let color {
            userInfo["accentColor"] = color
        }
        NotificationCenter.default.post(
            name: NSNotification.Name("PPHomeCategoryAccentColorDidChangeNotification"),
            object: nil,
            userInfo: userInfo
        )
    }

    private var selectedMainKind: NSObject? {
        guard let selectedID = state.selectedMainKindID else { return nil }
        return state.categories.first {
            HomeModelAdapter.mainKindID($0.raw) == selectedID
        }?.raw
    }

    private var hasAnyContent: Bool {
        !accessories.isEmpty ||
        !food.isEmpty ||
        !medicines.isEmpty ||
        !advertisements.isEmpty ||
        !nearbyAdvertisements.isEmpty ||
        !services.isEmpty ||
        !petProfiles.isEmpty ||
        !recentOrders.isEmpty ||
        !promotions.isEmpty
    }

    private func handleBridgeEvents(_ events: [HomeRepositoryEvent]) {
        // Initial configuration and guest resets can deliver multiple urgent
        // callbacks together. Publish their final state in the same main turn.
        // Public-only bursts still go through the existing scroll deferral.
        if events.count > 1, events.contains(where: { event in
            switch event {
            case .orders, .petProfiles, .petReminders, .homeConfig: return true
            default: return false
            }
        }) {
            flushPublicEvents(including: events)
        } else {
            for event in events { handle(event) }
        }
    }

    private func handle(_ event: HomeRepositoryEvent) {
        // Only public catalog events are staged across an active fling. Account,
        // location, connectivity and error events keep their original delivery order.
        switch event {
        case .mainKinds, .promotions, .accessories, .food, .medicines,
             .advertisements, .services:
            if let source = sourceRawValue(for: event),
               let index = pendingPublicEvents.firstIndex(where: { sourceRawValue(for: $0) == source }) {
                pendingPublicEvents[index] = event
            } else {
                pendingPublicEvents.append(event)
            }
            schedulePublicEventFlush()
        case let .connectivity(connectivity):
            guard state.connectivity != connectivity else { return }
            if hasPendingPublicWork && !shouldDeferPublicScrollBatch {
                flushPublicEvents(including: [event])
            } else {
                withStateBatch {
                    var ignored = false
                    applyEvent(event, needsBuyAgain: &ignored)
                    updateScreenPhase()
                }
            }
        default:
            // Preserve event ordering, but never publish two full rebuilds
            // merely because a private/urgent event arrived before a drain.
            flushPublicEvents(including: [event])
        }
    }

    private func schedulePublicEventFlush() {
        // Scroll-active public snapshots stay staged until setVerticalScrollActive(false)
        // drains them. This avoids a forced full presentation rebuild during a long fling.
        guard pendingPublicFlush == nil,
              hasPendingPublicWork,
              !shouldDeferPublicScrollBatch else { return }
        let work = DispatchWorkItem { [weak self] in self?.flushPublicEvents() }
        pendingPublicFlush = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.016, execute: work)
    }

    private func flushPublicEvents(including immediate: [HomeRepositoryEvent] = []) {
        pendingPublicFlush?.cancel()
        pendingPublicFlush = nil
        let events = pendingPublicEvents + immediate
        pendingPublicEvents.removeAll(keepingCapacity: true)
        let currentCategory = state.selectedMainKindID
        let scopedSources = Set(pendingScopedSources.filter {
            $0.categoryID == currentCategory
        }.map(\.source))
        pendingScopedSources.removeAll(keepingCapacity: true)
        guard !events.isEmpty || !scopedSources.isEmpty else { return }
        handleBatch(events, scopedSources: scopedSources)
    }

    private func handleBatch(_ events: [HomeRepositoryEvent], scopedSources: Set<Int> = []) {
        let currentUID = Auth.auth().currentUser?.uid
        let eligible = events.filter { $0.belongs(to: currentUID) }
        guard !eligible.isEmpty || !scopedSources.isEmpty else { return }
        withStateBatch { applyEventBatch(eligible, scopedSources: scopedSources) }
    }

    private func applyEventBatch(_ events: [HomeRepositoryEvent], scopedSources: Set<Int> = []) {
        let globalSources = Set(events.compactMap { sourceRawValue(for: $0) })
        let sources = globalSources.union(scopedSources)
        let affected = sources.reduce(into: Set<Int>()) { result, source in
            result.formUnion(sectionIDsAffected(by: source))
        }
        let canReuseIdentity = canReusePresentationIdentity
        let promotionOnly = canReuseIdentity && scopedSources.isEmpty && !events.isEmpty &&
            events.allSatisfy { if case .promotions = $0 { return true }; return false }
        let shelfOnly = canReuseIdentity && !promotionOnly && events.allSatisfy {
            switch $0 {
            case .food, .medicines, .advertisements, .services: return true
            default: return false
            }
        }
        // Cross-rail exclusion can move an item to a later rail. Promotion
        // updates cannot affect the shelf allocator and need no shelf scan.
        let fingerprintIDs = promotionOnly ? affected : affected.union(state.sections.map(\.rawConfigSectionID))
        let previous = sectionPresentationFingerprints(for: fingerprintIDs)
        var needsBuyAgain = false
        let signpostID = OSSignpostID(log: Self.refreshLog)
        os_signpost(.begin, log: Self.refreshLog, name: "home.event.batch", signpostID: signpostID, "events=%d", events.count)
        defer { os_signpost(.end, log: Self.refreshLog, name: "home.event.batch", signpostID: signpostID) }
        for event in events { applyEvent(event, needsBuyAgain: &needsBuyAgain) }
        let count = PPHomeDataBridge.currentCartItemCount()
        if state.cartCount != count { state.cartCount = count }
        let language = Language.currentLanguageCode() ?? "ar"
        if state.languageCode != language { state.languageCode = language }
        let rtl = Language.isRTL()
        if state.isRightToLeft != rtl { state.isRightToLeft = rtl }
        if needsBuyAgain { resolveBuyAgain() }
        if promotionOnly {
            rebuildPromotionPresentation()
        } else if shelfOnly {
            rebuildShelfPresentation()
        } else {
            rebuildState()
        }
        let changedCandidates = promotionOnly ? fingerprintIDs : fingerprintIDs.union(state.sections.map(\.rawConfigSectionID))
        let allChanged = changedSectionIDs(in: changedCandidates, comparedWith: previous)
        // Account/refresh bookkeeping still runs per source. Allocate each
        // changed revision once, even when several sources share a shelf.
        var remaining = allChanged
        for source in sources.sorted() {
            let changed = remaining.intersection(sectionIDsAffected(by: source))
            remaining.subtract(changed)
            // A category response cannot complete the independent global read.
            // Global-first responses are released by waitingForScopedRefresh.
            if globalSources.contains(source) {
                publishOrQueueSectionReloads(for: source, changedSectionIDs: changed)
            } else {
                queueOrPublishSectionDataReload(changed)
            }
        }
        queueOrPublishSectionDataReload(remaining)
    }

    private func applyEvent(_ event: HomeRepositoryEvent, needsBuyAgain: inout Bool) {
        switch event {
        case let .mainKinds(models):
            mainKinds = models
            markLoaded(PPHomeBridgeSource.mainKinds.rawValue)
        case let .promotions(models, _):
            promotions = models
            state.promotionRecovery = .none
            markLoaded(PPHomeBridgeSource.promotions.rawValue)
        case let .accessories(models):
            accessories = models
            markLoaded(PPHomeBridgeSource.accessories.rawValue)
            needsBuyAgain = true
        case let .food(models):
            food = models
            markLoaded(PPHomeBridgeSource.food.rawValue)
        case let .medicines(models):
            medicines = models
            markLoaded(PPHomeBridgeSource.medicines.rawValue)
        case let .advertisements(models):
            advertisements = models
            markLoaded(PPHomeBridgeSource.advertisements.rawValue)
        case let .nearbyAdvertisements(models, fallback):
            nearbyAdvertisements = models
            showingRecentNearbyFallback = fallback
            markLoaded(PPHomeBridgeSource.nearbyAdvertisements.rawValue)
        case let .services(models):
            services = models
            markLoaded(PPHomeBridgeSource.services.rawValue)
        case let .petProfiles(models, _):
            petProfiles = models
            markLoaded(PPHomeBridgeSource.petProfiles.rawValue)
        case let .petReminders(models, _):
            petReminders = models
            markLoaded(PPHomeBridgeSource.petReminders.rawValue)
        case let .orders(models, _):
            companionOrderOwnerUID = nil
            recentOrders = models
            markLoaded(PPHomeBridgeSource.orders.rawValue)
            needsBuyAgain = true
        case let .homeConfig(
            sections,
            titleViewMode,
            premiumCareVisible,
            novaFloatingVisible,
            backgroundGlowsFaded,
            pureLensVisible,
            useLivingCompanion,
            fromCache
        ):
            let previousLivingCompanion = state.config.useLivingCompanion
            let bannersWereVisible = state.config.isVisible(PPHomeSectionRegistry.carousel)
            state.config = HomeModelAdapter.config(
                sections: sections,
                titleViewMode: titleViewMode,
                premiumCareVisible: premiumCareVisible,
                novaFloatingVisible: novaFloatingVisible,
                backgroundGlowsFaded: backgroundGlowsFaded,
                pureLensVisible: pureLensVisible,
                useLivingCompanion: useLivingCompanion,
                fromCache: fromCache
            )
            if previousLivingCompanion != state.config.useLivingCompanion {
                restartHeroRotation()
            }
            if !bannersWereVisible && state.config.isVisible(PPHomeSectionRegistry.carousel) {
                // The section can be enabled immediately after publishing. Revalidate
                // even if the last successful projection was an empty cached list.
                state.promotionRecovery = .none
                repository.refreshPromotions()
            }
            if fromCache && !hasPublishedLoadedState {
                state.phase = .warmLoading
            }
            markLoaded(PPHomeBridgeSource.homeConfig.rawValue)
        case let .location(locationState, areaName, coordinate, manual):
            let location = HomeLocationModel(
                presentation: locationPresentation(locationState),
                areaName: areaName,
                latitude: coordinate?.latitude,
                longitude: coordinate?.longitude,
                isManual: manual
            )
            if state.location != location { state.location = location }
            markLoaded(PPHomeBridgeSource.location.rawValue)
        case let .connectivity(connectivity):
            if state.connectivity != connectivity { state.connectivity = connectivity }
            let stale = connectivity == .offline && hasAnyContent
            if state.hasStaleContent != stale { state.hasStaleContent = stale }
        case let .failure(sourceRawValue, error):
            if sourceRawValue == PPHomeBridgeSource.promotions.rawValue {
                // A campaign endpoint failure does not mean Home is offline. The
                // bridge clears unusable cards before forwarding the error.
                state.promotionRecovery = .failed
            } else {
                sourceErrors[sourceRawValue] = error.localizedDescription
            }
            if sourceRawValue != PPHomeBridgeSource.homeConfig.rawValue {
                loadedSources.insert(sourceRawValue)
            }
        }

    }

    private func invalidateSettledShelves() {
        // Invalidate once at the start of the accepted generation. A fast
        // shelf must survive a slower global response from the same refresh.
        for source in Self.categoryShelfSources {
            scopedShelves.invalidateSettled(source: source.rawValue)
        }
    }

    private func markLoaded(_ source: Int) {
        loadedSources.insert(source)
        sourceErrors.removeValue(forKey: source)
    }

    private func beginTrackedRefresh() -> Int? {
        // Deliver callbacks already received before assigning the new generation.
        repository.drainPendingEvents()
        flushPublicEvents()
        refreshRequestGeneration += 1
        let generation = refreshRequestGeneration
        refreshCompletionPending = true
        waitingForScopedRefresh.removeAll()
        refreshPendingSources = Self.trackedRefreshSources
        refreshUpdatedSectionIDs.removeAll(keepingCapacity: true)
        state.phase = .refreshing
        categoryVisitCounters[state.selectedMainKindID ?? 0, default: 0] += 1

        let signpostID = OSSignpostID(log: Self.refreshLog)
        refreshSignpostID = signpostID
        os_signpost(
            .begin,
            log: Self.refreshLog,
            name: "home.reload",
            signpostID: signpostID,
            "generation=%d sources=%d",
            generation,
            refreshPendingSources.count
        )

        guard repository.refresh() else {
            refreshCompletionPending = false
            refreshPendingSources.removeAll(keepingCapacity: true)
            updateScreenPhase()
            os_signpost(
                .end,
                log: Self.refreshLog,
                name: "home.reload",
                signpostID: signpostID,
                "generation=%d accepted=0",
                generation
            )
            refreshSignpostID = nil
            return nil
        }

        refreshTimeoutTask?.cancel()
        refreshTimeoutTask = Task { [weak self] in
            try? await Task<Never, Never>.sleep(
                nanoseconds: 8_000_000_000
            )
            guard !Task.isCancelled,
                  let self,
                  generation == self.refreshRequestGeneration,
                  self.refreshCompletionPending
            else {
                return
            }
            self.finishTrackedRefresh(timedOut: true)
        }
        return generation
    }

    private func publishOrQueueSectionReloads(
        for source: Int,
        changedSectionIDs: Set<Int>
    ) {
        if refreshCompletionPending, let id = state.selectedMainKindID,
           scopedShelves[HomeScopeKey(categoryID: id, source: source)].request != nil {
            waitingForScopedRefresh.insert(source)
            refreshUpdatedSectionIDs.formUnion(changedSectionIDs)
            return
        }

        guard refreshCompletionPending,
              refreshPendingSources.remove(source) != nil
        else {
            publishSectionDataReload(changedSectionIDs)
            return
        }

        refreshUpdatedSectionIDs.formUnion(changedSectionIDs)
        if refreshPendingSources.isEmpty {
            finishTrackedRefresh(timedOut: false)
        }
    }

    private func finishTrackedRefresh(timedOut: Bool) {
        guard refreshCompletionPending else { return }

        let generation = refreshRequestGeneration
        let pendingCount = refreshPendingSources.count
        let updatedSectionIDs = refreshUpdatedSectionIDs
        let signpostID = refreshSignpostID

        refreshCompletionPending = false
        refreshPendingSources.removeAll(keepingCapacity: true)
        refreshUpdatedSectionIDs.removeAll(keepingCapacity: true)
        refreshTimeoutTask?.cancel()
        refreshTimeoutTask = nil
        refreshSignpostID = nil

        if timedOut {
            state.phase = hasAnyContent
                ? .partial
                : .failed(message: HomeModelAdapter.localized(
                    "home_refresh_interrupted",
                    fallback: "Refresh was interrupted. Try again."
                ))
        } else {
            updateScreenPhase()
        }
        publishSectionDataReload(updatedSectionIDs)

        if let signpostID {
            os_signpost(
                .end,
                log: Self.refreshLog,
                name: "home.reload",
                signpostID: signpostID,
                "generation=%d pending=%d timedOut=%d",
                generation,
                pendingCount,
                timedOut ? 1 : 0
            )
        }

        guard !timedOut else { return }
        UIAccessibility.post(
            notification: .announcement,
            argument: HomeModelAdapter.localized(
                "home_pulse_refresh_complete_a11y",
                fallback: "Home refreshed"
            )
        )
    }

    private func publishSectionDataReload(_ rawSectionIDs: Set<Int>) {
        guard !rawSectionIDs.isEmpty else { return }
        var revisions = sectionDataRevisions
        for rawSectionID in rawSectionIDs {
            let current = revisions[rawSectionID, default: 0]
            revisions[rawSectionID] = current == Int.max ? 1 : current + 1
        }
        state.sectionDataRevisions = revisions

        for rawSectionID in rawSectionIDs.sorted() {
            os_signpost(
                .event,
                log: Self.refreshLog,
                name: "home.section.reload",
                "rawID=%d revision=%d",
                rawSectionID,
                revisions[rawSectionID, default: 0]
            )
        }
    }

    private func queueOrPublishSectionDataReload(
        _ rawSectionIDs: Set<Int>
    ) {
        if refreshCompletionPending {
            refreshUpdatedSectionIDs.formUnion(rawSectionIDs)
        } else {
            publishSectionDataReload(rawSectionIDs)
        }
    }

    private func sourceRawValue(for event: HomeRepositoryEvent) -> Int? {
        switch event {
        case .mainKinds:
            return PPHomeBridgeSource.mainKinds.rawValue
        case .promotions:
            return PPHomeBridgeSource.promotions.rawValue
        case .accessories:
            return PPHomeBridgeSource.accessories.rawValue
        case .food:
            return PPHomeBridgeSource.food.rawValue
        case .medicines:
            return PPHomeBridgeSource.medicines.rawValue
        case .advertisements:
            return PPHomeBridgeSource.advertisements.rawValue
        case .nearbyAdvertisements:
            return PPHomeBridgeSource.nearbyAdvertisements.rawValue
        case .services:
            return PPHomeBridgeSource.services.rawValue
        case .petProfiles:
            return PPHomeBridgeSource.petProfiles.rawValue
        case .petReminders:
            return PPHomeBridgeSource.petReminders.rawValue
        case .orders:
            return PPHomeBridgeSource.orders.rawValue
        case .homeConfig:
            return PPHomeBridgeSource.homeConfig.rawValue
        case .location:
            return PPHomeBridgeSource.location.rawValue
        case .connectivity:
            return nil
        case let .failure(sourceRawValue, _):
            return sourceRawValue
        }
    }

    private func sectionIDsAffected(by source: Int) -> Set<Int> {
        let contextualMarketplaceSections: Set<Int> = [
            HomeLegacySectionID.suggestions.rawValue,
            HomeLegacySectionID.accessories.rawValue,
            HomeLegacySectionID.lastFood.rawValue,
            HomeLegacySectionID.medicines.rawValue,
            HomeLegacySectionID.nearbyServices.rawValue,
            HomeLegacySectionID.adsNearby.rawValue,
            HomeLegacySectionID.suggestionAds.rawValue,
            HomeLegacySectionID.suggestionAccessories.rawValue,
        ]

        switch source {
        case PPHomeBridgeSource.mainKinds.rawValue:
            return contextualMarketplaceSections.union([
                HomeLegacySectionID.hero.rawValue,
                HomeLegacySectionID.mainKinds.rawValue,
                HomeLegacySectionID.marketplaceHero.rawValue,
            ])
        case PPHomeBridgeSource.promotions.rawValue:
            return [HomeLegacySectionID.carousel.rawValue]
        case PPHomeBridgeSource.accessories.rawValue:
            return [
                HomeLegacySectionID.hero.rawValue,
                HomeLegacySectionID.suggestions.rawValue,
                HomeLegacySectionID.accessories.rawValue,
                HomeLegacySectionID.suggestionAccessories.rawValue,
            ]
        case PPHomeBridgeSource.food.rawValue:
            return [HomeLegacySectionID.hero.rawValue, HomeLegacySectionID.lastFood.rawValue]
        case PPHomeBridgeSource.medicines.rawValue:
            return [HomeLegacySectionID.medicines.rawValue]
        case PPHomeBridgeSource.advertisements.rawValue:
            return [
                HomeLegacySectionID.suggestions.rawValue,
                HomeLegacySectionID.suggestionAds.rawValue,
            ]
        case PPHomeBridgeSource.nearbyAdvertisements.rawValue,
             PPHomeBridgeSource.location.rawValue:
            return [HomeLegacySectionID.adsNearby.rawValue]
        case PPHomeBridgeSource.services.rawValue:
            return [
                HomeLegacySectionID.suggestions.rawValue,
                HomeLegacySectionID.nearbyServices.rawValue,
            ]
        case PPHomeBridgeSource.petProfiles.rawValue:
            return contextualMarketplaceSections.union([
                HomeLegacySectionID.hero.rawValue,
                HomeLegacySectionID.quickActions.rawValue,
                HomeLegacySectionID.petProfile.rawValue,
                HomeLegacySectionID.marketplaceHero.rawValue,
            ])
        case PPHomeBridgeSource.petReminders.rawValue:
            return [HomeLegacySectionID.hero.rawValue]
        case PPHomeBridgeSource.orders.rawValue:
            return [HomeLegacySectionID.currentOrders.rawValue]
        case PPHomeBridgeSource.homeConfig.rawValue:
            return Set(HomeLegacySectionID.allCases.map(\.rawValue))
        default:
            return []
        }
    }

    private func changedSectionIDs(
        in candidates: Set<Int>,
        comparedWith previous: [Int: String]
    ) -> Set<Int> {
        let current = sectionPresentationFingerprints(for: candidates)
        return Set(candidates.filter { previous[$0] != current[$0] })
    }

    private func sectionPresentationFingerprints(
        for rawSectionIDs: Set<Int>
    ) -> [Int: String] {
        Dictionary(uniqueKeysWithValues: rawSectionIDs.map {
            ($0, sectionPresentationFingerprint(for: $0))
        })
    }

    private func sectionPresentationFingerprint(for rawSectionID: Int) -> String {
        switch rawSectionID {
        case HomeLegacySectionID.hero.rawValue:
            return heroPagesFingerprint(state.heroPages)
        case HomeLegacySectionID.quickActions.rawValue:
            return ([state.selectedPetID ?? ""] + state.priorityActions.map {
                [$0.id, $0.title, $0.subtitle].joined(separator: "|")
            }).joined(separator: "^")
        case HomeLegacySectionID.currentOrders.rawValue:
            guard let order = state.featuredOrder else { return "none" }
            return [
                order.id,
                order.statusKey,
                order.statusTitle,
                order.statusHint,
                String(order.progress),
                String(order.itemCount),
                order.amount,
            ].joined(separator: "|")
        case HomeLegacySectionID.carousel.rawValue:
            return state.promotionRecovery.rawValue + "|" + heroPagesFingerprint(state.promotionPages)
        case HomeLegacySectionID.mainKinds.rawValue:
            return state.categories.map {
                [$0.id, $0.title, $0.categoryIconURL ?? "", $0.imageURL ?? ""].joined(separator: "|")
            }.joined(separator: "^")
        case HomeLegacySectionID.petProfile.rawValue:
            return state.pets.map {
                [
                    $0.id,
                    $0.name,
                    $0.breedOrCategory,
                    $0.age,
                    $0.imageURL ?? "",
                    String($0.isDefault),
                ].joined(separator: "|")
            }.joined(separator: "^")
        case HomeLegacySectionID.marketplaceHero.rawValue:
            guard let page = state.marketplaceHeroPage else { return "none" }
            return heroPagesFingerprint([page])
        case HomeLegacySectionID.suggestions.rawValue:
            let matches = state.sections.filter {
                $0.id == rawSectionID || $0.rawConfigSectionID == rawSectionID
            }
            if matches.isEmpty { return "absent" }
            return matches.map { sectionFingerprint($0) }.joined(separator: "+")
        case HomeLegacySectionID.accessories.rawValue,
             HomeLegacySectionID.lastFood.rawValue,
             HomeLegacySectionID.medicines.rawValue,
             HomeLegacySectionID.nearbyServices.rawValue,
             HomeLegacySectionID.adsNearby.rawValue,
             HomeLegacySectionID.buyAgain.rawValue,
             HomeLegacySectionID.suggestionAds.rawValue,
             HomeLegacySectionID.suggestionAccessories.rawValue:
            guard let section = state.sections.first(where: {
                $0.id == rawSectionID
            }) else {
                return "absent"
            }
            return sectionFingerprint(section)
        default:
            let config = state.config.section(withID: rawSectionID)
            return config.map {
                "\($0.type)|\($0.isVisible)"
            } ?? "absent"
        }
    }

    private func heroPagesFingerprint(_ pages: [HomeHeroPage]) -> String {
        pages.map {
            [
                $0.kind == .promotion ? $0.campaignIdentity : $0.id,
                $0.title,
                $0.subtitle,
                $0.imageURL ?? "",
                $0.accentHex,
                String($0.usesHeroImageURL),
                $0.companionSignal?.title ?? "",
                $0.companionSignal?.detail ?? "",
                $0.companionSignal?.card?.id ?? "",
            ].joined(separator: "|")
        }.joined(separator: "^")
    }

    private func sectionFingerprint(_ section: HomeSectionModel) -> String {
        let stateFingerprint: String
        switch section.state {
        case .loading:
            stateFingerprint = "loading"
        case .alreadyShown:
            stateFingerprint = "directory"
        case let .content(cards):
            stateFingerprint = "content:" + cards.map(\.shelfID).joined(separator: ",")
        case let .empty(title, message, actionTitle):
            stateFingerprint = [
                "empty",
                title,
                message,
                actionTitle ?? "",
            ].joined(separator: "|")
        case let .failed(title, message, retryTitle):
            stateFingerprint = [
                "failed",
                title,
                message,
                retryTitle,
            ].joined(separator: "|")
        }
        return [
            section.title,
            section.subtitle ?? "",
            section.showsRetryWithContent ? "retryable" : "",
            stateFingerprint,
        ].joined(separator: "^")
    }

    private func resolveBuyAgain() {
        let ownerUID = Auth.auth().currentUser?.uid
        let itemIDs = HomeModelAdapter.orderItemIDs(from: recentOrders, limit: 8)
        // Orders and catalog callbacks can request the same products in one
        // refresh. Share only unfinished work for this owner and ordered list.
        if let pending = resolvingOrder, pending.owner == ownerUID, pending.ids == itemIDs,
           UserManager.shared().isUserLoggedIn() { return }
        orderResolutionGeneration += 1
        let generation = orderResolutionGeneration
        resolvingOrder = nil
        let affectedSectionIDs: Set<Int> = [
            HomeLegacySectionID.buyAgain.rawValue,
            HomeLegacySectionID.hero.rawValue,
        ]
        guard let ownerUID, UserManager.shared().isUserLoggedIn(), !itemIDs.isEmpty else {
            companionOrderOwnerUID = nil
            guard !buyAgainAccessories.isEmpty else { return }
            let previousFingerprints = sectionPresentationFingerprints(
                for: affectedSectionIDs
            )
            buyAgainAccessories = []
            rebuildState()
            queueOrPublishSectionDataReload(changedSectionIDs(
                in: affectedSectionIDs,
                comparedWith: previousFingerprints
            ))
            return
        }
        resolvingOrder = (ownerUID, itemIDs)
        repository.resolveAccessories(ids: itemIDs) { [weak self] resolved in
            guard let self, generation == self.orderResolutionGeneration else { return }
            self.resolvingOrder = nil
            guard UserManager.shared().isUserLoggedIn(),
                  ownerUID == Auth.auth().currentUser?.uid else {
                return
            }
            let previousFingerprints = self.sectionPresentationFingerprints(
                for: affectedSectionIDs
            )
            let order = Dictionary(
                itemIDs.enumerated().map { ($1, $0) },
                uniquingKeysWith: { first, _ in first }
            )
            self.companionOrderOwnerUID = ownerUID
            self.buyAgainAccessories = resolved.sorted {
                let lhs = order[$0.accessoryID] ?? Int.max
                let rhs = order[$1.accessoryID] ?? Int.max
                return lhs < rhs
            }
            self.rebuildState()
            self.queueOrPublishSectionDataReload(self.changedSectionIDs(
                in: affectedSectionIDs,
                comparedWith: previousFingerprints
            ))
        }
    }

    private func requestCategoryShelves(for categoryID: Int?) {
        guard let categoryID, categoryID > 0 else { return }
        for source in Self.categoryShelfSources {
            let affected = sectionIDsAffected(by: source.rawValue)
            guard affected.contains(where: state.config.isVisible) else { continue }
            let key = HomeScopeKey(categoryID: categoryID, source: source.rawValue)
            guard let token = scopedShelves.begin(key) else { continue }
            repository.loadShelf(source: source, categoryID: categoryID) { [weak self] result in
                guard let self else { return }
                guard self.scopedShelves.finish(key, token: token, result: result),
                      self.state.selectedMainKindID == categoryID else { return }
                self.pendingScopedSources.insert(key)
                self.schedulePublicEventFlush()
            }
        }
    }

    private func scopedInventory(_ source: PPHomeBridgeSource, categoryID: Int) -> [PetAccessory] {
        let key = HomeScopeKey(categoryID: categoryID, source: source.rawValue)
        guard case let .inventory(items)? = scopedShelves[key].value else { return [] }
        return items
    }

    private var canReusePresentationIdentity: Bool {
        guard !refreshCompletionPending,
              state.isUserLoggedIn == UserManager.shared().isUserLoggedIn(),
              state.languageCode == (Language.currentLanguageCode() ?? "ar"),
              state.isRightToLeft == Language.isRTL() else { return false }
        switch state.phase {
        case .loaded, .partial: return true
        default: return false
        }
    }

    /// Promotion-only changes do not need to map pets, orders or shelf cards.
    private func rebuildPromotionPresentation() {
        let previousSchedule = state.promotionPages.map(\.campaignIdentity)
        let previousIDs = state.promotionPages.map(\.id)
        state.promotionPages = buildPromotionHeroPages()
        let newIDs = state.promotionPages.map(\.id)
        if previousIDs != newIDs {
            promotionSelection.select(HomePromotionPaging.reconciledIndex(
                previousIDs: previousIDs, newIDs: newIDs, selectedIndex: promotionIndex
            ))
            restartPromotionRotation()
        } else if !state.promotionPages.indices.contains(promotionIndex) {
            promotionSelection.clamp(toCount: state.promotionPages.count)
        } else if previousSchedule != state.promotionPages.map(\.campaignIdentity) {
            restartPromotionRotation()
        }
        updateScreenPhase()
    }

    /// Public shelf and scope-only results cannot change categories, pet identity, promotions,
    /// navigation or orders. Rebuild the dependent context hero and ordered
    /// shelves together, preserving global preview de-duplication.
    private func rebuildShelfPresentation() {
        let signpostID = OSSignpostID(log: Self.refreshLog)
        os_signpost(.begin, log: Self.refreshLog, name: "home.presentation.shelves", signpostID: signpostID)
        defer { os_signpost(.end, log: Self.refreshLog, name: "home.presentation.shelves", signpostID: signpostID) }
        requestCategoryShelves(for: state.selectedMainKindID)
        state.heroPages = buildContextHeroPages()
        state.sections = buildSections()
        updateScreenPhase()
    }

    private func rebuildState(focusMarketplace: Bool = false) {
        if focusMarketplace { categoryHeroFocusActive = true }
        withStateBatch { rebuildPresentationSnapshot(focusMarketplace: focusMarketplace) }
    }

    private func rebuildPresentationSnapshot(focusMarketplace: Bool) {
        let signpostID = OSSignpostID(log: Self.refreshLog)
        os_signpost(.begin, log: Self.refreshLog, name: "home.presentation.rebuild", signpostID: signpostID)
        defer { os_signpost(.end, log: Self.refreshLog, name: "home.presentation.rebuild", signpostID: signpostID) }
        let previousHeroIDs = state.heroPages.map(\.id)
        let previousPromotionSchedule = state.promotionPages.map(\.campaignIdentity)
        let previousPromotionIDs = state.promotionPages.map(\.id)
        let wasLoggedIn = state.isUserLoggedIn
        state.isUserLoggedIn = UserManager.shared().isUserLoggedIn()
        if !state.isUserLoggedIn {
            // A guest rebuild must never briefly publish the previous account's
            // pets, reminders, orders or resolved repeat purchases.
            petProfiles.removeAll()
            petReminders.removeAll()
            recentOrders.removeAll()
            buyAgainAccessories.removeAll()
            companionOrderOwnerUID = nil
            orderResolutionGeneration += 1
            resolvingOrder = nil
            // Only crossing the account boundary invalidates guest-safe cards.
            if wasLoggedIn {
                cardViewModelCache.removeAll(keepingCapacity: true)
                productFactsCache.removeAll(keepingCapacity: true)
            }
            if wasLoggedIn || UserDefaults.standard.object(forKey: Self.selectedPetKey) != nil {
                UserDefaults.standard.removeObject(forKey: Self.selectedPetKey)
            }
        }
        state.categories = HomeModelAdapter.categories(from: mainKinds)
        state.pets = HomeModelAdapter.pets(from: petProfiles)

        let persistedCategory = UserDefaults.standard.object(
            forKey: Self.selectedMainKindKey
        ) as? NSNumber
        let persistedCategoryID = persistedCategory?.intValue
        let savedMainKindID = HomeModelAdapter.selectedCategoryID(
            persistedID: persistedCategoryID,
            initialID: initialMainKindID,
            categories: state.categories
        )

        let persistedPetID = UserDefaults.standard.string(
            forKey: Self.selectedPetKey
        )
        if let persistedPetID,
           state.pets.contains(where: { $0.id == persistedPetID }) {
            state.selectedPetID = persistedPetID
        } else {
            state.selectedPetID =
                state.pets.first(where: \.isDefault)?.id ?? state.pets.first?.id
        }

        if let savedMainKindID {
            state.selectedMainKindID = savedMainKindID
        } else if persistedCategoryID == -1 {
            // A user explicitly selected All; do not turn a default-pet refresh
            // into an unexpected category change.
            state.selectedMainKindID = nil
        } else {
            // With no explicit rail/pet scope, Home follows the active pet
            // (normally the current default) so its cards begin in that pet's
            // category rather than an unrelated global feed.
            state.selectedMainKindID = validCategoryID(for: selectedPet)
        }
        synchronizeMarketplaceSignals(to: state.selectedMainKindID)
        requestCategoryShelves(for: state.selectedMainKindID)

        state.heroPages = buildContextHeroPages()
        state.promotionPages = buildPromotionHeroPages()
        state.marketplaceHeroPage = buildMarketplaceHeroPage()
        // Resolve the destination only after rebuilding the pages for this exact scope.
        heroSelection.select(HomeContextHeroPaging.index(
            current: heroSelection.index, pageIDs: state.heroPages.map(\.id),
            marketplaceID: HomeHeroPresentationMode.marketplaceHeroID,
            focusMarketplace: categoryHeroFocusActive
        ))
        let newPromotionIDs = state.promotionPages.map(\.id)
        if previousPromotionIDs != newPromotionIDs {
            promotionSelection.select(HomePromotionPaging.reconciledIndex(
                previousIDs: previousPromotionIDs, newIDs: newPromotionIDs, selectedIndex: promotionIndex
            ))
        } else if !state.promotionPages.indices.contains(promotionIndex) {
            promotionSelection.clamp(toCount: state.promotionPages.count)
        }
        state.priorityActions = buildPriorityActions()
        state.featuredOrder = HomeModelAdapter.featuredOrder(from: recentOrders)
        state.sections = buildSections()
        state.bottomContentClearance = router.bottomContentClearance()
        for source in Array(waitingForScopedRefresh) {
            if let id = state.selectedMainKindID,
               scopedShelves[HomeScopeKey(categoryID: id, source: source)].request != nil { continue }
            waitingForScopedRefresh.remove(source)
            publishOrQueueSectionReloads(for: source, changedSectionIDs: [])
        }
        updateScreenPhase()
        if focusMarketplace || previousHeroIDs != state.heroPages.map(\.id) {
            restartHeroRotation()
        }
        if previousPromotionSchedule != state.promotionPages.map(\.campaignIdentity) {
            restartPromotionRotation()
        }
        broadcastActiveAccentColorIfNeeded()
    }

    private func syncPromotionContext() {
        guard started else { return }
        repository.updatePromotionContext(petType: state.selectedMainKindID.map { String($0) } ?? "")
    }

    private func synchronizeMarketplaceSignals(to categoryID: Int?) {
        if started, state.marketplaceSignals.categoryID != categoryID {
            repository.updatePromotionContext(petType: categoryID.map { String($0) } ?? "")
        }
        guard state.marketplaceSignals.categoryID != categoryID else { return }
        state.marketplaceSignals = HomeMarketplaceSignals(categoryID: categoryID)
        for kind in HomeMarketplaceSignalKind.allCases {
            marketplaceSignalRequestGenerations[kind, default: 0] += 1
        }
    }

    private func updateScreenPhase() {
        let coreSources: Set<Int> = [
            PPHomeBridgeSource.mainKinds.rawValue,
            PPHomeBridgeSource.accessories.rawValue,
            PPHomeBridgeSource.advertisements.rawValue,
            PPHomeBridgeSource.services.rawValue,
            PPHomeBridgeSource.homeConfig.rawValue,
        ]
        let shellSources: Set<Int> = [
            PPHomeBridgeSource.mainKinds.rawValue,
            PPHomeBridgeSource.homeConfig.rawValue,
        ]
        let coreFinished = coreSources.isSubset(of: loadedSources)
        let shellReady = shellSources.isSubset(of: loadedSources)
        let canRevealProgressively = shellReady && (hasAnyContent || !state.categories.isEmpty)
        let hasFailures = !sourceErrors.isEmpty

        guard coreFinished || canRevealProgressively else {
            if !hasAnyContent {
                state.phase = state.config.cameFromCache
                    ? .warmLoading
                    : .coldLoading
            }
            return
        }

        hasPublishedLoadedState = true
        if !hasAnyContent && state.categories.isEmpty {
            if let firstError = sourceErrors.values.first {
                state.phase = .failed(message: firstError)
            } else {
                state.phase = .empty
            }
        } else if refreshCompletionPending {
            state.phase = .refreshing
        } else if hasFailures && coreFinished {
            state.phase = .partial
        } else {
            state.phase = .loaded
        }
        state.hasStaleContent =
            state.connectivity == .offline && hasAnyContent
    }

    private func buildContextHeroPages() -> [HomeHeroPage] {
        var pages: [HomeHeroPage] = []
        let pet = selectedPet

        if let pet {
            // Care reminders are now included in Companion Pulse, not a separate slide.
            pages.append(buildPetHeroPage(for: pet))
        }

        pages.append(buildMarketplaceHeroPage())

        return pages
    }

    var fallbackMarketplaceHeroPage: HomeHeroPage {
        buildMarketplaceHeroPage()
    }

    private func buildPromotionHeroPages() -> [HomeHeroPage] {
        let now = Date()
        return promotions.prefix(10).compactMap { card -> HomeHeroPage? in
            let data = PPHomeDataBridge.promotionPresentation(for: card)
            func label(_ key: String) -> String {
                (data[key] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            }
            let id = label("id")
            let end = data["endsAt"] as? Date
            guard !id.isEmpty, data["canOpen"] as? Bool == true,
                  end.map({ $0 > now }) ?? true else { return nil }
            let action = label("actionType")
            let badge = label("badge")
            let subtitle = label("subtitle")
            let title = [label("title"), subtitle, badge].first { !$0.isEmpty }
                ?? HomeModelAdapter.localized("home_campaign_label", fallback: "Featured offer")
            let primary = label("primaryTitle")
            let cta = primary.isEmpty || data["showsPrimary"] as? Bool == false
                ? HomeCampaignCopy.action(action) : primary
            let artwork = label("imageURL")
            let voice = label("accessibilityLabel")
            let summary = (voice.isEmpty ? [title, subtitle] : [voice]) + [label("altText")]
            var spoken: [String] = []
            for line in summary + [cta] where !line.isEmpty && !spoken.contains(line) { spoken.append(line) }
            var page = HomeHeroPage(
                id: "promotion-\(id)", kind: .promotion,
                eyebrow: badge == title ? "" : badge, title: title,
                subtitle: subtitle == title ? "" : subtitle,
                primaryTitle: cta, secondaryTitle: nil,
                imageURL: artwork.isEmpty ? nil : artwork,
                localImage: nil, accentHex: normalizedHex(label("accentHex"), fallback: "75666B"),
                action: .openPromotion(card, interaction: "card"),
                accessibilityLabel: spoken.joined(separator: ". "),
                autoScrollInterval: (data["autoScrollInterval"] as? NSNumber)?.doubleValue ?? 0
            )
            page.campaignRevision = (data["revision"] as? NSNumber)?.intValue ?? 0
            page.campaignProjection = label("projectionIdentity") + "|" + action
            page.campaignLoops = data["loopEnabled"] as? Bool ?? true
            page.campaignExternal = action == "web" || action == "whatsapp" || action == "appLink"
            page.campaignEnd = end
            return page
        }
    }

    private func buildMarketplaceHeroPage() -> HomeHeroPage {
        let categoryName = selectedCategory?.title
        let marketplaceEyebrow: String
        let marketplaceTitle: String
        let marketplaceSubtitle: String
        let marketplacePrimaryTitle: String
        let marketplaceAccessibilityLabel: String

        if let petName = personalizedPetName {
            marketplaceEyebrow = HomeModelAdapter.localized("home_personal_hero_eyebrow", fallback: "Your companion, at the heart of Home")
            marketplaceTitle = String(format: HomeModelAdapter.localized("home_personal_hero_title", fallback: "Every day with %@"), petName)
            marketplaceSubtitle = HomeModelAdapter.localized("home_personal_hero_subtitle", fallback: "Food, essentials and care, filtered to your companion’s category.")
            marketplacePrimaryTitle = String(format: HomeModelAdapter.localized("home_personal_hero_action", fallback: "Explore for %@"), petName)
            marketplaceAccessibilityLabel = [marketplaceTitle, marketplaceSubtitle].joined(separator: ". ")
        } else if let categoryName, !categoryName.isEmpty {
            let forms = categoryCopyForms(
                title: categoryName,
                categoryID: state.selectedMainKindID
            )
            let definiteName = isolatedCategoryCopyValue(forms.definite)
            let dativeName = isolatedCategoryCopyValue(forms.dative)
            marketplaceEyebrow = HomeModelAdapter.localized(
                "home_marketplace_hero_eyebrow",
                fallback: "Marketplace"
            )
            marketplaceTitle = String(
                format: HomeModelAdapter.localized(
                    "home_marketplace_hero_category_title_format",
                    fallback: "Explore %@"
                ),
                Language.isRTL() ? definiteName : dativeName
            )
            marketplaceSubtitle = String(
                format: HomeModelAdapter.localized(
                    "home_marketplace_hero_category_subtitle_format",
                    fallback: "Browse products, services and listings in %@."
                ),
                dativeName
            )
            marketplacePrimaryTitle = String(
                format: HomeModelAdapter.localized(
                    "home_marketplace_hero_category_cta_format",
                    fallback: "Explore %@"
                ),
                definiteName
            )
            marketplaceAccessibilityLabel = String(
                format: HomeModelAdapter.localized(
                    "home_marketplace_hero_category_accessibility_label_format",
                    fallback: "Browse the %@ marketplace."
                ),
                definiteName
            )
        } else {
            marketplaceEyebrow = HomeModelAdapter.localized(
                "home_marketplace_hero_all_eyebrow",
                fallback: HomeModelAdapter.localized(
                    "home_marketplace_hero_eyebrow_proof",
                    fallback: "Marketplace"
                )
            )
            marketplaceTitle = HomeModelAdapter.localized(
                "home_marketplace_hero_all_title",
                fallback: HomeModelAdapter.localized(
                    "home_marketplace_hero_title",
                    fallback: "Browse storefronts"
                )
            )
            marketplaceSubtitle = HomeModelAdapter.localized(
                "home_marketplace_hero_all_subtitle",
                fallback: HomeModelAdapter.localized(
                    "home_marketplace_hero_subtitle",
                    fallback: "Open a storefront to see its products."
                )
            )
            marketplacePrimaryTitle = HomeModelAdapter.localized(
                "home_marketplace_hero_all_cta",
                fallback: HomeModelAdapter.localized(
                    "home_marketplace_hero_cta",
                    fallback: "View providers"
                )
            )
            marketplaceAccessibilityLabel = [
                marketplaceTitle,
                marketplaceSubtitle,
            ]
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
        }

        let allKindsDefaultHeroImageURL = "https://firebasestorage.googleapis.com/v0/b/pure-pets-49199.firebasestorage.app/o/AppData%2FMainCategories%2FallkindsHeroImage.png?alt=media&token=91308ed0-acbb-465e-b53a-14432f5073e0"
        let resolvedHeroImageURL = selectedCategory?.heroImageURL
            ?? selectedCategory?.imageURL
            ?? allKindsDefaultHeroImageURL

        return HomeHeroPage(
            id: HomeHeroPresentationMode.marketplaceHeroID,
            kind: .marketplace,
            eyebrow: marketplaceEyebrow,
            title: marketplaceTitle,
            subtitle: marketplaceSubtitle,
            primaryTitle: marketplacePrimaryTitle,
            secondaryTitle: HomeModelAdapter.localized(
                "home_pulse_find_services",
                fallback: "discover by category"
            ),
            // Hero-specific artwork wins inside the living blob. Existing
            // MainKinds documents remain compatible through the category image.
            imageURL: resolvedHeroImageURL,
            localImage: selectedCategory?.localImage,
            accentHex: normalizedHex(selectedCategoryHex, fallback: "CB2654"),
            action: .openMarketplace(selectedMainKind),
            accessibilityLabel: marketplaceAccessibilityLabel,
            usesHeroImageURL: selectedCategory?.heroImageURL != nil || selectedCategory == nil
        )
    }

    private func buildPetHeroPage(for pet: HomePetModel) -> HomeHeroPage {
        let title = String(
            format: HomeModelAdapter.localized(
                "home_pulse_pet_hero_title",
                fallback: "Today with %@"
            ),
            pet.name
        )
        let context = [pet.breedOrCategory, pet.age]
            .filter { !$0.isEmpty }
            .joined(separator: " • ")

        return HomeHeroPage(
            id: "pet-\(pet.id)",
            kind: .pet,
            eyebrow: HomeModelAdapter.localized(
                "home_pulse_eyebrow",
                fallback: "PET PULSE"
            ),
            title: title,
            subtitle: context.isEmpty
                ? HomeModelAdapter.localized(
                    "home_pulse_pet_hero_subtitle",
                    fallback: "Care, shop, and discover from one place."
                )
                : context,
            primaryTitle: HomeModelAdapter.localized(
                "home_pulse_view_pet",
                fallback: "View pet"
            ),
            secondaryTitle: HomeModelAdapter.localized(
                "home_pulse_shop_for_pet",
                fallback: "Shop for this pet"
            ),
            imageURL: pet.imageURL,
            localImage: selectedCategory?.localImage,
            accentHex: selectedCategoryHex,
            action: .editPet(pet.raw),
            companionSignal: buildCompanionSignal(for: pet)
        )
    }

    /// One evidence-backed idea at a time. Purchase history is account-level,
    /// not proof that a particular pet ate or used a product.
    private func buildCompanionSignal(for pet: HomePetModel) -> HomeCompanionSignal? {
        var candidates: [HomeCompanionSignal] = []
        if let reminder = nextReminder(for: pet) {
            let presentation = PPHomeDataBridge.reminderPresentation(for: reminder)
            let title = (presentation["title"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !title.isEmpty {
                let signal = HomeCompanionSignal(
                    title: HomeModelAdapter.localized("home_companion_signal_care", fallback: "Care reminder"),
                    detail: [title, reminderSubtitle(reminder)].filter { !$0.isEmpty }.joined(separator: " · "),
                    symbol: "calendar.badge.clock", card: nil
                )
                if let date = presentation["fireDate"] as? Date,
                   date.timeIntervalSinceNow <= 48 * 3600 { return signal }
                candidates.append(signal)
            }
        }
        if let categoryID = validCategoryID(for: pet) {
            func matching(_ items: [PetAccessory]) -> [PetAccessory] {
                items.filter { $0.matchesMainCategoryID(categoryID) && $0.isPurchasable }
            }
            func appendProduct(_ items: [PetAccessory], key: String, fallback: String,
                               symbol: String, kind: HomeCardKind, context: PPCellContext) {
                guard let card = HomeModelAdapter.cards(from: items, context: context, kind: kind, limit: 1).first,
                      !card.viewModel.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                candidates.append(HomeCompanionSignal(title: HomeModelAdapter.localized(key, fallback: fallback),
                                                       detail: card.viewModel.title, symbol: symbol, card: card))
            }
            if state.isUserLoggedIn, let ownerUID = companionOrderOwnerUID,
               ownerUID == Auth.auth().currentUser?.uid {
                appendProduct(matching(buyAgainAccessories), key: "home_companion_signal_repeat",
                              fallback: "From your recent orders · matching category", symbol: "arrow.clockwise",
                              kind: .buyAgain, context: .forMarket)
            }
            appendProduct(matching(scopedInventory(.food, categoryID: categoryID)).sorted { $0.createdAt > $1.createdAt },
                          key: "home_companion_signal_food", fallback: "Food to explore", symbol: "fork.knife",
                          kind: .food, context: .forFood)
            appendProduct(matching(scopedInventory(.accessories, categoryID: categoryID)).sorted { $0.createdAt > $1.createdAt },
                          key: "home_companion_signal_accessory", fallback: "Accessories to explore", symbol: "sparkles",
                          kind: .accessory, context: .forMarket)
        }
        guard !candidates.isEmpty else { return nil }
        let day = Calendar.current.ordinality(of: .day, in: .era, for: Date()) ?? 0
        return candidates[day % candidates.count]
    }

    func performCompanionSignal(_ page: HomeHeroPage) {
        guard page.kind == .pet,
              page.id == selectedPet.map({ "pet-\($0.id)" }),
              let signal = page.companionSignal else { return }
        if let card = signal.card {
            if card.kind == .buyAgain {
                guard let ownerUID = companionOrderOwnerUID, ownerUID == Auth.auth().currentUser?.uid else { return }
            }
            guard let product = card.viewModel.modelObject as? PetAccessory,
                  let categoryID = validCategoryID(for: selectedPet),
                  product.matchesMainCategoryID(categoryID), product.isPurchasable else { return }
            pauseHeroForNavigation()
            router.openDetails(for: card)
        } else {
            performHeroAction(page)
        }
    }

    private func buildPriorityActions() -> [HomePriorityAction] {
        return [
            HomePriorityAction(
                id: "shop",
                title: HomeModelAdapter.localized(
                    "home_pulse_priority_shop",
                    fallback: "Shop"
                ),
                subtitle: HomeModelAdapter.localized(
                    "home_pulse_priority_shop_subtitle",
                    fallback: "Food & essentials"
                ),
                systemImage: "bag.fill",
                accent: .ppQuickActionShopping,
                destination: .shop
            ),
            HomePriorityAction(
                id: "food",
                title: HomeModelAdapter.localized(
                    "home_pulse_priority_food",
                    fallback: "Food"
                ),
                subtitle: HomeModelAdapter.localized(
                    "home_pulse_priority_food_subtitle",
                    fallback: "Nutrition & treats"
                ),
                systemImage: "pet-food",
                accent: .ppQuickActionFood,
                destination: .food
            ),
            HomePriorityAction(
                id: "ads",
                title: HomeModelAdapter.localized(
                    "home_pulse_priority_market",
                    fallback: "Pets"
                ),
                subtitle: HomeModelAdapter.localized(
                    "home_pulse_priority_market_subtitle",
                    fallback: "Listings & adoption"
                ),
                systemImage: "heart.fill",
                accent: .ppQuickActionAnimals,
                destination: .advertisements
            ),
            HomePriorityAction(
                id: "vet",
                title: HomeModelAdapter.localized(
                    "home_pulse_priority_vet",
                    fallback: "Veterinary"
                ),
                subtitle: HomeModelAdapter.localized(
                    "home_pulse_priority_vet_subtitle",
                    fallback: "Clinics & care"
                ),
                systemImage: "cross.case.fill",
                accent: .ppQuickActionCommunity,
                destination: .veterinary
            ),
            HomePriorityAction(
                id: "pharmacy",
                title: HomeModelAdapter.localized(
                    "home_pulse_priority_pharmacy",
                    fallback: "Pharmacy"
                ),
                subtitle: HomeModelAdapter.localized(
                    "home_pulse_priority_pharmacy_subtitle",
                    fallback: "Pet medicines"
                ),
                systemImage: "pills.fill",
                accent: .ppQuickActionServices,
                destination: .pharmacy
            ),
            HomePriorityAction(
                id: "services",
                title: HomeModelAdapter.localized(
                    "home_pulse_priority_services",
                    fallback: "Services"
                ),
                subtitle: HomeModelAdapter.localized(
                    "home_pulse_priority_services_subtitle",
                    fallback: "Grooming & training"
                ),
                systemImage: "hands.sparkles.fill",
                accent: .ppQuickActionServices,
                destination: .services
            ),
            HomePriorityAction(
                id: "adopt",
                title: HomeModelAdapter.localized(
                    "home_pulse_priority_adopt",
                    fallback: "Adopt"
                ),
                subtitle: HomeModelAdapter.localized(
                    "home_pulse_priority_adopt_subtitle",
                    fallback: "Pets looking for a home"
                ),
                systemImage: "pawprint.fill",
                accent: .ppAdoptionInk,
                destination: .adopt
            ),
        ]
    }

    private func buildSections() -> [HomeSectionModel] {
        let selectedCategoryID = state.selectedMainKindID
        let audience = marketplaceAudience(for: selectedCategoryID)
        let relevantAccessories: [PetAccessory]
        let relevantFood: [PetAccessory]
        let relevantMedicines: [PetAccessory]
        let relevantAds: [PetAd]
        let relevantNearbyAds: [PetAd]
        let relevantServices: [ServiceModel]

        if let selectedCategoryID {
            // Category context is strict. A missing or still-loading category
            // result is represented by an empty shelf, never substituted with
            // a capped global feed from another species.
            let rawCategoryAccessories = scopedInventory(.accessories, categoryID: selectedCategoryID)
                .filter {
                    $0.matchesMainCategoryID(selectedCategoryID)
                }
            let seed = currentDiversitySeed(for: selectedCategoryID)
            relevantAccessories = Self.diversifiedAccessories(rawCategoryAccessories, seed: seed)
            relevantFood = scopedInventory(.food, categoryID: selectedCategoryID)
            relevantMedicines = medicines.filter { $0.matchesMainCategoryID(selectedCategoryID) }
            let key = HomeScopeKey(categoryID: selectedCategoryID, source: PPHomeBridgeSource.advertisements.rawValue)
            if case let .advertisements(items)? = scopedShelves[key].value {
                relevantAds = items.filter { integerValue($0, key: "category") == selectedCategoryID }
            } else {
                relevantAds = []
            }
            relevantNearbyAds = nearbyAdvertisements.filter {
                integerValue($0, key: "category") == selectedCategoryID
            }
            let serviceKey = HomeScopeKey(categoryID: selectedCategoryID, source: PPHomeBridgeSource.services.rawValue)
            if case let .services(items)? = scopedShelves[serviceKey].value {
                relevantServices = items
            } else {
                relevantServices = []
            }
        } else {
            let seed = currentDiversitySeed(for: nil)
            relevantAccessories = Self.diversifiedAccessories(accessories, seed: seed)
            relevantFood = food
            relevantMedicines = medicines
            relevantAds = advertisements
            relevantNearbyAds = nearbyAdvertisements
            relevantServices = services
        }

        let usesContextualRecommendations = selectedCategoryID != nil

        // Allocate previews in the Console's section order. Exclude before
        // applying each rail's limit so later rails can reach fresh products.
        // These sets live for this rebuild only; category/pet changes and live
        // refreshes never inherit claims from the previous Home context.
        var displayedInventoryIDs = Set<String>()
        var displayedAdvertisementIDs = Set<String>()
        var displayedServiceIDs = Set<String>()
        // Track actual ID exclusions per published section. Non-empty source
        // arrays alone are not evidence that an earlier preview showed them.
        var excludedInSection = false
        let categoryName = homeCategoryName
        let categoryTitle = selectedCategory?.title
        let languageCode = state.languageCode
        let isLoggedIn = state.isUserLoggedIn
        if cardViewModelCache.count > 512 {
            cardViewModelCache.removeAll(keepingCapacity: true)
            productFactsCache.removeAll(keepingCapacity: true)
        }
        if productFactsCache.count > 512 {
            productFactsCache.removeAll(keepingCapacity: true)
        }

        func cachedViewModel(for object: Any, context: PPCellContext) -> PPUniversalCellViewModel {
            let ref = object as AnyObject
            let key = CardViewModelCacheKey(
                objectID: ObjectIdentifier(ref),
                contextRaw: context.rawValue,
                languageCode: languageCode,
                isLoggedIn: isLoggedIn
            )
            if let existing = cardViewModelCache[key] {
                return existing
            }
            let created = PPHomeDataBridge.viewModel(object: object, context: context)
            cardViewModelCache[key] = created
            return created
        }

        func previewCards(
            from objects: [Any],
            context: PPCellContext,
            kind: HomeCardKind,
            limit: Int = 12
        ) -> [HomeCardModel] {
            let excludedIDs: Set<String>
            switch kind {
            case .accessory, .food, .medicine, .buyAgain:
                excludedIDs = displayedInventoryIDs
            case .advertisement:
                excludedIDs = displayedAdvertisementIDs
            case .service:
                excludedIDs = displayedServiceIDs
            }
            var cards = HomeModelAdapter.cards(
                from: objects,
                context: context,
                kind: kind,
                limit: limit,
                excluding: excludedIDs,
                onExcluded: { excludedInSection = true },
                viewModelProvider: cachedViewModel
            )
            if kind != .advertisement && kind != .service {
                for index in cards.indices {
                    let card = cards[index]
                    if let modelObj = card.viewModel.modelObject {
                        let factsKey = ProductFactsCacheKey(
                            objectID: ObjectIdentifier(modelObj as AnyObject),
                            categoryID: selectedCategoryID,
                            categoryName: categoryName,
                            categoryTitle: categoryTitle,
                            languageCode: languageCode
                        )
                        if let cached = productFactsCache[factsKey] {
                            cards[index].productFacts = cached
                        } else {
                            let computed = HomeProductFacts(
                                card: card, categoryID: selectedCategoryID,
                                categoryName: categoryName, categoryTitle: categoryTitle
                            )
                            productFactsCache[factsKey] = computed
                            cards[index].productFacts = computed
                        }
                    } else {
                        cards[index].productFacts = HomeProductFacts(
                            card: card, categoryID: selectedCategoryID,
                            categoryName: categoryName, categoryTitle: categoryTitle
                        )
                    }
                }
            }
            return cards
        }

        let recommendationCopy = marketplaceSectionCopy(
            for: .recommendations,
            audience: audience,
            usesContext: usesContextualRecommendations
        )
        let advertisementCopy = marketplaceSectionCopy(
            for: .advertisements,
            audience: audience,
            usesContext: !relevantAds.isEmpty
        )
        let accessorySuggestionCopy = marketplaceSectionCopy(
            for: .accessorySuggestions,
            audience: audience,
            usesContext: !relevantAccessories.isEmpty
        )
        let accessoryCopy = marketplaceSectionCopy(
            for: .accessories,
            audience: audience,
            usesContext: !relevantAccessories.isEmpty
        )
        let foodCopy = marketplaceSectionCopy(
            for: .food,
            audience: audience,
            usesContext: !relevantFood.isEmpty
        )
        let medicineCopy = marketplaceSectionCopy(
            for: .medicines,
            audience: audience,
            usesContext: !relevantMedicines.isEmpty
        )
        let nearbyCopy = marketplaceSectionCopy(
            for: .nearbyAdvertisements,
            audience: audience,
            usesContext: !relevantNearbyAds.isEmpty
        )
        let serviceCopy = marketplaceSectionCopy(
            for: .services,
            audience: audience,
            usesContext: !relevantServices.isEmpty
        )

        var result: [HomeSectionModel] = []
        var emitted = Set<Int>()
        for rawID in state.config.orderedSectionIDs
        where state.config.isVisible(rawID) {
            let section: HomeSectionModel?
            var companionSection: HomeSectionModel? = nil
            excludedInSection = false
            switch rawID {
            case HomeLegacySectionID.buyAgain.rawValue:
                let buyAgainCards = previewCards(
                    from: buyAgainAccessories, context: .forMarket,
                    kind: .buyAgain, limit: 8
                )
                guard !buyAgainCards.isEmpty else { continue }
                section = makeSection(
                    kind: .buyAgain,
                    rawID: rawID,
                    copy: localizedSectionCopy(
                        titleKey: "home_pulse_section_buy_again",
                        titleFallback: "Buy again",
                        subtitleKey: "home_pulse_section_buy_again_subtitle",
                        subtitleFallback: "Products resolved from your real order history"
                    ),
                    cards: buyAgainCards,
                    source: PPHomeBridgeSource.orders.rawValue
                )
            case HomeLegacySectionID.suggestions.rawValue:
                let recommendationCards = uniqueCards(
                    previewCards(from: relevantAccessories, context: .forMarket, kind: .accessory, limit: 6) +
                    previewCards(from: relevantAds, context: .forAds, kind: .advertisement, limit: 4)
                )
                section = makeSection(
                    kind: .recommendations,
                    rawID: rawID,
                    copy: recommendationCopy,
                    cards: recommendationCards,
                    source: PPHomeBridgeSource.accessories.rawValue,
                    hasItemsElsewhereOnHome: excludedInSection
                )

                let suggestedServiceCards = previewCards(
                    from: relevantServices,
                    context: .forServices,
                    kind: .service,
                    limit: 8
                )
                let copy = suggestedServicesSectionCopy(
                    audience: audience,
                    usesContext: usesContextualRecommendations || !relevantServices.isEmpty
                )
                companionSection = makeSection(
                    kind: .services,
                    rawID: HomeSuggestedServicesCompanionSectionID,
                    rawConfigSectionID: rawID,
                    copy: copy,
                    cards: suggestedServiceCards,
                    source: PPHomeBridgeSource.services.rawValue
                )
            case HomeLegacySectionID.suggestionAds.rawValue:
                let cards = previewCards(from: relevantAds, context: .forAds, kind: .advertisement, limit: 8)
                section = makeSection(
                    kind: .advertisements,
                    rawID: rawID,
                    copy: advertisementCopy,
                    cards: cards,
                    source: PPHomeBridgeSource.advertisements.rawValue,
                    hasItemsElsewhereOnHome: excludedInSection
                )
            case HomeLegacySectionID.suggestionAccessories.rawValue:
                let cards = previewCards(from: relevantAccessories, context: .forMarket, kind: .accessory, limit: 8)
                section = makeSection(
                    kind: .recommendations,
                    rawID: rawID,
                    copy: accessorySuggestionCopy,
                    cards: cards,
                    source: PPHomeBridgeSource.accessories.rawValue,
                    hasItemsElsewhereOnHome: excludedInSection
                )
            case HomeLegacySectionID.accessories.rawValue:
                let cards = previewCards(from: relevantAccessories, context: .forMarket, kind: .accessory)
                section = makeSection(
                    kind: .accessories,
                    rawID: rawID,
                    copy: accessoryCopy,
                    cards: cards,
                    source: PPHomeBridgeSource.accessories.rawValue,
                    hasItemsElsewhereOnHome: excludedInSection
                )
            case HomeLegacySectionID.lastFood.rawValue:
                section = makeSection(
                    kind: .food,
                    rawID: rawID,
                    copy: foodCopy,
                    cards: previewCards(from: relevantFood, context: .forFood, kind: .food),
                    source: PPHomeBridgeSource.food.rawValue,
                    hasItemsElsewhereOnHome: excludedInSection
                )
            case HomeLegacySectionID.medicines.rawValue:
                section = makeSection(
                    kind: .medicines,
                    rawID: rawID,
                    copy: medicineCopy,
                    cards: previewCards(from: relevantMedicines, context: .forMarket, kind: .medicine),
                    source: PPHomeBridgeSource.medicines.rawValue,
                    hasItemsElsewhereOnHome: excludedInSection
                )
            case HomeLegacySectionID.adsNearby.rawValue:
                let cards = previewCards(from: relevantNearbyAds, context: .forAds, kind: .advertisement)
                section = nearbySection(
                    rawID: rawID,
                    cards: cards,
                    copy: nearbyCopy,
                    hasItemsElsewhereOnHome: excludedInSection
                )
            case HomeLegacySectionID.nearbyServices.rawValue:
                let cards = previewCards(from: relevantServices, context: .forServices, kind: .service)
                section = makeSection(
                    kind: .services,
                    rawID: rawID,
                    copy: serviceCopy,
                    cards: cards,
                    source: PPHomeBridgeSource.services.rawValue,
                    hasItemsElsewhereOnHome: excludedInSection
                )
            default:
                section = nil
            }

            if let section, emitted.insert(section.id).inserted {
                result.append(section)
                // Failed/loading/location-required rows display no cards and
                // must not reserve identities that another row can present.
                if case let .content(cards) = section.state {
                    for card in cards {
                        switch card.kind {
                        case .accessory, .food, .medicine, .buyAgain:
                            displayedInventoryIDs.insert(card.id)
                        case .advertisement:
                            displayedAdvertisementIDs.insert(card.id)
                        case .service:
                            displayedServiceIDs.insert(card.id)
                        }
                    }
                }
            }

            if let companionSection, emitted.insert(companionSection.id).inserted {
                result.append(companionSection)
                if case let .content(cards) = companionSection.state {
                    for card in cards {
                        if card.kind == .service {
                            displayedServiceIDs.insert(card.id)
                        }
                    }
                }
            }
        }
        reconcileShelves(result)
        return result
    }

    private func reconcileShelves(_ sections: [HomeSectionModel]) {
        let context = ShelfContext(account: AppRemoteImagePipeline.bindingScope,
                                   category: state.selectedMainKindID,
                                   pet: state.selectedPetID, rtl: state.isRightToLeft)
        if context != shelfContext {
            shelfContext = context
            shelfGeneration &+= 1
            shelfPositions.removeAll()
            cancelThumbnailWarmup()
        }
        shelfPositions = shelfPositions.filter { id, anchor in
            guard let section = sections.first(where: { $0.id == id }) else { return false }
            if case let .content(cards) = section.state {
                return cards.contains { $0.shelfID == anchor }
            }
            // Retain a bookmark through a transient loading/error state.
            return !section.isDirectory
        }
    }

    func rememberShelf(_ id: Int, item: String, generation: UInt) {
        guard generation == shelfGeneration,
              let section = state.sections.first(where: { $0.id == id }),
              case let .content(cards) = section.state,
              cards.contains(where: { $0.shelfID == item }) else { return }
        shelfPositions[id] = item
    }

    private func cancelThumbnailWarmup() {
        thumbnailTasks.values.forEach { $0.cancel() }
        thumbnailTasks.removeAll()
        thumbnailRequests.removeAll()
    }

    /// Warm one upcoming product row, reusing the display pipeline and its
    /// account isolation. Never start a video or prefetch the whole catalog.
    func prepareNextProducts(after id: Int, largeText: Bool) {
        guard visible, sceneActive, state.connectivity == .online,
              !ProcessInfo.processInfo.isLowPowerModeEnabled,
              shelfContext?.account == AppRemoteImagePipeline.bindingScope,
              let index = state.sections.firstIndex(where: { $0.id == id }) else { return }
        let width: CGFloat
        if #available(iOS 16.0, *) { width = largeText ? 320 : 240 }
        else { width = 240 }
        for next in state.sections.dropFirst(index + 1) {
            guard case let .content(cards) = next.state, let first = cards.first,
                  first.kind != .service, first.kind != .advertisement else { continue }
            for card in cards.prefix(2) {
                guard thumbnailTasks.count < 2, thumbnailRequests.count < 24 else { return }
                guard card.kind != .advertisement, card.kind != .service,
                      !card.viewModel.isVideoMedia,
                      let url = card.viewModel.imageURL, !url.isEmpty else { continue }
                let key = "\(Int(width))|\(url)"
                guard thumbnailRequests.insert(key).inserted else { continue }
                let task = AppRemoteImagePipeline.load(
                    urlString: url, displaySize: CGSize(width: width, height: 144),
                    retryCount: 0, isPrefetch: true
                ) { [weak self] _ in
                    self?.thumbnailTasks.removeValue(forKey: key)
                }
                thumbnailTasks[key] = task
            }
            return
        }
    }

    private func makeSection(
        kind: HomeSectionID,
        rawID: Int,
        rawConfigSectionID: Int? = nil,
        copy: HomeSectionCopy,
        cards: [HomeCardModel],
        source: Int,
        hasItemsElsewhereOnHome: Bool = false
    ) -> HomeSectionModel? {
        // One request should have one loading state and one recovery action.
        // A visible directory owns both. If Admin hides it, the preview
        // under Suggestions remains independently recoverable.
        let directoryOwnsStatus = rawID == HomeSuggestedServicesCompanionSectionID &&
            state.config.isVisible(HomeLegacySectionID.nearbyServices.rawValue)
        if directoryOwnsStatus && cards.isEmpty { return nil }
        let sources = rawID == HomeLegacySectionID.suggestions.rawValue
            ? [PPHomeBridgeSource.accessories.rawValue, PPHomeBridgeSource.advertisements.rawValue] : [source]
        var waiting = false
        var failure: String?
        for id in sources {
            if let categoryID = state.selectedMainKindID, Self.categoryShelfSources.contains(where: { $0.rawValue == id }) {
                let entry = scopedShelves[HomeScopeKey(categoryID: categoryID, source: id)]
                waiting = waiting || (entry.value == nil && entry.request != nil)
                failure = failure ?? entry.failure
            } else {
                waiting = waiting || !loadedSources.contains(id)
                failure = failure ?? sourceErrors[id]
            }
        }
        let renderState: HomeSectionRenderState
        if failure != nil, cards.isEmpty {
            renderState = .failed(
                title: HomeModelAdapter.localized(
                    "home_pulse_section_error_title",
                    fallback: "This section could not load"
                ),
                message: HomeModelAdapter.localized("home_shelf_load_failure", fallback: "You can try loading this section again."),
                retryTitle: HomeModelAdapter.localized(
                    "Retry",
                    fallback: "Retry"
                )
            )
        } else if waiting && cards.isEmpty {
            renderState = .loading
        } else if cards.isEmpty && hasItemsElsewhereOnHome {
            renderState = .alreadyShown
        } else if cards.isEmpty {
            // A configured shelf must retain its published slot even when
            // there are no matching items. The optional child shelf and
            // purchase-history-only Buy Again remain content-dependent.
            guard rawID != HomeSuggestedServicesCompanionSectionID && kind != .buyAgain else { return nil }
            renderState = .empty(
                title: HomeModelAdapter.localized("home_pulse_section_empty_title", fallback: "Nothing to show yet"),
                message: HomeModelAdapter.localized("home_shelf_empty_scope", fallback: "Browse the full catalogue for this section."),
                actionTitle: nil
            )
        } else {
            renderState = .content(cards)
        }

        return HomeSectionModel(
            id: rawID,
            kind: kind,
            title: copy.title,
            subtitle: shelfSubtitle(kind: kind, copy: copy, state: renderState),
            seeAllTitle: HomeModelAdapter.localized(
                "ShowAll",
                fallback: "See all"
            ),
            rawConfigSectionID: rawConfigSectionID ?? rawID,
            state: renderState,
            showsRetryWithContent: failure != nil && !cards.isEmpty && !directoryOwnsStatus
        )
    }

    // Copy reflects confirmed rendered results, not a promise of future content.
    private func shelfSubtitle(kind: HomeSectionID, copy: HomeSectionCopy,
                               state: HomeSectionRenderState) -> String? {
        guard case let .content(cards) = state, !cards.isEmpty else { return nil }
        if kind != .buyAgain, let name = personalizedPetName {
            return String(format: HomeModelAdapter.localized("home_shelf_pet_picks_format",
                fallback: "%@’s picks"), name)
        }
        // Keep the useful recency signal without repeating the food heading.
        if kind == .food && selectedCategory == nil {
            return HomeModelAdapter.localized("home_shelf_new_arrivals", fallback: "New arrivals")
        }
        return copy.subtitle == copy.title ? nil : copy.subtitle
    }

    private func nearbySection(
        rawID: Int,
        cards: [HomeCardModel],
        copy: HomeSectionCopy,
        hasItemsElsewhereOnHome: Bool
    ) -> HomeSectionModel? {
        if !state.location.hasCoordinate {
            return HomeSectionModel(
                id: rawID,
                kind: .nearbyAdvertisements,
                title: copy.title,
                subtitle: HomeModelAdapter.localized(
                    "home_pulse_nearby_location_needed",
                    fallback: "Choose a location to see genuine nearby results."
                ),
                seeAllTitle: nil,
                rawConfigSectionID: rawID,
                state: .empty(
                    title: HomeModelAdapter.localized(
                        "home_pulse_location_empty_title",
                        fallback: "Nearby discovery needs an area"
                    ),
                    message: HomeModelAdapter.localized(
                        "home_pulse_location_empty_message",
                        fallback: "Use your location or choose an area manually."
                    ),
                    actionTitle: HomeModelAdapter.localized(
                        "home_pulse_choose_area",
                        fallback: "Choose area"
                    )
                )
            )
        }

        let subtitle = showingRecentNearbyFallback
            ? HomeModelAdapter.localized(
                "home_pulse_nearby_recent_fallback",
                fallback: "Few nearby results — showing recent listings"
            )
            : state.location.areaName
        let resolvedSubtitle = subtitle.isEmpty
            ? HomeModelAdapter.localized(
                "home_pulse_section_nearby_subtitle",
                fallback: "Choose an area for nearby discovery"
            )
            : subtitle
        guard let baseSection = makeSection(
            kind: .nearbyAdvertisements,
            rawID: rawID,
            copy: copy,
            cards: cards,
            source: PPHomeBridgeSource.nearbyAdvertisements.rawValue,
            hasItemsElsewhereOnHome: hasItemsElsewhereOnHome
        ) else {
            return nil
        }
        return HomeSectionModel(
            id: baseSection.id,
            kind: baseSection.kind,
            title: baseSection.title,
            subtitle: {
                guard case let .content(items) = baseSection.state, !items.isEmpty else { return nil }
                return [baseSection.subtitle.flatMap { personalizedPetName != nil ? $0 : nil }, resolvedSubtitle]
                    .compactMap { $0 }.joined(separator: " · ")
            }(),
            seeAllTitle: baseSection.seeAllTitle,
            rawConfigSectionID: baseSection.rawConfigSectionID,
            state: baseSection.state,
            showsRetryWithContent: baseSection.showsRetryWithContent
        )
    }

    private func marketplaceAudience(
        for selectedCategoryID: Int?
    ) -> HomeMarketplaceAudience {
        guard let selectedCategoryID else { return .general }
        if let petCategoryID = selectedPet?.categoryID,
           petCategoryID == selectedCategoryID {
            return .pet
        }
        guard let categoryTitle = state.categories.first(where: {
            HomeModelAdapter.mainKindID($0.raw) == selectedCategoryID
        })?.title.trimmingCharacters(in: .whitespacesAndNewlines),
        !categoryTitle.isEmpty else {
            return .general
        }
        return .category(categoryTitle)
    }

    private func marketplaceSectionCopy(
        for kind: HomeMarketplaceFeedKind,
        audience: HomeMarketplaceAudience,
        usesContext: Bool
    ) -> HomeSectionCopy {
        if usesContext {
            switch audience {
            case .pet:
                return petSectionCopy(for: kind)
            case let .category(categoryTitle):
                return categorySectionCopy(for: kind, title: categoryTitle)
            case .general:
                break
            }
        }
        return generalSectionCopy(for: kind)
    }

    private func suggestedServicesSectionCopy(
        audience: HomeMarketplaceAudience,
        usesContext: Bool
    ) -> HomeSectionCopy {
        if usesContext {
            switch audience {
            case .pet:
                return petSectionCopy(for: .services)
            case let .category(categoryTitle):
                return categorySectionCopy(for: .services, title: categoryTitle)
            case .general:
                break
            }
        }
        return localizedSectionCopy(
            titleKey: "home_pulse_section_suggested_services",
            titleFallback: "Explore services",
            subtitleKey: "home_pulse_section_suggested_services_subtitle",
            subtitleFallback: "Grooming, training and care offers"
        )
    }

    private func petSectionCopy(
        for kind: HomeMarketplaceFeedKind
    ) -> HomeSectionCopy {
        if let name = personalizedPetName {
            let key: String?
            switch kind {
            case .recommendations: key = "home_for_pet_recommendations"
            case .accessories, .accessorySuggestions: key = "home_for_pet_essentials"
            case .food: key = "home_for_pet_food"
            case .medicines: key = "home_for_pet_medicines"
            case .services: key = "home_for_pet_care"
            default: key = nil
            }
            if let key {
                return HomeSectionCopy(
                    title: String(format: HomeModelAdapter.localized(key, fallback: "For %@"), name),
                    subtitle: HomeModelAdapter.localized("home_personal_category_basis", fallback: "Based on the selected pet’s category")
                )
            }
        }
        switch kind {
        case .recommendations:
            return localizedSectionCopy(
                titleKey: "home_pulse_section_relevant",
                titleFallback: "Relevant for your pet",
                subtitleKey: "home_pulse_section_relevant_subtitle",
                subtitleFallback: "Matched to the selected pet category"
            )
        case .advertisements:
            return localizedSectionCopy(
                titleKey: "home_pulse_section_relevant_ads",
                titleFallback: "Pet listings for you",
                subtitleKey: "home_pulse_section_relevant_ads_subtitle",
                subtitleFallback: "Listings matched to the selected pet category"
            )
        case .accessorySuggestions:
            return localizedSectionCopy(
                titleKey: "home_pulse_section_relevant_accessories",
                titleFallback: "Essentials for your pet",
                subtitleKey: "home_pulse_section_relevant_accessories_subtitle",
                subtitleFallback: "Products matched to the selected pet category"
            )
        case .accessories:
            return localizedSectionCopy(
                titleKey: "home_pulse_section_pet_featured",
                titleFallback: "Featured for your pet",
                subtitleKey: "home_pulse_section_relevant_accessories_subtitle",
                subtitleFallback: "Products matched to the selected pet category"
            )
        case .food:
            return localizedSectionCopy(
                titleKey: "home_pulse_section_pet_food",
                titleFallback: "Food for your pet",
                subtitleKey: "home_pulse_section_relevant_subtitle",
                subtitleFallback: "Matched to the selected pet category"
            )
        case .medicines:
            return localizedSectionCopy(
                titleKey: "home_pulse_section_pet_medicines",
                titleFallback: "Medicines for your pet",
                subtitleKey: "home_pulse_section_relevant_subtitle",
                subtitleFallback: "Matched to the selected pet category"
            )
        case .nearbyAdvertisements:
            return localizedSectionCopy(
                titleKey: "home_pulse_section_pet_listings",
                titleFallback: "Listings for your pet",
                subtitleKey: "home_pulse_section_relevant_subtitle",
                subtitleFallback: "Matched to the selected pet category"
            )
        case .services:
            return localizedSectionCopy(
                titleKey: "home_pulse_section_pet_services",
                titleFallback: "Care for your pet",
                subtitleKey: "home_pulse_section_relevant_subtitle",
                subtitleFallback: "Matched to the selected pet category"
            )
        }
    }

    private struct HomeCategoryCopyForms {
        let raw: String
        let definite: String
        let dative: String
    }

    /// Arabic category grammar is presentation metadata keyed by the stable
    /// backend numeric ID. It never changes category identity or backend data,
    /// and unknown future categories safely keep their localized server title.
    private func categoryCopyForms(
        title: String,
        categoryID: Int?
    ) -> HomeCategoryCopyForms {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Language.isRTL() else {
            return HomeCategoryCopyForms(
                raw: trimmed,
                definite: trimmed,
                dative: trimmed
            )
        }

        if let categoryID,
           [1, 2, 3, 4, 5, 6, 7, 10, 11].contains(categoryID) {
            return HomeCategoryCopyForms(
                raw: trimmed,
                definite: HomeModelAdapter.localized(
                    "home_species_\(categoryID)_definite",
                    fallback: trimmed
                ),
                dative: HomeModelAdapter.localized(
                    "home_species_\(categoryID)_dative",
                    fallback: trimmed
                )
            )
        }

        // Unknown future categories still receive safe Arabic morphology. If
        // the server title already carries the definite article, reuse it and
        // remove only that article before applying the dative form.
        let hasDefiniteArticle = trimmed.hasPrefix("ال")
        let root = hasDefiniteArticle
            ? String(trimmed.dropFirst(2))
            : trimmed
        let definite = hasDefiniteArticle
            ? trimmed
            : String(
                format: HomeModelAdapter.localized(
                    "home_species_unknown_definite_format",
                    fallback: "%@"
                ),
                root
            )
        let dative = String(
            format: HomeModelAdapter.localized(
                "home_species_unknown_dative_format",
                fallback: "%@"
            ),
            root
        )
        return HomeCategoryCopyForms(
            raw: trimmed,
            definite: definite,
            dative: dative
        )
    }

    private func isolatedCategoryCopyValue(_ value: String) -> String {
        let containsLatin = value.range(
            of: "[a-zA-Z]",
            options: .regularExpression
        ) != nil
        return containsLatin ? "\u{2068}\(value)\u{2069}" : value
    }

    private func categorySectionCopy(
        for kind: HomeMarketplaceFeedKind,
        title categoryTitle: String
    ) -> HomeSectionCopy {
        let titleKey: String
        let titleFallback: String
        switch kind {
        case .recommendations:
            titleKey = "home_pulse_section_category_picks_format"
            titleFallback = "Picks for %@"
        case .advertisements, .nearbyAdvertisements:
            titleKey = "home_pulse_section_category_listings_format"
            titleFallback = "Listings for %@"
        case .accessorySuggestions:
            titleKey = "home_pulse_section_category_accessories_format"
            titleFallback = "Essentials for %@"
        case .accessories:
            titleKey = "home_pulse_section_category_featured_format"
            titleFallback = "Featured for %@"
        case .food:
            titleKey = "home_pulse_section_category_food_format"
            titleFallback = "Food for %@"
        case .medicines:
            titleKey = "home_pulse_section_category_medicines_format"
            titleFallback = "Medicines for %@"
        case .services:
            titleKey = "home_pulse_section_category_services_format"
            titleFallback = "Services for %@"
        }

        let forms = categoryCopyForms(
            title: categoryTitle,
            categoryID: state.selectedMainKindID
        )
        let value: String
        switch kind {
        case .recommendations, .advertisements, .nearbyAdvertisements:
            value = forms.definite
        case .accessorySuggestions, .accessories, .food, .medicines, .services:
            value = forms.dative
        }

        return formattedSectionCopy(
            titleKey: titleKey,
            titleFallback: titleFallback,
            value: isolatedCategoryCopyValue(value),
            subtitleKey: "home_pulse_section_selected_category_subtitle",
            subtitleFallback: "Matched to the category you selected"
        )
    }

    private func generalSectionCopy(
        for kind: HomeMarketplaceFeedKind
    ) -> HomeSectionCopy {
        switch kind {
        case .recommendations:
            return localizedSectionCopy(
                titleKey: "home_pulse_section_picked",
                titleFallback: "From the marketplace",
                subtitleKey: "home_pulse_section_picked_subtitle",
                subtitleFallback: "A fresh mix from across Pure Pets"
            )
        case .advertisements:
            return localizedSectionCopy(
                titleKey: "home_pulse_section_listings",
                titleFallback: "New pet listings",
                subtitleKey: "home_pulse_section_listings_subtitle",
                subtitleFallback: "Recent approved pet listings"
            )
        case .accessorySuggestions:
            return localizedSectionCopy(
                titleKey: "home_pulse_section_accessories_latest",
                titleFallback: "New and featured accessories",
                subtitleKey: "home_pulse_section_accessories_subtitle",
                subtitleFallback: "Offers first, followed by the newest arrivals"
            )
        case .accessories:
            return localizedSectionCopy(
                titleKey: "home_pulse_section_accessories",
                titleFallback: "Featured accessories",
                subtitleKey: "home_pulse_section_accessories_subtitle",
                subtitleFallback: "Offers first, followed by the newest arrivals"
            )
        case .food:
            return localizedSectionCopy(
                titleKey: "home_pulse_section_food",
                titleFallback: "New food arrivals",
                subtitleKey: "home_pulse_section_food_subtitle",
                subtitleFallback: "Recently added food and nutrition"
            )
        case .medicines:
            return localizedSectionCopy(
                titleKey: "home_pulse_section_medicines",
                titleFallback: "Pet medicines and health",
                subtitleKey: "home_pulse_section_medicines_subtitle",
                subtitleFallback: "Browse pharmacy products and care supplies"
            )
        case .nearbyAdvertisements:
            if showingRecentNearbyFallback {
                return localizedSectionCopy(
                    titleKey: "home_pulse_section_listings",
                    titleFallback: "New pet listings",
                    subtitleKey: "home_pulse_nearby_recent_fallback",
                    subtitleFallback: "Few nearby results - showing recent listings"
                )
            }
            return localizedSectionCopy(
                titleKey: "home_pulse_section_nearby",
                titleFallback: "Near your area",
                subtitleKey: "home_pulse_section_nearby_subtitle",
                subtitleFallback: "Choose an area for nearby discovery"
            )
        case .services:
            return localizedSectionCopy(
                titleKey: "home_pulse_section_services",
                titleFallback: "Services",
                subtitleKey: "home_pulse_section_services_subtitle",
                subtitleFallback: "Recently added grooming, training, and provider offers"
            )
        }
    }

    private func localizedSectionCopy(
        titleKey: String,
        titleFallback: String,
        subtitleKey: String,
        subtitleFallback: String
    ) -> HomeSectionCopy {
        HomeSectionCopy(
            title: HomeModelAdapter.localized(
                titleKey,
                fallback: titleFallback
            ),
            subtitle: HomeModelAdapter.localized(
                subtitleKey,
                fallback: subtitleFallback
            )
        )
    }

    private func formattedSectionCopy(
        titleKey: String,
        titleFallback: String,
        value: String,
        subtitleKey: String,
        subtitleFallback: String
    ) -> HomeSectionCopy {
        let format = HomeModelAdapter.localized(
            titleKey,
            fallback: titleFallback
        )
        return HomeSectionCopy(
            title: String(format: format, value),
            subtitle: HomeModelAdapter.localized(
                subtitleKey,
                fallback: subtitleFallback
            )
        )
    }

    private func sourceIDs(for section: HomeSectionID) -> [Int] {
        switch section {
        case .currentOrder, .buyAgain:
            return [PPHomeBridgeSource.orders.rawValue]
        case .recommendations:
            return [
                PPHomeBridgeSource.accessories.rawValue,
                PPHomeBridgeSource.advertisements.rawValue,
            ]
        case .accessories:
            return [PPHomeBridgeSource.accessories.rawValue]
        case .advertisements:
            return [PPHomeBridgeSource.advertisements.rawValue]
        case .food:
            return [PPHomeBridgeSource.food.rawValue]
        case .medicines:
            return [PPHomeBridgeSource.medicines.rawValue]
        case .nearbyAdvertisements:
            return [PPHomeBridgeSource.nearbyAdvertisements.rawValue]
        case .services:
            return [PPHomeBridgeSource.services.rawValue]
        }
    }

    private func locationPresentation(
        _ state: PPHomeBridgeLocationState
    ) -> HomeLocationPresentation {
        switch state {
        case .notDetermined: return .notDetermined
        case .loading: return .loading
        case .ready: return .ready
        case .denied: return .denied
        case .restricted: return .restricted
        case .failed: return .failed
        @unknown default: return .failed
        }
    }

    var homeCategoryName: String? {
        guard let title = selectedCategory?.title, !title.isEmpty else { return nil }
        return HomeModelAdapter.isolated(categoryCopyForms(title: title, categoryID: state.selectedMainKindID).definite)
    }

    func directoryTitle(for kind: HomeSectionID) -> String {
        switch kind {
        case .services:
            if let category = homeCategoryName {
                return String(format: HomeModelAdapter.localized("home_browse_services_for", fallback: "Browse all services for %@"), category)
            }
            return HomeModelAdapter.localized("home_directory_services", fallback: "Browse all services")
        case .advertisements:
            return HomeModelAdapter.localized("home_directory_listings", fallback: "Browse listings")
        case .nearbyAdvertisements:
            return HomeModelAdapter.localized("home_directory_nearby", fallback: "Browse nearby listings")
        case .food:
            return HomeModelAdapter.localized("home_directory_food", fallback: "Browse food")
        case .medicines:
            return HomeModelAdapter.localized("home_directory_pharmacy", fallback: "Open pharmacy")
        case .recommendations, .accessories:
            return HomeModelAdapter.localized("home_directory_supplies", fallback: "Browse supplies")
        case .buyAgain, .currentOrder:
            return HomeModelAdapter.localized("ShowAll", fallback: "See all")
        }
    }

    var companionShoppingHeadline: String? {
        guard let category = homeCategoryName else { return nil }
        return String(format: HomeModelAdapter.localized("home_companion_shop_headline", fallback: "Shop for %@"),
                      category)
    }

    var shoppingTitle: String? {
        guard let title = selectedCategory?.title, !title.isEmpty else { return nil }
        let category = categoryCopyForms(title: title, categoryID: state.selectedMainKindID).dative
        return String(format: HomeModelAdapter.localized("home_living_shop_for", fallback: "Shop for %@"),
                      isolatedCategoryCopyValue(category))
    }

    var selectedCategory: HomeCategoryModel? {
        guard let selectedID = state.selectedMainKindID else { return nil }
        return state.categories.first {
            HomeModelAdapter.mainKindID($0.raw) == selectedID
        }
    }

    private var selectedCategoryHex: String {
        guard let category = selectedCategory else { return "CB2654" }
        return normalizedHex(
            hexString(from: category.accent) ?? "",
            fallback: "CB2654"
        )
    }

    private func nextReminder(for pet: HomePetModel) -> NSObject? {
        petReminders.filter { reminder in
            let presentation = PPHomeDataBridge.reminderPresentation(for: reminder)
            return presentation["petID"] as? String == pet.id &&
                (presentation["enabled"] as? NSNumber)?.boolValue == true
        }.min { lhs, rhs in
            let left = PPHomeDataBridge.reminderPresentation(for: lhs)["fireDate"] as? Date ?? .distantFuture
            let right = PPHomeDataBridge.reminderPresentation(for: rhs)["fireDate"] as? Date ?? .distantFuture
            return left < right
        }
    }

    private func reminderSubtitle(_ reminder: NSObject) -> String {
        let presentation =
            PPHomeDataBridge.reminderPresentation(for: reminder)
        guard let date = presentation["fireDate"] as? Date else {
            return presentation["typeText"] as? String ?? ""
        }
        let formatter: RelativeDateTimeFormatter
        if let cached = relativeDateFormatters[state.languageCode] {
            formatter = cached
        } else {
            let created = RelativeDateTimeFormatter()
            created.locale = Locale(identifier: state.languageCode)
            created.unitsStyle = .full
            relativeDateFormatters[state.languageCode] = created
            formatter = created
        }
        return formatter.localizedString(for: date, relativeTo: Date())
    }

    private func pauseHeroForNavigation() {
        heroPauseGeneration += 1
        let generation = heroPauseGeneration
        heroInteractionActive = true
        restartHeroRotation()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            guard let self,
                  generation == self.heroPauseGeneration,
                  self.visible
            else {
                return
            }
            self.heroInteractionActive = false
            self.restartHeroRotation()
        }
    }

    private func pausePromotionForNavigation() {
        promotionPauseGeneration += 1
        let generation = promotionPauseGeneration
        promotionInteractionActive = true
        restartPromotionRotation()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            guard let self,
                  generation == self.promotionPauseGeneration,
                  self.visible
            else {
                return
            }
            self.promotionInteractionActive = false
            self.restartPromotionRotation()
        }
    }

    private func restartHeroRotation() {
        heroRotationTask?.cancel()
        heroRotationTask = nil
        // Only the legacy hero has pages. Promotions have their own rotation task.
        guard !PPHomeHeroFlags.UseHeroV2 else { return }
        guard visible,
              sceneActive,
              !verticalScrollActive,
              !heroInteractionActive,
              !reduceMotion,
              !voiceOverRunning,
              !switchControlRunning,
              state.heroPages.count > 1
        else {
            return
        }

        heroRotationTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task<Never, Never>.sleep(
                    nanoseconds: 7_000_000_000
                )
                guard !Task.isCancelled, let self, !self.verticalScrollActive else { return }
                self.advanceHero()
            }
        }
    }

    /// The offer carousel is data-driven. Its timer belongs to the long-lived
    /// Home store rather than the transient stage body so a cache-to-live
    /// update (one card to several cards) cannot strand the visible page.
    private func restartPromotionRotation() {
        promotionRotationTask?.cancel()
        promotionRotationTask = nil
        promotionRotationGeneration += 1
        let rotationGeneration = promotionRotationGeneration
        guard visible,
              promotionStageVisible,
              sceneActive,
              !verticalScrollActive,
              !promotionInteractionActive,
              !voiceOverRunning,
              !switchControlRunning,
              !reduceMotion,
              state.promotionPages.count > 1,
              state.promotionPages.indices.contains(promotionIndex)
        else {
            return
        }

        let page = state.promotionPages[promotionIndex]
        guard !promotionUserPaused, !promotionLookupActive, !promotionAccessibilitySize,
              page.autoScrollInterval.isFinite,
              page.autoScrollInterval > 0, page.campaignLoops || promotionIndex < state.promotionPages.count - 1
        else { return }
        let interval = min(max(2.0, page.autoScrollInterval), 86_400)
        promotionRotationTask = Task { @MainActor [weak self] in
            do {
                try await Task<Never, Never>.sleep(
                    nanoseconds: UInt64(interval * 1_000_000_000)
                )
            } catch {
                return
            }
            guard !Task.isCancelled,
                  let self,
                  rotationGeneration == self.promotionRotationGeneration,
                  self.visible,
                  self.promotionStageVisible,
                  self.sceneActive,
                  !self.verticalScrollActive,
                  !self.promotionInteractionActive,
                  !self.voiceOverRunning,
                  !self.switchControlRunning,
                  !self.reduceMotion
            else {
                return
            }
            self.advancePromotion()
        }
    }

    private func installObservers() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(
            forName: Notification.Name("PPHomeCampaignLookupActive"), object: nil, queue: .main
        ) { [weak self] notification in
            let active = (notification.object as? NSNumber)?.boolValue == true
            Task { @MainActor [weak self] in
                guard let self, self.promotionLookupActive != active else { return }
                self.promotionLookupActive = active
                self.restartPromotionRotation()
            }
        })
        let cartNames = [
            "CartUpdated",
            "kCartUpdatedNotification",
            "PPCartDidChangeNotification",
            "CartManagerCartDidUpdateNotification",
        ]
        for name in cartNames {
            observers.append(
                center.addObserver(
                    forName: Notification.Name(name),
                    object: nil,
                    queue: .main
                ) { [weak self] _ in
                    Task { @MainActor [weak self] in
                        guard let self else { return }
                        let count = PPHomeDataBridge.currentCartItemCount()
                        if self.state.cartCount != count { self.state.cartCount = count }
                    }
                }
            )
        }

        for name in ["LanguageDidChangeNotification", "PPLanguageDidChangeNotification"] {
            observers.append(
                center.addObserver(
                    forName: Notification.Name(name),
                    object: nil,
                    queue: .main
                ) { [weak self] _ in
                    Task { @MainActor [weak self] in
                        guard let self else { return }
                        self.state.languageCode =
                            Language.currentLanguageCode() ?? "ar"
                        self.state.isRightToLeft = Language.isRTL()
                        self.syncPromotionContext()
                        self.cardViewModelCache.removeAll(keepingCapacity: true)
                        self.productFactsCache.removeAll(keepingCapacity: true)
                        self.rebuildState()
                    }
                }
            )
        }

        observers.append(
            center.addObserver(
                forName: Notification.Name("PPMarketplaceAccentColorPreferenceDidChangeNotification"),
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.rebuildState()
                    self.broadcastActiveAccentColorIfNeeded()
                }
            }
        )

        observers.append(
            center.addObserver(
                forName: UIAccessibility.voiceOverStatusDidChangeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.setVoiceOverRunning(UIAccessibility.isVoiceOverRunning)
                }
            }
        )
        observers.append(
            center.addObserver(
                forName: UIAccessibility.switchControlStatusDidChangeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.setSwitchControlRunning(
                        UIAccessibility.isSwitchControlRunning
                    )
                }
            }
        )
        observers.append(
            center.addObserver(
                forName: UIAccessibility.reduceMotionStatusDidChangeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.setReduceMotion(UIAccessibility.isReduceMotionEnabled)
                }
            }
        )
    }

    private func uniqueCards(_ cards: [HomeCardModel]) -> [HomeCardModel] {
        var seen = Set<String>()
        return cards.filter { seen.insert($0.shelfID).inserted }
    }

    private func integerValue(_ object: NSObject, key: String) -> Int {
        guard object.responds(to: NSSelectorFromString(key)),
              let value = object.value(forKey: key) as? NSNumber
        else {
            return 0
        }
        return value.intValue
    }

    private func stringValue(_ object: NSObject, key: String) -> String {
        guard object.responds(to: NSSelectorFromString(key)),
              let value = object.value(forKey: key) as? String
        else {
            return ""
        }
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func normalizedHex(_ value: String, fallback: String) -> String {
        let trimmed = value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
            .uppercased()
        let allowed = CharacterSet(charactersIn: "0123456789ABCDEF")
        guard [6, 8].contains(trimmed.count),
              trimmed.unicodeScalars.allSatisfy(allowed.contains)
        else {
            return fallback
        }
        return String(trimmed.prefix(6))
    }

    private func hexString(from color: UIColor?) -> String? {
        guard let color else { return nil }
        let resolvedColor = color.resolvedColor(with: UITraitCollection.current)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0

        guard resolvedColor.getRed(
            &red,
            green: &green,
            blue: &blue,
            alpha: &alpha
        ) else {
            return nil
        }

        return String(
            format: "%02X%02X%02X",
            colorByte(red),
            colorByte(green),
            colorByte(blue)
        )
    }

    private func colorByte(_ component: CGFloat) -> Int {
        min(255, max(0, Int(round(component * 255))))
    }

    private func currentDiversitySeed(for categoryID: Int?) -> Int {
        let catKey = categoryID ?? 0
        let visit = categoryVisitCounters[catKey, default: 0]
        return Self.sessionLaunchSeed ^ (catKey &* 7919) ^ (visit &* 104729)
    }

    static func diversifiedAccessories(
        _ items: [PetAccessory],
        seed: Int
    ) -> [PetAccessory] {
        guard items.count > 1 else { return items }

        let inStock = items.filter { $0.isPurchasable }
        let outOfStock = items.filter { !$0.isPurchasable }

        func permute(_ list: [PetAccessory], initialSeed: Int) -> [PetAccessory] {
            guard list.count > 1 else { return list }
            var array = list
            var s = abs(initialSeed)
            for i in stride(from: array.count - 1, through: 1, by: -1) {
                s = (s &* 1103515245 &+ 12345) & 0x7fffffff
                let j = s % (i + 1)
                array.swapAt(i, j)
            }
            return array
        }

        if inStock.isEmpty {
            return permute(outOfStock, initialSeed: seed)
        }

        let permutedInStock = permute(inStock, initialSeed: seed)
        let permutedOutOfStock = permute(outOfStock, initialSeed: seed &+ 31)

        return permutedInStock + permutedOutOfStock
    }
}
