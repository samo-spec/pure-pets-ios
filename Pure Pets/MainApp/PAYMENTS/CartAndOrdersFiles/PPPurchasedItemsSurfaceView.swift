import SwiftUI

private enum PurchaseType {
    static let title = Font.custom("Beiruti-Bold", size: 22, relativeTo: .title2)
    static let heading = Font.custom("Beiruti-Bold", size: 20, relativeTo: .headline)
    static let action = Font.custom("Beiruti-Bold", size: 17, relativeTo: .body)
    static let body = Font.custom("Beiruti-Medium", size: 17, relativeTo: .body)
    static let caption = Font.custom("Beiruti-Medium", size: 15, relativeTo: .subheadline)
}

struct PPPurchasedItemsScreen: View {
    @ObservedObject var store: PPPurchasedItemsSurfaceStore
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var searching: Bool

    var body: some View {
        VStack(spacing: 0) {
            navigation
            if let message = store.message { notice(message) }
            switch store.phase {
            case .loading:
                Spacer()
                ProgressView(PPPurchasedText("purchases_loading"))
                    .font(PurchaseType.body)
                    .accessibilityIdentifier("pp.purchases.loading")
                Spacer()
            case .failed:
                emptyState("purchases_load_error", action: "Retry", id: "retry") { store.reload() }
            case .signedOut:
                emptyState("purchases_account_changed", action: "purchases_close", id: "close") {
                    store.presenter?.close()
                }
            case .ready:
                if store.productCount == 0 {
                    emptyState("purchased_items_empty_title", detail: "purchases_order_empty",
                               action: "purchases_explore", id: "explore") {
                        store.presenter?.close(toRoot: true)
                    }
                } else {
                    history
                }
            }
        }
        .frame(maxWidth: 760, maxHeight: .infinity, alignment: .top)
        .frame(maxWidth: .infinity)
        .background(Color.ppSurface.ignoresSafeArea())
        .foregroundColor(.ppTextPrimary)
        .tint(.ppAccentText)
        .environment(\.layoutDirection, Language.isRTL() ? .rightToLeft : .leftToRight)
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("CartUpdated"))) { _ in
            store.refreshCart()
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("PPStoreBranchInventoryDidUpdateNotification"))) { _ in
            store.refreshCart()
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("kCartStoreBranchChangedNotification"))) { _ in
            store.refreshCart()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            store.refreshCart()
        }
    }

    private var navigation: some View {
        let stacked = typeSize >= .xxLarge
        return VStack(spacing: PPSpace.xs) {
            HStack(spacing: 0) {
                HStack(spacing: 0) {
                    Button { store.presenter?.close() } label: {
                        Image(systemName: "chevron.backward")
                            .font(.headline)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("pp.purchases.back")
                    .accessibilityLabel(Text(PPPurchasedText("purchases_menu_back")))
                    if store.phase != .signedOut {
                        Button {
                            searching = false
                            store.reload()
                        } label: {
                            ZStack {
                                if store.refreshing { ProgressView() }
                                else { Image(systemName: "arrow.clockwise") }
                            }
                            .foregroundColor(.ppTextSecondary)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                        }
                        .accessibilityLabel(Text(PPPurchasedText("purchases_reload")))
                        .accessibilityIdentifier("pp.purchases.refresh")
                        .disabled(!store.canChangeSelection)
                    }
                }
                .frame(width: stacked ? nil : 88, alignment: .leading)
                if stacked {
                    Spacer(minLength: PPSpace.sm)
                } else {
                    title.frame(maxWidth: .infinity)
                }
                if store.phase != .signedOut {
                    cart.frame(width: stacked ? nil : 88, alignment: .trailing)
                } else if !stacked {
                    Color.clear.frame(width: 88, height: 44).accessibilityHidden(true)
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, PPSpace.sm)
            if stacked { title.padding(.horizontal, PPSpace.screenMargin) }
            if #unavailable(iOS 16.0), store.phase != .signedOut,
               store.cartCount > 0, !store.cartTotal.isEmpty {
                Text(store.cartTotal)
                    .font(PurchaseType.caption)
                    .foregroundColor(.ppTextSecondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.horizontal, PPSpace.screenMargin)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, PPSpace.xs)
    }

    private var title: some View {
        Text(PPPurchasedText("purchases_title"))
            .font(PurchaseType.title)
            .multilineTextAlignment(.center)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("pp.purchases.title")
            .fixedSize(horizontal: false, vertical: true)
    }

    private func openCart() {
        searching = false
        store.openCart()
    }

    private var cart: some View {
        let total = store.cartTotal
        let count = PPPurchasedNumber(store.cartCount)
        return Button(action: openCart) {
            HStack(spacing: PPSpace.xs) {
                Image(systemName: "bag")
                if store.cartCount > 0 {
                    let quantity = Text(count).font(PurchaseType.action).monospacedDigit()
                    if #available(iOS 16.0, *), !total.isEmpty, !typeSize.isAccessibilitySize {
                        ViewThatFits(in: .horizontal) {
                            VStack(alignment: .leading, spacing: 0) {
                                quantity
                                Text(total).font(PurchaseType.caption)
                            }
                            .fixedSize(horizontal: true, vertical: true)
                            quantity
                        }
                    } else {
                        quantity
                    }
                }
            }
            .foregroundColor(.ppAccentText)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(PPPurchasedFormat("purchases_cart_count", count)))
        .accessibilityValue(Text(total))
        .accessibilityIdentifier("pp.purchases.cart")
        .disabled(!store.canUseCart)
    }

    private var history: some View {
        ScrollViewReader { scroll in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                    search.id("pp.purchases.start")
                    Section {
                        if store.visibleItems.isEmpty {
                            VStack(spacing: PPSpace.md) {
                                Text(PPPurchasedText("purchases_search_empty")).font(PurchaseType.heading)
                                Button {
                                    searching = false
                                    store.resetFilters()
                                } label: {
                                    Text(PPPurchasedText("purchased_search_clear_button"))
                                        .font(PurchaseType.action)
                                        .frame(minWidth: 44, minHeight: 44)
                                        .contentShape(Rectangle())
                                }
                                .accessibilityIdentifier("pp.purchases.reset")
                            }
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                            .padding(PPSpace.xl)
                        } else {
                            ForEach(store.visibleItems) { product in
                                PPPurchasedProductRow(product: product, store: store, openCart: openCart)
                                    .padding(.horizontal, PPSpace.screenMargin)
                            }
                        }
                    } header: {
                        filters
                    }
                }
            }
            .onChange(of: store.query) { _ in scroll.scrollTo("pp.purchases.start", anchor: .top) }
            .onChange(of: store.filter) { _ in scroll.scrollTo("pp.purchases.start", anchor: .top) }
        }
    }

    private var search: some View {
        HStack(spacing: PPSpace.sm) {
            Image(systemName: "magnifyingglass").accessibilityHidden(true)
            TextField(PPPurchasedText("purchases_search"), text: $store.query)
                .font(PurchaseType.body)
                .foregroundColor(.ppTextPrimary)
                .submitLabel(.search)
                .focused($searching)
                .disableAutocorrection(true)
                .accessibilityIdentifier("pp.purchases.search")
                .accessibilityLabel(Text(PPPurchasedText("purchases_search")))
            if !store.query.isEmpty {
                Button { store.query = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .frame(width: 44, height: 44)
                }
                .accessibilityIdentifier("pp.purchases.clear")
                .accessibilityLabel(Text(PPPurchasedText("purchases_search_clear")))
            }
        }
        .foregroundColor(.ppTextSecondary)
        .frame(minHeight: 44)
        .padding(.leading, PPSpace.md)
        .padding(.trailing, store.query.isEmpty ? PPSpace.md : 0)
        .background(Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous))
        .padding(.horizontal, PPSpace.screenMargin)
        .padding(.vertical, PPSpace.xs)
    }

    private var filters: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: PPSpace.lg) {
                    ForEach(PPPurchaseFilter.allCases, id: \.self) { filter in
                        let selected = store.filter == filter
                        Button {
                            searching = false
                            store.filter = filter
                        } label: {
                            Text(PPPurchasedText(filter.titleKey))
                                .font(PurchaseType.action)
                                .foregroundColor(selected ? .ppAccentText : .ppTextSecondary)
                                .fixedSize()
                                .frame(minWidth: 44, minHeight: 44)
                                .contentShape(Rectangle())
                                .overlay(alignment: .bottom) {
                                    if selected {
                                        Capsule().fill(Color.ppAccentText).frame(height: 2)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .id(filter)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityIdentifier("pp.purchases.filter.\(filter.rawValue)")
                    }
                }
                .padding(.horizontal, PPSpace.screenMargin)
            }
            .onChange(of: store.filter) { choice in
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
                    proxy.scrollTo(choice, anchor: .center)
                }
            }
        }
        .background(Color.ppSurface)
        .overlay(alignment: .bottom) { Divider() }
    }

    private func notice(_ message: String) -> some View {
        HStack(spacing: PPSpace.sm) {
            Text(message)
                .font(PurchaseType.caption)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button { store.message = nil } label: {
                Image(systemName: "xmark").frame(width: 44, height: 44)
            }
            .accessibilityLabel(Text(PPPurchasedText("purchases_close")))
        }
        .padding(.horizontal, PPSpace.screenMargin)
        .background(Color.ppSecondarySurface)
    }

    private func emptyState(_ title: String, detail: String? = nil, action: String,
                            id: String, perform: @escaping () -> Void) -> some View {
        GeometryReader { bounds in
            ScrollView {
                VStack(spacing: PPSpace.md) {
                    Text(PPPurchasedText(title)).font(PurchaseType.heading)
                    if let detail {
                        Text(PPPurchasedText(detail)).font(PurchaseType.body).foregroundColor(.ppTextSecondary)
                    }
                    Button(action: perform) {
                        Text(PPPurchasedText(action))
                            .font(PurchaseType.action)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("pp.purchases.\(id)")
                }
                .padding(PPSpace.xl)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: bounds.size.height)
            }
        }
    }
}

