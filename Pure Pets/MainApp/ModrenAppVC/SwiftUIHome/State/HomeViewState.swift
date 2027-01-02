import CoreLocation
import Foundation
import UIKit

enum HomeScreenPhase: Equatable {
    case coldLoading
    case warmLoading
    case loaded
    case refreshing
    case partial
    case empty
    case failed(message: String)

    var isLoading: Bool {
        switch self {
        case .coldLoading, .warmLoading, .refreshing:
            return true
        default:
            return false
        }
    }
}

enum HomeConnectivityState: Equatable {
    case online
    case offline
}

enum HomeLocationPresentation: Equatable {
    case notDetermined
    case loading
    case ready
    case denied
    case restricted
    case failed
}

struct HomeLocationModel: Equatable {
    var presentation: HomeLocationPresentation = .notDetermined
    var areaName = ""
    var latitude: CLLocationDegrees?
    var longitude: CLLocationDegrees?
    var isManual = false

    var hasCoordinate: Bool {
        latitude != nil && longitude != nil
    }
}

enum HomeHeroKind {
    case pet
    case reminder
    case promotion
    case marketplace
    case petOnboarding
    case pharmacy
}

enum HomeHeroAction {
    case openPetProfiles
    case editPet(NSObject)
    case openPromotion(NSObject, interaction: String)
    case openMarketplace(NSObject?)
    case openPharmacy(NSObject?)
}

/// Live, category-scoped facts surfaced by the marketplace Living Ledger.
/// These cases describe read-only public inventory; navigation remains owned
/// by the hero's existing primary and secondary actions.
enum HomeMarketplaceSignalKind: CaseIterable, Hashable {
    case marketplace
    case services
    case advertisements
    case veterinarians
}

enum HomeMarketplaceSignalValue: Equatable {
    case idle
    case loading
    case available(Int)
    case failed
}

struct HomeMarketplaceSignals: Equatable {
    var categoryID: Int?
    var marketplace: HomeMarketplaceSignalValue
    var services: HomeMarketplaceSignalValue
    var advertisements: HomeMarketplaceSignalValue
    var veterinarians: HomeMarketplaceSignalValue

    init(
        categoryID: Int? = nil,
        marketplace: HomeMarketplaceSignalValue = .idle,
        services: HomeMarketplaceSignalValue = .idle,
        advertisements: HomeMarketplaceSignalValue = .idle,
        veterinarians: HomeMarketplaceSignalValue = .idle
    ) {
        self.categoryID = categoryID
        self.marketplace = marketplace
        self.services = services
        self.advertisements = advertisements
        self.veterinarians = veterinarians
    }

    func value(
        for kind: HomeMarketplaceSignalKind
    ) -> HomeMarketplaceSignalValue {
        switch kind {
        case .marketplace:
            return marketplace
        case .services:
            return services
        case .advertisements:
            return advertisements
        case .veterinarians:
            return veterinarians
        }
    }

    mutating func set(
        _ value: HomeMarketplaceSignalValue,
        for kind: HomeMarketplaceSignalKind
    ) {
        switch kind {
        case .marketplace:
            marketplace = value
        case .services:
            services = value
        case .advertisements:
            advertisements = value
        case .veterinarians:
            veterinarians = value
        }
    }
}

struct HomeCompanionSignal {
    let title: String
    let detail: String
    let symbol: String
    let card: HomeCardModel?
}

struct HomeHeroPage: Identifiable {
    let id: String
    let kind: HomeHeroKind
    let eyebrow: String
    let title: String
    let subtitle: String
    let primaryTitle: String
    let secondaryTitle: String?
    let imageURL: String?
    let localImage: UIImage?
    let accentHex: String
    let action: HomeHeroAction
    let accessibilityLabel: String?
    let autoScrollInterval: TimeInterval
    var campaignRevision = 0
    var campaignProjection = ""
    var campaignLoops = true
    var campaignExternal = false
    var campaignEnd: Date?
    var campaignIdentity: String {
        [id, String(campaignRevision), campaignProjection, primaryTitle, eyebrow, accessibilityLabel ?? "",
         String(autoScrollInterval), String(campaignLoops), String(campaignExternal),
         String(campaignEnd?.timeIntervalSince1970 ?? 0)].joined(separator: "|")
    }
    let usesHeroImageURL: Bool
    let endsHeightAfterSubtitle: Bool
    let companionSignal: HomeCompanionSignal?

    /// Stable model identity is independent of the visual category transition.
    /// A marketplace scope change replaces the rendered content even at the same index.
    var presentationID: String {
        guard case let .openMarketplace(category) = action else { return id }
        let scope = category.map { HomeModelAdapter.mainKindID($0) } ?? 0
        return "\(id):\(scope)"
    }

