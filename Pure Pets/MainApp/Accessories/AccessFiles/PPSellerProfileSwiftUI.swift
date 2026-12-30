import Combine
import FirebaseAuth
import FirebaseFirestore
import FirebaseFunctions
import SwiftUI
import UIKit

@MainActor
final class PPSellerCartState: ObservableObject {
    @Published private(set) var count = 0

    func refresh() {
        let nextCount = PPAccessoryViewerLegacyBridge.cartItemsCount()
        guard count != nextCount else { return }
        count = nextCount
    }
}

@objc(SellerProfileVCDelegate)
public protocol PPSellerProfileDelegate: AnyObject {
    @objc optional func sellerProfileDidTapContact(_ seller: UserModel)
    @objc optional func sellerProfileDidTapCall(_ seller: UserModel)
    @objc optional func sellerProfileDidSelectItem(_ item: AnyObject)
}

struct PPSellerProfileAlert: Identifiable {
    let id = UUID()
    let titleKey: String
    let messageKey: String
}

/// Stable, prepared inputs shared by masonry, card binding and prefetch.
struct PPSellerProfileCatalogRecord: Identifiable {
    let id: String
    let item: PetAccessory
    let viewModel: PPUniversalCellViewModel
}

struct PPSellerProfileCatalogSnapshot {
    let revision = UUID()
    let records: [PPSellerProfileCatalogRecord]

    init(models: [PPUniversalCellViewModel] = []) {
        var seen = Set<String>()
        records = models.compactMap { model in
            guard let item = model.modelObject as? PetAccessory,
                  !item.accessoryID.isEmpty,
                  seen.insert(item.accessoryID).inserted else { return nil }
            return PPSellerProfileCatalogRecord(id: item.accessoryID, item: item, viewModel: model)
        }
    }
}

@MainActor
final class PPSellerProfileStore: ObservableObject {
    enum ItemsPhase: Equatable {
        case loading
        case loaded
        case empty
        case failed
    }

