//
//  PPMyAdsNextGenView.swift
//  Pure Pets
//
//  Category-Defining NextGen V10 Classifieds & Adoption Command Cockpit.
//  Created for PurePets Consumer iOS & iPadOS Architecture.
//

import SwiftUI
import UIKit

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - 1. STRICT TYPOGRAPHY MANDATE (100% BEIRUTI)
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
        case .sold: return Color(red: 0.48, green: 0.52, blue: 0.60)
        case .adopted: return Color(red: 0.56, green: 0.38, blue: 0.88)
        case .hidden, .archived, .expired, .unavailable: return .ppTextSecondary
        case .rejected, .needsChanges: return .ppWarning
        case .applicationsClosed, .matchInProgress: return .ppInfo
        }
    }

    var badgeBgColor: Color {
        badgeColor.opacity(0.14)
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
        case .active: return "myads_pill_active"
        case .adoption: return "myads_pill_adoption"
        case .archive: return "myads_pill_archive"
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

    var tint: Color {
        switch self {
        case .remove: return .ppError
        case .feature: return .ppWarning
        default: return .ppAccentText
        }
    }
}

private enum PPMyAdsRouteAction {
    case createAd, createAdoption
    case details(PPMyAdsUnifiedItem), edit(PPMyAdsUnifiedItem), share(PPMyAdsUnifiedItem)
    case mutate(PPMyAdsUnifiedItem, PPMyAdsMutation)
}

