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
                            notices
                            history(results)
                            pagination
                            if store.scope != .services && !store.snapshot.items.isEmpty && !store.hasActiveQuery {
                                productSummary
                            }
                        }
                        .padding(.horizontal, PPSpace.screenMargin)
                        .padding(.top, PPSpace.base)
                        .padding(.bottom, 128)
                        .frame(maxWidth: 680)
                        .frame(maxWidth: .infinity)
                    }
                    .id("order-history-top")
                }
                .scrollDismissesKeyboard(.interactively)
                .refreshable { store.requestRefresh() }
                .onChange(of: store.scope) { _, _ in proxy.scrollTo("order-history-top", anchor: .top) }
                .onChange(of: store.selectedFilterID) { _, _ in proxy.scrollTo("order-history-top", anchor: .top) }
                .onChange(of: store.searchText) { _, _ in
                    if pinsHeader { proxy.scrollTo("order-history-top", anchor: .top) }
                }
            }
        }
        .background(Color.ppBackground.ignoresSafeArea())
        .environment(\.layoutDirection, Language.isRTL() ? .rightToLeft : .leftToRight)
        .environment(\.locale, PPOrderHistoryLocale)
        .animation(reduceMotion ? nil : .snappy(duration: 0.24, extraBounce: 0), value: store.scope)
    }

    // MARK: Search and scope

    private func header(_ results: PPOrderHistoryResults) -> some View {
        VStack(spacing: PPSpace.md) {
            navigationHeader
            HStack(spacing: PPSpace.sm) {
                searchField
                statusMenu
            }
            ViewThatFits(in: .horizontal) {
                scopeBar(results, icons: true)
                scopeBar(results, icons: false)
                scopeBar(results, icons: true, stacked: true)
            }
            .padding(3)
            .background(controlFill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .padding(.horizontal, PPSpace.screenMargin)
        .padding(.vertical, PPSpace.md)
        .frame(maxWidth: 680)
        .frame(maxWidth: .infinity)
        .background(Color.ppSurface.ignoresSafeArea(edges: .top))
    }

    private var navigationHeader: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            HStack(spacing: PPSpace.sm) {
                if store.snapshot.showsBackButton {
                    PPOrderHistoryNavButton(
                        symbol: store.snapshot.navigationSymbol, fontWeight: .bold,
                        accessibilityLabel: store.snapshot.navigationAccessibilityLabel,
                        action: store.requestBack
                    )
                }
                if !dynamicTypeSize.isAccessibilitySize { title }
                Spacer(minLength: 0)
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
            if dynamicTypeSize.isAccessibilitySize { title }
        }
    }

    private var title: some View {
        Text(PPOrderHistoryText("OrderHistory"))
            .font(PPOrderHistoryTypography.display(29))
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

    private func scopeBar(_ results: PPOrderHistoryResults, icons: Bool, stacked: Bool = false) -> some View {
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 2)) : AnyLayout(HStackLayout(spacing: 2))
        return layout {
            ForEach(PPOrderHistoryScope.allCases, id: \.self) { scope in
                let selected = store.scope == scope
                let count = countText(scope, results)
                Button {
                    searching = false
                    store.select(scope)
                } label: {
                    HStack(spacing: 5) {
                        if icons && scope != .all {
                            Image(systemName: scope == .products ? "bag" : "pawprint")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(selected ? Color.ppAccentText : Color.ppTextSecondary)
                        }
                        Text(scope.title).font(PPOrderHistoryTypography.headline(15))
                        if let count {
                            Text(count).font(PPOrderHistoryTypography.caption()).monospacedDigit()
                        }
                    }
                    .foregroundStyle(selected ? Color.ppTextPrimary : Color.ppTextSecondary)
                    .fixedSize(horizontal: !stacked, vertical: true)
                    .padding(.horizontal, PPSpace.xs)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background {
                        if selected {
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .fill(Color.ppSurface)
                                .shadow(color: Color.black.opacity(0.08), radius: 3, y: 1)
                                .overlay {
                                    if contrast == .increased {
                                        RoundedRectangle(cornerRadius: 13).strokeBorder(Color.ppTextPrimary)
                                    }
                                }
                        }
                    }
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
                .foregroundStyle(selected ? Color.white : Color.ppAccentText)
                .frame(width: 48, height: 48)
                .background(selected ? Color.ppPrimary : controlFill,
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous))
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

    @ViewBuilder
    private var notices: some View {
        if store.scope != .services {
            if store.snapshot.isInitialLoading {
                loading("order_history_loading_products")
            } else if let error = store.snapshot.errorMessage {
                PPOrderHistoryNotice(message: PPOrderHistoryFormat("order_history_product_issue", error)) {
                    store.delegate?.orderHistorySurfaceDidRequestRefresh()
                }
            } else if store.snapshot.isShowingCachedData {
                PPOrderHistoryNotice(message: PPOrderHistoryText(store.snapshot.items.isEmpty
                    ? "order_history_product_cache_empty" : "order_history_product_cache"), cached: true) {
                    store.delegate?.orderHistorySurfaceDidRequestRefresh()
                }
            }
        }
        if store.scope != .products && (!store.snapshot.customerUID.isEmpty || store.scope == .services) {
            if store.services.isLoading {
                loading("order_history_loading_services")
            } else if let error = store.services.errorMessage {
                PPOrderHistoryNotice(message: PPOrderHistoryFormat("order_history_service_issue", error)) {
                    store.loadServices?(false)
                }
            } else if store.services.isCached {
                PPOrderHistoryNotice(message: PPOrderHistoryText(store.services.items.isEmpty
                    ? "order_history_service_cache_empty" : "order_history_service_cache"), cached: true) {
                    store.loadServices?(false)
                }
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
        if !results.tracking.isEmpty {
            sectionHeading("order_history_tracking", detail: store.scope == .all
                           ? PPOrderHistoryText("order_history_latest_by_type") : "")
            ForEach(results.tracking) { entry in
                card(entry, tracking: true).ppOrderHistorySurface()
            }
        }
        if !results.remaining.isEmpty {
            let heading = results.tracking.isEmpty
                ? (store.scope == .services ? "svc_requests" : "order_history_list_title")
                : (store.scope == .services ? "order_history_other_services" : "order_history_other")
            sectionHeading(heading, detail: results.remaining.count.formatted(.number.locale(PPOrderHistoryLocale)))
                .padding(.top, results.tracking.isEmpty ? 0 : PPSpace.xs)
            LazyVStack(spacing: 0) {
                ForEach(results.remaining) { entry in
                    if entry.id != results.remaining.first?.id {
                        Divider().padding(.horizontal, PPSpace.base)
                    }
                    card(entry, tracking: false)
                }
            }
            .ppOrderHistorySurface()
        } else if results.tracking.isEmpty && canShowEmpty {
            emptyState
        }
    }

    private func sectionHeading(_ key: String, detail: String) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: PPSpace.xs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: PPSpace.sm))
        return layout {
            Text(PPOrderHistoryText(key))
                .font(PPOrderHistoryTypography.title(19))
                .foregroundStyle(Color.ppTextPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
            if !detail.isEmpty {
                Text(detail)
                    .font(PPOrderHistoryTypography.callout(14))
                    .foregroundStyle(Color.ppTextSecondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func card(_ entry: PPOrderHistoryEntry, tracking: Bool) -> some View {
        PPOrderHistoryJourneyCard(entry: entry, tracking: tracking,
                                  accessibilitySize: dynamicTypeSize.isAccessibilitySize) {
            searching = false
            store.open(entry)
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
        return VStack(spacing: PPSpace.xs) {
            Text(PPOrderHistoryFormat("order_history_product_total", store.snapshot.totalSpentText))
                .font(PPOrderHistoryTypography.headline(15))
            Text(counts).font(PPOrderHistoryTypography.caption())
        }
        .foregroundStyle(Color.ppTextSecondary)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, PPSpace.md)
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
private struct PPOrderHistoryJourneyCard: View {
    let entry: PPOrderHistoryEntry
    let tracking: Bool
    let accessibilitySize: Bool
    let open: () -> Void
    @Environment(\.colorSchemeContrast) private var contrast

    private var service: Bool {
        if case .service = entry { return true }
        return false
    }

    private var kind: String {
        PPOrderHistoryText(service ? "order_history_service_request" : "order_history_product_order")
    }

    private var title: String {
        switch entry {
        case .product(let item): return item.productTitle.isEmpty ? kind : item.productTitle
        case .service(let request): return request.title.isEmpty ? kind : request.title
        }
    }

    private var detail: String {
        switch entry {
        case .product(let item):
            return item.quantity > 0 ? PPOrderHistoryFormat("order_history_qty", item.quantity) : ""
        case .service(let request):
            return [request.petName, request.business].filter { !$0.isEmpty }.joined(separator: " · ")
        }
    }

    private var status: String {
        switch entry {
        case .product(let item): return item.statusTitle
        case .service(let request): return request.historyStatus
        }
    }

    private var tone: Color {
        switch entry {
        case .product(let item):
            return Color(uiColor: PPOrderStatusAccentColorForKey(item.statusKey))
        case .service(let request):
            switch request.status {
            case "requested": return .ppAccentText
            case "accepted", "completed": return .ppSuccess
            case "in_progress": return .ppInfo
            case "disputed": return .ppWarning
            default: return .ppTextSecondary
            }
        }
    }

    private var dateText: String {
        switch entry {
        case .product(let item): return item.dateText
        case .service(let request):
            let preference = tracking && request.preferred != nil
            guard let date = preference ? request.preferred : request.updated else { return "" }
            let value = date.formatted(.dateTime.day().month(.abbreviated).year().hour().minute()
                .locale(PPOrderHistoryLocale))
            return PPOrderHistoryText(preference ? "svc_time" : "svc_last_update") + " · " + value
        }
    }

    private var priceText: String {
        switch entry {
        case .product(let item): return item.reviewSummary.isEmpty ? item.amountText : item.reviewSummary
        case .service(let request): return request.price.isEmpty ? PPOrderHistoryText("svc_unknown") : request.price
        }
    }

    private var priceLabel: String {
        if case .service(let request) = entry, !request.price.isEmpty { return PPOrderHistoryText("svc_price") }
        return ""
    }

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 10) {
                if tracking { topLine }
                identity
                if tracking {
                    progress
                    Divider().overlay(Color.ppSeparator)
                    footer
                }
            }
            .padding(.horizontal, PPSpace.base)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .multilineTextAlignment(.leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(PPOrderHistoryPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenSummary)
        .accessibilityHint(PPOrderHistoryText(service ? "order_history_service_hint" : "order_history_row_accessibility_hint"))
    }

    private var topLine: some View {
        let layout = accessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: PPSpace.sm))
            : AnyLayout(HStackLayout(spacing: PPSpace.sm))
        return layout {
            Label(kind, systemImage: service ? "pawprint" : "bag")
                .font(PPOrderHistoryTypography.headline(15))
                .foregroundStyle(Color.ppTextSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            statusLabel
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(tone.opacity(0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var statusLabel: some View {
        HStack(spacing: 5) {
            Circle().fill(tone).frame(width: 7, height: 7)
            Text(status)
                .font(PPOrderHistoryTypography.headline(13))
                .foregroundStyle(contrast == .increased ? Color.ppTextPrimary : statusInk)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var statusInk: Color {
        // Semantic orange and green are made for symbols. Keep small text legible.
        if case .service(let request) = entry, request.status == "requested" {
            return .ppAccentText
        }
        return .ppTextPrimary
    }

    private var identity: some View {
        let layout = accessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: PPSpace.sm))
            : AnyLayout(HStackLayout(spacing: PPSpace.md))
        return layout {
            preview
            VStack(alignment: .leading, spacing: PPSpace.xs) {
                Text(title)
                    .font(PPOrderHistoryTypography.headline(18))
                    .foregroundStyle(Color.ppTextPrimary)
                    .lineLimit(accessibilitySize ? nil : 2)
                    .fixedSize(horizontal: false, vertical: true)
                if !tracking {
                    compactMetadata
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: PPSpace.xs) {
                        if tracking { metadata } else { statusLabel }
                        Spacer(minLength: PPSpace.xs)
                        price
                    }
                    VStack(alignment: .leading, spacing: PPSpace.xs) {
                        if tracking { metadata } else { statusLabel }
                        price
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !tracking && !accessibilitySize { chevron }
        }
    }

    @ViewBuilder
    private var metadata: some View {
        if !detail.isEmpty {
            Text(detail)
                .font(PPOrderHistoryTypography.callout(15))
                .foregroundStyle(Color.ppTextSecondary)
                .lineLimit(accessibilitySize ? nil : 2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var price: some View {
        let layout = accessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: PPSpace.xxs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: PPSpace.xs))
        return layout {
            if !priceLabel.isEmpty {
                Text(priceLabel)
                    .font(PPOrderHistoryTypography.caption())
                    .foregroundStyle(Color.ppTextSecondary)
            }
            Group {
                if case .product(let item) = entry, item.reviewSummary.isEmpty {
                    Text(verbatim: item.amountText).environment(\.layoutDirection, .leftToRight)
                } else {
                    Text(verbatim: priceText)
                }
            }
            .font(PPOrderHistoryTypography.headline(16))
            .foregroundStyle(Color.ppTextPrimary)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var preview: some View {
        let side: CGFloat = tracking ? 54 : 46
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        switch entry {
        case .product(let item):
            AppRemoteImage(
                urlString: item.imageURL, cacheKey: item.id,
                displaySize: CGSize(width: side, height: side),
                contentMode: .fill, showsRetryAction: false
            ) {
                PPOrderHistoryImagePlaceholder()
            } failurePlaceholder: {
                PPOrderHistoryImagePlaceholder()
            }
            .frame(width: side, height: side)
            .background(Color.ppSurface)
            .clipShape(shape)
            .overlay { shape.strokeBorder(Color.ppBorder, lineWidth: 0.5) }
            .accessibilityHidden(true)
        case .service(let request):
            let symbol = request.historySymbol
            let tint = symbol == "drop" ? Color.ppQuickActionServices : Color.ppAccentText
            Image(systemName: symbol)
                .font(.system(size: tracking ? 25 : 21, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: side, height: side)
                .background(tint.opacity(0.10), in: shape)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private var progress: some View {
        switch entry {
        case .service(let request):
            if let step = request.trackingStep {
                PPOrderHistorySteps(service: true, step: step, tone: tone)
            } else {
                Label(PPOrderHistoryText("svc_review"), systemImage: "exclamationmark.bubble")
                    .font(PPOrderHistoryTypography.callout())
                    .foregroundStyle(Color.ppTextSecondary)
            }
        case .product(let item):
            if let step = productStep(item) {
                PPOrderHistorySteps(service: false, step: step,
                                    tone: Color(uiColor: PPOrderStatusMarkerColorForKey(item.statusKey)))
            } else {
                // Partial, delayed and payment states keep their canonical exception marker.
                PPOrderLivingHandoffRail(
                    statusKey: item.statusKey, statusTitle: item.statusTitle,
                    fallbackStatusSymbol: PPOrderStatusSymbolNameForKey(item.statusKey),
                    accent: tone, isRightToLeft: Language.isRTL(),
                    presentation: .compact, showsFooter: false, animatesContinuously: false
                )
                .accessibilityHidden(true)
            }
        }
    }

    private func productStep(_ item: PPOrderHistoryItem) -> Int? {
        // Use the same customer-visible status as Order Details, never a list filter bucket.
        guard let journey = PPOrderLivingHandoffRail.companionJourney(for: item.statusKey) else { return nil }
        switch journey.steps[journey.current].key {
        case "pending": return 0
        case "preparing_for_shipment", "ready_for_delivery", "delivery_partner_assigned": return 1
        case "on_the_way": return 2
        case "delivered", "completed": return 3
        default: return nil
        }
    }

    private var footer: some View {
        HStack(spacing: PPSpace.sm) {
            if case .product(let item) = entry {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: PPSpace.md) {
                        reference(item)
                        Text(dateText).fixedSize()
                    }
                    VStack(alignment: .leading, spacing: PPSpace.xs) {
                        reference(item)
                        Text(dateText)
                    }
                }
            } else if !dateText.isEmpty {
                Label(dateText, systemImage: "clock")
            } else {
                Text(PPOrderHistoryText("svc_detail"))
            }
            Spacer(minLength: 0)
            chevron
        }
        .font(PPOrderHistoryTypography.caption(14))
        .foregroundStyle(Color.ppTextSecondary)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func reference(_ item: PPOrderHistoryItem) -> some View {
        Text(item.reference)
            .font(PPOrderHistoryTypography.headline(14))
            .environment(\.layoutDirection, .leftToRight)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var compactMetadata: some View {
        if case .product(let item) = entry {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: PPSpace.sm) {
                    metadata
                    reference(item)
                }
                VStack(alignment: .leading, spacing: PPSpace.xxs) {
                    metadata
                    reference(item)
                }
            }
            .foregroundStyle(Color.ppTextSecondary)
        } else if !detail.isEmpty {
            metadata
        } else if !dateText.isEmpty {
            Text(dateText)
                .font(PPOrderHistoryTypography.caption())
                .foregroundStyle(Color.ppTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var chevron: some View {
        Image(systemName: "chevron.forward")
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(Color.ppTextSecondary)
            .accessibilityHidden(true)
    }

    private var spokenSummary: String {
        var parts = [kind, title == kind ? "" : title, detail, status, priceLabel, priceText, dateText]
        if case .product(let item) = entry { parts.append(item.reference) }
        return parts.filter { !$0.isEmpty }.joined(separator: ". ")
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

    private var labels: [String] {
        let keys = service
            ? ["order_history_sent", "order_history_accepted", "order_history_started", "order_history_done"]
            : ["order_history_placed", "order_history_preparing", "order_history_on_way", "order_history_received"]
        return keys.map(PPOrderHistoryText)
    }

    var body: some View {
        let steps = labels
        Group {
            if typeSize.isAccessibilitySize {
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
        .frame(width: 36, height: 32)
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
    var fontWeight: Font.Weight = .semibold
    let accessibilityLabel: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: fontWeight))
                .foregroundStyle(Color.ppTextPrimary)
                .frame(width: 44, height: 44)
                .ppNavigationControlSurface()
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
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous)
        let highContrast = contrast == .increased
        content
            .background(Color.ppSurface, in: shape)
            .overlay {
                shape.strokeBorder(highContrast ? Color.ppTextPrimary.opacity(0.56) : Color.ppBorder.opacity(0.76),
                                   lineWidth: highContrast ? 1.5 : 0.75)
                    .allowsHitTesting(false)
            }
            .shadow(color: highContrast ? .clear : Color.black.opacity(colorScheme == .dark ? 0.12 : 0.035),
                    radius: 8, y: 3)
    }
}
