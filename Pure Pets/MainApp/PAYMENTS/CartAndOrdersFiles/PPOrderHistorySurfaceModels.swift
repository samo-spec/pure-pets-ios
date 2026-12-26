//
//  PPOrderHistorySurfaceModels.swift
//  Pure Pets
//
//  SwiftUI presentation contract for the existing Order History data owner.
//

import Foundation
import SwiftUI
import UIKit

func PPOrderHistoryText(_ key: String) -> String {
    let localized = Language.get(key, alter: key) ?? key
    return localized.isEmpty ? key : localized
}

var PPOrderHistoryLocale: Locale {
    let code = Language.currentLanguageCode() ?? "en"
    return Locale(identifier: code == "ar" ? "ar_QA" : "en_QA")
}

func PPOrderHistoryFormat(_ key: String, _ arguments: CVarArg...) -> String {
    String(
        format: PPOrderHistoryText(key),
        locale: PPOrderHistoryLocale,
        arguments: arguments
    )
}

enum PPOrderHistoryTypography {
    static func display(_ size: CGFloat = 32) -> Font {
        .custom("Beiruti-Bold", size: size, relativeTo: .largeTitle)
    }

    static func title(_ size: CGFloat = 22) -> Font {
        .custom("Beiruti-Bold", size: size, relativeTo: .title2)
    }

    static func headline(_ size: CGFloat = 17) -> Font {
        .custom("Beiruti-Bold", size: size, relativeTo: .headline)
    }

    static func body(_ size: CGFloat = 16) -> Font {
        .custom("Beiruti-Regular", size: size, relativeTo: .body)
    }

    static func callout(_ size: CGFloat = 15) -> Font {
        .custom("Beiruti-Medium", size: size, relativeTo: .callout)
    }

    static func caption(_ size: CGFloat = 13) -> Font {
        .custom("Beiruti-Medium", size: size, relativeTo: .caption)
    }
}

@objcMembers
final class PPOrderHistoryFilterDescriptor: NSObject {
    var key = "all"
    var title = ""
    var count = 0
}

@objcMembers
final class PPOrderHistoryItemDescriptor: NSObject {
    var identifier = ""
    var reference = ""
    var statusKey = ""
    var filterKey = "pending"
    var statusTitle = ""
    var createdAt: Date?
    var productTitle = ""
    var dateText = ""
    var primaryDescription = ""
    var amountText = ""
    var reviewSummary = ""
    var imageURL = ""
    var searchIndex = ""
    var quantity = 0
    var progressStage = 0
    var isActive = false
}

@objcMembers
final class PPOrderHistorySnapshotDescriptor: NSObject {
    var customerUID = ""
    var items: [PPOrderHistoryItemDescriptor] = []
    var filters: [PPOrderHistoryFilterDescriptor] = []
    var totalCount = 0
    var activeCount = 0
    var totalSpentText = ""
    var errorMessage: String?
    var isInitialLoading = false
    var isLoadingMore = false
    var hasMore = false
    var showsBackButton = false
    var isShowingCachedData = false
    var navigationSymbol = "chevron.backward"
    var navigationAccessibilityLabel = ""
}

@objc(PPOrderHistorySurfaceControllerDelegate)
protocol PPOrderHistorySurfaceControllerDelegate: AnyObject {
    func orderHistorySurfaceDidRequestBack()
    func orderHistorySurfaceDidRequestRefresh()
    func orderHistorySurfaceDidRequestLoadMore()
    func orderHistorySurfaceDidRequestSupport()
    func orderHistorySurfaceDidOpenOrder(_ orderID: String)
    @objc(orderHistorySurfaceDidOpenServiceRequest:actorUID:)
    func orderHistorySurfaceDidOpenServiceRequest(_ requestID: String, actorUID: String)
}

struct PPOrderHistoryItem: Identifiable, Hashable {
    let id: String
    let reference: String
    let statusKey: String
    let filterKey: String
    let statusTitle: String
    let createdAt: Date?
    let productTitle: String
    let dateText: String
    let primaryDescription: String
    let amountText: String
    let reviewSummary: String
    let imageURL: String
    let searchIndex: String
    let quantity: Int
    let progressStage: Int
    let isActive: Bool