    /// Clearance in points after the subtitle when the hero card height ends after the subtitle.
    static let subtitleBottomClearance: CGFloat = 8

    /// Whether this hero page represents a HomePromotionSpark presentation.
    var isPromotionSpark: Bool {
        kind == .promotion && (imageURL == nil || imageURL?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == true)
    }

    init(
        id: String,
        kind: HomeHeroKind,
        eyebrow: String,
        title: String,
        subtitle: String,
        primaryTitle: String,
        secondaryTitle: String?,
        imageURL: String?,
        localImage: UIImage?,
        accentHex: String,
        action: HomeHeroAction,
        accessibilityLabel: String? = nil,
        autoScrollInterval: TimeInterval = 4.8,
        usesHeroImageURL: Bool = false,
        endsHeightAfterSubtitle: Bool = false,
        companionSignal: HomeCompanionSignal? = nil
    ) {
        self.id = id
        self.kind = kind
        self.eyebrow = eyebrow
        self.title = title
        self.subtitle = subtitle
        self.primaryTitle = primaryTitle
        self.secondaryTitle = secondaryTitle
        self.imageURL = imageURL
        self.localImage = localImage
        self.accentHex = accentHex
        self.action = action
        self.accessibilityLabel = accessibilityLabel
        self.autoScrollInterval = autoScrollInterval
        self.usesHeroImageURL = usesHeroImageURL
        self.endsHeightAfterSubtitle = endsHeightAfterSubtitle
        self.companionSignal = companionSignal
    }
}

struct HomePetModel: Identifiable {
    let id: String
    let name: String
    let breedOrCategory: String
    let age: String
    let imageURL: String?
    let categoryID: Int
    let isDefault: Bool
    let raw: NSObject
}

struct HomeCategoryModel: Identifiable {
    let id: String
    let title: String
    let imageURL: String?
    let heroImageURL: String?
    let categoryIconURL: String?
    let localImage: UIImage?
    let accent: UIColor
    let raw: NSObject
}

extension HomeCategoryModel {
    /// Resolves an animal-specific SF Symbol for the selected category indicator
    /// (e.g. "dog.fill" for dogs, "cat.fill" for cats, "bird.fill" for birds, etc.),
    /// keeping "pawprint.fill" as the safe fallback.
    static func indicatorSymbol(for category: HomeCategoryModel?) -> String {
        guard let category else {
            return "pawprint.fill"
        }
        return category.indicatorSymbol
    }

    var indicatorSymbol: String {
        // 1. Resolve animal-specific SF Symbol FIRST (e.g. "dog.fill" for dogs, "cat.fill" for cats, etc.)
        let candidate: String? = {
            let numericID = HomeModelAdapter.mainKindID(raw)

            var textBag = [title.lowercased()]
            if let mainKind = raw as? MainKindsModel {
                let ar: String? = mainKind.kindNameAr
                if let ar, !ar.isEmpty { textBag.append(ar.lowercased()) }
                let en: String? = mainKind.kindNameEn
                if let en, !en.isEmpty { textBag.append(en.lowercased()) }
                let name: String? = mainKind.kindName
                if let name, !name.isEmpty { textBag.append(name.lowercased()) }
            }
            // A non-MainKindsModel may be a legacy or test object. Its
            // presentation title remains authoritative; arbitrary KVC would
            // raise NSUnknownKeyException rather than return nil.
            let joinedText = textBag.joined(separator: " ")

            func matchesAny(_ tokens: [String]) -> Bool {
                tokens.contains { joinedText.contains($0) }
            }

            // Dogs (الكلاب)
            if matchesAny(["كلب", "كلاب", "كلبة", "كلبه", "جرو", "dog", "dogs", "puppy", "puppies", "canine"]) || numericID == 6 {
                return "dog.fill"
            }

            // Cats (القطط)
            if matchesAny(["قط", "قطط", "قطة", "قطه", "بسة", "بسه", "cat", "cats", "kitten", "kittens", "feline"]) || numericID == 5 {
                return "cat.fill"
            }

            // Birds & Falcons (الطيور، الصقور)
            if matchesAny(["طير", "طيور", "عصفور", "عصافير", "صقر", "صقور", "ببغاء", "بلبل", "حمام", "حمامة", "طائر", "bird", "birds", "falcon", "falcons", "parrot", "parrots", "avian"]) || numericID == 1 || numericID == 11 {
                return "bird.fill"
            }

            // Fish (الأسماك)
            if matchesAny(["سمك", "أسماك", "اسماك", "سمكة", "أحواض", "fish", "fishes", "aquarium"]) || numericID == 7 {
                return "fish.fill"
            }

            // Rabbits & Small Pets (الأرانب، القوارض)
            if matchesAny(["أرنب", "ارنب", "أرانب", "ارانب", "قوارض", "هامستر", "rabbit", "rabbits", "hare", "bunny", "bunnies", "hamster"]) || numericID == 12 || numericID == 8 {
                return "hare.fill"
            }

            // Turtles & Reptiles (السلاحف، الزواحف)
            if matchesAny(["سلحفاة", "سلحفاه", "سلاحف", "زواحف", "turtle", "tortoise", "reptile"]) {
                return "tortoise.fill"
            }

            // Horses & Equestrian (الخيول)
            if matchesAny(["خيل", "خيول", "حصان", "أفراس", "horse", "horses", "equestrian"]) || numericID == 3 {
                return "figure.equestrian.sports"
            }

            return nil
        }()

        if let candidate, UIImage(systemName: candidate) != nil {
            return candidate
        }

        // 2. Fallback: check if the model has a valid SF symbol directly specified in kindIconName
        if let mainKind = raw as? MainKindsModel {
            let rawIcon: String? = mainKind.kindIconName
            if let icon = rawIcon {
                let iconName = icon.trimmingCharacters(in: .whitespacesAndNewlines)
                if !iconName.isEmpty, UIImage(systemName: iconName) != nil {
                    return iconName
                }
            }
        }

        // 3. Final safe fallback
        return "pawprint.fill"
    }
}

