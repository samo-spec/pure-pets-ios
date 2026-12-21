import Foundation
import UIKit

enum PPServiceViewerL10n {
    static var locale: Locale {
        Locale(identifier: Language.isRTL() ? "ar_QA" : "en_QA")
    }

    @inline(__always)
    static func text(_ key: String, fallback: String = "") -> String {
        Language.get(key, alter: fallback) ?? fallback
    }

    static func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: text(key), locale: locale, arguments: arguments)
    }

    static func number(_ value: Double, decimals: Int = 0) -> String {
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = decimals
        formatter.maximumFractionDigits = decimals
        return formatter.string(from: NSNumber(value: value)) ?? ""
    }

    static func date(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.dateStyle = .medium
        return formatter.string(from: date)
    }

    static func startDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    static func price(_ service: ServiceModel) -> String {
        guard service.price.isFinite, service.price >= 0 else {
            return text("not available", fallback: "Not available")
        }
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .currency
        let currency = (service.currency ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        formatter.currencyCode = currency.count == 3 ? currency.uppercased() : "QAR"
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        return formatter.string(from: NSNumber(value: service.price)) ?? ""
    }
}

public struct PPServiceViewerReviewItem: Identifiable, Equatable {
    public let id: String
    public let userName: String
    public let userAvatarURL: String?
    public let rating: Int
    public let text: String
    public let date: String
    public let createdAt: Date?
    public let userID: String

    public init(
        id: String,
        userName: String,
        userAvatarURL: String?,
        rating: Int,
        text: String,
        date: String,
        createdAt: Date? = nil,
        userID: String = ""
    ) {
        self.id = id
        self.userName = userName
        self.userAvatarURL = userAvatarURL
        self.rating = min(max(rating, 1), 5)
        self.text = text
        self.date = date
        self.createdAt = createdAt
        self.userID = userID
    }
}

// Only these public service fields are rendered. Staff metadata, owner details
// and contact eligibility keep their existing, separate sources.
struct PPServiceCustomerInfo: Equatable {
    struct Fact: Equatable {
        let label: String
        let value: String
    }

    struct Question: Equatable, Identifiable {
        let id: Int
        let question: String
        let answer: String
    }

    let audience: String
    let specialties: [String]
    let priceUnit: String
    let facts: [Fact]
    let included: [String]
    let notes: [Fact]
    let questions: [Question]
    let photos: [String]

    private static let species = Set([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 13])

