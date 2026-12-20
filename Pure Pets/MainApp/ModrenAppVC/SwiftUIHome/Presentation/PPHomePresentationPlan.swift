import Foundation

// MARK: - Registry

/// Stable raw Home section identifiers owned by `AppConfigCol/HomeConfig`.
///
/// These integers are the persisted Console contract. They are declared once
/// here so the resolver, the renderer, and the tests all read the same registry
/// instead of repeating literals. No identifier is renamed, reused, or
/// reinterpreted.
enum PPHomeSectionRegistry {
    static let hero = 0
    static let quickActions = 1
    static let currentOrders = 2
    static let carousel = 4
    static let mainKinds = 5
    static let suggestions = 6
    static let accessories = 7
    static let petProfile = 8
    static let premiumCare = 9
    static let lastFood = 10
    static let nearbyServices = 11
    static let adsNearby = 12
    static let adopt = 13
    static let buyAgain = 14
    static let premiumSearch = 15
    static let providerCategoryNav = 16
    static let marketplaceHero = 17
    static let suggestionAds = 18
    static let suggestionAccessories = 19
    static let pureLens = 20
    static let medicines = 21
    static let community = 22
    static let smartShortcuts = 23

    /// Every identifier this renderer can present. Anything else is retained
    /// with its original identity and deliberately not rendered.
    static let supported: Set<Int> = [
        hero, quickActions, currentOrders, carousel, mainKinds, suggestions,
        accessories, petProfile, premiumCare, lastFood, nearbyServices,
        adsNearby, adopt, buyAgain, premiumSearch, providerCategoryNav,
        marketplaceHero, suggestionAds, suggestionAccessories, pureLens,
        medicines, community, smartShortcuts,
    ]

    /// Identifiers that can legitimately own the single Marketing Stage.
    /// Arbitration between them is decided by server order, never by this list.
    static let marketingCapable: Set<Int> = [hero, carousel, marketplaceHero]

    /// Identifiers that can own the single Live Priority slot. The operational
    /// order candidate always outranks the care-reminder candidate (rule 5a).
    static let livePriorityCapable: Set<Int> = [currentOrders, hero]

    /// Identifiers that resolve to the same veterinary/pharmacy destinations.
    static let careGatewayCapable: Set<Int> = [premiumCare, providerCategoryNav]
}

// MARK: - Presentation limits

/// Home presentation maximums. These are product bounds on the *presentation*,
/// never on the configured content: anything beyond a bound is mapped to an
/// existing reachable destination instead of being discarded.
enum PPHomePresentationLimits {
    static let marketingStages = 1
    static let livePriorityItems = 1
    /// Total launcher capacity used by adoption-gateway arbitration.
    static let ecosystemLauncherActions = 7
    /// Seven compact destinations across Home's ecosystem launcher.
    static let ecosystemLauncherSecondaryActions = 7
    static let commerceRails = 4
    static let partnerFeatures = 1
}

// MARK: - Plan model

enum PPHomeZoneID: String, CaseIterable, Hashable {
    case commandSurface
    case marketingStage
    case ecosystemLauncher
    case livePriority
    case commerceDiscovery
}

/// Which real content lane owns a marketing or partner treatment.
enum PPHomeMarketingSource: Equatable {
    /// Raw section `0` — pet/reminder context pages owned by `HomeStore`.
    case petContext
    /// Raw section `4` — Console promotion carousel campaigns.
    case promotions
    /// Raw section `17` — the marketplace campaign lane.
    case marketplace
}

/// Temporary, reversible presentation switches. Each one is a single boolean
/// with a documented restore path; none removes a module, a route, a Console
/// contract, or any code.
enum PPHomePresentationFlags {
    /// TEMPORARY: keeps the command surface on its single compact lane, so the
    /// dedicated Home search lane stays hidden. Raw section `15` is still
    /// resolved, still accounted for by the resolver invariants, and search is
    /// still reachable from the command bar's compact control.
    ///
    /// Set to `false` to restore the spotlight search lane. Nothing else needs
    /// to change.
    static let temporarilyHidesSearchLane = true

