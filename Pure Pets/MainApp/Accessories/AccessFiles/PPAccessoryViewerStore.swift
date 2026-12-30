import Foundation
import FirebaseFunctions
import FirebaseFirestore
import CoreFoundation
import UIKit

enum PPPartnerShopState: Equatable, Sendable {
    case checking, open, closed, offline

    var message: String? {
        switch self {
        case .open: return nil
        case .checking: return PPAccessoryViewerL10n.text("partner_shop_checking")
        case .closed: return PPAccessoryViewerL10n.text("partner_shop_closed")
        case .offline: return PPAccessoryViewerL10n.text("partner_shop_offline")
        }
    }
}

/// The public projection only describes whether new orders can be placed.
/// Checkout always validates the private agreement again on the server.
@MainActor
final class PPPartnerShopMonitor {
    private var listener: ListenerRegistration?
    private var expiry: Task<Void, Never>?
    private var generation = UUID()
    private var profile: String?
    private var expiresAt: Date?
    private var state: PPPartnerShopState = .checking

    deinit {
        listener?.remove()
        expiry?.cancel()
    }

    static func needsCheck(_ item: PetAccessory, pharmacy: Bool) -> Bool {
        (item.source == "provider_marketplace" || item.ownerType == "partner" || pharmacy) &&
            PPAccessoryViewerLegacyBridge.officialMarketplaceName(forUserID: item.ownerID) == nil
    }

    private static func key(_ seller: String, pharmacy: Bool) -> String? {
        guard !seller.isEmpty, !seller.contains("/") else { return nil }
        return seller + (pharmacy ? "_pharmacy" : "_marketplace")
    }

    private nonisolated static func availability(_ doc: DocumentSnapshot?, error: Error?) -> (PPPartnerShopState, Date?) {
        guard error == nil, let doc, !doc.metadata.isFromCache, !doc.metadata.hasPendingWrites else {
            return (.offline, nil)
        }
        guard let data = doc.data(), let flag = data["available"] as? NSNumber,
              CFGetTypeID(flag) == CFBooleanGetTypeID(), flag.boolValue else { return (.closed, nil) }
        if data["until"] is NSNull { return (.open, nil) }
        guard let value = data["until"] as? NSNumber, CFGetTypeID(value) != CFBooleanGetTypeID(),
              value.doubleValue.isFinite else { return (.closed, nil) }
        let deadline = Date(timeIntervalSince1970: value.doubleValue / 1_000)
        return (deadline > Date() ? .open : .closed, deadline)
    }

    func acceptsOrders(seller: String, pharmacy: Bool) -> Bool {
        guard let key = Self.key(seller, pharmacy: pharmacy), profile == key else { return false }
        return state == .open && (expiresAt.map { $0 > Date() } ?? true)
    }

    // Suggestions can belong to an entirely different business. Reuse a live
    // projection only for the exact activity, and never attach a listener per card.
    func checkCartChange(_ item: PetAccessory, quantity: Int, providerStore: Bool = false,
                         completion: @escaping @MainActor (PPPartnerShopState) -> Void) {
        guard quantity >= 0 else { completion(.closed); return }
        let existing = PPAccessoryViewerLegacyBridge.cartQuantity(for: item)
        if quantity <= existing { completion(.open); return }
        let medicine = PPAccessoryViewerSnapshot(accessory: item).isMedicine
        guard providerStore || Self.needsCheck(item, pharmacy: medicine) else { completion(.open); return }
        let seller = item.ownerID
        guard let key = Self.key(seller, pharmacy: medicine) else { completion(.closed); return }
        if key == profile {
            completion(acceptsOrders(seller: seller, pharmacy: medicine) ? .open : state == .open ? .closed : state)
            return
        }
        let token = generation
        let product = item.accessoryID
        let viewer = PPAccessoryViewerLegacyBridge.currentUserID()
        Firestore.firestore().collection("PartnerAvailability").document(key)
            .getDocument(source: .server) { [weak self] doc, error in
                let (result, deadline) = Self.availability(doc, error: error)
                Task { @MainActor [weak self] in
                    guard let self, self.generation == token, item.ownerID == seller,
                          item.accessoryID == product, PPAccessoryViewerSnapshot(accessory: item).isMedicine == medicine,
                          PPAccessoryViewerLegacyBridge.currentUserID() == viewer,
                          PPAccessoryViewerLegacyBridge.cartQuantity(for: item) == existing else {
                        completion(.closed)
                        return
                    }
                    completion(deadline.map { $0 <= Date() } == true ? .closed : result)
                }
            }
    }

    func stop() {
        generation = UUID()
        listener?.remove()
        listener = nil
        expiry?.cancel()
        expiry = nil
        profile = nil
        expiresAt = nil
        state = .checking
    }

    func observe(seller: String, pharmacy: Bool, retry: Bool = false,
                 changed: @escaping @MainActor (PPPartnerShopState) -> Void) {
        let key = Self.key(seller, pharmacy: pharmacy)
        if !retry && profile == key && listener != nil { return }
        stop()
        guard let key else {
            state = .closed
            changed(.closed)
            return
        }
        profile = key
        changed(.checking)
        let token = generation
        listener = Firestore.firestore().collection("PartnerAvailability").document(key)
            .addSnapshotListener(includeMetadataChanges: true) { [weak self] doc, error in
                let (result, deadline) = Self.availability(doc, error: error)
                Task { @MainActor [weak self] in
                    guard let self, self.generation == token else { return }
                    self.expiry?.cancel()
                    self.expiresAt = deadline
                    self.state = deadline.map { $0 <= Date() } == true ? .closed : result
                    changed(self.state)
                    guard self.state == .open, let deadline = self.expiresAt else { return }
                    self.expiry = Task { @MainActor [weak self] in
                        while deadline > Date() {
                            let seconds = max(0.05, min(86_400, deadline.timeIntervalSinceNow))
                            do { try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)) }
                            catch { return }
                        }
                        guard !Task.isCancelled, let self, self.generation == token else { return }
                        self.state = .closed
                        changed(.closed)
                    }
                }
            }
    }
}

@MainActor
final class PPAccessoryViewerStore: ObservableObject {
    enum ContentScope {
        case productDetail
        case quickAdd
    }

    @Published private(set) var phase: PPAccessoryViewerScreenPhase = .loading
    @Published private(set) var snapshot: PPAccessoryViewerSnapshot?
    @Published private(set) var hostTransitionDidComplete = false
    @Published private(set) var hasLoadedInitialState = false
    @Published private(set) var ownerPhase: PPAccessoryViewerSectionPhase = .idle
    @Published private(set) var owner: PPAccessoryViewerOwner?
    @Published private(set) var suggestionsPhase:
        PPAccessoryViewerSectionPhase = .idle
    @Published private(set) var suggestions:
        [PPAccessoryViewerSuggestion] = []
    @Published private(set) var suggestionsFromSameProvider = false
    @Published private(set) var favoritePhase:
        PPAccessoryViewerSectionPhase = .idle
    @Published private(set) var isFavorite = false
    @Published private(set) var cartPhase: PPAccessoryViewerCartPhase = .ready
    @Published private(set) var checkoutPhase:
        PPAccessoryViewerCheckoutPhase = .ready
    @Published private(set) var livePhase: PPAccessoryViewerLivePhase = .refreshing
    @Published private(set) var stockNotificationPhase:
        PPAccessoryViewerStockNotificationPhase = .idle
    @Published private(set) var quantity = 1
    @Published private(set) var cartQuantity = 0
    @Published private(set) var cartItemsCount = 0
    @Published private(set) var remainingStock = 0
    @Published private(set) var checkoutSelectionTotalText = ""
    @Published private(set) var checkoutCartSubtotalText = ""
    @Published private(set) var checkoutUnitsCount = 0
    @Published private(set) var checkoutRequiresProviderSwitch = false
    @Published private(set) var checkoutPreviewCanCommit = false
    @Published private(set) var pricePulseToken = 0
    @Published private(set) var scrollToSuggestionsToken = 0
    @Published private(set) var bannerMessage: String?
    @Published private(set) var accentColor: UIColor = .ppPrimary
    @Published private(set) var isUsingBrandAccent = true

    /// Option definitions configured for this product family (e.g. Color, Size, Weight).
    @Published private(set) var optionDefinitions: [PPAccessoryViewerOptionDefinition] = []
    /// Currently selected option values: [optionId: valueId] (e.g. ["color": "black", "size": "s"]).
    @Published private(set) var selectedOptions: [String: String] = [:]
    /// Active variant matching current selection (if resolved).
    @Published private(set) var currentVariant: PPAccessoryViewerVariant?

