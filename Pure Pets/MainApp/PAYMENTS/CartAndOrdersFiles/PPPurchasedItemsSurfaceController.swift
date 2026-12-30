import FirebaseAuth
import FirebaseFirestore
import SwiftUI
import UIKit

/// The existing menu pushes this class. All screen content and controls live
/// in the SwiftUI root. UIKit owns only the existing navigation boundary.
@MainActor
@objc(PurchasedItemsViewController)
final class PurchasedItemsViewController: UIViewController {
    private let store = PPPurchasedItemsSurfaceStore()
    private var previousNavigationBarHidden: Bool?

    override func viewDidLoad() {
        super.viewDidLoad()
        store.presenter = self
        let root = UIHostingController(rootView: PPPurchasedItemsScreen(store: store))
        addChild(root)
        root.view.frame = view.bounds
        root.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(root.view)
        root.didMove(toParent: self)
        store.start()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if previousNavigationBarHidden == nil {
            previousNavigationBarHidden = navigationController?.isNavigationBarHidden
        }
        navigationController?.setNavigationBarHidden(true, animated: animated)
        store.refreshCart()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if let previousNavigationBarHidden {
            navigationController?.setNavigationBarHidden(previousNavigationBarHidden, animated: animated)
        }
    }

    func close(toRoot: Bool = false) {
        if let navigationController, navigationController.viewControllers.count > 1 {
            if toRoot { navigationController.popToRootViewController(animated: true) }
            else { navigationController.popViewController(animated: true) }
        } else {
            dismiss(animated: true)
        }
    }
}

@MainActor
final class PPPurchasedItemsSurfaceStore: ObservableObject {
    enum Phase { case loading, ready, failed, signedOut }

    private typealias Commerce = PPAccessoryViewerLegacyBridge
    weak var presenter: PurchasedItemsViewController?
    private let session = Auth.auth().currentUser
    private var authHandle: AuthStateDidChangeListenerHandle?
    private var loadToken: UUID?
    private var products: [PPPurchasedProduct] = []
    private var repeated: [PPPurchasedProduct] = []
    private var cartQuantities: [String: Int] = [:]
    private var conflictingLines: Set<String> = []
    private var quantities: [String: Int] = [:]
    private var confirmationToken: UUID?

    @Published private(set) var phase = Phase.loading
    @Published private(set) var refreshing = false
    @Published private(set) var visibleItems: [PPPurchasedProduct] = []
    @Published private(set) var orderCount = 0
    @Published private(set) var cartCount = 0
    @Published private(set) var cartTotal = ""
    @Published private(set) var addingID: String?
    @Published private(set) var addedID: String?
    @Published private(set) var confirmation = ""
    @Published var message: String?
    @Published var query = "" { didSet { if query != oldValue { filterItems() } } }
    @Published var filter = PPPurchaseFilter.all { didSet { if filter != oldValue { filterItems() } } }

    var productCount: Int { products.count }
    var canChangeSelection: Bool { addingID == nil && !refreshing }
    var canUseCart: Bool { phase != .signedOut && addingID == nil }

    deinit {
        if let authHandle { Auth.auth().removeStateDidChangeListener(authHandle) }
    }

    func start() {
        guard authHandle == nil else { return }
        authHandle = Auth.auth().addStateDidChangeListener { [weak self] _, _ in
            DispatchQueue.main.async { _ = self?.checkSession() }
        }
        reload()
    }

    /// A controller belongs to one sign-in, even if the same UID signs back in.
    private func checkSession() -> Bool {
        guard phase != .signedOut else { return false }
        guard let session, Auth.auth().currentUser === session,
              !session.uid.isEmpty, UserManager.shared().isUserLoggedIn() else {
            loadToken = nil
            confirmationToken = nil
            phase = .signedOut
            refreshing = false
            products = []
            repeated = []
            visibleItems = []
            orderCount = 0
            cartCount = 0
            cartTotal = ""
            quantities.removeAll()
            cartQuantities.removeAll()
            conflictingLines.removeAll()
            addingID = nil
            addedID = nil
            confirmation = ""
            message = nil
            query = ""
            filter = .all
            return false
        }
        return true
    }