    init(_ descriptor: PPOrderHistoryItemDescriptor) {
        id = descriptor.identifier
        reference = descriptor.reference
        statusKey = descriptor.statusKey
        filterKey = descriptor.filterKey
        statusTitle = descriptor.statusTitle
        createdAt = descriptor.createdAt
        productTitle = descriptor.productTitle
        dateText = descriptor.dateText
        primaryDescription = descriptor.primaryDescription
        amountText = descriptor.amountText
        reviewSummary = descriptor.reviewSummary
        imageURL = descriptor.imageURL
        searchIndex = descriptor.searchIndex
        quantity = descriptor.quantity
        progressStage = descriptor.progressStage
        isActive = descriptor.isActive
    }
}

struct PPOrderHistoryFilter: Identifiable, Hashable {
    let id: String
    let title: String
    let count: Int

    init(_ descriptor: PPOrderHistoryFilterDescriptor) {
        id = descriptor.key
        title = descriptor.title
        count = descriptor.count
    }
}

struct PPOrderHistorySnapshot {
    var customerUID = ""
    var items: [PPOrderHistoryItem] = []
    var filters: [PPOrderHistoryFilter] = []
    var totalCount = 0
    var activeCount = 0
    var totalSpentText = ""
    var errorMessage: String?
    var isInitialLoading = true
    var isLoadingMore = false
    var hasMore = false
    var showsBackButton = false
    var isShowingCachedData = false
    var navigationSymbol = "chevron.backward"
    var navigationAccessibilityLabel = ""

    init() {}

    init(_ descriptor: PPOrderHistorySnapshotDescriptor) {
        customerUID = descriptor.customerUID
        items = descriptor.items.map(PPOrderHistoryItem.init)
        filters = descriptor.filters.map(PPOrderHistoryFilter.init)
        totalCount = descriptor.totalCount
        activeCount = descriptor.activeCount
        totalSpentText = descriptor.totalSpentText
        errorMessage = descriptor.errorMessage
        isInitialLoading = descriptor.isInitialLoading
        isLoadingMore = descriptor.isLoadingMore
        hasMore = descriptor.hasMore
        showsBackButton = descriptor.showsBackButton
        isShowingCachedData = descriptor.isShowingCachedData
        navigationSymbol = descriptor.navigationSymbol
        navigationAccessibilityLabel = descriptor.navigationAccessibilityLabel
    }
}

enum PPOrderHistoryScope: CaseIterable {
    case all, products, services

    var title: String {
        switch self {
        case .all: return PPOrderHistoryText("All")
        case .products: return PPOrderHistoryText("order_history_products")
        case .services: return PPOrderHistoryText("order_history_services")
        }
    }
}

struct PPOrderServiceHistory {
    var items: [PPServiceRequestItem] = []
    var isLoading = true
    var isCached = false
    var hasMore = false
    var errorMessage: String?
}

extension PPServiceRequestItem {
    var historySymbol: String {
        // Stored offer categories include identifiers and the original localized Pro template names.
        // A legacy request without a category never borrows a user's avatar or a guessed title match.
        switch category.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "grooming", "grooming & bath", "cat grooming", "حلاقة وعناية", "عناية وتنظيف", "حلاقة وعناية متكاملة":
            return "scissors"
        case "medicated care", "استحمام طبي وعناية":
            return "drop"
        default:
            return "pawprint"
        }
    }

    var trackingStep: Int? {
        switch status {
        case "requested": return 0
        case "accepted": return 1
        case "in_progress": return 2
        default: return nil
        }
    }
}

enum PPOrderHistoryEntry: Identifiable {
    case product(PPOrderHistoryItem)
    case service(PPServiceRequestItem)

    var id: String {
        switch self {
        case .product(let item): return "product:" + item.id
        case .service(let request): return "service:" + request.id
        }
    }

    var date: Date {
        switch self {
        case .product(let item): return item.createdAt ?? .distantPast
        case .service(let request): return request.updated ?? .distantPast
        }
    }
}

struct PPOrderHistoryResults {
    let allCount: Int
    let productCount: Int
    let serviceCount: Int
    let tracking: [PPOrderHistoryEntry]
    let remaining: [PPOrderHistoryEntry]

    func count(for scope: PPOrderHistoryScope) -> Int {
        switch scope {
        case .all: return allCount
        case .products: return productCount
        case .services: return serviceCount
        }
    }

