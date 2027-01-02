import Combine
import SwiftUI
import UIKit

@available(iOS 15.0, *)
enum PPMarketplaceText {
    static func localized(_ key: String) -> String {
        let value = Language.get(key, alter: key) ?? ""
        return value.isEmpty ? key : value
    }

    static func formatted(_ key: String, _ arguments: CVarArg...) -> String {
        String(
            format: localized(key),
            locale: formattingLocale,
            arguments: arguments
        )
    }

    /// Numbers follow the **app** language, not the device region.
    ///
    /// `Locale.current` reports the device region, so an English UI running on an
    /// Arabic-region device formatted counts with Arabic-Indic digits while the
    /// surrounding copy stayed English — the marketplace subtitle rendered
    /// "٤٠ products". Pinning the numbering system to `latn` also matches the
    /// Latin digits the product already uses in Arabic ("25 نتيجة", "3,000 ر.ق").
    private static var formattingLocale: Locale {
        let code = Language.currentLanguageCode() ?? "en"
        let resolved = code.isEmpty ? "en" : code
        return Locale(identifier: "\(resolved)@numbers=latn")
    }
}

@available(iOS 15.0, *)
enum PPMarketplaceLoadState: Equatable {
    case loading
    case content
    case empty
    case offline(String)
    case failed(String)
}

@available(iOS 15.0, *)
enum PPMarketplaceSheet: String, Identifiable {
    case category
    case filters
    case providers

    var id: String { rawValue }
}

@available(iOS 15.0, *)
struct PPMarketplaceAccentPalette {
    let fill: Color
    let darker: Color
    let brighter: Color
    let soft: Color
    let onAccent: Color

    init(accent: UIColor) {
        let resolved = accent.resolvedColor(with: .current)
        fill = Color(uiColor: resolved)
        darker = Color(
            uiColor: Self.blended(resolved, toward: .black, amount: 0.18)
        )
        brighter = Color(
            uiColor: Self.blended(resolved, toward: .white, amount: 0.14)
        )
        soft = Color(uiColor: resolved).opacity(0.10)
        onAccent = .white
    }

    private static func blended(
        _ color: UIColor,
        toward target: UIColor,
        amount: CGFloat
    ) -> UIColor {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        var targetRed: CGFloat = 0
        var targetGreen: CGFloat = 0
        var targetBlue: CGFloat = 0
        var targetAlpha: CGFloat = 0
        guard color.getRed(&red, green: &green, blue: &blue, alpha: &alpha),
              target.getRed(
                &targetRed,
                green: &targetGreen,
                blue: &targetBlue,
                alpha: &targetAlpha
              ) else {
            return color
        }
        let ratio = min(max(amount, 0), 1)
        return UIColor(
            red: red + (targetRed - red) * ratio,
            green: green + (targetGreen - green) * ratio,
            blue: blue + (targetBlue - blue) * ratio,
            alpha: alpha
        )
    }

    private static func contrastingForeground(for color: UIColor) -> UIColor {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0

        if !color.getRed(&red, green: &green, blue: &blue, alpha: &alpha) {
            var white: CGFloat = 0
            color.getWhite(&white, alpha: &alpha)
            red = white
            green = white
            blue = white
        }

        let luminance = 0.2126 * linearized(red)
            + 0.7152 * linearized(green)
            + 0.0722 * linearized(blue)
        let blackContrast = (luminance + 0.05) / 0.05
        let whiteContrast = 1.05 / (luminance + 0.05)
        return blackContrast >= whiteContrast ? .black : .white
    }

    private static func linearized(_ component: CGFloat) -> CGFloat {
        component <= 0.04045
            ? component / 12.92
            : pow((component + 0.055) / 1.055, 2.4)
    }
}

@available(iOS 15.0, *)
enum PPMarketplaceLayout: Int, CaseIterable, Identifiable {
    case pinterest = 9002
    case compact = 2
    case showcase = 3
    case mosaic = 4
    case focus = 9001

    var id: Int { rawValue }

    var titleKey: String {
        switch self {
        case .pinterest: return "marketplace_layout_pinterest"
        case .compact: return "marketplace_layout_compact"
        case .showcase: return "marketplace_layout_showcase"
        case .mosaic: return "marketplace_layout_mosaic"
        case .focus: return "marketplace_layout_focus"
        }
    }

    var iconName: String {
        switch self {
        case .pinterest: return "rectangle.grid.2x2"
        case .compact: return "rectangle.grid.1x2"
        case .showcase: return "rectangle.grid.1x2.fill"
        case .mosaic: return "square.grid.2x2"
        case .focus: return "rectangle.portrait.on.rectangle.portrait"
        }
    }

    var universalLayoutMode: PPManagerCellLayoutMode {
        switch self {
        case .pinterest:
            return .cellLayoutModePinterest
        case .compact:
            return .cellLayoutModeHorizontalRow
        case .showcase:
            return .cellLayoutModeVertical
        case .mosaic:
            return .cellLayoutModePinterest
        case .focus:
            return .cellLayoutModeDataViewFullDetails
        }
    }

    static func resolved(sectionRawValue: Int) -> PPMarketplaceLayout {
        let defaults = UserDefaults.standard
        if defaults.bool(forKey: "PPLayoutModeChangedByUser"),
           let saved = PPMarketplaceLayout(
                rawValue: defaults.integer(forKey: "PPUserPreferredLayoutMode")
           ) {
            return saved
        }
        return .pinterest
    }
}

@available(iOS 15.0, *)
struct PPMarketplaceSectionDescriptor: Identifiable, Equatable {
    let rawValue: Int
    let titleKey: String
    let subtitleKey: String
    let iconName: String

    var id: Int { rawValue }

    var section: PPDataSection {
        PPDataSection(rawValue: rawValue)!
    }

    static let all: [PPMarketplaceSectionDescriptor] = [
        .init(
            rawValue: 0,
            titleKey: "Ads",
            subtitleKey: "marketplace_section_ads_subtitle",
            iconName: "sparkles.rectangle.stack"
        ),
        .init(
            rawValue: 1,
            titleKey: "Accessories",
            subtitleKey: "marketplace_section_accessories_subtitle",
            iconName: "bag"
        ),
        .init(
            rawValue: 2,
            titleKey: "Food",
            subtitleKey: "marketplace_section_food_subtitle",
            iconName: "takeoutbag.and.cup.and.straw"
        ),
        .init(
            rawValue: 3,
            titleKey: "marketplace_section_medicines_title",
            subtitleKey: "marketplace_section_medicines_subtitle",
            iconName: "pills"
        ),
        .init(
            rawValue: 4,
            titleKey: "CellSectionServices",
            subtitleKey: "marketplace_section_services_subtitle",
            iconName: "hands.sparkles"
        )
    ]
}

@available(iOS 15.0, *)
struct PPMarketplaceItemRecord: Identifiable {
    let id: String
    let viewModel: PPUniversalCellViewModel
    let section: PPDataSection
    let ordinal: Int
}

