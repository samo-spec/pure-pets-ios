import SwiftUI
import UIKit

// MARK: - Hero composition flag

/// Presentation flag for the Home hero composition.
///
/// `UseHeroV2 == true` renders `HomeHeroV2View`: a compact editorial card
/// whose copy column owns the leading edge and whose category artwork plus
/// living plate bubble form one contained object on the trailing edge.
///
/// `UseHeroV2 == false` restores `PPHomeMarketingStage`, the previous inset card
/// composition. Both branches are fed the same pages and the same `HomeStore`
/// callbacks, so this switch is presentation-only: paging state, navigation,
/// hero actions, and the marketplace signal contract are unchanged either way.
enum PPHomeHeroFlags {
    static let UseHeroV2 = true
}

// MARK: - Render rows

/// A flattened, ordered, stably identified render list derived from the
/// deterministic presentation plan. Zones stay a product concept; this is what
/// the lazy vertical container actually walks.
private struct HomeRenderRow: Identifiable {
    enum Content {
        case module(PPHomeModule)
        case exploreMore
    }

    let id: String
    let zone: PPHomeZoneID
    let content: Content
    var guestRailTitle: String? = nil

    var rawID: Int? {
        if case let .module(module) = content { return module.rawID }
        return nil
    }

    /// The marketplace Living Ledger owns its required category-bound reveal.
    /// Exempt only that module from the generic row spring so motion never
    /// stacks; promotions and pet-context stages retain existing behavior.
    var usesIndependentContentMotion: Bool { false }
}

/// Per Home instance. Memoize only the row descriptors, never views, actions
/// or customer data. A cache hit must not publish a second SwiftUI update.
private final class HomeRenderRowCache {
    struct Entry {
        let zones: [PPHomeZone]
        let sectionIDs: [Int]
        let languageCode: String
        let signedIn: Bool
        let showsLens: Bool
        let usesCompanion: Bool
        let rows: [HomeRenderRow]
    }

    var entry: Entry?
}

@available(iOS 15.0, *)
private struct HomeLivingGatewayStage: View {
    let pages: [HomeHeroPage]
    let selectedIndex: Int
    let onSelect: (Int) -> Void
    let onPrimary: (HomeHeroPage) -> Void
    let onSecondary: (HomeHeroPage) -> Void
    let onInteractionChanged: (Bool) -> Void

    init(
        pages: [HomeHeroPage],
        selectedIndex: Int,
        discloseCampaign: Bool,
        marketplaceSignals: HomeMarketplaceSignals = HomeMarketplaceSignals(),
        onSelect: @escaping (Int) -> Void,
        onPrimary: @escaping (HomeHeroPage) -> Void,
        onSecondary: @escaping (HomeHeroPage) -> Void,
        onInteractionChanged: @escaping (Bool) -> Void,
        onMarketplaceSignal: @escaping (HomeMarketplaceSignalKind) -> Void = { _ in }
    ) {
        self.pages = pages
        self.selectedIndex = selectedIndex
        self.onSelect = onSelect
        self.onPrimary = onPrimary
        self.onSecondary = onSecondary
        self.onInteractionChanged = onInteractionChanged
    }

    private var resolvedIndex: Int {
        pages.indices.contains(selectedIndex) ? selectedIndex : 0
    }

    private var selectedPage: HomeHeroPage? {
        guard pages.indices.contains(resolvedIndex) else {
            return nil
        }
        return pages[resolvedIndex]
    }

    var body: some View {
        HomeHeroView(
            pages: pages,
            selectedIndex: resolvedIndex,
            onSelect: onSelect,
            onPrimaryAction: performPrimaryAction,
            onSecondaryAction: performSecondaryAction,
            onInteractionChanged: onInteractionChanged
        )
    }

    private func performPrimaryAction() {
        guard let selectedPage else { return }
        onPrimary(selectedPage)
    }

    private func performSecondaryAction() {
        guard let selectedPage else { return }
        onSecondary(selectedPage)
    }
}

/// Home Hero V2 stage.
///
/// Adapts `HomeStore`'s page-scoped hero callbacks to `HomeHeroV2View`, which
/// takes index-free primary/secondary closures. The initializer intentionally
/// mirrors `PPHomeMarketingStage` so the marketing row can be pointed at either
/// composition without touching its call sites.
///
/// The marketing row owns horizontal margins. This stage presents the configured story.
@available(iOS 15.0, *)
private struct HomeHeroV2Stage: View {
    let pages: [HomeHeroPage]
    let selectedIndex: Int
    let discloseCampaign: Bool
    let promotionMotionDirection: Int
    let onAdvance: ((Int) -> Void)?
    var categories: [HomeCategoryModel] = []
    var selectedCategoryID: Int? = nil
    var petCategoryAccent: UIColor? = nil
    var expandsCategoryArtworkForPetMismatch = false
    let onSelect: (Int) -> Void
    let onPrimary: (HomeHeroPage) -> Void
    let onSecondary: (HomeHeroPage) -> Void
    let onCompanionSignal: (HomeHeroPage) -> Void
    let onInteractionChanged: (Bool) -> Void
    var onSelectCategory: ((HomeCategoryModel?) -> Void)? = nil

    init(
        pages: [HomeHeroPage],
        selectedIndex: Int,
        discloseCampaign: Bool,
        promotionMotionDirection: Int = 0,
        onAdvance: ((Int) -> Void)? = nil,
        categories: [HomeCategoryModel] = [],
        selectedCategoryID: Int? = nil,
        petCategoryAccent: UIColor? = nil,
        expandsCategoryArtworkForPetMismatch: Bool = false,
        marketplaceSignals: HomeMarketplaceSignals = HomeMarketplaceSignals(),
        onSelect: @escaping (Int) -> Void,
        onPrimary: @escaping (HomeHeroPage) -> Void,
        onSecondary: @escaping (HomeHeroPage) -> Void,
        onInteractionChanged: @escaping (Bool) -> Void,
        onSelectCategory: ((HomeCategoryModel?) -> Void)? = nil,
        onMarketplaceSignal: @escaping (HomeMarketplaceSignalKind) -> Void = { _ in },
        onCompanionSignal: @escaping (HomeHeroPage) -> Void = { _ in }
    ) {
        self.pages = pages
        self.selectedIndex = selectedIndex
        self.discloseCampaign = discloseCampaign
        self.promotionMotionDirection = promotionMotionDirection
        self.onAdvance = onAdvance
        self.categories = categories
        self.selectedCategoryID = selectedCategoryID
        self.petCategoryAccent = petCategoryAccent
        self.expandsCategoryArtworkForPetMismatch = expandsCategoryArtworkForPetMismatch
        self.onSelect = onSelect
        self.onPrimary = onPrimary
        self.onSecondary = onSecondary
        self.onCompanionSignal = onCompanionSignal
        self.onInteractionChanged = onInteractionChanged
        self.onSelectCategory = onSelectCategory
    }

    private var resolvedIndex: Int {
        pages.indices.contains(selectedIndex) ? selectedIndex : 0
    }

    private var selectedPage: HomeHeroPage? {
        guard pages.indices.contains(resolvedIndex) else { return nil }
        return pages[resolvedIndex]
    }

    var body: some View {
        HomeHeroV2View(
            pages: pages,
            selectedIndex: resolvedIndex,
            categories: categories,
            selectedCategoryID: selectedCategoryID,
            petCategoryAccent: petCategoryAccent,
            expandsCategoryArtworkForPetMismatch: expandsCategoryArtworkForPetMismatch,
            discloseCampaign: discloseCampaign,
            promotionMotionDirection: promotionMotionDirection,
            onAdvance: onAdvance,
            onSelect: onSelect,
            onPrimaryAction: performPrimaryAction,
            onSecondaryAction: performSecondaryAction,
            onInteractionChanged: onInteractionChanged,
            onSelectCategory: onSelectCategory,
            embeddedInCompanionSurface: true,
            onCompanionSignal: { page in onCompanionSignal(page) }
        )
    }

    private func performPrimaryAction() {
        guard let selectedPage else { return }
        onPrimary(selectedPage)
    }

    private func performSecondaryAction() {
        guard let selectedPage else { return }
        onSecondary(selectedPage)
    }
}

@available(iOS 15.0, *)
struct HomeView: View {
    @ObservedObject var store: HomeStore
    // UIKit's launch-cover owner supplies this presentation gate. Standalone
    // Home hosts remain ready by default; no domain/navigation state is added.
    var isInitialPresentationReady = true

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControlEnabled
    @Environment(\.colorSchemeContrast) private var contrast
    @AppStorage("pp.marketplace.usesMainKindAccentColors") private var usesMainKindAccentColors = false

    @State private var verticalScrollActive = false
    @State private var scrollIdleTask: Task<Void, Never>?
    @State private var rowCache = HomeRenderRowCache()
    @State private var loadedEntranceVisible = false
    @State private var loadedEntranceStopped = false
    @State private var presentedOrder: HomeOrderModel?

    private let topAnchor = "pp-home-top"

    // MARK: Plan

    private var plan: PPHomePresentationPlan {
        store.presentationPlan
    }

    var body: some View {
        // The viewport is known before any lazy child is created. Shelves
        // must not measure a guessed width and publish a correction on entry.
        GeometryReader { viewport in
            homeContent(viewportWidth: min(max(1, viewport.size.width), 1120))
        }
    }

    private func homeContent(viewportWidth: CGFloat) -> some View {
        let resolvedPlan = plan
        return ScrollViewReader { proxy in
            VStack(spacing: 0) {
                HomeCommandBar(
                    state: store.state,
                    searchProminence: resolvedPlan.searchProminence,
                    searchAction: store.router.openSearch,
                    cartAction: store.router.openCart,
                    locationAction: store.locationTapped,
                    notificationsAction: store.router.openNotifications,
                    notificationBadge: store.notificationBadge,
                    novaAction: store.router.openNova,
                    searchDestinationAction: store.performPriorityAction
                )
                .zIndex(10)

                ScrollView {
                    // A single vertical virtualization boundary: each configured
                    // row is a direct lazy child, not one giant VStack child.
                    LazyVStack(alignment: .leading, spacing: 0) {
                        Color.clear
                            .frame(height: 1)
                            .id(topAnchor)
                            .accessibilityHidden(true)
                        Color.clear
                            .frame(height: HomeVisualTokens.heroTopBreezeSpacing)
                            .accessibilityHidden(true)
                        content(resolvedPlan)
                        Color.clear
                            .frame(height: bottomPadding)
                            .accessibilityHidden(true)
                    }
                    .background {
                        // Older OS versions keep the edge-triggered UIKit fallback.
                        if #available(iOS 18.0, *) {
                            Color.clear
                        } else {
                            HomeScrollActivityProbe(onChange: handleScrollActivity)
                                .allowsHitTesting(false)
                        }
                    }
                    // A fling is not an animation stage. Prevent nested cards,
                    // section entrances and delayed state changes from competing
                    // with the native scroll compositor while the feed is moving.
                    .transaction { transaction in
                        if verticalScrollActive {
                            transaction.animation = nil
                            transaction.disablesAnimations = true
                        }
                    }
                }
                .homeNativeScrollActivity(onChange: handleScrollActivity)
                .accessibilityIdentifier("home.verticalScroll")
                .scrollDismissesKeyboardCompat()
                .refreshable {
                    await store.refresh()
                }
            }
            .frame(maxWidth: 1120)
            .frame(maxWidth: .infinity)
            .background(background)
            .overlay(alignment: .bottom) {
                bottomNavigationFade
            }
            .onChange(of: store.scrollToTopGeneration) { _ in
                settleLoadedEntrance()
                withAnimation(reduceMotion || verticalScrollActive ? nil : .easeOut(duration: 0.28)) {
                    proxy.scrollTo(topAnchor, anchor: .top)
                }
            }
        }
        .environment(
            \.layoutDirection,
            store.state.isRightToLeft ? .rightToLeft : .leftToRight
        )
        .environment(\.homeShelfViewportWidth, viewportWidth)
        .environment(\.homeEntranceMotionStopped, loadedEntranceStopped)
        .environment(\.homeVerticalScrollActive, verticalScrollActive)
        // Images arriving during a fling must not start independent fades.
        .environment(\.homeImageTransitionsDisabled, true)
        .sheet(item: $presentedOrder) { order in
            HomeOrderContextSheet(
                order: order,
                openDetails: {
                    presentedOrder = nil
                    DispatchQueue.main.async {
                        store.openOrder(order)
                    }
                },
                openHistory: {
                    presentedOrder = nil
                    DispatchQueue.main.async {
                        store.seeAll(.currentOrder)
                    }
                }
            )
            .environment(
                \.layoutDirection,
                store.state.isRightToLeft ? .rightToLeft : .leftToRight
            )
        }
        .onChange(of: scenePhase) { phase in
            DispatchQueue.main.async {
                store.setSceneActive(phase == .active)
            }
        }
        .onChange(of: reduceMotion) { value in
            if value { settleLoadedEntrance() }
            DispatchQueue.main.async {
                store.setReduceMotion(value)
            }
        }
        .onChange(of: voiceOverEnabled) { if $0 { settleLoadedEntrance() } }
        .onChange(of: switchControlEnabled) { if $0 { settleLoadedEntrance() } }
        .onChange(of: contrast) { if $0 == .increased { settleLoadedEntrance() } }
        .onChange(of: isInitialPresentationReady) { ready in
            if ready { startLoadedEntranceIfNeeded() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            // An interrupted pan may never deliver its final idle phase.
            resetScrollActivity()
            settleLoadedEntrance()
        }
        .onDisappear {
            resetScrollActivity()
            settleLoadedEntrance()
        }
    }

    // MARK: Content

    @ViewBuilder
    private func content(_ resolvedPlan: PPHomePresentationPlan) -> some View {
        if store.state.connectivity == .offline || (store.state.isUserLoggedIn && store.state.phase == .partial) {
            HomeStatusBanner(
                state: store.state,
                retry: store.retryAll
            )
            .padding(.horizontal, HomeVisualTokens.contentHorizontalMargin)
            .padding(.vertical, PPSpace.sm)
        }

        switch store.state.phase {
        case .coldLoading, .warmLoading:
            loadingContent
        case let .failed(message):
            HomeInlineState(
                symbol: "wifi.exclamationmark",
                title: HomeModelAdapter.localized(
                    "home_pulse_failed_title",
                    fallback: "Home could not load"
                ),
                message: message,
                actionTitle: HomeModelAdapter.localized(
                    "Retry",
                    fallback: "Retry"
                ),
                action: store.retryAll
            )
            .padding(.horizontal, HomeVisualTokens.contentHorizontalMargin)
            .padding(.vertical, PPSpace.xl)
        case .empty:
            if store.state.showsPromotionRecovery {
                promotionRecovery.padding(.horizontal, HomeVisualTokens.contentHorizontalMargin)
            }
            emptyContent
        case .loaded, .refreshing, .partial:
            zonedContent(resolvedPlan)
        }
    }

    // MARK: Loaded

