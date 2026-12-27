//
//  PPNotificationsHubModels.swift
//  Pure Pets
//
//  SwiftUI replacement for the payload-normalisation layer that previously
//  lived as file-static C functions inside PPNotificationsHubViewController.m.
//  Every localisation key, precedence rule and fallback below is a 1:1 port of
//  the legacy behaviour — the inbox must keep rendering identical copy for
//  identical Firestore documents.
//

import Foundation
import SwiftUI
import UIKit
import FirebaseFirestore

// Shared by the hosted SwiftUI views and the UIKit agenda.
@objcMembers final class PPInboxPalette: NSObject {
    private static func adaptive(_ day: Int, _ night: Int) -> UIColor {
        UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? night : day
            return UIColor(red: CGFloat((hex >> 16) & 255) / 255,
                           green: CGFloat((hex >> 8) & 255) / 255,
                           blue: CGFloat(hex & 255) / 255, alpha: 1)
        }
    }
    static let canvas = adaptive(0xFAF5EE, 0x1D1916)
    static let card = adaptive(0xFFFFFF, 0x302622)
    static let honey = adaptive(0xFFE7B7, 0x563527)
    static let thread = adaptive(0x80501B, 0xFFCF9C)
    static let ink = adaptive(0x291D21, 0xFFF6EE)
    static let secondary = adaptive(0x65534A, 0xE3D2C8)
}

// MARK: - Metrics

enum PPHubMetrics {
    static let titleInset: CGFloat = 19
    static let trackInset: CGFloat = 14
    static let symbolSize: CGFloat = 19
    static let selectionDuration: Double = 0.22
    static let minimumContentHeight: CGFloat = 112

    /// The root tab controller owns the floating Command Deck clearance and
    /// raises visible list insets dynamically. Only the screen's intrinsic
    /// breathing room lives here so a measured deck can also shrink or hide
    /// without leaving a hole.
    static let listBaseBottomInset: CGFloat = PPSpace.md

    /// `PPTouchTargetMin` has no Swift design-system mirror.
    static let touchTargetMin: CGFloat = 44
}

// MARK: - Localisation

/// `kLang(key)` is a C macro and therefore invisible to Swift.
/// `Language.get(_:alter:)` already falls back to the key itself, so this
/// wrapper reproduces `kLang(...) ?: @""` exactly.
func PPHubText(_ key: String) -> String {
    Language.get(key, alter: nil) ?? key
}

func PPHubFormat(_ key: String, _ arguments: String...) -> String {
    var rendered = PPHubText(key)
    let escapedPercent = "\u{F000}"
    rendered = rendered.replacingOccurrences(of: "%%", with: escapedPercent)

    var consumed = Set<Int>()
    for (index, argument) in arguments.enumerated() {
        let positionalToken = "%\(index + 1)$@"
        if rendered.contains(positionalToken) {
            rendered = rendered.replacingOccurrences(of: positionalToken, with: argument)
            consumed.insert(index)
        }
    }

    for (index, argument) in arguments.enumerated() where !consumed.contains(index) {
        if let range = rendered.range(of: "%@") {
            rendered.replaceSubrange(range, with: argument)
            consumed.insert(index)
        }
    }

    let omitted = arguments.enumerated()
        .filter { !consumed.contains($0.offset) && !$0.element.isEmpty }
        .map(\.element)
    if !omitted.isEmpty {
        rendered += (rendered.isEmpty ? "" : " ") + omitted.joined(separator: " ")
    }

    return rendered.replacingOccurrences(of: escapedPercent, with: "%")
}

// MARK: - Typography

/// `GM` adds one point to every requested size (`Beiruti-Bold size + 1`), so the
/// literals below are the legacy sizes already resolved to their effective
/// value. Dynamic Type scaling replaces the `UIFontMetrics` calls.
enum PPHubTypography {
    /// Measure and render the same scaled face, including on iOS 15.
    static func headerFont(_ scaledSize: CGFloat) -> UIFont {
        UIFont(name: "Beiruti-Bold", size: scaledSize)
            ?? .systemFont(ofSize: scaledSize, weight: .bold)
    }

    static func width(of text: String, font: UIFont) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: font]).width)
    }

    static func rowTitle(isRead: Bool) -> Font {
        .custom(isRead ? "Beiruti-Medium" : "Beiruti-Bold", size: 17.5, relativeTo: .headline)
    }

    static func rowMeta() -> Font {
        .custom("Beiruti-Medium", size: 13, relativeTo: .caption)
    }

    static func stateTitle() -> Font {
        .custom("Beiruti-Bold", size: 21, relativeTo: .title2)
    }

    static func stateSubtitle() -> Font {
        .custom("Beiruti-Medium", size: 15, relativeTo: .subheadline)
    }

    static func stateAction() -> Font {
        .custom("Beiruti-Bold", size: 16, relativeTo: .headline)
    }
}

// MARK: - Inbox item

/// Value-type replacement for the legacy `PPNotificationInboxItem` class.
struct PPNotificationInboxItem: Identifiable, Equatable {
    let id: String
    let documentID: String
    let inboxOwnerUID: String
    let title: String
    let subtitle: String
    let categoryTitle: String
    let symbolName: String
    let accentColor: Color
    let timestamp: Date?
    let payload: [String: Any]
    var isRead: Bool

