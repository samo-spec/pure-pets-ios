import Foundation
import UIKit

enum PPAccessoryViewerL10n {
    private static let arabicIntegerFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "ar_QA")
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 0
        return formatter
    }()

    private static let englishIntegerFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_QA")
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 0
        return formatter
    }()

    private static let arabicDecimalFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "ar_QA")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 1
        formatter.maximumFractionDigits = 1
        return formatter
    }()

    private static let englishDecimalFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_QA")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 1
        formatter.maximumFractionDigits = 1
        return formatter
    }()

    static var locale: Locale {
        Locale(
            identifier: PPAccessoryViewerLegacyBridge.isRTL()
                ? "ar_QA"
                : "en_QA"
        )
    }

    @inline(__always)
    static func text(_ key: String) -> String {
        let localized = PPAccessoryViewerLegacyBridge.localizedText(
            key: key,
            fallback: key
        )
        return localized.isEmpty ? key : localized
    }

    static func formatted(
        _ key: String,
        _ arguments: CVarArg...
    ) -> String {
        String(
            format: text(key),
            locale: locale,
            arguments: arguments
        )
    }

    static func integer(_ value: Int) -> String {
        let formatter = PPAccessoryViewerLegacyBridge.isRTL()
            ? arabicIntegerFormatter
            : englishIntegerFormatter
        return formatter.string(from: NSNumber(value: value))
            ?? String(value)
    }

    /// Isolate backend names/units/codes without forcing Arabic or Latin content to mirror.
    static func isolated(_ value: String) -> String {
        "\u{2068}\(value)\u{2069}"
    }

    /// Locale-correct separator for short comma-joined phrases such as a
    /// VoiceOver label that appends a status to a value.
    static var listSeparator: String {
        PPAccessoryViewerLegacyBridge.isRTL() ? "، " : ", "
    }

    static func containsArabicScript(_ value: String) -> Bool {
        for scalar in value.unicodeScalars {
            let v = scalar.value
            if (0x0600...0x06FF).contains(v) ||
                (0x0750...0x077F).contains(v) ||
                (0x08A0...0x08FF).contains(v) ||
                (0xFB50...0xFDFF).contains(v) ||
                (0xFE70...0xFEFF).contains(v) {
                return true
            }
        }
        return false
    }

    static func containsLatinLetters(_ value: String) -> Bool {
        for scalar in value.unicodeScalars {
            let v = scalar.value
            if (65...90).contains(v) || (97...122).contains(v) {
                return true
            }
        }
        return false
    }

    /// Universal measurement/size codes (e.g. "XS", "XL", "250g", "2 kg", "500ml")
    /// remain valid in both locales, whereas prose words must match the active language.
    static func isUniversalCodeOrMeasurement(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !containsArabicScript(trimmed) else { return false }
        if !containsLatinLetters(trimmed) { return true }
        let upper = trimmed.uppercased()
        let sizes: Set<String> = ["XXS", "XS", "S", "M", "L", "XL", "XXL", "XXXL", "2XL", "3XL", "4XL"]
        if sizes.contains(upper) { return true }
        let hasDigit = trimmed.unicodeScalars.contains { CharacterSet.decimalDigits.contains($0) }
        return hasDigit && trimmed.count <= 16
    }

    static func strictlyLocalized(ar: String, en: String, canonical: String = "", fallback: String = "") -> String {
        let isRTL = PPAccessoryViewerLegacyBridge.isRTL()
        let cleanAr = ar.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanEn = en.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanCanonical = canonical.trimmingCharacters(in: .whitespacesAndNewlines)

        if isRTL {
            if !cleanAr.isEmpty && (containsArabicScript(cleanAr) || isUniversalCodeOrMeasurement(cleanAr)) {
                return cleanAr
            }
            if !cleanCanonical.isEmpty && (containsArabicScript(cleanCanonical) || isUniversalCodeOrMeasurement(cleanCanonical)) {
                return cleanCanonical
            }
            return fallback
        } else {
            if !cleanEn.isEmpty && !containsArabicScript(cleanEn) {
                return cleanEn
            }
            if !cleanCanonical.isEmpty && !containsArabicScript(cleanCanonical) {
                return cleanCanonical
            }
            return fallback
        }
    }

    static func decimal(_ value: Double) -> String {
        let formatter = PPAccessoryViewerLegacyBridge.isRTL()
            ? arabicDecimalFormatter
            : englishDecimalFormatter
        return formatter.string(from: NSNumber(value: value))
            ?? String(value)
    }
}