    private func zonedContent(
        _ resolvedPlan: PPHomePresentationPlan
    ) -> some View {
        let rows = renderRows(for: resolvedPlan)
        let rowBorderAccent = selectedMainKindAccent

        return ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
            let previousRow = index > 0 ? rows[index - 1] : nil
            renderRow(row, plan: resolvedPlan)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(
                    .top,
                    topPadding(for: row, after: previousRow)
                )
                .padding(.bottom, verticalPadding(for: row))
                .homeResolvedSectionEntrance(
                    isVisible: loadedEntranceVisible,
                    sectionIndex: index,
                    reduceMotion: reduceMotion,
                    usesEcosystemMotion: row.zone == .ecosystemLauncher,
                    usesIndependentContentMotion:
                        row.usesIndependentContentMotion
                )
                .id("home-row-\(row.id)")
                .environment(\.homeSectionBorderAccent, rowBorderAccent)
                .onAppear(perform: startLoadedEntranceIfNeeded)
        }
    }


    /// `AppConfigCol/HomeConfig.sections` is the Console's persisted ordering
    /// authority. The resolver assigns a presentation zone for visual treatment
    /// and bounds, but it must not move a configured module ahead of another
    /// configured module. In particular, raw section `1` (Explore Pure Pets)
    /// now follows an operator's Home Control drag position.
    private func renderRows(
        for resolvedPlan: PPHomePresentationPlan
    ) -> [HomeRenderRow] {
        let state = store.state
        if let cached = rowCache.entry,
           cached.zones == resolvedPlan.zones,
           cached.signedIn == state.isUserLoggedIn,
           cached.showsLens == state.config.pureLensVisible,
           cached.usesCompanion == state.config.useLivingCompanion,
           cached.languageCode == state.languageCode,
           state.config.sections.elementsEqual(cached.sectionIDs, by: { $0.id == $1 }) {
            return cached.rows
        }

        var rows = resolvedPlan.publishedModulesInOrder(store.state.config.orderedSectionIDs).filter { module in
            if module.kind == .pureLensFeature {
                if #available(iOS 16.0, *) { return pureLensAction != nil }
                return false
            }
            return true
        }.map { module in
            let zone = resolvedPlan.zones.first { $0.modules.contains(module) }?.id ?? .commerceDiscovery
            return HomeRenderRow(id: "section-\(module.rawID)", zone: zone, content: .module(module))
        }

        // Only group adjacent, published guest modules. A hidden or reordered
        // section must never be pulled into the hero by local presentation.
        if PPHomeHeroFlags.UseHeroV2, store.state.config.useLivingCompanion,
           !store.state.isUserLoggedIn,
           let hero = rows.firstIndex(where: { $0.rawID == PPHomeSectionRegistry.hero }),
           rows.indices.contains(hero + 1),
           case let .module(rail) = rows[hero + 1].content, rail.kind == .discoveryRail {
            rows[hero].guestRailTitle = catalogTitle(rail)
            rows.remove(at: hero + 1)
        }
        rowCache.entry = .init(
            zones: resolvedPlan.zones, sectionIDs: state.config.orderedSectionIDs,
            languageCode: state.languageCode, signedIn: state.isUserLoggedIn,
            showsLens: state.config.pureLensVisible, usesCompanion: state.config.useLivingCompanion,
            rows: rows
        )
        return rows
    }

    @ViewBuilder
    private func renderRow(
        _ row: HomeRenderRow,
        plan resolvedPlan: PPHomePresentationPlan
    ) -> some View {
        switch row.content {
        case let .module(module):
            if PPHomeHeroFlags.UseHeroV2 && module.kind == .marketingStage(.petContext) {
                Group {
                    if store.state.config.useLivingCompanion {
                        livingCompanionIndex(style: .shopWindow, guestRailTitle: row.guestRailTitle)
                    } else {
                        livingCompanionIndex(style: .dohaWalk, guestRailTitle: nil)
                    }
                }
                .padding(.horizontal, HomeVisualTokens.contentHorizontalMargin)
            } else {
                VStack(alignment: .leading, spacing: PPSpace.sm) {
                    if case .commerceRail = module.kind {
                        EmptyView() // Existing feed heading owns the shared title.
                    } else if module.kind == .adoptionGateway || module.kind == .ecosystemLauncher ||
                                module.kind == .pureLensFeature || module.kind == .discoveryPrompt {
                        EmptyView() // These modules already provide their own heading or action.
                    } else {
                        Text(catalogTitle(module))
                            .font(HomeFont.semiBold(17))
                            .foregroundStyle(Color.ppTextPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                            .padding(.horizontal, HomeVisualTokens.contentHorizontalMargin)
                    }
                    moduleView(module, plan: resolvedPlan)
                }
            }
        case .exploreMore:
            PPHomeExploreMoreRow(entries: exploreMoreEntries(for: resolvedPlan))
                .padding(.horizontal, HomeVisualTokens.contentHorizontalMargin)
        }
    }

    private func catalogTitle(_ module: PPHomeModule) -> String {
        HomeModelAdapter.localized("HomeControl_Section_\(Self.catalogLabelSuffix(module.rawID))_Label", fallback: module.type)
    }

    private static func catalogLabelSuffix(_ id: Int) -> String {
        switch id {
        case 20: return "PureLens"
        case 15: return "PremiumSearch"
        case 17: return "MarketplaceHero"
        case 16: return "ProviderCategoryNav"
        case 0: return "Hero"
        case 5: return "MainKinds"
        case 9: return "PremiumCare"
        case 1: return "QuickActions"
        case 2: return "CurrentOrders"
        case 7: return "Accessories"
        case 18: return "SuggestionAds"
        case 19: return "SuggestionAccessories"
        case 6: return "Suggestions"
        case 4: return "Carousel"
        case 10: return "LastFood"
        case 21: return "Medicines"
        case 12: return "AdsNearBy"
        case 11: return "NearbyServices"
        case 13: return "Adopt"
        case 22: return "Community"
        case 23: return "SmartShortcuts"
        case 14: return "BuyAgain"
        case 8: return "PetProfile"
        default: return ""
        }
    }

    @ViewBuilder
    private func moduleView(
        _ module: PPHomeModule,
        plan resolvedPlan: PPHomePresentationPlan
    ) -> some View {
        switch module.kind {
        case .discoveryPrompt:
            Button(action: store.router.openSearch) {
                HStack(spacing: PPSpace.sm) {
                    Image(systemName: "magnifyingglass").accessibilityHidden(true)
                    Text(HomeModelAdapter.localized("home_search_direct_hint", fallback: "Search products, pets and services"))
                        .font(HomeFont.medium(16))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.forward").accessibilityHidden(true)
                }
                .foregroundStyle(Color.homeTextSecondary)
                .padding(PPSpace.base)
                .frame(minHeight: 44)
                .background(Color.homeSurface, in: RoundedRectangle(cornerRadius: PPCorner.card))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, HomeVisualTokens.contentHorizontalMargin)

        case let .marketingStage(source):
            VStack(alignment: .leading, spacing: PPSpace.md) {
                if source == .petContext {
                    companionHeader
                        .padding(.horizontal, HomeVisualTokens.contentHorizontalMargin)
                }
                if PPHomeHeroFlags.UseHeroV2 {
                    marketingStage(source)
                        .padding(.horizontal, HomeVisualTokens.contentHorizontalMargin)
                } else {
                    marketingStage(source)
                }

            }

        case .ecosystemLauncher:
            PPHomeEcosystemLauncher(
                featuredAction: PPHomePresentationResolver
                    .ecosystemLauncherFeaturedAction(
                        for: store.state,
                        plan: resolvedPlan
                    ),
                featuredPet: store.selectedPriorityPet,
                actions: PPHomePresentationResolver.ecosystemLauncherActions(
                    for: store.state,
                    plan: resolvedPlan,
                    precedingHero: precedingCompanion(in: resolvedPlan)
                ),
                onSelect: store.performPriorityAction
            )
            .padding(.horizontal, HomeVisualTokens.contentHorizontalMargin)

        case .livePriorityOrder:
            if let order = store.state.featuredOrder {
                HomeOrderCard(
                    order: order,
                    onTap: { store.openOrder(order) }
                )
                .padding(.horizontal, HomeVisualTokens.contentHorizontalMargin)
            }

        case .livePriorityCare:
            if let reminder = store.state.heroPages.first(where: {
                $0.kind == .reminder
            }) {
                PPHomeStatusCard(
                    page: reminder,
                    action: { store.performHeroAction(reminder) }
                )
                .padding(.horizontal, HomeVisualTokens.contentHorizontalMargin)
            }

        case .discoveryRail:
            categoryRail()

        case .commerceRail:
            if let feed = store.state.sections.first(where: {
                $0.id == module.rawID
            }) {
                let companion = module.rawID == HomeLegacySectionID.suggestions.rawValue
                    ? store.state.sections.first(where: { $0.id == HomeSuggestedServicesCompanionSectionID })
                    : nil
                let servicesFirst = feed.isDirectory && (companion?.hasPreviewCards == true)
                let mainShelf = HomeFeedSection(
                    section: HomeSectionModel(
                        id: feed.id, kind: feed.kind,
                        title: catalogTitle(module),
                        subtitle: feed.subtitle,
                        seeAllTitle: feed.seeAllTitle,
                        rawConfigSectionID: feed.rawConfigSectionID,
                        state: feed.state,
                        showsRetryWithContent: feed.showsRetryWithContent
                    ),
                    store: store, entrancePresented: loadedEntranceVisible, catalogOnly: servicesFirst
                )
                VStack(alignment: .leading, spacing: PPSpace.md) {
                    if let companion, servicesFirst {
                        // Keep the configured parent and its route. Lead with real
                        // services, then offer supplies without a false empty panel.
                        HomeFeedSection(section: companion, store: store, entrancePresented: loadedEntranceVisible)
                        mainShelf
                    } else {
                        mainShelf
                        if let companion {
                            HomeFeedSection(section: companion, store: store, entrancePresented: loadedEntranceVisible)
                        }
                    }
                }
            }

        case let .careGateway(variant):
            careGateway(variant)
                .padding(.horizontal, HomeVisualTokens.contentHorizontalMargin)

        case .smartShortcuts:
            let reminder = store.livingCompanionReminder
            HomeSmartShortcutDeck(
                routes: HomeSmartShortcutPolicy.routes(
                    signedIn: store.state.isUserLoggedIn,
                    hasCart: store.state.cartCount > 0,
                    hasActiveOrder: store.state.featuredOrder != nil,
                    hasPet: !store.state.pets.isEmpty,
                    hasLocation: store.state.location.hasCoordinate,
                    hasCareReminder: reminder?.timing == .upcoming,
                    hasMarketplaceContext: store.state.selectedMainKindID != nil,
                    isOnline: store.state.connectivity == .online,
                    hasAvailableServices: {
                        if case let .available(count) = store.state.marketplaceSignals.services { return count > 0 }
                        return false
                    }()
                ),
                cartCount: store.state.isUserLoggedIn ? store.state.cartCount : 0,
                orderStatus: store.state.isUserLoggedIn ? store.state.featuredOrder?.statusTitle : nil,
                orderProgress: store.state.isUserLoggedIn ? store.state.featuredOrder?.progress : nil,
                careDetail: store.state.isUserLoggedIn ? reminder?.detail : nil,
                showsFeatured: !hasCompanionHero(in: resolvedPlan),
                excludedRoute: hasCompanionHero(in: resolvedPlan) ? store.livingCompanionPlan(reminderTiming: reminder?.timing).primary.shortcut : nil,
                onSelect: store.openSmartShortcut
            )
            .padding(.horizontal, HomeVisualTokens.contentHorizontalMargin)

        case .communityGateway:
            HomeCommunityGateway(action: store.openCommunity)
                .padding(.horizontal, HomeVisualTokens.contentHorizontalMargin)

        case .adoptionGateway:
            HomeAdoptionSection(action: store.openAdoption)
                .padding(.horizontal, HomeVisualTokens.contentHorizontalMargin)

        case .petContext:
            PPHomePetContextStrip(
                pets: store.state.pets,
                selectedID: store.state.selectedPetID,
                onSelect: store.selectPet,
                onEdit: store.editSelectedPet,
                onOpenProfiles: store.openPetProfiles,
                contextSubtitle: store.petContextSubtitle,
                restoreContextTitle: resolvedPlan.containsModule(rawID: PPHomeSectionRegistry.hero) ? nil : store.restorePetContextTitle,
                onRestoreContext: store.restorePetContext
            )

        case .pureLensFeature:
            if #available(iOS 16.0, *), let pureLensAction {
                HomePureLensSection(
                    motionReady: isInitialPresentationReady && presentedOrder == nil,
                    action: pureLensAction
                )
                .padding(.horizontal, HomeVisualTokens.contentHorizontalMargin)
            }
        }
    }

    // MARK: Zone 2

    private func hasCompanionHero(in plan: PPHomePresentationPlan) -> Bool {
        PPHomeHeroFlags.UseHeroV2 && plan.containsModule(rawID: PPHomeSectionRegistry.hero)
    }

    private func precedingCompanion(in plan: PPHomePresentationPlan) -> HomeLivingCompanionPlan? {
        let order = store.state.config.orderedSectionIDs
        guard hasCompanionHero(in: plan),
              let hero = order.firstIndex(of: PPHomeSectionRegistry.hero),
              let explore = order.firstIndex(of: PPHomeSectionRegistry.quickActions),
              hero < explore else { return nil }
        return store.livingCompanionPlan(reminderTiming: store.livingCompanionReminder?.timing)
    }

    private var livingCompanionGreetingName: String? {
        guard store.state.isUserLoggedIn,
              let user = UserManager.shared().currentUser else { return nil }
        let explicitFirst = ((user.value(forKey: "FirstName") as? String) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !explicitFirst.isEmpty {
            return HomeModelAdapter.isolated(explicitFirst)
        }
        let best = user.ppBestDisplayName().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !best.isEmpty, !best.contains("@") else { return nil }
        let firstToken = best.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? best
        return firstToken.isEmpty ? nil : HomeModelAdapter.isolated(firstToken)
    }

    private func categoryRail(embeddedInGuestHero: Bool = false) -> HomeCategoryRail {
        let style: HomeCategoryRailStyle
        if store.state.isUserLoggedIn {
            style = .circularPortraits
        } else {
            style = embeddedInGuestHero ? .guestPortraits : .circularPortraits
        }
        return HomeCategoryRail(
            categories: store.state.categories,
            selectedID: store.state.selectedMainKindID,
            entrancePresented: loadedEntranceVisible,
            onSelect: store.selectCategory,
            style: style
        )
    }

    /// Both designs use the existing Home data and routing owners.
    private func livingCompanionIndex(style: HomeCompanionHeroStyle, guestRailTitle: String?) -> some View {
        let state = store.state
        let petID = state.isUserLoggedIn ? store.selectedPriorityPet?.id : nil
        let orderID = state.isUserLoggedIn ? state.featuredOrder?.id : nil
        let reminder = store.livingCompanionReminder
        return HomeLivingCompanionSurface(
            style: style,
            plan: store.livingCompanionPlan(reminderTiming: reminder?.timing),
            signedIn: state.isUserLoggedIn,
            hasPet: petID != nil,
            showsSeparateScope: petID == nil || store.restorePetContextTitle != nil,
            greetingUserName: petID == nil ? livingCompanionGreetingName : nil,
            discoveryPetName: state.isUserLoggedIn ? store.personalizedPetName : nil,
            reminderPetName: state.isUserLoggedIn ? store.selectedPriorityPet.flatMap {
                let name = $0.name.trimmingCharacters(in: .whitespacesAndNewlines)
                return name.isEmpty ? nil : HomeModelAdapter.isolated(name)
            } : nil,
            discoveryCategoryTitle: store.selectedCategory?.title,
            discoveryCategoryID: state.selectedMainKindID,
            categories: state.categories,
            guestDiscovery: guestRailTitle.map { (title: $0, rail: categoryRail(embeddedInGuestHero: true)) },
            onGuestCategory: store.browseGuestCategory,
            onDohaCategory: store.browseDohaCategory,
            onAdvanceCategory: store.advanceDohaCategory,
            onInteractionChanged: store.setHeroInteractionActive,
            portraitOnline: state.connectivity == .online,
            shoppingTitle: store.shoppingTitle,
            shopHeadline: store.companionShoppingHeadline,
            reminderTiming: reminder?.timing,
            reminderDetail: reminder?.detail ?? store.scheduledCareDetail,
            order: state.isUserLoggedIn ? state.featuredOrder : nil,
            cartCount: state.isUserLoggedIn ? state.cartCount : 0,
            location: state.location,
            allowsOrderMotion: isInitialPresentationReady && !verticalScrollActive && presentedOrder == nil
                && state.connectivity == .online,
            onSelect: { action in
                store.performLivingCompanionAction(action, petID: petID, orderID: orderID, categoryID: state.selectedMainKindID)
            },
            onLocationTap: store.locationTapped,
            identity: {
                HomeCompanionIdentity(
                    pets: state.isUserLoggedIn ? state.pets : [],
                    selectedPet: state.isUserLoggedIn ? store.selectedPriorityPet : nil,
                    accent: petID != nil ? companionCategoryAccent : .ppPrimary,
                    showsIdentityTag: true,
                    passportStyle: style == .shopWindow,
                    companionHeroStyle: style,
                    onSelect: store.selectPet,
                    onEdit: store.editSelectedPet,
                    onOpenProfiles: store.openPetProfiles,
                    isBrowsingAllCategories: state.selectedMainKindID == nil,
                    onBrowseAllCategories: store.browseAllMarketplaceCategories
                )
            },
            scopeLine: {
                HomeCompanionScopeLine(
                    detail: store.heroPetContextDetail,
                    restoreTitle: state.isUserLoggedIn ? store.restorePetContextTitle : nil,
                    onRestore: store.restorePetContext,
                    reflowsInHero: true,
                    scopeAccent: store.usesCategoryAccentColors ? store.selectedCategory?.accent : nil
                )
            }
        )
    }

    private var companionIndexSurfaceGradient: LinearGradient {
        let appForegroundColor = Color(
            uiColor: UIColor(named: "AppForegroundColor") ?? .ppForeground
        )
        return LinearGradient(
            stops: [
                .init(color: appForegroundColor, location: 0),
                .init(color: appForegroundColor, location: 0.75),
                .init(color: Color.ppWarmPorcelain.opacity(0.35), location: 1)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    /// Section 0 keeps the Home scope and companion stationary when its page changes.
    /// Sections 4 (promotions) and 17 (marketplace) have their own presentation.
    private var companionIndex: some View {
        let outline = RoundedRectangle(cornerRadius: HomeVisualTokens.cardCorner + 4, style: .continuous)
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                companionScope
                    .padding(.horizontal, PPSpace.base)
                    .padding(.top, store.state.pets.isEmpty ? PPSpace.lg : PPSpace.sm)
                HomeSelectedCarousel(selection: store.heroSelection) { index in
                    HomeCompanionIndexPages(
                        pages: store.state.heroPages,
                        selectedIndex: index,
                        selectedCategory: store.selectedCategory,
                        direction: store.heroSelection.direction,
                        onSelect: store.selectHero,
                        onAdvance: store.advanceHero,
                        onPrimary: store.performHeroAction,
                        onSecondary: { page in
                            let pages = store.state.heroPages
                            let index = store.heroSelection.index
                            guard pages.indices.contains(index), pages[index].presentationID == page.presentationID else { return }
                            store.performHeroSecondaryAction(pages[index])
                        },
                        onInteractionChanged: store.setHeroInteractionActive
                    )
                }
                .padding(.horizontal, PPSpace.base)
                Divider().accessibilityHidden(true)
            }
            .background {
                Color.ppSurfaceElevated
                    .overlay { companionIndexSurfaceGradient }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            companionIdentity(compact: true)
                .padding(.horizontal, PPSpace.base)
                .padding(.vertical, PPSpace.sm)
                .background(Color.ppWarmPorcelain.opacity(0.45))
        }
        .background(Color.ppSurfaceElevated)
        .clipShape(outline)
        .overlay {
            outline.strokeBorder(
                contrast == .increased ? Color.ppTextPrimary : Color.ppSurfaceBorder,
                lineWidth: HomeVisualTokens.cardBorderWidth(contrast: contrast)
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .contain)
    }

    private var companionHeader: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            companionIdentity(compact: false)
            companionScope
        }
    }

    private var companionScope: some View {
        HomeCompanionScopeLine(
            detail: store.heroPetContextDetail,
            restoreTitle: store.restorePetContextTitle,
            onRestore: store.restorePetContext
        )
    }

    private func companionIdentity(compact: Bool, offHeroLayout: Bool = false) -> some View {
        HomeCompanionIdentity(
            pets: store.state.pets,
            selectedPet: store.selectedPriorityPet,
            accent: companionCategoryAccent,
            compact: compact,
            offHeroLayout: offHeroLayout,
            onSelect: store.selectPet,
            onEdit: store.editSelectedPet,
            onOpenProfiles: store.openPetProfiles,
            isBrowsingAllCategories: store.state.selectedMainKindID == nil,
            onBrowseAllCategories: store.browseAllMarketplaceCategories
        )
    }

    private var selectedPetCategoryAccent: UIColor? {
        guard let categoryID = store.selectedPriorityPet?.categoryID,
              let category = store.state.categories.first(where: {
                  HomeModelAdapter.mainKindID($0.raw) == categoryID
              }) else { return nil }
        return category.accent
    }

    private var companionCategoryAccent: UIColor {
        selectedPetCategoryAccent ?? .ppPrimary
    }

    /// Only tint the Home hero when the active pet profile category matches
    /// the current marketplace scope. Explicit All, guests, and category
    /// mismatches retain the original porcelain fade.
    private var activeHeroPetCategoryAccent: UIColor? {
        guard store.state.isUserLoggedIn,
              let selectedPet = store.selectedPriorityPet,
              let selectedCategoryID = store.state.selectedMainKindID,
              selectedPet.categoryID == selectedCategoryID,
              let category = store.state.categories.first(where: {
                  HomeModelAdapter.mainKindID($0.raw) == selectedCategoryID
              }) else { return nil }
        return category.accent
    }

    /// Expand only for a signed-in user with an active pet profile while
    /// browsing a concrete, different category. All and matching scopes keep
    /// the established hero artwork geometry.
    private var shouldEnlargeCategoryArtworkForPetMismatch: Bool {
        guard store.state.isUserLoggedIn,
              let selectedPet = store.selectedPriorityPet,
              let selectedCategoryID = store.state.selectedMainKindID,
              selectedPet.categoryID > 0,
              selectedPet.categoryID != selectedCategoryID,
              store.state.categories.contains(where: {
                  HomeModelAdapter.mainKindID($0.raw) == selectedPet.categoryID
              }),
              store.state.categories.contains(where: {
                  HomeModelAdapter.mainKindID($0.raw) == selectedCategoryID
              }) else { return false }
        return true
    }

    private var promotionRecovery: some View {
        let retrying = store.state.promotionRecovery == .retrying
        return Button(action: store.retryPromotions) {
            HStack(spacing: PPSpace.sm) {
                if retrying { ProgressView().accessibilityHidden(true) }
                else { Image(systemName: "arrow.clockwise").accessibilityHidden(true) }
                Text(HomeModelAdapter.localized(
                    retrying ? "home_campaign_retrying" : "home_campaign_retry",
                    fallback: retrying ? "Loading offers…" : "Couldn’t load offers. Try again."
                )).font(.subheadline.weight(.medium)).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, PPSpace.md).padding(.vertical, PPSpace.sm)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Color.homeSurface, in: RoundedRectangle(cornerRadius: PPCorner.card))
        }
        .disabled(retrying)
        .accessibilityIdentifier("home.promotions.retry")
    }

    @ViewBuilder
    private func marketingStage(_ source: PPHomeMarketingSource) -> some View {
        switch source {
        case .petContext:
            // `HomeStore` already owns rotation for these pages, so the stage
            // never starts a second timer for them.
            HomeSelectedCarousel(selection: store.heroSelection) { index in
                marketingStageComposition(
                    pages: store.state.heroPages,
                    selectedIndex: index,
                    discloseCampaign: false,
                    promotionMotionDirection: store.heroSelection.direction,
                    onAdvance: store.advanceHero,
                    categories: store.state.categories,
                    selectedCategoryID: store.state.selectedMainKindID,
                    onSelect: store.selectHero,
                    onPrimary: store.performHeroAction,
                    onSecondary: store.performHeroSecondaryAction,
                    onInteractionChanged: store.setHeroInteractionActive,
                    onSelectCategory: store.selectCategory
                )
            }

        case .promotions where store.state.showsPromotionRecovery:
            promotionRecovery
        case .promotions:
            HomeSelectedCarousel(selection: store.promotionSelection) { index in
                HomeCampaignRail(
                    pages: store.state.promotionPages, selectedIndex: index,
                    promotionMotionDirection: store.promotionSelection.direction,
                    onAdvance: store.advancePromotion,
                    onSelect: { identity in
                        // A refresh may have replaced or reordered offers during a scrub.
                        let current = store.state.promotionPages
                        guard let target = current.firstIndex(where: { $0.campaignIdentity == identity }),
                              current[target].campaignEnd.map({ $0 > Date() }) ?? true else { return }
                        store.selectPromotion(index: target)
                    },
                    onOpen: store.performHeroAction,
                    onInteraction: store.setPromotionInteractionActive,
                    onPause: store.setPromotionPaused,
                    onExposure: store.recordVisibleCampaign,
                    onAccessibilitySize: store.setPromotionAccessibilitySize,
                    onVisible: { visible in
                        if visible { store.setPromotionStageVisible(true) }
                        else { store.setPromotionStageVisible(false) }
                    },
                    paused: store.promotionUserPaused
                )
            }

        case .marketplace:
            let page = store.state.marketplaceHeroPage ?? store.fallbackMarketplaceHeroPage
            marketingStageComposition(
                pages: [page],
                selectedIndex: 0,
                discloseCampaign: false,
                categories: store.state.categories,
                selectedCategoryID: store.state.selectedMainKindID,
                marketplaceSignals: store.state.marketplaceSignals,
                onSelect: { _ in },
                onPrimary: store.performHeroAction,
                onSecondary: store.performHeroSecondaryAction,
                onInteractionChanged: { _ in },
                onSelectCategory: store.selectCategory,
                onMarketplaceSignal: store.loadMarketplaceSignal
            )
        }
    }

    /// Single decision point for the Home hero composition.
    ///
    /// `PPHomeHeroFlags.UseHeroV2` selects between the V2 full-bleed reference
    /// composition and the shipped `PPHomeMarketingStage` card. Both branches
    /// receive identical page data and identical store callbacks, so flipping
    /// the flag changes presentation only — never state, navigation, or the
    /// marketplace signal contract.
    @ViewBuilder
    private func marketingStageComposition(
        pages: [HomeHeroPage],
        selectedIndex: Int,
        discloseCampaign: Bool,
        promotionMotionDirection: Int = 0,
        onAdvance: ((Int) -> Void)? = nil,
        categories: [HomeCategoryModel] = [],
        selectedCategoryID: Int? = nil,
        marketplaceSignals: HomeMarketplaceSignals = HomeMarketplaceSignals(),
        onSelect: @escaping (Int) -> Void,
        onPrimary: @escaping (HomeHeroPage) -> Void,
        onSecondary: @escaping (HomeHeroPage) -> Void,
        onInteractionChanged: @escaping (Bool) -> Void,
        onSelectCategory: ((HomeCategoryModel?) -> Void)? = nil,
        onMarketplaceSignal: @escaping (HomeMarketplaceSignalKind) -> Void = { _ in }
    ) -> some View {
        if PPHomeHeroFlags.UseHeroV2 {
            HomeHeroV2Stage(
                pages: pages,
                selectedIndex: selectedIndex,
                discloseCampaign: discloseCampaign,
                promotionMotionDirection: promotionMotionDirection,
                onAdvance: onAdvance,
                categories: categories,
                selectedCategoryID: selectedCategoryID,
                petCategoryAccent: activeHeroPetCategoryAccent,
                expandsCategoryArtworkForPetMismatch: shouldEnlargeCategoryArtworkForPetMismatch,
                marketplaceSignals: marketplaceSignals,
                onSelect: onSelect,
                onPrimary: onPrimary,
                onSecondary: onSecondary,
                onInteractionChanged: onInteractionChanged,
                onSelectCategory: onSelectCategory,
                onMarketplaceSignal: onMarketplaceSignal,
                onCompanionSignal: store.performCompanionSignal
            )
        } else {
            PPHomeMarketingStage(
                pages: pages,
                selectedIndex: selectedIndex,
                discloseCampaign: discloseCampaign,
                promotionMotionDirection: promotionMotionDirection,
                onAdvance: onAdvance,
                marketplaceSignals: marketplaceSignals,
                onSelect: onSelect,
                onPrimary: onPrimary,
                onSecondary: onSecondary,
                onInteractionChanged: onInteractionChanged,
                onMarketplaceSignal: onMarketplaceSignal
            )
        }
    }

    // MARK: Zone 5 helpers

    private func careGateway(
        _ variant: PPHomeCareGatewayVariant
    ) -> some View {
        VStack(alignment: .leading, spacing: PPSpace.md) {
            if variant == .premiumCare, let context = store.careContextSubtitle {
                Button(action: store.openSelectedPetCare) {
                    HStack(alignment: .top, spacing: PPSpace.sm) {
                        Image(systemName: "calendar.badge.clock")
                            .font(.system(size: 18, weight: .medium))
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: PPSpace.xs) {
                            Text(HomeModelAdapter.localized("home_care_reminder_context", fallback: "From your companion’s schedule"))
                                .font(HomeFont.medium(13))
                                .foregroundStyle(Color.homeTextSecondary)
                            Text(context)
                                .font(HomeFont.medium(16))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "chevron.forward")
                            .font(.system(size: 11, weight: .medium))
                            .accessibilityHidden(true)
                    }
                    .foregroundStyle(Color.homeTextPrimary)
                    .padding(.vertical, PPSpace.sm)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(HomeCardPressStyle())
                .accessibilityElement(children: .combine)
                .accessibilityHint(HomeModelAdapter.localized("home_care_reminder_action", fallback: "Open care schedule in the pet profile"))
            }
            PPHomePetCareCard(
                title: HomeModelAdapter.localized("pet_care_title", fallback: "Pet Care"),
                summary: PPHomeZoneCopy.petCareCardSummary,
                categoryTitle: store.petCareCategoryTitle,
                open: store.openPetCareDirectory
            )
        }
    }

    // MARK: Explore more

    /// Every bounded-out module, rendered through the destination the resolver
    /// already proved reachable. Duplicated destinations collapse to one entry.
    private func exploreMoreEntries(
        for resolvedPlan: PPHomePresentationPlan
    ) -> [PPHomeExploreMoreRow.Entry] {
        var seen = Set<String>()
        var entries: [PPHomeExploreMoreRow.Entry] = []

        for suppressed in resolvedPlan.suppressedModules {
            guard let entry = exploreEntry(for: suppressed) else { continue }
            guard seen.insert(destinationKey(suppressed.destination)).inserted
            else { continue }
            entries.append(entry)
        }
        return entries
    }

    private func destinationKey(
        _ destination: PPHomeSuppressedDestination
    ) -> String {
        switch destination {
        case let .commerceSeeAll(kind): return "see-all-\(kind.rawValue)"
        case .marketplaceCampaign: return "marketplace"
        case .careGateway: return "care"
        case .adoption: return "adoption"
        case .petProfiles: return "pets"
        case .orderHistory: return "orders"
        case .search: return "search"
        }
    }

    private func exploreEntry(
        for suppressed: PPHomeSuppressedModule
    ) -> PPHomeExploreMoreRow.Entry? {
        switch suppressed.destination {
        case let .commerceSeeAll(kind):
            let title = store.state.sections
                .first { $0.kind == kind }?
                .title ?? PPHomeZoneCopy.exploreMarketplace
            return PPHomeExploreMoreRow.Entry(
                id: suppressed.rawID,
                title: title,
                symbol: symbol(for: kind),
                action: { store.seeAll(kind) }
            )
        case .marketplaceCampaign:
            return PPHomeExploreMoreRow.Entry(
                id: suppressed.rawID,
                title: PPHomeZoneCopy.exploreMarketplace,
                symbol: "bag.fill",
                action: store.exploreMarketplace
            )
        case .careGateway:
            return PPHomeExploreMoreRow.Entry(
                id: suppressed.rawID,
                title: PPHomeZoneCopy.careGatewayTitle,
                symbol: "stethoscope",
                action: store.openPetCareDirectory
            )
        case .adoption:
            return PPHomeExploreMoreRow.Entry(
                id: suppressed.rawID,
                title: PPHomeZoneCopy.adoption,
                symbol: "heart.fill",
                action: store.openAdoption
            )
        case .petProfiles:
            return PPHomeExploreMoreRow.Entry(
                id: suppressed.rawID,
                title: PPHomeZoneCopy.myPet,
                symbol: "pawprint.fill",
                action: store.openPetProfiles
            )
        case .orderHistory:
            return PPHomeExploreMoreRow.Entry(
                id: suppressed.rawID,
                title: PPHomeZoneCopy.orders,
                symbol: "shippingbox.fill",
                action: { store.seeAll(.currentOrder) }
            )
        case .search:
            return PPHomeExploreMoreRow.Entry(
                id: suppressed.rawID,
                title: PPHomeZoneCopy.search,
                symbol: "magnifyingglass",
                action: store.router.openSearch
            )
        }
    }

    private func symbol(for kind: HomeSectionID) -> String {
        switch kind {
        case .currentOrder: return "shippingbox.fill"
        case .buyAgain: return "arrow.counterclockwise"
        case .recommendations: return "sparkles"
        case .accessories: return "bag.fill"
        case .advertisements: return "megaphone.fill"
        case .food: return "cart.fill"
        case .medicines: return "cross.case.fill"
        case .nearbyAdvertisements: return "location.fill"
        case .services: return "wrench.and.screwdriver.fill"
        }
    }

    // MARK: Loading / empty

    private var loadingContent: some View {
        VStack(
            alignment: .leading,
            spacing: PPHomeSectionHeaderMetrics.sectionTopSpacing
        ) {
            PPHomeMarketingStage(
                pages: [],
                selectedIndex: 0,
                discloseCampaign: false,
                onSelect: { _ in },
                onPrimary: { _ in },
                onSecondary: { _ in },
                onInteractionChanged: { _ in }
            )
            .padding(.horizontal, HomeVisualTokens.contentHorizontalMargin)

            PPHomeEcosystemLauncher(
                featuredAction: nil,
                featuredPet: nil,
                actions: placeholderActions,
                onSelect: { _ in }
            )
            .redacted(reason: .placeholder)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .padding(.horizontal, HomeVisualTokens.contentHorizontalMargin)

            HomeInlineState(
                symbol: "hourglass",
                title: HomeModelAdapter.localized(
                    "home_pulse_loading_title",
                    fallback: "Preparing your Home"
                ),
                message: HomeModelAdapter.localized(
                    "home_pulse_loading_message",
                    fallback: "Pet context, marketplace, and care destinations are loading."
                ),
                actionTitle: nil,
                action: nil
            )
            .padding(.horizontal, HomeVisualTokens.contentHorizontalMargin)
        }
        .padding(.vertical, PPSpace.lg)
    }

    private var emptyContent: some View {
        VStack(alignment: .leading, spacing: PPSpace.xl) {
            HomeInlineState(
                symbol: "pawprint.fill",
                title: HomeModelAdapter.localized(
                    "home_pulse_empty_title",
                    fallback: "Your Home is ready to grow"
                ),
                message: HomeModelAdapter.localized(
                    "home_pulse_empty_message",
                    fallback: "Explore pet listings, products, and care destinations while new recommendations arrive."
                ),
                actionTitle: PPHomeZoneCopy.exploreMarketplace,
                action: store.exploreMarketplace
            )
        }
        .padding(.horizontal, HomeVisualTokens.contentHorizontalMargin)
        .padding(.vertical, PPSpace.xl)
        .homeEntrance(
            isVisible: loadedEntranceVisible,
            delay: 0.05,
            reduceMotion: reduceMotion
        )
        .onAppear(perform: startLoadedEntranceIfNeeded)
    }

    // MARK: Chrome

    private var background: some View {
        Color.homeCanvas.ignoresSafeArea()
    }

    private var bottomNavigationFade: some View {
        GeometryReader { proxy in
            let clearance = store.state.bottomContentClearance
            let fadeHeight: CGFloat = clearance > 0
                ? clearance + PPSpace.xs
                : (proxy.safeAreaInsets.bottom > 0 ? proxy.safeAreaInsets.bottom : 0)

            if fadeHeight > 0 {
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.0),
                        .init(color: Color.homeCanvas.opacity(0.12), location: 0.35),
                        .init(color: Color.homeCanvas.opacity(0.55), location: 0.70),
                        .init(color: Color.homeCanvas, location: 1.0),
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

    private func reloadAccent(for row: HomeRenderRow) -> Color {
        guard case let .module(module) = row.content else { return .homeBrand }
        switch module.kind {
        case .discoveryRail, .commerceRail, .marketingStage:
            return selectedMainKindAccent
        case .petContext, .ecosystemLauncher:
            return .homeStatusSuccess
        case .careGateway:
            return .homeVeterinary
        case .livePriorityOrder, .livePriorityCare:
            return .homeFocus
        case .communityGateway:
            return .ppQuickActionCommunity
        case .adoptionGateway:
            return Color.ppAdoptionInk
        case .pureLensFeature, .discoveryPrompt, .smartShortcuts:
            return .homeBrand
        }
    }

    private func verticalPadding(for row: HomeRenderRow) -> CGFloat {
        guard case let .module(module) = row.content else {
            return HomeVisualTokens.routineRowSpacing
        }
        switch module.kind {
        case .discoveryRail:
            return HomeVisualTokens.compactRowSpacing
        case .marketingStage:
            return PPHomeHeroFlags.UseHeroV2
                ? PPSpace.md
                : HomeVisualTokens.mediaRowSpacing
        default:
            return HomeVisualTokens.routineRowSpacing
        }
    }

    /// Keep related cards together. Reserve a larger break before a new
    /// group and leave extra room for accessibility text sizes.
    private func topPadding(
        for row: HomeRenderRow,
        after previousRow: HomeRenderRow?
    ) -> CGFloat {
        guard let previousRow else {
            return 0
        }
        let sameZone = row.zone == previousRow.zone
        let desiredGap: CGFloat
        if dynamicTypeSize.isAccessibilitySize {
            desiredGap = sameZone ? PPSpace.xl : HomeVisualTokens.sectionVerticalSpacing
        } else {
            desiredGap = sameZone ? PPSpace.lg : PPSpace.xl
        }
        return max(0, desiredGap - verticalPadding(for: previousRow))
    }

    private func hasStandaloneSectionHeader(_ row: HomeRenderRow) -> Bool {
        switch row.content {
        case .exploreMore:
            return true
        case let .module(module):
            switch module.kind {
            case .livePriorityOrder,
                 .commerceRail,
                 .careGateway,
                 .petContext,
                 .ecosystemLauncher:
                return true
            case .discoveryRail,
                 .discoveryPrompt,
                 .marketingStage,
                 .livePriorityCare,
                 .adoptionGateway,
                 .communityGateway,
                 .smartShortcuts,
                 .pureLensFeature:
                return false
            }
        }
    }

    private var isCategoryAccentEnabled: Bool {
        usesMainKindAccentColors
    }

    private var activeHomeAccent: Color? {
        guard isCategoryAccentEnabled else { return nil }
        guard let selectedID = store.state.selectedMainKindID,
              let category = store.state.categories.first(where: {
                  HomeModelAdapter.mainKindID($0.raw) == selectedID
              })
        else {
            return nil
        }
        return Color(uiColor: category.accent)
    }

    private var selectedMainKindAccent: Color {
        guard isCategoryAccentEnabled else { return .homeBrand }
        guard let selectedID = store.state.selectedMainKindID,
              let category = store.state.categories.first(where: {
                  HomeModelAdapter.mainKindID($0.raw) == selectedID
              })
        else {
            return .homeBrand
        }
        return Color(uiColor: category.accent)
    }

    private var pureLensAction: (() -> Void)? {
        guard store.state.config.pureLensVisible else {
            return nil
        }
        let homeStore = store
        return {
            homeStore.openPureLens()
        }
    }

    private var bottomPadding: CGFloat {
        // The root dock clearance already includes its measured height and
        // physical bottom inset. Keep only a small visual breathing room here;
        // adding a second navigation reserve creates the empty tail below the
        // final Home row.
        max(0, store.state.bottomContentClearance) + PPSpace.base
    }

    private func resetScrollActivity() {
        scrollIdleTask?.cancel()
        scrollIdleTask = nil
        verticalScrollActive = false
        store.setVerticalScrollActive(false)
    }

    private func handleScrollActivity(_ active: Bool) {
        if active {
            guard UIApplication.shared.applicationState == .active else { return }
            scrollIdleTask?.cancel()
            scrollIdleTask = nil
            guard !verticalScrollActive else { return }
            verticalScrollActive = true
            if active { settleLoadedEntrance() }
            store.setVerticalScrollActive(true)
            return
        }
        // A brief native idle phase between consecutive flings must not
        // restart animation clocks or drain queued catalog changes.
        guard verticalScrollActive, scrollIdleTask == nil else { return }
        scrollIdleTask = Task { @MainActor in
            do { try await Task.sleep(nanoseconds: 180_000_000) }
            catch { return }
            guard !Task.isCancelled else { return }
            scrollIdleTask = nil
            verticalScrollActive = false
            store.setVerticalScrollActive(false)
        }
    }

    private func startLoadedEntranceIfNeeded() {
        guard isInitialPresentationReady, !loadedEntranceVisible else { return }
        switch store.state.phase {
        case .loaded, .refreshing, .partial, .empty:
            break
        case .coldLoading, .warmLoading, .failed:
            return
        }
        guard !verticalScrollActive, !reduceMotion, !voiceOverEnabled, !switchControlEnabled,
              contrast != .increased,
              UIApplication.shared.applicationState == .active else {
            completeLoadedEntranceWithoutMotion()
            return
        }
        // Publish the phase without a feed-wide animated transaction.
        // Only the initial row poses interpolate their own presentation.
        loadedEntranceVisible = true
    }

    private func settleLoadedEntrance() {
        // A loading or covered Home has not begun its initial entrance yet.
        // UIKit application notifications stop actual motion, without relying
        // on a default scenePhase from a hosted SwiftUI hierarchy.
        guard loadedEntranceVisible else { return }
        completeLoadedEntranceWithoutMotion()
    }

    private func completeLoadedEntranceWithoutMotion() {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            loadedEntranceStopped = true
            loadedEntranceVisible = true
        }
    }

    private var placeholderFeaturedAction: HomePriorityAction {
        placeholderAction(id: "pet")
    }

    private var placeholderActions: [HomePriorityAction] {
        let hero = precedingCompanion(in: plan)
        var ids = ["shop", "food", "vet", "pharmacy"]
        if hero?.discovery.contains(.services) != true { ids.append("services") }
        return ids.map { placeholderAction(id: $0) }
    }

    private func placeholderAction(id: String) -> HomePriorityAction {
        HomePriorityAction(
            id: id,
            title: "••••",
            subtitle: "••••••••",
            systemImage: "pawprint.fill",
            accent: .ppPrimary,
            destination: .petProfile
        )
    }
}

/// Shared Nova affordance, rendered by `HomeCommandBar`. It uses the same
/// squircle, surface, and border vocabulary as the other command-surface
/// controls so the bar reads as one system rather than four styles.
@available(iOS 15.0, *)
struct HomeHeaderSparkleMotion: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    @State private var isAnimating = false

    var body: some View {
        Image(systemName: "sparkles")
            .font(
                .system(
                    size: 18,
                    weight: HomeVisualTokens.commandIconWeight
                )
            )
            .foregroundStyle(Color.ppAdoptionAccent)
            .frame(
                width: HomeCommandBar.controlSide,
                height: HomeCommandBar.controlSide
            )
            .background(HomeCommandBar.controlShape.fill(Color.homeSurface))
            .overlay {
                HomeCommandBar.controlShape.stroke(
                    Color.ppAdoptionAccent.opacity(
                        contrast == .increased ? 0.5 : 0.18
                    ),
                    lineWidth: contrast == .increased ? 1.5 : 1
                )
            }
            .contentShape(HomeCommandBar.controlShape)
            .accessibilityHidden(true)
    }
}