    @Published private(set) var seller: UserModel?
    @Published private(set) var catalog = PPSellerProfileCatalogSnapshot()
    @Published private(set) var isRefreshingItems = false
    @Published private(set) var catalogRefreshFailed = false
    @Published private(set) var catalogContextIdentity = UUID()
    @Published private(set) var itemsPhase: ItemsPhase = .empty
    @Published private(set) var ratingValue = 0.0
    @Published private(set) var reviewCount = 0
    @Published private(set) var ratingEligibilityLoaded = false
    @Published private(set) var isCheckingRatingEligibility = false
    @Published private(set) var canRateProvider = false
    @Published private(set) var hasExistingProviderReview = false
    @Published private(set) var isSubmittingProviderReview = false
    @Published var showsRatingSheet = false
    @Published var selectedRating = 0
    @Published var reviewComment = ""
    @Published var alert: PPSellerProfileAlert? {
        didSet {
            guard let alert else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                let vc = self.presenter ?? AppManager.sharedInstance().topViewController()
                PPAlertHelper.showInfo(
                    in: vc,
                    title: PPProviderStorefrontL10n.text(alert.titleKey),
                    subtitle: PPProviderStorefrontL10n.text(alert.messageKey)
                )
            }
        }
    }
    // Cart state is observed only by the pinned cart control. A cart update
    // must not invalidate the storefront's product-grid parent.
    let cartState = PPSellerCartState()
    @Published private(set) var cartRevision = 0
    var legacyCartIdentity: Int { cartRevision }
    @Published private(set) var bottomClearance: CGFloat = 0

    weak var presenter: UIViewController?

    private var categoryIdentifier: String?
    private var seededItems: [PetAccessory] = []
    private var itemsToken = UUID()
    private var catalogRequest: PPProviderStorefrontCatalogRequest?
    private var scrollInteractionActive = false
    private var pendingCatalogModels: [PPUniversalCellViewModel]?
    private var ratingEligibilityUID = ""
    private var existingProviderRating = 0
    private var existingProviderReviewComment = ""
    private var ratingListener: ListenerRegistration?
    private var imagePrefetchTasks: [String: AppRemoteImageTask] = [:]
    private var prefetchedImageKeys = Set<String>()
    private var prefetchOrder: [String] = []
    private var prefetchFailures: [String: Date] = [:]
    private var prefetchTokens: [String: UUID] = [:]
    private var lastPrefetchOrdinal: Int?
    private var prefetchDirection = 1
    private var prefetchGeneration = 0

    deinit {
        catalogRequest?.cancel()
        ratingListener?.remove()
        imagePrefetchTasks.values.forEach { $0.cancel() }
    }

    var sellerID: String {
        PPProviderStorefrontDataBridge.sellerIdentifier(for: seller)
    }

    var sellerDisplayName: String {
        if let officialName = PPAccessoryViewerLegacyBridge.officialMarketplaceName(forUserID: sellerID) {
            return officialName
        }
        guard let seller else {
            return PPProviderStorefrontL10n.text("premium_seller")
        }
        let displayName = PPAccessoryViewerLegacyBridge.displayName(for: seller)
        return displayName.isEmpty
            ? PPProviderStorefrontL10n.text("premium_seller")
            : displayName
    }

    var sellerAbout: String {
        PPProviderStorefrontDataBridge.sellerAbout(for: seller)
    }

    var sellerAvatarURL: String {
        guard let seller else { return "" }
        return PPAccessoryViewerLegacyBridge.avatarURL(for: seller) ?? ""
    }

    var sellerIsVerified: Bool {
        guard let seller else { return false }
        return PPAccessoryViewerLegacyBridge.isVerified(user: seller)
    }

    private let shopMonitor = PPPartnerShopMonitor()
    @Published private(set) var shopState: PPPartnerShopState = .checking

    private var checksAvailability: Bool {
        isProviderStorefront &&
            PPAccessoryViewerLegacyBridge.officialMarketplaceName(forUserID: sellerID) == nil
    }

    var shopMessage: String? { checksAvailability ? shopState.message : nil }

    var sellerIsActive: Bool {
        PPProviderStorefrontDataBridge.isSellerActive(seller) &&
            (!checksAvailability || shopMonitor.acceptsOrders(seller: sellerID, pharmacy: isPharmacyStorefront))
    }

    func checkChange(_ item: PetAccessory, quantity: Int, completion: @escaping @MainActor (Bool) -> Void) {
        let increases = quantity > PPAccessoryViewerLegacyBridge.cartQuantity(for: item)
        guard !increases || (!sellerID.isEmpty && item.ownerID == sellerID) else {
            completion(false)
            return
        }
        // A seller can operate multiple activities. A missing storefront category
        // must never turn off the check for an actual partner item.
        let context = catalogContextIdentity
        shopMonitor.checkCartChange(item, quantity: quantity, providerStore: checksAvailability) { [weak self] result in
            guard let self, self.catalogContextIdentity == context else { completion(false); return }
            if let message = result.message, let presenter = self.presenter, presenter.viewIfLoaded?.window != nil {
                PPAlertHelper.showInfo(in: presenter, title: PPAccessoryViewerL10n.text("accessory_view_item_unavailable"),
                                       subtitle: message)
            }
            completion(result == .open)
        }
    }

    func observeShop(retry: Bool = false) {
        guard checksAvailability else {
            shopMonitor.stop()
            shopState = .open
            return
        }
        shopMonitor.observe(seller: sellerID, pharmacy: isPharmacyStorefront, retry: retry) { [weak self] state in
            self?.shopState = state
        }
    }

    func pauseShop() { shopMonitor.stop() }

    var isProviderStorefront: Bool {
        !(categoryIdentifier ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .isEmpty
    }

    var isPharmacyStorefront: Bool {
        isProviderStorefront && normalizedCategory == "pharmacy"
    }

    var categoryTitle: String {
        guard isProviderStorefront else {
            return PPProviderStorefrontL10n.text("premium_seller")
        }
        return PPProviderStorefrontL10n.text(
            isPharmacyStorefront
                ? "provider_pharmacies_title"
                : "provider_marketplace_title"
        )
    }

    var categorySupportText: String {
        guard isProviderStorefront else {
            return PPProviderStorefrontL10n.text("premium_seller_on_platform")
        }
        return PPProviderStorefrontL10n.text(
            isPharmacyStorefront
                ? "provider_storefront_subtitle_pharmacy"
                : "provider_storefront_subtitle_marketplace"
        )
    }

    var storefrontDescription: String {
        guard isProviderStorefront else {
            return PPProviderStorefrontL10n.text("premium_seller_description")
        }
        return PPProviderStorefrontL10n.text(
            isPharmacyStorefront
                ? "provider_storefront_description_pharmacy"
                : "provider_storefront_description_marketplace"
        )
    }

    var itemsTitle: String {
        guard isProviderStorefront else {
            return PPProviderStorefrontL10n.text("seller_items")
        }
        return PPProviderStorefrontL10n.text(
            isPharmacyStorefront
                ? "provider_storefront_items_title_pharmacy"
                : "provider_storefront_items_title_marketplace"
        )
    }

    var emptyItemsText: String {
        guard isProviderStorefront else {
            return PPProviderStorefrontL10n.text("seller_profile_empty_items")
        }
        return PPProviderStorefrontL10n.text(
            isPharmacyStorefront
                ? "provider_storefront_empty_pharmacy"
                : "provider_storefront_empty_marketplace"
        )
    }

    var statusText: String {
        if sellerIsVerified {
            return PPProviderStorefrontL10n.text("verified")
        }
        if sellerIsActive {
            return PPProviderStorefrontL10n.text("provider_company_status_active")
        }
        return ""
    }

    var ratingText: String {
        guard reviewCount > 0, ratingValue > 0 else {
            return PPProviderStorefrontL10n.text("provider_rating_new")
        }
        return String(format: "%.1f", ratingValue)
    }

    var rateActionTitle: String {
        if isCheckingRatingEligibility || isSubmittingProviderReview {
            return PPProviderStorefrontL10n.text(
                isSubmittingProviderReview
                    ? "provider_rating_submitting"
                    : "provider_rating_checking"
            )
        }
        if PPAccessoryViewerLegacyBridge.isSignedIn(),
           ratingEligibilityLoaded,
           !canRateProvider {
            return PPProviderStorefrontL10n.text("provider_rating_purchase_required_short")
        }
        if hasExistingProviderReview {
            return PPProviderStorefrontL10n.text("provider_rating_update_action")
        }
        if reviewCount > 0, ratingValue > 0 {
            return PPProviderStorefrontL10n.format(
                "provider_rating_action_score_format",
                ratingValue
            )
        }
        return PPProviderStorefrontL10n.text("provider_rating_action")
    }

    var rateActionSymbol: String {
        if isCheckingRatingEligibility || isSubmittingProviderReview {
            return "clock"
        }
        if PPAccessoryViewerLegacyBridge.isSignedIn(),
           ratingEligibilityLoaded,
           !canRateProvider {
            return "lock.fill"
        }
        return hasExistingProviderReview ? "star.circle.fill" : "star.fill"
    }

    var rateActionDisabled: Bool {
        isCheckingRatingEligibility || isSubmittingProviderReview || sellerID.isEmpty
    }

    var shouldShowRateAction: Bool {
        !sellerID.isEmpty && !isCurrentUserSeller
    }

    func configure(
        seller: UserModel?,
        seededItems: [PetAccessory],
        categoryIdentifier: String?
    ) {
        let nextSellerID = PPProviderStorefrontDataBridge.sellerIdentifier(for: seller)
        let sellerChanged = nextSellerID != sellerID
        let categoryChanged = self.categoryIdentifier != categoryIdentifier
        let seedsChanged = self.seededItems.map(\.accessoryID) != seededItems.map(\.accessoryID)

        self.seller = seller
        self.seededItems = seededItems
        self.categoryIdentifier = categoryIdentifier

        if sellerChanged || categoryChanged {
            observeShop()
            resetRatingState()
            catalogContextIdentity = UUID()
            catalog = PPSellerProfileCatalogSnapshot()
            loadItems()
            startRatingListener()
            refreshRatingEligibility()
        } else if seedsChanged && catalog.records.isEmpty {
            loadItems()
        }
        refreshCartCount()
    }

    private func publishCatalog(_ models: [PPUniversalCellViewModel]) {
        cancelStorefrontPrefetch()
        catalog = PPSellerProfileCatalogSnapshot(models: models)
    }

    func loadItems() {
        catalogRequest?.cancel()
        pendingCatalogModels = nil
        cancelStorefrontPrefetch()
        let sellerID = sellerID
        let token = UUID()
        itemsToken = token
        catalogRefreshFailed = false

        guard !sellerID.isEmpty else {
            catalog = PPSellerProfileCatalogSnapshot()
            itemsPhase = .empty
            isRefreshingItems = false
            return
        }

        isRefreshingItems = true
        if catalog.records.isEmpty { itemsPhase = .loading }

        catalogRequest = PPProviderStorefrontDataBridge.fetchStorefrontCatalog(
            ownerID: sellerID,
            categoryIdentifier: categoryIdentifier,
            seededItems: seededItems,
            preview: { [weak self] models in
                guard let self, self.itemsToken == token,
                      self.catalog.records.isEmpty, !models.isEmpty else { return }
                self.publishCatalog(models)
                self.itemsPhase = .loaded
            },
            completion: { [weak self] models, error in
                guard let self, self.itemsToken == token else { return }
                self.catalogRequest = nil
                if error != nil {
                    self.isRefreshingItems = false
                    // Keep a usable existing snapshot and expose retry separately.
                    self.catalogRefreshFailed = !self.catalog.records.isEmpty
                    self.itemsPhase = self.catalog.records.isEmpty ? .failed : .loaded
                    return
                }
                if self.scrollInteractionActive && !self.catalog.records.isEmpty {
                    // Preserve the seed/previous snapshot through a drag or
                    // fling. Commit the prepared result as soon as scrolling settles.
                    self.pendingCatalogModels = models
                } else {
                    self.finishCatalogRefresh(models)
                }
            }
        )
    }

    private func finishCatalogRefresh(_ models: [PPUniversalCellViewModel]) {
        publishCatalog(models)
        itemsPhase = catalog.records.isEmpty ? .empty : .loaded
        isRefreshingItems = false
    }

    func setStorefrontScrollActive(_ active: Bool) {
        guard scrollInteractionActive != active else { return }
        scrollInteractionActive = active
        if !active, let pending = pendingCatalogModels {
            pendingCatalogModels = nil
            finishCatalogRefresh(pending)
        }
    }

    func retryItems() {
        guard !isRefreshingItems else { return }
        loadItems()
    }

    func updateBottomClearance(_ value: CGFloat) {
        // UIKit can call viewDidLayoutSubviews throughout a scroll. Publishing
        // an unchanged inset would invalidate the complete SwiftUI catalog.
        guard bottomClearance != value else { return }
        bottomClearance = value
    }

    // Match Marketplace Data View's bounded, direction-aware image warm-up.
    // Catalogue fetching remains owned by PPProviderStorefrontDataBridge.
    func prefetchStorefrontImages(
        after ordinal: Int,
        recordID: String,
        in displayedRecords: [PPSellerProfileCatalogRecord],
        catalogRevision: UUID,
        targetSize: CGSize
    ) {
        guard itemsPhase == .loaded, catalog.revision == catalogRevision,
              displayedRecords.indices.contains(ordinal),
              displayedRecords[ordinal].id == recordID else { return }

        let previousDirection = prefetchDirection
        let jump = lastPrefetchOrdinal.map { abs(ordinal - $0) > 8 } ?? false
        if let last = lastPrefetchOrdinal {
            if abs(ordinal - last) >= 2 {
                prefetchDirection = ordinal > last ? 1 : -1
                lastPrefetchOrdinal = ordinal
            }
        } else {
            lastPrefetchOrdinal = ordinal
        }

        let generation = prefetchGeneration
        let candidates = (1...6).compactMap { offset -> PPSellerProfileCatalogRecord? in
            let index = ordinal + offset * prefetchDirection
            return displayedRecords.indices.contains(index) ? displayedRecords[index] : nil
        }
        func key(for url: String) -> String {
            "\(url)|\(targetSize.width)|\(targetSize.height)"
        }
        let desired = Set(candidates.compactMap { candidate -> String? in
            candidate.viewModel.imageURL.flatMap { $0.isEmpty ? nil : key(for: $0) }
        })

        if previousDirection != prefetchDirection || jump {
            for stale in Array(imagePrefetchTasks.keys) where !desired.contains(stale) {
                prefetchTokens.removeValue(forKey: stale)
                imagePrefetchTasks.removeValue(forKey: stale)?.cancel()
            }
        }

        let now = Date()
        prefetchFailures = prefetchFailures.filter { now.timeIntervalSince($0.value) < 15 }
        for candidate in candidates {
            guard prefetchTokens.count < 4 else { break }
            guard let url = candidate.viewModel.imageURL, !url.isEmpty else { continue }
            let imageKey = key(for: url)
            guard !prefetchedImageKeys.contains(imageKey),
                  prefetchTokens[imageKey] == nil,
                  prefetchFailures[imageKey] == nil else { continue }

            let token = UUID()
            prefetchTokens[imageKey] = token
            if let task = AppRemoteImagePipeline.load(
                urlString: url,
                displaySize: targetSize,
                retryCount: 0,
                isPrefetch: true,
                completion: { [weak self] image in
                    Task { @MainActor in
                        guard let self,
                              self.prefetchGeneration == generation,
                              self.prefetchTokens[imageKey] == token else { return }
                        self.prefetchTokens.removeValue(forKey: imageKey)
                        self.imagePrefetchTasks.removeValue(forKey: imageKey)
                        if image != nil {
                            if self.prefetchedImageKeys.insert(imageKey).inserted {
                                self.prefetchOrder.append(imageKey)
                            }
                            if self.prefetchOrder.count > 256 {
                                self.prefetchedImageKeys.remove(self.prefetchOrder.removeFirst())
                            }
                        } else {
                            self.prefetchFailures[imageKey] = Date()
                            // Bound failure bookkeeping even during bursts of
                            // malformed/expired image URLs in a large catalog.
                            if self.prefetchFailures.count > 64,
                               let oldest = self.prefetchFailures.min(by: { $0.value < $1.value })?.key {
                                self.prefetchFailures.removeValue(forKey: oldest)
                            }
                        }
                    }
                }
            ) {
                imagePrefetchTasks[imageKey] = task
            }
        }
    }

    func cancelStorefrontPrefetch() {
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

    func refreshCartCount() {
        cartState.refresh()
    }

    func cartDidChange() {
        refreshCartCount()
        // iOS 15 compatibility cards do not observe CartUpdated themselves.
        // The iOS 16+ Universal Cells own their own cart reconciliation.
        if #unavailable(iOS 16.0) { cartRevision += 1 }
    }

    func requestRating() {
        guard let presenter else { return }
        guard PPAccessoryViewerLegacyBridge.isSignedIn() else {
            // The shared auth flow replaces the root controller on success, so
            // it owns post-auth navigation instead of resuming this sheet.
            PPAccessoryViewerLegacyBridge.presentSignIn(from: presenter) { _ in }
            return
        }
        guard !isCurrentUserSeller else {
            alert = PPSellerProfileAlert(
                titleKey: "provider_rating_owner_block",
                messageKey: "provider_rating_owner_block"
            )
            return
        }
        guard !isCheckingRatingEligibility, !isSubmittingProviderReview else {
            return
        }

        if ratingEligibilityLoaded {
            openRatingSheetIfEligible()
        } else {
            refreshRatingEligibility { [weak self] _ in
                self?.openRatingSheetIfEligible()
            }
        }
    }

    func submitRating() {
        let providerID = sellerID
        guard !providerID.isEmpty, (1...5).contains(selectedRating) else { return }

        isSubmittingProviderReview = true
        Functions.functions(region: "us-central1")
            .httpsCallable("submitProviderReview")
            .call([
                "providerID": providerID,
                "rating": selectedRating,
                "comment": reviewComment.trimmingCharacters(in: .whitespacesAndNewlines),
                "platform": "ios"
            ]) { [weak self] result, error in
                Task { @MainActor in
                    guard let self else { return }
                    self.isSubmittingProviderReview = false
                    guard error == nil, result?.data is [String: Any] else {
                        self.alert = PPSellerProfileAlert(
                            titleKey: "provider_rating_failed",
                            messageKey: "provider_rating_failed_subtitle"
                        )
                        return
                    }

                    let priorCount = max(self.reviewCount, 0)
                    let priorAverage = min(max(self.ratingValue, 0), 5)
                    if self.hasExistingProviderReview,
                       priorCount > 0,
                       self.existingProviderRating > 0 {
                        self.ratingValue = min(
                            max(
                                ((priorAverage * Double(priorCount))
                                    - Double(self.existingProviderRating)
                                    + Double(self.selectedRating)) / Double(priorCount),
                                0
                            ),
                            5
                        )
                    } else {
                        self.ratingValue = ((priorAverage * Double(priorCount))
                            + Double(self.selectedRating)) / Double(priorCount + 1)
                        self.reviewCount = priorCount + 1
                    }

                    self.ratingEligibilityLoaded = true
                    self.canRateProvider = true
                    self.hasExistingProviderReview = true
                    self.existingProviderRating = self.selectedRating
                    self.existingProviderReviewComment = self.reviewComment
                    self.showsRatingSheet = false
                    self.alert = PPSellerProfileAlert(
                        titleKey: "provider_rating_success",
                        messageKey: "provider_rating_success_subtitle"
                    )
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                }
            }
    }

    func screenWillAppear() {
        startRatingListener()
        ratingEligibilityLoaded = false
        refreshRatingEligibility()
        refreshCartCount()
    }

    private var normalizedCategory: String {
        (categoryIdentifier ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }

    private var currentUserID: String {
        PPAccessoryViewerLegacyBridge.currentUserID() ?? ""
    }

    private var isCurrentUserSeller: Bool {
        !currentUserID.isEmpty && currentUserID == sellerID
    }

    private func resetRatingState() {
        ratingListener?.remove()
        ratingListener = nil
        ratingValue = 0
        reviewCount = 0
        ratingEligibilityLoaded = false
        isCheckingRatingEligibility = false
        canRateProvider = false
        hasExistingProviderReview = false
        existingProviderRating = 0
        existingProviderReviewComment = ""
        ratingEligibilityUID = ""
    }

    private func startRatingListener() {
        ratingListener?.remove()
        ratingListener = nil

        let providerID = sellerID
        guard !providerID.isEmpty, PPAccessoryViewerLegacyBridge.isSignedIn() else {
            return
        }

        ratingListener = Firestore.firestore()
            .collection("UsersCol")
            .document(providerID)
            .addSnapshotListener { [weak self] snapshot, error in
                guard error == nil, let data = snapshot?.data() else { return }
                Task { @MainActor in
                    guard let self, self.sellerID == providerID else { return }
                    self.ratingValue = min(
                        max((data["providerRatingValue"] as? NSNumber)?.doubleValue ?? 0, 0),
                        5
                    )
                    self.reviewCount = max(
                        (data["providerReviewCount"] as? NSNumber)?.intValue ?? 0,
                        0
                    )
                }
            }
    }

    private func refreshRatingEligibility(
        completion: ((Bool) -> Void)? = nil
    ) {
        let providerID = sellerID
        let currentUID = currentUserID
        guard !providerID.isEmpty,
              !currentUID.isEmpty,
              PPAccessoryViewerLegacyBridge.isSignedIn(),
              !isCurrentUserSeller else {
            ratingEligibilityLoaded = true
            isCheckingRatingEligibility = false
            canRateProvider = false
            hasExistingProviderReview = false
            ratingEligibilityUID = currentUID
            completion?(false)
            return
        }

        guard !isCheckingRatingEligibility else { return }
        if ratingEligibilityLoaded, ratingEligibilityUID == currentUID {
            completion?(canRateProvider)
            return
        }

        isCheckingRatingEligibility = true
        ratingEligibilityLoaded = false
        ratingEligibilityUID = currentUID
        Functions.functions(region: "us-central1")
            .httpsCallable("getProviderReviewEligibility")
            .call(["providerID": providerID]) { [weak self] result, error in
                Task { @MainActor in
                    guard let self,
                          self.sellerID == providerID,
                          self.currentUserID == currentUID else { return }
                    self.isCheckingRatingEligibility = false
                    guard error == nil, let data = result?.data as? [String: Any] else {
                        self.ratingEligibilityLoaded = false
                        self.canRateProvider = false
                        completion?(false)
                        return
                    }

                    self.ratingEligibilityLoaded = true
                    self.canRateProvider = data["eligible"] as? Bool ?? false
                    self.hasExistingProviderReview = data["hasReview"] as? Bool ?? false
                    self.existingProviderRating = min(
                        max((data["rating"] as? NSNumber)?.intValue ?? 0, 0),
                        5
                    )
                    self.existingProviderReviewComment = data["comment"] as? String ?? ""
                    self.ratingValue = min(
                        max((data["providerRatingValue"] as? NSNumber)?.doubleValue ?? self.ratingValue, 0),
                        5
                    )
                    self.reviewCount = max(
                        (data["providerReviewCount"] as? NSNumber)?.intValue ?? self.reviewCount,
                        0
                    )
                    completion?(self.canRateProvider)
                }
            }
    }

    private func openRatingSheetIfEligible() {
        guard ratingEligibilityLoaded else {
            alert = PPSellerProfileAlert(
                titleKey: "provider_rating_check_failed",
                messageKey: "provider_rating_check_failed_subtitle"
            )
            return
        }
        guard canRateProvider else {
            alert = PPSellerProfileAlert(
                titleKey: "provider_rating_purchase_required_title",
                messageKey: "provider_rating_purchase_required_subtitle"
            )
            return
        }
        selectedRating = existingProviderRating
        reviewComment = existingProviderReviewComment
        showsRatingSheet = true
    }
}

private struct PPSellerProfileScreen: View {
    @ObservedObject var store: PPSellerProfileStore
    let onBack: () -> Void
    let onCart: () -> Void
    let onMessage: () -> Void
    let onRate: () -> Void
    let delegate: PPUniversalCellDelegate?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Namespace private var identityTransition
    @State private var compactIdentity = false
    @State private var navigationFrame: CGRect = .zero
    @State private var catalogProjection = PPSellerProfileCatalogProjection()
    @State private var shopfrontPanel: PPSellerShopfrontPanel?
    @State private var afterPanelDismissal: (() -> Void)?
    @State private var searchText = ""
    @FocusState private var searchFocused: Bool

    private var query: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // Category identifiers scope inventory and copy. Every seller entry uses the same shopfront.
    private var shop: PPSellerShopfrontPalette { .init(dark: colorScheme == .dark) }
    private var searchingShop: Bool {
        !store.catalog.records.isEmpty && (searchFocused || !query.isEmpty)
    }

    var body: some View {
        GeometryReader { viewport in
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    storefrontContent(in: viewport.size)
                        .id("storefront.content")
                }
                .coordinateSpace(name: "providerStorefrontScroll")
                .modifier(PPSellerKeyboardDismissal())
                .onChange(of: searchingShop) { searching in
                    if !searching { compactIdentity = false }
                    proxy.scrollTo("storefront.content", anchor: .top)
                }
                .onPreferenceChange(PPSellerIdentityScrolledKey.self) { isScrolled in
                    // A lazy hero may leave the hierarchy far below the fold.
                    // Only an actual measurement can change the pinned identity.
                    guard let isScrolled, compactIdentity != isScrolled else { return }
                    withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.88)) {
                        compactIdentity = isScrolled
                    }
                }
                .safeAreaInset(edge: .top, spacing: 0) {
                    topNavigationBar
                }
            }
        }
        .onPreferenceChange(PPSellerNavigationFrameKey.self) { frame in
            guard !frame.isEmpty, navigationFrame != frame else { return }
            navigationFrame = frame
        }
        .background(shop.shelf.ignoresSafeArea())
        .sheet(isPresented: $store.showsRatingSheet) {
            PPSellerProfileRatingSheet(store: store)
                .environment(\.locale, locale)
                .environment(\.layoutDirection, layoutDirection)
        }
        .sheet(item: $shopfrontPanel, onDismiss: {
            let action = afterPanelDismissal
            afterPanelDismissal = nil
            action?()
        }) { panel in
            shopfrontDetails(panel)
                .environment(\.locale, locale)
                .environment(\.layoutDirection, layoutDirection)
        }
        .onChange(of: store.catalogContextIdentity) { _ in
            afterPanelDismissal = nil
            shopfrontPanel = nil
            searchText = ""
            compactIdentity = false
            searchFocused = false
        }
        .onChange(of: query) { _ in
            store.cancelStorefrontPrefetch()
        }
        .onAppear { store.observeShop() }
        .onDisappear {
            store.pauseShop()
            store.setStorefrontScrollActive(false)
            store.cancelStorefrontPrefetch()
        }
        .accessibilityIdentifier("sellerProfileSwiftUIScreen")
    }

    private func storefrontContent(in size: CGSize) -> some View {
        let width = min(size.width, 1080)
        return LazyVStack(alignment: .leading, spacing: 0) {
            if !searchingShop {
                shopfrontIdentity(width: width)
                    .frame(maxWidth: .infinity)
                    .background(shop.hero.padding(.top, -size.height))
            }
            if let message = store.shopMessage {
                VStack(alignment: .leading, spacing: PPSpace.sm) {
                    Text(message).font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if store.shopState == .offline {
                        Button { store.observeShop(retry: true) } label: {
                            Text(PPAccessoryViewerL10n.text("Retry")).frame(minHeight: 44)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, PPSpace.xl)
                .padding(.vertical, PPSpace.sm)
                .accessibilityIdentifier("storefront.availability")
            }
            productsSection(width: width)
        }
        .padding(.bottom, max(PPSpace.xxxl, store.bottomClearance + PPSpace.xl))
        .frame(maxWidth: .infinity, alignment: .center)
        .background {
            PPMarketplaceScrollActivityProbe(onChange: store.setStorefrontScrollActive)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    // The identity moves into the navigation line when it leaves the viewport.
    // Native scrolling, interactive back and the shared floating cart retain ownership.
    private var topNavigationBar: some View {
        HStack(spacing: PPSpace.sm) {
            Button {
                if searchingShop {
                    clearSearch()
                } else {
                    searchFocused = false
                    onBack()
                }
            } label: {
                Image(systemName: "chevron.backward")
                    .font(.system(size: 17, weight: .bold))
                    .frame(width: 44, height: 44)
                    .background { navigationControlBackground }
                    .contentShape(Rectangle())
            }
            .buttonStyle(PPSellerProfileScaleButtonStyle())
            .accessibilityLabel(PPProviderStorefrontL10n.text(searchingShop ? "storefront_clear_search" : "Back"))
            .accessibilityIdentifier("storefront.back")

            shopfrontNavigationTitle

            PPSellerProfileCartButton(cartState: store.cartState) {
                searchFocused = false
                PPAccessoryViewerLegacyBridge.playSelectionFeedback()
                onCart()
            }
            .background { navigationControlBackground }
        }
        .foregroundStyle(shop.title)
        .padding(.horizontal, PPSpace.lg)
        .padding(.vertical, PPSpace.xs)
        .frame(maxWidth: 1080)
        .frame(maxWidth: .infinity)
        .background(shop.hero.ignoresSafeArea(edges: .top))
        .background {
            GeometryReader { geometry in
                Color.clear.preference(
                    key: PPSellerNavigationFrameKey.self,
                    value: geometry.frame(in: .global)
                )
            }
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color(uiColor: .separator).opacity(compactIdentity || searchingShop ? (contrast == .increased ? 1 : 0.35) : 0))
                .frame(height: 0.5)
                .allowsHitTesting(false)
        }
    }

    private var navigationControlBackground: some View {
        Circle().fill(shop.navigation)
            .overlay(Circle().strokeBorder(shop.caption.opacity(contrast == .increased ? 1 : 0)))
    }

    private var shopfrontNavigationTitle: some View {
        let compact = compactIdentity || searchingShop
        let title = store.isPharmacyStorefront ? store.categoryTitle : PPProviderStorefrontL10n.text("storefront_shop_title")
        return HStack(spacing: PPSpace.sm) {
            Button {
                searchFocused = false
                shopfrontPanel = .about
            } label: {
                if compact {
                    HStack(spacing: 5) {
                        if !dynamicTypeSize.isAccessibilitySize {
                            AppRemoteImage(
                                urlString: store.sellerAvatarURL,
                                displaySize: CGSize(width: 32, height: 32),
                                contentMode: .fill,
                                showsRetryAction: false,
                                placeholder: { PPPeekabooAvatar(name: store.sellerDisplayName) },
                                failurePlaceholder: { portraitFallback }
                            )
                            .frame(width: 32, height: 32)
                            .clipShape(Circle())
                            .id("storefront-provider-avatar-\(store.sellerID)")
                            .accessibilityHidden(true)
                        }
                        Text(isolated(store.sellerDisplayName))
                            .font(shopFont(17, style: .headline, weight: .bold))
                            .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                            .matchedGeometryEffect(id: "storefront-provider-name-\(store.sellerID)",
                                                   in: identityTransition, properties: .position)
                        if store.sellerIsVerified {
                            Image(systemName: "checkmark.seal.fill")
                                .foregroundStyle(Color.ppSuccess)
                                .accessibilityLabel(PPProviderStorefrontL10n.text("storefront_verified_provider"))
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                    .accessibilityIdentifier("storefront.smartTitle")
                } else {
                    Text(title)
                        .font(shopFont(19, style: .headline, weight: .bold))
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                        .multilineTextAlignment(.center)
                        .matchedGeometryEffect(id: "storefront-provider-name-\(store.sellerID)",
                                               in: identityTransition, properties: .position)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                        .accessibilityIdentifier("storefront.navigationTitle")
                }
            }
            .buttonStyle(PPSellerProfileScaleButtonStyle())
            .accessibilityHint(PPProviderStorefrontL10n.text("storefront_story_more"))

            if compact {
                Button {
                    searchFocused = false
                    onMessage()
                } label: {
                    Image(systemName: "ellipsis.bubble")
                        .font(.system(size: 18, weight: .medium))
                        .frame(width: 44, height: 44)
                        .background { navigationControlBackground }
                        .contentShape(Circle())
                }
                .buttonStyle(PPSellerProfileScaleButtonStyle())
                .disabled(store.seller == nil)
                .accessibilityLabel(PPProviderStorefrontL10n.text("storefront_message_action"))
                .accessibilityIdentifier("storefront.smartTitle.message")
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: compact)
    }

    private var portraitImage: some View {
        AppRemoteImage(
            urlString: store.sellerAvatarURL,
            displaySize: CGSize(width: 76, height: 76),
            contentMode: .fill,
            showsRetryAction: false,
            placeholder: { PPPeekabooAvatar(name: store.sellerDisplayName) },
            failurePlaceholder: { portraitFallback }
        )
        .frame(width: 76, height: 76)
        .background(Color.ppSecondarySurface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.ppSurfaceBorder, lineWidth: 1)
        }
    }

    private var portraitFallback: some View {
        ZStack {
            Color.ppSurface
            Image(systemName: store.isPharmacyStorefront ? "cross.case" : "storefront")
                .font(.system(size: 27, weight: .light))
                .foregroundStyle(Color.ppTextSecondary)
        }
    }

    private func productsSection(width: CGFloat) -> some View {
        LazyVStack(alignment: .leading, spacing: 18) {
            shopfrontShelf
            catalogBody(width: width)
                .padding(.horizontal, PPSpace.base)
                .frame(maxWidth: 1080, alignment: .leading)
                .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private func catalogBody(width: CGFloat) -> some View {
        catalogContent(width: width)
        if store.itemsPhase == .loaded && store.isRefreshingItems {
            ProgressView()
                .tint(Color.ppTextSecondary)
                .frame(maxWidth: .infinity, minHeight: 44)
                .accessibilityLabel(PPProviderStorefrontL10n.text("storefront_loading"))
                .transition(.opacity)
        } else if store.catalogRefreshFailed {
            PPSellerProfileItemsState(
                symbol: "wifi.exclamationmark",
                title: PPProviderStorefrontL10n.text("provider_storefront_error_message"),
                actionTitle: PPProviderStorefrontL10n.text("provider_retry"),
                action: store.retryItems
            )
            .transition(.opacity)
        }
    }

    private func clearSearch() {
        searchFocused = false
        searchText = ""
    }

    private var catalogSearch: some View {
        HStack(spacing: PPSpace.sm) {
            HStack(spacing: PPSpace.sm) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 17, weight: .regular))
                    .foregroundStyle(shop.secondary)
                    .accessibilityHidden(true)
                TextField(
                    PPProviderStorefrontL10n.text("storefront_search_placeholder"),
                    text: $searchText,
                    prompt: Text(searchPrompt).foregroundColor(shop.secondary)
                )
                .font(shopFont(17, style: .subheadline))
                .foregroundStyle(Color.ppTextPrimary)
                .multilineTextAlignment(.leading)
                .submitLabel(.search)
                .focused($searchFocused)
                .onSubmit { searchFocused = false }
                .accessibilityLabel(searchLabel)
                .accessibilityIdentifier("storefront.catalogSearch")
                if !searchText.isEmpty {
                    Button {
                        clearSearch()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(shop.secondary)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(PPProviderStorefrontL10n.text("storefront_clear_search"))
                }
            }
            .padding(.leading, PPSpace.md)
            .padding(.trailing, searchText.isEmpty ? PPSpace.md : 0)
            .frame(minHeight: 49)
            .modifier(PPSellerSearchSurface(palette: shop, focused: searchFocused))
            if searchFocused && !dynamicTypeSize.isAccessibilitySize {
                Button(action: clearSearch) {
                    Text(PPProviderStorefrontL10n.text("Cancel"))
                        .font(.custom("Beiruti-Medium", size: 15, relativeTo: .subheadline))
                        .foregroundStyle(Color.ppTextPrimary)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private func catalogContent(width: CGFloat) -> some View {
        switch store.itemsPhase {
        case .loading:
            VStack(spacing: PPSpace.md) {
                ProgressView().tint(Color.ppTextSecondary)
                Text(PPProviderStorefrontL10n.text("storefront_loading"))
                    .font(.custom("Beiruti-Regular", size: 16, relativeTo: .body))
                    .foregroundStyle(Color.ppTextSecondary)
            }
            .frame(maxWidth: .infinity, minHeight: 160)
            .accessibilityElement(children: .combine)
        case .failed:
            PPSellerProfileItemsState(
                symbol: "wifi.exclamationmark",
                title: PPProviderStorefrontL10n.text("provider_storefront_error_message"),
                actionTitle: PPProviderStorefrontL10n.text("provider_retry"),
                action: store.retryItems
            )
        case .empty:
            PPSellerProfileItemsState(symbol: "shippingbox", title: store.emptyItemsText, actionTitle: nil, action: nil)
        case .loaded:
            let records = catalogProjection.records(in: store.catalog, query: query, locale: locale)
            if records.isEmpty {
                PPSellerProfileItemsState(
                    symbol: "magnifyingglass",
                    title: PPProviderStorefrontL10n.text("storefront_search_empty"),
                    actionTitle: PPProviderStorefrontL10n.text("storefront_clear_search"),
                    action: clearSearch
                )
            } else {
                if !query.isEmpty {
                    shopfrontMatches(records.count)
                }
                let columnCount = pinterestColumnCount(for: width)
                let spacing = PPMarketplaceContentGeometry.mosaicCellSpacing
                let contentWidth = max(1, min(width, 1080) - (PPSpace.base * 2))
                let columnWidth = max(
                    1,
                    floor((contentWidth - CGFloat(columnCount - 1) * spacing) / CGFloat(columnCount))
                )
                let thumbnailSize = marketplaceThumbnailSize(forCardWidth: columnWidth)
                PPSellerProfileProductGrid(
                    records: records,
                    revision: store.catalog.revision,
                    context: "\(store.catalogContextIdentity)|\(query)|\(dynamicTypeSize)|\(locale.identifier)",
                    columnCount: columnCount,
                    columnWidth: columnWidth,
                    thumbnailSize: thumbnailSize,
                    spacing: spacing,
                    accessibilitySize: dynamicTypeSize.isAccessibilitySize,
                    isRightToLeft: layoutDirection == .rightToLeft,
                    isSearching: !query.isEmpty,
                    legacyCartIdentity: store.legacyCartIdentity,
                    store: store,
                    delegate: delegate
                )
                .equatable()
                .id(store.catalogContextIdentity)
            }
        }
    }

    private func pinterestColumnCount(for width: CGFloat) -> Int {
        PPMarketplaceContentGeometry.mosaicColumnCount(
            availableWidth: width,
            horizontalSizeClass: horizontalSizeClass,
            isAccessibilitySize: dynamicTypeSize.isAccessibilitySize
        )
    }

    private func marketplaceThumbnailSize(forCardWidth cardWidth: CGFloat) -> CGSize {
        // Use the same bounded decode ladder as Marketplace Data View.
        let dimension = [CGFloat(256), 384, 512, 768, 1024]
            .first { $0 >= cardWidth * 1.2 } ?? 1024
        return CGSize(width: dimension, height: dimension)
    }

    private func number(_ value: Int) -> String { value.formatted(.number.locale(locale)) }
    private func isolated(_ value: String) -> String { "\u{2068}\(value)\u{2069}" }
}

private enum PPSellerShopfrontPanel: String, Identifiable {
    case about, ratings
    var id: String { rawValue }
}

private struct PPSellerShopfrontPalette {
    let dark: Bool

    var hero: Color { Color(hex: dark ? 0x382323 : 0xFFF0DF) }
    var title: Color { Color(hex: dark ? 0xFFF6F7 : 0x4A1F29) }
    var caption: Color { Color(hex: dark ? 0xE3D2D7 : 0x705048) }
    var star: Color { Color(hex: dark ? 0xFFD17C : 0xB76608) }
    var navigation: Color { Color.white.opacity(dark ? 0.09 : 0.85) }
    var shelf: Color { Color(hex: dark ? 0x191417 : 0xF8F8FA) }
    var secondary: Color { Color(hex: dark ? 0xD8C6CE : 0x66585F) }
    var field: Color { Color(hex: dark ? 0x30272C : 0xFFFFFF) }
    var border: Color { Color(hex: dark ? 0x4C3A43 : 0xE7DFE1) }
    var accent: Color { Color(hex: dark ? 0xFF8CA9 : 0xA72547) }
    var message: Color { Color(hex: 0xBC2349) }
}

private struct PPSellerSearchSurface: ViewModifier {
    let palette: PPSellerShopfrontPalette
    let focused: Bool
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        let stroke = contrast == .increased ? palette.secondary : palette.border
        content
            .background(palette.field, in: shape)
            .overlay {
                shape.strokeBorder(focused ? palette.accent : stroke, lineWidth: focused || contrast == .increased ? 2 : 1)
                    .allowsHitTesting(false)
            }
    }
}

private extension PPSellerProfileScreen {
    // MARK: - Featured seller

    private func shopFont(_ size: CGFloat, style: Font.TextStyle, weight: Font.Weight = .regular) -> Font {
        if layoutDirection == .leftToRight {
            return .system(style).weight(weight == .black ? .bold : weight)
        }
        let family = weight == .black ? "Beiruti-Black" : (weight == .bold ? "Beiruti-Bold" : "Beiruti-Regular")
        return .custom(family, size: size, relativeTo: style)
    }

    private func shopfrontIdentity(width: CGFloat) -> some View {
        let available = max(0, width - 2 * PPSpace.lg)
        let textMinimum: CGFloat = dynamicTypeSize > .large ? 214 : 166
        let illustrationWidth = min(240, available * 0.47, available - textMinimum)
        return VStack(spacing: PPSpace.sm) {
            HStack(alignment: .center, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    Button { shopfrontPanel = .about } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(isolated(store.sellerDisplayName))
                                .font(shopFont(35, style: .title, weight: .black))
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityAddTraits(.isHeader)
                            if store.sellerIsVerified {
                                Image(systemName: "checkmark.seal.fill")
                                    .font(.headline)
                                    .foregroundStyle(Color.ppSuccess)
                                    .accessibilityLabel(PPProviderStorefrontL10n.text("storefront_verified_provider"))
                            }
                        }
                        .frame(minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PPSellerProfileScaleButtonStyle())
                    .accessibilityHint(PPProviderStorefrontL10n.text("storefront_story_more"))
                    .accessibilityIdentifier("storefront.sellerName")
                    shopfrontScoreButton
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !dynamicTypeSize.isAccessibilitySize && illustrationWidth >= 100 {
                    Image("PPSellerShopfront")
                        .resizable()
                        .scaledToFit()
                        .frame(width: illustrationWidth)
                        .accessibilityHidden(true)
                        .allowsHitTesting(false)
                }
            }
            .multilineTextAlignment(.leading)
            .foregroundStyle(shop.title)

            // Measure the untransformed scroll-layout frame of the actions.
            // Keep the pinned contact shortcut hidden while the real action is visible.
            shopfrontActions(available: available)
                .background {
                    GeometryReader { geometry in
                        Color.clear.preference(
                            key: PPSellerIdentityScrolledKey.self,
                            value: !navigationFrame.isEmpty && geometry.frame(in: .global).midY <= navigationFrame.maxY
                        )
                    }
                }
        }
        .padding(.horizontal, PPSpace.lg)
        .padding(.top, 5)
        .padding(.bottom, PPSpace.lg)
        .frame(maxWidth: 1080)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("storefront.identity")
    }

    @ViewBuilder
    private func shopfrontActions(available: CGFloat) -> some View {
        if !store.shouldShowRateAction {
            shopfrontMessage
        } else if dynamicTypeSize >= .xxLarge || available < 300 {
            VStack(spacing: PPSpace.sm) {
                shopfrontMessage
                shopfrontRateAction
            }
        } else {
            HStack(spacing: PPSpace.md) {
                shopfrontMessage
                shopfrontRateAction
                    .frame(width: (available - PPSpace.md) / 2.24)
            }
        }
    }

    private var shopfrontMessage: some View {
        Button {
            if shopfrontPanel != nil {
                // UIKit owns the chat route. Let the native sheet finish dismissing first.
                afterPanelDismissal = onMessage
                shopfrontPanel = nil
            } else {
                onMessage()
            }
        } label: {
            HStack(spacing: PPSpace.sm) {
                Image(systemName: "ellipsis.bubble").accessibilityHidden(true)
                Text(PPProviderStorefrontL10n.text("storefront_message_action"))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(shopFont(17, style: .subheadline, weight: .bold))
            .foregroundStyle(Color.white)
            .multilineTextAlignment(.center)
            .padding(.horizontal, PPSpace.sm)
            .padding(.vertical, PPSpace.sm)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(shop.message, in: Capsule())
            .contentShape(Rectangle())
        }
        .buttonStyle(PPSellerProfileScaleButtonStyle())
        .disabled(store.seller == nil)
        .opacity(store.seller == nil ? 0.5 : 1)
        .accessibilityIdentifier("storefront.message")
    }

    private var shopfrontScoreButton: some View {
        Button { shopfrontPanel = .ratings } label: {
            HStack(spacing: 6) {
                shopfrontScore
                Image(systemName: "chevron.forward")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(shop.caption)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(PPSellerProfileScaleButtonStyle())
        .accessibilityIdentifier("storefront.ratingSummary")
    }

    private var shopfrontScore: some View {
        let rated = store.reviewCount > 0 && store.ratingValue > 0
        let average = isolated(store.ratingValue.formatted(.number.precision(.fractionLength(1)).locale(locale)))
        let summary = rated ? shopfrontCount(store.reviewCount, key: "storefront_shop_ratings")
            : PPProviderStorefrontL10n.text("storefront_shop_no_ratings")
        return HStack(spacing: 6) {
            Image(systemName: rated ? "star.fill" : "star")
                .font(.subheadline)
                .foregroundStyle(shop.star)
                .accessibilityHidden(true)
            if rated {
                Text(average)
                    .font(shopFont(17, style: .subheadline, weight: .bold))
                    .foregroundStyle(shop.title)
                    .monospacedDigit()
                    .fixedSize()
                Text(verbatim: "·").accessibilityHidden(true)
            }
            Text(summary)
        }
        .font(shopFont(16, style: .subheadline))
        .foregroundStyle(shop.caption)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(rated ? PPProviderStorefrontL10n.format("storefront_shop_score_format", average, summary) : summary)
    }

    // The product prompt and review count share the same Arabic number forms.
    private func shopfrontCount(_ count: Int, key: String) -> String {
        if count == 1 { return PPProviderStorefrontL10n.text(key + "_one") }
        if count == 2 { return PPProviderStorefrontL10n.text(key + "_two") }
        let suffix: String
        switch count % 100 {
        case 3...10: suffix = "_few"
        case 11...99: suffix = "_many"
        default: suffix = "_other"
        }
        return PPProviderStorefrontL10n.format(key + suffix, isolated(number(count)))
    }

    private var shopfrontRatingLocked: Bool {
        store.shouldShowRateAction && store.ratingEligibilityLoaded &&
            !store.canRateProvider && PPAccessoryViewerLegacyBridge.isSignedIn()
    }

    private func requestShopfrontRating() {
        searchFocused = false
        PPAccessoryViewerLegacyBridge.playSelectionFeedback()
        if shopfrontRatingLocked {
            shopfrontPanel = .ratings
        } else if shopfrontPanel != nil {
            afterPanelDismissal = onRate
            shopfrontPanel = nil
        } else {
            onRate()
        }
    }

    @ViewBuilder
    private func shopfrontDetails(_ panel: PPSellerShopfrontPanel) -> some View {
        let details = ScrollView {
            VStack(alignment: .leading, spacing: PPSpace.md) {
                if panel == .about {
                    portraitImage
                        .accessibilityHidden(true)
                    Text(isolated(store.sellerDisplayName))
                        .font(shopFont(30, style: .title, weight: .bold))
                        .accessibilityAddTraits(.isHeader)
                    if store.sellerIsVerified {
                        Label(PPProviderStorefrontL10n.text("storefront_verified_provider"), systemImage: "checkmark.seal.fill")
                            .foregroundStyle(Color.ppSuccess)
                    }
                    if store.sellerIsActive && store.isProviderStorefront {
                        Label(PPProviderStorefrontL10n.text("provider_company_status_active"), systemImage: "circle.fill")
                            .foregroundStyle(shop.caption)
                    }
                    let about = store.sellerAbout.trimmingCharacters(in: .whitespacesAndNewlines)
                    let intro = store.isPharmacyStorefront ? "storefront_intro_pharmacy" : "storefront_intro_marketplace"
                    Text(about.isEmpty ? PPProviderStorefrontL10n.text(intro) : isolated(about))
                        .foregroundStyle(shop.caption)
                    shopfrontScoreButton
                    shopfrontMessage
                } else {
                    Text(isolated(store.sellerDisplayName))
                        .font(shopFont(26, style: .title2, weight: .bold))
                    shopfrontScore
                    if shopfrontRatingLocked {
                        Label(store.rateActionTitle, systemImage: "lock.fill")
                            .font(shopFont(19, style: .headline, weight: .bold))
                            .padding(.top, PPSpace.sm)
                    }
                    Text(PPProviderStorefrontL10n.text("storefront_shop_purchase"))
                        .foregroundStyle(shop.caption)
                    if store.shouldShowRateAction && !shopfrontRatingLocked {
                        shopfrontRateAction
                    }
                }
            }
            .font(shopFont(18, style: .body))
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: 620, alignment: .leading)
            .padding(PPSpace.lg)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack {
                PPSheetBackButton { shopfrontPanel = nil }
                Text(PPProviderStorefrontL10n.text(panel == .about ? "storefront_story_more" : "storefront_shop_rating"))
                    .font(shopFont(20, style: .headline, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: PPSpace.sm)
            }
            .padding(.horizontal, PPSpace.lg)
            .padding(.top, PPSpace.md)
            .background(shop.hero)
        }
        .foregroundStyle(shop.title)
        .background(shop.hero.ignoresSafeArea())

        if #available(iOS 16.0, *) {
            details
                .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.medium, .large])
                .presentationDragIndicator(.visible)
        } else {
            details
        }
    }

    private var shopfrontRateAction: some View {
        Button(action: requestShopfrontRating) {
            HStack(spacing: 6) {
                if store.isCheckingRatingEligibility || store.isSubmittingProviderReview {
                    ProgressView().tint(shop.secondary)
                } else {
                    Image(systemName: store.rateActionSymbol)
                        .font(.footnote)
                        .accessibilityHidden(true)
                }
                Text(store.rateActionTitle)
                    .font(shopFont(16, style: .footnote, weight: .bold))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(shopfrontRatingLocked ? shop.caption : shop.accent)
            .multilineTextAlignment(.center)
            .padding(.horizontal, PPSpace.sm)
            .padding(.vertical, PPSpace.sm)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(shop.navigation.opacity(shop.dark ? 1 : 0.6), in: Capsule())
            .overlay(Capsule().strokeBorder(shop.caption.opacity(contrast == .increased ? 1 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(PPSellerProfileScaleButtonStyle())
        .disabled(store.rateActionDisabled)
        .accessibilityHint(PPProviderStorefrontL10n.text("storefront_rating_hint"))
        .accessibilityIdentifier("storefront.rate")
    }

    private var shopfrontProductTitle: some View {
        Text(store.isPharmacyStorefront ? store.itemsTitle : PPProviderStorefrontL10n.text("storefront_shop_products"))
            .font(shopFont(23, style: .title2, weight: .bold))
            .foregroundStyle(Color.ppTextPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            .layoutPriority(1)
    }

    private var shopfrontShelf: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            if !searchingShop {
                HStack(alignment: .firstTextBaseline, spacing: PPSpace.sm) {
                    shopfrontProductTitle
                    Spacer(minLength: 0)
                    if !store.catalog.records.isEmpty || store.itemsPhase == .empty {
                        let count = isolated(number(store.catalog.records.count))
                        Text(count)
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(shop.secondary)
                            .fixedSize()
                            .accessibilityLabel(PPProviderStorefrontL10n.format("storefront_product_count_format", count))
                            .accessibilityIdentifier("storefront.productCount")
                    }
                }
                .frame(minHeight: 40)
            }
            if !store.catalog.records.isEmpty { catalogSearch }
        }
        .padding(.horizontal, PPSpace.lg)
        .padding(.top, PPSpace.base)
        .frame(maxWidth: 1080, alignment: .leading)
        .frame(maxWidth: .infinity)
        .background {
            if !searchingShop {
                PPUniversalTopRoundedShape(radius: 32)
                    .fill(shop.shelf)
                    .background(shop.hero)
            }
        }
    }

    private var searchLabel: String {
        return shopfrontCount(store.catalog.records.count, key: "storefront_shop_search")
    }

    private var searchPrompt: String {
        dynamicTypeSize.isAccessibilitySize ? PPProviderStorefrontL10n.text("SearchHere") : searchLabel
    }

    private func shopfrontMatches(_ count: Int) -> some View {
        let matches: String
        switch count {
        case 1: matches = PPProviderStorefrontL10n.text("marketplace_preview_count_one")
        case 2: matches = PPProviderStorefrontL10n.text("marketplace_preview_count_two")
        default:
            let few = (3...10).contains(count % 100)
            matches = PPProviderStorefrontL10n.format(few ? "marketplace_preview_count_few" : "marketplace_preview_count_many", count)
        }
        return HStack(spacing: PPSpace.sm) {
            Text(matches)
                .font(shopFont(16, style: .subheadline))
                .foregroundStyle(shop.secondary)
                .accessibilityIdentifier("storefront.searchResults")
            Spacer(minLength: 0)
            Button(action: clearSearch) {
                Text(PPProviderStorefrontL10n.text("ShowAll"))
                    .font(shopFont(17, style: .subheadline, weight: .bold))
                    .foregroundStyle(shop.accent)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PPSellerProfileScaleButtonStyle())
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, PPSpace.xs)
    }
}

private struct PPSellerIdentityScrolledKey: PreferenceKey {
    static var defaultValue: Bool? = nil
    static func reduce(value: inout Bool?, nextValue: () -> Bool?) {
        if let next = nextValue() { value = next }
    }
}

private struct PPSellerNavigationFrameKey: PreferenceKey {
    static var defaultValue: CGRect = .zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        let next = nextValue()
        if !next.isEmpty { value = next }
    }
}

private struct PPSellerProfileCartButton: View {
    @ObservedObject var cartState: PPSellerCartState
    let onTap: () -> Void

    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        Button(action: onTap) {
            Image(systemName: "cart")
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
                .overlay(alignment: .topTrailing) {
                    if cartState.count > 0 {
                        Text("\u{2066}\(cartState.count > 99 ? PPProviderStorefrontL10n.text("storefront_cart_overflow") : number(cartState.count))\u{2069}")
                            .font(.custom("Beiruti-Bold", size: 11, relativeTo: .caption2))
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 4)
                            .frame(minWidth: 18, minHeight: 18)
                            .background(Color.ppPrimary, in: Capsule())
                            .offset(x: layoutDirection == .rightToLeft ? -2 : 2, y: 0)
                    }
                }
        }
        .buttonStyle(PPSellerProfileScaleButtonStyle())
        .accessibilityLabel(PPProviderStorefrontL10n.text("Cart"))
        .accessibilityValue(PPProviderStorefrontL10n.format("storefront_cart_count_format", isolated(number(cartState.count))))
        .accessibilityHint(PPProviderStorefrontL10n.text("a11y_btn_cart_hint"))
        .accessibilityIdentifier("storefront.cart")
    }

    private func number(_ value: Int) -> String {
        value.formatted(.number.locale(Locale(identifier: Language.currentLanguageCode() ?? "ar")))
    }

    private func isolated(_ value: String) -> String {
        "\u{2068}\(value)\u{2069}"
    }
}

private struct PPSellerKeyboardDismissal: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 16.0, *) {
            content.scrollDismissesKeyboard(.interactively)
        } else {
            content
        }
    }
}

private struct PPSellerProfileScaleButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .opacity(configuration.isPressed ? 0.76 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.86), value: configuration.isPressed)
    }
}

/// Avoid filtering the full catalog again for hero, inset or cart updates.
private final class PPSellerProfileCatalogProjection {
    private var revision: UUID?
    private var context = ""
    private var cached: [PPSellerProfileCatalogRecord] = []

    func records(in snapshot: PPSellerProfileCatalogSnapshot, query: String, locale: Locale) -> [PPSellerProfileCatalogRecord] {
        let key = "\(locale.identifier)|\(query)"
        if revision == snapshot.revision, context == key { return cached }
        revision = snapshot.revision
        context = key
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        cached = words.isEmpty ? snapshot.records : snapshot.records.filter { record in
            words.allSatisfy { record.item.name.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive], locale: locale) != nil }
        }
        return cached
    }
}