    /// Keeps the Nova affordance out of the pinned command surface. Nova itself
    /// is untouched: `NovaAmbientAssistantCoordinator` and the root
    /// `handleOpenNovaChat()` path remain its live entry points, and
    /// `HomeRouter.openNova()` is still wired.
    ///
    /// Set to `false` to put Nova back in the command surface.
    static let hidesNovaInCommandSurface = true

    /// Destinations the ecosystem launcher's bounded bands deliberately omit.
    /// Every excluded destination must stay reachable through a dedicated
    /// presentation slot or another Home module.
    ///
    /// `pet` owns the launcher's separate featured slot rather than displacing
    /// one of the five band destinations. Raw section `8` also retains the pet
    /// context strip and its `.petProfiles` route.
    static let launcherExcludedActionIDs: Set<String> = ["pet"]
}

/// How prominently the pinned command surface presents search. Raw section `15`
/// no longer renders a separate Home search row: it upgrades the command bar's
/// own search treatment instead, so Home never shows two search affordances.
enum PPHomeSearchProminence: Equatable {
    case compact
    case spotlight
}

enum PPHomeCareGatewayVariant: Equatable {
    case premiumCare
    case providerNavigation
}

enum PPHomeModuleKind: Equatable {
    case discoveryPrompt
    case marketingStage(PPHomeMarketingSource)
    case ecosystemLauncher
    case livePriorityOrder
    case livePriorityCare
    case discoveryRail
    case commerceRail(HomeSectionID)
    case careGateway(PPHomeCareGatewayVariant)
    case adoptionGateway
    case communityGateway
    case smartShortcuts
    case petContext
    case pureLensFeature
}

/// One presentation module. `rawID` and `type` are the untouched Console
/// identity; `kind` is presentation only.
struct PPHomeModule: Identifiable, Equatable {
    let rawID: Int
    let type: String
    let kind: PPHomeModuleKind

    var id: Int { rawID }
}

struct PPHomeZone: Identifiable, Equatable {
    let id: PPHomeZoneID
    let modules: [PPHomeModule]

    var isEmpty: Bool { modules.isEmpty }
}

/// An existing, already reachable destination for a module the presentation
/// bounded out. Every value maps onto a route the production router already
/// owns; no new destination is invented here.
enum PPHomeSuppressedDestination: Equatable {
    case commerceSeeAll(HomeSectionID)
    case marketplaceCampaign
    case careGateway
    case adoption
    case petProfiles
    case orderHistory
    case search
}

struct PPHomeSuppressedModule: Identifiable, Equatable {
    let rawID: Int
    let type: String
    let destination: PPHomeSuppressedDestination

    var id: Int { rawID }
}

/// The complete, deterministic Home presentation plan.
struct PPHomePresentationPlan: Equatable {
    let zones: [PPHomeZone]

    /// Configured-but-hidden identifiers. Retained for diagnostics; never
    /// rendered. Their raw model identity is untouched.
    let hiddenModuleIDs: [Int]

    /// Configured identifiers this renderer has no component for. Retained
    /// with their original identity and never reinterpreted as another module.
    let retainedUnknownModuleIDs: [Int]

    /// Modules the presentation bounded out, each with an existing reachable
    /// destination so nothing configured becomes unreachable.
    let suppressedModules: [PPHomeSuppressedModule]

    /// Bounded-out identifiers with no valid existing destination. A non-empty
    /// value is a reportable configuration conflict, not silent data loss.
    let unmappedSuppressedModuleIDs: [Int]

    static let empty = PPHomePresentationPlan(
        zones: [],
        hiddenModuleIDs: [],
        retainedUnknownModuleIDs: [],
        suppressedModules: [],
        unmappedSuppressedModuleIDs: []
    )

    func zone(_ identifier: PPHomeZoneID) -> PPHomeZone? {
        zones.first { $0.id == identifier }
    }

    func modules(in identifier: PPHomeZoneID) -> [PPHomeModule] {
        zone(identifier)?.modules ?? []
    }