enum PPAccessoryViewerScreenPhase: Equatable {
    case loading
    case loaded
    case failed(message: String)
}

enum PPAccessoryViewerSectionPhase: Equatable {
    case idle
    case loading
    case loaded
    case empty
    case failed(message: String)
}

enum PPAccessoryViewerCartPhase: Equatable {
    case ready
    case processing
    case success
    case failed
}

enum PPAccessoryViewerCheckoutPhase: Equatable {
    case ready
    case preparingCart
    case openingPayment
    case routeFailed
}

enum PPAccessoryViewerLivePhase: Equatable {
    case current
    case refreshing
    case stale
    case deleted
}

enum PPAccessoryViewerStockNotificationPhase: Equatable {
    case idle
    case processing
    case success
    case failed
}

/// Error cases for the async ``PPAccessoryViewerStore/addToCartAsync()`` bridge.
enum PPAccessoryCartError: Error {
    case unavailable
    case outOfStock
    case offline
    case failed
}

struct PPAccessoryViewerMediaItem: Identifiable, Equatable {
    let id: String
    let imageURL: String?
    let videoURL: String?
    let blurHash: String?
    let isVideo: Bool

    static func items(from accessory: PetAccessory) -> [Self] {
        var seenIDs = Set<String>()
        let mapped = accessory.imageItems.compactMap { item -> Self? in
            guard let media = makeItem(from: item),
                  seenIDs.insert(media.id).inserted else {
                return nil
            }
            return media
        }
        if !mapped.isEmpty {
            return mapped
        }

        return accessory.imageURLsArray.compactMap { value -> Self? in
            let url = value.trimmingCharacters(in: .whitespacesAndNewlines)
            let stableID = "image:\(url)"
            guard !url.isEmpty, seenIDs.insert(stableID).inserted else {
                return nil
            }
            return Self(
                id: stableID,
                imageURL: url,
                videoURL: nil,
                blurHash: accessory.blurHash,
                isVideo: false
            )
        }
    }

    private static func makeItem(
        from item: PetImageItem
    ) -> Self? {
        let rawURL = item.url.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawVideoURL =
            item.videoURL?.trimmingCharacters(in: .whitespacesAndNewlines)
        let mediaType = item.mediaType.lowercased()
        let isVideo = item.isVideoMedia || mediaType.contains("video")
        let metadata = item.mediaMetadata ?? [:]
        let thumbnail =
            (metadata["thumbnail_url"] as? String) ??
            (metadata["thumbnailURL"] as? String) ??
            (metadata["thumbnailUrl"] as? String) ??
            (metadata["thumbnail"] as? String)
        let cleanThumbnail =
            thumbnail?.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedVideoURL: String? = {
            guard isVideo else { return nil }
            if let rawVideoURL, !rawVideoURL.isEmpty {
                return rawVideoURL
            }
            return rawURL.isEmpty ? nil : rawURL
        }()
        let resolvedImageURL: String? = {
            guard isVideo else {
                return rawURL.isEmpty ? nil : rawURL
            }
            if let cleanThumbnail, !cleanThumbnail.isEmpty {
                return cleanThumbnail
            }
            if !rawURL.isEmpty, rawURL != resolvedVideoURL {
                return rawURL
            }
            return nil
        }()

        guard resolvedImageURL != nil || resolvedVideoURL != nil else {
            return nil
        }
        let stableResource = resolvedVideoURL ?? resolvedImageURL ?? rawURL
        return Self(
            id: "\(isVideo ? "video" : "image"):\(stableResource)",
            imageURL: resolvedImageURL,
            videoURL: resolvedVideoURL,
            blurHash: item.blurHash ?? accessoryFallbackHash(item: item),
            isVideo: isVideo
        )
    }

    private static func accessoryFallbackHash(item: PetImageItem) -> String? {
        item.blurHash
    }
}

struct PPAccessoryViewerDetailItem: Identifiable, Equatable {
    let id: String
    let title: String
    let value: String
    let symbol: String
    let tone: PPAccessoryViewerDetailTone
}

enum PPAccessoryViewerDetailTone: Equatable {
    case sea
    case sun
    case coral
    case palm
    case ink
}

struct PPAccessoryViewerSnapshot {
    let accessory: PetAccessory
    let id: String
    let title: String
    let description: String
    let price: String
    let originalPrice: String
    let category: String
    let petKind: MainKindsModel?
    let subcategory: String
    let accessoryCategory: String
    let type: String
    let condition: String
    let stock: String
    let weight: String
    let size: String
    let location: String
    let createdDate: String
    let expiryDate: String
    let quantity: Int
    let discountPercent: Double?
    let discountAmount: Double?
    let isUsed: Bool
    let isOwnItem: Bool
    let isProviderMarketplace: Bool
    let isUnavailable: Bool
    let isBlocked: Bool
    let isDeleted: Bool
    let isDisabled: Bool
    let showsCart: Bool
    let media: [PPAccessoryViewerMediaItem]