    private static func clean(_ raw: Any?) -> String {
        (raw as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func distinct(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
    }

    private static func kinds(_ service: ServiceModel) -> String {
        if service.isAllCategories {
            return service.hasImplicitAnimalScope ? "" : PPServiceViewerL10n.text("ppsvc_animals")
        }
        var ids = (service.petMainCategoryIDs ?? []).map(\.intValue).filter { $0 > 0 }
        if ids.isEmpty && service.petMainKindID > 0 { ids = [service.petMainKindID] }
        guard !ids.isEmpty else { return "" }
        let taxonomy = MainKindsArrayManager.shared().visibleMainKindsSnapshot()
        let ar = Language.isRTL()
        let names = ids.map { id -> String in
            if let kind = taxonomy.first(where: { $0.id == id }) {
                let preferred = clean(kind.value(forKey: ar ? "KindNameAr" : "KindNameEn"))
                if !preferred.isEmpty { return preferred }
                let other = clean(kind.value(forKey: ar ? "KindNameEn" : "KindNameAr"))
                if !other.isEmpty { return other }
            }
            return species.contains(id) ? PPServiceViewerL10n.text("ppsvc_kind_\(id)") : ""
        }
        return distinct(names).joined(separator: ar ? "، " : ", ")
    }

    // Presets in older listings are stored as localized display names.
    // Resolve only exact matches, leaving all custom labels as entered.
    private static let presetKeys: [String: String] = {
        var keys: [String: String] = [:]
        for lang in ["ar", "en"] {
            guard let path = Bundle.main.path(forResource: lang, ofType: "lproj"),
                  let bundle = Bundle(path: path) else { continue }
            for name in ["general", "training", "grooming", "bathing", "hotel", "walking",
                         "vet_care", "nails_ears", "taxi", "nutrition"] {
                let key = "ppsvc_specialty_" + name
                let value = bundle.localizedString(forKey: key, value: nil, table: nil)
                if value != key { keys[value.lowercased()] = key }
            }
        }
        return keys
    }()

    private static func specialtyNames(_ service: ServiceModel) -> [String] {
        for list in [service.targetCategories ?? [], service.categories ?? [], [service.category]] {
            let values = distinct(list.map { value -> String in
                let label = clean(value)
                if let key = presetKeys[label.lowercased()] { return PPServiceViewerL10n.text(key) }
                return label
            })
            if !values.isEmpty { return values }
        }
        return []
    }

    init(_ service: ServiceModel) {
        let raw = service.extraFields["serviceDetailsV1"] as? [String: Any] ?? [:]
        func text(_ field: String) -> String { Self.clean(raw[field]) }
        func list(_ field: String) -> [String] {
            Self.distinct((raw[field] as? [Any] ?? []).prefix(100).map { Self.clean($0) })
        }
        func labels(_ field: String, _ options: [String]) -> String {
            let selected = Set(list(field))
            return options.filter { selected.contains($0) }
                .map { PPServiceViewerL10n.text("ppsvc_" + $0) }
                .joined(separator: Language.isRTL() ? "، " : ", ")
        }
        audience = Self.kinds(service)
        specialties = Self.specialtyNames(service)
        let unit = text("unit")
        priceUnit = ["session", "animal", "package"].contains(unit)
            ? PPServiceViewerL10n.text("ppsvc_" + unit) : ""
        var rows: [Fact] = []
        if let duration = raw["durationMinutes"] as? NSNumber,
           CFGetTypeID(duration) != CFBooleanGetTypeID(),
           duration.doubleValue.isFinite, duration.doubleValue > 0,
           duration.doubleValue.rounded() == duration.doubleValue {
            rows.append(Fact(label: "ppsvc_length", value: PPServiceViewerL10n.format(
                "ppsvc_minutes", PPServiceViewerL10n.number(duration.doubleValue))))
        }
        let values = [
            ("mode", labels("modes", ["home", "onsite", "online"])),
            ("area", text("area")),
            ("days", labels("days", ["sun", "mon", "tue", "wed", "thu", "fri", "sat"])),
            ("hours", text("hours")), ("ages", text("ages")), ("sizes", text("sizes"))
        ]
        for (name, value) in values where !value.isEmpty {
            rows.append(Fact(label: "ppsvc_" + name, value: value))
        }
        facts = rows
        included = list("included")
        notes = ["preparation", "experience", "cancellation"].compactMap { key -> Fact? in
            let value = text(key)
            return value.isEmpty ? nil : Fact(label: "ppsvc_" + key, value: value)
        }
        let pairs = (raw["faqs"] as? [Any] ?? []).compactMap { $0 as? [String: Any] }
        questions = pairs.prefix(100).enumerated().compactMap { index, entry -> Question? in
            let q = Self.clean(entry["question"])
            let a = Self.clean(entry["answer"])
            guard !q.isEmpty, !a.isEmpty else { return nil }
            return Question(id: index, question: q, answer: a)
        }
        let cover = Self.clean(service.imageURL)
        let gallery = (raw["photos"] as? [String] ?? []).map { Self.clean($0) }.filter { value in
            guard let url = URL(string: value) else { return false }
            return url.scheme?.lowercased() == "https" && url.host?.isEmpty == false &&
                url.user == nil && url.password == nil
        }
        var urls = Array(gallery.prefix(5))
        if let url = URL(string: cover), ["https", "http"].contains(url.scheme?.lowercased() ?? ""),
           url.host?.isEmpty == false, url.user == nil, url.password == nil {
            urls.insert(cover, at: 0)
        }
        var seen = Set<String>()
        photos = urls.filter { seen.insert($0).inserted }
    }
}

public struct PPServiceViewerSnapshot: Equatable {
    public let service: ServiceModel
    public let serviceID: String
    public let title: String
    public let desc: String
    public let price: String
    let info: PPServiceCustomerInfo
    public let category: String
    public let serviceTypeText: String
    public let imageURL: String?
    public let blurHash: String?
    public let isAvailable: Bool
    public let ratingValue: Double
    public let reviewCount: Int
    public let ownerID: String
    public let ownerName: String
    public let ownerAvatarURL: String?
    public let ownerPhone: String?
    public let ownerVerified: Bool
    public let ownerContactAllowed: Bool
    public let isLive: Bool
    public let isReviewable: Bool
    public let availableDateText: String?
    public let symbol: String

    public var hasImage: Bool {
        guard let imageURL, let url = URL(string: imageURL) else { return false }
        return ["https", "http"].contains(url.scheme?.lowercased() ?? "") &&
            !(url.host ?? "").isEmpty && url.user == nil && url.password == nil
    }

    public var hasContact: Bool {
        ownerContactAllowed && (ownerPhone ?? "").contains { ($0.wholeNumberValue ?? 10) < 10 }
    }

    public init(service: ServiceModel, owner: UserModel? = nil, ownerContactAllowed: Bool = true) {
        self.service = service
        self.serviceID = service.serviceID ?? ""
        let title = (service.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        self.title = title.isEmpty ? PPServiceViewerL10n.text("service_view_default_title") : title
        self.desc = (service.desc ?? service.descriptionText ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        self.price = PPServiceViewerL10n.price(service)
        let info = PPServiceCustomerInfo(service)
        self.info = info
        self.category = info.specialties.joined(separator: " • ")
        self.serviceTypeText = service.localizedTypeName() ?? ""
        self.imageURL = service.imageURL
        self.blurHash = service.blurHash
        self.isAvailable = service.isAvailable
        let rating = service.ratingValue?.doubleValue ?? 0
        self.ratingValue = rating.isFinite && (1...5).contains(rating) ? rating : 0
        self.reviewCount = max(0, service.reviewCount)
        self.ownerID = service.serviceOwnerID ?? ""
        let name = (owner?.bestDisplayName() ?? owner?.userName ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        self.ownerName = PPAccessoryViewerLegacyBridge.officialMarketplaceName(forUserID: service.serviceOwnerID)
            ?? (name.isEmpty ? PPServiceViewerL10n.text("service_view_owner") : name)
        self.ownerAvatarURL = owner?.userImageUrl?.absoluteString
        self.ownerPhone = ownerContactAllowed ? owner?.mobileNo : nil
        self.ownerVerified = owner?.isVerified ?? false
        self.ownerContactAllowed = owner != nil && ownerContactAllowed
        self.isLive = service.isLive()
        self.isReviewable = !service.isDeleted && !service.isBlocked && !service.isDisabled
            && !(service.serviceOwnerID ?? "").isEmpty
        if let date = service.availableDate, date > Date() {
            self.availableDateText = PPServiceViewerL10n.startDate(date)
        } else {
            self.availableDateText = nil
        }
        self.symbol = service.type == .grooming ? "scissors" : "pawprint"
    }
}