// MARK: - Community gateway · The way home

@available(iOS 15.0, *)
private struct HomeCommunityGateway: View {
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorSchemeContrast) private var contrast

    private var title: String {
        HomeModelAdapter.localized("home_community_gateway_title", fallback: "Pure Pets Community")
    }
    private var detail: String {
        HomeModelAdapter.localized("home_community_gateway_detail", fallback: "Find a home. Find a lost pet. Bring them together.")
    }
    private var actionTitle: String {
        HomeModelAdapter.localized("home_community_gateway_action", fallback: "Explore Community")
    }
    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: HomeVisualTokens.cardCorner, style: .continuous)
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: PPSpace.md) {
                if typeSize.isAccessibilitySize {
                    storyMark
                    copy
                } else {
                    HStack(alignment: .center, spacing: PPSpace.md) {
                        copy
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .layoutPriority(1)
                        storyMark
                    }
                }
                Rectangle()
                    .fill(Color.ppSeparator)
                    .frame(height: contrast == .increased ? 1.5 : 0.5)
                    .accessibilityHidden(true)
                HStack(spacing: PPSpace.sm) {
                    Text(verbatim: actionTitle)
                        .font(HomeFont.headline())
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: PPSpace.sm)
                    Image(systemName: "arrow.forward")
                        .font(.subheadline.weight(.semibold))
                        .accessibilityHidden(true)
                }
                .foregroundStyle(Color.ppAccentText)
                .frame(minHeight: 44)
            }
            .padding(PPSpace.base)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.ppSurfaceElevated, in: shape)
            .overlay { HomeLiquidSectionBorder(shape: shape) }
            .contentShape(shape)
        }
        .buttonStyle(HomeCardPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityValue(Text(verbatim: detail))
        .accessibilityHint(Text(verbatim: actionTitle))
        .accessibilityIdentifier("home.community")
    }

    private var copy: some View {
        VStack(alignment: .leading, spacing: PPSpace.xs) {
            Text(verbatim: title)
                .font(HomeFont.title1())
                .foregroundStyle(Color.ppTextPrimary)
            Text(verbatim: detail)
                .font(HomeFont.callout())
                .foregroundStyle(Color.ppTextSecondary)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// Three connected, decorative waypoints: care, discovery, and home.
    /// No remote artwork, fake member counts or live-status implications.
    private var storyMark: some View {
        ZStack {
            RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous)
                .fill(Color.ppQuietLilac)
            Path { path in
                path.move(to: CGPoint(x: 20, y: 67))
                path.addQuadCurve(to: CGPoint(x: 76, y: 30), control: CGPoint(x: 79, y: 73))
            }
            .stroke(Color.ppQuickActionCommunity.opacity(0.65),
                    style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [2, 5]))
            Circle()
                .fill(Color.ppSurfaceElevated)
                .frame(width: 48, height: 48)
                .overlay {
                    Image(systemName: "house.fill")
                        .font(.system(size: 23, weight: .semibold))
                        .foregroundStyle(Color.ppAccentText)
                }
                .position(x: 74, y: 31)
            Circle()
                .fill(Color.ppSurfaceElevated)
                .frame(width: 34, height: 34)
                .overlay {
                    Image(systemName: "pawprint.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color.ppAccentText)
                }
                .position(x: 22, y: 68)
            Image(systemName: "heart.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.ppAccentText)
                .position(x: 32, y: 22)
        }
        .frame(width: 104, height: 96)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

@available(iOS 15.0, *)
private struct HomeAdoptionSection: View {
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.homeVerticalScrollActive) private var scrollActive
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControlEnabled
    @State private var playing = false
    @State private var hasPlayed = false

    private var title: String { HomeModelAdapter.localized("home_adopt_title", fallback: "Meet your next companion") }
    private var detail: String { HomeModelAdapter.localized("home_adopt_subtitle", fallback: "Explore adoption listings") }
    private var actionTitle: String { HomeModelAdapter.localized("home_quick_action_adopt", fallback: "Adopt") }
    private var canPlay: Bool {
        !scrollActive && !reduceMotion && !voiceOverEnabled && !switchControlEnabled
            && scenePhase == .active && !typeSize.isAccessibilitySize
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label(HomeModelAdapter.localized("home_adopt_new_eyebrow", fallback: "A new beginning"), systemImage: "heart")
                        .font(HomeFont.semiBold(13))
                        .foregroundStyle(Color.ppAdoptionInk)
                    Spacer(minLength: 4)
                    Image(systemName: "arrow.up.forward")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.ppAdoptionInk)
                        .accessibilityHidden(true)
                }
                if typeSize.isAccessibilitySize {
                    copy
                } else {
                    HStack(alignment: .center, spacing: 12) {
                        copy
                        artwork
                    }
                }
                HStack {
                    Text(verbatim: actionTitle).font(HomeFont.headline())
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.forward").font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(Color.ppAdoptionInk)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(Color.ppAdoptionSoftSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.homeSurface, in: RoundedRectangle(cornerRadius: HomeVisualTokens.cardCorner, style: .continuous))
            .overlay {
                HomeLiquidSectionBorder(shape: RoundedRectangle(cornerRadius: HomeVisualTokens.cardCorner, style: .continuous))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(HomeCardPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityValue(Text(verbatim: detail))
        .accessibilityHint(Text(verbatim: actionTitle))
        .accessibilityIdentifier("home.adoption")
        .task(id: canPlay) {
            playing = false
            guard canPlay, !hasPlayed else { return }
            // No independent repeat/transform animation while the feed moves.
            // One bounded playback per mounted identity; a fling cancels it.
            hasPlayed = true
            playing = true
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard !Task.isCancelled else { return }
            playing = false
        }
        .onDisappear { playing = false }
    }

    private var copy: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: title).font(HomeFont.bold(24)).foregroundStyle(Color.ppTextPrimary)
            Text(verbatim: detail).font(HomeFont.callout()).foregroundStyle(Color.ppTextSecondary)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var artwork: some View {
        ZStack(alignment: .bottomTrailing) {
            Circle().fill(Color.ppAdoptionInk.opacity(0.10)).frame(width: 94, height: 94)
            if hasPlayed && !reduceMotion {
                HomeHeroLottieRepresentable(
                    animationName: "LottieAnimations/WomanPlayingWithCat.json",
                    loadsFromFirebase: true, playbackEnabled: playing && canPlay
                )
                .frame(width: 108, height: 108)
            } else {
                Image(systemName: "house.fill")
                    .font(.system(size: 38, weight: .semibold))
                    .foregroundStyle(Color.ppAdoptionInk)
                    .frame(width: 94, height: 94)
            }
            Image(systemName: "heart.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.ppAdoptionInk)
                .frame(width: 32, height: 32)
                .background(Color.homeSurface, in: Circle())
                // Fixed geometry while scrolling.
        }
        .frame(width: 112, height: 112)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

@available(iOS 15.0, *)
private struct HomeOrderContextSheet: View {
    let order: HomeOrderModel
    let openDetails: () -> Void
    let openHistory: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: PPSpace.lg) {
            Capsule()
                .fill(Color.homeSeparator)
                .frame(width: 38, height: 5)
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)

            HStack(spacing: PPSpace.md) {
                PPSheetBackButton { dismiss() }
                Image(systemName: order.symbol)
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(Color.homeBrand)
                    .frame(width: 54, height: 54)
                    .background(Color.homeAmbientField, in: RoundedRectangle(
                        cornerRadius: PPCorner.medium,
                        style: .continuous
                    ))
                VStack(alignment: .leading, spacing: 3) {
                    Text(HomeModelAdapter.localized(
                        "home_pulse_current_order_title",
                        fallback: "Current order"
                    ))
                    .font(HomeFont.title2())
                    .foregroundStyle(Color.homeTextPrimary)
                    Text(order.reference)
                        .font(HomeFont.footnote())
                        .foregroundStyle(Color.homeTextSecondary)
                }
            }

            VStack(alignment: .leading, spacing: PPSpace.sm) {
                Text(order.statusTitle)
                    .font(HomeFont.headline())
                    .foregroundStyle(Color.homeTextPrimary)
                Text(order.statusHint)
                    .font(HomeFont.callout())
                    .foregroundStyle(Color.homeTextSecondary)
                ProgressView(value: order.progress)
                    .tint(Color.homeBrand)
                    .accessibilityLabel(order.statusTitle)
            }

            HStack {
                Text(String(
                    format: HomeModelAdapter.localized(
                        "home_pulse_order_items",
                        fallback: "%d items"
                    ),
                    order.itemCount
                ))
                Spacer()
                if !order.amount.isEmpty {
                    Text(order.amount)
                }
            }
            .font(HomeFont.bold(15))
            .foregroundStyle(Color.homeTextPrimary)

            Button(action: openDetails) {
                Text(HomeModelAdapter.localized("Details", fallback: "Details"))
                    .font(HomeFont.bold(16))
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(Color.homeBrand, in: RoundedRectangle(
                        cornerRadius: PPCorner.small,
                        style: .continuous
                    ))
            }
            .buttonStyle(.plain)

            Button(action: openHistory) {
                Text(HomeModelAdapter.localized(
                    "home_pulse_orders",
                    fallback: "Orders"
                ))
                .font(HomeFont.bold(16))
                .foregroundStyle(Color.homeBrand)
                .frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(.plain)
        }
        .padding(PPSpace.xl)
        .background(Color.homeCanvas.ignoresSafeArea())
    }
}

private struct HomeEntranceMotionStoppedKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var homeEntranceMotionStopped: Bool {
        get { self[HomeEntranceMotionStoppedKey.self] }
        set { self[HomeEntranceMotionStoppedKey.self] = newValue }
    }
}

private struct HomeInitialEntrancePose: AnimatableModifier {
    var progress: Double
    let isStatic: Bool

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        // A non-animated gate can finish an in-flight pose even when its
        // progress already targets 1. Layout and hit testing remain native.
        let amount = isStatic ? 1 : min(max(progress, 0), 1)
        content
            .opacity(0.92 + 0.08 * amount)
            .offset(y: CGFloat(6 * (1 - amount)))
    }
}

private struct HomeEntranceModifier: ViewModifier {
    let isVisible: Bool
    let delay: Double
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        content.modifier(HomeEcosystemEntranceModifier(
            isVisible: isVisible,
            sectionIndex: 0,
            reduceMotion: reduceMotion
        ))
    }
}

