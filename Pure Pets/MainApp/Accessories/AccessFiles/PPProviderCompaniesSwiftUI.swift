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

    // Index the catalog once per load or language change.
    private var indexedKinds = Set<Int>()
    private var indexedLanguage: String?
    var availableBrowseKinds: Set<Int> {
        ensureBrowseIndex(for: Language.currentLanguageCode())
        return indexedKinds
    }
    private struct DirectoryFilter: Equatable {
        let query: String
        let category: Int?
        let mode: DiscoveryMode
        let locale: String
        let language: String?
    }
    private var cachedDirectory: (filter: DirectoryFilter, results: [PPProviderStorefrontProviderRecord])?
    private var categoriesByRow: [Set<Int>] = []
    @Published private(set) var records: [PPProviderStorefrontProviderRecord] = [] {
        didSet { rebuildBrowseIndex(for: Language.currentLanguageCode()) }
    }

    private func ensureBrowseIndex(for language: String?) {
        if indexedLanguage != language { rebuildBrowseIndex(for: language) }
    }

    private func rebuildBrowseIndex(for language: String?) {
        // The ObjC name getter selects the localized string, which can be blank.
        indexedLanguage = language
        cachedDirectory = nil
        var kinds = Set<Int>()
        categoriesByRow = records.map { record in
            var rowKinds = Set<Int>()
            for item in record.items where !item.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                rowKinds.insert(item.petMainCategoryID)
            }
            kinds.formUnion(rowKinds)
            return rowKinds
        }
        indexedKinds = kinds
    }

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

    var visibleRecords: [PPProviderStorefrontProviderRecord] {
        let filter = DirectoryFilter(query: normalized(searchQuery), category: selectedBrowseCategoryID,
                                     mode: discoveryMode, locale: Locale.current.identifier,
                                     language: Language.currentLanguageCode())
        ensureBrowseIndex(for: filter.language)
        if let cachedDirectory, cachedDirectory.filter == filter { return cachedDirectory.results }

        let kinds = selectedBrowseCategoryID.map { browseCategoryIDs(for: $0) }
        let results = records.indices.compactMap { index -> PPProviderStorefrontProviderRecord? in
            let record = records[index]
            if filter.mode == .featured && !record.verified { return nil }
            if let kinds, categoriesByRow[index].isDisjoint(with: kinds) { return nil }
            if !filter.query.isEmpty,
               ![record.displayName, record.aboutText, record.cityText].contains(where: {
                   normalized($0).contains(filter.query)
               }) { return nil }
            return record
        }.sorted(by: isOrderedBefore)
        cachedDirectory = (filter, results)
        return results
    }

    var hasActiveFilter: Bool {
        !normalized(searchQuery).isEmpty ||
        discoveryMode != .recommended ||
        selectedBrowseCategoryID != nil
    }

    func selectBrowseCategory(_ categoryID: Int) {
        guard categoryID != 0 else {
            selectedBrowseCategoryID = nil
            return
        }
        selectedBrowseCategoryID = selectedBrowseCategoryID == categoryID ? nil : categoryID
    }

    func clearDiscovery() {
        searchQuery = ""
        discoveryMode = .recommended
        selectedBrowseCategoryID = nil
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
    let artwork: String?

    static let all = Self(id: 0, titleKey: "All", artwork: nil)
    static let species = [
        Self(id: 5, titleKey: "home_species_5_definite", artwork: "homeHeroCat"),
        Self(id: 6, titleKey: "home_species_6_definite", artwork: "homeHeroDog"),
        Self(id: 1, titleKey: "home_species_1_definite", artwork: "homeHeroBird"),
        Self(id: 7, titleKey: "home_species_7_definite", artwork: "homeHeroFish"),
        Self(id: 8, titleKey: "provider_spotlight_rabbits", artwork: "homeHeroRabbit")
    ]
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
    @Environment(\.colorSchemeContrast) private var contrast
    @FocusState private var searchFocused: Bool

    // Derive tabs from the complete directory so a query never hides the active filter.
    private var browseSuggestions: [PPProviderBrowseSuggestion] {
        [PPProviderBrowseSuggestion.all] + PPProviderBrowseSuggestion.species.filter { suggestion in
            !store.browseCategoryIDs(for: suggestion.id).isDisjoint(with: store.availableBrowseKinds)
                || suggestion.id == store.selectedBrowseCategoryID
        }
    }

    var body: some View {
        let providers = store.phase == .loaded ? store.visibleRecords : []
        let suggestions = store.phase == .loaded ? browseSuggestions : []
        let selected = suggestions.first { $0.id == (store.selectedBrowseCategoryID ?? 0) } ?? PPProviderBrowseSuggestion.all

        return ScrollView {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: PPSpace.sm) {
                    if store.phase == .loaded {
                        discoveryHeader(selected, count: providers.count)
                    }
                    discoveryControls(suggestions)
                }
                .padding(.horizontal, PPSpace.base)
                .padding(.top, PPSpace.sm)
                .padding(.bottom, PPSpace.base)
                .frame(maxWidth: 1080)
                .frame(maxWidth: .infinity)
                .background(Color.ppSurface)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(Color.ppSeparator).frame(height: 0.5)
                }

                VStack(alignment: .leading, spacing: PPSpace.sm) {
                    if store.phase == .loaded {
                        resultsHeader(hasResults: !providers.isEmpty)
                    }
                    content(providers)
                }
                .padding(.horizontal, PPSpace.base)
                .padding(.top, PPSpace.md)
                .padding(.bottom, PPSpace.xl)
                .frame(maxWidth: 1080)
                .frame(maxWidth: .infinity)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) { navigationHeader }
        .background(Color.ppBackground.ignoresSafeArea())
        .accessibilityIdentifier("providerCompaniesSwiftUIScreen")
    }

    private var navigationHeader: some View {
        HStack(spacing: PPSpace.sm) {
            if let onDismiss {
                Button {
                    searchFocused = false
                    onDismiss()
                } label: {
                    Image(systemName: "chevron.backward")
                        .font(.system(size: 18, weight: .bold))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(PPProviderStorefrontL10n.text("Back"))
            } else {
                Color.clear.frame(width: 44, height: 44).accessibilityHidden(true)
            }

            Text(store.categoryTitle)
                .font(.custom("Beiruti-Bold", size: 21, relativeTo: .headline))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)

            Button {
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
                    store.prefersCompactLayout.toggle()
                }
            } label: {
                Image(systemName: store.prefersCompactLayout ? "square.grid.2x2" : "list.bullet")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(store.prefersCompactLayout ? Color.ppAccentText : Color.ppTextPrimary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(PPProviderStorefrontL10n.text(
                store.prefersCompactLayout
                    ? "provider_companies_layout_toggle_grid"
                    : "provider_companies_layout_toggle_list"
            ))
            .accessibilityHint(PPProviderStorefrontL10n.text("provider_companies_layout_toggle_hint"))
        }
        .foregroundStyle(Color.ppTextPrimary)
        .padding(.horizontal, PPSpace.base)
        .padding(.vertical, PPSpace.xs)
        .frame(maxWidth: 1080)
        .frame(maxWidth: .infinity)
        .background(Color.ppSurface)
    }

    private func discoveryHeader(_ selected: PPProviderBrowseSuggestion, count: Int) -> some View {
        HStack(alignment: .bottom, spacing: 0) {
            VStack(alignment: .leading, spacing: PPSpace.sm) {
                Text(spotlightTitle(for: selected))
                    .font(.custom("Beiruti-Bold", size: 24, relativeTo: .title2))
                    .foregroundStyle(Color.ppTextPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(spotlightCount(count))
                    .font(.custom("Beiruti-Medium", size: 16, relativeTo: .body))
                    .foregroundStyle(Color.ppTextSecondary)
                    .monospacedDigit()
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, PPSpace.base)
            .padding(.trailing, dynamicTypeSize.isAccessibilitySize ? PPSpace.base : 0)
            .padding(.vertical, PPSpace.base)
            .frame(maxWidth: .infinity, minHeight: 118, alignment: .leading)

            if !dynamicTypeSize.isAccessibilitySize {
                PPProviderSpotlightArtwork(asset: selected.artwork)
                    .id(selected.id)
                    .transition(.opacity)
                    .frame(maxWidth: 190)
                    .frame(height: 118)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.ppWarmPorcelain)
        .clipShape(RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous))
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: selected.id)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("providerCompanies.discoveryHero")
    }

    private func spotlightTitle(for selected: PPProviderBrowseSuggestion) -> String {
        if selected.id == 0 {
            return PPProviderStorefrontL10n.text(
                store.isPharmacy ? "provider_spotlight_all_pharmacies" : "provider_spotlight_all_stores"
            )
        }
        return PPProviderStorefrontL10n.format(
            store.isPharmacy ? "provider_spotlight_pharmacies_for_pet" : "provider_companies_results_for_pet_format",
            PPProviderStorefrontL10n.text(selected.titleKey).lowercased()
        )
    }

    private func spotlightCount(_ count: Int) -> String {
        // The app's language bundle is independent of the device locale.
        let pharmacy = store.isPharmacy
        switch count {
        case 0:
            return PPProviderStorefrontL10n.text(
                pharmacy ? "provider_spotlight_no_pharmacies" : "provider_spotlight_no_stores"
            )
        case 1:
            return PPProviderStorefrontL10n.text(
                pharmacy ? "provider_spotlight_one_pharmacy" : "provider_spotlight_one_store"
            )
        case 2:
            return PPProviderStorefrontL10n.text(
                pharmacy ? "provider_spotlight_two_pharmacies" : "provider_spotlight_two_stores"
            )
        default:
            let few = (3...10).contains(count % 100)
            let key: String
            if pharmacy {
                key = few ? "provider_spotlight_few_pharmacies" : "provider_companies_count_pharmacy_format"
            } else {
                key = few ? "provider_spotlight_few_stores" : "provider_spotlight_stores_format"
            }
            return PPProviderStorefrontL10n.format(key, count)
        }
    }

    private func discoveryControls(_ suggestions: [PPProviderBrowseSuggestion]) -> some View {
        VStack(alignment: .leading, spacing: PPSpace.md) {
            if !suggestions.isEmpty {
                PPProviderBrowseCategoryRail(
                    suggestions: suggestions,
                    selection: store.selectedBrowseCategoryID,
                    onSelect: { store.selectBrowseCategory($0) }
                )
                .accessibilityElement(children: .contain)
                .accessibilityLabel(PPProviderStorefrontL10n.text("provider_companies_choose_pet"))
                .accessibilityIdentifier("providerCompanies.browseByPet")
            }
            providerSearchField
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("providerCompanies.discoveryControls")
    }

    private var providerSearchField: some View {
        let isEmphasized = searchFocused || !store.searchQuery.isEmpty
        let placeholder = PPProviderStorefrontL10n.text(
            store.isPharmacy ? "provider_spotlight_search_pharmacy" : "provider_spotlight_search_store"
        )
        let outline = RoundedRectangle(cornerRadius: 16, style: .continuous)

        return HStack(spacing: PPSpace.sm) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(searchFocused ? Color.ppAccentText : Color.ppTextSecondary)
                .accessibilityHidden(true)

            TextField(
                placeholder,
                text: $store.searchQuery,
                prompt: Text(placeholder).foregroundColor(Color.ppTextSecondary)
            )
            .font(.custom("Beiruti-Medium", size: 17, relativeTo: .body))
            .foregroundStyle(Color.ppTextPrimary)
            .tint(Color.ppPrimary)
            .textInputAutocapitalization(.never)
            .disableAutocorrection(true)
            .submitLabel(.search)
            .focused($searchFocused)
            .onSubmit { searchFocused = false }
            .frame(minHeight: 44)
            .accessibilityLabel(placeholder)
            .accessibilityHint(PPProviderStorefrontL10n.text("provider_companies_search_hint"))
            .accessibilityIdentifier("providerCompanies.searchField")

            if !store.searchQuery.isEmpty {
                Button {
                    store.searchQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(Color.ppTextSecondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(PPProviderStorefrontL10n.text("marketplace_category_clear"))
            }
        }
        .padding(.leading, PPSpace.base)
        .padding(.trailing, store.searchQuery.isEmpty ? PPSpace.base : PPSpace.xs)
        .frame(minHeight: 50)
        .background(Color.ppTextPrimary.opacity(0.06), in: outline)
        .overlay {
            if isEmphasized || contrast == .increased {
                outline
                    .strokeBorder(isEmphasized ? Color.ppAccentText : Color.ppTextSecondary, lineWidth: 1.5)
                    .allowsHitTesting(false)
            }
        }
        .animation(
            reduceMotion ? nil : .easeOut(duration: 0.18),
            value: isEmphasized
        )
        .accessibilityIdentifier("providerCompanies.searchContainer")
    }

    private func resultsHeader(hasResults: Bool) -> some View {
        VStack(alignment: .leading, spacing: PPSpace.xs) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: PPSpace.xs) {
                    resultsTitle
                    discoverySortMenu
                }
            } else {
                HStack(spacing: PPSpace.sm) {
                    resultsTitle
                    Spacer(minLength: PPSpace.xs)
                    discoverySortMenu
                }
            }

            if store.hasActiveFilter && hasResults {
                HStack {
                    Spacer(minLength: 0)
                    Button {
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
                            store.clearDiscovery()
                        }
                    } label: {
                        HStack(spacing: PPSpace.xs) {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 11, weight: .semibold))
                            Text(PPProviderStorefrontL10n.text("provider_atlas_reset"))
                                .font(.custom("Beiruti-Medium", size: 13, relativeTo: .caption))
                        }
                        .foregroundStyle(Color.ppAccentText)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("providerCompanies.clearDiscovery")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("providerCompanies.resultsHeader")
    }

    private var resultsTitle: some View {
        Text(PPProviderStorefrontL10n.text("provider_spotlight_results"))
            .font(.custom("Beiruti-Bold", size: 20, relativeTo: .headline))
            .foregroundStyle(Color.ppTextPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    private var discoverySortMenu: some View {
        Menu {
            ForEach(PPProviderCompaniesStore.DiscoveryMode.allCases) { mode in
                Button {
                    guard store.discoveryMode != mode else { return }
                    UISelectionFeedbackGenerator().selectionChanged()
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
                        store.discoveryMode = mode
                    }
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
            HStack(spacing: PPSpace.sm) {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.system(size: 14, weight: .medium))
                    .accessibilityHidden(true)

                Text(PPProviderStorefrontL10n.text(store.discoveryMode.titleKey))
                    .font(.custom("Beiruti-Medium", size: 15, relativeTo: .subheadline))
                    .fixedSize(horizontal: false, vertical: true)

                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Color.ppTextSecondary)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(Color.ppTextPrimary)
            .padding(.horizontal, PPSpace.xs)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .menuOrder(.fixed)
        .accessibilityLabel(PPProviderStorefrontL10n.text("provider_companies_sort_by"))
        .accessibilityValue(PPProviderStorefrontL10n.text(store.discoveryMode.titleKey))
        .accessibilityHint(PPProviderStorefrontL10n.text("provider_companies_discovery_hint"))
        .accessibilityIdentifier("providerCompanies.sortMenu")
    }

    @ViewBuilder
    private func content(_ providers: [PPProviderStorefrontProviderRecord]) -> some View {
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
            if providers.isEmpty {
                let hasQuery = !store.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                state(
                    "magnifyingglass",
                    "provider_companies_no_results_title",
                    hasQuery ? "provider_companies_no_results_subtitle" : "provider_spotlight_no_filter_matches",
                    actionTitle: "provider_atlas_reset",
                    action: {
                        store.searchQuery = ""
                        store.discoveryMode = .recommended
                        store.selectedBrowseCategoryID = nil
                    }
                )
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14),
                    count: sizeClass == .regular && !dynamicTypeSize.isAccessibilitySize && !store.prefersCompactLayout ? 2 : 1), spacing: 14) {
                    ForEach(providers, id: \.ownerID) { record in
                        PPProviderCompanySwiftUICard(record: record, isCompact: store.prefersCompactLayout,
                            isFavorite: store.isFavorite(record.ownerID),
                            onFavorite: { store.toggleFavorite(for: record.ownerID) },
                            onOpen: { searchFocused = false; onOpenStorefront(record) })
                    }
                }
            }
        }
    }

    private func state(
        _ symbol: String,
        _ title: String,
        _ subtitle: String,
        loading: Bool = false,
        actionTitle: String? = nil,
        action: (() -> Void)? = nil
    ) -> some View {
        VStack(spacing: PPSpace.md) {
            Group {
                if loading {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: Color.ppPrimary))
                        .scaleEffect(1.1)
                } else {
                    Image(systemName: symbol)
                        .font(.system(size: 23, weight: .medium))
                        .foregroundStyle(Color.ppPrimary)
                }
            }
            .frame(width: 56, height: 56)
            .background(
                Color.ppPrimary.opacity(0.09),
                in: RoundedRectangle(cornerRadius: 17, style: .continuous)
            )
            .accessibilityHidden(loading)

            Text(PPProviderStorefrontL10n.text(title))
                .font(.custom("Beiruti-Bold", size: 20, relativeTo: .headline))
                .foregroundStyle(Color.ppTextPrimary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Text(PPProviderStorefrontL10n.text(subtitle))
                .font(.custom("Beiruti-Regular", size: 15, relativeTo: .body))
                .foregroundStyle(Color.ppTextSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            if let actionTitle, let action {
                Button(action: action) {
                    Text(PPProviderStorefrontL10n.text(actionTitle))
                        .font(.custom("Beiruti-Bold", size: 15, relativeTo: .headline))
                        .foregroundStyle(Color.white)
                        .frame(minWidth: 132, minHeight: 48)
                        .padding(.horizontal, PPSpace.md)
                        .background(
                            Color.ppPrimary,
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("providerCompanies.stateAction")
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, PPSpace.lg)
        .padding(.vertical, PPSpace.xl)
        .background(
            Color.ppSurface,
            in: RoundedRectangle(cornerRadius: 22, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Color.ppSurfaceBorder, lineWidth: 1)
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("providerCompanies.state")
    }

}

// MARK: - Directory artwork and pet tabs

struct PPProviderSpotlightArtwork: View {
    let asset: String?
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let height = geometry.size.height
            if let asset {
                portrait(asset)
                    .frame(width: width, height: height, alignment: .bottom)
                    .offset(y: PPSpace.xs)
            } else {
                // Keep the cat in front of the dog, facing the title in both directions.
                HStack(alignment: .bottom, spacing: -width * 0.18) {
                    portrait("homeHeroCat")
                        .frame(width: width * 0.59)
                        .zIndex(1)
                    portrait("homeHeroDog")
                        .frame(width: width * 0.59)
                }
                .frame(width: width, height: height, alignment: .bottom)
                .offset(y: PPSpace.xs)
            }
        }
        .clipped()
    }

    private func portrait(_ name: String) -> some View {
        Image(name)
            .resizable()
            .scaledToFit()
            .scaleEffect(x: direction == .leftToRight ? -1 : 1, y: 1)
    }
}

private struct PPProviderBrowseCategoryRail: View {
    let suggestions: [PPProviderBrowseSuggestion]
    let selection: Int?
    let onSelect: (Int) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @ScaledMetric(relativeTo: .subheadline) private var labelHeight: CGFloat = 24

    var body: some View {
        GeometryReader { bounds in
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 0) {
                        ForEach(suggestions) { suggestion in
                            if suggestion.id != 0 {
                                Spacer(minLength: PPSpace.xs)
                            }
                            category(suggestion)
                                .id(suggestion.id)
                        }
                    }
                    .frame(minWidth: bounds.size.width, alignment: .leading)
                }
                .onAppear {
                    if let selection {
                        proxy.scrollTo(selection, anchor: .center)
                    }
                }
                .onChange(of: selection) { id in
                    let targetID = id ?? 0
                    guard suggestions.contains(where: { $0.id == targetID }) else { return }
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
                        proxy.scrollTo(targetID, anchor: .center)
                    }
                }
                .onChange(of: bounds.size) { _ in
                    proxy.scrollTo(selection ?? 0, anchor: .center)
                }
                .accessibilityIdentifier("providerCompanies.browseCategoryRail")
            }
        }
        .frame(height: max(44, labelHeight + PPSpace.md))
    }

    private func category(_ suggestion: PPProviderBrowseSuggestion) -> some View {
        let selected = suggestion.id == (selection ?? 0)
        let title = PPProviderStorefrontL10n.text(suggestion.titleKey)

        return Button {
            guard !selected || suggestion.id != 0 else { return }
            UISelectionFeedbackGenerator().selectionChanged()
            onSelect(suggestion.id)
        } label: {
            Text(title)
                .font(.custom(selected ? "Beiruti-Bold" : "Beiruti-Medium", size: 16, relativeTo: .subheadline))
                .foregroundStyle(selected ? Color.ppAccentText :
                    (contrast == .increased ? Color.ppTextPrimary : Color.ppTextSecondary))
                .fixedSize(horizontal: true, vertical: true)
                .padding(.horizontal, PPSpace.xxs)
                .frame(minWidth: 44, minHeight: 44)
                .frame(height: max(44, labelHeight + PPSpace.md))
                .overlay(alignment: .bottom) {
                    Capsule()
                        .fill(Color.ppAccentText)
                        .frame(height: 3)
                        .padding(.horizontal, PPSpace.xxs)
                        .opacity(selected ? 1 : 0)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(suggestion.id == 0 ? PPProviderStorefrontL10n.text("provider_companies_all_pets") : title)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("providerCompanies.browseCategory.\(suggestion.id)")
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

            let previews = isCompact || dynamicTypeSize.isAccessibilitySize ? [] : previewItems
            if !previews.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                        ForEach(previews, id: \.accessoryID) { item in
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
                .accessibilityValue(previews.map { $0.name }.joined(separator: ", "))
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
                    placeholder: { PPPeekabooMedia(kind: .photo) }, failurePlaceholder: { Color.clear })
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
    private var hostedLanguage: String?
    private var requestedCategory: String?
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
        if hostedLanguage != (Language.currentLanguageCode() ?? "ar") {
            hostingController?.rootView = rootView()
        }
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
        guard isViewLoaded, requestedCategory != store.categoryIdentifier else { return }
        requestedCategory = store.categoryIdentifier
        store.load()
    }

    private func rootView() -> AnyView {
        let languageCode = Language.currentLanguageCode() ?? "ar"
        hostedLanguage = languageCode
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