    init(accessory: PetAccessory) {
        self.accessory = accessory
        id = accessory.accessoryID
        title = accessory.name.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        description = accessory.desc.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        price = PPAccessoryViewerLegacyBridge.formattedPrice(for: accessory)
        originalPrice =
            PPAccessoryViewerLegacyBridge.formattedOriginalPrice(
                for: accessory
            )
        petKind = PPAccessoryViewerLegacyBridge.petCheckKind(for: accessory)
        category =
            PPAccessoryViewerLegacyBridge.categoryName(for: accessory)
        subcategory =
            PPAccessoryViewerLegacyBridge.subcategoryName(for: accessory)
        accessoryCategory =
            PPAccessoryViewerLegacyBridge.accessoryCategoryName(
                for: accessory
            )
        type = PPAccessoryViewerLegacyBridge.typeName(for: accessory)
        condition =
            PPAccessoryViewerLegacyBridge.conditionName(for: accessory)
        stock = PPAccessoryViewerLegacyBridge.stockText(for: accessory)
        weight = PPAccessoryViewerLegacyBridge.weightText(for: accessory)
        size = PPAccessoryViewerLegacyBridge.sizeText(for: accessory)
        location =
            PPAccessoryViewerLegacyBridge.locationName(for: accessory)
        createdDate =
            PPAccessoryViewerLegacyBridge.createdDateText(for: accessory)
        expiryDate =
            PPAccessoryViewerLegacyBridge.expiryDateText(for: accessory)
        quantity = max(accessory.quantity, 0)
        discountPercent = accessory.discountPercent?.doubleValue
        discountAmount = accessory.discountAmount?.doubleValue
        isUsed = PPAccessoryViewerLegacyBridge.isUsed(accessory)
        isOwnItem = PPAccessoryViewerLegacyBridge.isOwn(accessory)
        isProviderMarketplace =
            PPAccessoryViewerLegacyBridge.isProviderMarketplace(accessory)
        isUnavailable =
            PPAccessoryViewerLegacyBridge.isUnavailable(accessory)
        isBlocked = accessory.isBlocked
        isDeleted = accessory.isDeleted
        isDisabled = accessory.isDisabled
        showsCart =
            PPAccessoryViewerLegacyBridge.shouldShowCart(for: accessory)
        media = PPAccessoryViewerMediaItem.items(from: accessory)
    }

    var displayTitle: String {
        title.isEmpty ? PPAccessoryViewerL10n.text("accessory_view_product_fallback") : title
    }

    // A seller's category is a prompt for a question, never evidence of fit.
    var petCheckQuestion: String {
        let name: String? = petKind?.kindName
        guard let name, !name.isEmpty else { return PPAccessoryViewerL10n.text("pet_check_generic") }
        return PPAccessoryViewerL10n.formatted("pet_check_species", PPAccessoryViewerL10n.isolated(name))
    }

    var petCheckAsset: String? {
        guard let petKind else { return nil }
        let english: String? = petKind.kindNameEn
        let arabic: String? = petKind.kindNameAr
        let key = (english ?? "").lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if ["rabbit", "rabbits", "bunny", "bunnies"].contains(key) ||
            ["أرانب", "ارانب", "الأرانب", "الارانب", "أرنب", "ارنب"].contains(arabic ?? "") {
            return "PetCheckRabbit"
        }
        // Use the app's category portraits when the catalog identifies one animal.
        switch key {
        case "cat", "cats": return "homeHeroCat"
        case "dog", "dogs": return "homeHeroDog"
        case "bird", "birds": return "homeHeroBird"
        case "fish": return "homeHeroFish"
        case "falcon", "falcons": return "homeHeroFalcon"
        case "horse", "horses": return "homeHeroHorse"
        case "camel", "camels": return "homeHeroCamel"
        case "turtle", "turtles": return "homeHeroTurtle"
        case "hamster", "hamsters": return "homeHeroHamster"
        case "sheep": return "homeHeroSheep"
        case "gazelle", "gazelles": return "homeHeroGazelle"
        case "monkey", "monkeys": return "homeHeroMonkey"
        case "sugar glider", "sugar gliders": return "homeHeroSugarGlider"
        default: return nil
        }
    }

