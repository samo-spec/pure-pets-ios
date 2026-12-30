import Foundation

func PPPurchasedText(_ key: String) -> String {
    Language.get(key, alter: key) ?? key
}

var PPPurchasedLocale: Locale {
    Locale(identifier: Language.isRTL() ? "ar_QA" : "en_QA")
}

func PPPurchasedFormat(_ key: String, _ arguments: CVarArg...) -> String {
    String(format: PPPurchasedText(key), locale: PPPurchasedLocale, arguments: arguments)
}

func PPPurchasedNumber(_ value: Int) -> String {
    value.formatted(.number.locale(PPPurchasedLocale))
}

// MARK: - Order projection

enum PPPurchaseFilter: String, CaseIterable {
    case all, popular, food, accessories, health

    var titleKey: String {
        switch self {
        case .all: return "purchased_filter_all"
        case .popular: return "purchases_repeat"
        case .food: return "purchases_category_food"
        case .accessories: return "purchases_category_products"
        case .health: return "purchases_category_health"
        }
    }

    static func category(kind: Int?, text: String) -> Self {
        // AccessTypeFood and AccessTypePetMedicine have an authoritative category.
        if kind == 2 { return .food }
        if kind == 4 { return .health }
        let name = text.lowercased()
        let foods = ["طعام", "أكل", "غذاء", "وجبة", "دراي", "رطب", "مكافآت", "لحم", "دجاج", "سمك", "سالمون", "تونا", "حبوب", "حليب",
                     "food", "dry", "wet", "treat", "snack", "meat", "chicken", "fish", "salmon", "tuna", "kibble", "feed"]
        if foods.contains(where: { name.contains($0) }) { return .food }
        let care = ["علاج", "دواء", "صحة", "عناية", "فيتامين", "شامبو", "نظافة", "معقم", "قطرة", "مرهم", "بخاخ", "طبي", "براغيث", "ديدان",
                    "care", "health", "med", "vitamin", "shampoo", "hygiene", "spray", "drops", "vet", "flea", "tick", "supplement", "deworm"]
        return care.contains(where: { name.contains($0) }) ? .health : .accessories
    }
}

struct PPPurchaseRecord: Identifiable {
    let id: String
    var name: String
    var image: String
    var unitPrice: Double
    var latest: Date?
    var units: Int
    var count = 1
    var sellableID: String
    var variantID: String
    var optionsKey: String
    var options: String
    private var sku: String
    private var selections: [String: String]
    private(set) var mixedOptions = false

    init?(raw: Any, date: Date?) {
        let line = raw as? [String: Any] ?? [:]
        let sources = [line] + ["product", "item", "accessory", "snapshot"].compactMap { line[$0] as? [String: Any] }
        func read(_ keys: String...) -> String {
            for source in sources {
                for key in keys {
                    let text = (source[key] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    if !text.isEmpty { return text }
                }
            }
            return ""
        }
        func number(_ keys: String...) -> Double {
            for source in sources {
                for key in keys {
                    let value = (source[key] as? NSNumber)?.doubleValue ?? Double(source[key] as? String ?? "")
                    if let value, value.isFinite { return max(0, value) }
                }
            }
            return 0
        }
        let identifier = (raw as? String ?? read("id", "itemID", "productId", "productID"))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !identifier.isEmpty, identifier != ".", identifier != "..", !identifier.contains("/") else { return nil }
        id = identifier
        name = read("name", "title", "itemName", "productName")
        image = read("imageURL", "imageUrl", "image", "photo", "icon")
        unitPrice = number("price", "finalPrice", "unitPrice")
        latest = date
        units = max(1, Int(min(number("qty", "quantity", "count"), Double(Int32.max))))
        sellableID = read("sellableUnitId")
        variantID = read("variantId")
        optionsKey = read("variantCombinationKey")
        options = read("optionsSummary", "size")
        sku = read("sku")
        selections = sources.compactMap { $0["selectedOptions"] as? [String: String] }.first ?? [:]
    }

    mutating func merge(_ other: Self, sameOrder: Bool = false) {
        if !sameOrder { count += other.count }
        units += other.units
        let newer = (other.latest ?? .distantPast) > (latest ?? .distantPast)
        if newer || name.isEmpty, !other.name.isEmpty { name = other.name }
        if newer || image.isEmpty, !other.image.isEmpty { image = other.image }
        if newer || unitPrice == 0, other.unitPrice > 0 { unitPrice = other.unitPrice }
        if newer {
            latest = other.latest
            sellableID = other.sellableID
            variantID = other.variantID
            optionsKey = other.optionsKey
            options = other.options
            sku = other.sku
            selections = other.selections
            mixedOptions = other.mixedOptions
        } else if latest == other.latest {
            // Distinct variants can share one historic product ID. A tie has
            // no unique last choice, regardless of the order of the lines.
            if other.mixedOptions || sellableID != other.sellableID || variantID != other.variantID ||
                optionsKey != other.optionsKey || sku != other.sku || selections != other.selections ||
                options != other.options {
                mixedOptions = true
                options = ""
            }
        }
    }
}

struct PPPurchaseHistory {
    private(set) var orderCount = 0
    private var records: [String: PPPurchaseRecord] = [:]

    static func includes(status: String) -> Bool {
        let normalized = status.lowercased().split { $0 == " " || $0 == "-" || $0 == "_" }.joined(separator: "_")
        return !["abandoned", "cancelled", "canceled", "declined", "delivery_cancelled",
                 "delivery_delayed", "error", "expired", "failed", "payment_failed", "rejected", "voided"]
            .contains(where: { normalized.contains($0) })
    }