private struct PPSellerProfilePinterestItem: Identifiable {
    let record: PPSellerProfileCatalogRecord
    let sourceIndex: Int
    var id: String { record.id }
}

/// Cached masonry, invalidated only by a catalog or geometry change.
private final class PPSellerProfilePinterestPartition {
    private var geometryKey = ""
    private var revision: UUID?
    private var recordIDs: [String] = []
    private var assignments: [String: Int] = [:]
    private var cachedColumns: [[PPSellerProfilePinterestItem]] = []

    func columns(
        records: [PPSellerProfileCatalogRecord],
        revision: UUID,
        count: Int,
        width: CGFloat,
        context: String,
        height: (PPSellerProfileCatalogRecord) -> CGFloat
    ) -> [[PPSellerProfilePinterestItem]] {
        let key = "\(count)|\(width)|\(context)"
        if geometryKey == key, self.revision == revision { return cachedColumns }
        let incomingIDs = records.map(\.id)
        let extendsCurrentRecords = incomingIDs.count >= recordIDs.count &&
            incomingIDs.prefix(recordIDs.count).elementsEqual(recordIDs)
        if geometryKey != key || !extendsCurrentRecords {
            assignments.removeAll(keepingCapacity: true)
        }
        geometryKey = key
        self.revision = revision
        recordIDs = incomingIDs
        let columnCount = max(1, count)
        var columns = Array(repeating: [PPSellerProfilePinterestItem](), count: columnCount)
        var heights = Array(repeating: CGFloat.zero, count: columnCount)
        for (sourceIndex, record) in records.enumerated() {
            let estimate = height(record)
            let safeHeight = estimate.isFinite && estimate > 0 ? estimate : width + 160
            let column = assignments[record.id] ?? (heights.indices.min {
                heights[$0] == heights[$1] ? $0 < $1 : heights[$0] < heights[$1]
            } ?? 0)
            assignments[record.id] = column
            columns[column].append(PPSellerProfilePinterestItem(record: record, sourceIndex: sourceIndex))
            heights[column] += safeHeight + PPMarketplaceContentGeometry.mosaicLineSpacing
        }
        cachedColumns = columns
        return columns
    }
}