    var petCheckArtworkURL: String? {
        guard let petKind else { return nil }
        let urls: [String?] = [petKind.heroImageUrl, petKind.kindImageUrl]
        return urls.compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
    }

    var comparisonAvailable: Bool {
        media.contains { !$0.isVideo && $0.imageURL != nil } &&
            media.contains { $0.isVideo && $0.videoURL != nil }
    }

    var hasDiscount: Bool {
        guard price != originalPrice else { return false }
        return (discountPercent ?? 0) > 0 || (discountAmount ?? 0) > 0
    }

    var hasReadinessFacts: Bool {
        !stock.isEmpty ||
            !condition.isEmpty ||
            !createdDate.isEmpty
    }

    var isFood: Bool {
        accessory.isFood
    }

    var isMedicine: Bool {
        accessory.isPetMedicine
    }

    var isAvailableForPurchase: Bool {
        !isUnavailable && quantity > 0
    }

    var canRequestStockNotification: Bool {
        !id.isEmpty &&
            quantity <= 0 &&
            !isBlocked &&
            !isDeleted &&
            !isDisabled &&
            accessory.showInAppMarket
    }

    var petFitDataGapText: String {
        if isFood {
            return PPAccessoryViewerL10n.text(
                "accessory_view_food_fit_gap"
            )
        }
        if isMedicine {
            return PPAccessoryViewerL10n.text(
                "accessory_view_medicine_fit_gap"
            )
        }
        return PPAccessoryViewerL10n.text(
            "accessory_view_accessory_fit_gap"
        )
    }

    var petFitDetails: [PPAccessoryViewerDetailItem] {
        var result: [PPAccessoryViewerDetailItem] = []

        if !category.isEmpty {
            result.append(
                PPAccessoryViewerDetailItem(
                    id: "fit-category",
                    title: PPAccessoryViewerL10n.text(
                        "accessory_view_pet_category"
                    ),
                    value: category,
                    symbol: "pawprint.fill",
                    tone: .coral
                )
            )
        }
        if !subcategory.isEmpty {
            result.append(
                PPAccessoryViewerDetailItem(
                    id: "fit-subcategory",
                    title: PPAccessoryViewerL10n.text(
                        "accessory_view_product_category"
                    ),
                    value: subcategory,
                    symbol: "square.grid.2x2.fill",
                    tone: .sea
                )
            )
        }
        if !accessoryCategory.isEmpty &&
            accessoryCategory != subcategory {
            result.append(
                PPAccessoryViewerDetailItem(
                    id: "fit-product-group",
                    title: PPAccessoryViewerL10n.text(
                        "accessory_view_product_group"
                    ),
                    value: accessoryCategory,
                    symbol: "tag.fill",
                    tone: .sun
                )
            )
        }
        if !weight.isEmpty {
            result.append(
                PPAccessoryViewerDetailItem(
                    id: "fit-weight",
                    title: PPAccessoryViewerL10n.text(
                        isFood || isMedicine
                            ? "accessory_view_pack_weight"
                            : "accessory_view_size_weight"
                    ),
                    value: weight,
                    symbol: "scalemass.fill",
                    tone: .ink
                )
            )
        }
        if !size.isEmpty {
            result.append(
                PPAccessoryViewerDetailItem(
                    id: "fit-size",
                    title: PPAccessoryViewerL10n.text("accessory_view_size"),
                    value: size,
                    symbol: "ruler.fill",
                    tone: .palm
                )
            )
        }
        if !condition.isEmpty && !isFood && !isMedicine {
            result.append(
                PPAccessoryViewerDetailItem(
                    id: "fit-condition",
                    title: PPAccessoryViewerL10n.text("Condition"),
                    value: condition,
                    symbol: "checkmark.seal.fill",
                    tone: .palm
                )
            )
        }
        if !expiryDate.isEmpty && (isFood || isMedicine) {
            result.append(
                PPAccessoryViewerDetailItem(
                    id: "fit-expiry",
                    title: PPAccessoryViewerL10n.text("ExpiryDateTitle"),
                    value: expiryDate,
                    symbol: "calendar.badge.clock",
                    tone: .coral
                )
            )
        }

        return result
    }