    func reload() {
        guard checkSession(), let uid = session?.uid, loadToken == nil, addingID == nil else { return }
        let token = UUID()
        loadToken = token
        refreshing = true
        message = nil
        if products.isEmpty { phase = .loading }
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in
            self?.failLoad(token)
        }
        Firestore.firestore().collection("Orders")
            .whereField("userId", isEqualTo: uid)
            .order(by: "createdAt", descending: true)
            .limit(to: 120)
            .getDocuments { [weak self] snapshot, error in
                DispatchQueue.main.async {
                    guard let self, self.loadToken == token, self.checkSession() else { return }
                    guard let snapshot, error == nil,
                          !snapshot.documents.isEmpty || !snapshot.metadata.isFromCache else {
                        self.failLoad(token)
                        return
                    }
                    var history = PPPurchaseHistory()
                    for document in snapshot.documents {
                        guard document.data()["userId"] as? String == uid,
                              let order = PPOrder(from: document) else { continue }
                        let date = order.completedAt ?? order.deliveredAt ?? order.paidAt
                            ?? order.paymentCollectedAt ?? order.createdAt
                        history.append(status: order.customerVisibleStatusKey(), items: order.items, date: date)
                    }
                    self.resolve(history, token: token)
                }
            }
    }

    private func failLoad(_ token: UUID) {
        guard loadToken == token, checkSession() else { return }
        loadToken = nil
        refreshing = false
        if products.isEmpty { phase = .failed }
        else { message = PPPurchasedText("purchases_load_error") }
    }

    private func resolve(_ history: PPPurchaseHistory, token: UUID) {
        let records = history.latestFirst
        let ids = records.map(\.id)
        guard !ids.isEmpty else {
            apply(records, orderCount: history.orderCount, catalog: [], token: token)
            return
        }
        PetAccessoryManager.fetchAccessories(withIDs: ids) { [weak self] accessories in
            DispatchQueue.main.async {
                self?.apply(records, orderCount: history.orderCount, catalog: accessories, token: token)
            }
        }
    }

    private func apply(_ records: [PPPurchaseRecord], orderCount: Int, catalog: [PetAccessory], token: UUID) {
        guard loadToken == token, checkSession() else { return }
        loadToken = nil
        var byID: [String: PetAccessory] = [:]
        for accessory in catalog { byID[accessory.accessoryID] = accessory }
        let formatter = DateFormatter()
        formatter.locale = PPPurchasedLocale
        formatter.setLocalizedDateFormatFromTemplate("d MMM yyyy")
        let now = Date()
        products = records.map { PPPurchasedProduct($0, accessory: byID[$0.id], formatter: formatter, now: now) }
        repeated = products.filter { $0.record.count > 1 }.sorted {
            if $0.record.count != $1.record.count { return $0.record.count > $1.record.count }
            if $0.record.latest == $1.record.latest { return $0.id < $1.id }
            return ($0.record.latest ?? .distantPast) > ($1.record.latest ?? .distantPast)
        }
        self.orderCount = orderCount
        filterItems()
        phase = .ready
        refreshing = false
        refreshCart()
    }

    private func filterItems() {
        let words = PPPurchaseHistory.searchKey(query).split(whereSeparator: \.isWhitespace)
        let source = filter == .popular ? repeated : products
        visibleItems = source.filter { product in
            guard filter == .all || filter == .popular || product.category == filter else { return false }
            return words.allSatisfy { product.searchIndex.contains(String($0)) }
        }
    }

    func resetFilters() {
        query = ""
        filter = .all
    }

    func refreshCart() {
        // CartManager posts a local quantity before the sync callback. Keep
        // our snapshot unchanged until it either confirms or rolls back.
        guard checkSession(), addingID == nil else { return }
        let lines = CartManager.shared().cartItems.compactMap { $0 as? CartItem }
        var quantitiesByID: [String: Int] = [:]
        var singleLine: [String: CartItem] = [:]
        conflictingLines.removeAll()
        for line in lines {
            guard let id = line.itemID else { continue }
            if singleLine.updateValue(line, forKey: id) != nil { conflictingLines.insert(id) }
            quantitiesByID[id, default: 0] += max(0, line.quantity)
        }
        cartQuantities = quantitiesByID
        let total = lines.reduce(0.0) { $0 + $1.lineSubtotal }
        cartCount = lines.count
        cartTotal = total > 0 ? PetAccessory.formatCurrency(NSNumber(value: total)) : ""
        var clamped: [String: Int] = [:]
        for product in products {
            if let line = singleLine[product.id], let accessory = product.accessory {
                if !line.ppMatchesLibraryProduct(accessory) {
                    conflictingLines.insert(product.id)
                }
            }
            if let quantity = quantities[product.id], quantity > 1 {
                clamped[product.id] = max(1, min(quantity, limit(for: product)))
            }
        }
        quantities = clamped
    }

    func requiresSelection(_ product: PPPurchasedProduct) -> Bool {
        // CartManager's quantity projection is by product ID. Conflicting
        // variants must be resolved by the full product viewer.
        product.requiresSelection || conflictingLines.contains(product.id)
    }

    func inCart(_ product: PPPurchasedProduct) -> Int { cartQuantities[product.id] ?? 0 }

    func limit(for product: PPPurchasedProduct) -> Int {
        guard let accessory = product.accessory, product.availability == nil else { return 0 }
        return min(99, max(0, accessory.quantity - inCart(product)))
    }

    func quantity(_ product: PPPurchasedProduct) -> Int { quantities[product.id] ?? 1 }

    func adjust(_ product: PPPurchasedProduct, by delta: Int) {
        guard checkSession(), canChangeSelection, current(product) else { return }
        let next = quantity(product) + delta
        guard next >= 1, next <= limit(for: product) else { return }
        objectWillChange.send()
        quantities[product.id] = next
        clearConfirmation()
    }

    private func current(_ product: PPPurchasedProduct) -> Bool {
        products.contains { $0.id == product.id && $0.accessory === product.accessory }
    }

    func open(_ product: PPPurchasedProduct) {
        guard checkSession(), addingID == nil, current(product),
              let presenter, let accessory = product.accessory else { return }
        guard product.availability == nil else {
            message = PPPurchasedText(product.availability ?? "purchased_item_unavailable")
            return
        }
        Commerce.openAccessory(accessory, from: presenter)
    }

    func openCart() {
        guard checkSession(), canUseCart, let presenter else { return }
        Commerce.openCart(from: presenter)
    }

    private func clearConfirmation() {
        confirmationToken = nil
        if addedID != nil { addedID = nil }
        if !confirmation.isEmpty { confirmation = "" }
    }

    func add(_ product: PPPurchasedProduct) {
        guard checkSession(), canChangeSelection, current(product), let presenter,
              let accessory = product.accessory, !requiresSelection(product) else { return }
        let quantity = quantity(product)
        let currentQuantity = Commerce.cartQuantity(for: accessory)
        guard product.availability == nil, quantity > 0, quantity <= limit(for: product),
              currentQuantity == inCart(product), quantity <= accessory.quantity - currentQuantity else {
            refreshCart()
            message = PPPurchasedText("purchases_stock_changed")
            return
        }
        clearConfirmation()
        message = nil
        addingID = product.id
        // This shared operation performs an additive CartManager write, with
        // its existing provider confirmation. It never presents checkout.
        Commerce.prepareForCheckout(accessory, quantity: quantity, from: presenter) {
            [weak self] result, added, _, _ in
            DispatchQueue.main.async {
                guard let self, self.checkSession(), self.addingID == product.id else { return }
                self.addingID = nil
                self.refreshCart()
                switch result {
                case .cancelled, .offline: break // Shared commerce presents the offline warning.
                case .success where added > 0:
                    self.quantities[product.id] = 1
                    let text = PPPurchasedFormat("purchases_added", PPPurchasedNumber(added))
                    self.addedID = product.id
                    self.confirmation = text
                    UIAccessibility.post(notification: .announcement, argument: text)
                    let token = UUID()
                    self.confirmationToken = token
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { [weak self] in
                        guard let self, self.confirmationToken == token else { return }
                        self.clearConfirmation()
                    }
                case .outOfStock, .unavailable:
                    self.message = PPPurchasedText("purchases_stock_changed")
                case .authenticationRequired:
                    self.message = PPPurchasedText("purchases_account_changed")
                default:
                    self.message = PPPurchasedText("purchases_commit_error")
                }
            }
        }
    }
}

// Quick actions in Favorites and Purchases may only address one sellable unit.
// CartManager's product-ID lookup alone cannot distinguish sibling variants.
extension CartItem {
    func ppMatchesLibraryProduct(_ product: PetAccessory) -> Bool {
        guard itemID == product.accessoryID,
              (variantCombinationKey ?? "") == (product.variantCombinationKey ?? "") else { return false }
        if let unit = sellableUnitId, !unit.isEmpty,
           unit != (product.sellableUnitId ?? product.accessoryID) { return false }
        if let variant = variantId, !variant.isEmpty,
           variant != (product.variantId ?? product.sellableUnitId ?? product.accessoryID) { return false }
        return true
    }
}