/// Like Data View, lazy cards receive a prepared record and a stable ordinal.
/// Equatable isolation prevents the hero and pinned controls from rebinding the grid.
private struct PPSellerProfileProductGrid: View, Equatable {
    let records: [PPSellerProfileCatalogRecord]
    let revision: UUID
    let context: String
    let columnCount: Int
    let columnWidth: CGFloat
    let thumbnailSize: CGSize
    let spacing: CGFloat
    let accessibilitySize: Bool
    let isRightToLeft: Bool
    let isSearching: Bool
    let legacyCartIdentity: Int
    let store: PPSellerProfileStore
    let delegate: PPUniversalCellDelegate?

    @State private var partition = PPSellerProfilePinterestPartition()
    @State private var revealLedger = PPMarketplaceCellRevealLedger()

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.revision == rhs.revision &&
        lhs.context == rhs.context &&
        lhs.columnCount == rhs.columnCount &&
        lhs.columnWidth == rhs.columnWidth &&
        lhs.thumbnailSize == rhs.thumbnailSize &&
        lhs.spacing == rhs.spacing &&
        lhs.accessibilitySize == rhs.accessibilitySize &&
        lhs.isRightToLeft == rhs.isRightToLeft &&
        lhs.isSearching == rhs.isSearching &&
        lhs.legacyCartIdentity == rhs.legacyCartIdentity &&
        lhs.store === rhs.store &&
        (lhs.delegate as AnyObject?) === (rhs.delegate as AnyObject?)
    }

    var body: some View {
        let columns = partition.columns(
            records: records,
            revision: revision,
            count: columnCount,
            width: columnWidth,
            context: context,
            height: height
        )
        HStack(alignment: .top, spacing: spacing) {
            ForEach(columns.indices, id: \.self) { column in
                LazyVStack(spacing: PPMarketplaceContentGeometry.mosaicLineSpacing) {
                    ForEach(columns[column]) { entry in
                        card(entry.record)
                            .ppMarketplaceCellEntrance(
                                recordID: entry.id,
                                ordinal: entry.sourceIndex,
                                columnCount: columnCount,
                                waveID: 0,
                                intent: isSearching ? .refinement : .initial,
                                isRightToLeft: isRightToLeft,
                                initialLeadIn: 0,
                                ledger: revealLedger
                            )
                            .accessibilitySortPriority(-Double(entry.sourceIndex))
                            .onAppear {
                                store.prefetchStorefrontImages(
                                    after: entry.sourceIndex,
                                    recordID: entry.id,
                                    in: records,
                                    catalogRevision: revision,
                                    targetSize: thumbnailSize
                                )
                            }
                    }
                }
                .frame(width: columnWidth, alignment: .top)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private func card(_ record: PPSellerProfileCatalogRecord) -> some View {
        if #available(iOS 16.0, *) {
            PPSellerProfileUniversalProductCard(
                viewModel: record.viewModel,
                delegate: delegate,
                thumbnailSize: thumbnailSize
            )
        } else {
            PPSellerProfileCompatibilityProductCard(
                accessory: record.item,
                onTap: { delegate?.ppUniversalCell_tapCard?(record.viewModel) },
                onAdd: { delegate?.ppUniversalCell_changeQuantity?(record.viewModel, quantity: 1) }
            )
            .id(legacyCartIdentity)
        }
    }

    private func height(_ record: PPSellerProfileCatalogRecord) -> CGFloat {
        let ratio = record.viewModel.preferredAspectRatio
        let safeRatio = ratio.isFinite && ratio > 0 ? min(max(ratio, 0.84), 1.20) : 0.90
        let charsPerLine = max(10, Int(columnWidth / (accessibilitySize ? 12 : 8)))
        let titleLines = max(1, (record.item.name.count + charsPerLine - 1) / charsPerLine)
        let lines = accessibilitySize ? titleLines : min(2, titleLines)
        return columnWidth * safeRatio + (accessibilitySize ? 280 : 132)
            + CGFloat(lines) * (accessibilitySize ? 32 : 22)
    }
}

private struct PPSellerProfileItemsState: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControlEnabled
    @State private var appeared = false
    let symbol: String
    let title: String
    let actionTitle: String?
    let action: (() -> Void)?

    var body: some View {
        VStack(spacing: PPSpace.md) {
            Image(systemName: symbol)
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(Color.ppTextSecondary)
                .accessibilityHidden(true)
            Text(title)
                .font(.custom("Beiruti-Regular", size: 17, relativeTo: .body))
                .foregroundStyle(Color.ppTextSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(.custom("Beiruti-Medium", size: 16, relativeTo: .headline))
                    .foregroundStyle(Color.ppPrimary)
                    .frame(minWidth: 44, minHeight: 44)
                    .buttonStyle(PPSellerProfileScaleButtonStyle())
            }
        }
        .padding(PPSpace.xl)
        .frame(maxWidth: .infinity, minHeight: 170)
        .accessibilityElement(children: .contain)
        .opacity(reduceMotion || voiceOverEnabled || switchControlEnabled || appeared ? 1 : 0)
        .onAppear {
            guard !appeared else { return }
            withAnimation(reduceMotion || voiceOverEnabled || switchControlEnabled ? nil : .easeOut(duration: 0.18)) {
                appeared = true
            }
        }
    }
}