    var allModules: [PPHomeModule] {
        zones.flatMap(\.modules)
    }

    /// Stable publication order across all visual zones.
    func publishedModulesInOrder(_ ids: [Int]) -> [PPHomeModule] {
        var remaining: [Int: PPHomeModule] = [:]
        for zone in zones {
            for module in zone.modules {
                remaining[module.rawID] = module
            }
        }
        return ids.compactMap { remaining.removeValue(forKey: $0) }
    }

    func containsModule(rawID: Int) -> Bool {
        zones.contains { zone in zone.modules.contains { $0.rawID == rawID } }
    }

    func module(rawID: Int) -> PPHomeModule? {
        for zone in zones {
            if let module = zone.modules.first(where: { $0.rawID == rawID }) {
                return module
            }
        }
        return nil
    }

    var isEmpty: Bool {
        zones.allSatisfy(\.isEmpty)
    }

    /// Resolved from the command-surface zone. `spotlight` when the Console has
    /// enabled the premium search module, `compact` otherwise.
    ///
    /// `PPHomePresentationFlags.temporarilyHidesSearchLane` pins this to
    /// `compact` while the dedicated search lane is intentionally hidden.
    var searchProminence: PPHomeSearchProminence {
        guard !PPHomePresentationFlags.temporarilyHidesSearchLane else {
            return .compact
        }
        return modules(in: .commandSurface)
            .contains { $0.kind == .discoveryPrompt }
            ? .spotlight
            : .compact
    }
}

// MARK: - Resolver

/// Pure, deterministic Home presentation resolver.
///
/// Contract:
/// - Input is `HomeViewState` only (which already carries `HomeConfigModel`).
/// - It owns no fetching, listener, persistence, routing, analytics, or
///   business mutation.
/// - Identical input always produces identical zones and identical module IDs.
///
/// Visible, eligible configured rows are rendered in published order. Zones
/// are stylistic only. Missing data is not synthesized; hidden/unknown IDs
/// are retained for diagnostics and never silently remapped.
enum PPHomePresentationResolver {