@available(iOS 15.0, *)
struct PPMarketplaceMainKindChoice: Identifiable {
    let id: Int
    let title: String
    var imageURL: String? = nil
    var localImage: UIImage? = nil
}

@available(iOS 15.0, *)
struct PPMarketplaceSubKindChoice: Identifiable {
    let id: Int
    let title: String
}

@available(iOS 15.0, *)
enum PPMarketplaceContentTransitionIntent: Equatable {
    case initial
    case sectionChange(direction: Int)
    case navigation(direction: Int)
    case refinement
}

@available(iOS 15.0, *)
@MainActor
final class PPMarketplaceDataViewStore: ObservableObject {
    let bridge: PPMarketplaceDataViewBridge
    private let searchAction: () -> Void
    private let categoryApplyAction: (Int, Int) -> Void

    @Published private(set) var loadState: PPMarketplaceLoadState = .loading
    // A unique snapshot survives unrelated view updates and changes on every
    // assignment, including replacements that reuse the same product IDs.
    private(set) var recordsRevision = UUID()
    @Published private(set) var records: [PPMarketplaceItemRecord] = [] {
        didSet { recordsRevision = UUID() }
    }
    @Published private(set) var currentSection: PPDataSection
    @Published private(set) var currentMainKindTitle: String
    @Published private(set) var currentSubKindTitle: String
    @Published private(set) var resolvedAccentColor: UIColor
    @Published private(set) var usesBrandAccent: Bool
    @Published private(set) var navigationContext: PPMarketplaceNavigationContext
    @Published private(set) var providerOptions: [PPMarketplaceProviderOption] = []
    @Published private(set) var selectedProviderID: String?
    @Published private(set) var cartItemCount = 0
    @Published private(set) var bottomClearance: CGFloat = 0
    @Published private(set) var isRefreshing = false
    @Published private(set) var isReplacingContext = false
    @Published private(set) var updateErrorMessage: String?
    @Published private(set) var contentRevision = 0
    @Published private(set) var cellEntranceWave = 0
    @Published private(set) var sectionTransitionWave = 0
    @Published private(set) var contentTransitionIntent: PPMarketplaceContentTransitionIntent = .initial
    @Published private(set) var contentPresentationIntent: PPMarketplaceContentTransitionIntent = .initial
    @Published var layout: PPMarketplaceLayout
    @Published var activeSheet: PPMarketplaceSheet?
    @Published var activeQuickFilterMenuID: String?
    @Published var filterDraft: PPFilterState?
    @Published private(set) var filterPreviewCount = 0
    @Published private(set) var categoryDraftMainKindID = 0
    @Published private(set) var categoryDraftSubKindID = 0

    private var rawItems: [PPUniversalCellViewModel] = []
    private var selectedProviderIDs: [Int: String] = [:]
    private var observerTokens: [NSObjectProtocol] = []
    private var didStart = false
    private var didLoadContent = false
    private var lastEmptyContextSignature: String?
    private var presentationStateRefreshScheduled = false
    private var awaitsBridgeContentTransition = false
    private var bridgeContextCommitPending = false
    private var pendingCellEntranceWave = true
    private var isAppendingBridgeItems = false
    private var allowsEmptyAdsFallback = true
    private var imagePrefetchTasks: [String: AppRemoteImageTask] = [:]
    private var prefetchedImageKeys = Set<String>()
    private var prefetchOrder: [String] = []
    private var prefetchFailures: [String: Date] = [:]
    private var prefetchTokens: [String: UUID] = [:]
    private var lastPrefetchOrdinal: Int?
    private var prefetchDirection = 1
    private var scrollInteractionActive = false
    private var providerIdentityRefreshPending = false
    private var prefetchGeneration = 0
    private var prefetchScope: String?
    private var providerIdentityRefreshScheduled = false
    private var quickFilterMenuSessionToken = 0
    private var quickFilterDismissWorkItem: DispatchWorkItem?

    init(
        bridge: PPMarketplaceDataViewBridge,
        searchAction: (() -> Void)? = nil,
        categoryApplyAction: ((Int, Int) -> Void)? = nil
    ) {
        self.bridge = bridge
        self.searchAction = searchAction ?? { bridge.openSearch() }
        self.categoryApplyAction = categoryApplyAction ?? { mainKindID, subKindID in
            bridge.applyCategory(
                mainKindIdentifier: mainKindID,
                subKindIdentifier: subKindID
            )
        }
        currentSection = bridge.currentSection
        currentMainKindTitle = bridge.currentMainKindTitle
        currentSubKindTitle = bridge.currentSubKindTitle
        resolvedAccentColor = bridge.accentColor
        usesBrandAccent = bridge.isUsingBrandAccent
        navigationContext = bridge.navigationContext(
            for: bridge.currentSection,
            selectedProviderID: nil
        )
        layout = PPMarketplaceLayout.resolved(
            sectionRawValue: bridge.currentSection.rawValue
        )
        bindBridge()
        installObservers()
        refreshPresentationState()
    }

    deinit {
        quickFilterDismissWorkItem?.cancel()
        imagePrefetchTasks.values.forEach { $0.cancel() }
        observerTokens.forEach(NotificationCenter.default.removeObserver)
        bridge.itemsDidChange = nil
        bridge.itemsDidAppend = nil
        bridge.loadingDidFail = nil
        bridge.initialContentDidLoad = nil
        bridge.providerIdentitiesDidChange = nil
        bridge.presentationStateDidChange = nil
    }

    var isRightToLeft: Bool {
        PPUniversalCellSwiftUIBridge.isRightToLeft()
    }

    var accentColor: UIColor {
        resolvedAccentColor
    }

    var accentPalette: PPMarketplaceAccentPalette {
        PPMarketplaceAccentPalette(accent: accentColor)
    }

    var sections: [PPMarketplaceSectionDescriptor] {
        PPMarketplaceSectionDescriptor.all
    }

    var currentSectionDescriptor: PPMarketplaceSectionDescriptor {
        sections.first(where: { $0.rawValue == currentSection.rawValue })
            ?? sections[0]
    }

    var mainKindChoices: [PPMarketplaceMainKindChoice] {
        let kinds = bridge.mainKindOptions
            .filter { $0.identifier != 0 }
            .map { option in
            PPMarketplaceMainKindChoice(
                id: option.identifier,
                title: option.title,
                imageURL: option.imageURL,
                localImage: option.localImage
            )
        }
        return [
            PPMarketplaceMainKindChoice(
                id: 0,
                title: PPMarketplaceText.localized("All")
            )
        ] + kinds
    }

    var subKindChoices: [PPMarketplaceSubKindChoice] {
        let all = PPMarketplaceSubKindChoice(
            id: 0,
            title: PPMarketplaceText.localized("data_nav_all_breed")
        )
        return [all] + bridge.subKindOptions
            .filter { $0.identifier != 0 }
            .map { option in
            PPMarketplaceSubKindChoice(
                id: option.identifier,
                title: option.title
            )
        }
    }