private struct HomeSectionEntranceModifier: ViewModifier {
    let isVisible: Bool
    let sectionIndex: Int
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        content.modifier(HomeEcosystemEntranceModifier(
            isVisible: isVisible,
            sectionIndex: sectionIndex,
            reduceMotion: reduceMotion
        ))
    }
}

/// Every row reads Home's one initial phase. Independently animated content
/// can opt out; the existing role/index arguments preserve caller contracts.
private struct HomeResolvedSectionEntranceModifier: ViewModifier {
    let isVisible: Bool
    let sectionIndex: Int
    let reduceMotion: Bool
    let usesEcosystemMotion: Bool
    let usesIndependentContentMotion: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if usesIndependentContentMotion {
            content
        } else if usesEcosystemMotion {
            content.modifier(HomeEcosystemEntranceModifier(
                isVisible: isVisible,
                sectionIndex: sectionIndex,
                reduceMotion: reduceMotion
            ))
        } else {
            content.modifier(HomeSectionEntranceModifier(
                isVisible: isVisible,
                sectionIndex: sectionIndex,
                reduceMotion: reduceMotion
            ))
        }
    }
}

/// A rendering pose, not another animation owner. HomeView animates the
/// shared visibility value; new lazy rows start settled without replay.
private struct HomeEcosystemEntranceModifier: ViewModifier {
    let isVisible: Bool
    let sectionIndex: Int
    let reduceMotion: Bool

    @Environment(\.homeEntranceMotionStopped) private var homeMotionStopped
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControlEnabled
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var settledAfterDisappearance = false

    func body(content: Content) -> some View {
        content
            .modifier(HomeInitialEntrancePose(
                progress: isVisible ? 1 : 0,
                isStatic: motionSuppressed
            ))
            .animation(motionSuppressed ? nil : .easeOut(duration: 0.24), value: isVisible)
            .onDisappear(perform: settleAfterDisappearance)
    }

    private var motionSuppressed: Bool {
        sectionIndex >= 3 ||
            homeMotionStopped ||
            reduceMotion ||
            voiceOverEnabled ||
            switchControlEnabled ||
            contrast == .increased ||
            settledAfterDisappearance
    }

    private func settleAfterDisappearance() {
        guard !settledAfterDisappearance else { return }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            settledAfterDisappearance = true
        }
    }
}

// MARK: - HomeVerticalSectionReveal — willDisplaySection equivalent

/// A quiet, native scroll-in settle for sections inside the vertical Home feed.
///
/// `LazyVStack` viewport appearances do not need a second spatial transition:
/// the scroll view already provides it. Rows that arrive after the initial load
/// therefore crossfade once, avoiding scale/offset springs that compete with
/// sticky chrome and continuous scrolling. The first loaded pass remains owned
/// by `HomeSectionEntranceModifier`.
private struct HomeVerticalSectionReveal: ViewModifier {
    let entranceAlreadyPlayed: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealed = false

    func body(content: Content) -> some View {
        content
            .opacity(opacityValue)
            .animation(revealAnimation, value: revealed)
            .onAppear { handleAppear() }
    }

    private var opacityValue: Double {
        guard entranceAlreadyPlayed else { return 1 }
        return revealed ? 1 : 0
    }

    private var revealAnimation: Animation {
        guard entranceAlreadyPlayed else { return .linear(duration: 0) }
        return .easeOut(duration: reduceMotion ? 0.16 : 0.20)
    }

    private func handleAppear() {
        guard !revealed else { return }
        if !entranceAlreadyPlayed {
            // Initial entrance window — HomeSectionEntranceModifier owns this.
            revealed = true
            return
        }
        // Defer one run-loop so the staged opacity is committed first.
        DispatchQueue.main.async {
            guard !revealed else { return }
            revealed = true
        }
    }
}

/// A one-shot data-arrival signal that never transforms or fades shelf content.
/// Rapid revisions coalesce before presentation, and cancellation always leaves
/// the section itself in its stable rendered pose.
private struct HomeSectionDataReloadModifier: ViewModifier {
    let revision: Int
    let accent: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.homeVerticalScrollActive) private var scrollActive
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.layoutDirection) private var layoutDirection
    @State private var observedRevision: Int?
    @State private var traceProgress: CGFloat = 0
    @State private var bloomProgress: CGFloat = 0
    @State private var signalOpacity: Double = 0

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .topLeading) {
                HomeSectionReloadSignal(
                    accent: accent,
                    traceProgress: traceProgress,
                    bloomProgress: bloomProgress,
                    signalOpacity: signalOpacity,
                    lineAnchor: semanticLineAnchor
                )
                .padding(.leading, HomeVisualTokens.contentHorizontalMargin)
            }
            .task(id: ReloadPlaybackKey(revision: revision, suppressed: motionIsSuppressed)) {
                await presentReloadSignalIfNeeded()
            }
            .onChange(of: reduceMotion) { enabled in
                if enabled {
                    resetSignal()
                }
            }
            .onDisappear(perform: resetSignal)
    }

    private struct ReloadPlaybackKey: Hashable {
        let revision: Int
        let suppressed: Bool
    }

    @MainActor
    private func presentReloadSignalIfNeeded() async {
        if motionIsSuppressed {
            observedRevision = revision
            resetSignal()
            return
        }
        guard let previousRevision = observedRevision else {
            observedRevision = revision
            resetSignal()
            return
        }
        guard previousRevision != revision else { return }
        observedRevision = revision

        guard !motionIsSuppressed else {
            resetSignal()
            return
        }

        guard await wait(HomeSectionReloadMotion.coalescingDelay) else {
            return
        }

        if signalOpacity > 0.001 {
            withAnimation(.easeOut(
                duration: HomeSectionReloadMotion.interruptionDuration
            )) {
                signalOpacity = 0
            }
            guard await wait(HomeSectionReloadMotion.interruptionDelay) else {
                return
            }
        }

        resetSignal()
        withAnimation(HomeSectionReloadMotion.arrivalAnimation) {
            traceProgress = 1
            bloomProgress = 1
            signalOpacity = 1
        }

        guard await wait(HomeSectionReloadMotion.arrivalDelay) else {
            return
        }

        withAnimation(.easeOut(
            duration: HomeSectionReloadMotion.departureDuration
        )) {
            signalOpacity = 0
        }

        guard await wait(HomeSectionReloadMotion.departureDelay) else {
            return
        }
        resetSignal()
    }

    @MainActor
    private func wait(_ nanoseconds: UInt64) async -> Bool {
        do {
            try await Task<Never, Never>.sleep(nanoseconds: nanoseconds)
            return !Task.isCancelled && !motionIsSuppressed
        } catch {
            return false
        }
    }

    private func resetSignal() {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            traceProgress = 0
            bloomProgress = 0
            signalOpacity = 0
        }
    }

    private var motionIsSuppressed: Bool {
        scrollActive || scenePhase != .active || reduceMotion ||
        UIAccessibility.isVoiceOverRunning ||
        UIAccessibility.isSwitchControlRunning
    }

    private var semanticLineAnchor: UnitPoint {
        layoutDirection == .rightToLeft ? .trailing : .leading
    }
}

private struct HomeSectionReloadSignal: View {
    let accent: Color
    let traceProgress: CGFloat
    let bloomProgress: CGFloat
    let signalOpacity: Double
    let lineAnchor: UnitPoint

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        HStack(spacing: PPSpace.xs) {
            ZStack {
                Circle()
                    .stroke(
                        accent.opacity(contrast == .increased ? 0.88 : 0.46),
                        lineWidth: contrast == .increased ? 1.5 : 1
                    )
                    .frame(
                        width: HomeSectionReloadMotion.bloomDiameter,
                        height: HomeSectionReloadMotion.bloomDiameter
                    )
                    .scaleEffect(
                        HomeSectionReloadMotion.bloomStartScale +
                            (HomeSectionReloadMotion.bloomTravel * bloomProgress)
                    )
                    .opacity(
                        signalOpacity * (1 - Double(bloomProgress))
                    )

                Circle()
                    .fill(accent)
                    .frame(
                        width: HomeSectionReloadMotion.originDiameter,
                        height: HomeSectionReloadMotion.originDiameter
                    )
            }
            .frame(
                width: HomeSectionReloadMotion.bloomDiameter,
                height: HomeSectionReloadMotion.bloomDiameter
            )

            Capsule()
                .fill(accent.opacity(contrast == .increased ? 1 : 0.68))
                .frame(
                    width: HomeSectionReloadMotion.traceWidth,
                    height: contrast == .increased
                        ? HomeSectionReloadMotion.increasedTraceHeight
                        : HomeSectionReloadMotion.traceHeight
                )
                .scaleEffect(
                    x: max(HomeSectionReloadMotion.minimumTraceScale, traceProgress),
                    y: 1,
                    anchor: lineAnchor
                )
        }
        .frame(height: PPSpace.sm)
        .opacity(signalOpacity)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private enum HomeSectionReloadMotion {
    static let coalescingDelay: UInt64 = 90_000_000
    static let interruptionDelay: UInt64 = 80_000_000
    static let arrivalDelay: UInt64 = 260_000_000
    static let departureDelay: UInt64 = 200_000_000

    static let interruptionDuration = 0.08
    static let arrivalDuration = 0.24
    static let departureDuration = 0.20
    static let arrivalAnimation = Animation.timingCurve(
        0.2,
        0,
        0,
        1,
        duration: arrivalDuration
    )

    static let bloomDiameter: CGFloat = 8
    static let originDiameter: CGFloat = 3
    static let bloomStartScale: CGFloat = 0.56
    static let bloomTravel: CGFloat = 0.72
    static let traceWidth: CGFloat = 40
    static let traceHeight: CGFloat = 1.5
    static let increasedTraceHeight: CGFloat = 2
    static let minimumTraceScale: CGFloat = 0.02
}

extension View {
    /// The system phase includes touch tracking, deceleration, and programmatic
    /// animations. Attach to the vertical ScrollView, not a nested shelf.
    @ViewBuilder
    fileprivate func homeNativeScrollActivity(onChange: @escaping (Bool) -> Void) -> some View {
        if #available(iOS 18.0, *) {
            self.onScrollPhaseChange { _, phase in
                onChange(phase != .idle)
            }
        } else {
            self
        }
    }

    func homeEntrance(
        isVisible: Bool,
        delay: Double,
        reduceMotion: Bool
    ) -> some View {
        modifier(HomeEntranceModifier(
            isVisible: isVisible,
            delay: delay,
            reduceMotion: reduceMotion
        ))
    }

    func homeResolvedSectionEntrance(
        isVisible: Bool,
        sectionIndex: Int,
        reduceMotion: Bool,
        usesEcosystemMotion: Bool,
        usesIndependentContentMotion: Bool = false
    ) -> some View {
        modifier(HomeResolvedSectionEntranceModifier(
            isVisible: isVisible,
            sectionIndex: sectionIndex,
            reduceMotion: reduceMotion,
            usesEcosystemMotion: usesEcosystemMotion,
            usesIndependentContentMotion: usesIndependentContentMotion
        ))
    }

    func homeSectionDataReload(
        revision: Int,
        accent: Color
    ) -> some View {
        modifier(HomeSectionDataReloadModifier(
            revision: revision,
            accent: accent
        ))
    }

    @ViewBuilder
    func scrollDismissesKeyboardCompat() -> some View {
        if #available(iOS 16.0, *) {
            self.scrollDismissesKeyboard(.interactively)
        } else {
            self
        }
    }
}

extension Color {
    static var homeCanvas: Color {
        .ppSurfaceBase
    }

    static var homeAmbientField: Color {
        .ppSurfaceOverlay
    }

    static var homeAtmosphere: Color {
        .homeAmbientField
    }

    static var homeSectionBand: Color {
        .ppSecondarySurface
    }

    static var homeSurface: Color {
        .ppSurfaceRaised
    }

    static var homeRaisedSurface: Color {
        .ppSurfaceElevated
    }

    static var homeTextPrimary: Color {
        .ppTextPrimary
    }

    static var homeTextSecondary: Color {
        .ppTextSecondary
    }

    static var homeBrand: Color {
        .ppPrimary
    }

    static var homeBrandDeep: Color {
        .ppPrimaryDarker
    }

    static var homeVeterinary: Color {
        .ppCareAccent
    }

    static var homePharmacy: Color {
        .ppCareAccent
    }

    static var homeServices: Color {
        .ppCareAccent
    }

    static var homeStatusSuccess: Color {
        .ppSuccess
    }

    static var homeStatusWarning: Color {
        .ppWarning
    }

    static var homeStatusError: Color {
        .ppError
    }

    static var homeSeparator: Color {
        .ppSeparator
    }

    static var homeFocus: Color {
        .ppInfo
    }
}


// MARK: - Native scroll phase, independent of pixel offset

private struct HomeVerticalScrollActiveKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var homeVerticalScrollActive: Bool {
        get { self[HomeVerticalScrollActiveKey.self] }
        set { self[HomeVerticalScrollActiveKey.self] = newValue }
    }
}