    static func plan(for state: HomeViewState) -> PPHomePresentationPlan {
        let configured = state.config.sections

        // 1. Hidden and unsupported partitioning — raw identity preserved.
        var hidden: [Int] = []
        var retainedUnknown: [Int] = []
        var eligibleOrder: [HomeConfigSection] = []
        var seen = Set<Int>()

        for section in configured where seen.insert(section.id).inserted {
            guard section.isVisible else {
                hidden.append(section.id)
                continue
            }
            guard PPHomeSectionRegistry.supported.contains(section.id) else {
                retainedUnknown.append(section.id)
                continue
            }
            eligibleOrder.append(section)
        }

        var suppressed: [PPHomeSuppressedModule] = []
        var unmapped: [Int] = []

        func suppress(_ section: HomeConfigSection) {
            if let destination = suppressedDestination(
                for: section.id,
                state: state
            ) {
                suppressed.append(
                    PPHomeSuppressedModule(
                        rawID: section.id,
                        type: section.type,
                        destination: destination
                    )
                )
            } else {
                unmapped.append(section.id)
            }
        }

        // Published section identity and order are authoritative. Zones only
        // describe styling; never cap, merge, or demote configured sections.
        var commandModules: [PPHomeModule] = []
        var marketingModules: [PPHomeModule] = []
        var launcherModules: [PPHomeModule] = []
        var livePriorityModules: [PPHomeModule] = []
        var commerceModules: [PPHomeModule] = []
        for section in eligibleOrder {
            let kind: PPHomeModuleKind
            let zone: PPHomeZoneID
            switch section.id {
            case PPHomeSectionRegistry.premiumSearch:
                kind = .discoveryPrompt; zone = .commandSurface
            case PPHomeSectionRegistry.quickActions:
                guard !state.priorityActions.isEmpty else { suppress(section); continue }
                kind = .ecosystemLauncher; zone = .ecosystemLauncher
            case PPHomeSectionRegistry.hero, PPHomeSectionRegistry.carousel, PPHomeSectionRegistry.marketplaceHero:
                guard isMarketingEligible(section.id, state: state),
                      let source = marketingSource(for: section.id) else { suppress(section); continue }
                kind = .marketingStage(source); zone = .marketingStage
            case PPHomeSectionRegistry.currentOrders:
                guard state.featuredOrder != nil else { suppress(section); continue }
                kind = .livePriorityOrder; zone = .livePriority
            case PPHomeSectionRegistry.mainKinds:
                guard !state.categories.isEmpty else { suppress(section); continue }
                kind = .discoveryRail; zone = .commerceDiscovery
            case PPHomeSectionRegistry.pureLens:
                guard state.config.pureLensVisible else { hidden.append(section.id); continue }
                kind = .pureLensFeature; zone = .commerceDiscovery
            case PPHomeSectionRegistry.premiumCare, PPHomeSectionRegistry.providerCategoryNav:
                kind = .careGateway(section.id == PPHomeSectionRegistry.premiumCare ? .premiumCare : .providerNavigation)
                zone = .commerceDiscovery
            case PPHomeSectionRegistry.smartShortcuts:
                kind = .smartShortcuts; zone = .commerceDiscovery
            case PPHomeSectionRegistry.community:
                kind = .communityGateway; zone = .commerceDiscovery
            case PPHomeSectionRegistry.adopt:
                kind = .adoptionGateway; zone = .commerceDiscovery
            case PPHomeSectionRegistry.petProfile:
                kind = .petContext; zone = .commerceDiscovery
            default:
                guard let rail = state.sections.first(where: { $0.id == section.id }) else { suppress(section); continue }
                kind = .commerceRail(rail.kind); zone = .commerceDiscovery
            }
            let module = PPHomeModule(rawID: section.id, type: section.type, kind: kind)
            switch zone {
            case .commandSurface: commandModules.append(module)
            case .marketingStage: marketingModules.append(module)
            case .ecosystemLauncher: launcherModules.append(module)
            case .livePriority: livePriorityModules.append(module)
            case .commerceDiscovery: commerceModules.append(module)
            }
        }

        let zones = [
            PPHomeZone(id: .commandSurface, modules: commandModules),
            PPHomeZone(id: .marketingStage, modules: marketingModules),
            PPHomeZone(id: .ecosystemLauncher, modules: launcherModules),
            PPHomeZone(id: .livePriority, modules: livePriorityModules),
            PPHomeZone(id: .commerceDiscovery, modules: commerceModules),
        ]

        return PPHomePresentationPlan(
            zones: zones,
            hiddenModuleIDs: hidden,
            retainedUnknownModuleIDs: retainedUnknown,
            suppressedModules: suppressed,
            unmappedSuppressedModuleIDs: unmapped
        )
    }

    /// Bento secondary actions, bounded and in their existing priority order.
    /// The featured pet action is resolved separately, while lower-priority
    /// actions remain in the source model and keep their other entry points.
    static func ecosystemLauncherActions(
        for state: HomeViewState,
        plan: PPHomePresentationPlan,
        precedingHero: HomeLivingCompanionPlan? = nil
    ) -> [HomePriorityAction] {
        guard plan.containsModule(rawID: PPHomeSectionRegistry.quickActions)
        else { return [] }
        let eligible = state.priorityActions.filter {
            !PPHomePresentationFlags.launcherExcludedActionIDs.contains($0.id)
        }
        // Only omit identical routes already presented by the preceding hero.
        // Stores opens the provider directory, Shop opens scoped accessories.
        let distinct = eligible.filter { action in
            switch action.id {
            case "shop": return precedingHero?.primary != .shop
            case "services": return precedingHero?.discovery.contains(.services) != true
            default: return true
            }
        }
        return Array((distinct.isEmpty ? eligible : distinct)
            .prefix(PPHomePresentationLimits.ecosystemLauncherSecondaryActions))
    }

