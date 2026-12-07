import Combine
import SwiftUI
import UIKit

enum PPProviderStorefrontL10n {
    static func text(_ key: String) -> String {
        Language.get(key, alter: key) ?? NSLocalizedString(key, comment: "")
    }

    static func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(
            format: text(key),
            locale: Locale(identifier: Language.currentLanguageCode() ?? "ar"),
            arguments: arguments
        )
    }
}

@MainActor
final class PPProviderCompaniesStore: ObservableObject {
    enum DiscoveryMode: String, CaseIterable, Identifiable {
        case recommended
        case featured
        case topSellers
        case newest

        var id: String { rawValue }

        var titleKey: String {
            switch self {
            case .recommended: return "provider_companies_discovery_recommended"
            case .featured: return "provider_companies_discovery_featured"
            case .topSellers: return "provider_companies_discovery_top_sellers"
            case .newest: return "provider_companies_discovery_newest"
            }
        }

        var symbolName: String {
            switch self {
            case .recommended: return "sparkles"
            case .featured: return "checkmark.seal.fill"
            case .topSellers: return "chart.line.uptrend.xyaxis"
            case .newest: return "clock.fill"
            }
        }
    }

    enum Phase: Equatable {
        case loading
        case loaded
        case empty
        case failed
    }

    @Published private(set) var records: [PPProviderStorefrontProviderRecord] = []
    @Published var searchQuery = ""
    @Published var discoveryMode: DiscoveryMode = .recommended
    @Published var selectedBrowseCategoryID: Int?
    @Published var prefersCompactLayout = false
    @Published private(set) var phase: Phase = .loading
    @Published private var favorites = Set<String>()

    private(set) var categoryIdentifier = "marketplace"
    private(set) var categoryTitleKey: String?
    private(set) var categorySubtitleKey: String?
    private var loadToken = UUID()

    var isPharmacy: Bool {
        categoryIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased() == "pharmacy"
    }

    var categoryTitle: String {
        isPharmacy
            ? PPProviderStorefrontL10n.text("provider_pharmacies_title")
            : PPProviderStorefrontL10n.text("provider_marketplace_title")
    }

    var categorySupportText: String {
        isPharmacy
            ? PPProviderStorefrontL10n.text("provider_pharmacies_subtitle")
            : PPProviderStorefrontL10n.text("provider_marketplace_subtitle")
    }

    var visibleRecords: [PPProviderStorefrontProviderRecord] {
        var candidates = records
        let query = normalized(searchQuery)
        if !query.isEmpty {
            candidates = candidates.filter { record in
                [record.displayName, record.aboutText, record.cityText]
                    .map(normalized)
                    .contains { $0.contains(query) }
            }
        }

        if let selectedBrowseCategoryID {
            let categoryIDs = browseCategoryIDs(for: selectedBrowseCategoryID)
            candidates = candidates.filter { record in
                record.items.contains { item in
                    categoryIDs.contains(item.petMainCategoryID) &&
                    !item.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                }
            }
        }

        if discoveryMode == .featured {
            candidates = candidates.filter(\.verified)
        }

        return candidates.sorted(by: isOrderedBefore)
    }

    var hasActiveFilter: Bool {
        !normalized(searchQuery).isEmpty ||
        discoveryMode == .featured ||
        selectedBrowseCategoryID != nil
    }

    func selectBrowseCategory(_ categoryID: Int) {
        selectedBrowseCategoryID = selectedBrowseCategoryID == categoryID ? nil : categoryID
    }

    func browseCategoryIDs(for categoryID: Int) -> Set<Int> {
        switch categoryID {
        case 1:
            return [1, 11]
        case 8:
            return [8, 12]
        default:
            return [categoryID]
        }
    }

    func configure(
        categoryIdentifier: String,
        categoryTitleKey: String?,
        categorySubtitleKey: String?
    ) {
        let normalizedIdentifier = categoryIdentifier.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        let resolvedIdentifier = normalizedIdentifier.isEmpty
            ? "marketplace"
            : normalizedIdentifier
        let changed = self.categoryIdentifier != resolvedIdentifier

        self.categoryIdentifier = resolvedIdentifier
        self.categoryTitleKey = categoryTitleKey
        self.categorySubtitleKey = categorySubtitleKey
        if changed {
            records = []
            searchQuery = ""
            discoveryMode = .recommended
            selectedBrowseCategoryID = nil
            favorites = []
        }
    }

    func load() {
        let token = UUID()
        loadToken = token
        phase = .loading

        PPProviderStorefrontDataBridge.fetchProviderRecords(
            categoryIdentifier: categoryIdentifier
        ) { [weak self] records, error in
            DispatchQueue.main.async {
                guard let self, self.loadToken == token else { return }
                self.records = records
                if records.isEmpty {
                    self.phase = error == nil ? .empty : .failed
                } else {
                    self.phase = .loaded
                }
            }
        }
    }