@available(iOS 16.0, *)
private struct PPSellerProfileUniversalProductCard: View {
    private let viewModel: PPUniversalCellViewModel
    private let context: PPCellContext
    private let delegate: PPUniversalCellDelegate?
    private let thumbnailSize: CGSize

    init(viewModel: PPUniversalCellViewModel, delegate: PPUniversalCellDelegate?, thumbnailSize: CGSize) {
        context = viewModel.modelContext
        self.viewModel = viewModel
        self.delegate = delegate
        self.thumbnailSize = thumbnailSize
    }

    var body: some View {
        PPUniversalCardView(
            viewModel: viewModel,
            delegate: delegate,
            context: context,
            layoutMode: .cellLayoutModePinterest,
            discountMode: .badge,
            imageLoader: nil,
            hideTopBadge: false,
            showsSubtitle: true,
            forceShowsOwnerMenuButton: false,
            dataViewPresentation: true,
            isHomePresentation: false,
            borderMode: .pordersForHomeView,
            palette: .purePets,
            onTap: nil,
            onQuantityChange: nil
        )
        .environment(\.marketplaceThumbnailSize, thumbnailSize)
        .frame(maxWidth: .infinity)
        .accessibilityIdentifier("sellerStorefrontProduct_\(viewModel.modelID ?? "")")
    }
}