    var categoryDraftSubKindChoices: [PPMarketplaceSubKindChoice] {
        let all = PPMarketplaceSubKindChoice(
            id: 0,
            title: PPMarketplaceText.localized("data_nav_all_breed")
        )
        guard categoryDraftMainKindID != 0 else {
            return [all]
        }
        return [all] + bridge.subKindOptions(
            mainKindIdentifier: categoryDraftMainKindID
        )
        .filter { $0.identifier != 0 }
        .map { option in
            PPMarketplaceSubKindChoice(
                id: option.identifier,
                title: option.title
            )
        }
    }

    var currentMainKindID: Int {
        bridge.currentMainKindID
    }

    var currentSubKindID: Int {
        bridge.currentSubKindID
    }

    var currentFilterState: PPFilterState {
        bridge.filterState(for: currentSection)
    }

    var activeFilterCount: Int {
        bridge.activeFilterCount(for: currentSection)
            + (selectedProviderID == nil ? 0 : 1)
    }

    var unfilteredResultCount: Int {
        rawItems.count
    }

    var resultCountText: String {
        resultCountText(for: records.count)
    }

    var filterApplyTitle: String {
        switch filterPreviewCount {
        case 0:
            return PPMarketplaceText.localized("marketplace_show_zero_results")
        case 2:
            return PPMarketplaceText.localized("marketplace_show_two_results")
        default:
            return PPMarketplaceText.formatted(
                "marketplace_show_results_format", resultCountText(for: filterPreviewCount)
            )
        }
    }

    private func resultCountText(for count: Int) -> String {
        if isRightToLeft || count == 1 {
            if count == 0 {
                return PPMarketplaceText.localized("marketplace_results_count_zero")
            } else if count == 1 {
                return PPMarketplaceText.localized("marketplace_results_count_one")
            } else if count == 2 {
                return PPMarketplaceText.localized("marketplace_results_count_two")
            } else if count >= 3 && count <= 10 {
                return PPMarketplaceText.formatted("marketplace_results_count_few", count)
            } else {
                return PPMarketplaceText.formatted("marketplace_results_count_many", count)
            }
        }
        return PPMarketplaceText.formatted(
            "marketplace_results_count_format",
            count
        )
    }

    var filterPreviewCountText: String {
        let count = filterPreviewCount
        if isRightToLeft || count == 1 {
            if count == 0 {
                return PPMarketplaceText.localized("marketplace_preview_count_zero")
            } else if count == 1 {
                return PPMarketplaceText.localized("marketplace_preview_count_one")
            } else if count == 2 {
                return PPMarketplaceText.localized("marketplace_preview_count_two")
            } else if count >= 3 && count <= 10 {
                return PPMarketplaceText.formatted("marketplace_preview_count_few", count)
            } else {
                return PPMarketplaceText.formatted("marketplace_preview_count_many", count)
            }
        }
        return PPMarketplaceText.formatted(
            "marketplace_preview_count_format",
            count
        )
    }

    var contextAccessibilityLabel: String {
        let separator = isRightToLeft ? " ، " : ", "
        return [
            navigationContext.accessibilityLabel,
            resultCountText
        ]
        .filter { !$0.isEmpty }
        .joined(separator: separator)
    }

    func start() {
        guard !didStart else { return }
        didStart = true
        bridge.start()
    }

    func refresh() async {
        guard !isReplacingContext,
              !isRefreshing,
              !bridge.isLoading else { return }
        isRefreshing = true
        updateErrorMessage = nil
        await withCheckedContinuation {
            (continuation: CheckedContinuation<Void, Never>) in
            bridge.reload { _ in
                continuation.resume()
            }
        }
        if !isReplacingContext {
            isRefreshing = false
        }
    }

    func retry() {
        guard !bridge.isLoading else { return }
        updateErrorMessage = nil
        if records.isEmpty {
            loadState = .loading
        } else {
            isRefreshing = true
        }
        bridge.reload()
    }