    func retry() {
        load()
    }

    func toggleFavorite(for providerID: String) {
        if favorites.contains(providerID) {
            favorites.remove(providerID)
        } else {
            favorites.insert(providerID)
        }
    }

    func isFavorite(_ providerID: String) -> Bool {
        favorites.contains(providerID)
    }

    private func normalized(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            .lowercased()
    }

    private func isOrderedBefore(
        _ left: PPProviderStorefrontProviderRecord,
        _ right: PPProviderStorefrontProviderRecord
    ) -> Bool {
        let leftDate = left.latestCreatedAt as Date? ?? .distantPast
        let rightDate = right.latestCreatedAt as Date? ?? .distantPast

        switch discoveryMode {
        case .newest:
            if leftDate != rightDate { return leftDate > rightDate }
            if left.verified != right.verified { return left.verified }
            if left.productCount != right.productCount {
                return left.productCount > right.productCount
            }
        case .topSellers:
            if left.productCount != right.productCount {
                return left.productCount > right.productCount
            }
            if left.verified != right.verified { return left.verified }
            if leftDate != rightDate { return leftDate > rightDate }
        case .recommended, .featured:
            if left.verified != right.verified { return left.verified }
            if left.productCount != right.productCount {
                return left.productCount > right.productCount
            }
            if leftDate != rightDate { return leftDate > rightDate }
        }

        return left.displayName.localizedCaseInsensitiveCompare(right.displayName) == .orderedAscending
    }
}

// MARK: - Screen View

private struct PPProviderBrowseSuggestion: Identifiable {
    let id: Int
    let titleKey: String
    let symbolName: String
}

// Shared, flat commerce chrome. Matches the Order Details navigation geometry.
struct PPStorefrontControlSurface: ViewModifier {
    var emphasized = false
    @Environment(\.colorSchemeContrast) private var contrast

    init(emphasized: Bool = false) {
        self.emphasized = emphasized
    }

    func body(content: Content) -> some View {
        content
            .background(emphasized ? Color.ppPrimary.opacity(0.10) : Color.ppSurfaceElevated,
                        in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(contrast == .increased ? Color.ppTextSecondary : Color.ppSurfaceBorder,
                                  lineWidth: contrast == .increased ? 1.5 : 1)
            }
    }
}

struct PPProviderCompaniesScreen: View {
    @ObservedObject var store: PPProviderCompaniesStore
    let onOpenStorefront: (PPProviderStorefrontProviderRecord) -> Void
    var onDismiss: (() -> Void)? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var sizeClass
    @FocusState private var searchFocused: Bool

    private var browseSuggestions: [PPProviderBrowseSuggestion] {
        let availableKinds = Set(
            store.records.flatMap { record in
                record.items
                    .filter { !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                    .map { $0.petMainCategoryID }
            }
        )

        let candidates: [PPProviderBrowseSuggestion] = [
            PPProviderBrowseSuggestion(
                id: 5,
                titleKey: "home_species_5_definite",
                symbolName: "cat.fill"
            ),
            PPProviderBrowseSuggestion(
                id: 6,
                titleKey: "home_species_6_definite",
                symbolName: "dog.fill"
            ),
            PPProviderBrowseSuggestion(
                id: 1,
                titleKey: "home_species_1_definite",
                symbolName: "bird.fill"
            ),
            PPProviderBrowseSuggestion(
                id: 7,
                titleKey: "home_species_7_definite",
                symbolName: "fish.fill"
            ),
            PPProviderBrowseSuggestion(
                id: 8,
                titleKey: "community_species_rabbit",
                symbolName: "hare.fill"
            )
        ]

        return candidates.filter { suggestion in
            store.browseCategoryIDs(for: suggestion.id)
                .contains { availableKinds.contains($0) }
        }
    }

    @ViewBuilder
    private var discoverySuggestions: some View {
        let suggestions = browseSuggestions
        if !suggestions.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Color.ppPrimary)
                    Text(PPProviderStorefrontL10n.text("home_nav_search_trending"))
                        .font(.custom("Beiruti-Bold", size: 14, relativeTo: .subheadline))
                        .foregroundStyle(Color.ppTextPrimary)
                    Text(PPProviderStorefrontL10n.text("home_shortcuts_categories_detail"))
                        .font(.custom("Beiruti-Medium", size: 12, relativeTo: .caption))
                        .foregroundStyle(Color.ppTextSecondary)
                }