    /// Existing My Pet action for the launcher's full-height featured slot.
    /// This returns the original model instance so destination, copy, accent,
    /// and callback behavior remain owned by `HomeStore`.
    static func ecosystemLauncherFeaturedAction(
        for state: HomeViewState,
        plan: PPHomePresentationPlan
    ) -> HomePriorityAction? {
        guard plan.containsModule(rawID: PPHomeSectionRegistry.quickActions)
        else { return nil }
        return state.priorityActions.first { $0.id == "pet" }
    }

    // MARK: Eligibility

    private static func isMarketingEligible(
        _ rawID: Int,
        state: HomeViewState
    ) -> Bool {
        switch rawID {
        case PPHomeSectionRegistry.hero:
            // The context carousel always contains a public marketplace page.
            // Private pet eligibility belongs to the page builder, not this section.
            return !state.heroPages.isEmpty
        case PPHomeSectionRegistry.carousel:
            return !state.promotionPages.isEmpty
        case PPHomeSectionRegistry.marketplaceHero:
            return state.marketplaceHeroPage != nil
        default:
            return false
        }
    }

    private static func isLivePriorityEligible(
        _ rawID: Int,
        state: HomeViewState
    ) -> Bool {
        switch rawID {
        case PPHomeSectionRegistry.currentOrders:
            return state.featuredOrder != nil
        case PPHomeSectionRegistry.hero:
            // A genuine, already-enabled care reminder from real pet data.
            return state.heroPages.contains { $0.kind == .reminder }
        default:
            return false
        }
    }

    private static func marketingSource(
        for rawID: Int
    ) -> PPHomeMarketingSource? {
        switch rawID {
        case PPHomeSectionRegistry.hero: return .petContext
        case PPHomeSectionRegistry.carousel: return .promotions
        case PPHomeSectionRegistry.marketplaceHero: return .marketplace
        default: return nil
        }
    }

    /// Applies the reachability-derived partner preference described above.
    private static func preferredPartnerSection(
        from candidates: [HomeConfigSection],
        state: HomeViewState
    ) -> HomeConfigSection? {
        guard !candidates.isEmpty else { return nil }
        let withoutAlternative = candidates.first {
            suppressedDestination(for: $0.id, state: state) == nil
        }
        return withoutAlternative ?? candidates.first
    }

    // MARK: Suppressed destinations

    /// Existing reachable destination for a bounded-out module, or `nil` when
    /// the configuration genuinely has nowhere else to reach this content.
    private static func suppressedDestination(
        for rawID: Int,
        state: HomeViewState
    ) -> PPHomeSuppressedDestination? {
        switch rawID {
        case PPHomeSectionRegistry.premiumSearch:
            return .search
        case PPHomeSectionRegistry.hero,
             PPHomeSectionRegistry.petProfile:
            return .petProfiles
        case PPHomeSectionRegistry.carousel:
            // Promotion campaigns are only reachable through their own
            // presentation: they have no list or index destination in source.
            return nil
        case PPHomeSectionRegistry.marketplaceHero,
             PPHomeSectionRegistry.mainKinds:
            return .marketplaceCampaign
        case PPHomeSectionRegistry.currentOrders:
            return .orderHistory
        case PPHomeSectionRegistry.quickActions:
            return .marketplaceCampaign
        case PPHomeSectionRegistry.premiumCare,
             PPHomeSectionRegistry.providerCategoryNav:
            return .careGateway
        case PPHomeSectionRegistry.adopt:
            return .adoption
        default:
            if let rail = state.sections.first(where: { $0.id == rawID }) {
                return .commerceSeeAll(rail.kind)
            }
            return nil
        }
    }
}


// MARK: - Contextual Home shortcuts

enum HomeSmartShortcut: String, Hashable, Identifiable {
    case trackOrder, cart, pets, care, orders, search, shop, community, nearby, services, categories
    var id: String { rawValue }
}

// MARK: - Living Companion decision policy

/// Only observed facts participate. A scheduled date is not a clinical diagnosis.
enum HomeLivingReminderTiming: Equatable {
    case datePassed, upcoming