private struct PPSellerProfileCompatibilityProductCard: View {
    let accessory: PetAccessory
    let onTap: () -> Void
    let onAdd: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            AppRemoteImage(
                urlString: accessory.imageURLsArray.first,
                contentMode: .fill,
                showsRetryAction: false,
                placeholder: {
                    PPPeekabooMedia(kind: .photo)
                },
                failurePlaceholder: {
                    Color.clear
                }
            )
            .aspectRatio(0.90, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .clipped()
            .background(Color.ppSecondarySurface)
            .clipShape(RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
            Text(accessory.name)
                .font(.custom("Beiruti-Bold", size: 15, relativeTo: .headline))
                .foregroundStyle(Color.ppTextPrimary)
                .lineLimit(2)
            Text(PPAccessoryViewerLegacyBridge.formattedPrice(for: accessory))
                .font(.custom("Beiruti-Bold", size: 14, relativeTo: .subheadline))
                .foregroundStyle(Color.ppPrimary)
            HStack(spacing: PPSpace.sm) {
                Button(PPProviderStorefrontL10n.text("view_details"), action: onTap)
                Button(action: onAdd) {
                    Image(systemName: "plus")
                        .frame(minWidth: 44, minHeight: 44)
                }
            }
            .buttonStyle(.bordered)
            .tint(Color.ppPrimary)
        }
        .padding(PPSpace.sm)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous))
    }
}