private struct PPPurchasedProductRow: View {
    let product: PPPurchasedProduct
    @ObservedObject var store: PPPurchasedItemsSurfaceStore
    let openCart: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.horizontalSizeClass) private var widthClass
    @ScaledMetric(relativeTo: .body) private var mediaSide: CGFloat = 104

    private var amount: Int { store.quantity(product) }
    private var remaining: Int { store.limit(for: product) }
    private var processing: Bool { store.addingID == product.id }

    private var side: CGFloat { min(mediaSide, widthClass == .regular ? 156 : 116) }

    var body: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            if product.availability != nil {
                identity
            } else {
                Button { store.open(product) } label: {
                    identity.contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(store.addingID != nil)
                .accessibilityIdentifier("pp.purchases.product.\(product.id)")
                .accessibilityHint(Text(PPPurchasedText("purchases_open")))
                if store.requiresSelection(product) {
                    Button { store.open(product) } label: {
                        HStack(spacing: PPSpace.xs) {
                            Text(PPPurchasedText("purchases_options"))
                                .font(PurchaseType.action)
                                .fixedSize(horizontal: false, vertical: true)
                            Image(systemName: "chevron.forward")
                                .font(.caption.weight(.semibold))
                                .accessibilityHidden(true)
                        }
                        .foregroundColor(.ppAccentText)
                        .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(store.addingID != nil)
                    .accessibilityIdentifier("pp.purchases.options.\(product.id)")
                    .padding(.leading, typeSize.isAccessibilitySize ? 0 : side + PPSpace.md)
                } else {
                    actions
                }
            }
        }
        .padding(.vertical, PPSpace.base)
        .overlay(alignment: .bottom) { Divider() }
    }

    @ViewBuilder
    private var identity: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: PPSpace.md) {
                photo
                information
            }
        } else {
            HStack(alignment: .top, spacing: PPSpace.md) {
                photo
                information
            }
        }
    }

    private var photo: some View {
        AppRemoteImage(
            urlString: product.image,
            displaySize: CGSize(width: side, height: side),
            contentMode: .fit,
            showsRetryAction: false,
            placeholder: { PPPeekabooMedia(kind: .photo) },
            failurePlaceholder: { PPPeekabooMedia(kind: .photo, showsLoadingIndicator: false) }
        )
        .padding(PPSpace.xs)
        .frame(width: side, height: side)
        .background(Color.ppSecondarySurface)
        .clipShape(RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous))
        .accessibilityHidden(true)
    }

    private var information: some View {
        VStack(alignment: .leading, spacing: PPSpace.xs) {
            Text(product.name)
                .font(PurchaseType.heading)
                .foregroundColor(.ppTextPrimary)
            if !product.detail.isEmpty {
                Text(product.detail)
            }
            if !product.price.isEmpty {
                if product.originalPrice.isEmpty {
                    Text(product.price).font(PurchaseType.action).foregroundColor(.ppTextPrimary)
                } else {
                    (Text(product.price).font(PurchaseType.action).foregroundColor(.ppTextPrimary)
                     + Text("  ") + Text(product.originalPrice).strikethrough())
                        .accessibilityLabel(Text(product.price + ", " + PPPurchasedFormat("purchases_price_was", product.originalPrice)))
                }
            }
            let history = [product.lastOrder, product.cadence].filter { !$0.isEmpty }
            if !history.isEmpty {
                Text(history.joined(separator: " · "))
                    .accessibilityValue(Text(PPPurchasedFormat("purchases_units", PPPurchasedNumber(product.record.units))))
            }
            if let reason = product.availability {
                Text(PPPurchasedText(reason))
                    .font(PurchaseType.body)
                    .foregroundColor(.ppTextSecondary)
                    .accessibilityIdentifier("pp.purchases.unavailable.\(product.id)")
            } else if let accessory = product.accessory {
                let stock = accessory.quantity <= 5
                    ? PPPurchasedFormat("purchased_stock_remaining_format", accessory.quantity)
                    : PPPurchasedText("purchased_stock_available")
                let refill = PPPurchasedText("purchased_cadence_ready_badge")
                Text(product.readyForRefill ? stock + " · " + refill : stock)
                    .foregroundColor(.ppTextPrimary)
            }
        }
        .font(PurchaseType.caption)
        .foregroundColor(.ppTextSecondary)
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var actions: some View {
        if remaining > 0 {
            if typeSize >= .xLarge {
                VStack(alignment: .leading, spacing: PPSpace.sm) {
                    stepper
                    addButton
                }
            } else {
                HStack(spacing: PPSpace.md) {
                    stepper
                    addButton
                }
            }
        } else {
            Text(PPPurchasedText("purchases_cart_limit"))
                .font(PurchaseType.body)
                .foregroundColor(.ppTextSecondary)
        }
        if store.inCart(product) > 0 || store.addedID == product.id {
            if typeSize >= .xLarge {
                VStack(alignment: .leading, spacing: 0) {
                    cartStatus
                    viewCart
                }
            } else {
                HStack(spacing: PPSpace.sm) {
                    cartStatus
                    Spacer(minLength: 0)
                    viewCart
                }
            }
        }
    }

    @ViewBuilder
    private var cartStatus: some View {
        if store.addedID == product.id && !store.confirmation.isEmpty {
            HStack(spacing: PPSpace.xs) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(.ppSuccess)
                    .accessibilityHidden(true)
                Text(store.confirmation)
                    .font(PurchaseType.action)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("pp.purchases.added.\(product.id)")
        } else {
            Text(PPPurchasedFormat("purchases_in_cart", PPPurchasedNumber(store.inCart(product))))
                .font(PurchaseType.caption)
                .foregroundColor(.ppTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var viewCart: some View {
        Button(action: openCart) {
            Text(PPPurchasedText("home_living_view_cart"))
                .font(PurchaseType.action)
                .foregroundColor(.ppAccentText)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!store.canUseCart)
        .accessibilityIdentifier("pp.purchases.viewCart.\(product.id)")
    }

    private var stepper: some View {
        HStack(spacing: PPSpace.xs) {
            quantityButton(increasing: false)
            Text(PPPurchasedNumber(amount))
                .font(PurchaseType.action)
                .monospacedDigit()
                .frame(minWidth: 30)
                .accessibilityLabel(Text(PPPurchasedFormat("purchases_quantity", PPPurchasedNumber(amount))))
                .accessibilityIdentifier("pp.purchases.quantity.\(product.id)")
            quantityButton(increasing: true)
        }
        .fixedSize()
        .background(Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous))
        .disabled(!store.canChangeSelection)
    }

    private func quantityButton(increasing: Bool) -> some View {
        let action = increasing ? "plus" : "minus"
        let allowed = increasing ? amount < remaining : amount > 1
        return Button {
            store.adjust(product, by: increasing ? 1 : -1)
        } label: {
            Image(systemName: action)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(allowed ? .ppAccentText : .ppTextTertiary)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!allowed)
        .accessibilityLabel(Text(PPPurchasedFormat(increasing ? "purchases_plus" : "purchases_minus", product.name)))
        .accessibilityIdentifier("pp.purchases.\(action).\(product.id)")
    }

    private var addButton: some View {
        Button { store.add(product) } label: {
            HStack(spacing: PPSpace.sm) {
                if processing { ProgressView().tint(.ppSurface) }
                Text(PPPurchasedText(processing ? "purchases_busy" : "purchases_add"))
                    .font(PurchaseType.action)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, PPSpace.sm)
            .padding(.vertical, PPSpace.xs)
            .frame(maxWidth: .infinity, minHeight: 44)
            .foregroundColor(.ppSurface)
            .background(Color.ppAccentText, in: RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!store.canChangeSelection)
        .opacity(store.canChangeSelection || processing ? 1 : 0.55)
        .accessibilityLabel(Text(processing ? PPPurchasedText("purchases_busy") :
            PPPurchasedFormat("purchases_add_label", PPPurchasedNumber(amount), product.name)))
        .accessibilityIdentifier("pp.purchases.add.\(product.id)")
    }
}