    static func resolve(date: Date, now: Date) -> Self? {
        let interval = date.timeIntervalSince(now)
        guard interval.isFinite, abs(interval) <= 48 * 3600 else { return nil }
        return interval < 0 ? .datePassed : .upcoming
    }
}

enum HomeLivingCompanionAction: String, Hashable, Identifiable {
    case retry, trackOrder, care, cart, pets, shop, stores, services
    // Public directory. The separate .care action opens a personal reminder.
    case careDirectory
    var id: String { rawValue }
    var shortcut: HomeSmartShortcut? {
        switch self {
        case .trackOrder: return .trackOrder
        case .care: return .care
        case .cart: return .cart
        case .pets: return .pets
        case .shop: return .shop
        case .services, .stores, .careDirectory, .retry: return nil
        }
    }
}

struct HomeLivingCompanionPlan: Equatable {
    let primary: HomeLivingCompanionAction
    let activity: [HomeLivingCompanionAction]
    let discovery: [HomeLivingCompanionAction]
}

enum HomeLivingCompanionPolicy {
    static func resolve(signedIn: Bool, hasPet: Bool, hasOrder: Bool,
                        hasCart: Bool, reminder: HomeLivingReminderTiming?,
                        online: Bool) -> HomeLivingCompanionPlan {
        var facts: [HomeLivingCompanionAction] = []
        if signedIn {
            if hasOrder { facts.append(.trackOrder) }
            if hasPet && reminder != nil { facts.append(.care) }
            if hasCart { facts.append(.cart) }
        }
        let primary: HomeLivingCompanionAction = !online ? .retry
            : facts.first ?? (signedIn ? (hasPet ? .stores : .pets) : .shop)
        let activity = Array(facts.filter { $0 != primary }.prefix(2))
        // A pet reminder and the public Care directory can both be available.
        let discovery: [HomeLivingCompanionAction] = (signedIn && !hasPet ? [.pets] : []) + [.stores, .services, .careDirectory]
        return HomeLivingCompanionPlan(primary: primary, activity: activity,
            discovery: discovery.filter { $0 != primary })
    }
}

/// Deterministic, device-local recommendations. No history collection, requests,
/// inferred medical needs, or account-specific routes offered to guests.
enum HomeSmartShortcutPolicy {
    static func routes(signedIn: Bool, hasCart: Bool, hasActiveOrder: Bool, hasPet: Bool, hasLocation: Bool,
                       hasCareReminder: Bool = false, hasMarketplaceContext: Bool = false,
                       isOnline: Bool = true, hasAvailableServices: Bool = false) -> [HomeSmartShortcut] {
        // Rank actionable facts, not inferred needs. Stable insertion order breaks ties.
        var candidates: [(route: HomeSmartShortcut, score: Int)] = []
        func offer(_ route: HomeSmartShortcut, _ score: Int) { candidates.append((route, score)) }
        if signedIn {
            if hasActiveOrder { offer(.trackOrder, 1000) }
            if hasPet && hasCareReminder { offer(.care, 900) }
            if hasCart { offer(.cart, 800) }
            offer(hasPet ? .care : .pets, 650)
            if hasPet { offer(.pets, 510) }
            offer(.orders, 400)
        } else {
            offer(.search, 1000)
        }
        if isOnline && hasLocation { offer(.nearby, 500) }
        offer(.shop, hasMarketplaceContext ? 560 : 350)
        offer(.services, isOnline && hasAvailableServices ? 530 : 300)
        offer(.community, signedIn && !hasPet ? 520 : 340)
        offer(.categories, hasMarketplaceContext ? 450 : 250)
        offer(.search, 200)
        var seen = Set<HomeSmartShortcut>()
        return Array(candidates.enumerated().sorted {
            if $0.element.score != $1.element.score { return $0.element.score > $1.element.score }
            return $0.offset < $1.offset
        }.map { $0.element.route }.filter { seen.insert($0).inserted }.prefix(5))
    }
}