    var details: [PPAccessoryViewerDetailItem] {
        var result = [
            PPAccessoryViewerDetailItem(
                id: "condition",
                title: PPAccessoryViewerL10n.text("Condition"),
                value: condition,
                symbol: "checkmark.seal.fill",
                tone: .palm
            )
        ]

        if !weight.isEmpty {
            result.append(
                PPAccessoryViewerDetailItem(
                    id: "weight",
                    title: PPAccessoryViewerL10n.text(
                        "accessory_view_size_weight"
                    ),
                    value: weight,
                    symbol: "scalemass.fill",
                    tone: .ink
                )
            )
        }
        if !type.isEmpty {
            result.append(
                PPAccessoryViewerDetailItem(
                    id: "accessory-kind",
                    title: PPAccessoryViewerL10n.text(
                        "accessory_view_kind"
                    ),
                    value: type,
                    symbol: "info.circle.fill",
                    tone: .sea
                )
            )
        }
        if quantity > 0 {
            result.append(
                PPAccessoryViewerDetailItem(
                    id: "remain-quantity",
                    title: PPAccessoryViewerL10n.text(
                        "accessory_view_remain_quantity"
                    ),
                    value: PPAccessoryViewerL10n.integer(quantity),
                    symbol: "archivebox.fill",
                    tone: .palm
                )
            )
        }
        if !subcategory.isEmpty {
            result.append(
                PPAccessoryViewerDetailItem(
                    id: "subcategory",
                    title: PPAccessoryViewerL10n.text(
                        "accessory_view_subkind"
                    ),
                    value: subcategory,
                    symbol: "square.grid.3x1.below.line.grid.1x2",
                    tone: .sea
                )
            )
        }
        if !location.isEmpty {
            result.append(
                PPAccessoryViewerDetailItem(
                    id: "location",
                    title: PPAccessoryViewerL10n.text("Location"),
                    value: location,
                    symbol: "mappin.and.ellipse",
                    tone: .sea
                )
            )
        }
        if !expiryDate.isEmpty {
            result.append(
                PPAccessoryViewerDetailItem(
                    id: "expiry",
                    title: PPAccessoryViewerL10n.text("ExpiryDateTitle"),
                    value: expiryDate,
                    symbol: "calendar.badge.clock",
                    tone: .coral
                )
            )
        }
        if !createdDate.isEmpty {
            result.append(
                PPAccessoryViewerDetailItem(
                    id: "listed",
                    title: PPAccessoryViewerL10n.text(
                        "accessory_view_listed_on"
                    ),
                    value: createdDate,
                    symbol: "calendar",
                    tone: .ink
                )
            )
        }
        return result.filter { !$0.value.isEmpty }
    }
}

struct PPAccessoryViewerOwner {
    let user: UserModel
    let name: String
    let avatarURL: String?
    let companyProfileImageURL: String?
    let phoneNumber: String?
    let isVerified: Bool
    let isChatAllowed: Bool
    let ratingValue: Double
    let reviewCount: Int

    init(user: UserModel, companyProfileImageURL: String? = nil, companyName: String? = nil) {
        self.user = user
        name = companyName ?? PPAccessoryViewerLegacyBridge.displayName(for: user)
        avatarURL = companyName == nil ? PPAccessoryViewerLegacyBridge.avatarURL(for: user) : nil
        let cleanCompanyImageURL =
            companyProfileImageURL?.trimmingCharacters(
                in: .whitespacesAndNewlines
            )
        self.companyProfileImageURL =
            cleanCompanyImageURL?.isEmpty == false ? cleanCompanyImageURL : nil
        phoneNumber = PPAccessoryViewerLegacyBridge.phoneNumber(for: user)
        isVerified = PPAccessoryViewerLegacyBridge.isVerified(user: user)
        isChatAllowed =
            PPAccessoryViewerLegacyBridge.isChatAllowed(for: user)
        ratingValue = min(max(user.providerRatingValue, 0), 5)
        reviewCount = max(user.providerReviewCount, 0)
    }

    var preferredAvatarURL: String? {
        companyProfileImageURL ?? avatarURL
    }

    var hasRating: Bool {
        ratingValue > 0 && reviewCount > 0
    }
}

struct PPAccessoryViewerSuggestion: Identifiable {
    let accessory: PetAccessory
    let id: String
    let title: String
    let price: String
    let subtitle: String
    let imageURL: String?
    let blurHash: String?
    let isAvailable: Bool

    init(accessory: PetAccessory) {
        self.accessory = accessory
        id = accessory.accessoryID
        title = accessory.name
        price =
            PPAccessoryViewerLegacyBridge.formattedPrice(for: accessory)
        let type =
            PPAccessoryViewerLegacyBridge.typeName(for: accessory)
        let condition =
            PPAccessoryViewerLegacyBridge.conditionName(for: accessory)
        subtitle = [type, condition]
            .filter { !$0.isEmpty }
            .joined(separator: " • ")
        let firstMedia =
            PPAccessoryViewerMediaItem.items(from: accessory).first
        imageURL = firstMedia?.imageURL
        blurHash = firstMedia?.blurHash ?? accessory.blurHash
        isAvailable =
            !PPAccessoryViewerLegacyBridge.isUnavailable(accessory) &&
            accessory.quantity > 0
    }
}


