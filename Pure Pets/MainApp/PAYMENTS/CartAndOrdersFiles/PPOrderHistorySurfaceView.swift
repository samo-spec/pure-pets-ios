//
//  PPOrderHistorySurfaceView.swift
//  Pure Pets
//

import SwiftUI

@available(iOS 17.0, *)
struct PPOrderHistoryScreen: View {
    @ObservedObject var store: PPOrderHistorySurfaceStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.colorSchemeContrast) private var contrast
    @FocusState private var searching: Bool
    @State private var showsSearch = false
    @State private var expandedID: String?
    @State private var productNoticeUID: String?
    @State private var serviceNoticeUID: String?

    private var pinsHeader: Bool {
        dynamicTypeSize <= .xxLarge && verticalSizeClass != .compact
    }

    private var controlFill: Color {
        Color.ppTextPrimary.opacity(contrast == .increased ? 0.13 : 0.06)
    }

    var body: some View {
        let results = store.results
        VStack(spacing: 0) {
            if pinsHeader { header(results) }
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        if !pinsHeader { header(results) }
                        LazyVStack(alignment: .leading, spacing: PPSpace.md) {
                            if store.selectedFilterID != "all" { activeFilter }
                            notices(hasRows: !results.tracking.isEmpty || !results.remaining.isEmpty)
                            history(results)
                            pagination
                        }
                        .padding(.horizontal, PPSpace.screenMargin)
                        .padding(.top, PPSpace.lg)
                        .padding(.bottom, 128)
                        .frame(maxWidth: PPStitchedHero.contentWidth)
                        .frame(maxWidth: .infinity)
                    }
                    .id("order-history-top")
                }
                .scrollDismissesKeyboard(.interactively)
                .refreshable { store.requestRefresh() }
                .onChange(of: store.scope) { _, _ in
                    expandedID = nil
                    proxy.scrollTo("order-history-top", anchor: .top)
                }
                .onChange(of: store.selectedFilterID) { _, _ in
                    expandedID = nil
                    proxy.scrollTo("order-history-top", anchor: .top)
                }
                .onChange(of: store.searchText) { _, _ in
                    expandedID = nil
                    if pinsHeader { proxy.scrollTo("order-history-top", anchor: .top) }
                }
            }
        }
        .task(id: pendingProductUID) {
            await updateNotice(for: pendingProductUID, presented: $productNoticeUID)
        }
        .task(id: pendingServiceUID) {
            await updateNotice(for: pendingServiceUID, presented: $serviceNoticeUID)
        }
        .onDisappear {
            productNoticeUID = nil
            serviceNoticeUID = nil
        }
        .onChange(of: store.snapshot.customerUID) { _, _ in
            expandedID = nil
            searching = false
            showsSearch = false
        }
        .onChange(of: results.tracking.map(\.id)) { _, ids in
            if let expandedID, ids.count < 2 || !ids.contains(expandedID) {
                self.expandedID = nil
            }
        }
        .background(PPStitchedStatusBar())
        .background(Color.ppElevatedSurface.ignoresSafeArea())
        .environment(\.layoutDirection, Language.isRTL() ? .rightToLeft : .leftToRight)
        .environment(\.locale, PPOrderHistoryLocale)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: store.scope)
    }

    // MARK: Search and scope

    private func header(_ results: PPOrderHistoryResults) -> some View {
        VStack(spacing: PPSpace.md) {
            VStack(spacing: 0) {
                navigationHeader
                if showsSearch {
                    searchField
                        .padding(.bottom, PPSpace.sm)
                        .onAppear { searching = true }
                        .transition(reduceMotion ? .identity : .opacity)
                } else if store.scope == .all, !store.hasActiveQuery,
                          results.tracking.isEmpty, results.allCount > 0,
                          verticalSizeClass != .compact {
                    companionBanner(results)
                }
            }
            .ppCompactStitchedHero()

            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(spacing: 0) {
                        scopeBar(results, stacked: true)
                        statusMenu
                    }
                } else {
                    HStack(spacing: PPSpace.xs) {
                        ViewThatFits(in: .horizontal) {
                            scopeBar(results)
                            scopeBar(results, stacked: true)
                        }
                        statusMenu
                    }
                }
            }
            .padding(.horizontal, PPSpace.screenMargin)
            .frame(maxWidth: PPStitchedHero.contentWidth)
            .frame(maxWidth: .infinity)
        }
        .overlay(alignment: .bottom) { Divider() }
    }

    private func companionBanner(_ results: PPOrderHistoryResults) -> some View {
        HStack(alignment: .bottom, spacing: PPSpace.sm) {
            VStack(alignment: .leading, spacing: PPSpace.xs) {
                Text(PPOrderHistoryText("order_history_list_title"))
                    .font(PPOrderHistoryTypography.display(31))
                    .foregroundStyle(Color.ppTextPrimary)
                    .accessibilityAddTraits(.isHeader)
                if let products = countText(.products, results),
                   let services = countText(.services, results) {
                    Text(PPOrderHistoryFormat("care_orders_breakdown", products, services))
                        .font(PPOrderHistoryTypography.callout(16))
                        .foregroundStyle(contrast == .increased ? Color.ppTextPrimary : Color.ppTextSecondary)
                        .monospacedDigit()
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, PPSpace.lg)
            .frame(maxWidth: .infinity, alignment: .leading)

            if dynamicTypeSize < .xxLarge {
                Image("PPOrderCompanions")
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 142, maxHeight: 104)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
        }
    }

    private var navigationHeader: some View {
        let separateTitle = dynamicTypeSize >= .xxLarge ||
            (store.snapshot.showsBackButton && dynamicTypeSize > .large)
        return VStack(alignment: .leading, spacing: PPSpace.xs) {
            HStack(spacing: 0) {
                if store.snapshot.showsBackButton {
                    PPOrderHistoryNavButton(
                        symbol: store.snapshot.navigationSymbol, fontWeight: .bold,
                        accessibilityLabel: store.snapshot.navigationAccessibilityLabel,
                        action: store.requestBack
                    )
                }
                if !separateTitle { title }
                Spacer(minLength: PPSpace.xs)
                PPOrderHistoryNavButton(
                    symbol: showsSearch ? "xmark" : "magnifyingglass",
                    accessibilityLabel: PPOrderHistoryText(showsSearch ? "order_history_close_search" : "order_history_search_open")
                ) {
                    if showsSearch {
                        searching = false
                        store.searchText = ""
                    }
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) {
                        showsSearch.toggle()
                    }
                }
                PPOrderHistoryNavButton(
                    symbol: "arrow.clockwise",
                    accessibilityLabel: PPOrderHistoryText("order_history_refresh_accessibility"),
                    action: store.requestRefresh
                )
                .disabled((store.scope == .services || store.snapshot.isInitialLoading) &&
                          (store.scope == .products || store.services.isLoading))
                PPOrderHistoryNavButton(
                    symbol: "headphones",
                    accessibilityLabel: PPOrderHistoryText("order_history_support_accessibility"),
                    action: store.requestSupport
                )
            }
            .frame(minHeight: 58)
            if separateTitle { title }
        }
    }

    private var title: some View {
        Text(PPOrderHistoryText("OrderHistory"))
            .font(PPOrderHistoryTypography.display(23))
            .foregroundStyle(Color.ppTextPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    private var searchField: some View {
        HStack(spacing: PPSpace.sm) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Color.ppTextSecondary)
                .accessibilityHidden(true)
            TextField(PPOrderHistoryText("order_history_search_both"), text: $store.searchText,
                      prompt: Text(PPOrderHistoryText("order_history_search_both")).foregroundColor(.ppTextSecondary))
                .focused($searching)
                .frame(minHeight: 48)
                .font(PPOrderHistoryTypography.body())
                .foregroundStyle(Color.ppTextPrimary)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .onSubmit { searching = false }
                .accessibilityLabel(PPOrderHistoryText("order_history_search_both"))
            if !store.searchText.isEmpty {
                Button { store.searchText = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Color.ppTextSecondary)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(PPOrderHistoryText("order_history_clear_search_accessibility"))
            }
        }
        .padding(.leading, PPSpace.base)
        .padding(.trailing, store.searchText.isEmpty ? PPSpace.md : PPSpace.xs)
        .frame(minHeight: 48)
        .background(controlFill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            if searching {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.ppAccentText, lineWidth: 1.5)
            }
        }
    }

    private func countText(_ scope: PPOrderHistoryScope, _ results: PPOrderHistoryResults) -> String? {
        if scope != .services && store.snapshot.items.isEmpty &&
            (store.snapshot.isInitialLoading || store.snapshot.isShowingCachedData || store.snapshot.errorMessage != nil) {
            return nil
        }
        if scope != .products && store.services.items.isEmpty &&
            (store.services.isLoading || store.services.isCached || store.services.errorMessage != nil) {
            return nil
        }
        return results.count(for: scope).formatted(.number.locale(PPOrderHistoryLocale))
    }

    private func scopeBar(_ results: PPOrderHistoryResults, stacked: Bool = false) -> some View {
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: PPSpace.xxs))
            : AnyLayout(HStackLayout(spacing: PPSpace.xxs))
        return layout {
            ForEach(PPOrderHistoryScope.allCases, id: \.self) { scope in
                let selected = store.scope == scope
                let count = countText(scope, results)
                Button {
                    searching = false
                    store.select(scope)
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(scope.title).font(PPOrderHistoryTypography.headline(17))
                        if let count {
                            Text(count).font(PPOrderHistoryTypography.callout()).monospacedDigit()
                        }
                    }
                    .foregroundStyle(selected ? Color.ppAccentText : Color.ppTextSecondary)
                    .fixedSize(horizontal: !stacked, vertical: true)
                    .padding(.horizontal, PPSpace.xs)
                    .frame(minHeight: 48)
                    .overlay(alignment: .bottom) {
                        if selected {
                            Capsule().fill(Color.ppAccentText).frame(height: 3)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: stacked ? .leading : .center)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PPOrderHistoryPressStyle())
                .accessibilityLabel(scope.title)
                .accessibilityValue(count ?? "")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private var statusMenu: some View {
        let selected = store.selectedFilterID != "all"
        let groups = Dictionary(grouping: store.services.items, by: \.status)
        return Menu {
            Button(PPOrderHistoryText("All")) { store.select(store.scope) }
            if store.scope != .services {
                Section(PPOrderHistoryScope.products.title) {
                    ForEach(store.snapshot.filters.filter { $0.id != "all" }) { filter in
                        filterAction(.products, filter.id, filter.title, filter.count)
                    }
                }
            }
            if store.scope != .products && !groups.isEmpty {
                Section(PPOrderHistoryScope.services.title) {
                    ForEach(groups.keys.sorted(), id: \.self) { key in
                        if let items = groups[key], let request = items.first {
                            filterAction(.services, key, request.historyStatus, items.count)
                        }
                    }
                }
            }
        } label: {
            Image(systemName: "slider.horizontal.3")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(selected ? Color.ppAccentText : Color.ppTextPrimary)
                .frame(width: 44, height: 48)
                .background(selected ? Color.ppSoftRose : Color.clear, in: RoundedRectangle(cornerRadius: PPCorner.small))
                .contentShape(Rectangle())
        }
        .menuOrder(.fixed)
        .accessibilityLabel(PPOrderHistoryText("order_history_filter_accessibility"))
        .accessibilityValue(selected ? filterTitle : PPOrderHistoryText("All"))
    }

    private func filterAction(_ scope: PPOrderHistoryScope, _ key: String, _ title: String, _ count: Int) -> some View {
        Button {
            searching = false
            store.select(scope, status: key)
        } label: {
            Text(PPOrderHistoryFormat("order_history_filter_action_format", title, count))
            if scope == store.scope && key == store.selectedFilterID { Image(systemName: "checkmark") }
        }
    }

    private var filterTitle: String {
        if store.scope == .services {
            return PPServiceRequestItem.historyStatusTitle(store.selectedFilterID)
        }
        return store.snapshot.filters.first { $0.id == store.selectedFilterID }?.title ?? ""
    }

    private var activeFilter: some View {
        Button { store.select(store.scope) } label: {
            Label(filterTitle, systemImage: "xmark.circle.fill")
                .font(PPOrderHistoryTypography.headline(15))
                .foregroundStyle(Color.ppAccentText)
                .padding(.horizontal, PPSpace.base)
                .frame(minHeight: 44)
                .background(Color.ppSoftRose, in: Capsule())
        }
        .buttonStyle(PPOrderHistoryPressStyle())
        .accessibilityLabel(PPOrderHistoryText("ClearFilters"))
        .accessibilityValue(filterTitle)
    }

    // MARK: Independent live histories

    // A returning listener can report loading, then cached rows, then live rows.
    // Give each history one uninterrupted wait across the first two callbacks.
    private var pendingProductUID: String? {
        let products = store.snapshot
        guard products.isInitialLoading || (products.isShowingCachedData && products.errorMessage == nil) else { return nil }
        return products.customerUID
    }

    private var pendingServiceUID: String? {
        let services = store.services
        guard services.isLoading || (services.isCached && services.errorMessage == nil) else { return nil }
        return store.snapshot.customerUID
    }

    @MainActor
    private func updateNotice(for pendingUID: String?, presented: Binding<String?>) async {
        guard let pendingUID else {
            presented.wrappedValue = nil
            return
        }
        try? await Task.sleep(nanoseconds: 800_000_000)
        guard !Task.isCancelled, store.snapshot.customerUID == pendingUID else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) {
            presented.wrappedValue = pendingUID
        }
    }

    @ViewBuilder
    private func notices(hasRows: Bool) -> some View {
        let uid = store.snapshot.customerUID
        if store.scope != .services {
            if let error = store.snapshot.errorMessage, !store.snapshot.isInitialLoading {
                PPOrderHistoryNotice(message: PPOrderHistoryFormat("order_history_product_issue", error)) {
                    store.delegate?.orderHistorySurfaceDidRequestRefresh()
                }
            } else if store.snapshot.isShowingCachedData, !store.snapshot.isInitialLoading, productNoticeUID == uid {
                PPOrderHistoryNotice(message: PPOrderHistoryText(store.snapshot.items.isEmpty
                    ? "order_history_product_cache_empty" : "order_history_product_cache"), cached: true) {
                    store.delegate?.orderHistorySurfaceDidRequestRefresh()
                }
            } else if pendingProductUID != nil, !hasRows || productNoticeUID == uid {
                loading("order_history_loading_products")
            }
        }
        if store.scope != .products && (!store.snapshot.customerUID.isEmpty || store.scope == .services) {
            if let error = store.services.errorMessage, !store.services.isLoading {
                PPOrderHistoryNotice(message: PPOrderHistoryFormat("order_history_service_issue", error)) {
                    store.loadServices?(false)
                }
            } else if store.services.isCached, serviceNoticeUID == uid {
                PPOrderHistoryNotice(message: PPOrderHistoryText(store.services.items.isEmpty
                    ? "order_history_service_cache_empty" : "order_history_service_cache"), cached: true) {
                    store.loadServices?(false)
                }
                .disabled(store.services.isLoading)
            } else if pendingServiceUID != nil, !hasRows || serviceNoticeUID == uid {
                loading("order_history_loading_services")
            }
        }
    }

    private func loading(_ key: String) -> some View {
        HStack(spacing: PPSpace.sm) {
            ProgressView().tint(Color.ppPrimary)
            Text(PPOrderHistoryText(key))
                .font(PPOrderHistoryTypography.callout())
                .foregroundStyle(Color.ppTextSecondary)
        }
        .padding(.vertical, PPSpace.md)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var canShowEmpty: Bool {
        let productsReady = !store.snapshot.isInitialLoading && !store.snapshot.isLoadingMore &&
            store.snapshot.errorMessage == nil && !store.snapshot.isShowingCachedData
        let servicesReady = !store.services.isLoading && store.services.errorMessage == nil && !store.services.isCached
        return (store.scope == .services || productsReady) && (store.scope == .products || servicesReady)
    }

    @ViewBuilder
    private func history(_ results: PPOrderHistoryResults) -> some View {
        if let entry = results.hero {
            row(entry, mode: .hero).id(entry.id)
        } else if !results.tracking.isEmpty {
            sectionHeading("order_history_tracking_title", count: results.tracking.count)
            group(results.tracking, mode: .tracker)
        }
        // The two histories are already scoped, filtered and sorted. Preserve
        // their relative order within each group and never add service quotes.
        let services = results.remaining.filter { entry in
            if case .service = entry { return true }
            return false
        }
        let products = results.remaining.filter { entry in
            if case .product = entry { return true }
            return false
        }
        let showsTotal = store.scope != .services && !store.snapshot.items.isEmpty && !store.hasActiveQuery
        if !services.isEmpty {
            sectionHeading("care_orders_services", count: services.count)
            entryList(services, mode: .history)
        }
        if !products.isEmpty || showsTotal {
            LazyVStack(alignment: .leading, spacing: 0) {
                if !products.isEmpty {
                    sectionHeading("care_orders_products", count: products.count)
                    entryList(products, mode: .history)
                }
                if showsTotal {
                    if !products.isEmpty {
                        Divider().padding(.bottom, PPSpace.md)
                    }
                    productSummary
                }
            }
            .padding(PPSpace.base)
            .background(Color.ppBackground, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        if results.remaining.isEmpty && results.tracking.isEmpty && canShowEmpty {
            emptyState
        }
    }

    private func sectionHeading(_ key: String, count: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: PPSpace.sm) {
            Text(PPOrderHistoryText(key))
                .font(PPOrderHistoryTypography.title(21))
                .foregroundStyle(Color.ppTextPrimary)
            Text(count.formatted(.number.locale(PPOrderHistoryLocale)))
                .font(PPOrderHistoryTypography.callout(16))
                .foregroundStyle(contrast == .increased ? Color.ppTextPrimary : Color.ppTextSecondary)
                .monospacedDigit()
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func group(_ entries: [PPOrderHistoryEntry], mode: PPOrderHistoryRow.Mode) -> some View {
        entryList(entries, mode: mode)
            .padding(.horizontal, PPSpace.base)
            .ppOrderHistorySurface()
    }

    private func entryList(_ entries: [PPOrderHistoryEntry], mode: PPOrderHistoryRow.Mode) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(entries) { entry in
                VStack(spacing: 0) {
                    if entry.id != entries.first?.id { Divider().overlay(Color.ppSeparator) }
                    row(entry, mode: mode)
                }
            }
        }
    }

    private func row(_ entry: PPOrderHistoryEntry, mode: PPOrderHistoryRow.Mode) -> some View {
        let saved: Bool
        switch entry {
        case .product:
            saved = store.snapshot.isShowingCachedData || store.snapshot.errorMessage != nil ||
                store.snapshot.isInitialLoading
        case .service:
            saved = store.services.isCached || store.services.errorMessage != nil || store.services.isLoading
        }
        return PPOrderHistoryRow(entry: entry, mode: mode, saved: saved, expanded: expandedID == entry.id) {
            searching = false
            store.open(entry)
        } toggleStages: {
            searching = false
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.19)) {
                expandedID = expandedID == entry.id ? nil : entry.id
            }
        }
    }

    @ViewBuilder
    private var pagination: some View {
        if store.scope != .services {
            if store.snapshot.isLoadingMore {
                loading("order_history_loading_more")
            } else if store.snapshot.hasMore && !store.snapshot.isInitialLoading &&
                        store.snapshot.errorMessage == nil && !store.snapshot.isShowingCachedData {
                moreButton("order_history_more_products", action: store.requestMoreProducts)
                    .onAppear {
                        // A filtered view must not silently drain every earlier page.
                        if !store.hasActiveQuery { store.requestMoreProducts() }
                    }
            }
        }
        if store.scope != .products && store.services.hasMore && !store.services.isLoading &&
            !store.services.isCached && store.services.errorMessage == nil {
            moreButton("order_history_more_services") { store.loadServices?(true) }
        }
    }

    private func moreButton(_ key: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(PPOrderHistoryText(key))
                .font(PPOrderHistoryTypography.headline(16))
                .foregroundStyle(Color.ppAccentText)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(PPOrderHistoryPressStyle())
    }

    private var productSummary: some View {
        let counts = PPOrderHistoryFormat("order_history_product_counts",
                                          store.snapshot.totalCount, store.snapshot.activeCount)
        let layout = dynamicTypeSize >= .xxLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: PPSpace.xs))
            : AnyLayout(HStackLayout(alignment: .center, spacing: PPSpace.sm))
        return layout {
            VStack(alignment: .leading, spacing: PPSpace.xs) {
                Text(PPOrderHistoryText("care_orders_loaded_products"))
                    .font(PPOrderHistoryTypography.headline(16))
                    .foregroundStyle(Color.ppTextPrimary)
                Text(counts)
                    .font(PPOrderHistoryTypography.callout(14))
                    .foregroundStyle(contrast == .increased ? Color.ppTextPrimary : Color.ppTextSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(verbatim: store.snapshot.totalSpentText)
                .font(PPOrderHistoryTypography.title(21))
                .foregroundStyle(Color.ppTextPrimary)
                .monospacedDigit()
                .layoutPriority(1)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    private var emptyState: some View {
        let filtered = store.hasActiveQuery
        let services = store.scope == .services
        let titleKey = filtered ? "empty_no_results_title" : (services ? "svc_empty" : "NoOrders")
        let subtitleKey = filtered ? "order_history_empty_filtered" : (services ? "order_history_empty_services"
            : (store.scope == .products ? "order_history_empty_subtitle" : "order_history_empty_both"))
        return VStack(spacing: PPSpace.md) {
            Image(systemName: filtered ? "magnifyingglass" : (services ? "pawprint" : "bag"))
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(Color.ppAccentText)
                .frame(width: 60, height: 60)
                .background(Color.ppSoftRose, in: Circle())
                .accessibilityHidden(true)
            Text(PPOrderHistoryText(titleKey))
                .font(PPOrderHistoryTypography.title())
                .foregroundStyle(Color.ppTextPrimary)
            Text(PPOrderHistoryText(subtitleKey))
                .font(PPOrderHistoryTypography.body())
                .foregroundStyle(Color.ppTextSecondary)
            Button {
                searching = false
                if filtered { store.clearQuery() } else { store.requestRefresh() }
            } label: {
                Text(PPOrderHistoryText(filtered ? "ClearFilters" : "empty_retry_button"))
                    .font(PPOrderHistoryTypography.headline())
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, PPSpace.xl)
                    .frame(minHeight: 48)
                    .background(Color.ppPrimary, in: Capsule())
            }
            .buttonStyle(PPOrderHistoryPressStyle())
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(PPSpace.xl)
        .ppOrderHistorySurface()
    }
}

@available(iOS 17.0, *)
private struct PPOrderHistoryRow: View {
    enum Mode { case hero, tracker, history }

    let entry: PPOrderHistoryEntry
    let mode: Mode
    let saved: Bool
    let expanded: Bool
    let open: () -> Void
    let toggleStages: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var service: Bool {
        if case .service = entry { return true }
        return false
    }

    private var kind: String {
        PPOrderHistoryText(service ? "order_history_service_request" : "order_history_product_order")
    }

    private var grooming: Bool {
        guard case .service(let request) = entry else { return false }
        return request.historySymbol == "scissors"
    }

    private var title: String {
        switch entry {
        case .product(let item):
            return item.productTitle.isEmpty ? kind : item.productTitle
        case .service(let request):
            if grooming && !request.petName.isEmpty {
                return PPOrderHistoryFormat("order_history_grooming_pet", request.petName)
            }
            return request.title.isEmpty ? kind : request.title
        }
    }

    private var reference: String {
        guard case .product(let item) = entry, !item.reference.isEmpty else { return "" }
        // Isolate embedded Latin references from an Arabic quantity or date.
        return "\u{2066}" + item.reference + "\u{2069}"
    }

    private var detail: String {
        switch entry {
        case .product(let item):
            let quantity = item.quantity > 0 ? PPOrderHistoryFormat("order_history_qty", item.quantity) : ""
            return joined([quantity, mode == .hero ? "" : reference])
        case .service(let request):
            return joined([grooming ? "" : request.petName, request.business])
        }
    }

    private var status: String {
        switch entry {
        case .product(let item):
            return item.statusTitle.isEmpty ? PPOrderHistoryText("Unknown") : item.statusTitle
        case .service(let request):
            switch request.status {
            case "in_progress": return PPOrderHistoryText("order_history_service_now")
            case "requested": return PPOrderHistoryText("order_history_awaiting")
            default: return request.historyStatus
            }
        }
    }

    private var statusIcon: String {
        switch entry {
        case .product(let item):
            return mode == .tracker && item.statusKey == "ready_for_delivery"
                ? "shippingbox" : PPOrderStatusSymbolNameForKey(item.statusKey)
        case .service(let request):
            switch request.status {
            case "requested": return "ellipsis.message"
            case "completed", "accepted": return "checkmark.circle"
            case "disputed": return "exclamationmark.bubble"
            case "in_progress": return request.historySymbol
            default: return "info.circle"
            }
        }
    }

    private var secondary: Color {
        contrast == .increased ? .ppTextPrimary : .ppTextSecondary
    }

    private var statusInk: Color {
        guard contrast != .increased else { return .ppTextPrimary }
        if case .service(let request) = entry {
            switch request.status {
            case "requested": return .ppAccentText
            case "completed":
                // The bright confirmation token is for icons, not small text on white.
                return scheme == .dark ? .ppSuccess : Color(red: 0.094, green: 0.4, blue: 0.298)
            default: break
            }
        }
        return .ppTextPrimary
    }

    private var dateText: String {
        switch entry {
        case .product(let item): return item.dateText
        case .service(let request):
            let preference = mode != .history && request.preferred != nil
            guard let date = preference ? request.preferred : request.updated else { return "" }
            let value = date.formatted(.dateTime.day().month(.abbreviated).year().hour().minute()
                .locale(PPOrderHistoryLocale))
            return joined([PPOrderHistoryText(preference ? "svc_time" : "svc_last_update"), value])
        }
    }

    private var priceText: String {
        switch entry {
        case .product(let item): return item.reviewSummary.isEmpty ? item.amountText : item.reviewSummary
        case .service(let request): return request.price.isEmpty ? PPOrderHistoryText("svc_unknown") : request.price
        }
    }

    private var priceLabel: String {
        switch entry {
        case .product(let item):
            return item.reviewSummary.isEmpty && !item.amountText.isEmpty ? PPOrderHistoryText("order_history_total") : ""
        case .service(let request):
            return request.price.isEmpty ? "" : PPOrderHistoryText("order_history_quote")
        }
    }

    private var priceNeedsLine: Bool {
        switch entry {
        case .product(let item): return !item.reviewSummary.isEmpty || item.amountText.count > 15
        case .service(let request): return request.price.isEmpty || request.price.count > 15
        }
    }

    private func joined(_ parts: [String], separator: String = " · ") -> String {
        parts.filter { !$0.isEmpty }.joined(separator: separator)
    }

    private var spokenSummary: String {
        var parts = [kind, title == kind ? "" : title]
        if case .service(let request) = entry, grooming && request.title != title {
            parts.append(request.title)
        }
        if saved { parts.append(PPOrderHistoryText("order_history_saved")) }
        parts += [detail, status, priceLabel, priceText, dateText]
        if mode == .hero { parts.append(reference) }
        return joined(parts, separator: ". ")
    }

    var body: some View {
        if mode == .hero {
            openButton { hero }
        } else {
            VStack(alignment: .leading, spacing: PPSpace.md) {
                openButton { identity }
                if mode == .tracker {
                    if let progress = PPOrderHistoryProgress(entry) {
                        stages(progress)
                    } else {
                        // Payment holds, split deliveries and other exceptional states
                        // keep the source label. They cannot promise a next milestone.
                        statusLabel
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(PPSpace.md)
                            .background(Color.ppBackground, in: RoundedRectangle(cornerRadius: PPSpace.base))
                            .accessibilityHidden(true)
                    }
                }
            }
            .padding(.vertical, 14)
        }
    }

    private func openButton<Content: View>(@ViewBuilder label: () -> Content) -> some View {
        Button(action: open) {
            label()
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .multilineTextAlignment(.leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(PPOrderHistoryPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenSummary)
        .accessibilityHint(PPOrderHistoryText(service ? "order_history_service_hint" : "order_history_row_accessibility_hint"))
    }

    private var identity: some View {
        let stacked = typeSize.isAccessibilitySize
        let below = typeSize >= .xxLarge || priceNeedsLine
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: PPSpace.sm))
            : AnyLayout(HStackLayout(spacing: PPSpace.md))
        return VStack(alignment: .leading, spacing: PPSpace.sm) {
            layout {
                artwork(side: 48)
                if below {
                    itemDescription
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: PPSpace.md) {
                            itemDescription.frame(minWidth: 112, idealWidth: 112, maxWidth: .infinity)
                            price.fixedSize(horizontal: true, vertical: true)
                        }
                        VStack(alignment: .leading, spacing: PPSpace.xs) {
                            itemDescription
                            Text(verbatim: joined([priceLabel, priceText], separator: " "))
                                .font(PPOrderHistoryTypography.headline(16))
                                .foregroundStyle(Color.ppTextPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                if !stacked { chevron }
            }
            if below { price }
        }
    }

    private var itemDescription: some View {
        VStack(alignment: .leading, spacing: PPSpace.xs) {
            Text(verbatim: title)
                .font(PPOrderHistoryTypography.headline(19))
                .foregroundStyle(Color.ppTextPrimary)
                .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                .fixedSize(horizontal: false, vertical: true)
            if mode == .history { statusLabel }
            if !detail.isEmpty && (mode == .tracker || !service) {
                Text(verbatim: detail)
                    .font(PPOrderHistoryTypography.callout(14))
                    .foregroundStyle(secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var statusLabel: some View {
        HStack(spacing: PPSpace.xs) {
            Image(systemName: statusIcon)
                .font(.system(size: 15, weight: .medium))
                .accessibilityHidden(true)
            Text(verbatim: status)
                .font(PPOrderHistoryTypography.headline(16))
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(statusInk)
    }

    @ViewBuilder
    private var price: some View {
        if !priceText.isEmpty {
            let below = typeSize >= .xxLarge || priceNeedsLine
            VStack(alignment: below ? .leading : .trailing, spacing: PPSpace.xxs) {
                if !priceLabel.isEmpty {
                    Text(priceLabel)
                        .font(PPOrderHistoryTypography.callout(14))
                        .foregroundStyle(secondary)
                }
                Text(verbatim: priceText)
                    .font(PPOrderHistoryTypography.headline(17))
                    .foregroundStyle(Color.ppTextPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: Single active entry

    private var personalHeadline: String? {
        guard !saved, case .service(let request) = entry, grooming,
              request.status == "in_progress", !request.petName.isEmpty else { return nil }
        return PPOrderHistoryFormat("order_history_grooming_now", request.petName)
    }

    private var heroDetail: String {
        let amount = joined([priceLabel, priceText], separator: " ")
        if personalHeadline != nil { return joined([detail, amount]) }
        return joined([title, detail, amount])
    }

    private var hero: some View {
        let stacked = typeSize >= .xxLarge
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: PPSpace.sm))
            : AnyLayout(HStackLayout(spacing: PPSpace.xs))
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        return VStack(alignment: .leading, spacing: 0) {
            layout {
                VStack(alignment: .leading, spacing: 6) {
                    Text(saved ? PPOrderHistoryText("order_history_saved") : kind)
                        .font(PPOrderHistoryTypography.callout(15))
                        .foregroundStyle(secondary)
                    Text(verbatim: personalHeadline ?? status)
                        .font(PPOrderHistoryTypography.title(28))
                        .foregroundStyle(Color.ppTextPrimary)
                    Text(verbatim: heroDetail)
                        .font(PPOrderHistoryTypography.callout(15))
                        .foregroundStyle(Color.ppTextPrimary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                artwork(side: stacked ? 76 : (grooming ? 112 : 92))
            }
            .padding(.vertical, PPSpace.base)
            Divider().overlay(Color.ppSeparator)
            footer
        }
        .padding(.horizontal, PPSpace.lg)
        .background(Color.ppWarmPorcelain, in: shape)
        .overlay {
            if contrast == .increased { shape.strokeBorder(Color.ppTextPrimary, lineWidth: 1.5) }
        }
    }

    private var footer: some View {
        let metadata = joined([reference, dateText])
        return HStack(spacing: PPSpace.sm) {
            Image(systemName: service ? "clock" : "shippingbox")
                .font(.system(size: 16))
            Text(verbatim: metadata.isEmpty ? kind : metadata)
                .font(PPOrderHistoryTypography.callout())
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            chevron
        }
        .foregroundStyle(Color.ppTextPrimary)
        .padding(.vertical, PPSpace.sm)
        .frame(minHeight: 48)
    }

    private var chevron: some View {
        Image(systemName: "chevron.forward")
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(secondary)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private func artwork(side: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: min(side * 0.3, 24), style: .continuous)
        switch entry {
        case .product(let item):
            AppRemoteImage(
                urlString: item.imageURL, cacheKey: item.id,
                displaySize: CGSize(width: side, height: side),
                contentMode: .fill, showsRetryAction: false
            ) {
                PPPeekabooMedia(kind: .photo)
            } failurePlaceholder: {
                PPOrderHistoryImagePlaceholder()
            }
            .frame(width: side, height: side)
            .background(Color.ppSurface)
            .clipShape(shape)
            .accessibilityHidden(true)
        case .service(let request):
            if grooming && mode != .history {
                Image("PPOrderGrooming")
                    .resizable()
                    .scaledToFit()
                    .frame(width: side, height: side)
                    .accessibilityHidden(true)
            } else {
                Image(systemName: request.historySymbol)
                    .font(.system(size: side * 0.48, weight: .medium))
                    .foregroundStyle(mode == .history ? Color.ppAccentText : Color.ppTextPrimary)
                    .frame(width: side, height: side)
                    .background(mode == .history ? Color.ppAccentText.opacity(0.09) : Color.ppTextPrimary.opacity(0.065), in: shape)
                    .accessibilityHidden(true)
            }
        }
    }

    // MARK: Multiple active entries

    private func stages(_ progress: PPOrderHistoryProgress) -> some View {
        let next = saved ? "" : PPOrderHistoryFormat("order_history_next", PPOrderHistoryText(progress.nextKey))
        let action = PPOrderHistoryText(expanded ? "order_history_hide" : "order_history_stages")
        let stage = PPOrderHistoryFormat("order_history_stage_index", progress.step + 1, 4)
        let describedPath = expanded ? PPOrderHistorySteps.labels(service: service).joined(separator: ", ") : ""
        return Button(action: toggleStages) {
            VStack(alignment: .leading, spacing: PPSpace.xs) {
                currentStep(action)
                if expanded {
                    PPOrderHistorySteps(service: service, step: progress.step, tone: .ppPrimary)
                        .transition(reduceMotion ? .identity : .opacity)
                    if !dateText.isEmpty {
                        Text(verbatim: dateText)
                            .font(PPOrderHistoryTypography.callout(14))
                            .foregroundStyle(secondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                            .padding(.top, PPSpace.xs)
                    }
                } else if !next.isEmpty {
                    HStack(alignment: .center, spacing: PPSpace.sm) {
                        Circle()
                            .strokeBorder(secondary, lineWidth: 1.25)
                            .frame(width: 8, height: 8)
                            .overlay(alignment: .top) {
                                if typeSize < .xxLarge {
                                    Rectangle().fill(Color.ppSeparator)
                                        .frame(width: 1.5, height: 10).offset(y: -10)
                                }
                            }
                            .frame(width: 28)
                        Text(next)
                            .font(PPOrderHistoryTypography.callout())
                            .foregroundStyle(secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .transition(reduceMotion ? .identity : .opacity)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, PPSpace.md)
            .padding(.vertical, 9)
            .frame(minHeight: 44)
            .background(Color.ppBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(PPOrderHistoryPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(PPOrderHistoryFormat("order_history_stages_for", title))
        .accessibilityValue(joined([status, stage, next, describedPath, expanded ? dateText : ""], separator: ". "))
        .accessibilityHint(action)
    }

    private func currentStep(_ action: String) -> some View {
        let stacked = typeSize >= .xxLarge
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: PPSpace.sm))
            : AnyLayout(HStackLayout(spacing: PPSpace.sm))
        return layout {
            HStack(spacing: PPSpace.sm) {
                Image(systemName: statusIcon)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(contrast == .increased ? Color.ppTextPrimary : Color.ppAccentText)
                    .frame(width: 28, height: 28)
                    .background(Color.ppSoftRose, in: Circle())
                Text(verbatim: status)
                    .font(PPOrderHistoryTypography.headline(18))
                    .foregroundStyle(Color.ppTextPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: PPSpace.xs) {
                Text(action).font(PPOrderHistoryTypography.headline(15))
                Image(systemName: "chevron.down")
                    .font(.system(size: 12, weight: .medium))
                    .rotationEffect(.degrees(expanded ? 180 : 0))
            }
            .fixedSize(horizontal: !stacked, vertical: true)
            .foregroundStyle(contrast == .increased ? Color.ppTextPrimary : Color.ppAccentText)
        }
    }
}

@available(iOS 17.0, *)
private struct PPOrderHistorySteps: View {
    private enum Milestone: Int, CaseIterable {
        case first, second, third, fourth
    }

    let service: Bool
    let step: Int
    let tone: Color
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorSchemeContrast) private var contrast

    static func labels(service: Bool) -> [String] {
        let keys = service
            ? ["order_history_sent", "order_history_accepted", "order_history_started", "order_history_done"]
            : ["order_history_placed", "order_history_preparing", "order_history_on_way", "order_history_received"]
        return keys.map(PPOrderHistoryText)
    }

    var body: some View {
        let steps = Self.labels(service: service)
        Group {
            if typeSize >= .xxLarge {
                VStack(alignment: .leading, spacing: PPSpace.sm) {
                    ForEach(Milestone.allCases, id: \.self) { milestone in
                        let index = milestone.rawValue
                        HStack(spacing: PPSpace.md) {
                            marker(index)
                            caption(steps[index], index)
                        }
                    }
                }
            } else {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(Milestone.allCases, id: \.self) { milestone in
                        let index = milestone.rawValue
                        VStack(spacing: 5) {
                            ZStack {
                                HStack(spacing: 0) {
                                    connector(index, hidden: index == 0)
                                    connector(index + 1, hidden: index == steps.count - 1)
                                }
                                marker(index)
                            }
                            caption(steps[index], index)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 2)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, -PPSpace.sm)
            }
        }
        .padding(.top, PPSpace.xs)
        .accessibilityHidden(true)
    }

    private func connector(_ destination: Int, hidden: Bool) -> some View {
        Rectangle()
            .fill(destination <= step ? tone : Color.ppBorder)
            .frame(maxWidth: .infinity)
            .frame(height: contrast == .increased ? 3 : 2)
            .opacity(hidden ? 0 : 1)
    }

    private func marker(_ index: Int) -> some View {
        ZStack {
            if index == step {
                Circle().fill(Color.ppSurface)
                    .overlay { Circle().fill(tone.opacity(0.14)) }
                    .frame(width: 36, height: 36)
                Circle().fill(tone).frame(width: 28, height: 28)
                Image(systemName: service ? "pawprint.fill" : "shippingbox")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color(uiColor: PPOrderStatusContrastingForegroundColor(
                        UIColor(tone), UITraitCollection(userInterfaceStyle: colorScheme == .dark ? .dark : .light)
                    )))
            } else if index < step {
                Circle().fill(Color.ppSurface)
                    .overlay { Circle().fill(tone.opacity(0.12)) }
                    .frame(width: 24, height: 24)
                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color.ppTextPrimary)
            } else {
                Circle().fill(Color.ppSurface)
                    .overlay { Circle().strokeBorder(Color.ppTextSecondary.opacity(contrast == .increased ? 1 : 0.5),
                                                     lineWidth: 1.5) }
                    .frame(width: 12, height: 12)
            }
        }
        .frame(width: 36, height: 36)
    }

    private func caption(_ text: String, _ index: Int) -> some View {
        Text(text)
            .font(index == step ? PPOrderHistoryTypography.headline(13) : PPOrderHistoryTypography.caption())
            .foregroundStyle(index == step ? Color.ppTextPrimary : Color.ppTextSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

@available(iOS 17.0, *)
private struct PPOrderHistoryNotice: View {
    let message: String
    var cached = false
    let retry: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: PPSpace.sm))
            : AnyLayout(HStackLayout(spacing: PPSpace.md))
        let tone = cached ? Color.ppWarning : Color.ppError
        layout {
            Label {
                Text(message)
                    .font(PPOrderHistoryTypography.callout())
                    .foregroundStyle(Color.ppTextPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: cached ? "icloud.slash" : "exclamationmark.circle")
                    .foregroundStyle(tone)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: retry) {
                Text(PPOrderHistoryText("retry"))
                    .font(PPOrderHistoryTypography.headline(15))
                    .foregroundStyle(Color.ppAccentText)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(message)
        }
        .padding(.horizontal, PPSpace.base)
        .padding(.vertical, PPSpace.sm)
        .background(tone.opacity(0.07), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .contain)
    }
}

@available(iOS 17.0, *)
private struct PPOrderHistoryImagePlaceholder: View {
    var body: some View {
        ZStack {
            Color.ppSecondarySurface
            Image(systemName: "shippingbox.fill")
                .font(.system(size: 21, weight: .semibold))
                .foregroundStyle(Color.ppAccentText.opacity(0.78))
        }
    }
}

@available(iOS 17.0, *)
private struct PPOrderHistoryNavButton: View {
    let symbol: String
    var fontWeight: Font.Weight = .regular
    let accessibilityLabel: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: fontWeight))
                .foregroundStyle(Color.ppTextPrimary)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PPOrderHistoryPressStyle())
        .accessibilityLabel(accessibilityLabel)
    }
}

@available(iOS 17.0, *)
private struct PPOrderHistoryPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(
                reduceMotion || !configuration.isPressed || !isEnabled
                    ? 1
                    : 0.98
            )
            .opacity(!isEnabled ? 0.42 : (configuration.isPressed ? 0.78 : 1))
            .animation(
                reduceMotion
                    ? nil
                    : .spring(response: 0.22, dampingFraction: 0.88),
                value: configuration.isPressed
            )
    }
}

@available(iOS 17.0, *)
private extension View {
    func ppOrderHistorySurface() -> some View {
        modifier(PPOrderHistorySurfaceModifier())
    }
}

@available(iOS 17.0, *)
private struct PPOrderHistorySurfaceModifier: ViewModifier {
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous)
        let highContrast = contrast == .increased
        content
            .background(Color.ppSurface, in: shape)
            .overlay {
                shape.strokeBorder(highContrast ? Color.ppTextPrimary.opacity(0.64) : Color.clear, lineWidth: 1.5)
                    .allowsHitTesting(false)
            }
    }
}