    /// Sibling variants of the product being viewed, in server order. Empty for a
    /// standalone product, which is the overwhelming majority.
    @Published private(set) var variants: [PPAccessoryViewerVariant] = []
    @Published private(set) var variantsPhase:
        PPAccessoryViewerSectionPhase = .idle
    /// Product id of the variant currently being resolved, so exactly one swatch/pill can
    /// show progress and the rest can be disabled without freezing the whole screen.
    @Published private(set) var switchingVariantProductId: String?
    @Published private(set) var variantSelectionError: String?
    private var failedVariantProductId: String?
    private var variantRequestID = UUID()
    private var familyRequestID = UUID()
    private var liveRequestID = UUID()
    private var sellerRequestID = UUID()
    private var favoriteRequestID = UUID()
    private var resolvedFamilyID: String?
    private let contentScope: ContentScope
    private let initialFamilyID: String

    private var accessory: PetAccessory?
    private weak var presenter: UIViewController?
    private var didStartSupplementaryLoads = false
    private var successResetTask: Task<Void, Never>?
    private var checkoutTask: Task<Void, Never>?
    private struct CheckoutIdentity: Equatable {
        let product: String
        let seller: String
        let pharmacy: Bool
        let partner: Bool
        let viewer: String?
    }
    private var checkoutIdentity: CheckoutIdentity? {
        guard let accessory, let snapshot else { return nil }
        return CheckoutIdentity(product: accessory.accessoryID, seller: accessory.ownerID,
                                pharmacy: snapshot.isMedicine, partner: needsPartnerCheck,
                                viewer: PPAccessoryViewerLegacyBridge.currentUserID())
    }
    private var preparedIdentity: CheckoutIdentity?
    private var preparedCheckoutCartQuantity: Int? {
        didSet { if preparedCheckoutCartQuantity == nil { preparedIdentity = nil } }
    }

    var canOpenPreparedCheckout: Bool {
        guard let accessory, let snapshot, snapshot.showsCart, !snapshot.isUnavailable,
              let preparedIdentity, preparedIdentity == checkoutIdentity,
              let expected = preparedCheckoutCartQuantity, expected > 0, expected == cartQuantity,
              switchingVariantProductId == nil, isVariantSelectionConfirmed, isPurchaseDataCurrent,
              PPAccessoryViewerLegacyBridge.isSignedIn() else { return false }
        return PPAccessoryViewerLegacyBridge.cartQuantity(for: accessory) == expected
    }
    private var liveRegistration: Any?
    private var cartObserver: NSObjectProtocol?
    private var accentPreferenceObserver: NSObjectProtocol?

    private enum CartMutationPresentation: Equatable {
        case cart
        case checkout
    }