private struct PPSellerProfileRatingSheet: View {
    @ObservedObject var store: PPSellerProfileStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var ratingDescriptor: String {
        switch store.selectedRating {
        case 1: return PPProviderStorefrontL10n.text("rating_score_1_desc")
        case 2: return PPProviderStorefrontL10n.text("rating_score_2_desc")
        case 3: return PPProviderStorefrontL10n.text("rating_score_3_desc")
        case 4: return PPProviderStorefrontL10n.text("rating_score_4_desc")
        case 5: return PPProviderStorefrontL10n.text("rating_score_5_desc")
        default: return PPProviderStorefrontL10n.text("provider_rating_sheet_subtitle")
        }
    }

    var body: some View {
        if #available(iOS 16.0, *) {
            ratingForm
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        } else {
            ratingForm
        }
    }

    private var ratingForm: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(store.sellerDisplayName)
                    .font(.custom("Beiruti-Medium", size: 15, relativeTo: .subheadline))
                    .foregroundStyle(Color.ppTextSecondary)
                Text(PPProviderStorefrontL10n.text("provider_atlas_review_title"))
                    .font(.custom("Beiruti-Bold", size: 30, relativeTo: .largeTitle))
                    .accessibilityAddTraits(.isHeader)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 12) {
                    Text(ratingDescriptor)
                        .font(.custom("Beiruti-Bold", size: 19, relativeTo: .headline))
                        .foregroundStyle(Color.ppTextPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6),
                                            count: dynamicTypeSize.isAccessibilitySize ? 2 : 5), spacing: 8) {
                        ForEach(1...5, id: \.self) { value in
                            let selected = value <= store.selectedRating
                            Button {
                                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
                                    store.selectedRating = value
                                }
                            } label: {
                                VStack(spacing: 4) {
                                    Image(systemName: selected ? "star.fill" : "star")
                                        .font(.system(size: 22, weight: .semibold))
                                        .foregroundStyle(selected ? Color.ppPrimary : Color.ppTextSecondary)
                                    Text(value.formatted())
                                        .font(.custom("Beiruti-Bold", size: 15, relativeTo: .caption))
                                        .foregroundStyle(Color.ppTextPrimary)
                                }
                                .frame(maxWidth: .infinity, minHeight: 60)
                                .modifier(PPStorefrontControlSurface(emphasized: selected))
                            }
                            .buttonStyle(.plain)
                            .disabled(store.isSubmittingProviderReview)
                            .accessibilityLabel(PPProviderStorefrontL10n.format("provider_rating_star_accessibility_format", value))
                            .accessibilityAddTraits(store.selectedRating == value ? .isSelected : [])
                        }
                    }
                }
                .padding(15)
                .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(Color.ppSurfaceBorder, lineWidth: 1)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text(PPProviderStorefrontL10n.text("provider_atlas_review_comment"))
                        .font(.custom("Beiruti-Bold", size: 17, relativeTo: .headline))
                    TextEditor(text: $store.reviewComment)
                        .font(.custom("Beiruti-Regular", size: 16, relativeTo: .body))
                        .frame(minHeight: 132)
                        .padding(8)
                        .modifier(PPStorefrontControlSurface())
                        .disabled(store.isSubmittingProviderReview)
                        .accessibilityLabel(PPProviderStorefrontL10n.text("provider_atlas_review_comment"))
                }
            }
            .padding(PPSpace.base)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack {
                PPSheetBackButton { dismiss() }
                    .accessibilityLabel(PPProviderStorefrontL10n.text("cancel"))
                Text(PPProviderStorefrontL10n.text("provider_rating_action"))
                    .font(.custom("Beiruti-Bold", size: 19, relativeTo: .headline))
                Spacer()
            }
            .padding(.horizontal, PPSpace.base)
            .padding(.vertical, PPSpace.sm)
            .background(Color.ppBackground)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button { store.submitRating() } label: {
                Group {
                    if store.isSubmittingProviderReview {
                        ProgressView().tint(Color.white)
                    } else {
                        Text(PPProviderStorefrontL10n.text("provider_rating_submit"))
                            .font(.custom("Beiruti-Bold", size: 17, relativeTo: .headline))
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 52)
                .foregroundStyle(Color.white)
                .background(Color.ppPrimary, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(store.selectedRating == 0 || store.isSubmittingProviderReview)
            .opacity(store.selectedRating == 0 || store.isSubmittingProviderReview ? 0.5 : 1)
            .padding(PPSpace.base)
            .background(Color.ppBackground)
        }
        .foregroundStyle(Color.ppTextPrimary)
        .background(Color.ppBackground.ignoresSafeArea())
    }
}