    // Warm a bounded window in the current travel direction. Failed or
    // cancelled requests are eligible again, without a retry storm.
    func prefetchMarketplaceImages(after record: PPMarketplaceItemRecord, targetSize: CGSize) {
        guard !isReplacingContext, !bridge.isLoading,
              records.indices.contains(record.ordinal),
              records[record.ordinal].id == record.id else { return }
        let scope = AppRemoteImagePipeline.bindingScope
        if prefetchScope != scope {
            cancelMarketplacePrefetch()
            prefetchScope = scope
        }
        let previousDirection = prefetchDirection
        let jump = lastPrefetchOrdinal.map { abs(record.ordinal - $0) > 8 } ?? false
        if let last = lastPrefetchOrdinal {
            if abs(record.ordinal - last) >= 2 {
                prefetchDirection = record.ordinal > last ? 1 : -1
                lastPrefetchOrdinal = record.ordinal
            }
        } else {
            lastPrefetchOrdinal = record.ordinal
        }
        let generation = prefetchGeneration
        let resetWindow = previousDirection != prefetchDirection || jump
        guard resetWindow || prefetchTokens.count < 4 else { return }
        let candidates = (1...6).compactMap { offset -> (url: String, size: CGSize, key: String)? in
            let index = record.ordinal + offset * prefetchDirection
            guard records.indices.contains(index) else { return nil }
            let candidate = records[index]
            guard let url = candidate.viewModel.imageURL, !url.isEmpty else { return nil }
            let size: CGSize
            if #available(iOS 16.0, *) {
                size = targetSize
            } else if candidate.viewModel.modelObject is ServiceModel, !candidate.viewModel.isOwner {
                // This fallback uses service artwork from a different model.
                return nil
            } else {
                size = PPMarketplaceCompatibilityCard.imageSize(for: layout)
            }
            return (url, size, "\(url)|\(size.width)|\(size.height)")
        }
        if resetWindow {
            let desired = Set(candidates.map { $0.key })
            for stale in Array(imagePrefetchTasks.keys) where !desired.contains(stale) {
                prefetchTokens.removeValue(forKey: stale)
                imagePrefetchTasks.removeValue(forKey: stale)?.cancel()
            }
        }
        let now = Date()
        prefetchFailures = prefetchFailures.filter { now.timeIntervalSince($0.value) < 15 }
        for candidate in candidates {
            guard prefetchTokens.count < 4 else { break }
            let (url, size, key) = candidate
            guard !prefetchedImageKeys.contains(key), prefetchTokens[key] == nil,
                  prefetchFailures[key] == nil else { continue }
            let token = UUID()
            prefetchTokens[key] = token
            if let task = AppRemoteImagePipeline.load(urlString: url, displaySize: size, retryCount: 0, isPrefetch: true, completion: { [weak self] image in
                Task { @MainActor in
                    guard let self, self.prefetchGeneration == generation,
                          self.prefetchTokens[key] == token else { return }
                    self.prefetchTokens.removeValue(forKey: key)
                    self.imagePrefetchTasks.removeValue(forKey: key)
                    if image != nil {
                        if self.prefetchedImageKeys.insert(key).inserted {
                            self.prefetchOrder.append(key)
                        }
                        if self.prefetchOrder.count > 256 {
                            self.prefetchedImageKeys.remove(self.prefetchOrder.removeFirst())
                        }
                    } else {
                        self.prefetchFailures[key] = Date()
                    }
                }
            }) {
                imagePrefetchTasks[key] = task
            }
        }
    }

    func cancelMarketplacePrefetch() {
        prefetchGeneration &+= 1
        imagePrefetchTasks.values.forEach { $0.cancel() }
        imagePrefetchTasks.removeAll()
        prefetchTokens.removeAll()
        prefetchedImageKeys.removeAll()
        prefetchOrder.removeAll()
        prefetchFailures.removeAll()
        lastPrefetchOrdinal = nil
        prefetchDirection = 1
    }

    func setMarketplaceScrollActive(_ active: Bool) {
        guard scrollInteractionActive != active else { return }
        scrollInteractionActive = active
        if !active, providerIdentityRefreshPending {
            providerIdentityRefreshPending = false
            scheduleProviderIdentityRefresh()
        }
    }

    func selectSection(_ descriptor: PPMarketplaceSectionDescriptor) {
        dismissQuickFilterMenu()
        guard !isReplacingContext else { return }
        // A deliberate tab choice wins, including returning to empty Ads.
        allowsEmptyAdsFallback = false
        switchSection(descriptor, userInitiated: true)
    }

    private func switchSection(
        _ descriptor: PPMarketplaceSectionDescriptor,
        userInitiated: Bool
    ) {
        guard descriptor.rawValue != currentSection.rawValue else { return }
        let direction = descriptor.rawValue > currentSection.rawValue ? 1 : -1
        performMotion(.spring(response: 0.34, dampingFraction: 0.84)) {
            prepareBridgeContentTransition(.sectionChange(direction: direction))
            sectionTransitionWave &+= 1
            currentSection = descriptor.section
            selectedProviderID = selectedProviderIDs[descriptor.rawValue]
            providerOptions = []
            rawItems = []
            // Keep the last committed cards mounted while the bridge resolves
            // the next section. prepareBridgeContentTransition already keeps
            // .content for a retained snapshot; consumeBridgeState replaces it
            // only after the new section payload is ready.
            updateErrorMessage = nil
            layout = PPMarketplaceLayout.resolved(sectionRawValue: descriptor.rawValue)
            contentRevision &+= 1
            refreshPresentationState(includeContext: true)
        }
        if userInitiated {
            UISelectionFeedbackGenerator().selectionChanged()
        }

        // Reset scroll position immediately on section switch so a collapsed
        // top deck never strands the new section below/outside the visible viewport.
        scrollToTop(animated: false)
        DispatchQueue.main.async { [weak self] in
            self?.scrollToTop(animated: false)
        }

        bridge.switchSection(descriptor.section)
    }

    func scrollToTop(animated: Bool = false) {
        if let controller = bridge.presentingViewController as? PPMarketplaceDataViewController {
            controller.scrollToTop(animated: animated)
        }
    }

    func selectMainKind(_ choice: PPMarketplaceMainKindChoice) {
        dismissQuickFilterMenu()
        guard !isReplacingContext,
              choice.id != currentMainKindID else { return }
        allowsEmptyAdsFallback = true
        prepareBridgeContentTransition(.refinement)
        selectedProviderIDs.removeAll()
        selectedProviderID = nil
        providerOptions = []
        updateErrorMessage = nil
        bridge.switchMainKind(identifier: choice.id)
    }

    func selectSubKind(_ choice: PPMarketplaceSubKindChoice) {
        dismissQuickFilterMenu()
        guard !isReplacingContext,
              choice.id != currentSubKindID else { return }
        allowsEmptyAdsFallback = true
        prepareBridgeContentTransition(
            .navigation(direction: choice.id > currentSubKindID ? 1 : -1)
        )
        updateErrorMessage = nil
        bridge.switchSubKind(identifier: choice.id)
    }

    func selectLayout(_ newLayout: PPMarketplaceLayout, dismissAfter delay: TimeInterval = 0) {
        guard !isReplacingContext else {
            dismissQuickFilterMenu()
            return
        }
        guard layout != newLayout else {
            scheduleQuickFilterDismissal(after: min(delay, 0.06), expectedMenuID: "layout")
            return
        }
        cancelMarketplacePrefetch()
        performMotion(.spring(response: 0.32, dampingFraction: 0.85)) {
            setContentTransitionIntent(.refinement)
            layout = newLayout
            contentRevision &+= 1
            cellEntranceWave &+= 1
        }
        let defaults = UserDefaults.standard
        defaults.set(true, forKey: "PPLayoutModeChangedByUser")
        defaults.set(newLayout.rawValue, forKey: "PPUserPreferredLayoutMode")
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        scheduleQuickFilterDismissal(after: delay, expectedMenuID: "layout")
    }

    func toggleQuickFilterMenu(for filterID: String) {
        cancelPendingQuickFilterDismissal()
        let isProviderMenu = filterID == "provider"
            && bridge.sectionSupportsProviderFilter(currentSection)
            && !providerOptions.isEmpty
        let isGroupMenu = currentFilterState.groups.contains(where: { $0.filterID == filterID })
        let isTaxonomyMenu = filterID == "main-kind" || filterID == "sub-kind"
        let isLayoutMenu = filterID == "layout"
        guard !isReplacingContext,
              isProviderMenu || isGroupMenu || isTaxonomyMenu || isLayoutMenu else {
            return
        }
        let nextMenuID = activeQuickFilterMenuID == filterID ? nil : filterID
        let animation: Animation = nextMenuID == nil
            ? .spring(response: 0.20, dampingFraction: 0.95)
            : .spring(response: 0.24, dampingFraction: 0.84)
        performMotion(animation) {
            activeQuickFilterMenuID = nextMenuID
        }
    }

    func dismissQuickFilterMenu(animated: Bool = true) {
        cancelPendingQuickFilterDismissal()
        guard activeQuickFilterMenuID != nil else { return }
        if animated && !storeMotionIsDisabled {
            withAnimation(.spring(response: 0.20, dampingFraction: 0.95)) {
                activeQuickFilterMenuID = nil
            }
        } else {
            var transaction = Transaction()
            transaction.animation = nil
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                activeQuickFilterMenuID = nil
            }
        }
    }

    private var storeMotionIsDisabled: Bool {
        UIAccessibility.isReduceMotionEnabled
            || UIAccessibility.isSwitchControlRunning
            || UIAccessibility.isVoiceOverRunning
    }

    private func performMotion(
        _ animation: Animation,
        _ updates: () -> Void
    ) {
        if storeMotionIsDisabled {
            updates()
        } else {
            withAnimation(animation, updates)
        }
    }

    private func cancelPendingQuickFilterDismissal() {
        quickFilterDismissWorkItem?.cancel()
        quickFilterDismissWorkItem = nil
        quickFilterMenuSessionToken &+= 1
    }

    private func scheduleQuickFilterDismissal(
        after delay: TimeInterval,
        expectedMenuID: String? = nil
    ) {
        cancelPendingQuickFilterDismissal()
        guard activeQuickFilterMenuID != nil else { return }
        guard delay > 0, !storeMotionIsDisabled else {
            dismissQuickFilterMenu()
            return
        }
        let token = quickFilterMenuSessionToken
        let targetMenuID = expectedMenuID ?? activeQuickFilterMenuID
        let work = DispatchWorkItem { [weak self] in
            guard let self,
                  self.quickFilterMenuSessionToken == token,
                  self.activeQuickFilterMenuID != nil,
                  (targetMenuID == nil || self.activeQuickFilterMenuID == targetMenuID) else {
                return
            }
            self.quickFilterDismissWorkItem = nil
            self.dismissQuickFilterMenu()
        }
        quickFilterDismissWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    func quickFilterOptions(for filterID: String) -> [PPFilterOption] {
        let state = currentFilterState
        guard let group = state.group(forID: filterID) else { return [] }
        return filterOptions(for: group, in: state)
    }

    func filterOptions(for group: PPFilterGroup, in state: PPFilterState) -> [PPFilterOption] {
        guard group.filterID == PPFilterIDMedicineCategory else { return group.options }
        let medicineGroup = state.value(forFilterID: PPFilterIDMedicineGroup)
        if medicineGroup == PPFilterMedicineGroup.veterinaryMedicines.rawValue {
            return group.options.filter { $0.value == 0 || (1...12).contains($0.value) }
        }
        if medicineGroup == PPFilterMedicineGroup.petCare.rawValue {
            return group.options.filter { $0.value == 0 || (13...22).contains($0.value) }
        }
        return group.options
    }

    func beginFilterEditing() {
        dismissQuickFilterMenu()
        guard !isReplacingContext else { return }
        filterDraft = currentFilterState.copy() as? PPFilterState
        updateFilterPreview()
        activeSheet = .filters
    }

    func beginCategoryEditing() {
        dismissQuickFilterMenu()
        guard !isReplacingContext else { return }
        categoryDraftMainKindID = bridge.currentMainKindID
        categoryDraftSubKindID = bridge.currentSubKindID
        normalizeCategoryDraftSubKind()
        activeSheet = .category
    }

    func cancelCategoryEditing() {
        categoryDraftMainKindID = bridge.currentMainKindID
        categoryDraftSubKindID = bridge.currentSubKindID
        activeSheet = nil
    }

    func selectCategoryMainKind(_ choice: PPMarketplaceMainKindChoice) {
        guard categoryDraftMainKindID != choice.id else { return }
        performMotion(.spring(response: 0.24, dampingFraction: 0.86)) {
            categoryDraftMainKindID = choice.id
            normalizeCategoryDraftSubKind()
        }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    func selectCategorySubKind(_ choice: PPMarketplaceSubKindChoice) {
        guard categoryDraftSubKindID != choice.id,
              categoryDraftSubKindChoices.contains(where: {
                  $0.id == choice.id
              }) else { return }
        performMotion(.spring(response: 0.24, dampingFraction: 0.86)) {
            categoryDraftSubKindID = choice.id
        }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    func applyMainKindShortcut(_ choice: PPMarketplaceMainKindChoice) {
        let compatibleSubKindID: Int
        if choice.id != 0,
           bridge.subKindOptions(mainKindIdentifier: choice.id).contains(
                where: { $0.identifier == currentSubKindID }
           ) {
            compatibleSubKindID = currentSubKindID
        } else {
            compatibleSubKindID = 0
        }
        applyCategorySelection(
            mainKindID: choice.id,
            subKindID: compatibleSubKindID
        )
    }

    func applySubKindShortcut(_ choice: PPMarketplaceSubKindChoice) {
        guard subKindChoices.contains(where: { $0.id == choice.id }) else {
            return
        }
        applyCategorySelection(
            mainKindID: currentMainKindID,
            subKindID: choice.id
        )
    }

    func clearCategoryDraft() {
        performMotion(.spring(response: 0.24, dampingFraction: 0.86)) {
            categoryDraftMainKindID = 0
            categoryDraftSubKindID = 0
        }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    func applyCategoryDraft() {
        normalizeCategoryDraftSubKind()
        let nextMainKindID = categoryDraftMainKindID
        let nextSubKindID = categoryDraftSubKindID
        activeSheet = nil

        applyCategorySelection(
            mainKindID: nextMainKindID,
            subKindID: nextSubKindID
        )
    }

    private func applyCategorySelection(
        mainKindID nextMainKindID: Int,
        subKindID nextSubKindID: Int
    ) {
        guard !isReplacingContext else { return }
        guard mainKindChoices.contains(where: { $0.id == nextMainKindID }) else {
            return
        }
        let validSubKind = nextSubKindID == 0 || (
            nextMainKindID != 0 &&
            bridge.subKindOptions(
                mainKindIdentifier: nextMainKindID
            ).contains(where: { $0.identifier == nextSubKindID })
        )
        guard validSubKind else { return }
        guard nextMainKindID != bridge.currentMainKindID ||
                nextSubKindID != bridge.currentSubKindID else {
            return
        }

        allowsEmptyAdsFallback = true
        selectedProviderIDs.removeAll()
        selectedProviderID = nil
        providerOptions = []
        updateErrorMessage = nil
        prepareBridgeContentTransition(.refinement)
        categoryApplyAction(nextMainKindID, nextSubKindID)
        UISelectionFeedbackGenerator().selectionChanged()
    }

    func cancelFilterEditing() {
        filterDraft = nil
        activeSheet = nil
    }

    private func synchronizeMedicineFilters(in state: PPFilterState, changedGroupID: String, newValue: Int) {
        if changedGroupID == PPFilterIDMedicineGroup {
            if let catGroup = state.group(forID: PPFilterIDMedicineCategory) {
                let catVal = catGroup.selectedValue
                if newValue == PPFilterMedicineGroup.veterinaryMedicines.rawValue && (catVal >= 13 && catVal <= 22) {
                    catGroup.selectedValue = 0
                } else if newValue == PPFilterMedicineGroup.petCare.rawValue && (catVal >= 1 && catVal <= 12) {
                    catGroup.selectedValue = 0
                }
            }
        } else if changedGroupID == PPFilterIDMedicineCategory {
            if let medGroup = state.group(forID: PPFilterIDMedicineGroup) {
                if newValue >= 1 && newValue <= 12 && medGroup.selectedValue == PPFilterMedicineGroup.petCare.rawValue {
                    medGroup.selectedValue = PPFilterMedicineGroup.veterinaryMedicines.rawValue
                } else if newValue >= 13 && newValue <= 22 && medGroup.selectedValue == PPFilterMedicineGroup.veterinaryMedicines.rawValue {
                    medGroup.selectedValue = PPFilterMedicineGroup.petCare.rawValue
                }
            }
        }
    }

    func selectFilterOption(groupID: String, value: Int) {
        guard let draft = filterDraft,
              let group = draft.groups.first(where: { $0.filterID == groupID }),
              group.selectedValue != value else {
            return
        }
        performMotion(.spring(response: 0.24, dampingFraction: 0.86)) {
            objectWillChange.send()
            group.selectedValue = value
            synchronizeMedicineFilters(in: draft, changedGroupID: groupID, newValue: value)
            // Sort changes order only. A new result snapshot still refreshes the draft count.
            if groupID != PPFilterIDSort { updateFilterPreview() }
        }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    func applyQuickFilter(groupID: String, value: Int, dismissAfter delay: TimeInterval = 0) {
        guard !isReplacingContext,
              let state = currentFilterState.copy() as? PPFilterState,
              let group = state.groups.first(where: { $0.filterID == groupID }) else {
            dismissQuickFilterMenu()
            return
        }
        guard group.selectedValue != value else {
            scheduleQuickFilterDismissal(after: min(delay, 0.06), expectedMenuID: groupID)
            return
        }
        group.selectedValue = value
        synchronizeMedicineFilters(in: state, changedGroupID: groupID, newValue: value)
        pendingCellEntranceWave = true
        bridge.applyFilter(state, section: currentSection)
        performMotion(.spring(response: 0.28, dampingFraction: 0.86)) {
            objectWillChange.send()
            setContentTransitionIntent(.refinement)
            contentRevision &+= 1
        }
        UISelectionFeedbackGenerator().selectionChanged()
        scheduleQuickFilterDismissal(after: delay, expectedMenuID: groupID)
    }

    func resetFilterDraft() {
        performMotion(.spring(response: 0.24, dampingFraction: 0.86)) {
            filterDraft?.resetAll()
            objectWillChange.send()
            updateFilterPreview()
        }
    }

    func applyFilterDraft() {
        guard !isReplacingContext, let draft = filterDraft else { return }
        activeSheet = nil
        filterDraft = nil
        pendingCellEntranceWave = true
        setContentTransitionIntent(.refinement)
        contentRevision &+= 1
        UISelectionFeedbackGenerator().selectionChanged()
        bridge.applyFilter(draft, section: currentSection)
    }

    func clearAllFilters() {
        dismissQuickFilterMenu()
        guard !isReplacingContext,
              let state = currentFilterState.copy() as? PPFilterState else {
            return
        }
        state.resetAll()
        selectedProviderIDs[currentSection.rawValue] = nil
        selectedProviderID = nil
        pendingCellEntranceWave = true
        setContentTransitionIntent(.refinement)
        contentRevision &+= 1
        UISelectionFeedbackGenerator().selectionChanged()
        bridge.applyFilter(state, section: currentSection)
    }

    func presentProviderFilter() {
        dismissQuickFilterMenu()
        guard !isReplacingContext,
              bridge.sectionSupportsProviderFilter(currentSection),
              !providerOptions.isEmpty else {
            return
        }
        activeSheet = .providers
    }

    func selectProvider(_ providerID: String?, dismissAfter delay: TimeInterval = 0) {
        guard !isReplacingContext else {
            dismissQuickFilterMenu()
            return
        }
        guard selectedProviderID != providerID else {
            activeSheet = nil
            scheduleQuickFilterDismissal(after: min(delay, 0.06), expectedMenuID: "provider")
            return
        }
        performMotion(.spring(response: 0.28, dampingFraction: 0.86)) {
            selectedProviderIDs[currentSection.rawValue] = providerID
            selectedProviderID = providerID
            if providerOptions.contains(where: { $0.itemCount == 0 }) {
                providerOptions.removeAll { $0.itemCount == 0 && $0.providerID != providerID }
            }
            activeSheet = nil
            setContentTransitionIntent(.refinement)
            rebuildPresentedRecords()
            contentRevision &+= 1
            cellEntranceWave &+= 1
            rebuildNavigationContext()
        }
        UISelectionFeedbackGenerator().selectionChanged()
        scheduleQuickFilterDismissal(after: delay, expectedMenuID: "provider")
    }

    func dismissActiveSheet() {
        if activeSheet == .filters {
            filterDraft = nil
        }
        if activeSheet == .category {
            categoryDraftMainKindID = bridge.currentMainKindID
            categoryDraftSubKindID = bridge.currentSubKindID
        }
        activeSheet = nil
    }

    func sheetDidDismiss() {
        filterDraft = nil
        categoryDraftMainKindID = bridge.currentMainKindID
        categoryDraftSubKindID = bridge.currentSubKindID
    }

    func openSearch() {
        // Search is an external route. The retained bridge remains the sole
        // owner of the active Main Kind/Subkind while it is presented.
        searchAction()
    }

    func goBack() {
        bridge.goBack()
    }

    func openCart() {
        bridge.openCart()
    }

    func dismissUpdateError() {
        updateErrorMessage = nil
    }

    func refreshPresentationState(includeContext: Bool? = nil) {
        let nextMainKindTitle = bridge.currentMainKindTitle
        let nextSubKindTitle = bridge.currentSubKindTitle
        let nextAccentColor = bridge.accentColor
        let nextUsesBrandAccent = bridge.isUsingBrandAccent
        let nextCartItemCount = bridge.cartItemCount
        let nextBottomClearance = max(0, bridge.bottomNavigationClearance)
        let shouldRefreshContext = includeContext ?? (
            !isReplacingContext && !bridgeContextCommitPending
        )

        if shouldRefreshContext {
            if currentMainKindTitle != nextMainKindTitle {
                currentMainKindTitle = nextMainKindTitle
            }
            if currentSubKindTitle != nextSubKindTitle {
                currentSubKindTitle = nextSubKindTitle
            }
            if !resolvedAccentColor.isEqual(nextAccentColor) {
                resolvedAccentColor = nextAccentColor
            }
            if usesBrandAccent != nextUsesBrandAccent {
                usesBrandAccent = nextUsesBrandAccent
            }
            rebuildNavigationContext(allowPendingCommit: includeContext == true)
        }
        if cartItemCount != nextCartItemCount {
            cartItemCount = nextCartItemCount
        }
        if abs(bottomClearance - nextBottomClearance) > 0.5 {
            bottomClearance = nextBottomClearance
        }
    }

    /// UIKit can ask for safe-area and bottom-surface updates several times in
    /// one layout transaction. Coalesce those callbacks onto the next main
    /// queue turn so ObservableObject never publishes from SwiftUI's render
    /// pass.
    func schedulePresentationStateRefresh() {
        guard !presentationStateRefreshScheduled else { return }
        presentationStateRefreshScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.presentationStateRefreshScheduled = false
            self.refreshPresentationState()
        }
    }

    private func bindBridge() {
        bridge.itemsDidChange = { [weak self] in
            Task { @MainActor in
                self?.consumeBridgeState()
            }
        }
        bridge.itemsDidAppend = { [weak self] _ in
            Task { @MainActor in
                self?.isAppendingBridgeItems = true
                self?.consumeBridgeState()
            }
        }
        bridge.loadingDidFail = { [weak self] error in
            Task { @MainActor in
                self?.consume(error: error)
            }
        }
        bridge.initialContentDidLoad = { [weak self] in
            Task { @MainActor in
                self?.didLoadContent = true
            }
        }
        bridge.providerIdentitiesDidChange = { [weak self] in
            Task { @MainActor in self?.scheduleProviderIdentityRefresh() }
        }
        bridge.presentationStateDidChange = { [weak self] in
            Task { @MainActor in
                self?.schedulePresentationStateRefresh()
            }
        }
    }

    private func scheduleProviderIdentityRefresh() {
        // A section switch restores its shop before results arrive. Never reconcile
        // that selection against the temporary empty list or the previous section.
        guard !bridgeContextCommitPending, !bridge.isLoading, !rawItems.isEmpty else { return }
        if scrollInteractionActive {
            providerIdentityRefreshPending = true
            return
        }
        guard !providerIdentityRefreshScheduled else { return }
        providerIdentityRefreshScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            guard let self else { return }
            self.providerIdentityRefreshScheduled = false
            guard !self.bridgeContextCommitPending, !self.bridge.isLoading,
                  !self.rawItems.isEmpty else { return }
            if self.scrollInteractionActive {
                self.providerIdentityRefreshPending = true
                return
            }
            self.rebuildProviderOptions()
            self.rebuildNavigationContext()
        }
    }

    private func installObservers() {
        let center = NotificationCenter.default
        observerTokens.append(center.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.cancelMarketplacePrefetch() }
        })
        // A branch transition invalidates the old card snapshots. Refresh
        // again when the new branch inventory is confirmed, even for A → A.
        for name in ["PPStoreBranchDidChangeNotification", "PPStoreBranchInventoryDidUpdateNotification"] {
            observerTokens.append(center.addObserver(
                forName: Notification.Name(name), object: nil, queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    guard let self, self.bridge.sectionSupportsProviderFilter(self.currentSection) else { return }
                    self.needsBranchRefresh = true
                    self.bridge.refreshPresentationState()
                    self.refreshBranchWhenIdle()
                }
            })
        }
        let names = [
            "CartUpdated",
            "PPMarketplaceAccentColorPreferenceDidChangeNotification",
            UIApplication.willEnterForegroundNotification.rawValue,
            UIApplication.didBecomeActiveNotification.rawValue
        ]
        observerTokens.append(contentsOf: names.map { name in
            center.addObserver(
                forName: Notification.Name(name),
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.bridge.refreshPresentationState()
                }
            }
        })
        observerTokens.append(
            center.addObserver(
                forName: Notification.Name("PPAdDidFinishUploadNotification"),
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    guard let self, self.currentSection.rawValue == 0 else {
                        return
                    }
                    guard !self.bridge.isLoading,
                          !self.isReplacingContext else { return }
                    self.bridge.reload()
                }
            }
        )
    }

    private var needsBranchRefresh = false

    private func refreshBranchWhenIdle() {
        guard needsBranchRefresh, !bridge.isLoading, !isReplacingContext else { return }
        needsBranchRefresh = false
        if bridge.sectionSupportsProviderFilter(currentSection) { bridge.reload() }
    }

    private func consumeBridgeState() {
        let isAppend = isAppendingBridgeItems
        isAppendingBridgeItems = false
        let previousSection = currentSection.rawValue
        let incomingItems = bridge.items

        if bridge.isLoading && incomingItems.isEmpty {
            // A context change intentionally clears the bridge before its next
            // payload arrives. Keep the existing result geometry in place so a
            // deeply scrolled Species/Breed change neither jumps nor strands
            // the pinned dock beyond a suddenly-short loading subtree.
            if records.isEmpty {
                rawItems = []
                loadState = .loading
            } else {
                isRefreshing = true
                loadState = .content
            }
            return
        }

        bridgeContextCommitPending = false
        if previousSection != bridge.currentSection.rawValue { currentSection = bridge.currentSection }
        if previousSection != currentSection.rawValue {
            selectedProviderID = selectedProviderIDs[currentSection.rawValue]
            providerOptions = []
            layout = PPMarketplaceLayout.resolved(sectionRawValue: currentSection.rawValue)
        }
        refreshPresentationState(includeContext: true)

        if switchFromEmptyAdsIfNeeded() {
            return
        }

        let shouldAdvanceEntranceWave = !isAppend && (
            pendingCellEntranceWave
            || awaitsBridgeContentTransition
            || !didLoadContent
        )
        let delaysInteractionUnlock = isReplacingContext

        let commitUpdates = {
            self.rawItems = incomingItems
            self.rebuildProviderOptions()
            self.rebuildPresentedRecords()
            if self.filterDraft != nil { self.updateFilterPreview() }
            // The bridge first publishes an intentional empty loading snapshot and
            // later publishes the replacement payload. Commit the visual content
            // transition only for that completed payload; committing on the empty
            // snapshot can strand a retained ScrollView offset beyond its content.
            self.commitBridgeContentTransitionIfNeeded()
            if shouldAdvanceEntranceWave {
                self.pendingCellEntranceWave = false
                self.cellEntranceWave &+= 1
            }
            self.isRefreshing = false
            self.didLoadContent = true
            self.updateErrorMessage = nil
            self.loadState = self.records.isEmpty ? .empty : .content
        }

        if shouldAdvanceEntranceWave {
            performMotion(resolvedPayloadCommitAnimation, commitUpdates)
        } else {
            commitUpdates()
        }

        let committedRevision = contentRevision
        if records.isEmpty {
            emitEmptyStateIfNeeded()
        } else {
            lastEmptyContextSignature = nil
        }
        if delaysInteractionUnlock {
            // Allow reused universal-card StateObjects and the scroll geometry
            // marker one main turn to consume the completed payload before
            // result actions become available again.
            DispatchQueue.main.async { [weak self] in
                guard let self,
                      self.contentRevision == committedRevision else { return }
                self.isReplacingContext = false
                self.contentTransitionIntent = .initial
                self.refreshBranchWhenIdle()
            }
        } else {
            isReplacingContext = false
            contentTransitionIntent = .initial
            refreshBranchWhenIdle()
        }
    }

    private func switchFromEmptyAdsIfNeeded() -> Bool {
        guard allowsEmptyAdsFallback,
              bridge.hasLoadedEmptyAds,
              let accessories = PPMarketplaceSectionDescriptor.all.first(where: {
                  $0.section == .accessories
              }) else { return false }

        allowsEmptyAdsFallback = false
        activeSheet = nil
        filterDraft = nil
        isRefreshing = false
        // Reuse the normal section transition before publishing an Ads empty
        // state. The bridge retains category/breed and restores section filters.
        switchSection(accessories, userInitiated: false)
        return true
    }

    private func consume(error: Error) {
        _ = error
        let failedContextReplacement = bridgeContextCommitPending
        bridgeContextCommitPending = false
        isRefreshing = false
        isReplacingContext = false
        contentTransitionIntent = .initial
        commitBridgeContentTransitionIfNeeded()
        let isOffline = !bridge.isNetworkAvailable
        let message = PPMarketplaceText.localized(
            isOffline
                ? "marketplace_offline_message"
                : "marketplace_error_message"
        )
        if failedContextReplacement {
            // The bridge has already committed the requested Species/Breed or
            // section as its query authority. Do not leave old cards and menu
            // checkmarks under that new live context after a failed fetch.
            currentSection = bridge.currentSection
            selectedProviderID = selectedProviderIDs[currentSection.rawValue]
            providerOptions = []
            rawItems = []
            records = []
            refreshPresentationState(includeContext: true)
            didLoadContent = true
            updateErrorMessage = nil
            loadState = isOffline ? .offline(message) : .failed(message)
            return
        }
        if !records.isEmpty {
            updateErrorMessage = message
            loadState = .content
            // The retained list may have received profile changes while
            // loading suppressed callbacks. Reconcile locally after scrolling.
            if bridge.sectionSupportsProviderFilter(currentSection) {
                scheduleProviderIdentityRefresh()
            }
            return
        }
        loadState = isOffline ? .offline(message) : .failed(message)
    }

    private func rebuildProviderOptions() {
        guard bridge.sectionSupportsProviderFilter(currentSection) else {
            providerOptions = []
            selectedProviderID = nil
            return
        }
        var nextOptions = bridge.providerOptions(items: rawItems, section: currentSection)
        // A draft can legitimately match nothing at this shop. Keep the shop
        // selected until the shopper changes it or the unfiltered feed loses it.
        if let selectedProviderID,
           bridge.activeFilterCount(for: currentSection) > 0,
           !nextOptions.contains(where: { $0.providerID == selectedProviderID }) {
            let previous = providerOptions.first { $0.providerID == selectedProviderID }
            let title = previous?.title ?? bridge.navigationContext(
                for: currentSection, selectedProviderID: selectedProviderID
            ).subtitle
            nextOptions.append(PPMarketplaceProviderOption(
                providerID: selectedProviderID,
                title: title,
                photoURL: previous?.photoURL,
                itemCount: 0
            ))
        }
        if nextOptions.count != providerOptions.count || !zip(nextOptions, providerOptions).allSatisfy({ pair in
            pair.0.providerID == pair.1.providerID && pair.0.title == pair.1.title &&
            pair.0.photoURL == pair.1.photoURL && pair.0.itemCount == pair.1.itemCount
        }) {
            providerOptions = nextOptions
        }
        if let selectedProviderID,
           !providerOptions.contains(where: { $0.providerID == selectedProviderID }) {
            selectedProviderIDs[currentSection.rawValue] = nil
            self.selectedProviderID = nil
            rebuildNavigationContext()
        }
    }

    private func rebuildPresentedRecords() {
        cancelMarketplacePrefetch()
        let presented = bridge.items(
            rawItems,
            matchingProviderID: selectedProviderID
        )
        var duplicateCounts: [String: Int] = [:]
        records = presented.enumerated().map { index, viewModel in
            let baseID: String
            if let modelID = viewModel.modelID, !modelID.isEmpty {
                baseID = [
                    String(currentSection.rawValue),
                    String(currentMainKindID),
                    String(currentSubKindID),
                    modelID
                ].joined(separator: "|")
            } else {
                baseID = [
                    String(currentSection.rawValue),
                    String(currentMainKindID),
                    String(currentSubKindID),
                    "index",
                    String(index)
                ].joined(separator: "|")
            }
            let duplicateIndex = duplicateCounts[baseID, default: 0]
            duplicateCounts[baseID] = duplicateIndex + 1
            let stableID = duplicateIndex == 0
                ? baseID
                : "\(baseID)|\(duplicateIndex)"
            return PPMarketplaceItemRecord(
                id: stableID,
                viewModel: viewModel,
                section: currentSection,
                ordinal: index
            )
        }
        if !bridge.isLoading {
            loadState = records.isEmpty ? .empty : .content
        }
    }

    private func updateFilterPreview() {
        let count = filterDraft.map {
            bridge.previewResultCount(for: $0, matchingProviderID: selectedProviderID)
        } ?? records.count
        if count != filterPreviewCount { filterPreviewCount = count }
    }

    private func normalizeCategoryDraftSubKind() {
        guard categoryDraftSubKindChoices.contains(where: {
            $0.id == categoryDraftSubKindID
        }) else {
            categoryDraftSubKindID = 0
            return
        }
    }

    private func setContentTransitionIntent(
        _ intent: PPMarketplaceContentTransitionIntent
    ) {
        contentTransitionIntent = intent
        contentPresentationIntent = intent
    }

    private var resolvedPayloadCommitAnimation: Animation {
        switch contentPresentationIntent {
        case .sectionChange(_), .navigation(_):
            return .spring(response: 0.36, dampingFraction: 0.86)
        case .refinement:
            return .spring(response: 0.34, dampingFraction: 0.88)
        case .initial:
            return .spring(response: 0.40, dampingFraction: 0.86)
        }
    }

    private func prepareBridgeContentTransition(
        _ intent: PPMarketplaceContentTransitionIntent
    ) {
        cancelMarketplacePrefetch()
        setContentTransitionIntent(intent)
        awaitsBridgeContentTransition = true
        bridgeContextCommitPending = true
        providerIdentityRefreshPending = false
        pendingCellEntranceWave = true
        isReplacingContext = true
        if records.isEmpty {
            loadState = .loading
        } else {
            isRefreshing = true
            loadState = .content
        }
    }

    private func commitBridgeContentTransitionIfNeeded() {
        guard awaitsBridgeContentTransition else { return }
        awaitsBridgeContentTransition = false
        contentRevision &+= 1
    }

    private func emitEmptyStateIfNeeded() {
        let selectedFilterSignature = currentFilterState.groups
            .sorted { $0.filterID < $1.filterID }
            .map { "\($0.filterID)=\($0.selectedValue)" }
            .joined(separator: ",")
        let signature = [
            String(currentSection.rawValue),
            String(currentMainKindID),
            String(currentSubKindID),
            selectedProviderID ?? "all",
            selectedFilterSignature
        ].joined(separator: "|")
        guard signature != lastEmptyContextSignature else { return }
        lastEmptyContextSignature = signature
        bridge.screenDidShowEmptyState()
    }

    private func rebuildNavigationContext(allowPendingCommit: Bool = false) {
        guard allowPendingCommit || !bridgeContextCommitPending else { return }
        let next = bridge.navigationContext(
            for: currentSection,
            selectedProviderID: selectedProviderID
        )
        guard navigationContext.title != next.title ||
                navigationContext.subtitle != next.subtitle ||
                navigationContext.systemImageName != next.systemImageName ||
                navigationContext.accessibilityLabel != next.accessibilityLabel else {
            return
        }
        navigationContext = next
    }
}