private enum PPMyAdsWorkflowRoute: Identifiable {
    case create, manage(PPMyAdsUnifiedItem), confirm(PPMyAdsUnifiedItem, PPMyAdsMutation)
    var id: String {
        switch self {
        case .create: return "create"
        case .manage(let item): return "manage-" + item.id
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
    private var freshAdoptions = false

    fileprivate func canUseListing(_ item: PPMyAdsUnifiedItem) -> Bool {
        guard !isRefreshing, !isLoading, busyItemID == nil else { return false }
        if !item.isAdoption { return errorMessage == nil }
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
        let currentUserID = (UserManager.shared().currentUser?.id ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if busyItemID != nil && !afterMutation && loadedUserID == currentUserID {
            completion?()
            return
        }
        if let completion { loadCompletions.append(completion) }
        if loadedUserID != currentUserID {
            loadedUserID = currentUserID
            freshAdoptions = false
            loadGeneration = UUID()
            loadInFlight = false
            reloadAfterCurrent = false
            busyItemID = nil
            toastMessage = nil
            actionError = nil
            items = []
            calculateMetrics()
        }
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
            guard (UserManager.shared().currentUser?.id ?? "").trimmingCharacters(in: .whitespacesAndNewlines) == currentUserID else {
                self.items = []
                self.calculateMetrics()
                self.errorMessage = loc("myads_sign_in_required")
                return
            }
            self.freshAdoptions = adoptError == nil
            self.errorMessage = adError != nil || adoptError != nil ? loc("myads_load_failed") : nil

            // Preserve last known successful source independently on partial failure.
            var unified = self.items.filter { $0.isAdoption ? adoptError != nil : adError != nil }

            // 1. Process Classified Ads
            for ad in fetchedAds {
                let id = (ad.adID ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                guard !id.isEmpty, adError == nil else { continue }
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
                let priceFormatted = ad.formattedPrice ?? (priceVal > 0 ? String(format: "%.0f %@", priceVal, loc("QAR", alter: "ر.ق")) : "")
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
                guard !id.isEmpty, adoptError == nil else { continue }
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
                    title: pet.name ?? "",
                    priceText: loc("myads_free_adoption", alter: "تبني مجاني"),
                    rawPrice: 0.0,
                    categoryName: pet.mKindName ?? loc("Pets", alter: "حيوانات أليفة"),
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
              !loadedUserID.isEmpty,
              (UserManager.shared().currentUser?.id ?? "").trimmingCharacters(in: .whitespacesAndNewlines) == loadedUserID,
              let item = items.first(where: { $0.id == expected.id }),
              item.status == expected.status, item.isPublic == expected.isPublic,
              item.isBoosted == expected.isBoosted,
              item.rawAdopt?.version == expected.rawAdopt?.version,
              action.isAllowed(for: item) else {
            actionError = loc("myads_action_refresh_required")
            return
        }
        let mutationUserID = loadedUserID
        busyItemID = item.id
        let finish: (Bool) -> Void = { [weak self] success in
            DispatchQueue.main.async {
                guard let self, self.busyItemID == item.id else { return }
                guard (UserManager.shared().currentUser?.id ?? "").trimmingCharacters(in: .whitespacesAndNewlines) == mutationUserID else {
                    self.busyItemID = nil
                    self.loadData(silent: true)
                    return
                }
                if success {
                    self.toastMessage = loc(action == .feature ? "myads_toast_boosted" :
                        (action == .remove ? (item.isAdoption ? "myads_toast_archived" : "myads_toast_deleted") : "myads_toast_status_updated"))
                } else {
                    self.actionError = loc("myads_action_failed")
                }
                self.loadData(silent: true, completion: { [weak self] in
                    self?.busyItemID = nil
                }, afterMutation: true)
            }
        }

        if let pet = item.rawAdopt, item.isAdoption {
            let manager = AdoptPetManager.shared()
            let callback: (Bool, Error?) -> Void = { success, _ in finish(success) }
            switch action {
            case .visibility:
                manager.updatePetVisibility(withID: pet.documentID, visibility: item.isPublic ? 1 : 0, completion: callback)
            case .complete:
                manager.completeAdoption(withID: pet.documentID, completion: callback)
            case .applications:
                manager.setApplicationsClosed(item.status != .applicationsClosed, id: pet.documentID, completion: callback)
            case .remove:
                manager.deletePet(withID: pet.documentID, completion: callback)
            case .feature:
                finish(false)
            }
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

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - 4. CARD INTERACTION BUTTON STYLE
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

private struct PPMyAdsCardButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var scaleAmount: CGFloat = 0.98

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? scaleAmount : 1)
            .opacity(configuration.isPressed ? 0.76 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - 5. EXECUTIVE SUMMARY COCKPIT CARD (FROM REFERENCE)
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

struct PPMyAdsExecutiveSummaryCard: View {
    @ObservedObject var store: PPMyAdsStore
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(loc("myads_orion_overview"))
                        .font(PPMyAdsFont.bold(size: 18, relativeTo: .headline))
                        .foregroundColor(.ppTextPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Text(loc("myads_total_value_title"))
                        .font(PPMyAdsFont.medium(size: 13, relativeTo: .caption))
                        .foregroundColor(.ppTextSecondary)
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(formattedValuation)
                            .font(PPMyAdsFont.black(size: 32, relativeTo: .largeTitle))
                            .foregroundColor(.ppTextPrimary)
                        Text(loc("QAR"))
                            .font(PPMyAdsFont.bold(size: 15))
                            .foregroundColor(.ppAccentText)
                    }
                    .accessibilityElement(children: .combine)
                }
                Spacer(minLength: 4)
                Image(systemName: "chart.bar.xaxis")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundColor(.ppAccentText)
                    .frame(width: 44, height: 44)
                    .background(Color.ppPrimary.opacity(0.09), in: RoundedRectangle(cornerRadius: 14))
                    .accessibilityHidden(true)
            }

            if !store.items.isEmpty {
                GeometryReader { proxy in
                    let total = max(1, store.totalActiveCount + store.totalReviewCount + store.totalSoldAdoptedCount)
                    HStack(spacing: 0) {
                        Rectangle().fill(Color.ppSuccess)
                            .frame(width: proxy.size.width * CGFloat(store.totalActiveCount) / CGFloat(total))
                        Rectangle().fill(Color.ppWarning)
                            .frame(width: proxy.size.width * CGFloat(store.totalReviewCount) / CGFloat(total))
                        Rectangle().fill(Color.ppTextTertiary)
                            .frame(width: proxy.size.width * CGFloat(store.totalSoldAdoptedCount) / CGFloat(total))
                    }
                }
                .frame(height: 5)
                .clipShape(Capsule())
                .accessibilityHidden(true)
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: typeSize.isAccessibilitySize ? 1 : 2), alignment: .leading, spacing: 8) {
                metricItem(icon: "checkmark.circle.fill", tint: .ppSuccess, count: store.totalActiveCount, label: loc("myads_metric_available"))
                metricItem(icon: "clock", tint: .ppWarning, count: store.totalReviewCount, label: loc("myads_orion_review_hidden"))
                metricItem(icon: "checkmark.seal", tint: .ppTextSecondary, count: store.totalSoldAdoptedCount, label: loc("myads_metric_sold"))
                metricItem(icon: "sparkles", tint: .ppWarning, count: store.totalFeaturedCount, label: loc("myads_metric_featured"))
            }
        }
        .padding(16)
        .background(Color.ppSurfaceElevated, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.ppSurfaceBorder, lineWidth: 0.7))
    }

    private var formattedValuation: String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: store.isArabic ? "ar_QA" : "en_QA")
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 0
        return formatter.string(from: NSNumber(value: store.totalValuation)) ?? "0"
    }