@MainActor
private final class PPSellerProfileCardDelegate: NSObject, PPUniversalCellDelegate {
    weak var owner: PPSellerProfileViewController?

    init(owner: PPSellerProfileViewController) {
        self.owner = owner
        super.init()
    }

    func ppUniversalCell_tapCard(_ model: PPUniversalCellViewModel) {
        owner?.ppUniversalCell_tapCard(model)
    }

    func ppUniversalCell_changeQuantity(_ model: PPUniversalCellViewModel, quantity: Int) {
        owner?.ppUniversalCell_changeQuantity(model, quantity: quantity)
    }

    @objc(PPUniversalCell_commitQuantity:quantity:completion:)
    func ppCommitQuantity(_ model: PPUniversalCellViewModel, quantity: Int, completion: @escaping PPUniversalCartCompletion) {
        guard let owner else { completion(false, true); return }
        owner.ppCommitQuantity(model, quantity: quantity, completion: completion)
    }
}

@MainActor
@objc(SellerProfileVC)
public class PPSellerProfileViewController: UIViewController, PPUniversalCellDelegate, PPCartBarInsetUpdating {
    @objc public var seller: UserModel? {
        didSet { configureStoreIfNeeded() }
    }

    @objc public var sellerItems: NSArray = [] {
        didSet { configureStoreIfNeeded() }
    }

    @objc public var providerCategoryIdentifier: String? {
        didSet { configureStoreIfNeeded() }
    }

    @objc public weak var delegate: PPSellerProfileDelegate?
    @objc public weak var parentVC: UIViewController?

    private let store = PPSellerProfileStore()
    private lazy var cardDelegate = PPSellerProfileCardDelegate(owner: self)
    private var hostingController: UIHostingController<AnyView>?
    private var inheritedNavigationBarHidden: Bool?
    private var inheritedInteractivePopGestureEnabled: Bool?
    private var cartObserver: NSObjectProtocol?

    public init() {
        super.init(nibName: nil, bundle: nil)
        hidesBottomBarWhenPushed = true
    }

    public override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
        hidesBottomBarWhenPushed = true
    }

    @available(*, unavailable)
    required public init?(coder: NSCoder) {
        fatalError("SellerProfileVC is code-only.")
    }

    deinit {
        if let cartObserver {
            NotificationCenter.default.removeObserver(cartObserver)
        }
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .ppBackground
        store.presenter = self
        configureStoreIfNeeded()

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

        cartObserver = NotificationCenter.default.addObserver(
            forName: Notification.Name("CartUpdated"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.store.cartDidChange()
                self?.pp_updateBottomNavigationInsetsIfNeeded()
            }
        }
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if let navigationController {
            inheritedNavigationBarHidden = navigationController.isNavigationBarHidden
            navigationController.setNavigationBarHidden(true, animated: animated)
        }
        if let gesture = navigationController?.interactivePopGestureRecognizer {
            inheritedInteractivePopGestureEnabled = gesture.isEnabled
            gesture.isEnabled = true
        }
        hostingController?.rootView = rootView()
        store.screenWillAppear()
        pp_updateBottomNavigationInsetsIfNeeded()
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
            navigationController.setNavigationBarHidden(
                inheritedNavigationBarHidden,
                animated: animated
            )
            self.inheritedNavigationBarHidden = nil
        }
    }

    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        pp_updateBottomNavigationInsetsIfNeeded()
    }

    public override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        pp_updateBottomNavigationInsetsIfNeeded()
    }

    @objc(pp_preferredBottomSurfaceKind)
    public func pp_preferredBottomSurfaceKind() -> Int {
        3
    }

    @objc(pp_isFloatingCartEligible)
    public func pp_isFloatingCartEligible() -> Bool {
        true
    }

    @objc(pp_openCart)
    public func pp_openCart() {
        PPAccessoryViewerLegacyBridge.openCart(from: self)
    }

    @objc(pp_updateBottomNavigationInsetsIfNeeded)
    public func pp_updateBottomNavigationInsetsIfNeeded() {
        store.updateBottomClearance(floatingCartClearance())
    }

    @objc(updateCollectionContentInset)
    public func updateCollectionContentInset() {
        pp_updateBottomNavigationInsetsIfNeeded()
    }

    public func ppUniversalCell_tapCard(_ universalModel: PPUniversalCellViewModel) {
        guard let accessory = universalModel.modelObject as? PetAccessory else { return }
        if let delegate {
            delegate.sellerProfileDidSelectItem?(accessory)
        } else {
            PPAccessoryViewerLegacyBridge.openAccessory(accessory, from: self)
        }
        PPAccessoryViewerLegacyBridge.playSelectionFeedback()
    }

    @objc(PPUniversalCell_commitQuantity:quantity:completion:)
    public func ppCommitQuantity(
        _ model: PPUniversalCellViewModel,
        quantity: Int,
        completion: @escaping PPUniversalCartCompletion
    ) {
        guard let accessory = model.modelObject as? PetAccessory else { completion(false, true); return }
        store.checkChange(accessory, quantity: quantity) { [weak self] allowed in
            guard let self, allowed, let current = model.modelObject as? PetAccessory, current === accessory else {
                completion(false, true)
                return
            }
            PPAccessoryViewerLegacyBridge.commitCartQuantity(
                quantity, for: model, from: self, completion: completion
            )
        }
    }

    public func ppUniversalCell_changeQuantity(
        _ universalModel: PPUniversalCellViewModel,
        quantity: Int
    ) {
        guard let accessory = universalModel.modelObject as? PetAccessory else { return }
        store.checkChange(accessory, quantity: quantity) { [weak self] allowed in
            guard let self, allowed, let current = universalModel.modelObject as? PetAccessory, current === accessory else { return }
            self.commitQuantity(quantity, for: accessory)
        }
    }

    private func commitQuantity(_ quantity: Int, for accessory: PetAccessory) {
        let existingQuantity = PPAccessoryViewerLegacyBridge.cartQuantity(for: accessory)
        if quantity == 0 || existingQuantity > 0 {
            PPAccessoryViewerLegacyBridge.updateCartQuantity(
                quantity,
                for: accessory
            ) { _, _, _ in
                NotificationCenter.default.post(
                    name: Notification.Name("CartUpdated"),
                    object: nil
                )
            }
            return
        }

        PPAccessoryViewerLegacyBridge.addToCart(
            accessory,
            quantity: max(quantity, 1),
            from: self
        ) { _, _, _, _ in
            NotificationCenter.default.post(
                name: Notification.Name("CartUpdated"),
                object: nil
            )
        }
    }

    private func configureStoreIfNeeded() {
        guard isViewLoaded else { return }
        store.configure(
            seller: seller,
            seededItems: sellerItems.compactMap { $0 as? PetAccessory },
            categoryIdentifier: providerCategoryIdentifier
        )
        hostingController?.rootView = rootView()
    }

    private func rootView() -> AnyView {
        let languageCode = Language.currentLanguageCode() ?? "ar"
        return AnyView(
            PPSellerProfileScreen(
                store: store,
                onBack: { [weak self] in self?.goBack() },
                onCart: { [weak self] in self?.pp_openCart() },
                onMessage: { [weak self] in self?.openMessage() },
                onRate: { [weak self] in self?.store.requestRating() },
                delegate: cardDelegate
            )
            .environment(\.locale, Locale(identifier: languageCode))
            .environment(
                \.layoutDirection,
                languageCode == "ar" ? .rightToLeft : .leftToRight
            )
        )
    }

    private func goBack() {
        if let navigationController, navigationController.viewControllers.first !== self {
            navigationController.popViewController(animated: true)
        } else if presentingViewController != nil {
            dismiss(animated: true)
        }
        PPAccessoryViewerLegacyBridge.playSelectionFeedback()
    }

    private func openMessage() {
        guard let seller else { return }
        if let delegate {
            delegate.sellerProfileDidTapContact?(seller)
        } else {
            PPProviderStorefrontDataBridge.openChat(
                seller: seller,
                from: parentVC ?? self
            )
        }
        PPAccessoryViewerLegacyBridge.playSelectionFeedback()
    }

    private func floatingCartClearance() -> CGFloat {
        guard let tabBarController,
              !view.bounds.isEmpty else {
            return 0
        }

        // The SwiftUI cart is independent of the Nova/Command Deck anchor.
        // Its clearance is already measured above the bottom safe-area guide.
        if let root = tabBarController as? PPRootTabBarController {
            return root.pp_currentBottomNavigationContentClearance()
        }

        var bottomNavigationView: UIView?
        let anchorSelector = NSSelectorFromString("pp_novaAmbientBottomNavigationAnchorView")
        if tabBarController.responds(to: anchorSelector) {
            bottomNavigationView = tabBarController.perform(anchorSelector)?
                .takeUnretainedValue() as? UIView
        }
        if bottomNavigationView == nil,
           !tabBarController.tabBar.isHidden,
           tabBarController.tabBar.alpha > 0.01 {
            bottomNavigationView = tabBarController.tabBar
        }
        guard let bottomNavigationView,
              !bottomNavigationView.isHidden,
              bottomNavigationView.alpha > 0.01,
              let superview = bottomNavigationView.superview else {
            return 0
        }

        let frame = superview.convert(bottomNavigationView.frame, to: view)
        guard !frame.isEmpty else { return 0 }
        let safeBottom = view.bounds.maxY - view.safeAreaInsets.bottom
        return ceil(max(0, safeBottom - frame.minY) + PPSpace.md)
    }
}

@MainActor
@objc(ProviderStorefrontProductsVC)
public final class PPProviderStorefrontProductsViewController: PPSellerProfileViewController {
    @objc(initWithSeller:items:categoryIdentifier:)
    public init(
        seller: UserModel?,
        items: NSArray,
        categoryIdentifier: String?
    ) {
        super.init()
        self.seller = seller
        sellerItems = items
        providerCategoryIdentifier = categoryIdentifier
    }

    public override init() {
        super.init()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("ProviderStorefrontProductsVC is code-only.")
    }
}
