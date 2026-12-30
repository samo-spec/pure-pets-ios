import Foundation
import UIKit

enum HomeModelAdapter {
    static func localized(_ key: String, fallback: String) -> String {
        let value = Language.get(key, alter: fallback) ?? fallback
        return value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? fallback
            : value
    }

    static func categories(from models: [NSObject]) -> [HomeCategoryModel] {
        models.compactMap { model in
            let presentation = PPHomeDataBridge.categoryPresentation(for: model)
            let identifier = presentation["id"] as? String ?? ""
            let numericID =
                (presentation["numericID"] as? NSNumber)?.intValue ?? 0
            let stableID = identifier.isEmpty ? "main-kind-\(numericID)" : identifier
            guard numericID > 0 else { return nil }

            let title = presentation["title"] as? String ?? ""
            let rawImageURL = presentation["imageURL"] as? String ?? ""
            let imageURL = rawImageURL.isEmpty ? nil : rawImageURL
            let rawHeroImageURL =
                presentation["heroImageURL"] as? String ?? ""
            let heroImageURL = rawHeroImageURL.isEmpty ? nil : rawHeroImageURL
            let rawCategoryIconURL =
                presentation["categoryIconURL"] as? String ?? ""
            let categoryIconURL = rawCategoryIconURL.isEmpty ? nil : rawCategoryIconURL
            let localImage = presentation["localImage"] as? UIImage
            let accent = presentation["accent"] as? UIColor ?? .ppPrimary

            return HomeCategoryModel(
                id: stableID,
                title: title.isEmpty
                    ? localized("home_pulse_category_fallback", fallback: "Pets")
                    : title,
                imageURL: imageURL,
                heroImageURL: heroImageURL,
                categoryIconURL: categoryIconURL,
                localImage: localImage,
                accent: accent,
                raw: model
            )
        }
    }