/// Option value in a customer product viewer.
struct PPAccessoryViewerOptionValue: Identifiable, Equatable {
    let id: String
    let canonicalValue: String
    let nameAr: String
    let nameEn: String
    let sortOrder: Int
    let hex: String?
    let unit: String?

    init(
        id: String,
        canonicalValue: String = "",
        nameAr: String = "",
        nameEn: String = "",
        sortOrder: Int = 0,
        hex: String? = nil,
        unit: String? = nil
    ) {
        self.id = id.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let cleanCanonical = canonicalValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanEn = nameEn.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanAr = nameAr.trimmingCharacters(in: .whitespacesAndNewlines)
        self.canonicalValue = cleanCanonical.isEmpty ? (cleanEn.isEmpty ? id : cleanEn) : cleanCanonical
        self.nameAr = cleanAr.isEmpty ? self.canonicalValue : cleanAr
        self.nameEn = cleanEn.isEmpty ? self.canonicalValue : cleanEn
        self.sortOrder = sortOrder
        var cleanHex = hex?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if let h = cleanHex, !h.isEmpty {
            cleanHex = h.hasPrefix("#") ? h : "#" + h
        }
        self.hex = (cleanHex?.isEmpty == false) ? cleanHex : nil
        self.unit = unit?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    init?(dictionary: [String: Any]) {
        guard let rawId = dictionary["id"] as? String,
              case let id = rawId.trimmingCharacters(in: .whitespacesAndNewlines),
              !id.isEmpty else { return nil }

        let canonical = (dictionary["canonicalValue"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let displayName = dictionary["displayName"] as? [String: Any]
        let ar = (displayName?["ar"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let en = (displayName?["en"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let metadata = dictionary["metadata"] as? [String: Any]
        let hex = metadata?["hex"] as? String
        let unit = metadata?["unit"] as? String

        let order: Int
        if let o = dictionary["sortOrder"] as? Int {
            order = o
        } else if let o = dictionary["sortOrder"] as? NSNumber {
            order = o.intValue
        } else {
            order = 0
        }

        self.init(
            id: id,
            canonicalValue: canonical,
            nameAr: ar,
            nameEn: en,
            sortOrder: order,
            hex: hex,
            unit: unit
        )
    }

    var localizedName: String {
        PPAccessoryViewerL10n.strictlyLocalized(
            ar: nameAr,
            en: nameEn,
            canonical: canonicalValue,
            fallback: PPAccessoryViewerL10n.isUniversalCodeOrMeasurement(id) ? id.uppercased() : ""
        )
    }

    var accessibilityName: String {
        let name = localizedName
        if let unit, !unit.isEmpty {
            return "\(name) (\(unit))"
        }
        return name
    }

    /// Text shown on a selector control.
    ///
    /// Never carries the unit in parentheses. The viewer used to print
    /// ``accessibilityName`` on screen, which rendered values the seller had
    /// already spelled out as "250g (g)".
    var displayName: String {
        localizedName
    }

    /// Unit rendered as a subordinate line under ``displayName``, and only when
    /// the value itself is a bare quantity. A value that already spells its own
    /// unit must not repeat it.
    var unitLabel: String? {
        guard let unit, !unit.isEmpty else { return nil }
        let name = localizedName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        let digits = CharacterSet.decimalDigits
        let separators = CharacterSet(charactersIn: " .,٫٬-/×x")
        var sawDigit = false
        for scalar in name.unicodeScalars {
            if digits.contains(scalar) {
                sawDigit = true
                continue
            }
            guard separators.contains(scalar) else { return nil }
        }
        return sawDigit ? unit : nil
    }

    /// Value text for compact summaries. The unit is appended only when the value
    /// is a bare quantity, so a summary never reads "250g (g)".
    var summaryName: String {
        if let unitLabel {
            return "\(displayName) \(unitLabel)"
        }
        return displayName
    }

    func matches(_ query: String) -> Bool {
        [nameAr, nameEn, canonicalValue, unit ?? ""].contains {
            $0.localizedStandardContains(query)
        }
    }

    var isColor: Bool {
        guard let hex = hex else { return false }
        return !hex.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var swatchComponents: (red: Double, green: Double, blue: Double)? {
        guard let hex = hex else { return nil }
        let cleaned = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard cleaned.count == 6, let value = UInt64(cleaned, radix: 16) else {
            return nil
        }
        return (
            red: Double((value & 0xFF0000) >> 16) / 255.0,
            green: Double((value & 0x00FF00) >> 8) / 255.0,
            blue: Double(value & 0x0000FF) / 255.0
        )
    }
}

/// Option definition axis (e.g. Color, Size, Weight).
struct PPAccessoryViewerOptionDefinition: Identifiable, Equatable {
    let id: String
    let key: String
    let nameAr: String
    let nameEn: String
    let sortOrder: Int
    let values: [PPAccessoryViewerOptionValue]

    init(
        id: String,
        key: String = "",
        nameAr: String = "",
        nameEn: String = "",
        sortOrder: Int = 0,
        values: [PPAccessoryViewerOptionValue] = []
    ) {
        self.id = id.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let cleanKey = key.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self.key = cleanKey.isEmpty ? self.id : cleanKey
        self.nameAr = nameAr.trimmingCharacters(in: .whitespacesAndNewlines)
        self.nameEn = nameEn.trimmingCharacters(in: .whitespacesAndNewlines)
        self.sortOrder = sortOrder
        var seen = Set<String>()
        self.values = values.filter { !$0.id.isEmpty && seen.insert($0.id).inserted }.sorted { lhs, rhs in
            lhs.sortOrder == rhs.sortOrder ? lhs.id < rhs.id : lhs.sortOrder < rhs.sortOrder
        }
    }

    init?(dictionary: [String: Any]) {
        guard let rawId = dictionary["id"] as? String,
              case let id = rawId.trimmingCharacters(in: .whitespacesAndNewlines),
              !id.isEmpty else { return nil }

        let rawKey = (dictionary["key"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? id
        let displayName = dictionary["displayName"] as? [String: Any]
        let ar = (displayName?["ar"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let en = (displayName?["en"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        let order: Int
        if let o = dictionary["sortOrder"] as? Int {
            order = o
        } else if let o = dictionary["sortOrder"] as? NSNumber {
            order = o.intValue
        } else {
            order = 0
        }

        let rawValues = (dictionary["values"] as? [Any])?.compactMap { $0 as? [String: Any] } ?? []
        let values = rawValues.compactMap(PPAccessoryViewerOptionValue.init(dictionary:))

        self.init(
            id: id,
            key: rawKey,
            nameAr: ar,
            nameEn: en,
            sortOrder: order,
            values: values
        )
    }

    var localizedName: String {
        let keyLower = (key.isEmpty ? id : key).lowercased()
        let fallbackTitle: String = {
            switch keyLower {
            case "color", "colour": return PPAccessoryViewerL10n.text("Color")
            case "size": return PPAccessoryViewerL10n.text("Size")
            case "weight": return PPAccessoryViewerL10n.text("accessory_view_weight_label")
            default: return PPAccessoryViewerL10n.text("accessory_view_options_title")
            }
        }()
        return PPAccessoryViewerL10n.strictlyLocalized(
            ar: nameAr,
            en: nameEn,
            canonical: "",
            fallback: fallbackTitle
        )
    }

    var isColor: Bool {
        id == "color" || key == "color" || values.contains(where: \.isColor)
    }
}

/// Dynamic availability status for an option value in the customer selector.
///
/// The distinction between ``incompatible`` and ``notOffered`` is load bearing.
/// A value that no sellable variant carries can never be bought, so offering it
/// as a control would be a dead end. A value that exists on another combination
/// is genuinely buyable; the selector reaches it by adjusting the other axes,
/// which is what ``PPAccessoryViewerStore/selectOptionValue(optionId:valueId:)``
/// already does. Collapsing both into one state hid a real purchase path.
enum PPAccessoryViewerOptionValueStatus: Equatable {
    case selected
    case available
    case outOfStock
    /// Not available alongside the current selection, but reachable by changing
    /// one or more other axes.
    case incompatible
    /// No sellable variant in this family carries this value.
    case notOffered

    /// Whether the customer can act on this value at all.
    var isActionable: Bool {
        switch self {
        case .selected, .notOffered:
            return false
        case .available, .outOfStock, .incompatible:
            return true
        }
    }

    /// Whether this value belongs on the primary rail rather than the
    /// "not offered" drawer.
    var belongsOnPrimaryRail: Bool {
        self != .notOffered
    }
}

/// Whether the customer's option choices currently resolve to one sellable product.
///
/// The console header reads exactly this. Purchase gating stays with
/// ``PPAccessoryViewerStore/hasResolvedVariantOptions``; this only describes it.
enum PPAccessoryVariantConfigurationState: Equatable {
    /// A chosen combination is being resolved against the server.
    case resolving
    /// The selection maps to one sellable product.
    case confirmed
    /// One or more axes still need a value. Carries their localized names.
    case needsSelection(remaining: [String])
    /// The resolved combination cannot be bought.
    case unavailable
}

/// One sellable variant of a product family.
///
/// Supports generic multi-option families (contractVersion 3) and legacy
/// colour-only families (contractVersion 2).
struct PPAccessoryViewerVariant: Identifiable, Equatable {
    let id: String
    let productId: String
    let nameAr: String
    let nameEn: String
    var name: String {
        PPAccessoryViewerL10n.strictlyLocalized(ar: nameAr, en: nameEn)
    }
    let hex: String
    let sortOrder: Int
    let isDefault: Bool
    let isArchived: Bool
    let sku: String
    let barcode: String
    let price: Double?
    let compareAtPrice: Double?
    let primaryImageURL: String?
    let selectedOptions: [String: String]
    let combinationKey: String

    init?(projection: [String: Any]) {
        guard let rawProductId = projection["productId"] as? String,
              case let productId = rawProductId.trimmingCharacters(
                  in: .whitespacesAndNewlines
              ),
              !productId.isEmpty else { return nil }

        self.productId = productId

        // 1. Generic multi-option extraction
        var parsedOptions: [String: String] = [:]
        if let rawOpts = projection["selectedOptions"] as? [String: Any] {
            for (k, v) in rawOpts {
                if let str = v as? String {
                    let clean = str.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    if !clean.isEmpty {
                        parsedOptions[k.lowercased()] = clean
                    }
                }
            }
        }
        let combKey = (projection["combinationKey"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.combinationKey = combKey

        // 2. Legacy colour extraction fallback
        let color = projection["color"] as? [String: Any] ?? [:]
        let rawColorId = (color["id"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""

        if parsedOptions.isEmpty && !rawColorId.isEmpty {
            parsedOptions["color"] = rawColorId
        }
        self.selectedOptions = parsedOptions

        // A color is shared by multiple sizes. Sellable product identity is unique
        // across every axis and remains stable when display metadata changes.
        self.id = productId

        // Preserve both Arabic and English variant names so UI never mixes languages.
        let parsedAr = (color["nameAr"] as? String)?.trimmingCharacters(
            in: .whitespacesAndNewlines
        ) ?? ""
        let parsedEn = (color["nameEn"] as? String)?.trimmingCharacters(
            in: .whitespacesAndNewlines
        ) ?? ""
        self.nameAr = parsedAr
        self.nameEn = parsedEn

        self.hex = (color["hex"] as? String)?.trimmingCharacters(
            in: .whitespacesAndNewlines
        ).uppercased() ?? ""

        if let order = projection["sortOrder"] as? Int {
            sortOrder = order
        } else if let order = projection["sortOrder"] as? NSNumber {
            sortOrder = order.intValue
        } else {
            sortOrder = 0
        }

        isDefault = (projection["isDefault"] as? Bool) ?? false
        isArchived = (projection["isArchived"] as? Bool) ?? false
        sku = (projection["sku"] as? String)?.trimmingCharacters(
            in: .whitespacesAndNewlines
        ) ?? ""
        barcode = (projection["barcode"] as? String)?.trimmingCharacters(
            in: .whitespacesAndNewlines
        ) ?? ""

        if let p = projection["price"] as? Double {
            self.price = p
        } else if let p = projection["price"] as? NSNumber {
            self.price = p.doubleValue
        } else {
            self.price = nil
        }

        if let c = projection["compareAtPrice"] as? Double {
            self.compareAtPrice = c
        } else if let c = projection["compareAtPrice"] as? NSNumber {
            self.compareAtPrice = c.doubleValue
        } else {
            self.compareAtPrice = nil
        }

        let image = (projection["primaryImageURL"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        primaryImageURL = image.isEmpty ? nil : image
    }

    var swatchComponents: (red: Double, green: Double, blue: Double)? {
        let cleaned = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard cleaned.count == 6, let value = UInt64(cleaned, radix: 16) else {
            return nil
        }
        return (
            red: Double((value & 0xFF0000) >> 16) / 255.0,
            green: Double((value & 0x00FF00) >> 8) / 255.0,
            blue: Double(value & 0x0000FF) / 255.0
        )
    }
}