    private func metricItem(icon: String, tint: Color, count: Int, label: String) -> some View {
        HStack(alignment: .center, spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(tint)
                .frame(width: 30, height: 30)
                .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(count, format: .number)
                    .font(PPMyAdsFont.bold(size: 20, relativeTo: .headline))
                    .foregroundColor(.ppTextPrimary)
                Text(label)
                    .font(PPMyAdsFont.medium(size: 12, relativeTo: .caption))
                    .foregroundColor(.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.ppSurfaceBase, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - 6. FILTER PILLS BAR (FROM REFERENCE)
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

struct PPMyAdsFilterPillBar: View {
    @ObservedObject var store: PPMyAdsStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 18) {
                ForEach(PPMyAdsFilterTab.allCases, id: \.self) { tab in
                    let selected = store.selectedFilter == tab
                    Button {
                        guard !selected else { return }
                        UISelectionFeedbackGenerator().selectionChanged()
                        store.selectedFilter = tab
                    } label: {
                        VStack(spacing: 6) {
                            Text(loc(tab.titleKey))
                                .font(PPMyAdsFont.bold(size: 15, relativeTo: .subheadline))
                                .foregroundColor(selected ? .ppAccentText : .ppTextSecondary)
                                .fixedSize(horizontal: true, vertical: false)
                            Capsule()
                                .fill(Color.ppPrimary)
                                .frame(height: 3)
                                .scaleEffect(x: selected ? 1 : 0.15, y: 1)
                                .opacity(selected ? 1 : 0)
                                .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: selected)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .padding(.horizontal, 16)
        }
        .background(Color.ppBackground)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.ppSurfaceBorder).frame(height: 1) }
        .accessibilityElement(children: .contain)
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - 7. HIGH-END CLASSIFIED & ADOPTION ITEM CARD
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

struct PPMyAdsCardView: View {
    let item: PPMyAdsUnifiedItem
    let isBusy: Bool
    let actionsLocked: Bool
    let onDetails: () -> Void
    let onEdit: () -> Void
    let onShare: () -> Void
    let onFeature: () -> Void
    let onManage: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        VStack(alignment: .leading, spacing: PPSpace.md) {
            HStack(spacing: PPSpace.sm) {
                HStack(spacing: 5) {
                    Image(systemName: item.isAdoption ? "pawprint" : "tag")
                        .font(.system(size: 12, weight: .medium))
                        .accessibilityHidden(true)
                    Text(loc(item.isAdoption ? "myads_type_adoption" : "myads_type_classified"))
                        .font(PPMyAdsFont.medium(size: 13, relativeTo: .caption))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(Color.ppTextSecondary)
                Spacer(minLength: 4)
                if isBusy {
                    ProgressView()
                        .frame(minWidth: 44, minHeight: 44)
                        .accessibilityLabel(Text(loc("myads_working")))
                } else {
                    if item.canFeature && !typeSize.isAccessibilitySize {
                        iconButton("sparkles", title: loc("myads_orion_boost"), perform: onFeature)
                            .disabled(actionsLocked)
                    }
                    iconButton("ellipsis", title: loc("myads_manage_listing"), perform: onManage)
                        .disabled(actionsLocked)
                }
            }

            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: PPSpace.md) {
                    thumbnail
                    listingInfo
                }
            } else {
                HStack(alignment: .top, spacing: PPSpace.md) {
                    thumbnail
                    listingInfo
                }
            }

            if !item.isAdoption || !item.daysActiveText.isEmpty {
                engagement
            }

            Divider().overlay(Color.ppSurfaceBorder)
            actionDeck
                .disabled(isBusy || actionsLocked)
        }
        .padding(PPSpace.md)
        .background(Color.ppSurfaceElevated, in: RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous)
                .strokeBorder(Color.ppSurfaceBorder, lineWidth: contrast == .increased ? 1.4 : 0.7)
        }
        .accessibilityElement(children: .contain)
    }

    private var thumbnail: some View {
        ZStack(alignment: .topTrailing) {
            if let url = item.imageURL {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFill()
                    case .empty:
                        PPPeekabooMedia(kind: .photo)
                    default:
                        thumbnailPlaceholder
                    }
                }
                .id(url)
            } else {
                thumbnailPlaceholder
            }
            if item.isBoosted {
                Image(systemName: "sparkles")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .padding(7)
                    .background(Color.black.opacity(0.72), in: Circle())
                    .padding(5)
            }
        }
        .frame(width: 96, height: 112)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
        .accessibilityLabel(Text(item.title))
        .accessibilityHidden(true)
    }

    private var listingInfo: some View {
        VStack(alignment: .leading, spacing: PPSpace.xs) {
            HStack(spacing: 5) {
                Circle().fill(item.status.badgeColor)
                    .frame(width: 7, height: 7)
                    .accessibilityHidden(true)
                Text(loc(item.status.titleKey))
                    .font(PPMyAdsFont.medium(size: 12, relativeTo: .caption))
                    .foregroundStyle(Color.ppTextPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, PPSpace.sm)
            .padding(.vertical, 4)
            .background(item.status.badgeBgColor, in: RoundedRectangle(cornerRadius: PPCorner.verysmall, style: .continuous))

            if item.isAdoption, item.status == .needsChanges,
               let correction = item.rawAdopt?.listingCorrection, !correction.isEmpty {
                Text(verbatim: correction)
                    .font(PPMyAdsFont.regular(size: 15, relativeTo: .body))
                    .foregroundStyle(Color.ppTextPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(item.title.isEmpty ? loc("myads_untitled") : item.title)
                .font(PPMyAdsFont.bold(size: 21, relativeTo: .headline))
                .foregroundStyle(Color.ppTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            if !item.priceText.isEmpty {
                Text(item.priceText)
                    .font(PPMyAdsFont.bold(size: 17, relativeTo: .subheadline))
                    .foregroundStyle(item.isAdoption ? Color.ppSuccess : Color.ppAccentText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if item.isAdoption && !item.categoryName.isEmpty {
                Text(item.categoryName)
                    .font(PPMyAdsFont.medium(size: 13, relativeTo: .caption))
                    .foregroundStyle(Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !item.locationName.isEmpty {
                Label(item.locationName, systemImage: "mappin")
                    .font(PPMyAdsFont.medium(size: 13, relativeTo: .caption))
                    .foregroundStyle(Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var engagement: some View {
        VStack(alignment: .leading, spacing: PPSpace.xs) {
            if !item.isAdoption {
                if typeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: PPSpace.sm) { engagementMetrics }
                } else {
                    HStack(spacing: PPSpace.base) { engagementMetrics }
                }
            }
            if !item.daysActiveText.isEmpty {
                Text(item.daysActiveText)
                    .font(PPMyAdsFont.regular(size: 12, relativeTo: .caption))
                    .foregroundStyle(Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder private var engagementMetrics: some View {
        statPill(icon: "eye", count: item.viewsCount, label: loc("myads_stat_views"))
        statPill(icon: "square.and.arrow.up", count: item.chatsCount, label: loc("myads_orion_shares"))
        statPill(icon: "heart", count: item.favoritesCount, label: loc("myads_stat_favorites"))
        if item.isBoosted {
            Image(systemName: "sparkles").foregroundStyle(Color.ppWarning)
                .accessibilityLabel(Text(loc("myads_metric_featured")))
        }
    }

    @ViewBuilder private var actionDeck: some View {
        if typeSize.isAccessibilitySize {
            VStack(spacing: PPSpace.sm) {
                detailsButton
                if item.canEdit { editButton }
                if item.canShare {
                    action(icon: "square.and.arrow.up", title: loc("myads_card_action_share"), tint: .ppTextPrimary, fill: .ppSurfaceBase, perform: onShare)
                }
            }
        } else {
            HStack(spacing: PPSpace.sm) {
                detailsButton
                if item.canEdit { editButton }
                if item.canShare {
                    iconButton("square.and.arrow.up", title: loc("myads_card_action_share"), perform: onShare)
                }
            }
        }
    }

    private var detailsButton: some View {
        action(icon: "arrow.up.right.square", title: loc("myads_card_action_details"), tint: .ppAccentText, fill: Color.ppPrimary.opacity(0.10), perform: onDetails)
    }
    private var editButton: some View {
        action(icon: "pencil", title: loc("Edit"), tint: .ppTextPrimary, fill: .ppSurfaceBase, perform: onEdit)
    }

    private func iconButton(_ icon: String, title: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color.ppTextPrimary)
                .frame(width: 44, height: 44)
                .background(Color.ppSurfaceBase, in: RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous))
        }
        .buttonStyle(PPMyAdsCardButtonStyle())
        .accessibilityLabel(Text(title))
    }

    private func action(icon: String, title: String, tint: Color, fill: Color, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .accessibilityHidden(true)
                Text(title)
                    .font(PPMyAdsFont.bold(size: 15, relativeTo: .subheadline))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(tint)
            .padding(.horizontal, PPSpace.sm)
            .padding(.vertical, PPSpace.sm)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(fill, in: RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(PPMyAdsCardButtonStyle())
        .accessibilityLabel(Text(title))
    }

    private var thumbnailPlaceholder: some View {
        ZStack {
            Color.ppSurfaceBase
            Image(systemName: "photo")
                .font(.system(size: 25, weight: .light))
                .foregroundStyle(Color.ppTextTertiary)
        }
    }

    private func statPill(icon: String, count: Int, label: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 13, weight: .medium)).accessibilityHidden(true)
            Text(count, format: .number)
                .font(PPMyAdsFont.medium(size: 14, relativeTo: .caption))
        }
        .foregroundStyle(Color.ppTextSecondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(label))
        .accessibilityValue(Text(count, format: .number))
    }
}

// Single root-owned sheet: create destination, management menu, and explicit confirmation.
private struct PPMyAdsWorkflowSheet: View {
    let route: PPMyAdsWorkflowRoute
    let onClose: () -> Void
    let onFinish: (PPMyAdsRouteAction) -> Void
    @State private var selectedMutation: PPMyAdsMutation?
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PPSpace.base) {
                HStack(alignment: .center) {
                    Text(heading)
                        .font(PPMyAdsFont.black(size: 24, relativeTo: .title2))
                        .foregroundStyle(Color.ppTextPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: PPSpace.sm)
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Color.ppTextSecondary)
                            .frame(width: 44, height: 44)
                            .background(Color.ppSurfaceBase, in: Circle())
                    }
                    .buttonStyle(PPMyAdsCardButtonStyle())
                    .accessibilityLabel(Text(loc("myads_cancel_btn")))
                }

                switch route {
                case .create:
                    Text(loc("myads_create_choose"))
                        .font(PPMyAdsFont.regular(size: 15, relativeTo: .body))
                        .foregroundStyle(Color.ppTextSecondary)
                    sheetRow("tag", title: loc("myads_action_add_classified"), detail: loc("myads_create_classified_detail"), tint: .ppAccentText) {
                        onFinish(.createAd)
                    }
                    sheetRow("heart.circle", title: loc("myads_action_add_adoption"), detail: loc("myads_create_adoption_detail"), tint: .ppSuccess) {
                        onFinish(.createAdoption)
                    }
                case .manage(let item):
                    if let selectedMutation {
                        confirmation(item, selectedMutation, canGoBack: true)
                    } else {
                        itemContext(item)
                        if item.canEdit {
                            sheetRow("pencil", title: loc("myads_card_action_edit"), tint: .ppTextPrimary) { onFinish(.edit(item)) }
                        }
                        if item.canShare {
                            sheetRow("square.and.arrow.up", title: loc("myads_card_action_share"), tint: .ppTextPrimary) { onFinish(.share(item)) }
                        }
                        ForEach(PPMyAdsMutation.allCases.filter { $0.isAllowed(for: item) }, id: \.rawValue) { action in
                            sheetRow(action.symbol(for: item), title: action.title(for: item), tint: action.tint) {
                                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) { selectedMutation = action }
                            }
                        }
                        if !item.canEdit && !item.canShare && !PPMyAdsMutation.allCases.contains(where: { $0.isAllowed(for: item) }) {
                            Text(loc("myads_no_management_actions"))
                                .font(PPMyAdsFont.regular(size: 15))
                                .foregroundStyle(Color.ppTextSecondary)
                        }
                    }
                case .confirm(let item, let action):
                    confirmation(item, action, canGoBack: false)
                }
            }
            .padding(PPSpace.lg)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .background(Color.ppSurfaceElevated.ignoresSafeArea())
    }

    private var heading: String {
        switch route {
        case .create: return loc("myads_btn_add_new")
        case .manage(let item): return selectedMutation?.title(for: item) ?? loc("myads_manage_listing")
        case .confirm(let item, let action): return action.title(for: item)
        }
    }

    private func itemContext(_ item: PPMyAdsUnifiedItem) -> some View {
        VStack(alignment: .leading, spacing: PPSpace.xs) {
            Text(item.title.isEmpty ? loc("myads_untitled") : item.title)
                .font(PPMyAdsFont.bold(size: 19, relativeTo: .headline))
                .foregroundStyle(Color.ppTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Text(loc(item.status.titleKey))
                .font(PPMyAdsFont.medium(size: 14, relativeTo: .subheadline))
                .foregroundStyle(Color.ppTextSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(PPSpace.md)
        .background(Color.ppSurfaceBase, in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
    }

    private func confirmation(_ item: PPMyAdsUnifiedItem, _ action: PPMyAdsMutation, canGoBack: Bool) -> some View {
        VStack(alignment: .leading, spacing: PPSpace.base) {
            itemContext(item)
            Text(action.message(for: item))
                .font(PPMyAdsFont.regular(size: 16, relativeTo: .body))
                .foregroundStyle(Color.ppTextPrimary)
                .fixedSize(horizontal: false, vertical: true)

            Button(role: action == .remove && !item.isAdoption ? .destructive : nil) {
                onFinish(.mutate(item, action))
            } label: {
                Text(action.title(for: item))
                    .font(PPMyAdsFont.bold(size: 16, relativeTo: .headline))
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .padding(.vertical, 4)
                    .background(action == .remove && !item.isAdoption ? Color.ppError : Color.ppPrimary,
                                in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
            }
            .buttonStyle(PPMyAdsCardButtonStyle())
            Button {
                if canGoBack {
                    selectedMutation = nil
                } else { onClose() }
            } label: {
                Text(loc("myads_cancel_btn"))
                    .font(PPMyAdsFont.bold(size: 16, relativeTo: .body))
                    .foregroundStyle(Color.ppTextPrimary)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(PPMyAdsCardButtonStyle())
        }
    }

    private func sheetRow(_ symbol: String, title: String, detail: String? = nil, tint: Color, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            HStack(alignment: .center, spacing: PPSpace.md) {
                Image(systemName: symbol)
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(tint)
                    .frame(width: 44, height: 44)
                    .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: PPSpace.xs) {
                    Text(title)
                        .font(PPMyAdsFont.bold(size: 17, relativeTo: .body))
                        .foregroundStyle(Color.ppTextPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let detail {
                        Text(detail)
                            .font(PPMyAdsFont.regular(size: 13, relativeTo: .caption))
                            .foregroundStyle(Color.ppTextSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.ppTextSecondary)
                    .accessibilityHidden(true)
            }
            .padding(PPSpace.md)
            .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
            .background(Color.ppSurfaceBase, in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(PPMyAdsCardButtonStyle())
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - 8. DELIGHTFUL EMPTY STATE VIEW
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

struct PPMyAdsEmptyStateView: View {
    let tab: PPMyAdsFilterTab
    let onCreate: () -> Void
    let onPostAdoption: () -> Void
    let onShowAll: () -> Void

    var body: some View {
        VStack(spacing: PPSpace.md) {
            Image(systemName: iconForTab)
                .font(.system(size: 30, weight: .medium))
                .foregroundStyle(Color.ppAccentText)
                .frame(width: 70, height: 70)
                .background(Color.ppPrimary.opacity(0.09), in: RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous))
                .accessibilityHidden(true)

            Text(loc("myads_empty_title"))
                .font(PPMyAdsFont.black(size: 20, relativeTo: .title3))
                .foregroundStyle(Color.ppTextPrimary)
                .multilineTextAlignment(.center)
            Text(loc(tab == .archive ? "myads_empty_archive_detail" : "myads_empty_context_detail"))
                .font(PPMyAdsFont.regular(size: 15, relativeTo: .body))
                .foregroundStyle(Color.ppTextSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                UISelectionFeedbackGenerator().selectionChanged()
                switch tab {
                case .all, .active: onCreate()
                case .adoption: onPostAdoption()
                case .archive: onShowAll()
                }
            } label: {
                Text(loc(tab == .archive ? "myads_show_all" : tab == .adoption ? "myads_action_add_adoption" : "myads_btn_add_new"))
                    .font(PPMyAdsFont.bold(size: 16, relativeTo: .headline))
                    .foregroundStyle(Color.white)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .padding(.vertical, PPSpace.xs)
                    .background(Color.ppPrimary, in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
            }
            .buttonStyle(PPMyAdsCardButtonStyle())
        }
        .padding(PPSpace.xl)
        .frame(maxWidth: 420)
        .frame(maxWidth: .infinity)
    }

    private var iconForTab: String {
        switch tab {
        case .all, .active: return "megaphone"
        case .adoption: return "heart.circle"
        case .archive: return "archivebox"
        }
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - 9. SHIMMER SKELETON LOADING VIEW
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

struct PPMyAdsSkeletonView: View {

    var body: some View {
        VStack(spacing: 14) {
            ForEach(0..<3) { _ in
                VStack(spacing: 12) {
                    HStack(spacing: 12) {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(Color.ppSurfaceBase)
                            .frame(width: 90, height: 90)

                        VStack(alignment: .leading, spacing: 8) {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Color.ppSurfaceBase)
                                .frame(width: 80, height: 14)

                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Color.ppSurfaceBase)
                                .frame(maxWidth: .infinity)
                                .frame(height: 18)

                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Color.ppSurfaceBase)
                                .frame(width: 120, height: 16)
                        }
                    }

                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.ppSurfaceBase)
                        .frame(maxWidth: .infinity)
                        .frame(height: 26)
                }
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(Color.ppSurfaceElevated)
                        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.ppSurfaceBorder, lineWidth: 0.6))
                )
            }
        }
        .opacity(0.65)
        .accessibilityHidden(true)
    }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - 10. ROOT COCKPIT SCREEN
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

public struct PPMyAdsNextGenView: View {
    @ObservedObject public var store: PPMyAdsStore
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var workflow: PPMyAdsWorkflowRoute?
    @State private var queuedAction: PPMyAdsRouteAction?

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
        ZStack(alignment: .bottom) {
            Color.ppBackground.ignoresSafeArea()

            VStack(spacing: 0) {
                headerBar
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: PPSpace.md, pinnedViews: [.sectionHeaders]) {
                        if !store.isLoading && store.errorMessage == nil {
                            PPMyAdsExecutiveSummaryCard(store: store)
                                .padding(.horizontal, PPSpace.base)
                                .padding(.top, PPSpace.xs)
                        }
                        Section {
                            if let error = store.errorMessage {
                                loadError(error)
                                    .padding(.horizontal, PPSpace.base)
                            }
                            if store.isLoading {
                                PPMyAdsSkeletonView()
                                    .padding(.horizontal, PPSpace.base)
                                    .accessibilityLabel(Text(loc("myads_working")))
                            } else if store.filteredItems.isEmpty {
                                if store.errorMessage == nil {
                                    PPMyAdsEmptyStateView(
                                        tab: store.selectedFilter,
                                        onCreate: { workflow = .create },
                                        onPostAdoption: { perform(.createAdoption) },
                                        onShowAll: { store.selectedFilter = .all }
                                    )
                                }
                            } else {
                                ForEach(store.filteredItems) { item in
                                    PPMyAdsCardView(
                                        item: item,
                                        isBusy: store.busyItemID == item.id,
                                        actionsLocked: !store.canUseListing(item),
                                        onDetails: { perform(.details(item)) },
                                        onEdit: { perform(.edit(item)) },
                                        onShare: { perform(.share(item)) },
                                        onFeature: { workflow = .confirm(item, .feature) },
                                        onManage: { workflow = .manage(item) }
                                    )
                                    .padding(.horizontal, PPSpace.base)
                                }
                            }
                        } header: {
                            PPMyAdsFilterPillBar(store: store)
                                .padding(.vertical, PPSpace.xs)
                                .background(Color.ppBackground)
                                .zIndex(1)
                        }
                    }
                    .padding(.bottom, PPSpace.xxl)
                }
                .refreshable {
                    await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                        store.loadData(silent: true) { continuation.resume() }
                    }
                }
            }

            if let toast = store.toastMessage {
                HStack(spacing: PPSpace.sm) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color.ppSuccess)
                        .accessibilityHidden(true)
                    Text(toast)
                        .font(PPMyAdsFont.medium(size: 14, relativeTo: .footnote))
                        .foregroundStyle(Color.ppTextPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(PPSpace.md)
                .background(Color.ppSurfaceElevated, in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous).strokeBorder(Color.ppSurfaceBorder))
                .padding(.horizontal, PPSpace.base)
                .padding(.bottom, PPSpace.lg)
                .transition(reduceMotion ? .identity : .opacity)
                .accessibilityElement(children: .combine)
                .task(id: toast) {
                    UIAccessibility.post(notification: .announcement, argument: toast)
                    try? await Task.sleep(nanoseconds: 3_000_000_000)
                    guard !Task.isCancelled, store.toastMessage == toast else { return }
                    store.toastMessage = nil
                }
            }
        }
        .environment(\.layoutDirection, store.isArabic ? .rightToLeft : .leftToRight)
        .sheet(item: $workflow, onDismiss: finishWorkflow) { route in
            workflowContent(route)
                .environment(\.layoutDirection, store.isArabic ? .rightToLeft : .leftToRight)
        }
        .alert(isPresented: Binding(
            get: { store.actionError != nil },
            set: { if !$0 { store.actionError = nil } }
        )) {
            Alert(title: Text(loc("Error")),
                  message: Text(store.actionError ?? ""),
                  dismissButton: .default(Text(loc("myads_ok"))) { store.actionError = nil })
        }
        .onAppear { store.loadData(silent: true) }
    }

    @ViewBuilder private func workflowContent(_ route: PPMyAdsWorkflowRoute) -> some View {
        let content = PPMyAdsWorkflowSheet(route: route, onClose: {
            guard queuedAction == nil else { return }
            workflow = nil
        }, onFinish: { action in
            guard queuedAction == nil else { return }
            queuedAction = action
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
        let action = queuedAction
        queuedAction = nil
        if let action { perform(action) }
    }

    private func perform(_ action: PPMyAdsRouteAction) {
        switch action {
        case .createAd:
            onCreateAd?()
        case .createAdoption:
            onCreateAdopt?()
        case .details(let item):
            guard let current = store.items.first(where: { $0.id == item.id }) else {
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
            store.performMutation(mutation, expected: item)
        }
    }

    private func loadError(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            Label(message, systemImage: "exclamationmark.circle")
                .font(PPMyAdsFont.medium(size: 15, relativeTo: .body))
                .foregroundStyle(Color.ppTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                store.loadData(silent: true)
            } label: {
                Label(loc("myads_retry"), systemImage: "arrow.clockwise")
                    .font(PPMyAdsFont.bold(size: 15, relativeTo: .body))
                    .foregroundStyle(Color.ppAccentText)
                    .frame(minHeight: 44)
            }
            .buttonStyle(PPMyAdsCardButtonStyle())
            .disabled(store.busyItemID != nil)
        }
        .padding(PPSpace.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.ppSurfaceElevated, in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
    }

    // MARK: - Header Bar

    private var headerBar: some View {
        HStack(alignment: .center, spacing: 10) {
            Button {
                onDismiss?()
            } label: {
                Image(systemName: "chevron.backward")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(.ppTextPrimary)
                    .frame(width: 44, height: 44)
                    .background(Color.ppSurfaceElevated, in: RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(PPMyAdsCardButtonStyle())
            .accessibilityLabel(Text(loc("Back")))

            Text(loc("myads_orion_title"))
                .font(PPMyAdsFont.black(size: 25, relativeTo: .title2))
                .foregroundColor(.ppTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                guard workflow == nil else { return }
                UISelectionFeedbackGenerator().selectionChanged()
                workflow = .create
            } label: {
                HStack(spacing: PPSpace.xs) {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 20, weight: .medium))
                        .accessibilityHidden(true)
                    if !typeSize.isAccessibilitySize {
                        Text(loc("myads_orion_add"))
                            .font(PPMyAdsFont.bold(size: 16, relativeTo: .headline))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .foregroundStyle(Color.ppAccentText)
                .padding(.horizontal, PPSpace.md)
                .frame(minWidth: 44, minHeight: 44)
                .background(Color.ppPrimary.opacity(0.10), in: Capsule())
                .overlay(Capsule().strokeBorder(Color.ppPrimary.opacity(0.18), lineWidth: 1))
                .contentShape(Capsule())
            }
            .buttonStyle(PPMyAdsCardButtonStyle())
            .disabled(store.busyItemID != nil)
            .accessibilityLabel(Text(loc("myads_btn_add_new")))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color.ppBackground)
    }


}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MARK: - 11. UIKIT HOSTING CONTROLLER BRIDGE
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

@objc(PPMyAdsNextGenHostingController)
public final class PPMyAdsNextGenHostingController: UIViewController, AddNewAdDelegate {
    private let store = PPMyAdsStore()
    private var hostingController: UIHostingController<PPMyAdsNextGenView>?

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .ppBackground

        let nextGenView = PPMyAdsNextGenView(
            store: self.store,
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
        navigationController?.setNavigationBarHidden(true, animated: animated)
        store.loadData(silent: true)
    }

    public override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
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