/// Observes only the vertical scroll container's native gesture lifecycle.
/// A bounded settle poll runs only after a pan ends; no offset publishing,
/// delegate replacement, display link, or per-frame SwiftUI state mutation.
private struct HomeScrollActivityProbe: UIViewRepresentable {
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
                    if candidate.isTracking || candidate.isDragging || candidate.isDecelerating {
                        publish(true)
                        scheduleSettle()
                    }
                    return
                }
                ancestor = view.superview
            }
        }

        @objc private func panChanged(_ gesture: UIPanGestureRecognizer) {
            switch gesture.state {
            case .began, .changed:
                if gesture.state == .began || !active {
                    settleWork?.cancel()
                    settleWork = nil
                    // A pan interrupted by suspension can miss its end event.
                    // Reassert a new gesture once, never on each movement.
                    publish(true, newGesture: gesture.state == .began)
                }
            case .ended, .cancelled, .failed:
                scheduleSettle()
            default: break
            }
        }

        private func scheduleSettle() {
            settleWork?.cancel()
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.settleWork = nil
                if let scroll = self.scroll, scroll.isTracking || scroll.isDragging || scroll.isDecelerating {
                    self.scheduleSettle()
                } else {
                    self.publish(false)
                }
            }
            settleWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.10, execute: work)
        }

        private func publish(_ value: Bool, newGesture: Bool = false) {
            guard active != value || newGesture else { return }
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

/// The feed is not an observer of timer-driven page changes.
private struct HomeSelectedCarousel<Content: View>: View {
    @ObservedObject var selection: HomeCarouselSelection
    @ViewBuilder let content: (Int) -> Content
    var body: some View { content(selection.index) }
}


// MARK: - ORION Living Companion

private extension HomeHeroPetArt {
    // Keep the animal's face clear of the copy in both directions.
    var trailingInset: CGFloat {
        switch self {
        case .bird: return 1
        case .falcon, .gazelle, .sugarGlider: return 2
        case .cat, .camel, .hamster, .fish: return 3
        case .horse, .sheep, .lopRabbit: return 4
        case .rabbit: return 6
        case .dog: return 10
        case .monkey, .turtle: return -4
        }
    }
}

/// Only this illustration rebinds on a category change. An earlier request
/// may finish warming the shared cache, but cannot paint the next category.
@available(iOS 15.0, *)
private struct HomeHeroPortrait: View {
    let art: HomeHeroPetArt
    let canRefresh: Bool
    @State private var portrait: UIImage?

    private var image: Image {
        if let portrait { return Image(uiImage: portrait) }
        return Image(decorative: art.fallbackAsset)
    }

    var body: some View {
        image
            .resizable()
            .scaledToFit()
            .task(id: canRefresh) {
                let store = HomeHeroPortraitStore.shared
                let cached = await store.cached(art)
                guard !Task.isCancelled else { return }
                if let cached { portrait = cached }
                guard canRefresh else { return }
                // Don't start network work for categories skipped during a swipe.
                try? await Task.sleep(nanoseconds: 150_000_000)
                guard !Task.isCancelled else { return }
                let updated = await store.refreshed(art, cached: cached)
                guard !Task.isCancelled, let updated else { return }
                portrait = updated
            }
    }
}

/// The dial and its disclosure share the same confirmed journey. The only
/// continuously updated layer is the small marker on the current segment.
@available(iOS 15.0, *)
private struct HomeCompanionOrderDial: View {
    let journey: PPOrderLivingHandoffRail.CompanionJourney
    let accent: Color
    let allowsMotion: Bool

    @Environment(\.layoutDirection) private var direction
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var visible = false

    private var key: String { journey.steps[journey.current].key }
    private var finished: Bool { key == "delivered" || key == "completed" }
    private var fill: Color {
        if finished { return .ppCareSoftSurface }
        return scheme == .dark ? Color(red: 0.22, green: 0.17, blue: 0.18)
            : Color(red: 1, green: 0.954, blue: 0.915)
    }

    var body: some View {
        let count = CGFloat(journey.steps.count)
        let angle = 360 * (Double(journey.current) + 0.5) / Double(journey.steps.count)
        let future = contrast == .increased ? Color.ppTextSecondary : accent.opacity(scheme == .dark ? 0.36 : 0.21)
        let content = ZStack {
            Circle().fill(fill).frame(width: 88, height: 88)
            illustration
            ZStack {
                ForEach(journey.steps.indices, id: \.self) { index in
                    Circle()
                        .trim(from: CGFloat(index) / count + 0.011, to: CGFloat(index + 1) / count - 0.011)
                        .stroke(index <= journey.current ? accent : future,
                                style: StrokeStyle(lineWidth: index == journey.current ? 5.8 : 4, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                marker
                    .offset(y: -50)
                    .rotationEffect(.degrees(angle))
            }
            .frame(width: 100, height: 100)
            .scaleEffect(x: direction == .rightToLeft ? -1 : 1, y: 1)
        }
        .frame(width: 108, height: 108)
        .onAppear { visible = true }
        .onDisappear { visible = false }
        .accessibilityHidden(true)
        if #available(iOS 18.0, *) {
            content.onScrollVisibilityChange(threshold: 0.5) { visible = $0 }
        } else {
            content
        }
    }

    @ViewBuilder private var marker: some View {
        if allowsMotion && visible {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { frame in
                let phase = frame.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2)
                let breath = CGFloat((1 - cos(phase * .pi)) / 2)
                dot.overlay {
                    Circle().stroke(accent.opacity(0.45 * Double(1 - breath)), lineWidth: 1.3)
                        .scaleEffect(1 + 0.75 * breath)
                }
            }
        } else {
            dot
        }
    }

    private var dot: some View {
        Circle().fill(accent)
            .frame(width: 9, height: 9)
            .overlay { Circle().stroke(Color.ppSurface, lineWidth: 1.5) }
    }

    private var badgeSymbol: String {
        switch key {
        case "preparing_for_shipment": return "clock"
        case "delivery_partner_assigned": return "person"
        case "delivered": return "house"
        default: return "checkmark"
        }
    }

    private var illustration: some View {
        let bag = key == "pending"
        let van = key == "on_the_way"
        return ZStack {
            Canvas { context, size in
                context.translateBy(x: size.width / 2, y: size.height / 2)
                let paper = Color(red: 0.96, green: 0.73, blue: 0.53)
                let side = Color(red: 0.81, green: 0.47, blue: 0.32)
                let top = Color(red: 1, green: 0.87, blue: 0.68)
                let tape = Color(red: 1, green: 0.97, blue: 0.89)
                func polygon(_ points: [(CGFloat, CGFloat)]) -> Path {
                    Path { path in
                        for (index, point) in points.enumerated() {
                            let p = CGPoint(x: point.0, y: point.1)
                            if index == 0 { path.move(to: p) } else { path.addLine(to: p) }
                        }
                        path.closeSubpath()
                    }
                }
                if bag {
                    let handle = Path(ellipseIn: CGRect(x: -10, y: -24, width: 20, height: 22))
                    context.stroke(handle, with: .color(side), lineWidth: 3.5)
                    context.fill(Path(roundedRect: CGRect(x: -21, y: -14, width: 42, height: 40),
                                      cornerRadius: 6), with: .color(accent))
                } else if van {
                    context.fill(Path(roundedRect: CGRect(x: -25, y: -16, width: 34, height: 30),
                                      cornerRadius: 4), with: .color(paper))
                    context.fill(polygon([(9,-7),(21,-7),(29,4),(29,14),(9,14)]), with: .color(accent))
                    context.fill(polygon([(12,-4),(19,-4),(25,4),(12,4)]), with: .color(tape))
                    for x: CGFloat in [-14, 18] {
                        let wheel = CGRect(x: x - 5.5, y: 8.5, width: 11, height: 11)
                        context.fill(Path(ellipseIn: wheel), with: .color(Color(white: 0.2)))
                        context.fill(Path(ellipseIn: wheel.insetBy(dx: 3.5, dy: 3.5)), with: .color(tape))
                    }
                } else {
                    context.fill(polygon([(-24,-15),(3,-25),(25,-13),(-1,-2)]), with: .color(top))
                    context.fill(polygon([(-24,-15),(-1,-2),(-1,26),(-24,13)]), with: .color(side))
                    context.fill(polygon([(-1,-2),(25,-13),(25,15),(-1,26)]), with: .color(paper))
                    context.fill(polygon([(-15,-18.5),(-8,-21),(14,-8.5),(14,1),(10,0),(7,3),(7,-5.3)]),
                                 with: .color(tape))
                }
            }
            .frame(width: 70, height: 70)
            Image(systemName: "pawprint.fill")
                .font(.system(size: bag ? 22 : 13, weight: .semibold))
                .foregroundStyle(van ? Color(red: 0.54, green: 0.23, blue: 0.16) : Color.white)
                .offset(x: bag ? 0 : (van ? -8 : -12), y: van ? -3 : 6)
            if !bag && !van {
                Image(systemName: badgeSymbol)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color.white)
                    .frame(width: 25, height: 25)
                    .background(finished ? Color.ppCarePrimaryAction : Color.ppPrimary, in: Circle())
                    .overlay { Circle().stroke(fill, lineWidth: 2) }
                    .offset(x: 20, y: 18)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .scaleEffect(x: van && direction == .rightToLeft ? -1 : 1, y: 1)
    }
}

/// The existing Home hero's configured position and identity remain unchanged.
/// Task priority, signed-in data and order actions are shared across both presentations.
@available(iOS 15.0, *)
private struct HomeLivingCompanionSurface<Identity: View, ScopeLine: View>: View {
    let style: HomeCompanionHeroStyle
    let plan: HomeLivingCompanionPlan
    let signedIn: Bool
    let hasPet: Bool
    let showsSeparateScope: Bool
    let greetingUserName: String?
    let discoveryPetName: String?
    let reminderPetName: String?
    let discoveryCategoryTitle: String?
    let discoveryCategoryID: Int?
    let categories: [HomeCategoryModel]
    let guestDiscovery: (title: String, rail: HomeCategoryRail)?
    let onGuestCategory: (HomeCategoryModel?) -> Void
    let onDohaCategory: (HomeCategoryModel?) -> Void
    let onAdvanceCategory: (Int) -> Void
    let onInteractionChanged: (Bool) -> Void
    let portraitOnline: Bool
    let shoppingTitle: String?
    let shopHeadline: String?
    let reminderTiming: HomeLivingReminderTiming?
    let reminderDetail: String?
    let order: HomeOrderModel?
    let cartCount: Int
    let location: HomeLocationModel
    let allowsOrderMotion: Bool
    let onSelect: (HomeLivingCompanionAction) -> Void
    let onLocationTap: () -> Void
    let identity: () -> Identity
    let scopeLine: () -> ScopeLine

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControlEnabled
    @Environment(\.scenePhase) private var scenePhase

    @Environment(\.layoutDirection) private var direction
    @Environment(\.homeShelfViewportWidth) private var viewportWidth
    // UIKit owns this hosted screen's activation lifecycle. Do not gate
    // Living Companion motion on SwiftUI's default hosted scenePhase.
    @State private var applicationActive = false
    @State private var expandedOrderID: String?
    @State private var categoryTravel: CGFloat = 0

    private var statusMotionAllowed: Bool {
        allowsOrderMotion && !reduceMotion && !voiceOverEnabled && !switchControlEnabled && applicationActive
    }

    private var outline: RoundedRectangle {
        RoundedRectangle(cornerRadius: HomeVisualTokens.cardCorner, style: .continuous)
    }

    private var secondaryInk: Color {
        contrast == .increased ? Color.ppTextPrimary : Color.ppTextSecondary
    }

    var body: some View {
        let rows = activityRows
        VStack(alignment: .leading, spacing: 0) {
            if style == .dohaWalk {
                dohaScene
                if showsPriorityTask {
                    primaryAction
                }
            } else {
                shopWindow
            }

            if !rows.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    if plan.primary == .retry {
                        Text(verbatim: copy("home_living_saved_activity", "Saved activity"))
                            .font(HomeFont.semiBold(15))
                            .foregroundStyle(secondaryInk)
                            .accessibilityAddTraits(.isHeader)
                            .padding(.horizontal, primaryTextInset)
                            .padding(.bottom, PPSpace.sm)
                    }
                    ForEach(rows) { action in
                        discoveryRule
                        secondaryAction(action)
                            .padding(.horizontal, primaryTextInset)
                    }
                    if style == .shopWindow && rows.last == .cart {
                        discoveryRule
                    }
                }
            }
            discoveryDeck
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.ppSurfaceElevated)
        .clipShape(outline)
        .overlay {
            outline.strokeBorder(HomeVisualTokens.cardBorder(colorScheme: scheme, contrast: contrast),
                                 lineWidth: HomeVisualTokens.cardBorderWidth(contrast: contrast))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .onAppear {
            applicationActive = UIApplication.shared.applicationState == .active
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            applicationActive = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            applicationActive = false
        }
        .onChange(of: order?.id) { _ in expandedOrderID = nil }
        .onChange(of: plan.primary) { _ in expandedOrderID = nil }
        .accessibilityElement(children: .contain)
        .onChange(of: style) { _ in expandedOrderID = nil }
        .accessibilityIdentifier(style == .shopWindow ? "home.livingCompanion" : "home.hero.unifiedDualContext")
    }

    private var primaryAccentInk: Color {
        contrast == .increased ? Color.ppTextPrimary : Color.ppAccentText
    }

    private var careInk: Color {
        if contrast == .increased { return Color.ppTextPrimary }
        if reminderTiming == .datePassed { return Color.ppMenuPetsAccent }
        return scheme == .dark ? Color.ppCareAccent : Color.ppCarePrimaryAction
    }

    private var greetingLocationTitle: String {
        let trimmed = location.areaName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return HomeModelAdapter.isolated(trimmed)
        }
        switch location.presentation {
        case .loading:
            return copy("home_pulse_location_loading", "Locating…")
        case .denied, .restricted:
            return copy("home_pulse_location_denied", "Choose manually")
        case .failed:
            return copy("home_pulse_location_failed", "Location unavailable")
        case .notDetermined, .ready:
            return copy("home_pulse_choose_area", "Choose area")
        }
    }

    private var greetingLocationSymbol: String {
        switch location.presentation {
        case .loading:
            return "location.circle"
        case .denied, .restricted:
            return "location.slash.fill"
        case .failed:
            return "exclamationmark.triangle.fill"
        case .notDetermined, .ready:
            return location.isManual ? "mappin.circle.fill" : "location.fill"
        }
    }

    private var greeting: (symbol: String, title: String) {
        let hour = Calendar.current.component(.hour, from: Date())
        let symbol: String
        let titleText: String
        if (5..<12).contains(hour) {
            symbol = "sun.horizon.fill"
            if let name = greetingUserName, signedIn {
                titleText = String(format: copy("home_living_greeting_morning_name", "Good morning, %@"), name)
            } else {
                titleText = copy("home_living_greeting_morning", "Good morning")
            }
        } else if (12..<17).contains(hour) {
            symbol = "sun.max.fill"
            if let name = greetingUserName, signedIn {
                titleText = String(format: copy("home_living_greeting_afternoon_name", "Good afternoon, %@"), name)
            } else {
                titleText = copy("home_living_greeting_afternoon", "Good afternoon")
            }
        } else {
            symbol = "moon.stars.fill"
            if let name = greetingUserName, signedIn {
                titleText = String(format: copy("home_living_greeting_evening_name", "Good evening, %@"), name)
            } else {
                titleText = copy("home_living_greeting_evening", "Good evening")
            }
        }
        return (symbol, titleText)
    }

    private var gentleGreeting: some View {
        let (symbol, titleText) = greeting
        let subtitleText = signedIn
            ? copy("home_living_greeting_signed_subtitle", "Glad to have you on Pure Pets")
            : copy("home_living_greeting_guest_subtitle", "Welcome to Pure Pets")

        let identityBlock = VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: PPSpace.xs + PPSpace.xxs) {
                Text(verbatim: titleText)
                    .font(HomeFont.bold(20))
                    .foregroundStyle(Color.ppTextPrimary)
                if typeSize < .xxLarge {
                    Image(systemName: symbol)
                        .font(.system(size: 16.5, weight: .semibold))
                        .foregroundStyle(primaryAccentInk)
                        .accessibilityHidden(true)
                }
            }
            Text(verbatim: subtitleText)
                .font(HomeFont.medium(14.5))
                .foregroundStyle(secondaryInk)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)

        return headingWithLocation(identityBlock, stackOnLegacy: titleText.count > 23)
            .accessibilityIdentifier("home.hero.gentleGreeting")
    }

    private func headingWithLocation<Heading: View>(_ identityBlock: Heading, stackOnLegacy: Bool) -> some View {
        let inline = HStack(alignment: .center, spacing: PPSpace.sm) {
            identityBlock
            Spacer(minLength: 0)
            greetingLocationControl(stacked: false)
        }
        let stacked = VStack(alignment: .leading, spacing: PPSpace.sm) {
            identityBlock
            greetingLocationControl(stacked: true)
        }

        return Group {
            if typeSize >= .xxLarge {
                stacked
            } else if #available(iOS 16.0, *) {
                // Let both labels request their natural width before choosing a row.
                ViewThatFits(in: .horizontal) {
                    inline
                    stacked
                }
            } else if viewportWidth < 360 || greetingLocationTitle.count > 15 || stackOnLegacy {
                stacked
            } else {
                inline
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    private func greetingLocationControl(stacked: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 17, style: .continuous)
        let areaTitle = greetingLocationTitle
        let areaLabel = copy("home_pulse_location_label", "Area")
        let areaHint = copy("home_location_sheet_subtitle", "Choose the area used to find pets, stores and services near you.")

        return Button(action: onLocationTap) {
            HStack(spacing: PPSpace.xs + PPSpace.xxs) {
                Image(systemName: greetingLocationSymbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(primaryAccentInk)
                    .accessibilityHidden(true)
                Text(verbatim: areaTitle)
                    .font(HomeFont.bold(15.5))
                    .foregroundStyle(Color.ppTextPrimary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if stacked { Spacer(minLength: 0) }
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(secondaryInk)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, signedIn ? PPSpace.md : 0)
            .padding(.vertical, PPSpace.xs + PPSpace.xxs)
            .frame(minWidth: 88, minHeight: 34)
            .background(signedIn ? Color.ppSecondarySurface : Color.clear, in: shape)
            .overlay {
                if contrast == .increased {
                    shape.strokeBorder(Color.ppTextPrimary, lineWidth: 1.5)
                }
            }
            .frame(minHeight: HomeVisualTokens.minimumTouchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(HomeCardPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [areaLabel, areaTitle].joined(separator: ", ")))
        .accessibilityHint(Text(verbatim: areaHint))
        .accessibilityIdentifier("home.hero.greetingLocation")
    }

    private let primaryPanelInset: CGFloat = PPSpace.md
    private let primaryTextInset: CGFloat = PPSpace.lg

    private var heroWidth: CGFloat {
        max(0, viewportWidth - 2 * HomeVisualTokens.contentHorizontalMargin)
    }

    private var useSideIllustration: Bool {
        typeSize < .xxLarge && heroWidth >= 330
    }

    // MARK: - Shop Window

    @ViewBuilder private var companionHeading: some View {
        if !hasPet {
            gentleGreeting
        } else if style == .shopWindow {
            headingWithLocation(identity(), stackOnLegacy: heroWidth < 350 || (discoveryPetName?.count ?? 0) > 10)
        } else {
            identity()
        }
    }

    // Local to the original shop window. The header, discovery links and
    // alternate hero keep their normal semantic colors.
    private var warmShopPanel: Bool {
        style == .shopWindow && scheme == .dark && contrast != .increased
    }

    private var panelAccentInk: Color {
        warmShopPanel ? Color(hex: 0xFFBDD1) : primaryAccentInk
    }

    private var panelDetailInk: Color {
        warmShopPanel ? Color(hex: 0xFFDED2) : secondaryInk
    }

    private var shopWindow: some View {
        VStack(alignment: .leading, spacing: 0) {
            companionHeading
                .padding(.horizontal, primaryTextInset)
                .padding(.vertical, hasPet ? 16 : PPSpace.md)
            // The awning occupies its own row and stays put when the action
            // changes from a placeholder to an order or expands its steps.
            VStack(alignment: .leading, spacing: 0) {
                HomeShopWindowAwning()
                primaryAction
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .background {
                if contrast != .increased {
                    LinearGradient(
                        colors: scheme == .dark
                            ? [Color(hex: 0x74453E), Color(hex: 0x4F303A)]
                            : [Color(hex: 0xFAD7B9), Color(hex: 0xFFF5E5)],
                        startPoint: .topTrailing, endPoint: .bottomLeading
                    )
                }
            }
            if !signedIn && !categories.isEmpty {
                guestCategoryBrowser
            }
        }
    }

    // MARK: - Doha Walk

    private var showsPriorityTask: Bool {
        switch plan.primary {
        case .trackOrder, .care, .cart, .retry, .pets: return true
        default: return false
        }
    }

    private var dohaScene: some View {
        let compact = showsPriorityTask
        let artWidth = typeSize < .xxLarge && heroWidth >= 315 ? min(191, heroWidth * 0.422) : 0
        let travel = statusMotionAllowed ? categoryTravel : 0
        return VStack(alignment: .leading, spacing: 0) {
            dohaHeading
                .padding(.horizontal, primaryTextInset)
                .padding(.top, PPSpace.base)
            if compact {
                dohaHorizon
            } else {
                HStack(alignment: .bottom, spacing: 0) {
                    dohaStory
                        .padding(.leading, primaryTextInset)
                        .padding(.trailing, artWidth > 0 ? PPSpace.xs : primaryTextInset)
                        .padding(.bottom, 45)
                        .padding(.top, PPSpace.sm)
                    if artWidth > 0 {
                        dohaCategoryArtwork(side: artWidth)
                            .offset(x: travel * 0.32)
                            .padding(.bottom, 24)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 173, alignment: .bottom)
            }
        }
        .background {
            HomeDohaSky(motionAllowed: statusMotionAllowed, compact: compact, travel: travel)
                .opacity(contrast == .increased || typeSize.isAccessibilitySize ? 0.24 : 1)
        }
        .overlay(alignment: .bottom) {
            HomeDohaRidge().frame(height: 44)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .clipped()
        .onDisappear { categoryTravel = 0 }
        .onChange(of: statusMotionAllowed) { allowed in
            if !allowed { categoryTravel = 0 }
        }
    }

    private var dohaStory: some View {
        let action = plan.primary
        let headline = primaryHeadline(action)
        let button = Button { onSelect(action) } label: {
            VStack(alignment: .leading, spacing: PPSpace.md) {
                primaryHeadlineBlock(headline, explanation: nil, isOrder: false)
                primaryRouteLabel(cta(action), action: action)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(HomeCardPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: cta(action)))
        .accessibilityHint(Text(verbatim: headline))
        .accessibilityIdentifier("home.hero.primaryAction")
        return withDohaSupplies(button, for: action)
    }

    // Keep the former pet page's supplies shortcut wherever Stores appears.
    @ViewBuilder private func withDohaSupplies<Content: View>(
        _ content: Content, for action: HomeLivingCompanionAction
    ) -> some View {
        if style == .dohaWalk && hasPet && action == .stores {
            let supplies = Text(verbatim: copy("home_index_browse_supplies", "Browse supplies"))
            content
                .contextMenu { Button { onSelect(.shop) } label: { supplies } }
                .accessibilityAction(named: supplies) { onSelect(.shop) }
        } else {
            content
        }
    }

    @ViewBuilder private var dohaHeading: some View {
        if showsPriorityTask || categories.isEmpty {
            companionHeading
        } else if !hasPet || typeSize >= .xxLarge || heroWidth < 340 {
            VStack(alignment: .leading, spacing: PPSpace.xs) {
                companionHeading
                dohaCategoryMenu
            }
        } else {
            HStack(alignment: .center, spacing: PPSpace.sm) {
                companionHeading
                    .frame(maxWidth: .infinity, alignment: .leading)
                dohaCategoryMenu
                    .layoutPriority(1)
            }
        }
    }

    private var dohaCategoryPicker: some View {
        let title = copy("home_companion_categories", "Categories")
        let all = copy("home_companion_menu_all_categories", "All categories")
        let selection = Binding<Int>(
            get: { discoveryCategoryID ?? -1 },
            set: { id in
                if id == -1 {
                    onDohaCategory(nil)
                } else if let match = categories.first(where: { HomeModelAdapter.mainKindID($0.raw) == id }) {
                    onDohaCategory(match)
                }
            }
        )
        return Picker(title, selection: selection) {
            Text(verbatim: all).tag(-1)
            ForEach(categories) { category in
                Text(verbatim: category.title).tag(HomeModelAdapter.mainKindID(category.raw))
            }
        }
        .pickerStyle(.inline)
    }

    private var dohaCategoryMenu: some View {
        let title = copy("home_companion_categories", "Categories")
        let all = copy("home_companion_menu_all_categories", "All categories")
        return Menu {
            dohaCategoryPicker
        } label: {
            HStack(spacing: PPSpace.xs) {
                Image(systemName: "arrow.left.arrow.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(primaryAccentInk)
                    .accessibilityHidden(true)
                Text(verbatim: title)
                    .font(HomeFont.bold(14))
                    .foregroundStyle(Color.ppTextPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, PPSpace.md)
            .padding(.vertical, PPSpace.sm)
            .background(Color.ppSurfaceElevated, in: Capsule())
            .frame(minHeight: HomeVisualTokens.minimumTouchTarget)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityValue(Text(verbatim: discoveryCategoryTitle ?? all))
        .accessibilityHint(Text(verbatim: copy("home_companion_category_hint", "Changes the browsing category and keeps your selected pet.")))
        .accessibilityAdjustableAction { step in
            switch step {
            case .increment: onAdvanceCategory(1)
            case .decrement: onAdvanceCategory(-1)
            @unknown default: break
            }
        }
        .accessibilityIdentifier("home.hero.doha.categories")
    }

    /// A swipe that begins on the animal changes the browsing category only.
    private func dohaCategoryArtwork(side: CGFloat) -> some View {
        Menu {
            dohaCategoryPicker
        } label: {
            Group {
                if let art = petArt {
                    portrait(art, width: side)
                } else {
                    PPProviderSpotlightArtwork(asset: nil)
                        .frame(width: side, height: side * 0.72)
                        .accessibilityHidden(true)
                }
            }
            .frame(width: side, height: side, alignment: .bottomTrailing)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(categories.isEmpty)
        // The visible category label has the same menu and adjustable actions.
        .accessibilityHidden(true)
        .background {
            if !categories.isEmpty {
                HomeHeroPagingPan(isRTL: direction == .rightToLeft, onInteractionChanged: { active in
                    onInteractionChanged(active)
                    if !active {
                        withAnimation(statusMotionAllowed ? .spring(response: 0.36, dampingFraction: 0.82) : nil) {
                            categoryTravel = 0
                        }
                    }
                }, onTravel: { distance in
                    if statusMotionAllowed { categoryTravel = min(56, max(-56, distance)) }
                }, onAdvance: onAdvanceCategory)
            }
        }
    }

    private var dohaHorizon: some View {
        ZStack(alignment: .bottomTrailing) {
            Color.clear.frame(height: 62)
            if plan.primary == .trackOrder, let order,
               PPOrderLivingHandoffRail.companionJourney(for: order.statusKey) != nil {
                let expanded = expandedOrderID == order.id
                Button { toggleOrder(order) } label: {
                    HStack(spacing: PPSpace.xs) {
                        HomeDohaVan()
                            .offset(y: expanded && statusMotionAllowed ? -3 : 0)
                            .animation(statusMotionAllowed ? .spring(response: 0.36, dampingFraction: 0.72) : nil,
                                       value: expanded)
                        Image(systemName: expanded ? "chevron.up" : "chevron.down")
                            .font(.caption.bold())
                            .foregroundStyle(Color.ppTextPrimary)
                            .frame(width: 20, height: 20)
                            .background(Color.ppSurfaceElevated, in: Circle())
                    }
                    .frame(minHeight: HomeVisualTokens.minimumTouchTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(HomeCardPressStyle())
                // The progress rail exposes this same disclosure, including its current state.
                .accessibilityHidden(true)
                .padding(.trailing, primaryTextInset)
                .padding(.bottom, 32)
            }
        }
    }

    @Environment(\.accessibilityReduceTransparency) private var reduceGuestTransparency
    @State private var guestCategoryForward = true

    @ViewBuilder
    private var guestCategoryBrowser: some View {
        // Match the Home rail's order, with All as the first real choice.
        let choices: [HomeCategoryModel?] = [nil] + categories.map { Optional($0) }
        let current = choices.firstIndex { category in
            guard let category else { return discoveryCategoryID == nil }
            return HomeModelAdapter.mainKindID(category.raw) == discoveryCategoryID
        } ?? 0
        let all = copy("home_companion_menu_all_categories", "All categories")
        let selection = Binding<Int>(
            get: { current },
            set: { index in
                guard choices.indices.contains(index), index != current else { return }
                if guestDiscovery == nil { guestCategoryForward = index > current }
                onGuestCategory(choices[index])
            }
        )
        let picker = Picker(copy("MainCategories", "Main categories"), selection: selection) {
            ForEach(choices.indices, id: \.self) { index in
                Text(verbatim: choices[index]?.title ?? all).tag(index)
            }
        }
        .pickerStyle(.inline)

        if let guestDiscovery {
            unifiedGuestBrowser(title: guestDiscovery.title, rail: guestDiscovery.rail,
                                picker: picker, selectedTitle: choices[current]?.title ?? all)
        } else {
            standaloneGuestBrowser(choices: choices, current: current, all: all, picker: picker)
        }
    }

    // The menu filters Home in place. Category names open the listing
    // for that animal. The scroll view owns horizontal gestures exclusively.
    private func unifiedGuestBrowser<Items: View>(
        title: String, rail: HomeCategoryRail, picker: Items, selectedTitle: String
    ) -> some View {
        let heading = Text(verbatim: title)
            .font(HomeFont.medium(15))
            .foregroundStyle(secondaryInk)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
        let filterTitle = copy("home_guest_filter_home", "Filter Home")
        let filter = Menu { picker } label: {
            HStack(spacing: PPSpace.xs) {
                Text(verbatim: filterTitle)
                    .font(HomeFont.semiBold(15))
                    .fixedSize(horizontal: false, vertical: true)
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(primaryAccentInk)
            .frame(minWidth: HomeVisualTokens.minimumTouchTarget,
                   minHeight: HomeVisualTokens.minimumTouchTarget)
            .contentShape(Rectangle())
        }
        .tint(primaryAccentInk)
        .accessibilityLabel(Text(verbatim: filterTitle))
        .accessibilityValue(Text(verbatim: selectedTitle))
        .accessibilityHint(Text(verbatim: copy("home_guest_filter_hint", "Changes the animal without leaving Home.")))
        .accessibilityIdentifier("home.hero.guest.categories")

        return VStack(alignment: .leading, spacing: 0) {
            Group {
                if typeSize >= .xxLarge || heroWidth < 300 {
                    VStack(alignment: .leading, spacing: 0) {
                        heading
                        filter
                    }
                    .padding(.top, PPSpace.sm)
                } else {
                    HStack(spacing: PPSpace.sm) {
                        heading
                        Spacer(minLength: 0)
                        filter
                    }
                }
            }
            .padding(.horizontal, primaryTextInset)

            rail
                .environment(\.homeShelfViewportWidth, heroWidth)
                .padding(.bottom, PPSpace.xs)
        }
        .accessibilityElement(children: .contain)
        .id("home-row-section-\(PPHomeSectionRegistry.mainKinds)")
    }

    // Configurations without an adjacent MainKinds row retain their stepper.
    private func standaloneGuestBrowser<Items: View>(
        choices: [HomeCategoryModel?], current: Int, all: String, picker: Items
    ) -> some View {
        let previous = choices[(current + choices.count - 1) % choices.count]
        let next = choices[(current + 1) % choices.count]
        let selected = choices[current]
        let indicator = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return HStack(spacing: 0) {
            if plan.primary == .shop {
                guestCategoryArrow(previous, previous: true, all: all)
            }
            Menu { picker } label: {
                HStack(spacing: PPSpace.xs + PPSpace.xxs) {
                    Image(systemName: "house.fill")
                        .font(.system(size: 13, weight: .medium))
                        .accessibilityHidden(true)
                    guestCategoryContent(selected) {
                        Text(verbatim: selected?.title ?? all)
                            .font(HomeFont.bold(18))
                            .multilineTextAlignment(.center)
                            .lineLimit(typeSize >= .xxLarge ? nil : 1)
                            .minimumScaleFactor(0.78)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.semibold))
                        .accessibilityHidden(true)
                }
                .foregroundStyle(primaryAccentInk)
                .padding(.horizontal, PPSpace.sm)
                .padding(.vertical, PPSpace.xs)
                .frame(maxWidth: typeSize >= .xxLarge ? .infinity : 220,
                       minHeight: HomeVisualTokens.compactIconContainerSize)
                .background(Color.homeBrand.opacity(scheme == .dark ? 0.14 : 0.09), in: indicator)
                .frame(maxWidth: .infinity, minHeight: 51)
                .contentShape(Rectangle())
            }
            .tint(primaryAccentInk)
            .accessibilityLabel(Text(verbatim: [
                copy("a11y_tab_home", "Home"), copy("MainCategories", "Main categories")
            ].joined(separator: ", ")))
            .accessibilityValue(Text(verbatim: selected?.title ?? all))
            .accessibilityIdentifier("home.hero.guest.categories")
            if plan.primary == .shop {
                guestCategoryArrow(next, previous: false, all: all)
            }
        }
        .padding(.horizontal, PPSpace.md)
        .simultaneousGesture(
            DragGesture(minimumDistance: 20).onEnded { drag in
                let dx = drag.translation.width
                guard plan.primary == .shop, abs(dx) >= 32,
                      abs(dx) > 1.5 * abs(drag.translation.height) else { return }
                let forward = direction == .rightToLeft ? dx > 0 : dx < 0
                guestCategoryForward = forward
                onGuestCategory(forward ? next : previous)
            }
        )
    }

    // Animate the changing content only. The tap targets, menu and dividers stay fixed.
    private func guestCategoryContent<Content: View>(
        _ category: HomeCategoryModel?, @ViewBuilder content: () -> Content
    ) -> some View {
        ZStack {
            content()
                .id(category?.id)
                .transition(guestCategoryTransition)
        }
        .clipped()
        .animation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.92),
                   value: discoveryCategoryID)
    }

    private var guestCategoryTransition: AnyTransition {
        if reduceMotion { return .identity }
        let entry: Edge = guestCategoryForward ? .trailing : .leading
        if #available(iOS 16.0, *) { return .push(from: entry) }
        return .asymmetric(
            insertion: .move(edge: entry).combined(with: .opacity),
            removal: .move(edge: guestCategoryForward ? .leading : .trailing).combined(with: .opacity)
        )
    }

    private func guestCategoryArrow(_ category: HomeCategoryModel?, previous: Bool, all: String) -> some View {
        let action = previous ? copy("Previous", "Previous") : copy("Next", "Next")
        let compact = typeSize >= .xxLarge || heroWidth < 330
        let size: CGFloat = compact ? PPSpace.xxl : PPSpace.xxxl
        let gap = compact ? PPSpace.xs : PPSpace.md
        let chevron = Image(systemName: previous ? "chevron.backward" : "chevron.forward")
            .font(.system(size: 12, weight: .semibold))
            .frame(width: 14)
        // Leave room for the localized “All categories” label on smaller phones.
        let centerWidth = max(150, heroWidth * 0.36)
        // Keep the glass halo clear of the center button, even in compact layouts.
        let minimumSide = size + gap + 14 + PPSpace.sm
        let sideWidth = compact ? minimumSide : max(minimumSide, (heroWidth - centerWidth) / 2 - PPSpace.md)
        return Button {
            guestCategoryForward = !previous
            onGuestCategory(category)
        } label: {
            HStack(spacing: gap) {
                if previous { chevron }
                guestCategoryBubble(category, previous: previous, size: size)
                if !previous { chevron }
            }
            .foregroundStyle(primaryAccentInk)
            .frame(width: sideWidth, height: 51, alignment: previous ? .leading : .trailing)
            .contentShape(Rectangle())
        }
        .buttonStyle(HomeCardPressStyle())
        .accessibilityLabel(Text(verbatim: action + ", " + (category?.title ?? all)))
        .accessibilityIdentifier(previous ? "home.hero.guest.previous" : "home.hero.guest.next")
    }

    // Keep the glass rim still while portraits slide beneath it.
    private func guestCategoryBubble(_ category: HomeCategoryModel?, previous: Bool, size: CGFloat) -> some View {
        let highContrast = contrast == .increased
        let glow = reduceGuestTransparency || highContrast ? 0.0 : (scheme == .dark ? 0.15 : 0.11)
        let portraitSize = size - PPSpace.xs
        return guestCategoryContent(category) {
            guestCategoryPortrait(category, previous: previous)
                .frame(width: portraitSize, height: portraitSize)
        }
        .opacity(highContrast ? 1 : 0.84)
        .frame(width: size, height: size)
        .clipShape(Circle())
        .background {
            guestCategoryGlass
                .shadow(color: Color.homeBrand.opacity(glow), radius: PPSpace.xs, y: 1)
        }
        .overlay {
            Circle().strokeBorder(primaryAccentInk.opacity(highContrast ? 0.72 : 0.10),
                                  lineWidth: highContrast ? 1.5 : 0.75)
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var guestCategoryGlass: some View {
        let tint = Color.homeBrand.opacity(scheme == .dark ? 0.10 : 0.045)
        if reduceGuestTransparency || contrast == .increased {
            Circle().fill(Color.ppSecondarySurface)
        } else {
#if compiler(>=6.2)
            if #available(iOS 26.0, *) {
                Circle().fill(Color.clear)
                    .glassEffect(.regular.tint(tint), in: Circle())
            } else {
                guestCategoryGlassFallback
            }
#else
            guestCategoryGlassFallback
#endif
        }
    }

    private var guestCategoryGlassFallback: some View {
        Circle().fill(.ultraThinMaterial)
            .overlay {
                Circle().fill(LinearGradient(
                    colors: [.white.opacity(0.32), Color.homeBrand.opacity(0.03), Color.homeBrand.opacity(0.10)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ))
            }
    }

    @ViewBuilder
    private func guestCategoryPortrait(_ category: HomeCategoryModel?, previous: Bool) -> some View {
        let portraitID = category.map { HomeModelAdapter.mainKindID($0.raw) }
            ?? HomeHeroPetArt.allCategoriesPortrait.rawValue
        if let art = HomeHeroPetArt(rawValue: portraitID) {
            // Reuse the hero's cached or bundled art without fetching adjacent categories.
            HomeHeroPortrait(art: art, canRefresh: false)
                .scaleEffect(x: previous == (direction == .leftToRight) ? 1 : -1, y: 1)
        } else if let image = category?.localImage {
            Image(uiImage: image).resizable().scaledToFit()
        } else {
            Image(systemName: HomeCategoryModel.indicatorSymbol(for: category))
                .font(.system(size: 23, weight: .medium))
        }
    }

    private func portrait(_ art: HomeHeroPetArt, width: CGFloat) -> some View {
        let imageWidth = art == .cat ? width * 1.15 : width
        return HomeHeroPortrait(art: art, canRefresh: portraitOnline && scenePhase != .background)
            .id(art)
            .frame(width: imageWidth, height: art == .cat ? imageWidth * 0.75 : width, alignment: .bottom)
            .scaleEffect(x: direction == .rightToLeft ? 1 : -1, y: 1)
            .frame(width: width)
            .clipped()
            .offset(y: 5)
            .padding(.trailing, art.trailingInset)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var petArt: HomeHeroPetArt? {
        if let discoveryCategoryID { return HomeHeroPetArt(rawValue: discoveryCategoryID) }
        return style == .dohaWalk || !signedIn ? .allCategoriesPortrait : nil
    }

    private func allCategoriesShopArtwork(side: CGFloat) -> some View {
        // Stagger the two portraits so the cat's ears clear the dog's eyes.
        func pet(_ art: HomeHeroPetArt, width: CGFloat) -> some View {
            Image(decorative: art.fallbackAsset)
                .resizable()
                .scaledToFit()
                .frame(width: width)
                .scaleEffect(x: direction == .rightToLeft ? 1 : -1, y: 1)
        }

        return pet(.dog, width: side * 0.94)
            .frame(width: side, height: side, alignment: .bottomLeading)
            .overlay(alignment: .bottomTrailing) {
                pet(.cat, width: side * 0.72)
                    .padding(.trailing, -PPSpace.xs)
            }
            .offset(y: PPSpace.xs)
            .clipped()
    }

    @ViewBuilder
    private var primaryAction: some View {
        let action = plan.primary
        if action == .trackOrder, let order {
            orderPanel(order)
        } else {
            let headline = primaryHeadline(action)
            let explanation = primaryDetail(action)
            let actionTitle = cta(action)
            Button { onSelect(action) } label: {
                Group {
                    if action == .care || action == .cart {
                        carePanel(action, title: headline, detail: explanation, actionTitle: actionTitle)
                    } else {
                        taskPanel(action, title: headline, detail: explanation, actionTitle: actionTitle)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(HomeCardPressStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isHeader)
            .accessibilityLabel(Text(verbatim: actionTitle))
            .accessibilityValue(Text(verbatim: [headline, explanation].compactMap { $0 }
                .filter { !$0.isEmpty && $0 != actionTitle }.joined(separator: "\n")))
            .accessibilityIdentifier("home.hero.primaryAction")
        }
    }

    private typealias Journey = PPOrderLivingHandoffRail.CompanionJourney

    private func orderPanel(_ order: HomeOrderModel) -> some View {
        let journey = PPOrderLivingHandoffRail.companionJourney(for: order.statusKey)
        let headline = order.statusTitle.isEmpty ? primaryHeadline(.trackOrder) : order.statusTitle
        let actionTitle = cta(.trackOrder)
        let reference = order.reference.isEmpty ? copy("home_living_your_order", "Your order")
            : HomeModelAdapter.isolated(order.reference)
        let wide = useSideIllustration && journey != nil && heroWidth > 540
        let heading = VStack(alignment: .leading, spacing: PPSpace.xs) {
            HStack(alignment: .firstTextBaseline, spacing: PPSpace.sm) {
                Image(systemName: "shippingbox")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(panelAccentInk)
                    .accessibilityHidden(true)
                Text(verbatim: reference)
                    .font(HomeFont.medium(15))
                    .foregroundStyle(panelDetailInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            primaryHeadlineBlock(headline, explanation: order.includesReview ? nil : order.statusHint, isOrder: true)
            if order.includesReview { reviewSummary(order.statusHint) }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture { onSelect(.trackOrder) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityAction { onSelect(.trackOrder) }

        return VStack(alignment: .leading, spacing: PPSpace.md) {
            if let journey, wide {
                HStack(alignment: .center, spacing: 14) {
                    heading
                    orderFooter(order, journey: journey, dial: true)
                        .frame(width: 108)
                }
            } else {
                HStack(spacing: PPSpace.md) {
                    heading
                    if style == .shopWindow && useSideIllustration {
                        Image(systemName: "shippingbox.fill")
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(
                                Color(hex: scheme == .dark ? 0xFFC594 : 0xB15B36),
                                Color(hex: scheme == .dark ? 0xFFE2BD : 0xE59959)
                            )
                            .font(.system(size: 48, weight: .medium))
                            .rotationEffect(.degrees(direction == .rightToLeft ? -9 : 9))
                            .accessibilityHidden(true)
                    }
                }
                if let journey { orderFooter(order, journey: journey, dial: false) }
            }
            if let journey, expandedOrderID == order.id {
                orderSteps(journey)
                    .transition(.opacity)
            }
            Button { onSelect(.trackOrder) } label: {
                primaryRouteLabel(actionTitle, action: .trackOrder, fullWidth: true)
            }
            .buttonStyle(HomeCardPressStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: actionTitle))
            .accessibilityValue(Text(verbatim: reference))
            .accessibilityIdentifier("home.hero.primaryAction")
        }
        .padding(.horizontal, primaryTextInset)
        .padding(.vertical, 18)
    }

    /// PPOrder supplies the already formatted, localized review. Keep every
    /// captured/original amount and every refund line, including a zero total.
    private func reviewSummary(_ summary: String) -> some View {
        let parts = summary.components(separatedBy: " · ").filter { !$0.isEmpty }
        let revised = copy("order_review_revised", "Revised total")
        let rows = parts.filter { $0.hasPrefix(revised) } + parts.filter { !$0.hasPrefix(revised) }
        return VStack(alignment: .leading, spacing: PPSpace.xxs) {
            ForEach(rows.indices, id: \.self) { index in
                let row = rows[index]
                if row.hasPrefix(revised + "  ") {
                    let amount = String(row.dropFirst(revised.count + 2))
                    (Text(verbatim: revised + "  ").font(HomeFont.medium(15)).foregroundColor(panelDetailInk)
                        + Text(verbatim: HomeModelAdapter.isolated(amount)).font(HomeFont.bold(17)).foregroundColor(.ppTextPrimary))
                } else {
                    Text(verbatim: row)
                        .font(HomeFont.medium(15))
                        .foregroundStyle(panelDetailInk)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func toggleOrder(_ order: HomeOrderModel) {
        withAnimation(statusMotionAllowed ? .easeInOut(duration: 0.2) : nil) {
            expandedOrderID = expandedOrderID == order.id ? nil : order.id
        }
    }

    private func expansionTitle(_ expanded: Bool) -> String {
        expanded ? copy("order_tracking_toggle_expanded", "Expanded")
            : copy("order_tracking_toggle_collapsed", "Collapsed")
    }

    private func orderFooter(_ order: HomeOrderModel, journey: Journey, dial: Bool) -> some View {
        let normalizedStatus = journey.steps[journey.current].key
        let isRunningOrder = normalizedStatus != "delivered" && normalizedStatus != "completed"
        let (railAccent, railForeground) = orderRailColors(for: order, isRunningOrder: isRunningOrder)
        let state = expansionTitle(expandedOrderID == order.id)
        return Button { toggleOrder(order) } label: {
            VStack(spacing: PPSpace.sm) {
                if dial {
                    HomeCompanionOrderDial(journey: journey, accent: railAccent,
                        allowsMotion: isRunningOrder && statusMotionAllowed)
                        .id(order.id)
                } else {
                    PPOrderLivingHandoffRail(
                        statusKey: order.statusKey,
                        statusTitle: order.statusTitle,
                        statusHint: order.statusHint,
                        fallbackStatusSymbol: order.symbol,
                        accent: railAccent,
                        isRightToLeft: direction == .rightToLeft,
                        presentation: .companion,
                        companionForeground: railForeground,
                        showsFooter: false,
                        animatesContinuously: statusMotionAllowed
                    )
                    .id(order.id)
                    .frame(minWidth: 106, maxWidth: .infinity)
                }
                HStack(spacing: PPSpace.xs) {
                    Text(verbatim: journey.stage)
                        .font(HomeFont.semiBold(15))
                        .fixedSize(horizontal: false, vertical: true)
                    Image(systemName: expandedOrderID == order.id ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(isRunningOrder ? panelAccentInk : panelDetailInk)
            }
            .frame(maxWidth: .infinity, minHeight: HomeVisualTokens.minimumTouchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(HomeCardPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: copy("home_living_order_progress", "Order progress")))
        .accessibilityValue(Text(verbatim: [journey.stage, state].joined(separator: ", ")))
        .accessibilityIdentifier("home.hero.orderProgress")
    }

    // Keep the compact rail and the wide dial in sync. Terminal markers
    // continue to use the order's own status color.
    private func orderRailColors(for order: HomeOrderModel, isRunningOrder: Bool) -> (Color, Color) {
        if warmShopPanel && isRunningOrder {
            let rose = Color(hex: 0xFF9EB8)
            return (rose, rose)
        }
        let railAccent: Color = isRunningOrder
            ? .ppPrimary
            : Color(uiColor: PPOrderStatusAccentColorForKey(order.statusKey))
        let railForeground: Color = isRunningOrder ? .ppPrimary : secondaryInk
        return (railAccent, railForeground)
    }

    private func orderSteps(_ journey: Journey) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(journey.steps.indices, id: \.self) { index in
                let step = journey.steps[index]
                let current = index == journey.current
                let title = copy(step.titleKey, step.fallbackTitle)
                HStack(spacing: PPSpace.md) {
                    ZStack {
                        VStack(spacing: 0) {
                            Rectangle().fill(index == 0 ? Color.clear :
                                (index <= journey.current ? panelAccentInk : Color.ppSurfaceBorder))
                            Rectangle().fill(index == journey.steps.count - 1 ? Color.clear :
                                (index < journey.current ? panelAccentInk : Color.ppSurfaceBorder))
                        }
                        .frame(width: 1.5)
                        Image(systemName: current ? "circle.inset.filled" : (index < journey.current ? "checkmark.circle.fill" : "circle"))
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(index <= journey.current ? panelAccentInk : secondaryInk)
                            .background(Color.ppSecondarySurface, in: Circle())
                    }
                    .frame(width: 18)
                    .accessibilityHidden(true)
                    Text(verbatim: title)
                        .font(current ? HomeFont.bold(17) : HomeFont.medium(16))
                        .foregroundStyle(current ? Color.ppTextPrimary : secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.vertical, PPSpace.xs)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: title))
                .accessibilityAddTraits(current ? .isSelected : [])
            }
        }
        .padding(PPSpace.md)
        .background(Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityIdentifier("home.hero.orderSteps")
    }

    private var reminderParts: (name: String, time: String?)? {
        guard let reminderDetail, !reminderDetail.isEmpty else { return nil }
        guard let separator = reminderDetail.range(of: " · ", options: .backwards) else {
            return (reminderDetail, nil)
        }
        return (String(reminderDetail[..<separator.lowerBound]), String(reminderDetail[separator.upperBound...]))
    }

    private func carePanel(
        _ action: HomeLivingCompanionAction, title: String, detail: String?, actionTitle: String
    ) -> some View {
        let care = action == .care
        let tint = care ? careInk : primaryAccentInk
        // Keep the semantic surface tint subtle and brighten just the ink.
        let ink: Color = {
            guard warmShopPanel else { return tint }
            guard care else { return panelAccentInk }
            return reminderTiming == .datePassed ? Color(hex: 0xFFC594) : Color(hex: 0xA7E2E0)
        }()
        let name = care ? (reminderParts?.name ?? detail ?? title) : title
        let timing = care ? reminderParts?.time : detail
        let icon = care ? (reminderTiming == .datePassed ? "clock" : "calendar") : "cart"
        return HStack(spacing: PPSpace.base) {
            VStack(alignment: .leading, spacing: PPSpace.xs) {
                Text(verbatim: care ? title : copy("Cart", "Cart"))
                    .font(HomeFont.semiBold(17))
                    .foregroundStyle(ink)
                Text(verbatim: name)
                    .font(HomeFont.bold(25))
                    .foregroundStyle(Color.ppTextPrimary)
                if let timing, !timing.isEmpty {
                    Text(verbatim: timing)
                        .font(HomeFont.medium(18))
                        .foregroundStyle(panelDetailInk)
                }
                primaryRouteLabel(actionTitle, action: action)
                    .padding(.top, PPSpace.md)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if useSideIllustration {
                Image(systemName: icon)
                    .font(.system(size: 37, weight: .regular))
                    .foregroundStyle(ink)
                    .frame(width: 92, height: 92)
                    .background(tint.opacity(scheme == .dark ? 0.18 : 0.08), in: Circle())
                    .accessibilityHidden(true)
            }
        }
        .padding(primaryTextInset)
    }

    private func taskPanel(
        _ action: HomeLivingCompanionAction, title: String, detail: String?, actionTitle: String
    ) -> some View {
        let shopping = action == .stores || action == .shop
        let showsPassport = action == .pets && signedIn && !hasPet
        let roomForArt = typeSize < .xxLarge && heroWidth >= 315 && (shopping || showsPassport)
        let width: CGFloat = roomForArt ? min(176, heroWidth * 0.43) : 0
        return VStack(alignment: .leading, spacing: PPSpace.base) {
            primaryHeadlineBlock(title, explanation: detail, isOrder: false)
            primaryRouteLabel(actionTitle, action: action, fullWidth: !roomForArt)
        }
        .padding(.leading, primaryTextInset)
        .padding(.trailing, roomForArt ? width + PPSpace.sm : primaryTextInset)
        .padding(.vertical, primaryTextInset)
        .frame(maxWidth: .infinity, minHeight: roomForArt ? max(157, width) : 128, alignment: .leading)
        .overlay(alignment: .bottomTrailing) {
            if roomForArt {
                ZStack(alignment: .bottomTrailing) {
                    if style == .shopWindow {
                        HomeShopWindowArch(motionAllowed: statusMotionAllowed)
                            .frame(width: width, height: width)
                    }
                    if showsPassport {
                        Image(decorative: "HomeCompanionPassport")
                            .resizable()
                            .scaledToFit()
                            .frame(width: width * 0.82)
                            .padding(.trailing, width * 0.09)
                            .padding(.bottom, PPSpace.md)
                    } else if let art = petArt {
                        portrait(art, width: width)
                    } else if style == .shopWindow && discoveryCategoryID == nil {
                        allCategoriesShopArtwork(side: width)
                    } else {
                        PPProviderSpotlightArtwork(asset: nil)
                            .frame(width: width, height: width * 0.72)
                    }
                }
                .id(discoveryCategoryID)
                .transition(statusMotionAllowed ? .opacity : .identity)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .animation(statusMotionAllowed ? .easeOut(duration: 0.22) : nil, value: discoveryCategoryID)
        .clipped()
    }

    private func primaryRouteLabel(
        _ label: String, action: HomeLivingCompanionAction, fullWidth: Bool = false
    ) -> some View {
        HStack(spacing: PPSpace.sm) {
            if action == .retry || action == .pets {
                Image(systemName: primaryRouteSymbol(action))
                    .font(.subheadline.weight(.semibold))
                    .accessibilityHidden(true)
            }
            Text(verbatim: label)
                .font(HomeFont.bold(16.5))
                .fixedSize(horizontal: false, vertical: true)
            if action != .retry && action != .pets {
                Image(systemName: "arrow.forward")
                    .font(.body.weight(.semibold))
                    .accessibilityHidden(true)
            }
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, PPSpace.base)
        .padding(.vertical, PPSpace.sm)
        .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: 46)
        .background(Color.ppPrimary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            if warmShopPanel {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(panelAccentInk, lineWidth: 1)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }

    private func primaryRouteSymbol(_ action: HomeLivingCompanionAction) -> String {
        switch action {
        case .retry: return "arrow.clockwise"
        case .pets: return "plus"
        default: return symbol(action)
        }
    }

    // The store exposes a name only for a valid, explicitly matching pet
    // category. Never infer suitability, health needs or a personalized offer.
    private func primaryHeadline(_ action: HomeLivingCompanionAction) -> String {
        if action == .stores, let shopHeadline { return shopHeadline }
        if action == .stores, let name = discoveryPetName {
            return String(format: copy("home_living_pet_discovery_title", "Explore for %@"), name)
        }
        if action == .care, let name = reminderPetName {
            let format = reminderTiming == .datePassed
                ? copy("home_living_pet_care_passed", "Past reminder for %@")
                : copy("home_living_pet_care_upcoming", "Upcoming care for %@")
            return String(format: format, name)
        }
        return title(action)
    }

    private func primaryHeadlineBlock(_ headline: String, explanation: String?, isOrder: Bool) -> some View {
        VStack(alignment: .leading, spacing: PPSpace.xxs) {
            Text(verbatim: headline)
                .font(HomeFont.bold(isOrder ? 25 : 23))
                .foregroundStyle(Color.ppTextPrimary)
                .modifier(HomePassportStatusTransition(
                    value: headline, enabled: statusMotionAllowed && isOrder,
                    keepMounted: style == .shopWindow && isOrder
                ))
            if let explanation, !explanation.isEmpty {
                Text(verbatim: explanation)
                    .font(HomeFont.medium(16))
                    .foregroundStyle(panelDetailInk)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func primaryDetail(_ action: HomeLivingCompanionAction) -> String? {
        switch action {
        case .stores:
            if shopHeadline != nil { return nil }
            if discoveryPetName != nil, let category = discoveryCategoryTitle, !category.isEmpty {
                return String(format: copy("home_living_pet_discovery_detail", "Discover stores for %@"), HomeModelAdapter.isolated(category))
            }
            return detail(action)
        case .retry, .care, .cart, .pets: return detail(action)
        case .shop: return nil // The action identifies the selected category.
        default: return nil
        }
    }

    private var activityRows: [HomeLivingCompanionAction] {
        var rows = plan.activity.filter { $0 != .care }
        if signedIn && hasPet && reminderDetail != nil && plan.primary != .care {
            rows.insert(.care, at: 0)
        }
        return rows
    }

    private func secondaryAction(_ action: HomeLivingCompanionAction) -> some View {
        let headline = title(action)
        let information = detail(action)
        let care = action == .care
        let name = care ? (reminderParts?.name ?? headline) : (action == .cart ? copy("Cart", "Cart") : headline)
        let value = care ? reminderParts?.time : information
        let tint = primaryAccentInk
        let label = Text(verbatim: name)
            .font(HomeFont.semiBold(16))
            .foregroundStyle(Color.ppTextPrimary)
            .fixedSize(horizontal: false, vertical: true)
        let metadata = Text(verbatim: value ?? "")
            .font(HomeFont.medium(15))
            .foregroundStyle(tint)
            .fixedSize(horizontal: false, vertical: true)
        return Button { onSelect(action) } label: {
            HStack(alignment: .center, spacing: PPSpace.sm) {
                Image(systemName: care && reminderTiming == .datePassed ? "clock" : symbol(action))
                    .font(.body.weight(.medium))
                    .foregroundStyle(tint)
                    .frame(width: 20)
                    .accessibilityHidden(true)
                if typeSize >= .xxLarge || heroWidth < 310 {
                    VStack(alignment: .leading, spacing: PPSpace.xxs) {
                        label
                        if value != nil { metadata }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    label.frame(maxWidth: .infinity, alignment: .leading)
                    if value != nil { metadata }
                }
                Image(systemName: "chevron.forward")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(secondaryInk)
                    .accessibilityHidden(true)
            }
            .multilineTextAlignment(.leading)
            .padding(.vertical, PPSpace.sm)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(HomeCardPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: headline))
        .accessibilityValue(Text(verbatim: information))
        .accessibilityIdentifier("home.livingCompanion.activity.\(action.rawValue)")
    }

    // MARK: - Discovery deck
    private var discoveryDeck: some View {
        VStack(alignment: .leading, spacing: PPSpace.xs) {
            if signedIn && (showsSeparateScope || showsPriorityTask) {
                scopeLine()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // Both scope labels already inset their content by PPSpace.sm.
                    .padding(.horizontal, style == .dohaWalk ? primaryTextInset - PPSpace.sm : PPSpace.base)
                    .padding(.top, style == .dohaWalk && showsPriorityTask ? 0 : PPSpace.sm)
            }
            if style == .dohaWalk && !hasPet && plan.primary != .pets {
                // Keep the original profile creation route, including its guest auth handoff.
                identity()
                    .padding(.horizontal, primaryTextInset)
                    .padding(.vertical, PPSpace.sm)
            }
            discoveryActions
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.livingCompanion.discoveryDeck")
    }

    private var visibleDiscovery: [HomeLivingCompanionAction] {
        if style == .dohaWalk {
            return plan.discovery.filter { $0 != .pets }
        }
        if signedIn && !hasPet && order != nil {
            return plan.discovery.filter { $0 != .pets }
        }
        return plan.discovery
    }

    @ViewBuilder private var discoveryActions: some View {
        let actions = visibleDiscovery
        let hasCompanionPass = actions.first == .pets
        let destinations = actions.filter { $0 != .pets }
        let supported = destinations.isEmpty
            || destinations == [.stores, .services, .careDirectory]
            || destinations == [.services, .careDirectory]

        // Preserve source order for any future plans that cannot fit this layout.
        if !supported || (actions.contains(.pets) && !hasCompanionPass) {
            VStack(spacing: PPSpace.sm) {
                ForEach(actions) { action in
                    discoveryLink(action, featured: action == .pets)
                }
            }
            .padding(.horizontal, PPSpace.base)
            .padding(.bottom, PPSpace.sm)
        } else {
            VStack(spacing: PPSpace.sm) {
                if hasCompanionPass {
                    discoveryLink(.pets, featured: true)
                        .padding(.horizontal, PPSpace.base)
                        .padding(.bottom, destinations.isEmpty ? PPSpace.sm : 0)
                }
                if !destinations.isEmpty {
                    discoveryQuickActionRail(destinations)
                }
            }
        }
    }

    private var discoveryRule: some View {
        Divider()
            .overlay(contrast == .increased ? Color.ppTextSecondary : Color.ppSeparator)
            .padding(.horizontal, primaryTextInset)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func discoveryQuickActionRail(_ actions: [HomeLivingCompanionAction]) -> some View {
        let width = viewportWidth - 2 * (HomeVisualTokens.contentHorizontalMargin + primaryPanelInset)
        let expanded = typeSize >= .xxLarge || width < 250
        return VStack(spacing: 0) {
            discoveryRule
            if expanded {
                ForEach(actions) { action in
                    if action != actions.first { discoveryRule }
                    discoveryRailLink(action, expanded: true)
                        .padding(.horizontal, primaryPanelInset)
                }
            } else {
                HStack(spacing: 0) {
                    ForEach(actions) { action in
                        if action != actions.first {
                            Divider()
                                .overlay(contrast == .increased ? Color.ppTextSecondary : Color.ppSeparator)
                                .frame(height: 34)
                                .accessibilityHidden(true)
                        }
                        discoveryRailLink(action, expanded: false)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(PPSpace.xs)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.livingCompanion.quickActionRail")
    }

    private func discoveryRailLink(_ action: HomeLivingCompanionAction, expanded: Bool) -> some View {
        let pair = visibleDiscovery.filter { $0 != .pets }.count == 2
        let iconSize: CGFloat = expanded || pair ? 28 : 23
        let glyph = Image(decorative: quickActionGlyph(action))
            .renderingMode(contrast == .increased ? .template : .original)
            .resizable()
            .scaledToFit()
            .frame(width: iconSize, height: iconSize)
            .foregroundStyle(Color.ppTextPrimary)
            .accessibilityHidden(true)
        let name = Text(verbatim: destinationName(action))
            .font(HomeFont.bold(pair ? 16 : 15))
            .foregroundStyle(Color.ppTextPrimary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        let button = Button { onSelect(action) } label: {
            Group {
                if expanded {
                    HStack(spacing: PPSpace.md) {
                        glyph
                        destinationText(action, featured: false, expanded: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        quickActionArrow(size: 14, color: secondaryInk)
                    }
                    .padding(.horizontal, PPSpace.sm)
                } else if !pair && (heroWidth < 360 || typeSize >= .xLarge) {
                    VStack(spacing: PPSpace.xs) {
                        glyph
                        name
                    }
                } else {
                    HStack(spacing: pair ? PPSpace.sm : PPSpace.xs) {
                        glyph
                        name
                        if pair { quickActionArrow(size: 10, color: secondaryInk) }
                    }
                }
            }
            .padding(.vertical, expanded ? PPSpace.md : PPSpace.sm)
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 60)
            .contentShape(Rectangle())
        }
        .buttonStyle(HomeQuickActionPressStyle(placement: expanded ? .row : .link))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: cta(action)))
        .accessibilityHint(Text(verbatim: detail(action)))
        .accessibilityIdentifier("home.livingCompanion.explore.\(action.rawValue)")
        return withDohaSupplies(button, for: action)
    }

    private func quickActionArrow(size: CGFloat, color: Color) -> some View {
        Image(systemName: "chevron.forward")
            .font(.system(size: size, weight: .bold))
            .foregroundStyle(color)
            .accessibilityHidden(true)
    }

    private func quickActionGlyph(_ action: HomeLivingCompanionAction) -> String {
        let line = contrast == .increased
        switch action {
        case .services: return line ? "homeQuickServicesLine" : "homeQuickServices"
        case .careDirectory: return line ? "homeQuickCareLine" : "homeQuickCare"
        default: return line ? "homeQuickStoresLine" : "homeQuickStores"
        }
    }

    private func destinationText(
        _ action: HomeLivingCompanionAction, featured: Bool, expanded: Bool = false
    ) -> some View {
        let titleFont = featured ? HomeFont.bold(20) : HomeFont.semiBold(16)
        return VStack(alignment: .leading, spacing: PPSpace.xxs) {
            Text(verbatim: destinationName(action))
                .font(expanded ? HomeFont.bold(18) : titleFont)
                .foregroundStyle(Color.ppTextPrimary)
            Text(verbatim: detail(action))
                .font(expanded ? HomeFont.medium(15) : HomeFont.footnote())
                .foregroundStyle(secondaryInk)
        }
        .fixedSize(horizontal: false, vertical: true)
        .multilineTextAlignment(.leading)
    }

    private func discoveryLink(_ action: HomeLivingCompanionAction, featured: Bool) -> some View {
        Button { onSelect(action) } label: {
            destinationText(action, featured: featured)
        }
        .buttonStyle(HomeCompanionDestinationPressStyle(symbol: symbol(action), featured: featured, accent: destinationAccent(action)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: cta(action)))
        .accessibilityHint(Text(verbatim: detail(action)))
        .accessibilityIdentifier("home.livingCompanion.explore.\(action.rawValue)")
    }

    private func destinationAccent(_ action: HomeLivingCompanionAction) -> Color {
        switch action {
        case .services: return scheme == .dark ? .ppCareAccent : .ppCarePrimaryAction
        case .careDirectory: return .ppMenuPetsAccent
        default: return .ppAccentText
        }
    }

    private func destinationName(_ action: HomeLivingCompanionAction) -> String {
        switch action {
        case .stores: return copy("home_living_destination_stores", "Stores")
        case .services: return copy("home_living_destination_services", "Services")
        case .careDirectory: return copy("home_living_destination_care", "Care")
        default: return cta(action)
        }
    }

    private func copy(_ key: String, _ fallback: String) -> String {
        HomeModelAdapter.localized(key, fallback: fallback)
    }

    private func title(_ action: HomeLivingCompanionAction) -> String {
        switch action {
        case .retry: return copy("home_living_offline_title", "You’re viewing saved information")
        case .trackOrder: return copy("home_living_order_title", "Your order is in progress")
        case .care:
            return reminderTiming == .datePassed
                ? copy("home_living_care_passed", "A reminder’s scheduled date has passed")
                : copy("home_living_care_upcoming", "Review an upcoming care reminder")
        case .cart: return copy("home_living_cart_title", "Continue where you left off")
        case .pets: return copy("home_context_add_pet", "Add your companion")
        case .shop: return copy("home_living_search_title", "What does your pet need?")
        case .stores: return copy("home_living_stores_title", "Discover pet stores")
        case .services: return copy("home_shortcuts_services_title", "Care services")
        case .careDirectory: return destinationName(action)
        }
    }

    private func detail(_ action: HomeLivingCompanionAction) -> String {
        switch action {
        case .retry: return copy("home_living_offline_detail", "Some information may be out of date.")
        case .trackOrder: return (order.map { $0.statusTitle }).flatMap { $0.isEmpty ? nil : $0 } ?? copy("home_shortcuts_trackOrder_detail", "Follow your current delivery")
        case .care: return reminderDetail ?? copy("home_shortcuts_care_detail", "Open your pet profile and care")
        case .cart: return String(format: copy("home_shortcuts_cart_count", "%d in your cart"), cartCount)
        case .pets: return copy("home_companion_add_detail", "Their profile and everyday care, together")
        case .shop: return shoppingTitle ?? copy("home_living_shop_action", "Shop supplies")
        case .stores: return copy("home_living_stores_detail", "Explore pet stores on Pure Pets.")
        case .services: return copy("home_shortcuts_services_detail", "Explore available providers")
        case .careDirectory: return copy("home_pet_care_card_summary", "Veterinary care, clinics and pharmacy")
        }
    }

    private func cta(_ action: HomeLivingCompanionAction) -> String {
        switch action {
        case .retry: return copy("home_living_retry", "Try again")
        case .trackOrder: return copy("home_living_track_order", "Track order")
        case .care: return copy("home_living_review_profile", "Open pet profile")
        case .cart: return copy("home_living_view_cart", "View cart")
        case .pets: return copy("home_context_manage_pets", "Manage companions")
        case .shop: return shoppingTitle ?? copy("home_living_shop_action", "Shop supplies")
        case .stores: return copy("home_index_browse_stores", "Browse stores")
        case .services: return copy("home_index_browse_services", "Browse services")
        case .careDirectory: return copy("home_pet_care_card_action", "Explore care")
        }
    }

    private func symbol(_ action: HomeLivingCompanionAction) -> String {
        switch action {
        case .retry: return "wifi.slash"
        case .trackOrder: return "shippingbox"
        case .care: return "calendar.badge.clock"
        case .cart: return "cart"
        case .pets: return "pawprint"
        case .shop: return "bag"
        case .stores:
            if #available(iOS 17.0, *) { return "storefront" }
            return "bag"
        case .services: return "heart.text.square"
        case .careDirectory: return "cross.case"
        }
    }
}

/// A finite, value-scoped crossfade on confirmed order-status changes.
/// iOS 15 and assistive/scroll/background states retain the static label.
@available(iOS 15.0, *)
private struct HomePassportStatusTransition: ViewModifier {
    let value: String
    let enabled: Bool
    let keepMounted: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        // Scrolling pauses the crossfade without replacing the shop-window label.
        if #available(iOS 16.0, *), enabled || keepMounted {
            content
                .contentTransition(.opacity)
                .animation(.easeInOut(duration: 0.18), value: value)
                .transaction { transaction in
                    if !enabled {
                        transaction.animation = nil
                        transaction.disablesAnimations = true
                    }
                }
        } else {
            content
        }
    }
}

/// The companion pass and fallback destinations retain their full-width presentation.
@available(iOS 15.0, *)
private struct HomeCompanionDestinationPressStyle: ButtonStyle {
    let symbol: String
    var featured = false
    var accent: Color = .ppAccentText

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var scheme

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        let ink = contrast == .increased ? Color.ppTextPrimary : accent
        let shape = RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous)
        let icon = Image(systemName: symbol)
            .font(.system(size: featured ? 23 : 19, weight: .medium))
            .foregroundStyle(ink)
            .frame(width: featured ? 48 : 36, height: featured ? 48 : 36)
            .background {
                RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous)
                    .fill(ink.opacity(pressed ? 0.16 : 0.055))
            }
            .scaleEffect(pressed && !reduceMotion ? 0.94 : 1)
            .accessibilityHidden(true)

        let arrow = Image(systemName: "chevron.forward")
            .font(.caption.weight(.semibold))
            .foregroundStyle(ink)
            .accessibilityHidden(true)

        return HStack(alignment: .center, spacing: PPSpace.md) {
            icon
            configuration.label
                .frame(maxWidth: .infinity, alignment: .leading)
            arrow
                .frame(width: 24, height: 24)
                .background(Color.ppSurface.opacity(featured ? 1 : 0.6), in: Circle())
        }
        .padding(.horizontal, PPSpace.md)
        .padding(.vertical, PPSpace.xs)
        .frame(maxWidth: .infinity, minHeight: HomeVisualTokens.minimumTouchTarget, alignment: .leading)
        .frame(minHeight: 60)
        .background {
            shape.fill(featured ? Color.ppSoftRose : Color.ppSecondarySurface)
        }
        .overlay {
            shape.strokeBorder(
                HomeVisualTokens.cardBorder(colorScheme: scheme, contrast: contrast),
                lineWidth: HomeVisualTokens.cardBorderWidth(contrast: contrast)
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .overlay {
            shape.fill(ink.opacity(pressed ? 0.06 : 0))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
        .animation(reduceMotion ? nil : .easeOut(duration: pressed ? 0.12 : 0.20), value: pressed)
    }
}

// MARK: - Sovereign V12 contextual shortcut deck

private struct HomeSmartShortcutDeck: View {
    let routes: [HomeSmartShortcut]
    let cartCount: Int
    let orderStatus: String?
    let orderProgress: Double?
    let careDetail: String?
    var showsFeatured = true
    var excludedRoute: HomeSmartShortcut? = nil
    let onSelect: (HomeSmartShortcut) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if showsFeatured, let primary = routes.first {
                Button { onSelect(primary) } label: {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label(copy("home_shortcuts_next", "Your next step"), systemImage: "sparkle")
                                .font(HomeFont.semiBold(13))
                                .foregroundStyle(Color.ppAccentText)
                            Spacer(minLength: 4)
                            Image(systemName: "arrow.up.forward")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Color.ppAccentText)
                                .accessibilityHidden(true)
                        }
                        HStack(alignment: .center, spacing: 12) {
                            if !typeSize.isAccessibilitySize { icon(primary, featured: true) }
                            routeCopy(primary, featured: true)
                            Spacer(minLength: 0)
                        }
                        if primary == .trackOrder, let progress = orderProgress, progress.isFinite {
                            ProgressView(value: min(max(progress, 0), 1))
                                .tint(Color.ppAccentText)
                        }
                        HStack(spacing: 5) {
                            Text(copy("home_shortcuts_open", "Open")).font(HomeFont.semiBold(14))
                            Image(systemName: "chevron.forward").font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(Color.ppAccentText)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .background(Color.ppSoftRose, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(HomeCardPressStyle())
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("home.shortcuts.\(primary.rawValue)")
            }
            let alternatives = (showsFeatured ? Array(routes.dropFirst()) : routes).filter { $0 != excludedRoute }
            if !alternatives.isEmpty {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .topLeading),
                                           count: typeSize.isAccessibilitySize ? 1 : 2), alignment: .leading, spacing: 8) {
                    ForEach(alternatives) { route in
                        Button { onSelect(route) } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    icon(route, featured: false)
                                    Spacer(minLength: 0)
                                    Image(systemName: "chevron.forward")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(Color.homeTextSecondary)
                                        .accessibilityHidden(true)
                                }
                                routeCopy(route, featured: false)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, minHeight: 100, alignment: .topLeading)
                            .background(Color.homeSurface, in: RoundedRectangle(cornerRadius: HomeVisualTokens.quickActionCorner, style: .continuous))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(HomeCardPressStyle())
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("home.shortcuts.\(route.rawValue)")
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .animation(reduceMotion || !showsFeatured ? nil : .easeInOut(duration: 0.2), value: routes)
    }

    private func routeCopy(_ route: HomeSmartShortcut, featured: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title(route))
                .font(featured ? HomeFont.bold(23) : HomeFont.semiBold(16))
                .foregroundStyle(Color.homeTextPrimary)
            Text(detail(route))
                .font(HomeFont.regular(featured ? 15 : 13))
                .foregroundStyle(Color.homeTextSecondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .multilineTextAlignment(.leading)
    }

    private func icon(_ route: HomeSmartShortcut, featured: Bool) -> some View {
        Image(systemName: symbol(route))
            .font(.system(size: featured ? 25 : 17, weight: .semibold))
            .foregroundStyle(Color.ppAccentText)
            .frame(width: featured ? 54 : 36, height: featured ? 54 : 36)
            .background(Color.homeBrand.opacity(0.10), in: RoundedRectangle(cornerRadius: HomeVisualTokens.quickActionIconCorner, style: .continuous))
            .accessibilityHidden(true)
    }

    private func copy(_ key: String, _ fallback: String) -> String {
        HomeModelAdapter.localized(key, fallback: fallback)
    }

    private func title(_ route: HomeSmartShortcut) -> String {
        copy("home_shortcuts_\(route.rawValue)_title", route.rawValue)
    }

    private func detail(_ route: HomeSmartShortcut) -> String {
        if route == .trackOrder, let status = orderStatus, !status.isEmpty { return status }
        if route == .care, let careDetail, !careDetail.isEmpty { return careDetail }
        if route == .cart, cartCount > 0 {
            return String(format: copy("home_shortcuts_cart_count", "%d in your cart"), cartCount)
        }
        return copy("home_shortcuts_\(route.rawValue)_detail", "")
    }

    private func symbol(_ route: HomeSmartShortcut) -> String {
        switch route {
        case .trackOrder: return "shippingbox"
        case .cart: return "cart"
        case .pets: return "pawprint"
        case .care: return "heart.text.square"
        case .orders: return "shippingbox"
        case .search: return "magnifyingglass"
        case .shop: return "bag"
        case .community: return "heart.circle"
        case .nearby: return "mappin.and.ellipse"
        case .services: return "cross.case"
        case .categories: return "square.grid.2x2"
        }
    }
}

enum HomeCampaignCopy {
    static func action(_ type: String) -> String {
        let key = type == "accessory" ? "product" : type
        return HomeModelAdapter.localized("home_campaign_\(key)", fallback: HomeModelAdapter.localized("Details", fallback: "Explore"))
    }
}

@available(iOS 15.0, *)
private struct HomeCampaignRail: View {
    let pages: [HomeHeroPage]
    let selectedIndex: Int
    let promotionMotionDirection: Int
    let onAdvance: (Int) -> Void
    let onSelect: (String) -> Void
    let onOpen: (HomeHeroPage) -> Void
    let onInteraction: (Bool) -> Void
    let onPause: (Bool) -> Void
    let onExposure: (HomeHeroPage) -> Void
    let onAccessibilitySize: (Bool) -> Void
    let onVisible: (Bool) -> Void
    @State var paused: Bool
    @State private var inViewport = false
    @State private var foreground = false
    @State private var swiping = false
    @State private var previewIndex: Int?
    private var interacting: Bool { swiping || previewIndex != nil }
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.layoutDirection) private var direction
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControl
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        if pages.indices.contains(selectedIndex) {
            let page = pages[selectedIndex]
            let visible = inViewport && foreground && scenePhase != .background
            VStack(spacing: 0) {
                Button { onOpen(page) } label: {
                    ZStack(alignment: .topLeading) {
                        HomeCampaignPostcard(page: page, pages: pages)
                            .id(page.campaignIdentity)
                            .transition(transition)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(HomeCardPressStyle())
                .accessibilityLabel(Text(verbatim: page.accessibilityLabel ?? page.title))
                .accessibilityHint(Text(verbatim: page.campaignExternal
                    ? HomeModelAdapter.localized("home_campaign_external", fallback: "Opens an external destination") : ""))
                .accessibilityIdentifier("home.campaign.open")
                .animation(reduceMotion ? nil : .easeOut(duration: 0.23), value: selectedIndex)
                .clipped()
                .background {
                    if pages.count > 1 {
                        HomeHeroPagingPan(
                            isRTL: direction == .rightToLeft,
                            onInteractionChanged: { active in
                                swiping = active
                                onInteraction(active || previewIndex != nil)
                            },
                            onAdvance: onAdvance
                        )
                    }
                }
                if pages.count > 1 {
                    Divider().padding(.horizontal, PPSpace.base)
                    controls(page)
                }
            }
            .background {
                // Campaign colors tint the paper only. Text and actions keep brand contrast.
                Color.homeSurface
                if contrast != .increased {
                    let tint = page.accentHex == "75666B" ? Color(hex: 0xFFAC60) : Color(hex: page.accentHex)
                    tint.opacity(scheme == .dark ? 0.05 : 0.07)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous))
            .modifier(HomeCampaignViewport(visible: $inViewport))
            .onAppear {
                foreground = UIApplication.shared.applicationState == .active
                onAccessibilitySize(typeSize.isAccessibilitySize)
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                foreground = true
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
                foreground = false
                endPreview()
            }
            .onChange(of: typeSize) { size in
                endPreview()
                onAccessibilitySize(size.isAccessibilitySize)
            }
            .onChange(of: direction) { _ in endPreview() }
            .onChange(of: pages.map(\.campaignIdentity)) { _ in endPreview() }
            .onChange(of: selectedIndex) { _ in endPreview() }
            .onChange(of: visible) { visible in
                if !visible { endPreview() }
                onVisible(visible)
            }
            .onDisappear {
                inViewport = false
                swiping = false
                previewIndex = nil
                onInteraction(false)
                onVisible(false)
            }
            .task(id: visible && !interacting ? page.campaignIdentity : "") {
                guard visible, !interacting else { return }
                do { try await Task.sleep(nanoseconds: 1_000_000_000) } catch { return }
                guard !Task.isCancelled else { return }
                onExposure(page)
            }
        }
    }

    private var transition: AnyTransition {
        guard !reduceMotion else { return .identity }
        let sign = HomePromotionPaging.physicalSign(direction: promotionMotionDirection, isRTL: direction == .rightToLeft)
        return .asymmetric(insertion: .offset(x: CGFloat(sign) * 22).combined(with: .opacity),
                           removal: .offset(x: CGFloat(-sign) * 15).combined(with: .opacity))
    }

    private func endPreview() {
        guard previewIndex != nil else { return }
        previewIndex = nil
        onInteraction(swiping)
    }

    private func controls(_ page: HomeHeroPage) -> some View {
        let canRotate = !reduceMotion && !voiceOver && !switchControl && !typeSize.isAccessibilitySize &&
            page.autoScrollInterval > 0 && (page.campaignLoops || selectedIndex < pages.count - 1)
        return HStack(spacing: 0) {
            position
                .padding(.trailing, PPSpace.xs)
            control("chevron.backward", "previous", "Previous offer") { onAdvance(-1) }
                .disabled(!page.campaignLoops && selectedIndex == 0)
            if canRotate {
                control(paused ? "play.fill" : "pause.fill", paused ? "play" : "pause", paused ? "Resume" : "Pause") {
                    paused.toggle()
                    onPause(paused)
                }
                .background(Circle().fill(Color.homeSurface).padding(6))
            }
            control("chevron.forward", "next", "Next offer") { onAdvance(1) }
                .disabled(!page.campaignLoops && selectedIndex == pages.count - 1)
        }
        .padding(.leading, PPSpace.base)
        .padding(.trailing, PPSpace.sm)
        .padding(.vertical, PPSpace.xxs)
    }

    private var position: some View {
        let format = HomeModelAdapter.localized("home_campaign_position", fallback: "Offer %1$d of %2$d")
        let short = HomeModelAdapter.localized("home_pulse_page_position_a11y", fallback: "%1$d of %2$d")
        let preview = previewIndex.flatMap { pages.indices.contains($0) ? pages[$0] : nil }
        let number = Text(verbatim: String(format: short, selectedIndex + 1, pages.count))
            .font(HomeFont.semiBold(16))
            .foregroundStyle(Color.homeTextSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .opacity(preview == nil ? 1 : 0)
        return Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 0) {
                    number
                    markers
                }
            } else {
                HStack(spacing: PPSpace.sm) {
                    markers
                    number
                }
            }
        }
        .overlay(alignment: .topLeading) {
            if let preview, let previewIndex {
                HStack(spacing: PPSpace.xs) {
                    Text(verbatim: (previewIndex + 1).formatted())
                        .foregroundStyle(Color.homeTextSecondary)
                        .fixedSize()
                    Text(verbatim: preview.title)
                        .foregroundStyle(Color.homeTextPrimary)
                        .lineLimit(1)
                }
                .font(HomeFont.semiBold(15))
                .frame(maxWidth: .infinity, alignment: .leading)
                .allowsHitTesting(false)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: String(format: format, selectedIndex + 1, pages.count)))
        .accessibilityValue(Text(verbatim: pages[selectedIndex].title))
        .accessibilityIdentifier("home.campaign.position")
        .accessibilityAdjustableAction { change in
            switch change {
            case .increment: onAdvance(1)
            case .decrement: onAdvance(-1)
            @unknown default: break
            }
        }
    }

    private var markers: some View {
        HStack(spacing: 3) {
            ForEach(pages.indices, id: \.self) { index in
                let current = index == (previewIndex ?? selectedIndex)
                Capsule()
                    .fill(current ? Color.ppAccentText : Color.homeTextPrimary.opacity(contrast == .increased ? 0.75 : 0.55))
                    .frame(maxWidth: .infinity)
                    .frame(height: current ? 7 : 3)
            }
        }
        .frame(minWidth: 44, maxWidth: .infinity, minHeight: 44,
               alignment: previewIndex == nil ? .center : .bottom)
        .overlay {
            HomeCampaignTrack(count: pages.count, isRTL: direction == .rightToLeft) { index in
                // Even a partial card can be scrubbed. The 50% threshold is for exposure and rotation.
                guard foreground, pages.indices.contains(index) else { return }
                if previewIndex == nil { onInteraction(true) }
                previewIndex = index
            } finish: { index in
                if previewIndex != nil, let index, pages.indices.contains(index) {
                    onSelect(pages[index].campaignIdentity)
                }
                endPreview()
            }
            .id(pages.map(\.campaignIdentity))
            .accessibilityHidden(true)
        }
    }

    private func control(_ symbol: String, _ key: String, _ fallback: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 15, weight: .semibold))
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .tint(Color.homeTextPrimary)
        .accessibilityLabel(Text(verbatim: HomeModelAdapter.localized("home_campaign_\(key)", fallback: fallback)))
        .accessibilityIdentifier("home.campaign.\(key)")
    }
}

/// Only the current campaign owns an image request. Failed artwork collapses
/// without replacing the live title, action or accessibility description.
@available(iOS 15.0, *)
private struct HomeCampaignPostcard: View {
    let page: HomeHeroPage
    let pages: [HomeHeroPage]
    @Environment(\.horizontalSizeClass) private var widthClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var failedURL: String?

    var body: some View {
        if let url = page.imageURL, url != failedURL {
            if widthClass == .regular && !typeSize.isAccessibilitySize {
                HStack(spacing: 0) {
                    artwork(url)
                    caption
                }
                .padding(PPSpace.sm)
            } else {
                VStack(spacing: 0) {
                    artwork(url)
                    caption
                }
            }
        } else {
            caption
        }
    }

    private func artwork(_ url: String) -> some View {
        Color.ppSecondarySurface
            .aspectRatio(16.0 / 9.0, contentMode: .fit)
            .overlay {
                GeometryReader { proxy in
                    AppRemoteImage(urlString: url, displaySize: proxy.size, contentMode: .fit,
                                   fadeDuration: 0, showsRetryAction: false) {
                        if reduceMotion {
                            Image(systemName: "photo").foregroundStyle(Color.homeTextSecondary)
                        } else {
                            ProgressView().tint(Color.homeBrand)
                        }
                    } failurePlaceholder: {
                        Color.clear.onAppear { failedURL = url }
                    }
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .id(url)
                }
            }
            .frame(minWidth: 0, maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous))
            .accessibilityHidden(true)
    }

    private var caption: some View {
        VStack(alignment: .leading, spacing: PPSpace.md) {
            if let failedURL, failedURL == page.imageURL {
                Label {
                    Text(verbatim: HomeModelAdapter.localized("Image load failed", fallback: "Image unavailable"))
                } icon: {
                    Image(systemName: "photo")
                }
                .font(HomeFont.footnote())
                .foregroundStyle(Color.homeTextSecondary)
            }
            // Include wrapped actions when measuring the tallest caption, without loading inactive art.
            ZStack(alignment: .topLeading) {
                if pages.count > 1 && !typeSize.isAccessibilitySize {
                    ForEach(pages) { candidate in
                        copy(candidate).hidden().accessibilityHidden(true).allowsHitTesting(false)
                    }
                }
                copy(page)
            }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PPSpace.base)
        .padding(.vertical, PPSpace.md)
    }

    private func copy(_ item: HomeHeroPage) -> some View {
        VStack(alignment: .leading, spacing: PPSpace.xs) {
            if !item.eyebrow.isEmpty {
                Text(verbatim: item.eyebrow)
                    .font(HomeFont.semiBold(15))
                    .foregroundStyle(Color.ppAccentText)
            }
            Text(verbatim: item.title)
                .font(HomeFont.title1())
                .foregroundStyle(Color.homeTextPrimary)
            if !item.subtitle.isEmpty {
                Text(verbatim: item.subtitle)
                    .font(HomeFont.regular(17))
                    .foregroundStyle(Color.homeTextSecondary)
            }
            HStack(spacing: PPSpace.sm) {
                Text(verbatim: item.primaryTitle)
                Image(systemName: item.campaignExternal ? "arrow.up.forward" : "arrow.forward")
                    .font(.body.weight(.semibold))
            }
            .font(HomeFont.bold(18))
            .foregroundStyle(Color.white)
            .padding(.horizontal, PPSpace.base)
            .padding(.vertical, PPSpace.sm)
            .frame(minHeight: 44)
            .background(Color.homeBrand, in: RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous))
            .padding(.top, PPSpace.sm)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A passive touch surface lets the enclosing scroll view cancel vertical
/// movement. No competing drag recognizer is installed on the Home feed.
@available(iOS 15.0, *)
private struct HomeCampaignTrack: UIViewRepresentable {
    let count: Int
    let isRTL: Bool
    let preview: (Int) -> Void
    let finish: (Int?) -> Void

    func makeUIView(context: Context) -> TrackView { TrackView() }

    func updateUIView(_ view: TrackView, context: Context) {
        view.track = self
    }

    final class TrackView: UIView {
        var track: HomeCampaignTrack?
        private var origin: CGPoint?

        private func index(at point: CGPoint, in track: HomeCampaignTrack) -> Int {
            let fraction = point.x / max(bounds.width, 1)
            let logical = track.isRTL ? 1 - fraction : fraction
            return min(track.count - 1, max(0, Int(logical * CGFloat(track.count))))
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let track, let point = touches.first?.location(in: self) else { return }
            origin = point
            track.preview(index(at: point, in: track))
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let origin, let track, let point = touches.first?.location(in: self) else { return }
            if leftTrack(from: origin, to: point) {
                cancel()
            } else {
                track.preview(index(at: point, in: track))
            }
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let origin, let track, let point = touches.first?.location(in: self),
                  !leftTrack(from: origin, to: point) else { cancel(); return }
            self.origin = nil
            track.finish(index(at: point, in: track))
        }

        private func leftTrack(from origin: CGPoint, to point: CGPoint) -> Bool {
            let dy = abs(point.y - origin.y)
            return (dy > 10 && dy > abs(point.x - origin.x)) ||
                !bounds.insetBy(dx: -22, dy: -22).contains(point)
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            cancel()
        }

        private func cancel() {
            guard origin != nil else { return }
            origin = nil
            track?.finish(nil)
        }
    }
}

@available(iOS 15.0, *)
private struct HomeCampaignViewport: ViewModifier {
    @Binding var visible: Bool

    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOS 18, *) {
            content.onScrollVisibilityChange(threshold: 0.5) { visible = $0 }
        } else {
            content.background {
                GeometryReader { proxy in
                    let rect = proxy.frame(in: .global)
                    let intersection = rect.intersection(UIScreen.main.bounds)
                    let shown = rect.height > 0 && rect.width > 0 && !intersection.isNull &&
                        intersection.width * intersection.height >= rect.width * rect.height * 0.5
                    Color.clear.onAppear { visible = shown }.onChange(of: shown) { visible = $0 }
                }
            }
        }
    }
}

@available(iOS 15.0, *)
@objc(PPHomeCampaignListController)
final class PPHomeCampaignListController: UIViewController {
    private let items: [NSObject]
    private let selection: (NSObject) -> Void

    @objc var onDisappear: (() -> Void)?

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        onDisappear?()
    }

    @objc(initWithTitle:items:selection:)
    init(title: String, items: [NSObject], selection: @escaping (NSObject) -> Void) {
        self.items = items
        self.selection = selection
        super.init(nibName: nil, bundle: nil)
        self.title = title
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init(title:items:selection:)") }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.largeTitleDisplayMode = .never
        let host = UIHostingController(rootView:
            HomeCampaignList(items: items, selection: selection)
                .environment(\.layoutDirection, Language.isRTL() ? .rightToLeft : .leftToRight)
        )
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
    }
}

@available(iOS 15.0, *)
private struct HomeCampaignList: View {
    let items: [NSObject]
    let selection: (NSObject) -> Void

    var body: some View {
        let deadlines = items.compactMap { item -> Date? in
            guard !(item is NSDictionary) else { return nil }
            return PPHomeDataBridge.promotionPresentation(for: item)["endsAt"] as? Date
        }
        TimelineView(.explicit([Date.distantPast] + deadlines.sorted())) { _ in
            let available = items.indices.filter { index in
                let item = items[index]
                return item is NSDictionary || PPHomeDataBridge.promotionPresentation(for: item)["canOpen"] as? Bool == true
            }
            if available.isEmpty {
                VStack(spacing: 8) {
                    Text(verbatim: HomeModelAdapter.localized("home_campaign_empty", fallback: "No other offers right now"))
                        .font(HomeFont.title2()).foregroundStyle(Color.homeTextPrimary)
                    Text(verbatim: HomeModelAdapter.localized("home_campaign_later", fallback: "Check Home again later for new offers."))
                        .font(HomeFont.callout()).foregroundStyle(Color.homeTextSecondary)
                }
                .multilineTextAlignment(.center).padding(24)
            } else {
                rows(available)
            }
        }
    }

    private func rows(_ indices: [Int]) -> some View {
        List(indices, id: \.self) { index in
            let item = items[index]
            let info = item as? [String: Any] ?? PPHomeDataBridge.promotionPresentation(for: item)
            let rtl = Language.isRTL()
            let keys = rtl ? ["titleAr", "titleEn", "title"] : ["titleEn", "titleAr", "title"]
            let name = keys.compactMap { info[$0] as? String }.first { !$0.isEmpty }
            let action = HomeCampaignCopy.action(info["type"] as? String ?? info["actionType"] as? String ?? "screen")
            Button { selection(item) } label: {
                HStack(spacing: 12) {
                    if let url = info["imageURL"] as? String, !url.isEmpty {
                        HomeRemoteImage(urlString: url, placeholder: nil, contentMode: .scaleAspectFit,
                                        displaySize: CGSize(width: 88, height: 50), showsRetryAction: false)
                        .frame(width: 88, height: 50)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: name ?? "\(action) · \(index + 1)").font(HomeFont.headline())
                        if name != nil {
                            Text(verbatim: action).font(HomeFont.footnote()).foregroundStyle(Color.homeTextSecondary)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.forward").font(.footnote).foregroundStyle(Color.homeTextSecondary)
                }
                .foregroundStyle(Color.homeTextPrimary)
                .frame(minHeight: 52).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("home.campaign.item.\(index)")
        }
        .listStyle(.insetGrouped)
    }
}