enum HomePriorityDestination {
    case shop
    case food
    case advertisements
    case veterinary
    case pharmacy
    case services
    case petProfile
    case adopt
}

struct HomePriorityAction: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let systemImage: String
    let accent: UIColor
    let destination: HomePriorityDestination
}

enum HomeCardKind {
    case accessory
    case food
    case medicine
    case advertisement
    case service
    case buyAgain
}

struct HomeCardModel: Identifiable {
    let id: String
    let kind: HomeCardKind
    let context: PPCellContext
    let viewModel: PPUniversalCellViewModel
    var productFacts: HomeProductFacts? = nil

    /// IDs from different Firestore collections may have the same string value.
    var shelfID: String {
        switch kind {
        case .advertisement: return "ad-" + id
        case .service: return "service-" + id
        case .accessory, .food, .medicine, .buyAgain: return "inventory-" + id
        }
    }
}

struct HomeOrderModel: Identifiable {
    let id: String
    let reference: String
    let statusKey: String
    let statusTitle: String
    let statusHint: String
    let symbol: String
    let progress: Double
    let itemCount: Int
    let amount: String
    let previewImageURLs: [String]
    let raw: NSObject
    var includesReview: Bool = false
}

enum HomeSectionID: String, Hashable {
    case currentOrder
    case buyAgain
    case recommendations
    case accessories
    case advertisements
    case food
    case medicines
    case nearbyAdvertisements
    case services
}

enum HomeSectionRenderState {
    case loading
    case content([HomeCardModel])
    // Every valid candidate was claimed by an earlier, visible section.
    case alreadyShown
    case empty(title: String, message: String, actionTitle: String?)
    case failed(title: String, message: String, retryTitle: String)
}

struct HomeSectionModel: Identifiable {
    let id: Int
    let kind: HomeSectionID
    let title: String
    let subtitle: String?
    let seeAllTitle: String?
    let rawConfigSectionID: Int
    let state: HomeSectionRenderState
    var showsRetryWithContent = false

    var hasPreviewCards: Bool {
        if case let .content(cards) = state { return !cards.isEmpty }
        return false
    }

    var isDirectory: Bool {
        switch state {
        case .empty, .alreadyShown: return true
        default: return false
        }
    }
}

struct HomeConfigSection: Identifiable {
    let id: Int
    let type: String
    let isVisible: Bool
    let metadata: [AnyHashable: Any]
}

struct HomeConfigModel {
    var sections: [HomeConfigSection]
    var titleViewMode: String
    var premiumCareVisible: Bool
    var novaFloatingVisible: Bool
    var backgroundGlowsFaded: Bool
    var pureLensVisible: Bool
    var useLivingCompanion: Bool = true
    var cameFromCache: Bool

    var orderedSectionIDs: [Int] {
        sections.map(\.id)
    }

    var visibleSectionIDs: Set<Int> {
        Set(sections.lazy.filter(\.isVisible).map(\.id))
    }