    init(products: [PPOrderHistoryItem], services: [PPServiceRequestItem],
         search: String, scope: PPOrderHistoryScope, status: String) {
        let query = Self.normalized(search.trimmingCharacters(in: .whitespacesAndNewlines))
        var orders = query.isEmpty ? products : products.filter { item in
            Self.normalized(item.searchIndex).contains(query)
        }
        var requests = query.isEmpty ? services : services.filter { item in
            [item.id, item.title, item.category, item.petName, item.business, item.historyStatus]
                .contains { Self.normalized($0).contains(query) }
        }
        // All clears a type-specific filter, but keeps the current search text.
        allCount = orders.count + requests.count
        if status != "all" {
            if scope == .products { orders.removeAll { $0.filterKey != status } }
            if scope == .services { requests.removeAll { $0.status != status } }
        }
        productCount = orders.count
        serviceCount = requests.count

        // Both owners deliver newest first. Promote only the first matching active
        // item from each list, then interleave the rest without parsing display dates.
        if scope == .services { orders.removeAll() }
        if scope == .products { requests.removeAll() }
        var featured: [PPOrderHistoryEntry] = []
        if let index = requests.firstIndex(where: { $0.trackingStep != nil || $0.status == "disputed" }) {
            featured.append(.service(requests.remove(at: index)))
        }
        if let index = orders.firstIndex(where: { $0.isActive }) {
            featured.append(.product(orders.remove(at: index)))
        }
        tracking = featured
        let other = orders.map(PPOrderHistoryEntry.product) + requests.map(PPOrderHistoryEntry.service)
        remaining = other.sorted { $0.date == $1.date ? $0.id < $1.id : $0.date > $1.date }
    }

    private static func normalized(_ value: String) -> String {
        let folded = value.folding(
            options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
            locale: PPOrderHistoryLocale
        )
        // The Arabic keyboard and Latin order reference must find the same receipt.
        return folded.reduce(into: "") { result, character in
            if let digit = character.wholeNumberValue, digit < 10 {
                result.append(String(digit))
            } else {
                result.append(character)
            }
        }
    }
}

@MainActor
final class PPOrderHistorySurfaceStore: ObservableObject {
    @Published private(set) var snapshot = PPOrderHistorySnapshot()
    @Published var services = PPOrderServiceHistory()
    @Published private(set) var scope: PPOrderHistoryScope = .all
    @Published private(set) var selectedFilterID = "all"
    @Published var searchText = ""

    weak var delegate: PPOrderHistorySurfaceControllerDelegate?
    var loadServices: ((_ more: Bool) -> Void)?

    var results: PPOrderHistoryResults {
        PPOrderHistoryResults(products: snapshot.items, services: services.items,
                              search: searchText, scope: scope, status: selectedFilterID)
    }

    var hasActiveQuery: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || selectedFilterID != "all"
    }

    func apply(_ descriptor: PPOrderHistorySnapshotDescriptor) {
        if snapshot.customerUID != descriptor.customerUID {
            services = PPOrderServiceHistory()
            scope = .all
            selectedFilterID = "all"
            searchText = ""
        }
        snapshot = PPOrderHistorySnapshot(descriptor)
    }

    func select(_ newScope: PPOrderHistoryScope, status: String = "all") {
        guard scope != newScope || selectedFilterID != status else { return }
        scope = newScope
        selectedFilterID = status
        UISelectionFeedbackGenerator().selectionChanged()
    }

    func clearQuery() {
        searchText = ""
        selectedFilterID = "all"
        UISelectionFeedbackGenerator().selectionChanged()
    }

    func open(_ entry: PPOrderHistoryEntry) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        switch entry {
        case .product(let item):
            delegate?.orderHistorySurfaceDidOpenOrder(item.id)
        case .service(let request):
            guard services.items.contains(where: { $0.id == request.id }) else { return }
            delegate?.orderHistorySurfaceDidOpenServiceRequest(request.id, actorUID: snapshot.customerUID)
        }
    }

    func requestRefresh() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        if scope != .services && !snapshot.isInitialLoading {
            delegate?.orderHistorySurfaceDidRequestRefresh()
        }
        if scope != .products && !services.isLoading { loadServices?(false) }
    }

    func requestMoreProducts() {
        guard scope != .services, snapshot.hasMore, !snapshot.isInitialLoading,
              !snapshot.isLoadingMore, snapshot.errorMessage == nil else { return }
        delegate?.orderHistorySurfaceDidRequestLoadMore()
    }

    func requestSupport() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        delegate?.orderHistorySurfaceDidRequestSupport()
    }

    func requestBack() {
        delegate?.orderHistorySurfaceDidRequestBack()
    }
}