                PPProviderBrowseCategoryRail(
                    suggestions: suggestions,
                    selection: store.selectedBrowseCategoryID,
                    onSelect: { store.selectBrowseCategory($0) }
                )
                // Expand the scroll viewport, not the surrounding page content.
                // The logical trailing edge is flush in Arabic and English.
                .padding(.horizontal, -PPSpace.base)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(PPProviderStorefrontL10n.text("home_nav_search_trending"))
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                discoveryHeader
                discoveryHub
                content
            }
            .padding(.horizontal, PPSpace.base)
            .padding(.top, PPSpace.sm)
            .padding(.bottom, PPSpace.xl)
            .frame(maxWidth: 1080)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .top, spacing: 0) { navigationHeader }
        .background(Color.ppBackground.ignoresSafeArea())
        .accessibilityIdentifier("providerCompaniesSwiftUIScreen")
    }

    private var navigationHeader: some View {
        HStack(spacing: PPSpace.sm) {
            if let onDismiss = onDismiss {
                Button { searchFocused = false; onDismiss() } label: {
                    Image(systemName: "chevron.backward")
                        .font(.system(size: 17, weight: .bold))
                        .frame(width: 44, height: 44)
                        .ppNavigationControlSurface()
                }
                .buttonStyle(.plain)
                .accessibilityLabel(PPProviderStorefrontL10n.text("Back"))
            }
            Text(store.categoryTitle)
                .font(.custom("Beiruti-Bold", size: 19, relativeTo: .headline))
                .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
                    store.prefersCompactLayout.toggle()
                }
            } label: {
                Image(systemName: store.prefersCompactLayout ? "square.grid.2x2" : "list.bullet")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .ppNavigationControlSurface(fill: store.prefersCompactLayout ? Color.ppPrimary.opacity(0.10) : Color.ppSurfaceElevated, stroke: store.prefersCompactLayout ? Color.ppPrimary.opacity(0.32) : Color.ppSurfaceBorder)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(PPProviderStorefrontL10n.text(store.prefersCompactLayout
                ? "provider_companies_layout_toggle_grid" : "provider_companies_layout_toggle_list"))
            .accessibilityHint(PPProviderStorefrontL10n.text("provider_companies_layout_toggle_hint"))
        }
        .foregroundStyle(Color.ppTextPrimary)
        .padding(.horizontal, PPSpace.base)
        .padding(.vertical, PPSpace.xs)
        .frame(maxWidth: 1080)
        .frame(maxWidth: .infinity)
        .background(Color.ppBackground)
    }

    private var discoveryHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(store.categorySupportText, systemImage: store.isPharmacy ? "cross.case.fill" : "storefront.fill")
                .font(.custom("Beiruti-Medium", size: 14, relativeTo: .subheadline))
                .foregroundStyle(Color.ppTextSecondary)
            Text(PPProviderStorefrontL10n.text(store.isPharmacy ? "provider_atlas_pharmacy_headline" : "provider_atlas_market_headline"))
                .font(.custom("Beiruti-Bold", size: 31, relativeTo: .largeTitle))
                .foregroundStyle(Color.ppTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private var discoveryHub: some View {
        VStack(alignment: .leading, spacing: 12) {
            discoverySuggestions

            HStack(spacing: PPSpace.sm) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color.ppPrimary)
                    .accessibilityHidden(true)

                TextField(
                    PPProviderStorefrontL10n.text("provider_companies_search_placeholder"),
                    text: $store.searchQuery
                )
                .font(.custom("Beiruti-Medium", size: 17, relativeTo: .body))
                .textInputAutocapitalization(.never)
                .disableAutocorrection(true)
                .submitLabel(.search)
                .focused($searchFocused)
                .onSubmit { searchFocused = false }
                .accessibilityLabel(
                    PPProviderStorefrontL10n.text("provider_companies_search_placeholder")
                )

                if !store.searchQuery.isEmpty {
                    Button { store.searchQuery = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(Color.ppTextSecondary)
                            .frame(width: 40, height: 40)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(
                        PPProviderStorefrontL10n.text("marketplace_category_clear")
                    )
                }

                Menu {
                    ForEach(PPProviderCompaniesStore.DiscoveryMode.allCases) { mode in
                        Button {
                            guard store.discoveryMode != mode else { return }
                            UISelectionFeedbackGenerator().selectionChanged()
                            store.discoveryMode = mode
                        } label: {
                            if store.discoveryMode == mode {
                                Label(
                                    PPProviderStorefrontL10n.text(mode.titleKey),
                                    systemImage: "checkmark"
                                )
                            } else {
                                Label(
                                    PPProviderStorefrontL10n.text(mode.titleKey),
                                    systemImage: mode.symbolName
                                )
                            }
                        }
                    }
                } label: {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: "line.3.horizontal.decrease.circle")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(
                                store.hasActiveFilter
                                    ? Color.ppPrimary
                                    : Color.ppTextSecondary
                            )
                            .frame(width: 44, height: 44)

                        if store.hasActiveFilter {
                            Circle()
                                .fill(Color.ppPrimary)
                                .frame(width: 8, height: 8)
                                .overlay {
                                    Circle().stroke(Color.ppSurface, lineWidth: 2)
                                }
                                .offset(x: -3, y: 5)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .menuOrder(.fixed)
                .accessibilityLabel(
                    PPProviderStorefrontL10n.text("filterPPAction")
                )
                .accessibilityValue(
                    store.hasActiveFilter
                        ? PPProviderStorefrontL10n.text(store.discoveryMode.titleKey)
                        : ""
                )
                .accessibilityIdentifier("providerCompanies.discoveryFilterMenu")
            }
            .padding(.leading, 14)
            .padding(.trailing, 6)
            .frame(minHeight: 52)
            .background(
                Color.ppSurface,
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(
                        searchFocused || store.hasActiveFilter
                            ? Color.ppPrimary.opacity(0.42)
                            : Color.ppSurfaceBorder,
                        lineWidth: searchFocused || store.hasActiveFilter ? 1.2 : 1
                    )
            }

            PPProviderDiscoveryFilterRail(selection: $store.discoveryMode)

            if store.phase == .loaded {
                HStack(alignment: .firstTextBaseline) {
                    Text(PPProviderStorefrontL10n.text(
                        store.isPharmacy
                            ? "provider_companies_section_title_pharmacy"
                            : "provider_companies_section_title_marketplace"
                    ))
                    .font(.custom("Beiruti-Bold", size: 19, relativeTo: .headline))
                    .accessibilityAddTraits(.isHeader)

                    Spacer(minLength: 4)

                    Text(PPProviderStorefrontL10n.format(
                        store.isPharmacy
                            ? "provider_companies_count_pharmacy_format"
                            : "provider_companies_count_marketplace_format",
                        store.visibleRecords.count
                    ))
                    .font(.custom("Beiruti-Medium", size: 14, relativeTo: .subheadline))
                    .foregroundStyle(Color.ppTextSecondary)
                }
                .padding(.top, 2)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("providerCompanies.discoveryHub")
    }

    @ViewBuilder
    private var content: some View {
        switch store.phase {
        case .loading:
            state("shippingbox", "provider_companies_loading_title", "provider_companies_loading_subtitle", loading: true)
        case .failed:
            state("wifi.exclamationmark", "provider_companies_error_title", "provider_companies_error_subtitle", actionTitle: "provider_retry", action: store.retry)
        case .empty:
            state(store.isPharmacy ? "cross.case" : "shippingbox",
                  store.isPharmacy ? "provider_companies_empty_title_pharmacy" : "provider_companies_empty_title_marketplace",
                  store.isPharmacy ? "provider_companies_empty_subtitle_pharmacy" : "provider_companies_empty_subtitle_marketplace")
        case .loaded:
            if store.visibleRecords.isEmpty {
                state("magnifyingglass", "provider_companies_no_results_title", "provider_companies_no_results_subtitle",
                      actionTitle: "provider_atlas_reset", action: {
                          store.searchQuery = ""
                          store.discoveryMode = .recommended
                          store.selectedBrowseCategoryID = nil
                      })
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14),
                    count: sizeClass == .regular && !dynamicTypeSize.isAccessibilitySize && !store.prefersCompactLayout ? 2 : 1), spacing: 14) {
                    ForEach(store.visibleRecords, id: \.ownerID) { record in
                        PPProviderCompanySwiftUICard(record: record, isCompact: store.prefersCompactLayout,
                            isFavorite: store.isFavorite(record.ownerID),
                            onFavorite: { store.toggleFavorite(for: record.ownerID) },
                            onOpen: { searchFocused = false; onOpenStorefront(record) })
                    }
                }
            }
        }
    }

    private func state(_ symbol: String, _ title: String, _ subtitle: String, loading: Bool = false,
                       actionTitle: String? = nil, action: (() -> Void)? = nil) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if loading { ProgressView().tint(Color.ppPrimary) }
            else { Image(systemName: symbol).font(.system(size: 26, weight: .medium)).foregroundStyle(Color.ppPrimary) }
            Text(PPProviderStorefrontL10n.text(title))
                .font(.custom("Beiruti-Bold", size: 22, relativeTo: .headline))
            Text(PPProviderStorefrontL10n.text(subtitle))
                .font(.custom("Beiruti-Regular", size: 16, relativeTo: .body))
                .foregroundStyle(Color.ppTextSecondary)
            if let actionTitle, let action {
                Button(action: action) {
                    Text(PPProviderStorefrontL10n.text(actionTitle))
                        .font(.custom("Beiruti-Bold", size: 16, relativeTo: .headline))
                        .frame(minHeight: 44)
                        .padding(.horizontal, 14)
                        .modifier(PPStorefrontControlSurface(emphasized: true))
                }.buttonStyle(.plain)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(PPStorefrontControlSurface())
    }
}