    mutating func append(status: String, items: [Any], date: Date?) {
        guard !items.isEmpty, Self.includes(status: status) else { return }
        orderCount += 1
        var inOrder: [String: PPPurchaseRecord] = [:]
        for raw in items {
            guard let entry = PPPurchaseRecord(raw: raw, date: date) else { continue }
            if inOrder[entry.id] == nil { inOrder[entry.id] = entry }
            else { inOrder[entry.id]?.merge(entry, sameOrder: true) }
        }
        for entry in inOrder.values {
            if records[entry.id] == nil { records[entry.id] = entry }
            else { records[entry.id]?.merge(entry) }
        }
    }

    var latestFirst: [PPPurchaseRecord] {
        records.values.sorted { lhs, rhs in
            if lhs.latest == rhs.latest { return lhs.id < rhs.id }
            return (lhs.latest ?? .distantPast) > (rhs.latest ?? .distantPast)
        }
    }

    static func searchKey(_ value: String) -> String {
        let folded = value.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                                   locale: Locale(identifier: "en_US_POSIX"))
        let unmarked = String(folded.unicodeScalars.filter { !CharacterSet.nonBaseCharacters.contains($0) })
        return unmarked.map { char -> String in
            if let number = char.wholeNumberValue { return String(number) }
            switch char {
            case "ـ": return ""
            case "أ", "إ", "آ": return "ا"
            case "ى": return "ي"
            default: return String(char)
            }
        }.joined()
    }
}

// MARK: - Current catalogue data

struct PPPurchasedProduct: Identifiable {
    let record: PPPurchaseRecord
    let accessory: PetAccessory?
    let name: String
    let image: String
    let detail: String
    let category: PPPurchaseFilter
    let lastOrder: String
    let cadence: String
    let readyForRefill: Bool
    let searchIndex: String
    let price: String
    let originalPrice: String

    var id: String { record.id }
    var availability: String? {
        guard let accessory else { return "purchases_loading_details" }
        guard accessory.accessoryID == id, !accessory.isDeleted, !accessory.isBlocked,
              !accessory.isDisabled, !accessory.variantIsArchived else { return "purchased_item_unavailable" }
        guard accessory.showInAppMarket else { return "purchased_item_hidden" }
        guard !accessory.isOutOfStock, accessory.quantity > 0 else { return "purchased_stock_out_of_stock" }
        return nil
    }

    // A product ID may survive a change in its sellable variant. Let the
    // viewer handle a fresh choice in that case; never add a sibling by guess.
    var requiresSelection: Bool {
        if record.mixedOptions { return true }
        guard let accessory else { return false }
        if !record.sellableID.isEmpty && record.sellableID != (accessory.sellableUnitId ?? accessory.variantId ?? id) { return true }
        if !record.variantID.isEmpty && record.variantID != (accessory.variantId ?? accessory.sellableUnitId ?? id) { return true }
        if !record.optionsKey.isEmpty && record.optionsKey != accessory.variantCombinationKey { return true }
        return accessory.variantCount > 1 && !accessory.isVariant &&
            (accessory.sellableUnitId ?? "").isEmpty && (accessory.variantCombinationKey ?? "").isEmpty
    }

    init(_ record: PPPurchaseRecord, accessory: PetAccessory?, formatter: DateFormatter, now: Date) {
        self.record = record
        self.accessory = accessory
        let currentName = accessory?.name.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        name = !currentName.isEmpty ? currentName :
            (record.name.isEmpty ? PPPurchasedText("purchased_item_unknown_product") : record.name)
        let currentImage = accessory?.imageURLsArray.first ?? ""
        image = currentImage.isEmpty ? record.image : currentImage
        let package = [accessory?.weightText, accessory?.size].compactMap { $0 }.first { !$0.isEmpty } ?? ""
        detail = [package, record.options == package ? "" : record.options].filter { !$0.isEmpty }.joined(separator: " · ")
        category = PPPurchaseFilter.category(kind: accessory?.accessKindType.rawValue, text: name + " " + (accessory?.desc ?? ""))
        lastOrder = record.latest.map { PPPurchasedFormat("purchased_cadence_last_date", formatter.string(from: $0)) } ?? ""
        cadence = record.count > 1 ? PPPurchasedFormat("purchased_cadence_times_format", record.count)
                                   : PPPurchasedText("purchased_cadence_once")
        let days = record.latest.flatMap { Calendar.current.dateComponents([.day], from: $0, to: now).day } ?? 0
        readyForRefill = record.count >= 3 || (record.count >= 2 && days >= 14)
        let terms = [name, record.name, accessory?.nameAr ?? "", accessory?.nameEn ?? "", detail,
                     PPPurchasedText(category.titleKey), PPPurchasedText("purchased_filter_" + category.rawValue), lastOrder]
        searchIndex = PPPurchaseHistory.searchKey(terms.joined(separator: " "))
        if let accessory {
            price = PPAccessoryViewerLegacyBridge.formattedPrice(for: accessory)
            originalPrice = accessory.price.doubleValue > accessory.finalPrice.doubleValue
                ? PPAccessoryViewerLegacyBridge.formattedOriginalPrice(for: accessory) : ""
        } else {
            price = record.unitPrice > 0
                ? PPPurchasedFormat("purchases_previous_price", PetAccessory.formatCurrency(NSNumber(value: record.unitPrice))) : ""
            originalPrice = ""
        }
    }
}
