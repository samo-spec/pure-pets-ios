//
//  PPMyAdsNextGenView.swift
//  Pure Pets
//
//  Owner listings, adoption offers and management actions.
//

import FirebaseAuth
import SwiftUI
import UIKit

/// Bind the server command to the revision on screen. Reading a newer
/// revision after the confirmation would authorize changes the owner never saw.
enum PPConfirmedAdoptionAction: String {
    case pause, resume, archive
    case complete = "complete_adoption"
    case close = "close_applications"
    case reopen = "reopen_applications"

    func submit(for pet: AdoptPetModel, account: String, completion: @escaping (Bool) -> Void) {
        let id = pet.documentID
        let version = pet.version
        guard !id.isEmpty, version > 0, !account.isEmpty, account == pet.ownerID else {
            completion(false)
            return
        }
        Task { @MainActor in
            guard PPCommunityService.customerUID == account else {
                completion(false)
                return
            }
            do {
                _ = try await PPCommunityService.shared.transition(
                    "transitionAdoptionListing",
                    payload: ["listingId": id, "expectedVersion": version, "action": rawValue],
                    prefix: "adoption-transition"
                )
                completion(PPCommunityService.customerUID == account)
            } catch {
                completion(false)
            }
        }
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - Typography
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

public enum PPMyAdsFont {
    public static func bold(size: CGFloat, relativeTo textStyle: Font.TextStyle = .body) -> Font {
        .custom("Beiruti-Bold", size: size, relativeTo: textStyle)
    }
    public static func medium(size: CGFloat, relativeTo textStyle: Font.TextStyle = .body) -> Font {
        .custom("Beiruti-Medium", size: size, relativeTo: textStyle)
    }
    public static func regular(size: CGFloat, relativeTo textStyle: Font.TextStyle = .body) -> Font {
        .custom("Beiruti-Regular", size: size, relativeTo: textStyle)
    }
    public static func black(size: CGFloat, relativeTo textStyle: Font.TextStyle = .body) -> Font {
        .custom("Beiruti-Black", size: size, relativeTo: textStyle)
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - 1.1 LOCALIZATION HELPER
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

@inline(__always)
private func loc(_ key: String, alter: String? = nil) -> String {
    Language.get(key, alter: alter ?? key) ?? (alter ?? key)
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - 2. UNIFIED MODEL & ENUMS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

public enum PPMyAdsItemStatus: Int, CaseIterable {
    case active = 0
    case underReview = 1
    case sold = 2
    case adopted = 3
    case hidden = 4
    case archived, expired, rejected, needsChanges, applicationsClosed, matchInProgress, unavailable

    var titleKey: String {
        switch self {
        case .active: return "myads_status_active"
        case .underReview: return "myads_status_pending"
        case .sold: return "myads_status_sold"
        case .adopted: return "myads_status_adopted"
        case .hidden: return "myads_status_hidden"
        case .archived: return "community_status_archived"
        case .expired: return "myads_status_expired"
        case .rejected: return "community_status_rejected"
        case .needsChanges: return "community_status_needs_changes"
        case .applicationsClosed: return "community_status_applications_closed"
        case .matchInProgress: return "community_status_match_in_progress"
        case .unavailable: return "myads_status_unavailable"
        }
    }

    var badgeColor: Color {
        switch self {
        case .active: return .ppSuccess
        case .underReview: return .ppWarning
        case .sold, .adopted: return .ppTextSecondary
        case .hidden, .archived, .expired, .unavailable: return .ppTextSecondary
        case .rejected, .needsChanges: return .ppWarning
        case .applicationsClosed, .matchInProgress: return .ppInfo
        }
    }
}

public enum PPMyAdsFilterTab: Int, CaseIterable {
    case all = 0
    case active = 1
    case adoption = 2
    case archive = 3

    var titleKey: String {
        switch self {
        case .all: return "myads_pill_all"
        case .active: return "myads_filter_active"
        case .adoption: return "myads_filter_adoption"
        case .archive: return "myads_filter_inactive"
        }
    }
}

public struct PPMyAdsUnifiedItem: Identifiable {
    public let id: String
    public let isAdoption: Bool
    public let rawAd: PetAd?
    public let rawAdopt: AdoptPetModel?
    public let title: String
    public let priceText: String
    public let rawPrice: Double
    public let categoryName: String
    public let locationName: String
    public let imageURL: URL?
    public var status: PPMyAdsItemStatus
    public var viewsCount: Int
    public var chatsCount: Int
    public var favoritesCount: Int
    public let daysActiveText: String
    public var isBoosted: Bool
    public var isPublic: Bool

    var canEdit: Bool {
        if isAdoption {
            return [.active, .underReview, .hidden, .needsChanges, .rejected, .applicationsClosed].contains(status)
        }
        return rawAd?.isBlocked == false && [.active, .hidden, .underReview, .rejected].contains(status)
    }

    var canShare: Bool {
        isPublic && (status == .active || (isAdoption && status == .applicationsClosed))
    }

    var canFeature: Bool {
        !isAdoption && status == .active && isPublic && !isBoosted
    }

    var canToggleVisibility: Bool {
        if isAdoption { return (status == .active && isPublic) || (status == .hidden && !isPublic) }
        guard let ad = rawAd else { return false }
        return ad.status == .active && ad.isApproved && !ad.isSold && !ad.isBlocked &&
            (ad.visibility == .public || ad.visibility == .hidden)
    }

    var canComplete: Bool {
        isAdoption ? status == .matchInProgress : (status == .active || (status == .hidden && canToggleVisibility))
    }

    var canToggleApplications: Bool {
        isAdoption && (status == .active || status == .applicationsClosed)
    }

    var canArchiveOrDelete: Bool {
        if isAdoption {
            return [.active, .hidden, .underReview, .needsChanges, .rejected, .applicationsClosed].contains(status)
        }
        return rawAd != nil && status != .unavailable
    }
}

private enum PPMyAdsMutation: String, CaseIterable {
    case visibility, complete, applications, feature, remove

    func isAllowed(for item: PPMyAdsUnifiedItem) -> Bool {
        switch self {
        case .visibility: return item.canToggleVisibility
        case .complete: return item.canComplete
        case .applications: return item.canToggleApplications
        case .feature: return item.canFeature
        case .remove: return item.canArchiveOrDelete
        }
    }

    func title(for item: PPMyAdsUnifiedItem) -> String {
        switch self {
        case .visibility: return loc(item.isPublic ? "myads_card_action_hide" : "myads_card_action_show")
        case .complete: return loc(item.isAdoption ? "myads_card_action_mark_adopted" : "myads_card_action_mark_sold")
        case .applications: return loc(item.status == .applicationsClosed ? "myads_reopen_applications" : "myads_close_applications")
        case .feature: return loc("myads_orion_boost")
        case .remove: return loc(item.isAdoption ? "myads_archive_listing" : "myads_card_action_delete")
        }
    }

    func message(for item: PPMyAdsUnifiedItem) -> String {
        switch self {
        case .visibility: return loc(item.isPublic ? "myads_confirm_hide" : "myads_confirm_show")
        case .complete: return loc(item.isAdoption ? "myads_confirm_adopted" : "myads_confirm_sold")
        case .applications: return loc(item.status == .applicationsClosed ? "myads_confirm_reopen" : "myads_confirm_close")
        case .feature: return loc("myads_confirm_feature")
        case .remove: return loc(item.isAdoption ? "myads_confirm_archive" : "myads_delete_confirm_msg")
        }
    }

    func symbol(for item: PPMyAdsUnifiedItem) -> String {
        switch self {
        case .visibility: return item.isPublic ? "eye.slash" : "eye"
        case .complete: return "checkmark.seal"
        case .applications: return item.status == .applicationsClosed ? "tray.and.arrow.down" : "lock"
        case .feature: return "sparkles"
        case .remove: return item.isAdoption ? "archivebox" : "trash"
        }
    }
}

private enum PPMyAdsRouteAction {
    case createAd, createAdoption
    case details(PPMyAdsUnifiedItem), edit(PPMyAdsUnifiedItem), share(PPMyAdsUnifiedItem)
    case mutate(PPMyAdsUnifiedItem, PPMyAdsMutation)
}

/// SwiftUI must receive the route and account in the same state change.
private struct PPMyAdsPresentation: Identifiable {
    let route: PPMyAdsWorkflowRoute
    let account: UUID
    var id: String { account.uuidString + "-" + route.id }
}

private enum PPMyAdsWorkflowRoute: Identifiable {
    case create, confirm(PPMyAdsUnifiedItem, PPMyAdsMutation)
    var id: String {
        switch self {
        case .create: return "create"
        case .confirm(let item, let action): return "confirm-" + item.id + "-" + action.rawValue
        }
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - 3. OBSERVABLE STORE
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

public final class PPMyAdsStore: ObservableObject {
    @Published public var items: [PPMyAdsUnifiedItem] = []
    @Published public var selectedFilter: PPMyAdsFilterTab = .all
    @Published public var isLoading: Bool = true
    @Published public var isRefreshing: Bool = false
    @Published public var errorMessage: String? = nil
    @Published public var toastMessage: String? = nil
    @Published var actionError: String?
    @Published private(set) var busyItemID: String?
    private var loadInFlight = false
    private var reloadAfterCurrent = false
    private var loadGeneration = UUID()
    private var loadedUserID = ""
    private var loadedSession: FirebaseAuth.User?
    @Published private(set) var accountGeneration = UUID()
    private var authHandle: AuthStateDidChangeListenerHandle?
    private var userObservers: [NSObjectProtocol] = []
    private var freshClassifieds = false
    private var freshAdoptions = false

    // The Firebase session can be ready before UserManager has hydrated the local profile.
    private static var activeUserID: String {
        guard UserManager.shared().isUserLoggedIn() else { return "" }
        return Auth.auth().currentUser?.uid ?? ""
    }

    private func observeAccount() {
        guard authHandle == nil else { return }
        authHandle = Auth.auth().addStateDidChangeListener { [weak self] _, _ in
            self?.checkAccount()
        }
        for name in ["PPUserManagerDidSignOutNotification", "PPUserManagerDidSyncCurrentUserNotification"] {
            let observer = NotificationCenter.default.addObserver(
                forName: Notification.Name(name), object: nil, queue: .main
            ) { [weak self] _ in self?.checkAccount() }
            userObservers.append(observer)
        }
    }

    deinit {
        if let authHandle { Auth.auth().removeStateDidChangeListener(authHandle) }
        for observer in userObservers { NotificationCenter.default.removeObserver(observer) }
    }

    private func accountChanged(to uid: String) -> Bool {
        loadedUserID != uid || (!uid.isEmpty && loadedSession !== Auth.auth().currentUser)
    }

    private func checkAccount() {
        guard accountChanged(to: Self.activeUserID) else { return }
        loadData(silent: true)
    }

    fileprivate var isCurrentAccount: Bool {
        !loadedUserID.isEmpty && !accountChanged(to: Self.activeUserID)
    }

    fileprivate func canUseListing(_ item: PPMyAdsUnifiedItem) -> Bool {
        guard !isRefreshing, !isLoading, busyItemID == nil, isCurrentAccount else { return false }
        if !item.isAdoption {
            return freshClassifieds && item.rawAd?.ownerID == loadedUserID
        }
        return freshAdoptions && PPCommunityService.customerUID == loadedUserID &&
            item.rawAdopt?.ownerID == loadedUserID
    }
    private var loadCompletions: [() -> Void] = []
    @Published public var isArabic: Bool = true

    // Executive Metrics
    @Published public var totalValuation: Double = 0.0
    @Published public var totalActiveCount: Int = 0
    @Published public var totalReviewCount: Int = 0
    @Published public var totalSoldAdoptedCount: Int = 0
    @Published public var totalFeaturedCount: Int = 0
    @Published public var totalViews: Int = 0
    @Published public var totalChats: Int = 0
    @Published public var totalFavorites: Int = 0

    public init() {
        self.isArabic = Language.isRTL()
    }

    public var filteredItems: [PPMyAdsUnifiedItem] {
        switch selectedFilter {
        case .all:
            return items
        case .active:
            return items.filter { $0.status == .active }
        case .adoption:
            return items.filter { $0.isAdoption }
        case .archive:
            return items.filter { $0.status != .active }
        }
    }

    public func loadData(silent: Bool = false, completion: (() -> Void)? = nil) {
        loadData(silent: silent, completion: completion, afterMutation: false)
    }

    private func loadData(silent: Bool, completion: (() -> Void)?, afterMutation: Bool) {
        observeAccount()
        let currentUserID = Self.activeUserID
        if accountChanged(to: currentUserID) {
            loadedUserID = currentUserID
            loadedSession = currentUserID.isEmpty ? nil : Auth.auth().currentUser
            accountGeneration = UUID()
            selectedFilter = .all
            freshClassifieds = false
            freshAdoptions = false
            loadGeneration = UUID()
            loadInFlight = false
            reloadAfterCurrent = false
            busyItemID = nil
            toastMessage = nil
            actionError = nil
            items = []
            calculateMetrics()
            // Release pull-to-refresh waiters from the old session before starting another load.
            completeLoad()
        }
        if busyItemID != nil && !afterMutation {
            completion?()
            return
        }
        if let completion { loadCompletions.append(completion) }
        guard !currentUserID.isEmpty else {
            isLoading = false
            isRefreshing = false
            errorMessage = loc("myads_sign_in_required")
            completeLoad()
            return
        }
        guard !loadInFlight else {
            if !silent { reloadAfterCurrent = true }
            return
        }
        loadInFlight = true
        let generation = UUID()
        loadGeneration = generation
        isLoading = !silent || items.isEmpty
        isRefreshing = silent
        errorMessage = nil

        let group = DispatchGroup()
        var fetchedAds: [PetAd] = []
        var fetchedAdoptions: [AdoptPetModel] = []
        var adError: NSError? = nil
        var adoptError: NSError? = nil

        group.enter()
        PetAdManager.fetchOwnedAds(userID: currentUserID) { ads, error in
            fetchedAds = ads ?? []
            adError = error as NSError?
            group.leave()
        }

        group.enter()
        AdoptPetManager.shared().fetchPets(forUserID: currentUserID) { pets, error in
            fetchedAdoptions = pets ?? []
            adoptError = error as NSError?
            group.leave()
        }

        group.notify(queue: .main) { [weak self] in
            guard let self = self, self.loadGeneration == generation else { return }
            guard self.isCurrentAccount else {
                self.checkAccount()
                return
            }
            defer {
                self.isLoading = false
                self.isRefreshing = false
                self.loadInFlight = false
                if self.reloadAfterCurrent {
                    self.reloadAfterCurrent = false
                    self.loadData(silent: true, completion: nil, afterMutation: afterMutation)
                } else {
                    self.completeLoad()
                }
            }
            self.freshClassifieds = adError == nil
            self.freshAdoptions = adoptError == nil
            self.errorMessage = adError != nil || adoptError != nil ? loc("myads_load_failed") : nil

            // Preserve last known successful source independently on partial failure.
            var unified = self.items.filter { $0.isAdoption ? adoptError != nil : adError != nil }

            // 1. Process Classified Ads
            for ad in fetchedAds {
                let id = ad.adID.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !id.isEmpty, adError == nil, ad.ownerID == currentUserID else { continue }
                let itemStatus: PPMyAdsItemStatus
                if ad.isBlocked || ad.isDeleted || (ad.visibility != .public && ad.visibility != .hidden) {
                    itemStatus = .unavailable
                } else if ad.isSold || ad.status == .sold {
                    itemStatus = .sold
                } else if ad.status == .archived {
                    itemStatus = .archived
                } else if ad.status == .expired {
                    itemStatus = .expired
                } else if ad.status == .rejected {
                    itemStatus = .rejected
                } else if ad.status == .draft || !ad.isApproved {
                    itemStatus = .underReview
                } else if ad.status == .active {
                    itemStatus = ad.visibility == .hidden ? .hidden : .active
                } else {
                    itemStatus = .unavailable
                }

                let priceVal = ad.price?.doubleValue ?? 0.0
                let priceFormatted = ad.formattedPrice
                let imageString = ad.imageURLs?.first ?? ""
                let imageURL = URL(string: imageString)
                let isBoosted = (ad.priorityScore?.intValue ?? 0) > 0

                let daysText = self.createdText(ad.createdAt ?? ad.postedDate)

                let item = PPMyAdsUnifiedItem(
                    id: "classified:" + id,
                    isAdoption: false,
                    rawAd: ad,
                    rawAdopt: nil,
                    title: ad.adTitle ?? "",
                    priceText: priceFormatted,
                    rawPrice: priceVal,
                    categoryName: ad.locationName ?? "",
                    locationName: ad.locationName ?? "",
                    imageURL: imageURL,
                    status: itemStatus,
                    viewsCount: ad.viewsCount?.intValue ?? 0,
                    chatsCount: ad.sharesCount?.intValue ?? 0,
                    favoritesCount: ad.favoritesCount?.intValue ?? 0,
                    daysActiveText: daysText,
                    isBoosted: isBoosted,
                    isPublic: ad.visibility == .public
                )
                unified.append(item)
            }

            // 2. Process Adoption Listings
            for pet in fetchedAdoptions {
                let id = pet.documentID.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !id.isEmpty, adoptError == nil, pet.ownerID == currentUserID else { continue }
                let itemStatus: PPMyAdsItemStatus
                switch pet.status.lowercased() {
                case "published": itemStatus = .active
                case "paused": itemStatus = .hidden
                case "pending_review", "pending", "review": itemStatus = .underReview
                case "needs_changes": itemStatus = .needsChanges
                case "rejected": itemStatus = .rejected
                case "applications_closed": itemStatus = .applicationsClosed
                case "match_in_progress": itemStatus = .matchInProgress
                case "adopted": itemStatus = .adopted
                case "archived": itemStatus = .archived
                default: itemStatus = .unavailable
                }

                let imageString = pet.imageURLs.first ?? ""
                let imageURL = URL(string: imageString)

                let daysText = self.createdText(pet.createdAt)

                let item = PPMyAdsUnifiedItem(
                    id: "adoption:" + id,
                    isAdoption: true,
                    rawAd: nil,
                    rawAdopt: pet,
                    title: pet.name,
                    priceText: loc("myads_free_adoption", alter: "تبني مجاني"),
                    rawPrice: 0.0,
                    categoryName: pet.mKindName.isEmpty ? loc("Pets", alter: "حيوانات أليفة") : pet.mKindName,
                    locationName: pet.locationDisplayName.isEmpty ? pet.mCityName : pet.locationDisplayName,
                    imageURL: imageURL,
                    status: itemStatus,
                    viewsCount: 0,
                    chatsCount: 0,
                    favoritesCount: 0,
                    daysActiveText: daysText,
                    isBoosted: false,
                    isPublic: pet.visibility == 0
                )
                unified.append(item)
            }

            var seen = Set<String>()
            self.items = unified.filter { seen.insert($0.id).inserted }
            self.calculateMetrics()
        }
    }

    private func completeLoad() {
        let callbacks = loadCompletions
        loadCompletions.removeAll()
        callbacks.forEach { $0() }
    }

    private func createdText(_ date: Date?) -> String {
        guard let date else { return "" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: isArabic ? "ar" : "en")
        formatter.dateStyle = .medium
        return String(format: loc("myads_created_format"), formatter.string(from: date))
    }

    private func calculateMetrics() {
        var valuation: Double = 0.0
        var activeC = 0
        var reviewC = 0
        var soldC = 0
        var featuredC = 0
        var views = 0
        var chats = 0
        var favs = 0

        for item in items {
            views += item.viewsCount
            chats += item.chatsCount
            favs += item.favoritesCount

            switch item.status {
            case .active:
                activeC += 1
                valuation += item.rawPrice
            case .sold, .adopted:
                soldC += 1
            default:
                reviewC += 1
            }

            if item.isBoosted {
                featuredC += 1
            }
        }

        self.totalValuation = valuation
        self.totalActiveCount = activeC
        self.totalReviewCount = reviewC
        self.totalSoldAdoptedCount = soldC
        self.totalFeaturedCount = featuredC
        self.totalViews = views
        self.totalChats = chats
        self.totalFavorites = favs
    }

    // MARK: - Actions

    fileprivate func performMutation(_ action: PPMyAdsMutation, expected: PPMyAdsUnifiedItem) {
        guard canUseListing(expected),
              let item = items.first(where: { $0.id == expected.id }), canUseListing(item),
              item.status == expected.status, item.isPublic == expected.isPublic,
              item.isBoosted == expected.isBoosted,
              item.rawAdopt?.version == expected.rawAdopt?.version,
              action.isAllowed(for: item) else {
            actionError = loc("myads_action_refresh_required")
            return
        }
        let mutationAccount = accountGeneration
        busyItemID = item.id
        let finish: (Bool) -> Void = { [weak self] success in
            DispatchQueue.main.async {
                guard let self, self.accountGeneration == mutationAccount, self.busyItemID == item.id else { return }
                guard self.isCurrentAccount else {
                    self.checkAccount()
                    return
                }
                if success {
                    self.toastMessage = loc(action == .feature ? "myads_toast_boosted" :
                        (action == .remove ? (item.isAdoption ? "myads_toast_archived" : "myads_toast_deleted") : "myads_toast_status_updated"))
                } else {
                    self.actionError = loc("myads_action_failed")
                }
                self.loadData(silent: true, completion: { [weak self] in
                    guard let self, self.accountGeneration == mutationAccount else { return }
                    self.busyItemID = nil
                }, afterMutation: true)
            }
        }

        if let pet = item.rawAdopt, item.isAdoption {
            let transition: PPConfirmedAdoptionAction
            switch action {
            case .visibility: transition = item.isPublic ? .pause : .resume
            case .complete: transition = .complete
            case .applications: transition = item.status == .applicationsClosed ? .reopen : .close
            case .remove: transition = .archive
            case .feature: finish(false); return
            }
            transition.submit(for: pet, account: loadedUserID, completion: finish)
        } else if let ad = item.rawAd {
            let manager = PetAdManager.shared()
            let callback: (Error?) -> Void = { error in finish(error == nil) }
            switch action {
            case .visibility:
                manager.updatePetAdID(ad.adID, visibility: item.isPublic ? .hidden : .public, completion: callback)
            case .complete:
                manager.markOwnedAdSold(id: ad.adID, completion: callback)
            case .feature:
                manager.featureOwnedAd(id: ad.adID, completion: callback)
            case .remove:
                manager.delete(ad, completion: callback)
            case .applications:
                finish(false)
            }
        } else {
            finish(false)
        }
    }
}

// MARK: - Shared presentation

private struct PPMyAdsCardButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(!enabled ? 0.58 : configuration.isPressed ? 0.68 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

private struct PPMyAdsRule: View {
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.displayScale) private var scale

    var body: some View {
        Rectangle()
            .fill(contrast == .increased ? Color.ppTextSecondary : Color.ppSeparator)
            .frame(height: contrast == .increased ? 1 : 1 / max(1, scale))
            .accessibilityHidden(true)
    }
}

private extension PPMyAdsUnifiedItem {
    var displayName: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? loc("myads_untitled") : title
    }

    var correction: String? {
        guard isAdoption, status == .needsChanges,
              let value = rawAdopt?.listingCorrection else { return nil }
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    var kindAndLocation: String {
        let kind = loc(isAdoption ? "myads_type_adoption" : "myads_type_classified")
        let category = isAdoption && categoryName != locationName ? categoryName : ""
        return [kind, category, locationName].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

// MARK: - Owner overview

private struct PPMyAdsOverview: View {
    @ObservedObject var store: PPMyAdsStore
    @State private var expanded = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var valuation: String {
        let locale = Locale(identifier: store.isArabic ? "ar_QA" : "en_QA")
        let amount = store.totalValuation.formatted(.number.precision(.fractionLength(0...2)).locale(locale))
        return "\u{2068}\(amount) \(loc("Rials"))\u{2069}"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DisclosureGroup(isExpanded: $expanded) {
                VStack(alignment: .leading, spacing: PPSpace.md) {
                    metric("myads_overview_value", value: valuation)
                    metric("myads_metric_available", value: store.totalActiveCount.formatted())
                    metric("myads_metric_sold", value: store.totalSoldAdoptedCount.formatted())
                    metric("myads_overview_others", value: store.totalReviewCount.formatted())
                    metric("myads_metric_featured", value: store.totalFeaturedCount.formatted())
                }
                .padding(.vertical, PPSpace.md)
            } label: {
                HStack(spacing: PPSpace.sm) {
                    Text(loc("myads_worklist_overview"))
                        .foregroundStyle(Color.ppTextSecondary)
                    Text(store.items.count, format: .number)
                        .foregroundStyle(Color.ppTextPrimary)
                }
                .font(PPMyAdsFont.bold(size: 17, relativeTo: .subheadline))
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
            .tint(Color.ppTextSecondary)
            .accessibilityIdentifier("pp.myads.overview")
            .transaction { transaction in
                if reduceMotion { transaction.disablesAnimations = true }
            }
        }
        .padding(.horizontal, PPSpace.screenMargin)
    }

    @ViewBuilder private func metric(_ key: String, value: String) -> some View {
        let title = Text(loc(key))
            .font(PPMyAdsFont.medium(size: 16, relativeTo: .subheadline))
            .foregroundStyle(Color.ppTextSecondary)
            .fixedSize(horizontal: false, vertical: true)
        let amount = Text(verbatim: value)
            .font(PPMyAdsFont.bold(size: 17, relativeTo: .headline))
            .foregroundStyle(Color.ppTextPrimary)
            .fixedSize(horizontal: false, vertical: true)
        Group {
            if typeSize >= .xxLarge {
                VStack(alignment: .leading, spacing: PPSpace.xxs) {
                    title
                    amount
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: PPSpace.md) {
                    title
                    Spacer(minLength: 0)
                    amount.layoutPriority(1)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Pinned filters

struct PPMyAdsFilterPillBar: View {
    @ObservedObject var store: PPMyAdsStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if #available(iOS 16.0, *) {
                ViewThatFits(in: .horizontal) {
                    tabs
                    scrollingTabs
                }
            } else {
                scrollingTabs
            }
        }
        .background(Color.ppSurface)
        .overlay(alignment: .bottom) { PPMyAdsRule() }
    }

    private var tabs: some View {
        HStack(spacing: PPSpace.sm) {
            ForEach(PPMyAdsFilterTab.allCases, id: \.rawValue) { tab in
                if tab != .all { Spacer(minLength: 0) }
                filter(tab).id(tab.rawValue)
            }
        }
        .padding(.horizontal, PPSpace.screenMargin)
    }

    private var scrollingTabs: some View {
        ScrollViewReader { scroll in
            ScrollView(.horizontal, showsIndicators: false) { tabs }
                .onAppear { scroll.scrollTo(store.selectedFilter.rawValue, anchor: .center) }
                .onChange(of: store.selectedFilter) { tab in
                    scroll.scrollTo(tab.rawValue, anchor: .center)
                }
        }
    }

    private func filter(_ tab: PPMyAdsFilterTab) -> some View {
        let selected = tab == store.selectedFilter
        let title = loc(tab.titleKey)
        return Button {
            guard !selected else { return }
            store.selectedFilter = tab
        } label: {
            Text(title)
                .font(PPMyAdsFont.bold(size: 17, relativeTo: .headline))
                .foregroundStyle(selected ? Color.ppAccentText : Color.ppTextPrimary)
                .fixedSize()
                .padding(.vertical, PPSpace.sm)
                .frame(minWidth: 44, minHeight: 48)
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(Color.ppAccentText)
                        .frame(height: 3)
                        .opacity(selected ? 1 : 0)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: selected)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .accessibilityIdentifier(tab.accessibilityID)
    }
}

private extension PPMyAdsFilterTab {
    var accessibilityID: String {
        switch self {
        case .all: return "pp.myads.filter.all"
        case .active: return "pp.myads.filter.active"
        case .adoption: return "pp.myads.filter.adoption"
        case .archive: return "pp.myads.filter.archive"
        }
    }
}

// MARK: - Listing identity

private struct PPMyAdsIdentity: View {
    let item: PPMyAdsUnifiedItem
    var compact = false
    var expanded = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            if typeSize.isAccessibilitySize {
                thumbnail
                facts
            } else {
                HStack(alignment: .top, spacing: PPSpace.md) {
                    thumbnail
                    facts
                }
            }
            if let correction = item.correction {
                VStack(alignment: .leading, spacing: PPSpace.xxs) {
                    Text(loc("myads_worklist_edit_note"))
                        .font(PPMyAdsFont.bold(size: 15, relativeTo: .subheadline))
                    Text(verbatim: correction)
                        .font(PPMyAdsFont.regular(size: 16, relativeTo: .body))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(Color.ppTextPrimary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var statusInk: Color {
        // The success and warning fills are too bright for small text on white.
        guard contrast != .increased else { return .ppTextPrimary }
        guard scheme == .light else { return item.status.badgeColor }
        switch item.status {
        case .active: return Color(red: 0.03, green: 0.45, blue: 0.18)
        case .underReview, .rejected, .needsChanges: return Color(red: 0.60, green: 0.30, blue: 0.02)
        case .applicationsClosed, .matchInProgress: return .ppTextPrimary
        default: return .ppTextSecondary
        }
    }

    private var facts: some View {
        VStack(alignment: .leading, spacing: PPSpace.xs) {
            Text(verbatim: item.displayName)
                .font(PPMyAdsFont.bold(size: 21, relativeTo: .title3))
                .foregroundStyle(Color.ppTextPrimary)
            Text(verbatim: item.kindAndLocation)
                .font(PPMyAdsFont.medium(size: 16, relativeTo: .subheadline))
                .foregroundStyle(Color.ppTextSecondary)
            if !item.priceText.isEmpty && (!item.isAdoption || expanded || compact) {
                Text(verbatim: "\u{2068}\(item.priceText)\u{2069}")
                    .font(PPMyAdsFont.bold(size: 17, relativeTo: .body))
                    .foregroundStyle(Color.ppTextPrimary)
            }
            Text(loc(item.status.titleKey))
                .font(PPMyAdsFont.bold(size: 16, relativeTo: .subheadline))
                .foregroundStyle(statusInk)
            if !item.daysActiveText.isEmpty && (expanded || compact) {
                Text(verbatim: item.daysActiveText)
                    .font(PPMyAdsFont.regular(size: 15, relativeTo: .footnote))
                    .foregroundStyle(Color.ppTextSecondary)
            }
            if item.isBoosted {
                Text(loc("myads_worklist_featured"))
                    .font(PPMyAdsFont.bold(size: 15, relativeTo: .subheadline))
                    .foregroundStyle(Color.ppTextPrimary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var thumbnail: some View {
        let side: CGFloat = compact ? 72 : 96
        return Color.ppSecondarySurface
            .frame(width: side, height: side)
            .overlay {
                AppRemoteImage(url: item.imageURL, displaySize: CGSize(width: 112, height: 112),
                               contentMode: .fill, fadeDuration: 0, showsRetryAction: false) {
                    PPPeekabooMedia(kind: .photo)
                } failurePlaceholder: {
                    PPPeekabooMedia(kind: .photo, showsLoadingIndicator: false)
                }
                .id(item.imageURL)
                .environment(\.homeImageTransitionsDisabled, true)
            }
            .clipShape(RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct PPMyAdsCardView: View {
    let item: PPMyAdsUnifiedItem
    let isBusy: Bool
    let actionsLocked: Bool
    let onDetails: () -> Void
    let onEdit: () -> Void
    let onShare: () -> Void
    let expanded: Bool
    let onConfirm: (PPMyAdsMutation) -> Void
    let onManage: () -> Void
    let focus: AccessibilityFocusState<String?>.Binding

    @Environment(\.dynamicTypeSize) private var typeSize

    private var stacksMetrics: Bool {
        typeSize >= .xxLarge || max(item.viewsCount, item.chatsCount, item.favoritesCount) >= 10_000
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            listing
            engagement
            if expanded && !isBusy && !actionsLocked {
                management
            }
        }
        .padding(.vertical, PPSpace.base)
        .overlay(alignment: .bottom) { PPMyAdsRule() }
        .accessibilityElement(children: .contain)
    }

    private var details: some View {
        Button(action: onDetails) {
            PPMyAdsIdentity(item: item, expanded: expanded)
                .multilineTextAlignment(.leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(PPMyAdsCardButtonStyle())
        .disabled(isBusy || actionsLocked)
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text(loc("myads_worklist_details_hint")))
        .accessibilityIdentifier("pp.myads.details.\(item.id)")
    }

    private var listing: some View {
        Group {
            if typeSize >= .xxLarge || isBusy {
                VStack(alignment: .leading, spacing: PPSpace.xs) {
                    details
                    manage
                }
            } else {
                HStack(alignment: .center, spacing: PPSpace.sm) {
                    details
                    manage.layoutPriority(1)
                }
            }
        }
        .contextMenu {
            if !isBusy && !actionsLocked {
                Button(action: onDetails) { Label(loc("myads_card_action_details"), systemImage: "doc.text") }
                if item.canEdit {
                    Button(action: onEdit) { Label(loc("myads_card_action_edit"), systemImage: "pencil") }
                }
                if item.canShare {
                    Button(action: onShare) { Label(loc("myads_card_action_share"), systemImage: "square.and.arrow.up") }
                }
                if item.canFeature {
                    Button { onConfirm(.feature) } label: {
                        Label(loc("myads_orion_boost"), systemImage: "sparkles")
                    }
                }
            }
        }
    }

    @ViewBuilder private var manage: some View {
        if isBusy {
            ProgressView {
                Text(loc("myads_working"))
                    .font(PPMyAdsFont.medium(size: 15, relativeTo: .subheadline))
            }
            .frame(minHeight: 44)
        } else {
            Button(action: onManage) {
                Text(loc(expanded ? "Done" : "myads_manage_short"))
                    .font(PPMyAdsFont.bold(size: 18, relativeTo: .headline))
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(Color.ppAccentText)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PPMyAdsCardButtonStyle())
            .disabled(actionsLocked)
            .accessibilityLabel(Text(loc(expanded ? "Done" : "myads_manage_listing")))
            .accessibilityValue(Text(verbatim: item.displayName))
            .accessibilityIdentifier("pp.myads.manage.\(item.id)")
            .accessibilityFocused(focus, equals: item.id)
        }
    }

    private var management: some View {
        let actions = PPMyAdsMutation.allCases.filter { $0.isAllowed(for: item) }
        return VStack(alignment: .leading, spacing: 0) {
            if item.canEdit {
                option("pencil", title: loc("myads_card_action_edit")) { onEdit() }
                    .accessibilityIdentifier("pp.myads.sheet.edit")
            }
            if item.canShare {
                option("square.and.arrow.up", title: loc("myads_card_action_share")) { onShare() }
                    .accessibilityIdentifier("pp.myads.sheet.share")
            }
            ForEach(actions, id: \.rawValue) { action in
                option(action.symbol(for: item), title: action.title(for: item),
                       destructive: action == .remove && !item.isAdoption) {
                    onConfirm(action)
                }
                .accessibilityIdentifier("pp.myads.sheet.\(action.rawValue)")
            }
            if !item.canEdit && !item.canShare && actions.isEmpty {
                PPMyAdsRule()
                Text(loc("myads_no_management_actions"))
                    .padding(.top, PPSpace.md)
                    .font(PPMyAdsFont.medium(size: 17))
                    .foregroundStyle(Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func option(_ symbol: String, title: String, destructive: Bool = false,
                        perform: @escaping () -> Void) -> some View {
        Button(role: destructive ? .destructive : nil, action: perform) {
            HStack(alignment: .firstTextBaseline, spacing: PPSpace.base) {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .medium))
                    .frame(width: 24)
                    .accessibilityHidden(true)
                Text(title)
                    .font(PPMyAdsFont.medium(size: 18, relativeTo: .body))
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .foregroundStyle(destructive ? Color.ppAccentText : Color.ppTextPrimary)
            .padding(.horizontal, PPSpace.sm)
            .padding(.vertical, PPSpace.sm)
            .frame(maxWidth: .infinity, minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(PPMyAdsCardButtonStyle())
        .overlay(alignment: .top) { PPMyAdsRule() }
    }

    @ViewBuilder private var engagement: some View {
        if !item.isAdoption {
            if stacksMetrics {
                VStack(alignment: .leading, spacing: PPSpace.xs) { counts }
            } else {
                HStack(spacing: PPSpace.md) { counts }
            }
        }
    }

    @ViewBuilder private var counts: some View {
        count("eye", item.viewsCount, "myads_stat_views")
        count("heart", item.favoritesCount, "myads_stat_favorites")
        count("square.and.arrow.up", item.chatsCount, "myads_orion_shares")
    }

    private func count(_ symbol: String, _ number: Int, _ label: String) -> some View {
        HStack(spacing: PPSpace.xs) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
            Text(number, format: .number)
                .font(PPMyAdsFont.medium(size: 15, relativeTo: .subheadline))
                .monospacedDigit()
            if stacksMetrics {
                Text(loc(label))
                    .font(PPMyAdsFont.medium(size: 15, relativeTo: .subheadline))
            }
        }
        .foregroundStyle(Color.ppTextSecondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(loc(label)))
        .accessibilityValue(Text(number, format: .number))
    }
}

// MARK: - Publishing and confirmation

private struct PPMyAdsWorkflowSheet: View {
    let route: PPMyAdsWorkflowRoute
    let onClose: () -> Void
    let onFinish: (PPMyAdsRouteAction) -> Void

    private var heading: String {
        switch route {
        case .create: return loc("myads_publish_question")
        case .confirm(let item, let action): return action.title(for: item)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PPSpace.base) {
                HStack(alignment: .top, spacing: PPSpace.sm) {
                    Text(heading)
                        .font(PPMyAdsFont.black(size: 24, relativeTo: .title2))
                        .foregroundStyle(Color.ppTextPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .accessibilityAddTraits(.isHeader)
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(Color.ppTextSecondary)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PPMyAdsCardButtonStyle())
                    .accessibilityLabel(Text(loc("myads_cancel_btn")))
                    .accessibilityIdentifier("pp.myads.sheet.cancel")
                }

                switch route {
                case .create:
                    choices
                case .confirm(let item, let action):
                    context(item)
                    confirmation(item, action)
                }
            }
            .padding(.horizontal, PPSpace.screenMargin)
            .padding(.vertical, PPSpace.xl)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .background(Color.ppSurfaceElevated.ignoresSafeArea())
    }

    private var choices: some View {
        VStack(spacing: 0) {
            option("tag", title: loc("myads_action_add_classified"),
                   detail: loc("myads_create_classified_detail")) {
                onFinish(.createAd)
            }
            .accessibilityIdentifier("pp.myads.sheet.classified")
            PPMyAdsRule()
            option("heart", title: loc("myads_action_add_adoption"),
                   detail: loc("myads_create_adoption_detail")) {
                onFinish(.createAdoption)
            }
            .accessibilityIdentifier("pp.myads.sheet.adoption")
        }
    }

    private func context(_ item: PPMyAdsUnifiedItem) -> some View {
        VStack(alignment: .leading, spacing: PPSpace.base) {
            PPMyAdsIdentity(item: item, compact: true)
                .accessibilityElement(children: .combine)
            PPMyAdsRule()
        }
    }

    private func confirmation(_ item: PPMyAdsUnifiedItem, _ action: PPMyAdsMutation) -> some View {
        let destructive = action == .remove && !item.isAdoption
        return VStack(alignment: .leading, spacing: PPSpace.md) {
            Text(action.message(for: item))
                .font(PPMyAdsFont.regular(size: 18, relativeTo: .body))
                .foregroundStyle(Color.ppTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, PPSpace.sm)

            Button(role: destructive ? .destructive : nil) {
                onFinish(.mutate(item, action))
            } label: {
                Text(action.title(for: item))
                    .font(PPMyAdsFont.bold(size: 18, relativeTo: .headline))
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, PPSpace.base)
                    .padding(.vertical, PPSpace.sm)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(destructive ? Color.ppPrimaryDarker : Color.ppPrimary,
                                in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
            }
            .buttonStyle(PPMyAdsCardButtonStyle())
            .accessibilityIdentifier("pp.myads.sheet.confirm")

            Button(action: onClose) {
                Text(loc("myads_cancel_btn"))
                    .font(PPMyAdsFont.bold(size: 17, relativeTo: .headline))
                    .foregroundStyle(Color.ppTextPrimary)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PPMyAdsCardButtonStyle())
            .accessibilityIdentifier("pp.myads.sheet.back")
        }
    }

    private func option(_ symbol: String, title: String, detail: String,
                        perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            HStack(alignment: .firstTextBaseline, spacing: PPSpace.md) {
                Image(systemName: symbol)
                    .font(.system(size: 17, weight: .medium))
                    .frame(width: PPSpace.xl)
                    .foregroundStyle(Color.ppTextSecondary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: PPSpace.xs) {
                    Text(title)
                        .font(PPMyAdsFont.bold(size: 18, relativeTo: .headline))
                        .foregroundStyle(Color.ppTextPrimary)
                    Text(detail)
                        .font(PPMyAdsFont.regular(size: 16, relativeTo: .body))
                        .foregroundStyle(Color.ppTextSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.forward")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.ppTextSecondary)
                    .accessibilityHidden(true)
            }
            .multilineTextAlignment(.leading)
            .padding(.vertical, PPSpace.base)
            .frame(maxWidth: .infinity, minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(PPMyAdsCardButtonStyle())
    }
}

// MARK: - First use and recovery

private struct PPMyAdsEmptyStateView: View {
    let tab: PPMyAdsFilterTab
    let onCreate: () -> Void
    let onPostAdoption: () -> Void
    let onShowAll: () -> Void
    let focus: AccessibilityFocusState<String?>.Binding

    private var copy: (title: String, detail: String, action: String) {
        switch tab {
        case .all:
            return ("myads_no_listings_title", "myads_no_listings_body", "myads_btn_add_new")
        case .active:
            return ("myads_no_active_title", "myads_no_active_body", "myads_btn_add_new")
        case .adoption:
            return ("myads_no_adoption_title", "myads_no_adoption_body", "myads_action_add_adoption")
        case .archive:
            return ("myads_no_inactive_title", "myads_empty_archive_detail", "myads_show_all")
        }
    }

    var body: some View {
        VStack(spacing: PPSpace.sm) {
            if tab == .all {
                Image("homeHeroCat")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 144, height: 144)
                    .accessibilityHidden(true)
                    .padding(.bottom, PPSpace.md)
            }
            Text(loc(copy.title))
                .font(PPMyAdsFont.black(size: 25, relativeTo: .title2))
                .foregroundStyle(Color.ppTextPrimary)
                .accessibilityAddTraits(.isHeader)
            Text(loc(copy.detail))
                .font(PPMyAdsFont.regular(size: 18, relativeTo: .body))
                .foregroundStyle(Color.ppTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                switch tab {
                case .all, .active: onCreate()
                case .adoption: onPostAdoption()
                case .archive: onShowAll()
                }
            } label: {
                Text(loc(copy.action))
                    .font(PPMyAdsFont.bold(size: 18, relativeTo: .headline))
                    .foregroundStyle(tab == .all ? Color.white : Color.ppAccentText)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, PPSpace.lg)
                    .frame(minHeight: 48)
                    .background(tab == .all ? Color.ppPrimary : Color.clear,
                                in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
                    .contentShape(Rectangle())
            }
            .buttonStyle(PPMyAdsCardButtonStyle())
            .accessibilityIdentifier(tab == .all ? "pp.myads.create" : "pp.myads.empty.action")
            .accessibilityFocused(focus, equals: tab == .all ? "pp.myads.create" : "pp.myads.empty.action")
            .padding(.top, PPSpace.md)
        }
        .multilineTextAlignment(.center)
        .padding(.vertical, PPSpace.xxxxl)
        .frame(maxWidth: 340)
        .frame(maxWidth: .infinity)
    }
}

private struct PPMyAdsSkeletonView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: PPSpace.lg) {
            HStack(spacing: PPSpace.sm) {
                ProgressView()
                Text(loc("myads_worklist_loading"))
                    .font(PPMyAdsFont.medium(size: 17, relativeTo: .body))
                    .foregroundStyle(Color.ppTextSecondary)
            }
            ForEach(0..<3, id: \.self) { _ in
                HStack(alignment: .top, spacing: PPSpace.base) {
                    RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous)
                        .frame(width: 96, height: 96)
                    VStack(alignment: .leading, spacing: PPSpace.md) {
                        Rectangle().frame(width: 70, height: 12)
                        Rectangle().frame(height: 16)
                        Rectangle().frame(width: 86, height: 14)
                    }
                    .padding(.vertical, PPSpace.xs)
                }
                .foregroundStyle(Color.ppSeparator.opacity(0.56))
                .accessibilityHidden(true)
            }
        }
        .padding(.vertical, PPSpace.lg)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(loc("myads_worklist_loading")))
    }
}

// MARK: - My ads

public struct PPMyAdsNextGenView: View {
    @ObservedObject public var store: PPMyAdsStore
    private let loadsOnAppear: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var workflow: PPMyAdsPresentation?
    @State private var queuedAction: (account: UUID, action: PPMyAdsRouteAction)?
    @State private var returnTarget: String?
    @State private var expandedID: String?
    @AccessibilityFocusState private var focusedTarget: String?

    public var onDismiss: (() -> Void)?
    public var onOpenAdDetail: ((PetAd) -> Void)?
    public var onOpenAdoptDetail: ((AdoptPetModel) -> Void)?
    public var onEditAd: ((PetAd) -> Void)?
    public var onEditAdopt: ((AdoptPetModel) -> Void)?
    public var onCreateAd: (() -> Void)?
    public var onCreateAdopt: (() -> Void)?
    public var onShareItem: ((Any) -> Void)?

    public init(
        store: PPMyAdsStore? = nil,
        loadsOnAppear: Bool = true,
        onDismiss: (() -> Void)? = nil,
        onOpenAdDetail: ((PetAd) -> Void)? = nil,
        onOpenAdoptDetail: ((AdoptPetModel) -> Void)? = nil,
        onEditAd: ((PetAd) -> Void)? = nil,
        onEditAdopt: ((AdoptPetModel) -> Void)? = nil,
        onCreateAd: (() -> Void)? = nil,
        onCreateAdopt: (() -> Void)? = nil,
        onShareItem: ((Any) -> Void)? = nil
    ) {
        self.store = store ?? PPMyAdsStore()
        self.loadsOnAppear = loadsOnAppear
        self.onDismiss = onDismiss
        self.onOpenAdDetail = onOpenAdDetail
        self.onOpenAdoptDetail = onOpenAdoptDetail
        self.onEditAd = onEditAd
        self.onEditAdopt = onEditAdopt
        self.onCreateAd = onCreateAd
        self.onCreateAdopt = onCreateAdopt
        self.onShareItem = onShareItem
    }

    public var body: some View {
        VStack(spacing: 0) {
            headerBar
            ScrollViewReader { scroll in
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                        Color.clear.frame(height: 1).id("pp.myads.top").accessibilityHidden(true)
                        Section {
                            worklist
                            if !store.items.isEmpty && !store.isLoading && store.errorMessage == nil {
                                PPMyAdsOverview(store: store)
                            }
                        } header: {
                            PPMyAdsFilterPillBar(store: store)
                                .background(Color.ppSurface)
                                .zIndex(1)
                        }
                    }
                    .padding(.bottom, PPSpace.xxl)
                }
                .onChange(of: store.selectedFilter) { _ in
                    expandedID = nil
                    scroll.scrollTo("pp.myads.top", anchor: .top)
                }
                .onChange(of: store.isRefreshing) { refreshing in
                    if refreshing { expandedID = nil }
                }
                .onChange(of: expandedID) { id in
                    guard let id, !typeSize.isAccessibilitySize else { return }
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
                        scroll.scrollTo(id)
                    }
                }
                .refreshable {
                    await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                        store.loadData(silent: true) { continuation.resume() }
                    }
                }
            }
        }
        .frame(maxWidth: 760)
        .frame(maxWidth: .infinity)
        .background(Color.ppSurface.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let toast = store.toastMessage {
                feedback(toast)
                    .transition(reduceMotion ? .identity : .opacity)
            }
        }
        .environment(\.layoutDirection, store.isArabic ? .rightToLeft : .leftToRight)
        .sheet(item: $workflow, onDismiss: finishWorkflow) { presentation in
            if presentation.account == store.accountGeneration {
                workflowContent(presentation)
                    .environment(\.layoutDirection, store.isArabic ? .rightToLeft : .leftToRight)
            }
        }
        .onChange(of: store.accountGeneration) { _ in
            clearWorkflow()
        }
        .alert(isPresented: Binding(
            get: { store.actionError != nil },
            set: { if !$0 { store.actionError = nil } }
        )) {
            Alert(title: Text(loc("Error")),
                  message: Text(store.actionError ?? ""),
                  dismissButton: .default(Text(loc("myads_ok"))) { store.actionError = nil })
        }
        .onAppear { if loadsOnAppear { store.loadData(silent: true) } }
    }

    @ViewBuilder private var worklist: some View {
        let listings = store.filteredItems
        if let error = store.errorMessage {
            loadError(error)
                .padding(.horizontal, PPSpace.screenMargin)
        }
        if store.isLoading {
            PPMyAdsSkeletonView()
                .padding(.horizontal, PPSpace.screenMargin)
        } else if listings.isEmpty {
            if store.errorMessage == nil {
                PPMyAdsEmptyStateView(
                    tab: store.selectedFilter,
                    onCreate: {
                        startCreate(from: store.selectedFilter == .all ? "pp.myads.create" : "pp.myads.empty.action")
                    },
                    onPostAdoption: { perform(.createAdoption) },
                    onShowAll: { store.selectedFilter = .all },
                    focus: $focusedTarget
                )
                .disabled(store.busyItemID != nil)
                .padding(.horizontal, PPSpace.screenMargin)
            }
        } else {
            ForEach(listings) { item in
                PPMyAdsCardView(
                    item: item,
                    isBusy: store.busyItemID == item.id,
                    actionsLocked: !store.canUseListing(item),
                    onDetails: { perform(.details(item)) },
                    onEdit: { perform(.edit(item)) },
                    onShare: { perform(.share(item)) },
                    expanded: expandedID == item.id,
                    onConfirm: { action in
                        guard workflow == nil, queuedAction == nil,
                              store.canUseListing(item), action.isAllowed(for: item) else { return }
                        returnTarget = item.id
                        workflow = PPMyAdsPresentation(route: .confirm(item, action), account: store.accountGeneration)
                    },
                    onManage: {
                        guard workflow == nil, queuedAction == nil, store.canUseListing(item) else { return }
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
                            expandedID = expandedID == item.id ? nil : item.id
                        }
                    },
                    focus: $focusedTarget
                )
                .id(item.id)
                .padding(.horizontal, PPSpace.screenMargin)
            }
        }
    }

    private func feedback(_ message: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: PPSpace.sm) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(Color.ppSuccess)
                .accessibilityHidden(true)
            Text(verbatim: message)
                .font(PPMyAdsFont.medium(size: 16, relativeTo: .body))
                .foregroundStyle(Color.ppTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(PPSpace.base)
        .background(Color.ppSurfaceElevated, in: RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous))
        .padding(.horizontal, PPSpace.screenMargin)
        .padding(.vertical, PPSpace.sm)
        .accessibilityElement(children: .combine)
        .task(id: message) {
            UIAccessibility.post(notification: .announcement, argument: message)
            try? await Task.sleep(nanoseconds: UIAccessibility.isVoiceOverRunning ? 6_000_000_000 : 3_000_000_000)
            guard !Task.isCancelled, store.toastMessage == message else { return }
            store.toastMessage = nil
        }
    }

    private func clearWorkflow() {
        expandedID = nil
        queuedAction = nil
        returnTarget = nil
        focusedTarget = nil
        workflow = nil
    }

    private func startCreate(from source: String) {
        guard workflow == nil, queuedAction == nil, store.busyItemID == nil else { return }
        guard store.isCurrentAccount else {
            store.actionError = loc("myads_sign_in_required")
            return
        }
        returnTarget = source
        workflow = PPMyAdsPresentation(route: .create, account: store.accountGeneration)
    }

    @ViewBuilder private func workflowContent(_ presentation: PPMyAdsPresentation) -> some View {
        let content = PPMyAdsWorkflowSheet(route: presentation.route, onClose: {
            guard queuedAction == nil else { return }
            workflow = nil
        }, onFinish: { action in
            guard queuedAction == nil else { return }
            guard presentation.account == store.accountGeneration, store.isCurrentAccount else {
                clearWorkflow()
                return
            }
            queuedAction = (presentation.account, action)
            workflow = nil
        })
        if #available(iOS 16.0, *) {
            content
                .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.medium, .large])
                .presentationDragIndicator(.visible)
        } else {
            content
        }
    }

    private func finishWorkflow() {
        let intent = queuedAction
        queuedAction = nil
        let source = returnTarget
        returnTarget = nil
        guard store.isCurrentAccount else { return }
        if let intent {
            guard intent.account == store.accountGeneration else { return }
            perform(intent.action)
        } else {
            focusedTarget = source
        }
    }

    private func perform(_ action: PPMyAdsRouteAction) {
        switch action {
        case .createAd:
            onCreateAd?()
        case .createAdoption:
            onCreateAdopt?()
        case .details(let item):
            guard let current = store.items.first(where: { $0.id == item.id }), store.canUseListing(current) else {
                store.actionError = loc("myads_action_refresh_required"); return
            }
            if let ad = current.rawAd { onOpenAdDetail?(ad) }
            else if let pet = current.rawAdopt { onOpenAdoptDetail?(pet) }
        case .edit(let item):
            guard let current = store.items.first(where: { $0.id == item.id }), current.canEdit,
                  store.canUseListing(current) else {
                store.actionError = loc("myads_action_refresh_required"); return
            }
            if let ad = current.rawAd { onEditAd?(ad) }
            else if let pet = current.rawAdopt { onEditAdopt?(pet) }
        case .share(let item):
            guard let current = store.items.first(where: { $0.id == item.id }), current.canShare,
                  store.canUseListing(current) else {
                store.actionError = loc("myads_action_refresh_required"); return
            }
            if let ad = current.rawAd { onShareItem?(ad) }
            else if let pet = current.rawAdopt { onShareItem?(pet) }
        case .mutate(let item, let mutation):
            expandedID = nil
            store.performMutation(mutation, expected: item)
        }
    }

    private func loadError(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            Text(verbatim: message)
                .font(PPMyAdsFont.medium(size: 17, relativeTo: .body))
                .foregroundStyle(Color.ppTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                store.loadData(silent: true)
            } label: {
                Text(loc("myads_retry"))
                    .font(PPMyAdsFont.bold(size: 17, relativeTo: .headline))
                    .foregroundStyle(Color.ppAccentText)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PPMyAdsCardButtonStyle())
            .disabled(store.busyItemID != nil || store.isRefreshing)
            .accessibilityIdentifier("pp.myads.retry")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, PPSpace.base)
        .overlay(alignment: .bottom) { PPMyAdsRule() }
        .accessibilityElement(children: .contain)
    }

    private var headerBar: some View {
        HStack(spacing: PPSpace.sm) {
            Button { onDismiss?() } label: {
                Image(systemName: "chevron.backward")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color.ppTextPrimary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PPMyAdsCardButtonStyle())
            .accessibilityLabel(Text(loc("Back")))
            .accessibilityIdentifier("pp.myads.back")

            HStack(spacing: PPSpace.sm) {
                Text(loc("myads_worklist_title"))
                    .font(PPMyAdsFont.bold(size: 22, relativeTo: .title2))
                    .foregroundStyle(Color.ppTextPrimary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if store.isRefreshing && !store.isLoading && store.busyItemID == nil {
                    ProgressView()
                        .accessibilityLabel(Text(loc("myads_worklist_refreshing")))
                }
            }
            .frame(maxWidth: .infinity)

            if !store.items.isEmpty || store.selectedFilter != .all || store.errorMessage != nil {
                Button { startCreate(from: "pp.myads.create") } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(Color.ppAccentText)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PPMyAdsCardButtonStyle())
                .disabled(store.busyItemID != nil)
                .accessibilityLabel(Text(loc("myads_btn_add_new")))
                .accessibilityIdentifier("pp.myads.create")
                .accessibilityFocused($focusedTarget, equals: "pp.myads.create")
            } else {
                Color.clear.frame(width: 44, height: 44).accessibilityHidden(true)
            }
        }
        .padding(.horizontal, PPSpace.sm)
        .padding(.vertical, PPSpace.xs)
        .background(Color.ppSurface)
    }
}

// MARK: - Presentation and editor delegates

@objc(PPMyAdsNextGenHostingController)
public final class PPMyAdsNextGenHostingController: UIViewController, AddNewAdDelegate {
    private let store = PPMyAdsStore()
    private var hostingController: UIHostingController<PPMyAdsNextGenView>?
    private var previousBarHidden: Bool?

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .ppBackground

        let nextGenView = PPMyAdsNextGenView(
            store: self.store,
            loadsOnAppear: false, // The hosting controller refreshes on viewWillAppear.
            onDismiss: { [weak self] in
                if let nav = self?.navigationController, nav.viewControllers.count > 1 {
                    nav.popViewController(animated: true)
                } else {
                    self?.dismiss(animated: true)
                }
            },
            onOpenAdDetail: { [weak self] ad in
                guard let self = self else { return }
                PPOverlayCoordinator.pp_openDetail(for: ad, fromVC: self, routingNav: nil)
            },
            onOpenAdoptDetail: { [weak self] pet in
                guard let self = self, self.presentedViewController == nil else { return }
                let viewer = AdoptPetDetailsViewController(model: pet)
                self.present(viewer, animated: true)
            },
            onEditAd: { [weak self] ad in
                guard let self = self, self.presentedViewController == nil else { return }
                guard UserManager.shared().isUserLoggedIn() else {
                    self.store.actionError = loc("myads_sign_in_required")
                    return
                }
                let editor = AddNewAd()
                editor.mode = .edit
                editor.editingAd = ad
                editor.delegate = self
                let nav = UINavigationController(rootViewController: editor)
                nav.modalPresentationStyle = .fullScreen
                self.present(nav, animated: true)
            },
            onEditAdopt: { [weak self] pet in
                guard let self = self, self.presentedViewController == nil else { return }
                guard UserManager.shared().isUserLoggedIn() else {
                    self.store.actionError = loc("myads_sign_in_required")
                    return
                }
                let controller = AddAdoptPetHostingController(pet: pet, onDismiss: nil, onSuccess: { [weak self] in
                    guard let self, let form = self.presentedViewController as? AddAdoptPetHostingController else { return }
                    form.dismiss(animated: true) { [weak self] in self?.store.loadData(silent: false) }
                })
                self.present(controller, animated: true)
            },
            onCreateAd: { [weak self] in
                guard let self = self, self.presentedViewController == nil else { return }
                guard UserManager.shared().isUserLoggedIn() else {
                    self.store.actionError = loc("myads_sign_in_required")
                    return
                }
                let editor = AddNewAd()
                editor.mode = .create
                editor.delegate = self
                let nav = UINavigationController(rootViewController: editor)
                nav.modalPresentationStyle = .fullScreen
                self.present(nav, animated: true)
            },
            onCreateAdopt: { [weak self] in
                guard let self = self, self.presentedViewController == nil else { return }
                guard UserManager.shared().isUserLoggedIn() else {
                    self.store.actionError = loc("myads_sign_in_required")
                    return
                }
                let controller = AddAdoptPetHostingController(pet: nil, onDismiss: nil, onSuccess: { [weak self] in
                    guard let self, let form = self.presentedViewController as? AddAdoptPetHostingController else { return }
                    form.dismiss(animated: true) { [weak self] in self?.store.loadData(silent: false) }
                })
                self.present(controller, animated: true)
            },
            onShareItem: { [weak self] item in
                guard let self = self else { return }
                if !PPAdSharingHelper.shareMyListing(item, from: self) {
                    self.store.actionError = loc("myads_share_unavailable")
                }
            }
        )

        let host = UIHostingController(rootView: nextGenView)
        host.view.backgroundColor = UIColor.clear
        host.view.translatesAutoresizingMaskIntoConstraints = false
        addChild(host)
        view.addSubview(host.view)

        NSLayoutConstraint.activate([
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        host.didMove(toParent: self)
        self.hostingController = host
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        previousBarHidden = navigationController?.isNavigationBarHidden
        navigationController?.setNavigationBarHidden(true, animated: animated)
        store.loadData(silent: true)
    }

    public override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if let previousBarHidden {
            navigationController?.setNavigationBarHidden(previousBarHidden, animated: animated)
        }
    }

    @objc public func refreshState() {
        store.loadData(silent: true)
    }

    // MARK: - AddNewAdDelegate

    public func addNewAd(_ vc: AddNewAd, didCreate ad: PetAd) {
        store.loadData(silent: false)
    }

    public func addNewAd(_ vc: AddNewAd, didUpdate ad: PetAd) {
        store.loadData(silent: false)
    }
}