// MARK: - Edge-to-edge species rail

private struct PPProviderBrowseCategoryAnchorKey: PreferenceKey {
    static var defaultValue: [Int: Anchor<CGRect>] { [:] }

    static func reduce(value: inout [Int: Anchor<CGRect>], nextValue: () -> [Int: Anchor<CGRect>]) {
        value.merge(nextValue(), uniquingKeysWith: { _, latest in latest })
    }
}

/// A flat, scrollable category rail with one position-driven indicator.
/// Selection and toggle-to-clear remain owned by the directory store.
private struct PPProviderBrowseCategoryRail: View {
    let suggestions: [PPProviderBrowseSuggestion]
    let selection: Int?
    let onSelect: (Int) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.displayScale) private var displayScale

    private let indicatorHeight: CGFloat = 3

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: PPSpace.xs) {
                    ForEach(suggestions) { suggestion in
                        category(suggestion)
                            .id(suggestion.id)
                    }
                }
                // Preserve the initial leading alignment; no trailing content inset.
                .padding(.leading, PPSpace.base)
                .overlayPreferenceValue(PPProviderBrowseCategoryAnchorKey.self) { anchors in
                    indicator(anchors)
                }
            }
            .onChange(of: selection) { id in
                guard let id, suggestions.contains(where: { $0.id == id }) else { return }
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) {
                    proxy.scrollTo(id)
                }
            }
        }
        .background(alignment: .bottom) {
            Rectangle()
                .fill(contrast == .increased ? Color.ppTextSecondary : Color.ppSeparator.opacity(0.65))
                .frame(height: contrast == .increased ? 2 : 1 / max(displayScale, 1))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .accessibilityIdentifier("providerCompanies.browseCategoryRail")
    }

    private func category(_ suggestion: PPProviderBrowseSuggestion) -> some View {
        let selected = selection == suggestion.id

        return Button {
            onSelect(suggestion.id)
            UISelectionFeedbackGenerator().selectionChanged()
        } label: {
            HStack(spacing: PPSpace.xs) {
                Image(systemName: suggestion.symbolName)
                    .font(.system(size: 15, weight: .semibold))
                    .accessibilityHidden(true)

                Text(PPProviderStorefrontL10n.text(suggestion.titleKey))
                    .font(.custom("Beiruti-Bold", size: 15, relativeTo: .subheadline))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(selected ? Color.ppAccentText : Color.ppTextSecondary)
            .padding(.horizontal, PPSpace.md)
            .padding(.bottom, indicatorHeight + PPSpace.xxs)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .anchorPreference(key: PPProviderBrowseCategoryAnchorKey.self, value: .bounds) {
            [suggestion.id: $0]
        }
        .accessibilityLabel(PPProviderStorefrontL10n.text(suggestion.titleKey))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("providerCompanies.browseCategory.\(suggestion.id)")
    }

    private func indicator(_ anchors: [Int: Anchor<CGRect>]) -> some View {
        GeometryReader { proxy in
            if let selection, let anchor = anchors[selection] {
                let bounds = proxy[anchor]
                Capsule(style: .continuous)
                    .fill(contrast == .increased ? Color.ppTextPrimary : Color.ppAccentText)
                    .frame(width: max(0, bounds.width - PPSpace.md), height: indicatorHeight)
                    .position(x: bounds.midX, y: proxy.size.height - indicatorHeight / 2)
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.82), value: selection)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Unified discovery filter
/// One native horizontal control. The directory store remains the sole
/// owner of filter/sort semantics; this view only presents the selection.
private struct PPProviderDiscoveryFilterRail: View {
    typealias Mode = PPProviderCompaniesStore.DiscoveryMode
    @Binding var selection: Mode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(PPProviderCompaniesStore.DiscoveryMode.allCases) { mode in
                        segment(mode)
                            .id(mode.id)
                    }
                }
                .padding(4)
            }
            .onAppear {
                if selection != .recommended {
                    proxy.scrollTo(selection.id, anchor: .center)
                }
            }
            .onChange(of: selection) { mode in
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
                    proxy.scrollTo(mode.id, anchor: .center)
                }
            }
        }
        .background(Color.ppSurfaceElevated,
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(contrast == .increased ? Color.ppTextSecondary : Color.ppSurfaceBorder,
                              lineWidth: contrast == .increased ? 1.5 : 1)
                .allowsHitTesting(false)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("providerCompanies.smartFilter")
    }

    private func segment(_ mode: Mode) -> some View {
        let selected = selection == mode
        return Button {
            guard selection != mode else { return }
            UISelectionFeedbackGenerator().selectionChanged()
            selection = mode
        } label: {
            HStack(spacing: 6) {
                Image(systemName: mode.symbolName)
                    .font(.system(size: 13, weight: .semibold))
                    .accessibilityHidden(true)
                Text(PPProviderStorefrontL10n.text(mode.titleKey))
                    .font(.custom("Beiruti-Bold", size: 15, relativeTo: .subheadline))
                    .fixedSize(horizontal: true, vertical: false)
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .bold))
                        .accessibilityHidden(true)
                }
            }
            .foregroundStyle(selected ? Color.white : Color.ppTextPrimary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(minWidth: 44, minHeight: 44)
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(selected ? Color.ppPrimaryDarker : Color.clear)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: selected)
            }
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(PPProviderStorefrontL10n.text(mode.titleKey))
        .accessibilityHint(PPProviderStorefrontL10n.text("provider_companies_discovery_hint"))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("providerCompanies.smartFilter.\(mode.id)")
    }
}