    static func == (lhs: PPNotificationInboxItem, rhs: PPNotificationInboxItem) -> Bool {
        lhs.id == rhs.id
            && lhs.documentID == rhs.documentID
            && lhs.inboxOwnerUID == rhs.inboxOwnerUID
            && lhs.title == rhs.title
            && lhs.subtitle == rhs.subtitle
            && lhs.categoryTitle == rhs.categoryTitle
            && lhs.symbolName == rhs.symbolName
            && lhs.timestamp == rhs.timestamp
            && lhs.isRead == rhs.isRead
    }
}

enum PPNotificationsInboxState: Equatable {
    case loading
    case content
    case empty
    case error
}

enum PPHubNotificationDestination {
    case reportReceipt
    case community(route: String, applicationID: String)
    case chat(threadID: String)
    case chats
    case order(orderID: String)
    case unavailable
}

// MARK: - Payload normalisation

/// Direct port of the `PPHub*` file-static helpers. Keeping them in one
/// namespace preserves the original resolution order, which is load bearing:
/// explicit localisation keys win, then per-language sibling keys, then nested
/// maps, then the type/status heuristics, then the raw server copy.
enum PPHubPayload {

    // MARK: Scalars

    static func trimmed(_ value: Any?) -> String {
        guard let string = value as? String else { return "" }
        return string.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func scalarString(_ value: Any?) -> String {
        let stringValue = trimmed(value)
        if !stringValue.isEmpty { return stringValue }

        if let number = value as? NSNumber {
            let formatter = NumberFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.minimumFractionDigits = 0
            formatter.maximumFractionDigits = 2
            return formatter.string(from: number) ?? number.stringValue
        }

        return ""
    }

    static func date(from value: Any?) -> Date? {
        if let date = value as? Date { return date }
        if let timestamp = value as? Timestamp { return timestamp.dateValue() }
        if let number = value as? NSNumber { return Date(timeIntervalSince1970: number.doubleValue) }
        return nil
    }

    static func boolean(_ value: Any?) -> Bool {
        if let bool = value as? Bool { return bool }
        if let number = value as? NSNumber { return number.boolValue }
        if let string = value as? String { return (string as NSString).boolValue }
        return false
    }

    static func safeDictionary(_ value: Any?) -> [String: Any] {
        value as? [String: Any] ?? [:]
    }

    static func firstString(in source: [String: Any], keys: [String]) -> String {
        for key in keys {
            let value = trimmed(source[key])
            if !value.isEmpty { return value }
        }
        return ""
    }

    static func firstScalar(in source: [String: Any], keys: [String]) -> String {
        for key in keys {
            let value = scalarString(source[key])
            if !value.isEmpty { return value }
        }
        return ""
    }

    private static func payloadLayers(_ payload: [String: Any]) -> [[String: Any]] {
        let safePayload = safeDictionary(payload)
        return [
            safePayload,
            safeDictionary(safePayload["meta"]),
            safeDictionary(safePayload["data"])
        ]
    }

    static func firstStringAcrossPayload(_ payload: [String: Any], keys: [String]) -> String {
        for source in payloadLayers(payload) {
            let value = firstString(in: source, keys: keys)
            if !value.isEmpty { return value }
        }
        return ""
    }

    static func firstScalarAcrossPayload(_ payload: [String: Any], keys: [String]) -> String {
        for source in payloadLayers(payload) {
            let value = firstScalar(in: source, keys: keys)
            if !value.isEmpty { return value }
        }
        return ""
    }

    static func stringEquals(_ lhs: String?, _ rhs: String) -> Bool {
        trimmed(lhs).compare(trimmed(rhs), options: .caseInsensitive) == .orderedSame
    }

    static func stringHasPrefix(_ value: String?, _ prefix: String) -> Bool {
        trimmed(value).range(of: prefix, options: [.caseInsensitive, .anchored]) != nil
    }

    // MARK: Identifiers

    static func orderID(from payload: [String: Any]) -> String {
        firstScalarAcrossPayload(
            payload,
            keys: ["orderId", "orderID", "parentOrderId", "parentOrderID"]
        )
    }

    static func threadID(from payload: [String: Any]) -> String {
        firstScalarAcrossPayload(
            payload,
            keys: ["conversationId", "conversationID", "threadID", "threadId", "chatId", "chatID"]
        )
    }

    static func routeValue(from payload: [String: Any]) -> String {
        firstStringAcrossPayload(payload, keys: ["route"]).lowercased()
    }

    static func applicationID(from payload: [String: Any]) -> String {
        firstScalarAcrossPayload(payload, keys: ["applicationId", "applicationID"])
    }

    /// The Objective-C chat router reads the root payload and meta, but not
    /// the nested data dictionary. Flatten only known routing fields so an
    /// inbox tap follows the same conversation ID precedence as AppDelegate.
    static func chatRoutingPayload(from payload: [String: Any]) -> [String: Any] {
        var normalized = payload
        let data = safeDictionary(payload["data"])
        let routingKeys = [
            "conversationId", "conversationID", "threadID", "threadId", "chatId", "chatID",
            "type", "notificationType", "eventType", "route"
        ]
        for key in routingKeys where scalarString(normalized[key]).isEmpty {
            if let value = data[key] {
                normalized[key] = value
            }
        }

        // Canonicalize to the exact ID selected by the inbox's root -> meta -> data precedence.
        let resolvedThreadID = threadID(from: payload)
        if !resolvedThreadID.isEmpty {
            normalized["conversationId"] = resolvedThreadID
        }
        return normalized
    }

    static func isChatNotification(
        _ payload: [String: Any],
        title: String = "",
        body: String = ""
    ) -> Bool {
        let typeCandidates = notificationTypeCandidates(payload)
        let hasChatType = typeCandidates.contains { $0 == "chat" || $0.hasPrefix("chat_") }
        let route = routeValue(from: payload)
        if !threadID(from: payload).isEmpty || hasChatType || route == "chat" {
            return true
        }

        let orderPrefixes = [
            "order", "customer_order", "customer_payment",
            "customer_delivery", "customer_fulfillment", "customer_stock"
        ]
        let hasOrderType = typeCandidates.contains { candidate in
            orderPrefixes.contains(where: { candidate.hasPrefix($0) })
        }
        let hasCommunityType = typeCandidates.contains("community")
        if !orderID(from: payload).isEmpty
            || hasOrderType
            || hasCommunityType
            || route == "order"
            || route == "orders"
            || route.hasPrefix("order_details")
            || route == "community"
            || route.hasPrefix("community/") {
            return false
        }

        let localizedChatCopy = [
            "New Message", "New message", "رسالة جديدة",
            PPHubText("New Message"), PPHubText("NewMessage")
        ]
        if localizedChatCopy.contains(where: { stringEquals(title, $0) }) {
            return true
        }
        return title.isEmpty && localizedChatCopy.contains(where: { stringEquals(body, $0) })
    }

    static func isOrderNotification(_ payload: [String: Any]) -> Bool {
        let route = routeValue(from: payload)
        let orderPrefixes = [
            "order", "customer_order", "customer_payment",
            "customer_delivery", "customer_fulfillment", "customer_stock"
        ]
        let hasOrderType = notificationTypeCandidates(payload).contains { candidate in
            orderPrefixes.contains(where: { candidate.hasPrefix($0) })
        }
        return !orderID(from: payload).isEmpty
            || hasOrderType
            || route == "order"
            || route == "orders"
            || route.hasPrefix("order_details")
    }

    static func destination(
        for payload: [String: Any],
        title: String,
        subtitle: String
    ) -> PPHubNotificationDestination {
        let route = routeValue(from: payload)
        let hasCommunityType = notificationTypeCandidates(payload).contains("community")
        let normalizedRoute = route.isEmpty && hasCommunityType ? "community" : route

        if route == "report_status" {
            return .reportReceipt
        }

        if normalizedRoute == "community" || normalizedRoute.hasPrefix("community/") {
            return .community(route: normalizedRoute, applicationID: applicationID(from: payload))
        }

        if isChatNotification(payload, title: title, body: subtitle) {
            let threadID = threadID(from: payload)
            return threadID.isEmpty ? .chats : .chat(threadID: threadID)
        }

        if isOrderNotification(payload) {
            let orderID = orderID(from: payload)
            return orderID.isEmpty ? .unavailable : .order(orderID: orderID)
        }

        return .unavailable
    }

    // MARK: Localised value lookup

    static func localizedValue(in source: [String: Any], arKeys: [String], enKeys: [String]) -> String {
        let isRTL = Language.isRTL()
        let primaryKeys = isRTL ? arKeys : enKeys
        let fallbackKeys = isRTL ? enKeys : arKeys
        let primary = firstString(in: source, keys: primaryKeys)
        if !primary.isEmpty { return primary }
        return firstString(in: source, keys: fallbackKeys)
    }

    static func localizedNestedValue(_ nestedValue: Any?) -> String {
        let dictionary = safeDictionary(nestedValue)
        if dictionary.isEmpty { return trimmed(nestedValue) }
        return localizedValue(
            in: dictionary,
            arKeys: ["ar", "arabic", "titleAr", "bodyAr", "valueAr", "textAr"],
            enKeys: ["en", "english", "titleEn", "bodyEn", "valueEn", "textEn"]
        )
    }

    // MARK: Audience filtering

    /// Pro/driver-only traffic must never surface in the consumer inbox.
    /// Audience and target-app fields may be nested in meta or data.
    static func isProviderOnlyNotification(_ payload: [String: Any]) -> Bool {
        let route = routeValue(from: payload)
        let typeValues = notificationTypeCandidates(payload)
        let targetAppID = firstStringAcrossPayload(
            payload,
            keys: ["targetApp", "targetAppId", "appId"]
        ).lowercased()
        let audience = firstStringAcrossPayload(payload, keys: ["audience"]).lowercased()
        let customerOrderID = orderID(from: payload)

        return targetAppID == "pro_ios"
            || audience == "delivery_providers"
            || typeValues.contains(where: { $0.hasPrefix("drivers_delivery_") || $0 == "provider_new_fulfillment" })
            || (route == "fulfillment_order" && customerOrderID.isEmpty)
    }

    // MARK: Order references

    static func orderReference(fromTitle title: String?) -> String {
        let safeTitle = trimmed(title)
        let prefix = "New Order "
        guard stringHasPrefix(safeTitle, prefix), safeTitle.count > prefix.count else { return "" }
        let index = safeTitle.index(safeTitle.startIndex, offsetBy: prefix.count)
        return trimmed(String(safeTitle[index...]))
    }

    static func orderReference(fromBody body: String?) -> String {
        let safeBody = trimmed(body)
        if safeBody.isEmpty { return "" }

        guard let regex = try? NSRegularExpression(pattern: "^\\s*(#[^\\s]+)\\s+", options: []) else {
            return ""
        }
        let range = NSRange(safeBody.startIndex..., in: safeBody)
        guard let match = regex.firstMatch(in: safeBody, options: [], range: range),
              match.numberOfRanges >= 2,
              let captured = Range(match.range(at: 1), in: safeBody) else { return "" }
        return String(safeBody[captured])
    }

    static func displayOrderReference(_ reference: String) -> String {
        let safeReference = trimmed(reference)
        if safeReference.isEmpty { return "" }
        if safeReference.hasPrefix("#") { return safeReference }
        return "#\(safeReference)"
    }

    static func bidiIsolate(_ value: String) -> String {
        let safeValue = trimmed(value)
        guard !safeValue.isEmpty else { return "" }
        return "\u{2068}\(safeValue)\u{2069}"
    }

    static func orderReference(fromPayload payload: [String: Any], meta: [String: Any]) -> String {
        let keys = ["orderReference", "orderNumber", "parentOrderNumber", "orderId", "orderID", "parentOrderId", "parentOrderID"]
        let metadataReference = firstScalar(in: meta, keys: keys)
        let reference = metadataReference.isEmpty
            ? firstScalarAcrossPayload(payload, keys: keys)
            : metadataReference
        return displayOrderReference(reference)
    }

    struct OrderSummary {
        let itemCount: String
        let amount: String
        let currency: String
    }

    static func parseOrderSummary(body: String?) -> OrderSummary? {
        let safeBody = trimmed(body)
        if safeBody.isEmpty { return nil }

        let pattern = "^\\s*(\\d+)\\s+item\\(s\\)\\s*•\\s*([0-9]+(?:\\.[0-9]+)?)\\s*([A-Za-z]+)\\s*$"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let range = NSRange(safeBody.startIndex..., in: safeBody)
        guard let match = regex.firstMatch(in: safeBody, options: [], range: range),
              match.numberOfRanges >= 4,
              let countRange = Range(match.range(at: 1), in: safeBody),
              let amountRange = Range(match.range(at: 2), in: safeBody),
              let currencyRange = Range(match.range(at: 3), in: safeBody) else { return nil }

        return OrderSummary(
            itemCount: String(safeBody[countRange]),
            amount: String(safeBody[amountRange]),
            currency: String(safeBody[currencyRange])
        )
    }

    // MARK: Type & status

    private static func notificationTypeCandidates(_ payload: [String: Any]) -> [String] {
        let keys = ["notificationType", "type", "key", "eventKey", "eventType"]
        var candidates: [String] = []
        for source in payloadLayers(payload) {
            for key in keys {
                let rawValue = firstString(in: source, keys: [key])
                let normalized = rawValue
                    .lowercased()
                    .replacingOccurrences(of: ".", with: "_")
                    .replacingOccurrences(of: "-", with: "_")
                if !normalized.isEmpty, !candidates.contains(normalized) {
                    candidates.append(normalized)
                }
            }
        }
        return candidates
    }

    static func notificationType(_ payload: [String: Any], _ meta: [String: Any]) -> String {
        let candidates = notificationTypeCandidates(payload)
        let genericTypes = ["notification", "update", "system", "general", "app_notification"]
        return candidates.first(where: { !genericTypes.contains($0) })
            ?? candidates.first
            ?? routeValue(from: payload)
    }

    static func notificationStatus(_ payload: [String: Any], _ meta: [String: Any]) -> String {
        firstStringAcrossPayload(
            payload,
            keys: ["status", "fulfillmentStatus", "toStatus", "paymentStatus", "deliveryStatus", "eventStatus"]
        )
        .lowercased()
        .replacingOccurrences(of: ".", with: "_")
        .replacingOccurrences(of: "-", with: "_")
    }

    private static func isOrderStatusType(_ type: String) -> Bool {
        type == "order_status"
            || type == "customer_order_status"
            || type == "customer_payment_status"
            || (type.hasPrefix("order") && type != "order_payment_status")
    }

    private static func orderFulfillmentSuffix(type: String, status: String) -> String {
        let supported = [
            "accepted", "rejected", "preparing", "ready", "delivery_requested",
            "delivery_assigned", "awaiting_handover", "handed_over", "completed",
            "cancelled", "failed", "returned"
        ]

        for prefix in ["order_fulfillment_", "customer_fulfillment_"] where type.hasPrefix(prefix) {
            let suffix = String(type.dropFirst(prefix.count))
            if supported.contains(suffix) { return suffix }
        }

        if type == "order_fulfillment"
            || type == "customer_fulfillment"
            || type == "customer_fulfillment_status" {
            return supported.contains(status) ? status : ""
        }
        return ""
    }

    static func orderFulfillmentTitleKey(type: String, status: String) -> String {
        let suffix = orderFulfillmentSuffix(type: type, status: status)
        return suffix.isEmpty ? "" : "notifications_inbox_order_fulfillment_\(suffix)_title"
    }

    static func orderFulfillmentBodyKey(type: String, status: String) -> String {
        let suffix = orderFulfillmentSuffix(type: type, status: status)
        return suffix.isEmpty ? "" : "notifications_inbox_order_fulfillment_\(suffix)_body"
    }

    // MARK: Customer delivery keys

    static func customerDeliveryTitleKey(
        type: String,
        rawTitle: String,
        rawBody: String,
        status: String = ""
    ) -> String {
        let eventType = (type == "customer_delivery" || type == "customer_delivery_status") && !status.isEmpty
            ? "customer_delivery_\(status)"
            : type
        if eventType == "customer_delivery_requested" || stringEquals(rawTitle, "Your Order Is Ready") {
            return "notifications_inbox_customer_delivery_requested_title"
        }
        if eventType == "customer_delivery_assigned" || stringEquals(rawTitle, "Delivery Partner Assigned") {
            return "notifications_inbox_customer_delivery_assigned_title"
        }
        if eventType == "customer_delivery_on_the_way" || stringEquals(rawTitle, "Your Order Is On the Way") {
            return "notifications_inbox_customer_delivery_on_the_way_title"
        }
        if eventType == "customer_delivery_delivered" || stringEquals(rawTitle, "Order Delivered") {
            return "notifications_inbox_customer_delivery_delivered_title"
        }
        if eventType == "customer_delivery_completed" || stringEquals(rawTitle, "Order Completed") {
            return "notifications_inbox_customer_delivery_completed_title"
        }
        if eventType == "customer_delivery_cancelled"
            || stringEquals(rawBody, "The delivery for your order has been cancelled. Please contact support if you need assistance.") {
            return "notifications_inbox_customer_delivery_update_title"
        }
        if eventType == "customer_delivery_failed"
            || stringEquals(rawBody, "We were unable to complete your delivery. Our team will review the order and update you shortly.") {
            return "notifications_inbox_customer_delivery_update_title"
        }
        if eventType == "customer_delivery_delayed"
            || stringEquals(rawBody, "Your delivery needs a little more time. Our team is reviewing the order and will update you shortly.") {
            return "notifications_inbox_customer_delivery_update_title"
        }
        return ""
    }

    static func customerDeliveryBodyKey(type: String, rawBody: String, status: String = "") -> String {
        let eventType = (type == "customer_delivery" || type == "customer_delivery_status") && !status.isEmpty
            ? "customer_delivery_\(status)"
            : type
        if eventType == "customer_delivery_requested"
            || stringEquals(rawBody, "Your order is packed and ready for shipment. A delivery partner will be assigned shortly.") {
            return "notifications_inbox_customer_delivery_requested_body"
        }
        if eventType == "customer_delivery_assigned"
            || stringEquals(rawBody, "A delivery partner has been assigned to your order and will collect it shortly.") {
            return "notifications_inbox_customer_delivery_assigned_body"
        }
        if eventType == "customer_delivery_on_the_way"
            || stringEquals(rawBody, "Your order has been collected and is now on its way to you.") {
            return "notifications_inbox_customer_delivery_on_the_way_body"
        }
        if eventType == "customer_delivery_delivered"
            || stringEquals(rawBody, "Your order has been delivered successfully. Thank you for choosing Pure Pets.") {
            return "notifications_inbox_customer_delivery_delivered_body"
        }
        if eventType == "customer_delivery_completed"
            || stringEquals(rawBody, "Your order has been completed successfully. Thank you for shopping with Pure Pets.") {
            return "notifications_inbox_customer_delivery_completed_body"
        }
        if eventType == "customer_delivery_cancelled"
            || stringEquals(rawBody, "The delivery for your order has been cancelled. Please contact support if you need assistance.") {
            return "notifications_inbox_customer_delivery_cancelled_body"
        }
        if eventType == "customer_delivery_failed"
            || stringEquals(rawBody, "We were unable to complete your delivery. Our team will review the order and update you shortly.") {
            return "notifications_inbox_customer_delivery_failed_body"
        }
        if eventType == "customer_delivery_delayed"
            || stringEquals(rawBody, "Your delivery needs a little more time. Our team is reviewing the order and will update you shortly.") {
            return "notifications_inbox_customer_delivery_delayed_body"
        }
        return ""
    }

    // MARK: Order status keys

    static func orderStatusTitleKey(type: String, status: String, rawTitle: String) -> String {
        if type == "order_payment_status" || stringEquals(rawTitle, "Cash Payment Collected | تم تحصيل الدفع") {
            return "notifications_inbox_order_cash_collected_title"
        }

        let isOrderStatus = isOrderStatusType(type)
        if (isOrderStatus && status == "paid") || stringEquals(rawTitle, "Payment Confirmed | تم تأكيد الدفع") {
            return "notifications_inbox_order_payment_confirmed_title"
        }
        if (isOrderStatus && status == "processing") || stringEquals(rawTitle, "Order Processing | جاري تجهيز الطلب") {
            return "notifications_inbox_order_processing_title"
        }
        if (isOrderStatus && status == "shipped") || stringEquals(rawTitle, "Order Shipped | تم شحن الطلب") {
            return "notifications_inbox_order_shipped_title"
        }
        if (isOrderStatus && status == "delivered") || stringEquals(rawTitle, "Order Delivered | تم تسليم الطلب") {
            return "notifications_inbox_order_delivered_title"
        }
        if (isOrderStatus && (status == "cancelled" || status == "canceled"))
            || stringEquals(rawTitle, "Order Cancelled | تم إلغاء الطلب") {
            return "notifications_inbox_order_cancelled_title"
        }
        if (isOrderStatus && status == "failed") || stringEquals(rawTitle, "Payment Failed | فشل الدفع") {
            return "notifications_inbox_order_failed_title"
        }
        return ""
    }

    static func orderStatusBodyFormatKey(type: String, status: String, rawTitle: String, rawBody: String) -> String {
        if type == "order_payment_status"
            || stringEquals(rawTitle, "Cash Payment Collected | تم تحصيل الدفع")
            || rawBody.contains("cash payment was collected successfully.") {
            return "notifications_inbox_order_cash_collected_body_format"
        }

        let isOrderStatus = isOrderStatusType(type)
        if (isOrderStatus && status == "paid")
            || stringEquals(rawTitle, "Payment Confirmed | تم تأكيد الدفع")
            || rawBody.contains("is confirmed and paid.") {
            return "notifications_inbox_order_payment_confirmed_body_format"
        }
        if (isOrderStatus && status == "processing")
            || stringEquals(rawTitle, "Order Processing | جاري تجهيز الطلب")
            || rawBody.contains("is now being prepared.") {
            return "notifications_inbox_order_processing_body_format"
        }
        if (isOrderStatus && status == "shipped")
            || stringEquals(rawTitle, "Order Shipped | تم شحن الطلب")
            || rawBody.contains("is on the way.") {
            return "notifications_inbox_order_shipped_body_format"
        }
        if (isOrderStatus && status == "delivered")
            || stringEquals(rawTitle, "Order Delivered | تم تسليم الطلب")
            || rawBody.contains("has been delivered.") {
            return "notifications_inbox_order_delivered_body_format"
        }
        if (isOrderStatus && (status == "cancelled" || status == "canceled"))
            || stringEquals(rawTitle, "Order Cancelled | تم إلغاء الطلب")
            || rawBody.contains("was cancelled.") {
            return "notifications_inbox_order_cancelled_body_format"
        }
        if (isOrderStatus && status == "failed")
            || stringEquals(rawTitle, "Payment Failed | فشل الدفع")
            || rawBody.contains("could not be completed.") {
            return "notifications_inbox_order_failed_body_format"
        }
        return ""
    }

    // MARK: Title & body resolution

    private static func partialDeliveryTitle(_ payload: [String: Any]) -> String? {
        // Other parcel events (such as a failed attempt) carry the same counts.
        // Preserve their own recovery copy and only replace delivery-success text.
        let deliveryTypes = ["customer_delivery_partial", "customer_delivery_delivered", "customer_delivery_completed"]
        guard notificationTypeCandidates(payload).contains(where: { deliveryTypes.contains($0) }) else { return nil }
        let flag = firstScalarAcrossPayload(payload, keys: ["isPartialDelivery"]).lowercased()
        guard flag == "true" || flag == "1",
              let arrived = Int(firstScalarAcrossPayload(payload, keys: ["arrivedCount"])),
              let total = Int(firstScalarAcrossPayload(payload, keys: ["fulfillmentCount"])),
              arrived > 0, arrived < total else { return nil }
        return String(format: PPHubText("order_parcels_delivered_format"), arrived, total)
    }

    static func localizedTitle(rawTitle: String, rawBody: String, payload: [String: Any]) -> String {
        let safePayload = safeDictionary(payload)
        let meta = safeDictionary(safePayload["meta"])
        let data = safeDictionary(safePayload["data"])
        let type = notificationType(safePayload, meta)
        let status = notificationStatus(safePayload, meta)

        let titleKey = firstStringAcrossPayload(
            safePayload,
            keys: ["titleLocalizationKey", "titleKey", "titleLocKey"]
        )
        if !titleKey.isEmpty { return PPHubText(titleKey) }

        let arKeys = ["titleAr", "title_ar", "arTitle", "titleArabic", "title_arabic"]
        let enKeys = ["titleEn", "title_en", "enTitle", "titleEnglish", "title_english"]
        var localized = localizedValue(in: safePayload, arKeys: arKeys, enKeys: enKeys)
        if localized.isEmpty { localized = localizedValue(in: meta, arKeys: arKeys, enKeys: enKeys) }
        if localized.isEmpty { localized = localizedValue(in: data, arKeys: arKeys, enKeys: enKeys) }
        if !localized.isEmpty { return localized }

        for key in ["localizedTitle", "titleLocalized", "titleI18n", "title_i18n", "titleMap"] {
            localized = localizedNestedValue(safePayload[key])
            if !localized.isEmpty { return localized }
            localized = localizedNestedValue(meta[key])
            if !localized.isEmpty { return localized }
            localized = localizedNestedValue(data[key])
            if !localized.isEmpty { return localized }
        }

        if let partialTitle = partialDeliveryTitle(safePayload) { return partialTitle }

        let genericChatCopy = [
            "New Message", "New message", "رسالة جديدة",
            PPHubText("New Message"), PPHubText("NewMessage")
        ]
        let hasGenericChatTitle = rawTitle.isEmpty || genericChatCopy.contains { stringEquals(rawTitle, $0) }
        if isChatNotification(safePayload, title: rawTitle, body: rawBody), hasGenericChatTitle {
            return PPHubText("notifications_inbox_chat_new_message_title")
        }

        let customerDeliveryKey = customerDeliveryTitleKey(
            type: type,
            rawTitle: rawTitle,
            rawBody: rawBody,
            status: status
        )
        if !customerDeliveryKey.isEmpty { return PPHubText(customerDeliveryKey) }

        let fulfillmentKey = orderFulfillmentTitleKey(type: type, status: status)
        if !fulfillmentKey.isEmpty { return PPHubText(fulfillmentKey) }

        let orderStatusKey = orderStatusTitleKey(type: type, status: status, rawTitle: rawTitle)
        if !orderStatusKey.isEmpty { return PPHubText(orderStatusKey) }

        if type == "drivers_delivery_requested"
            || type == "delivery_requested"
            || stringEquals(rawTitle, "New Delivery Request") {
            return PPHubText("notifications_inbox_new_delivery_request_title")
        }

        if type == "drivers_delivery_request_closed"
            || type == "delivery_request_closed"
            || stringEquals(rawTitle, "Delivery Request Closed") {
            return PPHubText("notifications_inbox_delivery_request_closed_title")
        }

        if type == "provider_new_fulfillment"
            || type == "fulfillment_order"
            || status == "new_request"
            || stringHasPrefix(rawTitle, "New Order ") {
            var orderReference = firstScalarAcrossPayload(
                safePayload,
                keys: ["orderNumber", "parentOrderNumber", "orderReference", "orderId", "parentOrderId"]
            )
            if orderReference.isEmpty { orderReference = self.orderReference(fromTitle: rawTitle) }
            return orderReference.isEmpty
                ? PPHubText("notifications_inbox_new_order_title")
                : PPHubFormat("notifications_inbox_new_order_title_format", bidiIsolate(orderReference))
        }

        return trimmed(rawTitle)
    }

    static func localizedBody(rawBody: String, rawTitle: String, payload: [String: Any]) -> String {
        let safePayload = safeDictionary(payload)
        let meta = safeDictionary(safePayload["meta"])
        let data = safeDictionary(safePayload["data"])
        let type = notificationType(safePayload, meta)
        let status = notificationStatus(safePayload, meta)

        let bodyKey = firstStringAcrossPayload(
            safePayload,
            keys: ["bodyLocalizationKey", "bodyKey", "bodyLocKey"]
        )
        if !bodyKey.isEmpty { return PPHubText(bodyKey) }

        let arKeys = ["bodyAr", "body_ar", "arBody", "bodyArabic", "body_arabic", "messageAr", "message_ar"]
        let enKeys = ["bodyEn", "body_en", "enBody", "bodyEnglish", "body_english", "messageEn", "message_en"]
        var localized = localizedValue(in: safePayload, arKeys: arKeys, enKeys: enKeys)
        if localized.isEmpty { localized = localizedValue(in: meta, arKeys: arKeys, enKeys: enKeys) }
        if localized.isEmpty { localized = localizedValue(in: data, arKeys: arKeys, enKeys: enKeys) }
        if !localized.isEmpty { return localized }

        for key in ["localizedBody", "bodyLocalized", "bodyI18n", "body_i18n", "bodyMap"] {
            localized = localizedNestedValue(safePayload[key])
            if !localized.isEmpty { return localized }
            localized = localizedNestedValue(meta[key])
            if !localized.isEmpty { return localized }
            localized = localizedNestedValue(data[key])
            if !localized.isEmpty { return localized }
        }

        if partialDeliveryTitle(safePayload) != nil {
            return PPHubText("order_parcels_status_hint")
        }

        let genericChatCopy = [
            "New Message", "New message", "رسالة جديدة",
            PPHubText("New Message"), PPHubText("NewMessage")
        ]
        let hasGenericChatBody = rawBody.isEmpty || genericChatCopy.contains { stringEquals(rawBody, $0) }
        if isChatNotification(safePayload, title: rawTitle, body: rawBody), hasGenericChatBody {
            return PPHubText("notifications_inbox_chat_new_message_body")
        }

        let customerDeliveryKey = customerDeliveryBodyKey(type: type, rawBody: rawBody, status: status)
        if !customerDeliveryKey.isEmpty { return PPHubText(customerDeliveryKey) }

        let fulfillmentKey = orderFulfillmentBodyKey(type: type, status: status)
        if !fulfillmentKey.isEmpty { return PPHubText(fulfillmentKey) }

        let orderFormatKey = orderStatusBodyFormatKey(
            type: type,
            status: status,
            rawTitle: rawTitle,
            rawBody: rawBody
        )
        if !orderFormatKey.isEmpty {
            var reference = orderReference(fromPayload: safePayload, meta: meta)
            if reference.isEmpty { reference = orderReference(fromBody: rawBody) }
            if reference.isEmpty { reference = PPHubText("notifications_inbox_order_reference_fallback") }
            return PPHubFormat(orderFormatKey, bidiIsolate(reference))
        }

        if type == "drivers_delivery_requested"
            || type == "delivery_requested"
            || stringEquals(rawTitle, "New Delivery Request")
            || stringEquals(rawBody, "A new order is ready for pickup. Please review the details and accept the delivery request.") {
            return PPHubText("notifications_inbox_new_delivery_request_body")
        }

        if type == "drivers_delivery_request_closed"
            || type == "delivery_request_closed"
            || stringEquals(rawTitle, "Delivery Request Closed")
            || stringEquals(rawBody, "This delivery request is no longer available.") {
            return PPHubText("notifications_inbox_delivery_request_closed_body")
        }

        if type == "provider_new_fulfillment"
            || type == "fulfillment_order"
            || status == "new_request"
            || stringHasPrefix(rawTitle, "New Order ") {
            var itemCount = firstScalarAcrossPayload(safePayload, keys: ["itemCount", "itemsCount"])
            var amount = firstScalarAcrossPayload(safePayload, keys: ["subtotal", "amount", "total"])
            var currency = firstScalarAcrossPayload(safePayload, keys: ["currency"])

            if itemCount.isEmpty || amount.isEmpty || currency.isEmpty,
               let parsed = parseOrderSummary(body: rawBody) {
                if itemCount.isEmpty { itemCount = parsed.itemCount }
                if amount.isEmpty { amount = parsed.amount }
                if currency.isEmpty { currency = parsed.currency }
            }

            if !itemCount.isEmpty, !amount.isEmpty, !currency.isEmpty {
                return PPHubFormat(
                    "notifications_inbox_order_items_total_format",
                    bidiIsolate(itemCount),
                    bidiIsolate(amount),
                    bidiIsolate(currency)
                )
            }
        }

        return trimmed(rawBody)
    }

    // MARK: Presentation

    static func categoryTitle(for payload: [String: Any]) -> String {
        let rawTitle = firstStringAcrossPayload(
            payload,
            keys: ["title", "titleEn", "titleAr", "localizedTitle"]
        )
        let rawBody = firstStringAcrossPayload(
            payload,
            keys: ["body", "message", "bodyEn", "bodyAr", "localizedBody"]
        )
        let route = routeValue(from: payload)
        let hasCommunityType = notificationTypeCandidates(payload).contains("community")

        if route == "community" || route.hasPrefix("community/") || hasCommunityType {
            return PPHubText("community_title")
        }
        if isChatNotification(payload, title: rawTitle, body: rawBody) {
            return PPHubText("notifications_inbox_category_chat")
        }
        if isOrderNotification(payload) {
            return PPHubText("notifications_inbox_category_orders")
        }
        return PPHubText("notifications_inbox_category_updates")
    }

    static func accentColor(for payload: [String: Any]) -> Color {
        let type = notificationType(payload, safeDictionary(payload["meta"]))
        let status = notificationStatus(payload, safeDictionary(payload["meta"]))
        let route = routeValue(from: payload)
        let rawTitle = firstStringAcrossPayload(payload, keys: ["title", "titleEn", "titleAr"])
        let rawBody = firstStringAcrossPayload(payload, keys: ["body", "message", "bodyEn", "bodyAr"])
        let semanticState = status.isEmpty ? type : "\(type)_\(status)"
        let hasCommunityType = notificationTypeCandidates(payload).contains("community")

        if route == "community" || route.hasPrefix("community/") || hasCommunityType {
            return .ppAdoptionAccent
        }
        if isChatNotification(payload, title: rawTitle, body: rawBody) {
            return Color(uiColor: GM.appPrimaryColor())
        }
        if semanticState.contains("fail")
            || semanticState.contains("cancel")
            || semanticState.contains("reject") {
            return .ppError
        }
        if semanticState.contains("delivered")
            || semanticState.contains("paid")
            || semanticState.contains("completed")
            || semanticState.contains("accepted") {
            return .ppSuccess
        }
        if semanticState.contains("ship")
            || semanticState.contains("on_the_way")
            || semanticState.contains("handed_over")
            || semanticState.contains("delivery_assigned") {
            return .ppInfo
        }
        return .ppWarning
    }

    static func symbolName(for payload: [String: Any]) -> String {
        if routeValue(from: payload) == "report_status" { return "checkmark.shield" }
        let type = notificationType(payload, safeDictionary(payload["meta"]))
        let status = notificationStatus(payload, safeDictionary(payload["meta"]))
        let route = routeValue(from: payload)
        let rawTitle = firstStringAcrossPayload(payload, keys: ["title", "titleEn", "titleAr"])
        let rawBody = firstStringAcrossPayload(payload, keys: ["body", "message", "bodyEn", "bodyAr"])
        let semanticState = status.isEmpty ? type : "\(type)_\(status)"
        let hasCommunityType = notificationTypeCandidates(payload).contains("community")

        if route == "community" || route.hasPrefix("community/") || hasCommunityType {
            return "pawprint.fill"
        }
        if isChatNotification(payload, title: rawTitle, body: rawBody) { return "ellipsis.message.fill" }
        if semanticState.contains("fail")
            || semanticState.contains("cancel")
            || semanticState.contains("reject") {
            return "xmark.octagon.fill"
        }
        if semanticState.contains("delivered")
            || semanticState.contains("paid")
            || semanticState.contains("completed")
            || semanticState.contains("accepted") {
            return "checkmark.seal.fill"
        }
        if semanticState.contains("ship")
            || semanticState.contains("on_the_way")
            || semanticState.contains("handed_over")
            || semanticState.contains("delivery_assigned")
            || semanticState.contains("delivery_requested") {
            return "shippingbox.fill"
        }
        if isOrderNotification(payload) { return "bag.fill.badge.plus" }
        return "bell.badge.fill"
    }
}