    static let fallback = HomeConfigModel(
        sections: [
            HomeConfigSection(id: 20, type: "PPHomeSectionPureLens", isVisible: true, metadata: [:]),
            HomeConfigSection(id: 15, type: "PPHomeSectionPremiumSearch", isVisible: true, metadata: [:]),
            HomeConfigSection(id: 17, type: "PPHomeSectionMarketplaceHero", isVisible: false, metadata: [:]),
            HomeConfigSection(id: 16, type: "PPHomeSectionProviderCategoryNav", isVisible: false, metadata: [:]),
            HomeConfigSection(id: 0, type: "PPHomeSectionHero", isVisible: true, metadata: [:]),
            HomeConfigSection(id: 5, type: "PPHomeSectionMainKinds", isVisible: true, metadata: [:]),
            HomeConfigSection(id: 9, type: "PPHomeSectionPremiumCare", isVisible: true, metadata: [:]),
            HomeConfigSection(id: 1, type: "PPHomeSectionQuickActions", isVisible: true, metadata: [:]),
            HomeConfigSection(id: 2, type: "PPHomeSectionCurrentOrders", isVisible: true, metadata: [:]),
            HomeConfigSection(id: 7, type: "PPHomeSectionAccessories", isVisible: true, metadata: [:]),
            HomeConfigSection(id: 18, type: "PPHomeSectionSuggestionAds", isVisible: true, metadata: [:]),
            HomeConfigSection(id: 19, type: "PPHomeSectionSuggestionAccessories", isVisible: true, metadata: [:]),
            HomeConfigSection(id: 6, type: "PPHomeSectionSuggestions", isVisible: true, metadata: [:]),
            HomeConfigSection(id: 4, type: "PPHomeSectionCarousel", isVisible: true, metadata: [:]),
            HomeConfigSection(id: 10, type: "PPHomeSectionLastFood", isVisible: true, metadata: [:]),
            HomeConfigSection(id: 21, type: "PPHomeSectionMedicines", isVisible: true, metadata: [:]),
            HomeConfigSection(id: 12, type: "PPHomeSectionAdsNearBy", isVisible: true, metadata: [:]),
            HomeConfigSection(id: 11, type: "PPHomeSectionNearbyServices", isVisible: true, metadata: [:]),
            HomeConfigSection(id: 13, type: "PPHomeSectionAdopt", isVisible: true, metadata: [:]),
            HomeConfigSection(id: 22, type: "PPHomeSectionCommunity", isVisible: true, metadata: [:]),
            HomeConfigSection(id: 14, type: "PPHomeSectionBuyAgain", isVisible: true, metadata: [:]),
            HomeConfigSection(id: 8, type: "PPHomeSectionPetProfile", isVisible: true, metadata: [:]),
            HomeConfigSection(id: 23, type: "PPHomeSectionSmartShortcuts", isVisible: true, metadata: [:]),
        ],
        titleViewMode: "location",
        premiumCareVisible: true,
        novaFloatingVisible: true,
        backgroundGlowsFaded: false,
        pureLensVisible: true,
        cameFromCache: false
    )

    func isVisible(_ rawSectionID: Int) -> Bool {
        visibleSectionIDs.contains(rawSectionID)
    }

    func section(withID rawSectionID: Int) -> HomeConfigSection? {
        sections.first { $0.id == rawSectionID }
    }
}

enum HomePromotionRecovery: String {
    case none, failed, retrying
}

struct HomeViewState {
    var phase: HomeScreenPhase
    var connectivity: HomeConnectivityState
    var languageCode: String
    var isRightToLeft: Bool
    var cartCount: Int
    var isUserLoggedIn: Bool
    var selectedMainKindID: Int?
    var marketplaceSignals: HomeMarketplaceSignals
    var selectedPetID: String?
    var location: HomeLocationModel
    var config: HomeConfigModel
    var heroPages: [HomeHeroPage]
    var promotionPages: [HomeHeroPage]
    var promotionRecovery: HomePromotionRecovery = .none
    var showsPromotionRecovery: Bool {
        promotionRecovery != .none && promotionPages.isEmpty && connectivity != .offline &&
            config.isVisible(PPHomeSectionRegistry.carousel)
    }
    var marketplaceHeroPage: HomeHeroPage?
    var selectedHeroIndex: Int
    var pets: [HomePetModel]
    var categories: [HomeCategoryModel]
    var priorityActions: [HomePriorityAction]
    var featuredOrder: HomeOrderModel?
    var sections: [HomeSectionModel]
    var hasStaleContent: Bool
    var bottomContentClearance: CGFloat
    // Same atomic snapshot as the rows; never a second whole-feed publication.
    var sectionDataRevisions: [Int: Int] = [:]

    static let initial = HomeViewState(
        phase: .coldLoading,
        connectivity: .online,
        languageCode: "ar",
        isRightToLeft: true,
        cartCount: 0,
        isUserLoggedIn: false,
        selectedMainKindID: nil,
        marketplaceSignals: HomeMarketplaceSignals(),
        selectedPetID: nil,
        location: HomeLocationModel(),
        config: .fallback,
        heroPages: [],
        promotionPages: [],
        marketplaceHeroPage: nil,
        selectedHeroIndex: 0,
        pets: [],
        categories: [],
        priorityActions: [],
        featuredOrder: nil,
        sections: [],
        hasStaleContent: false,
        bottomContentClearance: 8
    )
}