// MARK: - Provider atlas: identity, real catalog preview, explicit entry
private struct PPProviderCompanySwiftUICard: View {
    let record: PPProviderStorefrontProviderRecord
    let isCompact: Bool
    let isFavorite: Bool
    let onFavorite: () -> Void
    let onOpen: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var isMedicineProvider: Bool { record.items.first?.isPetMedicine == true }
    private var symbol: String { isMedicineProvider ? "cross.case.fill" : "storefront.fill" }
    private var countText: String {
        PPProviderStorefrontL10n.format(isMedicineProvider ? "provider_storefront_items_count_pharmacy_format" : "provider_storefront_items_count_marketplace_format", record.productCount)
    }
    private var previewItems: [PetAccessory] {
        let candidates = record.items.filter {
            !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        guard candidates.count > 1 else { return candidates }

        var selected: [PetAccessory] = []
        var buckets = Set<String>()

        // Prefer one real catalogue item per pet/category lane so the storefront
        // preview communicates breadth instead of repeating the first three rows.
        for item in candidates {
            if buckets.insert(previewBucket(for: item)).inserted {
                selected.append(item)
            }
            if selected.count == 3 { return selected }
        }

        // Keep the preview populated when a provider has fewer than three lanes.
        for item in candidates where selected.allSatisfy({ $0.accessoryID != item.accessoryID }) {
            selected.append(item)
            if selected.count == 3 { break }
        }
        return selected
    }

    private func previewBucket(for item: PetAccessory) -> String {
        let kind: String
        switch item.petMainCategoryID {
        case 6: kind = "dog"
        case 5: kind = "cat"
        case 1, 11: kind = "bird"
        case 7: kind = "fish"
        case 8, 12: kind = "small-pet"
        case 3: kind = "horse"
        default: kind = item.petSubCategoryID > 0 ? "sub-\\(item.petSubCategoryID)" : "other"
        }

        let productLane: String
        if item.isPetMedicine {
            productLane = "medicine"
        } else if item.isLivePet {
            productLane = "live-pet"
        } else if item.isFood {
            productLane = "food"
        } else {
            productLane = "accessory"
        }
        return "\\(kind)-\\(productLane)"
    }

    private func previewSymbol(for item: PetAccessory) -> String {
        switch item.petMainCategoryID {
        case 6: return "dog.fill"
        case 5: return "cat.fill"
        case 1, 11: return "bird.fill"
        case 7: return "fish.fill"
        case 8, 12: return "hare.fill"
        case 3: return "figure.equestrian.sports"
        default:
            if item.isPetMedicine { return "cross.case.fill" }
            if item.isFood { return "fork.knife" }
            return "pawprint.fill"
        }
    }

    private var ratingText: String {
        guard record.reviewCount > 0, record.ratingValue > 0 else {
            return PPProviderStorefrontL10n.text("provider_rating_no_reviews")
        }
        return String(format: "%.1f", locale: Locale(identifier: Language.currentLanguageCode() ?? "ar"), arguments: [record.ratingValue])
            + " · " + PPProviderStorefrontL10n.format("storefront_reviews_format", record.reviewCount.formatted())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: isCompact ? 8 : 14) {
            HStack(alignment: .top, spacing: 12) {
                Button(action: onOpen) {
                    HStack(alignment: .top, spacing: 12) {
                        artwork(record.avatarURLString, width: isCompact ? 44 : 58, height: isCompact ? 44 : 58)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(record.displayName)
                                .font(.custom("Beiruti-Bold", size: isCompact ? 19 : 23, relativeTo: .headline))
                                .foregroundStyle(Color.ppTextPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                            if record.verified {
                                Label(PPProviderStorefrontL10n.text("verified"), systemImage: "checkmark.seal.fill")
                                    .font(.custom("Beiruti-Medium", size: 13, relativeTo: .caption))
                                    .foregroundStyle(Color.ppSuccess)
                            }
                            if record.active {
                                Label(PPProviderStorefrontL10n.text("provider_company_status_active"), systemImage: "circle.fill")
                                    .font(.custom("Beiruti-Medium", size: 12, relativeTo: .caption))
                                    .foregroundStyle(Color.ppTextSecondary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .multilineTextAlignment(.leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                Button(action: onFavorite) {
                    Image(systemName: isFavorite ? "heart.fill" : "heart")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(isFavorite ? Color.ppPrimary : Color.ppTextPrimary)
                        .frame(width: 44, height: 44)
                        .modifier(PPStorefrontControlSurface(emphasized: isFavorite))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(PPProviderStorefrontL10n.text(isFavorite ? "a11y_btn_unfavorite" : "a11y_btn_favorite"))
                .accessibilityValue(PPProviderStorefrontL10n.text(isFavorite ? "adopt_detail_favorite_saved" : "adopt_detail_favorite_unsaved"))
            }

            if !record.aboutText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(record.aboutText)
                    .font(.custom("Beiruti-Regular", size: 15, relativeTo: .body))
                    .foregroundStyle(Color.ppTextSecondary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : (isCompact ? 1 : 3))
            }

            if !isCompact && !dynamicTypeSize.isAccessibilitySize && !previewItems.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                        ForEach(previewItems, id: \.accessoryID) { item in
                            VStack(alignment: .leading, spacing: 4) {
                                ZStack(alignment: .topLeading) {
                                    artwork(item.imageURLsArray.first ?? "", width: nil, height: 92)
                                    Image(systemName: previewSymbol(for: item))
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(Color.ppTextPrimary)
                                        .frame(width: 24, height: 24)
                                        .background(Color.ppSurface.opacity(0.92), in: Capsule())
                                        .padding(6)
                                        .accessibilityHidden(true)
                                }
                                Text(item.name)
                                    .font(.custom("Beiruti-Medium", size: 12, relativeTo: .caption))
                                    .foregroundStyle(Color.ppTextPrimary)
                                    .lineLimit(2)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                        }
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(PPProviderStorefrontL10n.text("provider_atlas_catalog_preview"))
                .accessibilityValue(previewItems.map { $0.name }.joined(separator: ", "))
            } else if !isCompact && !dynamicTypeSize.isAccessibilitySize && !record.coverURLString.isEmpty {
                artwork(record.coverURLString, width: nil, height: 108)
                    .accessibilityHidden(true)
            }

            VStack(alignment: .leading, spacing: isCompact ? 3 : 8) {
                Label(ratingText, systemImage: record.reviewCount > 0 ? "star.fill" : "star")
                    .font(.custom("Beiruti-Medium", size: 14, relativeTo: .subheadline))
                    .foregroundStyle(Color.ppTextSecondary)
                    .accessibilityLabel(record.reviewCount > 0 && record.ratingValue > 0
                        ? PPProviderStorefrontL10n.format("provider_rating_accessibility_format", record.ratingValue, record.reviewCount)
                        : PPProviderStorefrontL10n.text("provider_rating_no_reviews"))
                if !record.cityText.isEmpty {
                    Label(record.cityText, systemImage: "mappin.and.ellipse")
                        .font(.custom("Beiruti-Medium", size: 14, relativeTo: .subheadline))
                        .foregroundStyle(Color.ppTextSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: onOpen) {
                HStack(spacing: 8) {
                    Image(systemName: symbol)
                        .font(.system(size: 15, weight: .semibold))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(PPProviderStorefrontL10n.text("provider_atlas_open_catalog"))
                            .font(.custom("Beiruti-Bold", size: 16, relativeTo: .headline))
                        Text(countText)
                            .font(.custom("Beiruti-Medium", size: 13, relativeTo: .caption))
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.forward").font(.system(size: 13, weight: .bold))
                }
                .foregroundStyle(Color.ppPrimary)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(minHeight: 52)
                .modifier(PPStorefrontControlSurface(emphasized: true))
                .multilineTextAlignment(.leading)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Color.ppSurfaceBorder, lineWidth: 1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("providerCompanyCard_\(record.ownerID)")
    }

    private func artwork(_ url: String, width: CGFloat?, height: CGFloat) -> some View {
        ZStack {
            Color.ppSecondarySurface
            Image(systemName: symbol)
                .font(.system(size: 23, weight: .medium))
                .foregroundStyle(Color.ppTextSecondary)
            if !url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                AppRemoteImage(urlString: url, displaySize: CGSize(width: width ?? 140, height: height),
                    contentMode: .fill, showsRetryAction: false,
                    placeholder: { Color.clear }, failurePlaceholder: { Color.clear })
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(width: width, height: height)
        .frame(maxWidth: width == nil ? .infinity : nil)
        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        .accessibilityHidden(true)
    }
}

// MARK: - View Controller Wrapper

@MainActor
@objc(ProviderCompaniesListVC)
public final class PPProviderCompaniesViewController: UIViewController {
    @objc public var selectedProviderCategoryIdentifier = "marketplace" {
        didSet { configureStoreAndReloadIfNeeded() }
    }

    @objc public var selectedProviderCategoryTitleKey: String? {
        didSet { configureStoreAndReloadIfNeeded() }
    }

    @objc public var selectedProviderCategorySubtitleKey: String? {
        didSet { configureStoreAndReloadIfNeeded() }
    }

    private let store = PPProviderCompaniesStore()
    private var hostingController: UIHostingController<AnyView>?
    private var inheritedNavigationBarHidden: Bool?
    private var inheritedInteractivePopGestureEnabled: Bool?

    public init() {
        super.init(nibName: nil, bundle: nil)
        hidesBottomBarWhenPushed = true
    }

    public override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
        hidesBottomBarWhenPushed = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("ProviderCompaniesListVC is code-only.")
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor.ppBackground
        navigationItem.largeTitleDisplayMode = .never
        configureStoreAndReloadIfNeeded()

        let host = UIHostingController(rootView: rootView())
        hostingController = host
        addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        host.view.backgroundColor = .clear
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        host.didMove(toParent: self)
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if let navigationController {
            if inheritedNavigationBarHidden == nil {
                inheritedNavigationBarHidden = navigationController.isNavigationBarHidden
            }
            navigationController.setNavigationBarHidden(true, animated: animated)
        }
        if let gesture = navigationController?.interactivePopGestureRecognizer {
            if inheritedInteractivePopGestureEnabled == nil {
                inheritedInteractivePopGestureEnabled = gesture.isEnabled
            }
            gesture.isEnabled = true
        }
        navigationItem.title = store.categoryTitle
        hostingController?.rootView = rootView()
    }

    public override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if let gesture = navigationController?.interactivePopGestureRecognizer,
           let inheritedInteractivePopGestureEnabled {
            gesture.isEnabled = inheritedInteractivePopGestureEnabled
            self.inheritedInteractivePopGestureEnabled = nil
        }
        if let navigationController,
           let inheritedNavigationBarHidden {
            navigationController.setNavigationBarHidden(inheritedNavigationBarHidden, animated: animated)
            self.inheritedNavigationBarHidden = nil
        }
    }

    @objc(pp_preferredBottomSurfaceKind)
    public func ppPreferredBottomSurfaceKind() -> Int {
        0
    }

    private func configureStoreAndReloadIfNeeded() {
        store.configure(
            categoryIdentifier: selectedProviderCategoryIdentifier,
            categoryTitleKey: selectedProviderCategoryTitleKey,
            categorySubtitleKey: selectedProviderCategorySubtitleKey
        )
        navigationItem.title = store.categoryTitle
        guard isViewLoaded else { return }
        store.load()
    }

    private func rootView() -> AnyView {
        let languageCode = Language.currentLanguageCode() ?? "ar"
        return AnyView(
            PPProviderCompaniesScreen(
                store: store,
                onOpenStorefront: { [weak self] record in
                    self?.openStorefront(record)
                },
                onDismiss: { [weak self] in
                    self?.handleBackAction()
                }
            )
            .environment(\.locale, Locale(identifier: languageCode))
            .environment(
                \.layoutDirection,
                languageCode == "ar" ? .rightToLeft : .leftToRight
            )
        )
    }

    private func handleBackAction() {
        if let nav = navigationController, nav.viewControllers.count > 1 {
            nav.popViewController(animated: true)
        } else {
            dismiss(animated: true)
        }
    }

    private func openStorefront(_ record: PPProviderStorefrontProviderRecord) {
        let controller = PPProviderStorefrontProductsViewController(
            seller: record.user,
            items: record.items as NSArray,
            categoryIdentifier: store.categoryIdentifier
        )
        controller.parentVC = self
        navigationController?.pushViewController(controller, animated: true)
    }
}