    init(
        accessory: PetAccessory?,
        presenter: UIViewController,
        contentScope: ContentScope = .productDetail
    ) {
        self.accessory = accessory
        self.presenter = presenter
        self.contentScope = contentScope
        self.initialFamilyID = accessory?.productFamilyId ?? ""

        // The tapped product is already available locally. Build its first-frame
        // presentation model before the UIKit push starts instead of showing a
        // loading shell and waiting for SwiftUI's post-appearance task.
        if let accessory {
            self.snapshot = PPAccessoryViewerSnapshot(accessory: accessory)
            self.phase = .loaded
        } else {
            self.phase = .failed(
                message: PPAccessoryViewerL10n.text(
                    "accessory_view_unavailable_message"
                )
            )
        }
        refreshAccentColor()

        cartObserver = NotificationCenter.default.addObserver(
            forName: Notification.Name("CartUpdated"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshCartState()
            }
        }

        accentPreferenceObserver = NotificationCenter.default.addObserver(
            forName: Notification.Name(
                "PPMarketplaceAccentColorPreferenceDidChangeNotification"
            ),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshAccentColor()
            }
        }
    }

    deinit {
        successResetTask?.cancel()
        checkoutTask?.cancel()
        if let cartObserver {
            NotificationCenter.default.removeObserver(cartObserver)
        }
        if let accentPreferenceObserver {
            NotificationCenter.default.removeObserver(accentPreferenceObserver)
        }
        if let registration = liveRegistration as? NSObject {
            registration.perform(Selector(("remove")))
        }
    }

    func refreshAccentColor() {
        let usesCategoryAccent =
            PPAccessoryViewerLegacyBridge.usesCategoryAccentColors()
        let categoryAccent = usesCategoryAccent
            ? PPAccessoryViewerLegacyBridge.categoryAccentColor(for: accessory)
            : nil
        let nextIsUsingBrand = (categoryAccent == nil)
        let nextAccent = categoryAccent ?? UIColor.ppPrimary

        if isUsingBrandAccent != nextIsUsingBrand {
            isUsingBrandAccent = nextIsUsingBrand
        }
        if !accentColor.isEqual(nextAccent) {
            accentColor = nextAccent
        }
    }

    /// Remote product media waits for the UIKit push to finish. Quick-add is
    /// presented by SwiftUI and therefore remains immediately eligible to load.
    var shouldLoadRemoteMedia: Bool {
        contentScope == .quickAdd || hostTransitionDidComplete
    }

    func markHostTransitionDidComplete() {
        guard !hostTransitionDidComplete else { return }
        hostTransitionDidComplete = true
        if hasLoadedInitialState {
            startSupplementaryLoadsIfNeeded()
        }
    }

    func load() async {
        guard !hasLoadedInitialState else {
            refreshCartState()
            return
        }

        guard let accessory else {
            phase = .failed(
                message: PPAccessoryViewerL10n.text(
                    "accessory_view_unavailable_message"
                )
            )
            return
        }

        if snapshot == nil {
            snapshot = PPAccessoryViewerSnapshot(accessory: accessory)
            phase = .loaded
        }
        refreshCartState()
        hasLoadedInitialState = true

        // Do not start Firebase reads/listeners or image prefetch while UIKit is
        // animating the product-detail push. Quick-add is a sheet owned by SwiftUI
        // and has no AccessViewerVC transition callback, so it starts immediately.
        guard contentScope == .quickAdd || hostTransitionDidComplete else {
            return
        }
        startSupplementaryLoadsIfNeeded()
    }

    private func startSupplementaryLoadsIfNeeded() {
        guard !didStartSupplementaryLoads, let snapshot else { return }
        didStartSupplementaryLoads = true

        PPAccessoryViewerLegacyBridge.prefetch(
            urls: snapshot.media.compactMap(\.imageURL)
        )
        loadOwner()
        loadSuggestions()
        loadFavorite()
        loadVariants()
        startLiveListener()
    }

    func retry() {
        guard let accessory else {
            phase = .failed(
                message: PPAccessoryViewerL10n.text(
                    "accessory_view_unavailable_message"
                )
            )
            return
        }
        snapshot = PPAccessoryViewerSnapshot(accessory: accessory)
        phase = .loaded
        loadOwner()
        loadSuggestions()
        loadFavorite()
        loadVariants()
        refreshCartState()
        startLiveListener()
    }

    func refreshForLanguageChange() {
        guard let accessory else { return }
        snapshot = PPAccessoryViewerSnapshot(accessory: accessory)
        refreshCartState()
    }

    func retryOwner() {
        loadOwner()
    }

    func retrySuggestions() {
        loadSuggestions()
    }

    var totalPriceText: String {
        checkoutSelectionTotalText.isEmpty
            ? (snapshot?.price ?? "")
            : checkoutSelectionTotalText
    }

    private let shopMonitor = PPPartnerShopMonitor()
    @Published private(set) var shopState: PPPartnerShopState = .checking

    private var needsPartnerCheck: Bool {
        guard let accessory else { return false }
        return PPPartnerShopMonitor.needsCheck(accessory, pharmacy: snapshot?.isMedicine == true)
    }

    var shopMessage: String? { needsPartnerCheck ? shopState.message : nil }

    var isPurchaseDataCurrent: Bool {
        guard livePhase == .current, let accessory, let snapshot else { return false }
        return !needsPartnerCheck || shopMonitor.acceptsOrders(seller: accessory.ownerID, pharmacy: snapshot.isMedicine)
    }

    func retryShop() { observeShop(retry: true) }

    private func observeShop(retry: Bool = false) {
        guard needsPartnerCheck, let accessory else {
            shopMonitor.stop()
            shopState = .open
            return
        }
        shopMonitor.observe(seller: accessory.ownerID, pharmacy: snapshot?.isMedicine == true,
                            retry: retry) { [weak self] state in
            self?.shopState = state
        }
    }

    var isCheckoutProcessing: Bool {
        checkoutPhase == .preparingCart ||
            checkoutPhase == .openingPayment
    }

    /// A pending choice is never a cart identity. Only the loaded product can be bought.
    var isVariantSelectionConfirmed: Bool {
        switchingVariantProductId == nil && hasResolvedVariantOptions
    }

    var hasResolvedVariantOptions: Bool {
        guard let accessory, !accessory.variantIsArchived else { return false }
        let familyID = accessory.productFamilyId ?? ""
        if familyID.isEmpty {
            return contentScope == .productDetail
        }
        guard resolvedFamilyID == familyID,
              contentScope != .quickAdd || familyID == initialFamilyID,
              let currentVariant,
              !currentVariant.isArchived,
              currentVariant.productId == accessory.accessoryID,
              variantIdentityMatches(currentVariant, accessory: accessory),
              currentVariant.selectedOptions == selectedOptions else { return false }
        return optionDefinitions.allSatisfy { definition in
            guard let valueID = selectedOptions[definition.id] else { return false }
            return definition.values.contains { $0.id == valueID }
        }
    }

    /// Generic option stamps on the sellable product must agree with the family
    /// projection being shown. Legacy colour products may omit these fields.
    private func variantIdentityMatches(
        _ variant: PPAccessoryViewerVariant,
        accessory: PetAccessory
    ) -> Bool {
        if let options = accessory.selectedOptions, !options.isEmpty {
            var normalized: [String: String] = [:]
            for (key, value) in options {
                normalized[key.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()] =
                    value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            }
            guard normalized == variant.selectedOptions else { return false }
        }
        let combination = (accessory.variantCombinationKey ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return combination.isEmpty || combination == variant.combinationKey
    }

    var canChangeVariant: Bool {
        resolvedFamilyID != nil && variantsPhase == .loaded && switchingVariantProductId == nil &&
            cartPhase != .processing && !isCheckoutProcessing
    }

    /// Presentation-facing description of the current configuration.
    ///
    /// Derived, never stored, so it cannot drift from the selection the Store owns.
    var variantConfigurationState: PPAccessoryVariantConfigurationState {
        if switchingVariantProductId != nil { return .resolving }
        if accessory?.variantIsArchived == true || currentVariant?.isArchived == true {
            return .unavailable
        }
        if hasResolvedVariantOptions { return .confirmed }
        return .needsSelection(remaining: unresolvedOptionNames)
    }

    var pendingVariant: PPAccessoryViewerVariant? {
        variants.first { $0.productId == switchingVariantProductId }
    }

    func optionSummary(for variant: PPAccessoryViewerVariant) -> String {
        let parts = optionDefinitions.compactMap { definition -> String? in
            guard let valueID = variant.selectedOptions[definition.id],
                  let value = definition.values.first(where: { $0.id == valueID }) else { return nil }
            return PPAccessoryViewerL10n.formatted(
                "accessory_view_option_value_format",
                definition.localizedName,
                PPAccessoryViewerL10n.isolated(value.summaryName)
            )
        }
        if !parts.isEmpty { return parts.joined(separator: " · ") }
        if !variant.name.isEmpty { return variant.name }
        return variant.sku.isEmpty
            ? PPAccessoryViewerL10n.text("accessory_view_option_unnamed")
            : PPAccessoryViewerL10n.isolated(variant.sku)
    }

    var hasSimilarAlternatives: Bool {
        suggestionsPhase == .loaded &&
            suggestions.contains(where: \.isAvailable)
    }

    var canAskSeller: Bool {
        guard ownerPhase == .loaded, let owner else { return false }
        return !snapshotIsOwnItem && owner.isChatAllowed
    }

    private var snapshotIsOwnItem: Bool {
        snapshot?.isOwnItem == true
    }

    func refreshCartState() {
        guard let accessory else { return }
        cartQuantity =
            PPAccessoryViewerLegacyBridge.cartQuantity(for: accessory)
        cartItemsCount = PPAccessoryViewerLegacyBridge.cartItemsCount()
        remainingStock = max(accessory.quantity - cartQuantity, 0)
        quantity = min(max(quantity, 1), max(remainingStock, 1))
        refreshCheckoutPreview()
        reconcilePreparedCheckoutState()
    }

    func incrementQuantity() {
        guard switchingVariantProductId == nil,
              cartPhase != .processing,
              !isCheckoutProcessing,
              quantity < remainingStock else {
            return
        }
        quantity += 1
        refreshCheckoutPreview()
        pricePulseToken += 1
        PPAccessoryViewerLegacyBridge.playSelectionFeedback()
    }

    func decrementQuantity() {
        guard switchingVariantProductId == nil,
              cartPhase != .processing,
              !isCheckoutProcessing,
              quantity > 1 else { return }
        quantity -= 1
        refreshCheckoutPreview()
        pricePulseToken += 1
        PPAccessoryViewerLegacyBridge.playSelectionFeedback()
    }

    /// Async bridge for ``AnimatedAddToCartButton``.
    ///
    /// Returns the updated total cart items count on success.
    /// Throws on any failure so the animated button can show its retry state.
    func addToCartAsync() async throws -> AnimatedAddToCartOutcome {
        guard !isCheckoutProcessing, isVariantSelectionConfirmed else {
            throw PPAccessoryCartError.unavailable
        }
        return try await performCartMutation(presentation: .cart)
    }

    /// Updates the existing cart line through the legacy CartManager owner.
    /// This keeps PPCommerceCartHolder's quantity binding synchronized with
    /// the same local, Firestore-backed cart used by the UIKit checkout flow.
    func updateCartQuantity(_ requestedQuantity: Int) async throws -> Int {
        guard switchingVariantProductId == nil,
              let accessory,
              let snapshot,
              snapshot.showsCart,
              !isCheckoutProcessing,
              cartPhase != .processing,
              requestedQuantity >= 0,
              cartQuantity > 0 else {
            throw PPAccessoryCartError.unavailable
        }

        // Removing/reducing an existing line is safe even after a sell-out.
        // Increasing must use the confirmed selected product's current ceiling;
        // the family aggregate can never authorize that increase.
        if requestedQuantity > cartQuantity {
            guard isVariantSelectionConfirmed,
                  !snapshot.isUnavailable,
                  isPurchaseDataCurrent,
                  requestedQuantity <= snapshot.quantity else {
                throw PPAccessoryCartError.unavailable
            }
        }

        cartPhase = .processing
        return try await withCheckedThrowingContinuation { continuation in
            PPAccessoryViewerLegacyBridge.updateCartQuantity(
                requestedQuantity,
                for: accessory
            ) { [weak self] succeeded, cartQuantity, remainingStock in
                Task { @MainActor in
                    guard let self else {
                        continuation.resume(
                            throwing: PPAccessoryCartError.failed
                        )
                        return
                    }

                    self.cartQuantity = max(cartQuantity, 0)
                    self.remainingStock = max(remainingStock, 0)
                    self.quantity = min(
                        max(self.quantity, 1),
                        max(self.remainingStock, 1)
                    )
                    self.refreshCheckoutPreview()
                    self.cartPhase = .ready

                    if succeeded {
                        continuation.resume(returning: self.cartQuantity)
                    } else {
                        continuation.resume(
                            throwing: PPAccessoryCartError.failed
                        )
                    }
                }
            }
        }
    }

    /// Opens the established payment selector for the confirmed cart state.
    /// The holder reports only that the handoff opened; payment confirmation
    /// remains owned by the existing checkout flow.
    func openCartCheckout() async throws {
        guard switchingVariantProductId == nil,
              !isCheckoutProcessing,
              cartPhase != .processing,
              let snapshot,
              snapshot.showsCart,
              !snapshot.isUnavailable,
              isPurchaseDataCurrent,
              cartQuantity > 0,
              let presenter else {
            throw PPAccessoryCartError.unavailable
        }

        guard PPAccessoryViewerLegacyBridge.isNetworkAvailable() else {
            bannerMessage = PPAccessoryViewerL10n.text(
                "accessory_view_cart_offline"
            )
            throw PPAccessoryCartError.offline
        }

        guard PPAccessoryViewerLegacyBridge.isSignedIn() else {
            PPAccessoryViewerLegacyBridge.presentSignIn(
                from: presenter
            ) { _ in }
            throw CancellationError()
        }

        preparedIdentity = checkoutIdentity
        preparedCheckoutCartQuantity = cartQuantity
        guard PPAccessoryViewerLegacyBridge.openPaymentSelection(
            from: presenter
        ) else {
            checkoutPhase = .routeFailed
            bannerMessage = PPAccessoryViewerL10n.text(
                "accessory_view_checkout_route_failed"
            )
            throw PPAccessoryCartError.failed
        }

        checkoutPhase = .openingPayment
    }

    /// Opens payment for an immutable snapshot of the visible accessory and
    /// selected quantity. The shared cart is not prepared, synchronized, or
    /// used as the payment payload.
    func openDirectCheckout(quantity requestedQuantity: Int) async throws {
        guard isVariantSelectionConfirmed,
              cartPhase != .processing,
              let accessory,
              let snapshot,
              snapshot.showsCart,
              !snapshot.isUnavailable,
              isPurchaseDataCurrent,
              !isCheckoutProcessing,
              requestedQuantity > 0,
              requestedQuantity <= max(snapshot.quantity, 0),
              let presenter else {
            throw PPAccessoryCartError.unavailable
        }

        guard PPAccessoryViewerLegacyBridge.isNetworkAvailable() else {
            bannerMessage = PPAccessoryViewerL10n.text(
                "accessory_view_cart_offline"
            )
            throw PPAccessoryCartError.offline
        }

        guard PPAccessoryViewerLegacyBridge.isSignedIn() else {
            PPAccessoryViewerLegacyBridge.presentSignIn(
                from: presenter
            ) { _ in }
            throw CancellationError()
        }

        checkoutPhase = .openingPayment
        return try await withCheckedThrowingContinuation { continuation in
            PPAccessoryViewerLegacyBridge.beginDirectCheckout(
                accessory,
                quantity: requestedQuantity,
                from: presenter
            ) { [weak self] result in
                Task { @MainActor in
                    guard let self else {
                        continuation.resume(
                            throwing: PPAccessoryCartError.failed
                        )
                        return
                    }

                    switch result {
                    case .success:
                        continuation.resume()
                    case .cancelled, .authenticationRequired:
                        self.checkoutPhase = .ready
                        continuation.resume(throwing: CancellationError())
                    case .offline:
                        self.checkoutPhase = .ready
                        self.bannerMessage = PPAccessoryViewerL10n.text(
                            "accessory_view_cart_offline"
                        )
                        continuation.resume(
                            throwing: PPAccessoryCartError.offline
                        )
                    case .outOfStock:
                        self.checkoutPhase = .ready
                        self.bannerMessage = PPAccessoryViewerL10n.text(
                            "Out of stock"
                        )
                        continuation.resume(
                            throwing: PPAccessoryCartError.outOfStock
                        )
                    case .unavailable:
                        self.checkoutPhase = .ready
                        self.bannerMessage = PPAccessoryViewerL10n.text(
                            "accessory_view_item_unavailable"
                        )
                        continuation.resume(
                            throwing: PPAccessoryCartError.unavailable
                        )
                    case .failed:
                        // Direct checkout does not prepare the shared cart.
                        // Keep this surface retryable so its holder can invoke
                        // the same explicit-item route again.
                        self.checkoutPhase = .ready
                        self.bannerMessage = PPAccessoryViewerL10n.text(
                            "accessory_view_direct_checkout_route_failed"
                        )
                        continuation.resume(
                            throwing: PPAccessoryCartError.failed
                        )
                    @unknown default:
                        self.checkoutPhase = .ready
                        continuation.resume(
                            throwing: PPAccessoryCartError.failed
                        )
                    }
                }
            }
        }
    }

    func payNow() {
        guard isVariantSelectionConfirmed,
              !isCheckoutProcessing, cartPhase != .processing else { return }

        if checkoutPhase == .routeFailed {
            openPreparedCheckout()
            return
        }

        guard let snapshot,
              snapshot.showsCart,
              !snapshot.isUnavailable,
              isPurchaseDataCurrent,
              checkoutPreviewCanCommit,
              remainingStock > 0 else {
            bannerMessage = PPAccessoryViewerL10n.text(
                "accessory_view_item_unavailable"
            )
            return
        }

        preparedIdentity = checkoutIdentity
        checkoutPhase = .preparingCart
        checkoutTask?.cancel()
        checkoutTask = Task { [weak self] in
            guard let self else { return }

            do {
                _ = try await self.performCartMutation(
                    presentation: .checkout
                )
                guard !Task.isCancelled else {
                    self.checkoutPhase = .ready
                    self.preparedCheckoutCartQuantity = nil
                    self.checkoutTask = nil
                    return
                }
                self.checkoutPhase = .openingPayment
                self.openPreparedCheckout()
            } catch is CancellationError {
                self.checkoutPhase = .ready
                self.preparedCheckoutCartQuantity = nil
                self.checkoutTask = nil
            } catch {
                self.checkoutPhase = .ready
                self.preparedCheckoutCartQuantity = nil
                self.checkoutTask = nil
            }
        }
    }

    private func performCartMutation(
        presentation: CartMutationPresentation
    ) async throws -> AnimatedAddToCartOutcome {
        let hasValidCheckoutPreview =
            presentation == .cart || checkoutPreviewCanCommit
        guard isVariantSelectionConfirmed,
              let accessory,
              let snapshot,
              snapshot.showsCart,
              !snapshot.isUnavailable,
              isPurchaseDataCurrent,
              hasValidCheckoutPreview,
              remainingStock > 0,
              cartPhase != .processing,
              let presenter else {
            throw PPAccessoryCartError.unavailable
        }

        let requestedQuantity = quantity
        cartPhase = .processing
        successResetTask?.cancel()

        return try await withCheckedThrowingContinuation { continuation in
            let completion: (
                PPAccessoryCartResultCode,
                Int,
                Int,
                Int
            ) -> Void = { [weak self] result,
                                   addedQuantity,
                                   cartQuantity,
                                   remainingStock in
                Task { @MainActor in
                    guard let self else {
                        continuation.resume(
                            throwing: PPAccessoryCartError.failed
                        )
                        return
                    }
                    self.cartQuantity = cartQuantity
                    self.cartItemsCount =
                        PPAccessoryViewerLegacyBridge.cartItemsCount()
                    self.remainingStock = remainingStock

                    switch result {
                    case .success:
                        self.cartPhase = .success
                        self.quantity = 1
                        if presentation == .checkout {
                            self.preparedCheckoutCartQuantity = cartQuantity
                        }
                        self.refreshCheckoutPreview()
                        self.scheduleSuccessReset()
                        continuation.resume(
                            returning: AnimatedAddToCartOutcome(
                                cartCount: self.cartItemsCount,
                                addedQuantity: addedQuantity
                            )
                        )
                    case .cancelled, .authenticationRequired:
                        self.cartPhase = .ready
                        continuation.resume(
                            throwing: CancellationError()
                        )
                    case .offline:
                        self.cartPhase = .failed
                        self.bannerMessage = PPAccessoryViewerL10n.text(
                            "accessory_view_cart_offline"
                        )
                        self.scheduleFailureReset()
                        continuation.resume(
                            throwing: PPAccessoryCartError.offline
                        )
                    case .outOfStock:
                        self.cartPhase = .failed
                        self.bannerMessage =
                            PPAccessoryViewerL10n.text("Out of stock")
                        self.scheduleFailureReset()
                        continuation.resume(
                            throwing: PPAccessoryCartError.outOfStock
                        )
                    case .unavailable:
                        self.cartPhase = .failed
                        self.bannerMessage = PPAccessoryViewerL10n.text(
                            "accessory_view_item_unavailable"
                        )
                        self.scheduleFailureReset()
                        continuation.resume(
                            throwing: PPAccessoryCartError.unavailable
                        )
                    case .failed:
                        self.cartPhase = .failed
                        self.bannerMessage = PPAccessoryViewerL10n.text(
                            presentation == .checkout
                                ? "accessory_view_checkout_sync_failed"
                                : "accessory_view_add_failed"
                        )
                        self.scheduleFailureReset()
                        continuation.resume(
                            throwing: PPAccessoryCartError.failed
                        )
                    @unknown default:
                        self.cartPhase = .failed
                        self.scheduleFailureReset()
                        continuation.resume(
                            throwing: PPAccessoryCartError.failed
                        )
                    }
                }
            }

            switch presentation {
            case .cart:
                PPAccessoryViewerLegacyBridge.addToCart(
                    accessory,
                    quantity: requestedQuantity,
                    from: presenter,
                    completion: completion
                )
            case .checkout:
                PPAccessoryViewerLegacyBridge.prepareForCheckout(
                    accessory,
                    quantity: requestedQuantity,
                    from: presenter,
                    completion: completion
                )
            }
        }
    }

    private func openPreparedCheckout() {
        // The merchant, agreement, variant or account may change during the
        // cart write or while the payment route is waiting for a retry.
        guard canOpenPreparedCheckout else {
            checkoutPhase = .ready
            cartPhase = .ready
            checkoutTask = nil
            preparedCheckoutCartQuantity = nil
            bannerMessage = shopMessage ?? PPAccessoryViewerL10n.text("accessory_view_item_unavailable")
            refreshCartState()
            return
        }
        guard let presenter,
              PPAccessoryViewerLegacyBridge.openPaymentSelection(
                from: presenter
              ) else {
            checkoutPhase = .routeFailed
            cartPhase = .ready
            checkoutTask = nil
            bannerMessage = PPAccessoryViewerL10n.text(
                "accessory_view_checkout_route_failed"
            )
            return
        }

        checkoutPhase = .openingPayment
        checkoutTask = nil
    }

    func registerStockNotification() {
        guard switchingVariantProductId == nil,
              let accessory,
              snapshot?.canRequestStockNotification == true,
              stockNotificationPhase != .processing else {
            return
        }

        guard PPAccessoryViewerLegacyBridge.isSignedIn() else {
            guard let presenter else { return }
            PPAccessoryViewerLegacyBridge.presentSignIn(
                from: presenter
            ) { [weak self] signedIn in
                Task { @MainActor in
                    guard signedIn, self?.accessory?.accessoryID == accessory.accessoryID else { return }
                    self?.registerStockNotification()
                }
            }
            return
        }

        stockNotificationPhase = .processing
        PPAccessoryViewerLegacyBridge.registerStockNotification(
            for: accessory
        ) { [weak self] succeeded in
            Task { @MainActor in
                guard let self, self.accessory?.accessoryID == accessory.accessoryID else { return }
                self.stockNotificationPhase =
                    succeeded ? .success : .failed
                if !succeeded {
                    self.bannerMessage = PPAccessoryViewerL10n.text(
                        "stock_notify_failed"
                    )
                }
            }
        }
    }

    func showSimilarAlternatives() {
        guard suggestionsPhase == .loaded, !suggestions.isEmpty else {
            return
        }
        scrollToSuggestionsToken += 1
        PPAccessoryViewerLegacyBridge.playSelectionFeedback()
    }

    func retryLiveUpdates() {
        guard livePhase == .stale else { return }
        livePhase = .refreshing
        startLiveListener()
    }

    func resume() {
        refreshAccentColor()
        guard hasLoadedInitialState else { return }

        if !didStartSupplementaryLoads {
            guard contentScope == .quickAdd || hostTransitionDidComplete else {
                return
            }
            startSupplementaryLoadsIfNeeded()
            return
        }

        if checkoutPhase == .openingPayment {
            checkoutPhase = .ready
            preparedCheckoutCartQuantity = nil
        }
        if cartPhase == .success && checkoutPhase != .preparingCart {
            cartPhase = .ready
        }
        refreshCartState()
        if favoritePhase != .loading {
            loadFavorite()
        }
        if contentScope == .quickAdd &&
            resolvedFamilyID == nil &&
            variantsPhase != .loading {
            loadVariants()
        }
        if liveRegistration == nil {
            startLiveListener()
        }
    }

    func pause() {
        cancelVariantSelection()
        successResetTask?.cancel()
        if checkoutPhase == .preparingCart {
            checkoutTask?.cancel()
        }
        stopLiveListener()
        if contentScope == .quickAdd {
            familyRequestID = UUID()
            resolvedFamilyID = nil
        }
    }

    /// Final teardown for the transient quick-add presentation. Normal product
    /// viewers keep their observer while temporarily covered by another route.
    func finishQuickAdd() {
        guard contentScope == .quickAdd else { return }
        pause()
        favoriteRequestID = UUID()
        if let cartObserver {
            NotificationCenter.default.removeObserver(cartObserver)
            self.cartObserver = nil
        }
    }


    func toggleFavorite() {
        guard let accessory, favoritePhase != .loading else { return }
        guard PPAccessoryViewerLegacyBridge.isSignedIn() else {
            guard let presenter else { return }
            PPAccessoryViewerLegacyBridge.presentSignIn(
                from: presenter
            ) { [weak self] signedIn in
                Task { @MainActor in
                    if signedIn {
                        self?.loadFavorite()
                    }
                }
            }
            return
        }

        let nextValue = !isFavorite
        let requestID = UUID()
        favoriteRequestID = requestID
        favoritePhase = .loading
        PPAccessoryViewerLegacyBridge.setFavorite(
            nextValue,
            accessoryID: accessory.accessoryID
        ) { [weak self] error in
            Task { @MainActor in
                guard let self, self.favoriteRequestID == requestID,
                      self.accessory?.accessoryID == accessory.accessoryID else { return }
                if error == nil {
                    self.isFavorite = nextValue
                    self.favoritePhase = .loaded
                    PPAccessoryViewerLegacyBridge.playFavoriteFeedback(
                        isFavorite: nextValue
                    )
                } else {
                    self.favoritePhase = .failed(
                        message: PPAccessoryViewerL10n.text(
                            "accessory_view_favorite_failed"
                        )
                    )
                    self.bannerMessage = PPAccessoryViewerL10n.text(
                        "accessory_view_favorite_failed"
                    )
                }
            }
        }
    }

    func dismissBanner() {
        bannerMessage = nil
    }

    func share() {
        guard let accessory, let presenter else { return }
        PPAccessoryViewerLegacyBridge.share(accessory, from: presenter)
    }

    func close() {
        cancelVariantSelection()
        familyRequestID = UUID()
        favoriteRequestID = UUID()
        stopLiveListener()
        guard let presenter else { return }
        PPAccessoryViewerLegacyBridge.close(from: presenter)
    }

    func openCart() {
        guard let presenter else { return }
        PPAccessoryViewerLegacyBridge.playSelectionFeedback()
        PPAccessoryViewerLegacyBridge.openCart(from: presenter)
    }

    private func refreshCheckoutPreview() {
        guard let accessory else {
            checkoutSelectionTotalText = ""
            checkoutCartSubtotalText = ""
            checkoutUnitsCount = 0
            checkoutRequiresProviderSwitch = false
            checkoutPreviewCanCommit = false
            return
        }

        let preview = PPAccessoryViewerLegacyBridge.checkoutPreview(
            for: accessory,
            quantity: quantity
        )
        checkoutSelectionTotalText = preview.selectionTotalText
        checkoutCartSubtotalText = preview.cartSubtotalText
        checkoutUnitsCount = preview.unitsCount
        checkoutRequiresProviderSwitch = preview.requiresProviderSwitch
        checkoutPreviewCanCommit = preview.canCommit
    }

    private func reconcilePreparedCheckoutState() {
        guard checkoutPhase == .routeFailed,
              let preparedCheckoutCartQuantity,
              cartQuantity != preparedCheckoutCartQuantity || preparedIdentity != checkoutIdentity else {
            return
        }
        checkoutPhase = .ready
        self.preparedCheckoutCartQuantity = nil
    }

    func openSuggestion(_ suggestion: PPAccessoryViewerSuggestion) {
        guard let presenter else { return }
        PPAccessoryViewerLegacyBridge.openAccessory(
            suggestion.accessory,
            from: presenter
        )
    }

    func commitSuggestionQuantity(
        _ model: PPUniversalCellViewModel,
        quantity: Int,
        completion: @escaping PPUniversalCartCompletion
    ) {
        guard let item = model.modelObject as? PetAccessory else { completion(false, true); return }
        shopMonitor.checkCartChange(item, quantity: quantity) { [weak self] result in
            guard let self, let presenter = self.presenter, result == .open,
                  let current = model.modelObject as? PetAccessory, current === item else {
                self?.bannerMessage = result.message
                completion(false, true)
                return
            }
            PPAccessoryViewerLegacyBridge.commitCartQuantity(
                quantity, for: model, from: presenter, completion: completion
            )
        }
    }

    func openSellerProfile() {
        guard let accessory,
              let owner,
              let presenter else { return }
        PPAccessoryViewerLegacyBridge.openSellerProfile(
            accessory: accessory,
            owner: owner.user,
            suggestions: suggestions.map(\.accessory),
            from: presenter
        )
    }

    func callOwner() {
        guard let accessory,
              let owner,
              let presenter else { return }
        PPAccessoryViewerLegacyBridge.call(
            owner: owner.user,
            accessory: accessory,
            from: presenter
        )
    }

    // Official listings use the canonical support composer. Third-party
    // inquiries stay subject to the existing seller chat restrictions.
    var canPreparePetInquiry: Bool {
        guard let snapshot, !snapshot.isOwnItem, !snapshot.isDeleted, !snapshot.isBlocked,
              !snapshot.isDisabled, switchingVariantProductId == nil,
              ownerPhase == .loaded, let owner, !owner.user.id.isEmpty,
              owner.user.id == snapshot.accessory.ownerID,
              owner.user.id != PPAccessoryViewerLegacyBridge.currentUserID() else { return false }
        return canAskSeller ||
            PPAccessoryViewerLegacyBridge.officialMarketplaceName(forUserID: owner.user.id) != nil
    }

    func defaultPetInquiry(for item: PPAccessoryViewerSnapshot) -> String {
        var product = item.displayTitle
        if let currentVariant, hasResolvedVariantOptions {
            let options = optionSummary(for: currentVariant)
            if !options.isEmpty && options != product { product += " (\(options))" }
        }
        var question = PPAccessoryViewerL10n.formatted(
            "pet_check_inquiry", PPAccessoryViewerL10n.isolated(product), item.petCheckQuestion
        )
        if item.comparisonAvailable {
            question += " " + PPAccessoryViewerL10n.text("pet_check_inquiry_media")
        }
        return question
    }

    func continuePetInquiry(_ text: String, productID: String, sellerID: String, accountID: String?) {
        let draft = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !draft.isEmpty, draft.utf16.count <= 4000,
              accountID == PPAccessoryViewerLegacyBridge.currentUserID(),
              canPreparePetInquiry, let owner, owner.user.id == sellerID,
              let accessory, accessory.accessoryID == productID,
              let presenter, presenter.viewIfLoaded?.window != nil else { return }
        guard PPAccessoryViewerLegacyBridge.isSignedIn() else {
            PPAccessoryViewerLegacyBridge.presentSignIn(from: presenter) { _ in }
            return
        }
        PPAccessoryViewerLegacyBridge.chat(
            owner: owner.user, accessory: accessory, inquiryDraft: draft, from: presenter
        )
    }

    func chatWithOwner() {
        guard let accessory,
              let owner,
              let presenter else { return }
        PPAccessoryViewerLegacyBridge.chat(
            owner: owner.user,
            accessory: accessory,
            from: presenter
        )
    }

    func openSupport() {
        guard let presenter else { return }
        PPAccessoryViewerLegacyBridge.openSupport(from: presenter)
    }

    private func loadOwner() {
        guard contentScope == .productDetail else { return }
        guard let accessory else { return }
        let requestID = UUID()
        sellerRequestID = requestID
        let sellerID = accessory.ownerID
        owner = nil
        ownerPhase = .loading
        PPAccessoryViewerLegacyBridge.fetchOwner(
            for: accessory
        ) { [weak self] user, error in
            Task { @MainActor in
                guard let self, self.sellerRequestID == requestID,
                      self.accessory?.ownerID == sellerID else { return }
                if let user {
                    let isBusiness = PPPartnerShopMonitor.needsCheck(accessory, pharmacy: self.snapshot?.isMedicine == true)
                    if isBusiness {
                        self.loadCompanyIdentity(user: user, productID: accessory.accessoryID, sellerID: sellerID,
                            operation: requestID, isMedicine: self.snapshot?.isMedicine == true)
                    } else {
                        self.owner = PPAccessoryViewerOwner(user: user)
                        self.ownerPhase = .loaded
                    }
                } else if error != nil {
                    self.owner = nil
                    self.ownerPhase = .failed(
                        message: PPAccessoryViewerL10n.text(
                            "accessory_view_owner_failed"
                        )
                    )
                } else {
                    self.owner = nil
                    self.ownerPhase = .empty
                }
            }
        }
    }

    private func loadCompanyIdentity(user: UserModel, productID: String, sellerID: String,
                                     operation: UUID, isMedicine: Bool) {
        Functions.functions(region: "us-central1").httpsCallable("getProductCompanyIdentity")
            .call(["productId": productID]) { [weak self] result, _ in
                Task { @MainActor in
                    guard let self, self.sellerRequestID == operation,
                          self.accessory?.accessoryID == productID, self.accessory?.ownerID == sellerID else { return }
                    let data = result?.data as? [String: Any]
                    let business = data?["sellerId"] as? String == sellerID ? data : nil
                    let name = (business?["name"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    self.owner = PPAccessoryViewerOwner(user: user, companyProfileImageURL: business?["logoUrl"] as? String,
                        companyName: name.isEmpty ? PPAccessoryViewerL10n.text(isMedicine ? "product_company_pharmacy" : "accessory_view_seller_title") : name)
                    self.ownerPhase = .loaded
                }
            }
    }

    private func loadSuggestions() {
        guard contentScope == .productDetail else { return }
        guard let accessory else { return }
        suggestionsPhase = .loading
        PPAccessoryViewerLegacyBridge.fetchSuggestions(
            for: accessory
        ) { [weak self] items, sameProvider, error in
            Task { @MainActor in
                guard let self else { return }
                var seen = Set<String>()
                self.suggestions = items
                    .filter {
                        !$0.isBlocked &&
                        !$0.isDeleted &&
                        !$0.isDisabled &&
                        $0.accessoryID != accessory.accessoryID
                    }
                    .map(PPAccessoryViewerSuggestion.init(accessory:))
                    .filter { seen.insert($0.id).inserted }
                    .sorted { left, right in
                        if left.isAvailable != right.isAvailable {
                            return left.isAvailable && !right.isAvailable
                        }
                        return left.id.localizedStandardCompare(right.id)
                            == .orderedAscending
                    }
                self.suggestionsFromSameProvider = sameProvider
                if !self.suggestions.isEmpty {
                    self.suggestionsPhase = .loaded
                } else if error != nil {
                    self.suggestionsPhase = .failed(
                        message: PPAccessoryViewerL10n.text(
                            "accessory_view_suggestions_failed"
                        )
                    )
                } else {
                    self.suggestionsPhase = .empty
                }
            }
        }
    }

    // MARK: - Option & Variant Resolution

    /// Resolves the product's options and variants.
    ///
    /// Costs nothing for a standalone product: the bridge short-circuits when there is
    /// no `productFamilyId` and never touches Firestore.
    private func loadVariants() {
        guard switchingVariantProductId == nil, let accessory else { return }
        let currentProductId = accessory.accessoryID
        let expectedFamilyID = accessory.productFamilyId ?? ""
        let requestID = UUID()
        familyRequestID = requestID
        resolvedFamilyID = nil

        variantsPhase = .loading
        PPAccessoryViewerLegacyBridge.fetchProductFamily(
            for: accessory
        ) { [weak self] family, error in
            Task { @MainActor in
                guard let self,
                      self.familyRequestID == requestID,
                      self.accessory?.accessoryID == currentProductId,
                      (self.accessory?.productFamilyId ?? "") == expectedFamilyID else { return }
                guard let family, error == nil else {
                    if error != nil || !expectedFamilyID.isEmpty {
                        self.variantsPhase = .failed(
                            message: PPAccessoryViewerL10n.text("accessory_view_options_failed")
                        )
                    } else {
                        self.optionDefinitions = []
                        self.variants = []
                        self.currentVariant = nil
                        self.selectedOptions = [:]
                        self.variantsPhase = .empty
                    }
                    return
                }

                // A family read is display data until its lifecycle and schema
                // are understood. Never treat missing/failed family data as a
                // standalone product merely because there are no option axes.
                let schemaVersion = (family["schemaVersion"] as? NSNumber)?.intValue ?? 1
                guard !expectedFamilyID.isEmpty,
                      self.contentScope != .quickAdd || expectedFamilyID == self.initialFamilyID,
                      (family["familyId"] as? String ?? expectedFamilyID) == expectedFamilyID,
                      (family["active"] as? Bool) != false,
                      (family["isArchived"] as? Bool) != true,
                      (1...2).contains(schemaVersion) else {
                    self.variantsPhase = .failed(
                        message: PPAccessoryViewerL10n.text("accessory_view_item_unavailable")
                    )
                    return
                }

                // 1. Parse raw variants
                let rawVariants = (family["variants"] as? [Any])?.compactMap { $0 as? [String: Any] } ?? []
                var seen = Set<String>()
                let parsedVariants = rawVariants
                    .compactMap(PPAccessoryViewerVariant.init(projection:))
                    .filter { !$0.isArchived || $0.productId == currentProductId }
                    .filter { seen.insert($0.productId).inserted }

                self.variants = parsedVariants

                // 2. Parse option definitions
                let rawDefs = (family["optionDefinitions"] as? [Any])?.compactMap { $0 as? [String: Any] } ?? []
                var seenDefinitions = Set<String>()
                var parsedDefs = rawDefs.compactMap(PPAccessoryViewerOptionDefinition.init(dictionary:))
                    .filter { seenDefinitions.insert($0.id).inserted }
                    .sorted { $0.sortOrder == $1.sortOrder ? $0.id < $1.id : $0.sortOrder < $1.sortOrder }

                // If no option definitions exist but legacy colour variants exist, synthesize Color option
                if parsedDefs.isEmpty && parsedVariants.contains(where: { !$0.hex.isEmpty || !$0.name.isEmpty }) {
                    var colorValues: [PPAccessoryViewerOptionValue] = []
                    var seenColorIds = Set<String>()
                    for variant in parsedVariants {
                        let colorId = variant.selectedOptions["color"] ?? variant.id
                        if seenColorIds.insert(colorId).inserted {
                            colorValues.append(
                                PPAccessoryViewerOptionValue(
                                    id: colorId,
                                    canonicalValue: variant.nameEn.isEmpty ? variant.nameAr : variant.nameEn,
                                    nameAr: variant.nameAr,
                                    nameEn: variant.nameEn,
                                    sortOrder: variant.sortOrder,
                                    hex: variant.hex.isEmpty ? nil : variant.hex
                                )
                            )
                        }
                    }
                    if !colorValues.isEmpty {
                        parsedDefs = [
                            PPAccessoryViewerOptionDefinition(
                                id: "color",
                                key: "color",
                                nameAr: PPAccessoryViewerL10n.text("accessory_view_colors_title"),
                                nameEn: PPAccessoryViewerL10n.text("accessory_view_colors_title"),
                                sortOrder: 0,
                                values: colorValues
                            )
                        ]
                    }
                }

                self.optionDefinitions = parsedDefs

                // 3. Resolve active selection
                var initialSelection: [String: String] = [:]
                self.currentVariant = nil
                if let activeVariant = parsedVariants.first(where: { $0.productId == currentProductId }) {
                    initialSelection = activeVariant.selectedOptions
                    self.currentVariant = activeVariant
                } else if let accessoryOpts = accessory.selectedOptions {
                    for (k, v) in accessoryOpts {
                        initialSelection[k.lowercased()] = v.lowercased()
                    }
                }

                // Never invent a choice: a first value may describe a different
                // sellable product. Missing axes stay unresolved until explicitly chosen.
                self.selectedOptions = initialSelection
                if let currentVariant = self.currentVariant,
                   !self.variantIdentityMatches(currentVariant, accessory: accessory) {
                    self.variantsPhase = .failed(
                        message: PPAccessoryViewerL10n.text("accessory_view_options_failed")
                    )
                    return
                }
                self.resolvedFamilyID = expectedFamilyID

                // Phase determination: if variants > 1 or optionDefinitions has choices, loaded; else empty
                let totalOptionChoices = parsedDefs.reduce(0) { $0 + $1.values.count }
                if (self.contentScope == .quickAdd && !parsedVariants.isEmpty) ||
                    self.variants.count > 1 || totalOptionChoices > 1 ||
                    (!parsedDefs.isEmpty && !self.hasResolvedVariantOptions) {
                    self.variantsPhase = .loaded
                } else {
                    self.variantsPhase = .empty
                }
            }
        }
    }

    func retryVariants() {
        loadVariants()
    }

    /// Finds a sellable variant matching the provided option dictionary.
    func findVariant(matching options: [String: String]) -> PPAccessoryViewerVariant? {
        guard !options.isEmpty else { return nil }
        return variants.first { variant in
            guard !variant.isArchived else { return false }
            for (optId, valId) in options {
                if variant.selectedOptions[optId] != valId {
                    return false
                }
            }
            return true
        }
    }

    /// Evaluates dynamic compatibility & stock status for an option value.
    func status(
        forOptionValue value: PPAccessoryViewerOptionValue,
        inOption option: PPAccessoryViewerOptionDefinition
    ) -> PPAccessoryViewerOptionValueStatus {
        let optId = option.id.lowercased()
        let valId = value.id.lowercased()

        // 1. Is this value currently selected?
        if selectedOptions[optId] == valId {
            return .selected
        }

        // 2. Build candidate selection keeping other axes fixed
        var candidate = selectedOptions
        candidate[optId] = valId

        // 3. Find if a variant matches this combination
        if let match = findVariant(matching: candidate) {
            if match.productId == accessory?.accessoryID {
                return (snapshot?.quantity ?? 0) > 0 ? .available : .outOfStock
            }
            return .available
        }

        // 4. No variant fits the current combination. The value is still buyable
        //    when another combination carries it, because selecting it adjusts
        //    the other axes. Only a value no sellable variant carries is a dead
        //    end, and only that one is presented as unavailable.
        return sellableAlternative(forOption: optId, valueId: valId) != nil
            ? .incompatible
            : .notOffered
    }

    /// Best sellable variant carrying `valueId` on `optionId`, preferring the
    /// combination that changes the fewest other axes.
    ///
    /// Read-only. Resolution is deterministic so the same tap always lands on
    /// the same product: closeness to the current selection, then the family's
    /// default, then server sort order, then product id.
    func sellableAlternative(
        forOption optionId: String,
        valueId: String
    ) -> PPAccessoryViewerVariant? {
        let optId = optionId.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let valId = valueId.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !optId.isEmpty, !valId.isEmpty else { return nil }

        let candidates = variants.filter { variant in
            !variant.isArchived && variant.selectedOptions[optId] == valId
        }
        guard !candidates.isEmpty else { return nil }

        func preservedAxisCount(_ variant: PPAccessoryViewerVariant) -> Int {
            selectedOptions.reduce(into: 0) { total, entry in
                guard entry.key != optId else { return }
                if variant.selectedOptions[entry.key] == entry.value {
                    total += 1
                }
            }
        }

        return candidates.min { lhs, rhs in
            let lhsPreserved = preservedAxisCount(lhs)
            let rhsPreserved = preservedAxisCount(rhs)
            if lhsPreserved != rhsPreserved { return lhsPreserved > rhsPreserved }
            if lhs.isDefault != rhs.isDefault { return lhs.isDefault }
            if lhs.sortOrder != rhs.sortOrder { return lhs.sortOrder < rhs.sortOrder }
            return lhs.productId < rhs.productId
        }
    }

    /// Axes that still have no resolved value, in server order.
    var unresolvedOptionNames: [String] {
        guard !optionDefinitions.isEmpty else { return [] }
        return optionDefinitions.compactMap { definition in
            guard let valueID = selectedOptions[definition.id],
                  definition.values.contains(where: { $0.id == valueID }) else {
                return definition.localizedName
            }
            return nil
        }
    }

    /// User taps an option value (e.g. Size = "Large" or Color = "Red").
    func selectOptionValue(optionId: String, valueId: String) {
        guard cartPhase != .processing, checkoutPhase != .preparingCart else {
            bannerMessage = PPAccessoryViewerL10n.text("accessory_view_options_busy")
            return
        }
        guard canChangeVariant else {
            bannerMessage = PPAccessoryViewerL10n.text("accessory_view_options_busy")
            return
        }

        let cleanOptId = optionId.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let cleanValId = valueId.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        // If already selected, do nothing
        if selectedOptions[cleanOptId] == cleanValId {
            return
        }

        var target = selectedOptions
        target[cleanOptId] = cleanValId

        // Look for exact matching variant
        if let exactMatch = findVariant(matching: target) {
            selectVariant(exactMatch)
            return
        }

        // Otherwise move to the closest combination that carries this value, so
        // the customer is never blocked by the order they happened to tap in.
        if let bestAlternative = sellableAlternative(
            forOption: cleanOptId,
            valueId: cleanValId
        ) {
            selectVariant(bestAlternative)
            return
        }

        // Incompatible / unavailable combination
        bannerMessage = PPAccessoryViewerL10n.text("accessory_view_option_incompatible")
        UIAccessibility.post(
            notification: .announcement,
            argument: bannerMessage
        )
    }

    /// Switches the screen to another variant of the same family, in place.
    ///
    /// The variant's own `petAccessories` document becomes the product being viewed, so
    /// price, stock, images, cart state and the add-to-cart target all follow from it
    /// with no special-casing anywhere else.
    func selectVariant(_ variant: PPAccessoryViewerVariant) {
        guard canChangeVariant,
              !variant.isArchived,
              variants.contains(where: { $0.productId == variant.productId }) else { return }
        guard variant.productId != accessory?.accessoryID else {
            currentVariant = variant
            selectedOptions = variant.selectedOptions
            return
        }

        let requestID = UUID()
        variantRequestID = requestID
        let sourceProductID = accessory?.accessoryID
        let expectedFamilyID = accessory?.productFamilyId
        variantSelectionError = nil
        failedVariantProductId = nil
        switchingVariantProductId = variant.productId
        PPAccessoryViewerLegacyBridge.playSelectionFeedback()
        UIAccessibility.post(
            notification: .announcement,
            argument: PPAccessoryViewerL10n.formatted(
                "accessory_view_option_loading_format", optionSummary(for: variant)
            )
        )

        PPAccessoryViewerLegacyBridge.fetchAccessory(
            accessoryID: variant.productId
        ) { [weak self] resolved, error in
            Task { @MainActor in
                guard let self,
                      self.variantRequestID == requestID,
                      self.accessory?.accessoryID == sourceProductID,
                      self.accessory?.productFamilyId == expectedFamilyID else { return }

                guard let resolved, error == nil,
                      resolved.accessoryID == variant.productId,
                      resolved.productFamilyId == expectedFamilyID,
                      !resolved.variantIsArchived,
                      self.variantIdentityMatches(variant, accessory: resolved) else {
                    self.switchingVariantProductId = nil
                    self.failedVariantProductId = variant.productId
                    self.variantSelectionError = PPAccessoryViewerL10n.text(
                        error == nil
                            ? "accessory_view_option_missing"
                            : "accessory_view_option_switch_failed"
                    )
                    UIAccessibility.post(
                        notification: .announcement,
                        argument: self.variantSelectionError
                    )
                    return
                }

                self.apply(variantAccessory: resolved, variant: variant)
                self.switchingVariantProductId = nil
            }
        }
    }

    func retryVariantSelection() {
        guard let variant = variants.first(where: { $0.productId == failedVariantProductId }) else { return }
        selectVariant(variant)
    }

    func cancelVariantSelection() {
        // The read may still finish. Its request identity prevents a late commit.
        variantRequestID = UUID()
        switchingVariantProductId = nil
        variantSelectionError = nil
        failedVariantProductId = nil
    }

    /// Rebinds every piece of per-product state to a newly selected variant.
    private func apply(
        variantAccessory: PetAccessory,
        variant: PPAccessoryViewerVariant
    ) {
        let previousOwnerID = accessory?.ownerID
        let nextSnapshot = PPAccessoryViewerSnapshot(accessory: variantAccessory)

        accessory = variantAccessory
        snapshot = nextSnapshot
        refreshAccentColor()
        currentVariant = variant
        selectedOptions = variant.selectedOptions
        livePhase = nextSnapshot.isUnavailable ? .deleted : .refreshing

        // Quantity is per-product. Carrying "3" across a variant change would silently
        // request three of a variant that may only have one in stock.
        quantity = 1
        preparedCheckoutCartQuantity = nil
        checkoutPhase = .ready
        cartPhase = .ready
        successResetTask?.cancel()
        stockNotificationPhase = .idle

        refreshCartState()

        // Favorites are per-product, so this must be re-read. Owner and suggestions are
        // provider-scoped and identical across a family in practice.
        loadFavorite()
        if previousOwnerID != variantAccessory.ownerID {
            loadOwner()
            loadSuggestions()
        }

        // Re-point the live listener at the new document
        startLiveListener()

        let urls = nextSnapshot.media.compactMap(\.imageURL)
        PPAccessoryViewerLegacyBridge.prefetch(urls: urls)

        if nextSnapshot.isUnavailable {
            bannerMessage = PPAccessoryViewerL10n.text(
                "accessory_view_option_unavailable"
            )
        } else {
            bannerMessage = nil
        }

        UIAccessibility.post(
            notification: .announcement,
            argument: PPAccessoryViewerL10n.formatted(
                "accessory_view_options_confirmed_format",
                optionSummary(for: variant)
            )
        )
    }

    private func loadFavorite() {
        guard contentScope == .productDetail else { return }
        guard let accessory else { return }
        let accessoryID = accessory.accessoryID
        let requestID = UUID()
        favoriteRequestID = requestID
        guard PPAccessoryViewerLegacyBridge.isSignedIn() else {
            isFavorite = false
            favoritePhase = .idle
            return
        }
        favoritePhase = .loading
        PPAccessoryViewerLegacyBridge.loadFavorite(
            accessoryID: accessoryID
        ) { [weak self] favorite, error in
            Task { @MainActor in
                guard let self, self.favoriteRequestID == requestID,
                      self.accessory?.accessoryID == accessoryID else { return }
                self.isFavorite = favorite
                self.favoritePhase = error == nil
                    ? .loaded
                    : .failed(
                        message: PPAccessoryViewerL10n.text(
                            "accessory_view_favorite_failed"
                        )
                    )
            }
        }
    }

    private func scheduleSuccessReset() {
        successResetTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            guard !Task.isCancelled else { return }
            self?.cartPhase = .ready
        }
    }

    private func scheduleFailureReset() {
        successResetTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 700_000_000)
            guard !Task.isCancelled else { return }
            self?.cartPhase = .ready
        }
    }

    private func startLiveListener() {
        stopLiveListener()
        guard let accessoryID = accessory?.accessoryID, !accessoryID.isEmpty else {
            livePhase = .deleted
            return
        }
        livePhase = .refreshing
        observeShop()
        let requestID = liveRequestID
        // An initial cache event is normal while connecting. Keep purchases
        // disabled and offer retry if the server never confirms this item.
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            guard let self, self.liveRequestID == requestID, self.livePhase == .refreshing else { return }
            self.livePhase = .stale
        }
        liveRegistration = PPAccessoryViewerLegacyBridge.listenToAccessory(
            accessoryID: accessoryID,
            onUpdate: { [weak self] status, updatedAccessory in
            Task { @MainActor in
                guard let self, self.liveRequestID == requestID,
                      self.accessory?.accessoryID == accessoryID else { return }
                switch status {
                case .updated:
                    guard let updatedAccessory else { return }
                    if self.bannerMessage == PPAccessoryViewerL10n.text("accessory_view_live_data_stale") {
                        self.bannerMessage = nil
                    }
                    let familyIdentityChanged =
                        self.accessory?.productFamilyId != updatedAccessory.productFamilyId ||
                        self.accessory?.variantCombinationKey != updatedAccessory.variantCombinationKey ||
                        self.accessory?.selectedOptions != updatedAccessory.selectedOptions ||
                        self.accessory?.variantIsArchived != updatedAccessory.variantIsArchived
                    let oldPrice = self.snapshot?.price
                    let oldQuantity = self.snapshot?.quantity
                    let nextSnapshot = PPAccessoryViewerSnapshot(
                        accessory: updatedAccessory
                    )
                    let sellerChanged = self.accessory?.ownerID != updatedAccessory.ownerID
                    self.accessory = updatedAccessory
                    self.snapshot = nextSnapshot
                    self.observeShop()
                    if sellerChanged {
                        self.loadOwner()
                        self.loadSuggestions()
                    }
                    self.refreshAccentColor()
                    self.livePhase = nextSnapshot.isUnavailable
                        ? .deleted
                        : .current
                    self.refreshCartState()
                    if familyIdentityChanged {
                        self.cancelVariantSelection()
                        self.loadVariants()
                    }

                    if oldPrice != nextSnapshot.price {
                        self.pricePulseToken += 1
                        self.bannerMessage = PPAccessoryViewerL10n.text(
                            "accessory_view_live_price_updated"
                        )
                    } else if oldQuantity != nextSnapshot.quantity {
                        self.bannerMessage =
                            PPAccessoryViewerL10n.formatted(
                                "accessory_view_live_stock_updated_format",
                                PPAccessoryViewerL10n.integer(
                                    nextSnapshot.quantity
                                )
                            )
                        UIAccessibility.post(
                            notification: .announcement,
                            argument: self.bannerMessage
                        )
                    }

                    if nextSnapshot.isUnavailable {
                        self.bannerMessage = PPAccessoryViewerL10n.text(
                            "accessory_view_live_product_removed"
                        )
                    }
                case .missing:
                    self.livePhase = .deleted
                    self.bannerMessage = PPAccessoryViewerL10n.text(
                        "accessory_view_live_product_removed"
                    )
                case .failed:
                    guard self.livePhase != .refreshing else { return }
                    self.livePhase = .stale
                    self.bannerMessage = PPAccessoryViewerL10n.text(
                        "accessory_view_live_data_stale"
                    )
                @unknown default:
                    self.livePhase = .stale
                }
            }
        })
    }

    private func stopLiveListener() {
        shopMonitor.stop()
        liveRequestID = UUID()
        if let registration = liveRegistration as? NSObject {
            registration.perform(Selector(("remove")))
        }
        liveRegistration = nil
    }
}