    static func pets(from profiles: [NSObject]) -> [HomePetModel] {
        var seen = Set<String>()
        return profiles.compactMap { profile in
            let presentation = PPHomeDataBridge.petPresentation(for: profile)
            let identifier = (presentation["id"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !identifier.isEmpty, seen.insert(identifier).inserted else { return nil }
            let rawImageURL = presentation["imageURL"] as? String ?? ""
            return HomePetModel(
                id: identifier,
                name: presentation["name"] as? String ?? "",
                breedOrCategory: presentation["context"] as? String ?? "",
                age: homeAge(for: profile),
                imageURL: rawImageURL.isEmpty ? nil : rawImageURL,
                categoryID:
                    (presentation["categoryID"] as? NSNumber)?.intValue ?? 0,
                isDefault:
                    (presentation["isDefault"] as? NSNumber)?.boolValue ?? false,
                raw: profile
            )
        }
    }

    private static let arabicAgeFormatter: DateComponentsFormatter = makeAgeFormatter(localeIdentifier: "ar")
    private static let englishAgeFormatter: DateComponentsFormatter = makeAgeFormatter(localeIdentifier: "en")

    private static func makeAgeFormatter(localeIdentifier: String) -> DateComponentsFormatter {
        let formatter = DateComponentsFormatter()
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: localeIdentifier)
        formatter.calendar = calendar
        formatter.allowedUnits = [.year, .month]
        formatter.unitsStyle = .full
        formatter.zeroFormattingBehavior = .dropAll
        formatter.maximumUnitCount = 2
        return formatter
    }

    /// Home never rewrites profile data or interprets a corrupt month value as
    /// a birth date. The generous ceiling includes long-lived species.
    static func homeAge(for object: NSObject) -> String {
        guard let profile = object as? PPPetProfile, profile.ageInMonths > 0 else { return "" }
        guard profile.ageInMonths <= 3_600 else {
            return localized("home_pet_age_review", fallback: "Review age in pet profile")
        }
        let formatter = Language.isRTL() ? arabicAgeFormatter : englishAgeFormatter
        let components = DateComponents(year: profile.ageInMonths / 12, month: profile.ageInMonths % 12)
        return isolated(formatter.string(from: components) ?? "")
    }

    /// Keep mixed Arabic/Latin names and values from reordering adjacent copy.
    static func isolated(_ value: String) -> String {
        "\u{2068}\(value)\u{2069}"
    }

    static func cards(
        from objects: [Any],
        context: PPCellContext,
        kind: HomeCardKind,
        limit: Int = 12,
        excluding identifiers: Set<String> = [],
        onExcluded: () -> Void = {},
        viewModelProvider: ((Any, PPCellContext) -> PPUniversalCellViewModel)? = nil
    ) -> [HomeCardModel] {
        var seen = Set<String>()
        var result: [HomeCardModel] = []
        for object in objects {
            guard result.count < limit else { break }
            // The legacy cell uses an object address when no document ID
            // exists. That fallback cannot identify an offer on a later load.
            let documentID: String?
            switch object {
            case let item as PetAccessory: documentID = item.accessoryID
            case let service as ServiceModel: documentID = service.serviceID
            case let ad as PetAd: documentID = ad.adID
            default: continue
            }
            let stableID = (documentID ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !stableID.isEmpty else { continue }
            guard !identifiers.contains(stableID) else {
                onExcluded()
                continue
            }
            guard seen.insert(stableID).inserted else { continue }
            let viewModel = viewModelProvider?(object, context)
                ?? PPHomeDataBridge.viewModel(object: object, context: context)
            result.append(
                HomeCardModel(
                    id: stableID,
                    kind: kind,
                    context: context,
                    viewModel: viewModel
                )
            )
        }
        return result
    }

    static func featuredOrder(from orders: [NSObject]) -> HomeOrderModel? {
        guard let order = PPHomeDataBridge.activeOrder(from: orders) else {
            return nil
        }
        let presentation = PPHomeDataBridge.orderPresentation(for: order)
        let identifier = (presentation["id"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !identifier.isEmpty else { return nil }
        return HomeOrderModel(
            id: identifier,
            reference: presentation["reference"] as? String ?? "",
            statusKey: presentation["statusKey"] as? String ?? "pending",
            statusTitle: presentation["statusTitle"] as? String ?? "",
            statusHint: presentation["statusHint"] as? String ?? "",
            symbol: presentation["symbol"] as? String ?? "shippingbox.fill",
            progress: presentation["progress"] as? Double ?? 0.16,
            itemCount: presentation["itemCount"] as? Int ?? 0,
            amount: presentation["amount"] as? String ?? "",
            previewImageURLs: presentation["images"] as? [String] ?? [],
            raw: order,
            includesReview: presentation["includesReview"] as? Bool ?? false
        )
    }

    static func config(
        sections: [[AnyHashable: Any]],
        titleViewMode: String,
        premiumCareVisible: Bool,
        novaFloatingVisible: Bool,
        backgroundGlowsFaded: Bool,
        pureLensVisible: Bool,
        useLivingCompanion: Bool = true,
        fromCache: Bool
    ) -> HomeConfigModel {
        var seen = Set<Int>()
        var resolvedSections: [HomeConfigSection] = []
        for row in sections {
            guard let identifier = (row["id"] as? NSNumber)?.intValue,
                  identifier >= 0,
                  seen.insert(identifier).inserted
            else {
                continue
            }
            let configuredVisibility =
                (row["visible"] as? NSNumber)?.boolValue ?? true
            let isVisible = configuredVisibility
            resolvedSections.append(
                HomeConfigSection(
                    id: identifier,
                    type: row["type"] as? String ?? "",
                    isVisible: isVisible,
                    metadata: row
                )
            )
        }

        if resolvedSections.isEmpty {
            resolvedSections = HomeConfigModel.fallback.sections.map { section in
                HomeConfigSection(
                    id: section.id,
                    type: section.type,
                    isVisible: section.isVisible && (section.id != 9 || premiumCareVisible),
                    metadata: section.metadata
                )
            }
        }

        let resolvedTitleMode = ["location", "search"].contains(titleViewMode)
            ? titleViewMode
            : "location"
        return HomeConfigModel(
            sections: resolvedSections,
            titleViewMode: resolvedTitleMode,
            premiumCareVisible: premiumCareVisible,
            novaFloatingVisible: novaFloatingVisible,
            backgroundGlowsFaded: backgroundGlowsFaded,
            pureLensVisible: pureLensVisible,
            useLivingCompanion: useLivingCompanion,
            cameFromCache: fromCache
        )
    }

    static func orderItemIDs(
        from orders: [NSObject],
        limit: Int = 8
    ) -> [String] {
        PPHomeDataBridge.buyAgainAccessoryIDs(from: orders, limit: limit)
    }

    static func selectedCategoryID(
        persistedID: Int?,
        initialID: Int?,
        categories: [HomeCategoryModel]
    ) -> Int? {
        let validIDs = Set(categories.map { mainKindID($0.raw) })
        if let initialID, initialID > 0, validIDs.contains(initialID) {
            return initialID
        }
        if let persistedID, persistedID > 0, validIDs.contains(persistedID) {
            return persistedID
        }
        return nil
    }

    static func mainKindID(_ model: NSObject) -> Int {
        // ID-only scans run while resolving every category rail and hero.
        // Avoid constructing a display model and validating three media URLs.
        (model as? MainKindsModel)?.id ?? 0
    }

    static func mainKindTitle(_ model: NSObject) -> String {
        let presentation = PPHomeDataBridge.categoryPresentation(for: model)
        let title = (presentation["title"] as? String ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty
            ? localized("home_pulse_category_fallback", fallback: "Pets")
            : title
    }

    private static func objectValue(_ object: NSObject, key: String) -> Any? {
        guard object.responds(to: NSSelectorFromString(key)) else { return nil }
        return object.value(forKey: key)
    }

    private static func stringValue(_ object: NSObject, key: String) -> String {
        optionalStringValue(object, key: key) ?? ""
    }

    private static func optionalStringValue(
        _ object: NSObject,
        key: String
    ) -> String? {
        guard let value = objectValue(object, key: key) else { return nil }
        if let string = value as? String {
            let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        if let number = value as? NSNumber {
            return number.stringValue
        }
        return nil
    }

    private static func integerValue(_ object: NSObject, key: String) -> Int {
        if let number = objectValue(object, key: key) as? NSNumber {
            return number.intValue
        }
        return 0
    }
}
