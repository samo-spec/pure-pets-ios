//
//  PPCommunityService.swift
//  Pure Pets
//
//  Canonical callable and moderated-media client for Community.
//  Firestore documents remain server-owned; this client never writes a
//  Community aggregate directly.
//

import CryptoKit
import FirebaseAuth
import FirebaseFunctions
import FirebaseStorage
import Foundation
import UIKit

enum PPCommunityError: LocalizedError {
    case invalidResponse
    case signInRequired
    case featureUnavailable
    case mediaRejected
    case mediaTooLarge
    case missingMedia

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return PPAdoptLang("community_error_invalid_response")
        case .signInRequired:
            return PPAdoptLang("community_error_sign_in_required")
        case .featureUnavailable:
            return PPAdoptLang("community_error_feature_unavailable")
        case .mediaRejected:
            return PPAdoptLang("community_error_media_rejected")
        case .mediaTooLarge:
            return PPAdoptLang("community_error_media_too_large")
        case .missingMedia:
            return PPAdoptLang("community_error_media_required")
        }
    }

    private static var authenticationFailureMessage: String {
        // A callable's 401 can come from its transport or App Check layer,
        // before Firebase evaluates the signed-in account. Keep that failure
        // distinct from a missing session; signing in again cannot repair a
        // service invocation configuration. This only selects recovery copy.
        let user = Auth.auth().currentUser
        let hasSignedInSession = user?.uid.isEmpty == false && user?.isAnonymous == false
        return PPAdoptLang(hasSignedInSession
            ? "community_error_request_verification_failed"
            : "community_error_sign_in_required")
    }

    static func userFacingErrorMessage(for error: Error?) -> String {
        guard let error else { return PPAdoptLang("unknownError") }
        if let communityError = error as? PPCommunityError {
            return communityError.errorDescription ?? PPAdoptLang("unknownError")
        }
        let nsError = error as NSError
        let message = nsError.localizedDescription

        if message.localizedCaseInsensitiveContains("feature is currently unavailable") ||
           message.localizedCaseInsensitiveContains("feature is unavailable") ||
           message.localizedCaseInsensitiveContains("feature contract") {
            return PPAdoptLang("community_error_feature_unavailable")
        }
        if message.localizedCaseInsensitiveContains("rollout is not available") ||
           message.localizedCaseInsensitiveContains("not available for this account or region") {
            return PPAdoptLang("community_unavailable_message")
        }
        if message.localizedCaseInsensitiveContains("media processing or moderation is not complete") {
            return PPAdoptLang("community_error_media_processing")
        }
        if message.localizedCaseInsensitiveContains("media intake is unavailable until moderation is enabled") {
            return PPAdoptLang("community_error_media_service")
        }
        if message.localizedCaseInsensitiveContains("user profile was not found") {
            return PPAdoptLang("community_error_profile_missing")
        }
        if message.localizedCaseInsensitiveContains("processed pet image is required") ||
           message.localizedCaseInsensitiveContains("image is required") ||
           message.localizedCaseInsensitiveContains("media required") {
            return PPAdoptLang("community_error_media_required")
        }
        if message.localizedCaseInsensitiveContains("firebasestorage") ||
           message.localizedCaseInsensitiveContains("permission to access") ||
           message.localizedCaseInsensitiveContains("storage/unauthorized") ||
           nsError.domain.localizedCaseInsensitiveContains("storage") {
            return PPAdoptLang("community_error_media_upload_failed")
        }
        if message.localizedCaseInsensitiveContains("draft changed") ||
           message.localizedCaseInsensitiveContains("reload before submitting") {
            return PPAdoptLang("community_error_refresh_required")
        }
        if message.localizedCaseInsensitiveContains("already exists") {
            return PPAdoptLang("community_error_invalid_record")
        }
        if nsError.domain == FunctionsErrorDomain {
            if let code = FunctionsErrorCode(rawValue: nsError.code) {
                switch code {
                case .unauthenticated:
                    return authenticationFailureMessage
                case .permissionDenied:
                    return PPAdoptLang("community_unavailable_message")
                case .unavailable:
                    return PPAdoptLang("community_error_service_retry")
                case .failedPrecondition:
                    return PPAdoptLang("community_error_precondition")
                default:
                    break
                }
            }
        }

        // Typed permission denials above must keep their permission recovery,
        // even when a server message also happens to say "unauthorized".
        if message.localizedCaseInsensitiveContains("sign in") ||
           message.localizedCaseInsensitiveContains("unauthenticated") ||
           message.localizedCaseInsensitiveContains("unauthorized") {
            return authenticationFailureMessage
        }

        // Defensive guard: if in RTL/Arabic, prevent raw English leak from server
        if Language.isRTL() {
            let containsArabic = message.range(of: "\\p{Arabic}", options: .regularExpression) != nil
            if !containsArabic && !message.isEmpty {
                return PPAdoptLang("community_error_feature_unavailable")
            }
        }

        return message.isEmpty ? PPAdoptLang("unknownError") : message
    }
}

struct PPCommunityQuestionOption: Identifiable, Equatable {
    let id: String
    let labelAr: String
    let labelEn: String

    init?(dictionary: [String: Any]) {
        let identifier = (dictionary["id"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !identifier.isEmpty else { return nil }
        id = identifier
        labelAr = dictionary["labelAr"] as? String ?? ""
        labelEn = dictionary["labelEn"] as? String ?? ""
    }

    var localizedLabel: String {
        let preferred = Language.isRTL() ? labelAr : labelEn
        let fallback = Language.isRTL() ? labelEn : labelAr
        return preferred.isEmpty ? (fallback.isEmpty ? id : fallback) : preferred
    }
}

struct PPCommunityQuestion: Identifiable, Equatable {
    let id: String
    let labelAr: String
    let labelEn: String
    let type: String
    let required: Bool
    let options: [PPCommunityQuestionOption]

    init?(dictionary: [String: Any]) {
        let identifier = (dictionary["id"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !identifier.isEmpty else { return nil }
        id = identifier
        labelAr = dictionary["labelAr"] as? String ?? ""
        labelEn = dictionary["labelEn"] as? String ?? ""
        type = dictionary["type"] as? String ?? "text"
        required = dictionary["required"] as? Bool ?? false
        options = (dictionary["options"] as? [[String: Any]] ?? []).compactMap(PPCommunityQuestionOption.init)
    }

    var localizedLabel: String {
        let preferred = Language.isRTL() ? labelAr : labelEn
        let fallback = Language.isRTL() ? labelEn : labelAr
        return preferred.isEmpty ? (fallback.isEmpty ? id : fallback) : preferred
    }
}

struct PPCommunityConfiguration {
    let communityEnabled: Bool
    let adoptionEnabled: Bool
    let adoptionApplicationsEnabled: Bool
    let version: Int
    let missingPetsEnabled: Bool
    let foundPetReportsEnabled: Bool
    let sightingsEnabled: Bool
    let matchingEnabled: Bool
    let messagingEnabled: Bool
    let organizationsEnabled: Bool
    let managedOrganizationAdoptionEnabled: Bool
    let rolloutStage: String
    let rolloutAvailable: Bool
    let supportedCountryCodes: [String]
    let adoptionQuestions: [PPCommunityQuestion]

    init(dictionary: [String: Any] = [:]) {
        communityEnabled = dictionary["communityEnabled"] as? Bool ?? false
        adoptionEnabled = dictionary["adoptionEnabled"] as? Bool ?? false
        adoptionApplicationsEnabled = dictionary["adoptionApplicationsEnabled"] as? Bool ?? false
        version = (dictionary["version"] as? NSNumber)?.intValue ?? -1
        missingPetsEnabled = dictionary["missingPetsEnabled"] as? Bool ?? false
        foundPetReportsEnabled = dictionary["foundPetReportsEnabled"] as? Bool ?? false
        sightingsEnabled = dictionary["sightingsEnabled"] as? Bool ?? false
        matchingEnabled = dictionary["matchingEnabled"] as? Bool ?? false
        messagingEnabled = dictionary["communityMessagingEnabled"] as? Bool ?? false
        organizationsEnabled = dictionary["organizationsEnabled"] as? Bool ?? false
        managedOrganizationAdoptionEnabled = dictionary["managedOrganizationAdoptionEnabled"] as? Bool ?? false
        rolloutStage = dictionary["rolloutStage"] as? String ?? "internal"
        rolloutAvailable = dictionary["rolloutAvailable"] as? Bool ?? false
        supportedCountryCodes = dictionary["supportedCountryCodes"] as? [String] ?? []
        let adoptionPolicy = dictionary["adoptionPolicy"] as? [String: Any] ?? [:]
        adoptionQuestions = (adoptionPolicy["questions"] as? [[String: Any]] ?? []).compactMap(PPCommunityQuestion.init)
    }

    var isAdoptionActive: Bool {
        communityEnabled && adoptionEnabled
    }

    var isMissingActive: Bool {
        communityEnabled && missingPetsEnabled
    }

    var isFoundActive: Bool {
        communityEnabled && foundPetReportsEnabled
    }
}


struct PPCommunityPage {
    let items: [[String: Any]]
    let nextCursor: String?
    let hasMore: Bool
    let featureDisabled: Bool
}

struct PPCommunityLostFoundPage {
    let missing: PPCommunityPage
    let found: PPCommunityPage
    let featureDisabled: Bool
}

struct PPCommunityAdoptionApplicationDetail {
    let item: [String: Any]
    let listing: [String: Any]
    let events: [[String: Any]]
    /// This is presentation metadata only. The callable remains the source of
    /// truth for every transition and validates the actor again in its
    /// transaction.
    let accessRole: String
}

struct PPCommunityMediaSource {
    let data: Data
    let contentType: String

    init(image: UIImage) throws {
        guard let encoded = image.jpegData(compressionQuality: 0.88), !encoded.isEmpty else {
            throw PPCommunityError.missingMedia
        }
        data = encoded
        contentType = "image/jpeg"
    }

    init(videoURL: URL) throws {
        data = try Data(contentsOf: videoURL, options: [.mappedIfSafe])
        let ext = videoURL.pathExtension.lowercased()
        contentType = ext == "mov" ? "video/quicktime" : "video/mp4"
    }

    init(data: Data, contentType: String) throws {
        guard !data.isEmpty else { throw PPCommunityError.missingMedia }
        self.data = data
        self.contentType = contentType
    }

    var sha256: String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

struct PPCommunityMediaResult {
    let assetIDs: [String]
    let requiresManualReview: Bool
}

private enum PPCommunityMediaLimits {
    static let maximumAssetCount = 8
    static let maximumVideoCount = 1
    static let maximumSessionBytes = 80 * 1024 * 1024
}

/// Persists only an opaque request fingerprint and command identifier. If a
/// request times out after the server commits, a retry (including after app
/// relaunch) reuses the same command ID and receives the original receipt.
private final class PPCommunityCommandLedger {
    static let shared = PPCommunityCommandLedger()
    private let defaultsKey = "pp.community.pending-command-ledger.v1"
    private let lock = NSLock()
    private let maximumAge: TimeInterval = 7 * 24 * 60 * 60

    func fingerprintKey(callable: String, uid: String, payload: [String: Any]) -> String {
        var normalized = payload
        normalized.removeValue(forKey: "commandId")
        let body = (try? JSONSerialization.data(withJSONObject: normalized, options: [.sortedKeys])) ?? Data()
        var fingerprintInput = Data("\(uid)|\(callable)|".utf8)
        fingerprintInput.append(body)
        return SHA256.hash(data: fingerprintInput).map { String(format: "%02x", $0) }.joined()
    }

    func commandID(callable: String, uid: String, payload: [String: Any], prefix: String) -> (key: String, id: String) {
        let key = fingerprintKey(callable: callable, uid: uid, payload: payload)

        lock.lock()
        defer { lock.unlock() }
        let now = Date().timeIntervalSince1970
        var ledger = UserDefaults.standard.dictionary(forKey: defaultsKey) as? [String: [String: Any]] ?? [:]
        ledger = ledger.filter { now - (($0.value["createdAt"] as? NSNumber)?.doubleValue ?? now) < maximumAge }
        if let existing = ledger[key]?["commandId"] as? String, !existing.isEmpty {
            UserDefaults.standard.set(ledger, forKey: defaultsKey)
            return (key, existing)
        }
        let safePrefix = prefix.lowercased().replacingOccurrences(of: "_", with: "-")
        let commandID = "ios-\(safePrefix)-\(UUID().uuidString.lowercased())"
        ledger[key] = ["commandId": commandID, "createdAt": now]
        UserDefaults.standard.set(ledger, forKey: defaultsKey)
        return (key, commandID)
    }

    func complete(key: String) {
        lock.lock()
        defer { lock.unlock() }
        var ledger = UserDefaults.standard.dictionary(forKey: defaultsKey) as? [String: [String: Any]] ?? [:]
        ledger.removeValue(forKey: key)
        UserDefaults.standard.set(ledger, forKey: defaultsKey)
    }
}

private typealias SystemISO8601DateFormatter = Foundation.ISO8601DateFormatter

final class PPCommunityService {
    static let shared = PPCommunityService()

    static func userFacingErrorMessage(for error: Error?) -> String {
        PPCommunityError.userFacingErrorMessage(for: error)
    }

    private let functions = Functions.functions(region: "us-central1")
    private let storage = Storage.storage()
    private let iso8601: SystemISO8601DateFormatter = {
        let formatter = SystemISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private init() {}

    /// A retained create/update command is essential after an uncertain
    /// transport result, but it must not turn a server-confirmed validation or
    /// version rejection into an uneditable local draft. These error codes are
    /// returned by a callable transaction before it commits; every other
    /// condition stays conservative and preserves the exact pending payload.
    static func shouldRetainPendingSubmission(after error: Error) -> Bool {
        if let communityError = error as? PPCommunityError {
            switch communityError {
            case .invalidResponse:
                return true
            case .signInRequired, .featureUnavailable, .mediaRejected, .mediaTooLarge, .missingMedia:
                return false
            }
        }

        let nsError = error as NSError
        guard nsError.domain == FunctionsErrorDomain,
              let code = FunctionsErrorCode(rawValue: nsError.code) else {
            // Non-callable errors include timeouts, connectivity failures, and
            // SDK decoding faults. The server may already own the command.
            return true
        }

        switch code {
        case .invalidArgument, .failedPrecondition, .aborted, .outOfRange:
            return false
        default:
            return true
        }
    }

    private func executeCallable(_ name: String, payload: [String: Any], timeout: TimeInterval) async throws -> [String: Any] {
        try await withCheckedThrowingContinuation { continuation in
            let callable = functions.httpsCallable(name)
            callable.timeoutInterval = timeout
            callable.call(payload) { result, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let dictionary = result?.data as? [String: Any],
                      dictionary["ok"] as? Bool == true else {
                    continuation.resume(throwing: PPCommunityError.invalidResponse)
                    return
                }
                continuation.resume(returning: dictionary)
            }
        }
    }

    func call(_ name: String, payload: [String: Any], timeout: TimeInterval = 30) async throws -> [String: Any] {
        let initialUID = Auth.auth().currentUser?.uid
        do {
            let result = try await executeCallable(name, payload: payload, timeout: timeout)
            guard initialUID == Auth.auth().currentUser?.uid else { throw PPCommunityError.signInRequired }
            return result
        } catch {
            let nsError = error as NSError
            let isUnauthenticated = (nsError.domain == FunctionsErrorDomain && FunctionsErrorCode(rawValue: nsError.code) == .unauthenticated) ||
                nsError.localizedDescription.localizedCaseInsensitiveContains("unauthenticated") ||
                nsError.localizedDescription.localizedCaseInsensitiveContains("unauthorized")

            if isUnauthenticated, let currentUser = Auth.auth().currentUser, !currentUser.isAnonymous {
                // If the session token expired during media processing or editing, force-refresh the ID token and retry once.
                await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                    currentUser.getIDTokenResult(forcingRefresh: true) { _, _ in
                        continuation.resume()
                    }
                }
                guard currentUser.uid == initialUID, initialUID == Auth.auth().currentUser?.uid else {
                    throw PPCommunityError.signInRequired
                }
                let result = try await executeCallable(name, payload: payload, timeout: timeout)
                guard initialUID == Auth.auth().currentUser?.uid else { throw PPCommunityError.signInRequired }
                return result
            }
            throw error
        }
    }

    func configuration() async throws -> PPCommunityConfiguration {
        let result = try await call("communityBrowse", payload: ["action": "configuration", "protocolVersion": 1])
        guard let configuration = result["configuration"] as? [String: Any],
              configuration["communityEnabled"] is Bool,
              configuration["adoptionEnabled"] is Bool else {
            throw PPCommunityError.invalidResponse
        }
        return PPCommunityConfiguration(dictionary: configuration)
    }

    func browseAdoption(
        query: String = "",
        filters: [String: Any] = [:],
        cursor: String? = nil,
        limit: Int = 24
    ) async throws -> PPCommunityPage {
        var payload: [String: Any] = [
            "action": "adoption_discovery",
            "protocolVersion": 1,
            "query": String(query.prefix(120)),
            "filters": filters,
            "limit": min(max(limit, 1), 50)
        ]
        if let cursor, !cursor.isEmpty { payload["cursor"] = cursor }
        let result = try await call("communityBrowse", payload: payload)
        return page(from: result)
    }

    func browseLostFound(
        query: String = "",
        filters: [String: Any] = [:],
        missingCursor: String? = nil,
        foundCursor: String? = nil,
        includeMissing: Bool = true,
        includeFound: Bool = true,
        limit: Int = 24
    ) async throws -> PPCommunityLostFoundPage {
        var payload: [String: Any] = [
            "action": "missing_discovery",
            "query": String(query.prefix(120)),
            "filters": filters,
            "includeMissing": includeMissing,
            "includeFound": includeFound,
            "limit": min(max(limit, 1), 50)
        ]
        if let missingCursor, !missingCursor.isEmpty { payload["missingCursor"] = missingCursor }
        if let foundCursor, !foundCursor.isEmpty { payload["foundCursor"] = foundCursor }
        let result = try await call("communityBrowse", payload: payload)
        let missing = page(from: result["missing"] as? [String: Any] ?? [:])
        let found = page(from: result["found"] as? [String: Any] ?? [:])
        return PPCommunityLostFoundPage(
            missing: missing,
            found: found,
            featureDisabled: result["featureDisabled"] as? Bool ?? false
        )
    }

    func detail(action: String, id: String) async throws -> [String: Any] {
        var request: [String: Any] = ["action": action, "id": id]
        if action == "organization_detail" || action == "adoption_detail" { request["protocolVersion"] = 1 }
        let result = try await call("communityBrowse", payload: request)
        if result["featureDisabled"] as? Bool == true { throw PPCommunityError.featureUnavailable }
        guard let item = result["item"] as? [String: Any] else {
            throw PPCommunityError.invalidResponse
        }
        var enriched = item
        if let sightings = result["sightings"] as? [[String: Any]] {
            enriched["sightings"] = sightings
        }
        return enriched
    }

    func matchDetail(id: String) async throws -> [String: Any] {
        try await detail(action: "match_detail", id: id)
    }

    func adoptionApplicationDetail(id: String) async throws -> PPCommunityAdoptionApplicationDetail {
        guard !id.isEmpty, !id.contains("/") else { throw PPCommunityError.invalidResponse }
        let result = try await call("communityBrowse", payload: ["action": "adoption_application_detail", "id": id, "protocolVersion": 1])
        guard let item = result["item"] as? [String: Any] else {
            throw PPCommunityError.invalidResponse
        }
        let role = (result["accessRole"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard ["applicant", "listing_owner", "organization_operator"].contains(role) else {
            throw PPCommunityError.invalidResponse
        }
        let events = result["events"] as? [[String: Any]] ?? []
        let listing = result["listing"] as? [String: Any] ?? [:]
        guard (item["applicationId"] as? String ?? item["id"] as? String) == id else {
            throw PPCommunityError.invalidResponse
        }
        if (listing["organizationProtocol"] as? NSNumber)?.intValue == 1,
           (item["organizationProtocol"] as? NSNumber)?.intValue != 1 { throw PPCommunityError.invalidResponse }
        if let value = item["organizationProtocol"] as? NSNumber, value.intValue > 0 {
            guard value.intValue == 1, role == "applicant",
                  let organizationID = item["organizationId"] as? String, !organizationID.isEmpty,
                  let uid = Self.customerUID,
                  let listingID = item["listingId"] as? String, !listingID.isEmpty,
                  id == "\(listingID)_\(uid)",
                  (listing["id"] as? String ?? listingID) == listingID,
                  (listing["organizationId"] as? String ?? organizationID) == organizationID else {
                throw PPCommunityError.featureUnavailable
            }
        }
        return PPCommunityAdoptionApplicationDetail(item: item, listing: listing, events: events, accessRole: role)
    }


    /// Authenticated, per-listing lookup. Public listing payloads never contain applicant state.
    func sentApplicationSummary(listingID: String, viewer: String) async throws -> PPAdoptionSummary? {
        guard !viewer.isEmpty, viewer == Self.customerUID, !listingID.isEmpty else {
            throw PPCommunityError.signInRequired
        }
        let response = try await call("communityBrowse", payload: [
            "action": "my_adoption_applications", "protocolVersion": 1, "limit": 1, "listingId": listingID
        ])
        guard viewer == Self.customerUID, response["listingId"] as? String == listingID,
              response["hasMore"] as? Bool == false, let rows = response["items"] as? [[String: Any]],
              rows.count <= 1 else { throw PPCommunityError.invalidResponse }
        guard let row = rows.first else { return nil }
        guard row["listingId"] as? String == listingID else { throw PPCommunityError.invalidResponse }
        return try PPAdoptionSummary(row, viewer: viewer)
    }

    /// Private applicant projection. The callable derives the applicant from auth.
    func sentAdoptionApplications(viewer: String, cursor: String?, cursorTime: String?) async throws -> PPAdoptionPage {
        guard !viewer.isEmpty, viewer == Self.customerUID else { throw PPCommunityError.signInRequired }
        var payload: [String: Any] = ["action": "my_adoption_applications", "protocolVersion": 1, "limit": 24]
        if let cursor {
            payload["cursorId"] = cursor
            if let cursorTime { payload["cursorTime"] = cursorTime }
        }
        do {
            let result = try await call("communityBrowse", payload: payload)
            guard viewer == Self.customerUID, result["ok"] as? Bool == true,
                  let rows = result["items"] as? [[String: Any]], let more = result["hasMore"] as? Bool else {
                throw PPCommunityError.invalidResponse
            }
            let next = result["nextCursor"] as? String
            let time = result["nextCursorTime"] as? String
            guard !more || (next?.isEmpty == false && !rows.isEmpty && (next != cursor || time != cursorTime)) else {
                throw PPCommunityError.invalidResponse
            }
            return try PPAdoptionPage(rows: rows, viewer: viewer, next: more ? next : nil, nextTime: more ? time : nil)
        } catch let error as NSError where cursor == nil && error.domain == FunctionsErrorDomain &&
            FunctionsErrorCode(rawValue: error.code) == .invalidArgument &&
            error.localizedDescription.localizedCaseInsensitiveContains("Unsupported Community read action") {
            // During rollout the existing activity endpoint returns sent AND received cases.
            // Never reuse its full records or claim the limited list is complete.
            let groups = try await activity()
            guard viewer == Self.customerUID else { throw PPCommunityError.signInRequired }
            let sent = (groups["adoptionApplications"] ?? []).filter { row in
                guard let listing = row["listingId"] as? String, !listing.isEmpty,
                      let id = (row["applicationId"] ?? row["id"]) as? String else { return false }
                return id == "\(listing)_\(viewer)" && (row["applicantUid"] as? String ?? viewer) == viewer
            }
            return try PPAdoptionPage(rows: sent, viewer: viewer, next: nil, limited: true)
        }
    }

    func activity() async throws -> [String: [[String: Any]]] {
        let result = try await call("communityBrowse", payload: ["action": "my_activity", "limit": 50, "protocolVersion": 1])
        guard let activity = result["activity"] as? [String: Any] else {
            throw PPCommunityError.invalidResponse
        }
        var mapped: [String: [[String: Any]]] = [:]
        for (key, value) in activity {
            mapped[key] = value as? [[String: Any]] ?? []
        }
        return mapped
    }

    func savedItems() async throws -> [[String: Any]] {
        let result = try await call("communityBrowse", payload: ["action": "saved", "limit": 50, "protocolVersion": 1])
        return result["items"] as? [[String: Any]] ?? []
    }

    static var customerUID: String? {
        guard let user = Auth.auth().currentUser, !user.isAnonymous, !user.uid.isEmpty else { return nil }
        return user.uid
    }

    static func isAdoptionTransportError(_ error: Error) -> Bool {
        let failure = error as NSError
        if failure.domain == NSURLErrorDomain { return true }
        guard failure.domain == FunctionsErrorDomain, let code = FunctionsErrorCode(rawValue: failure.code) else {
            return false
        }
        return [.unavailable, .deadlineExceeded, .unknown, .internal].contains(code)
    }

    static func adoptionAccessLost(_ error: Error) -> Bool {
        let failure = error as NSError
        guard failure.domain == FunctionsErrorDomain, let code = FunctionsErrorCode(rawValue: failure.code) else {
            return error is PPCommunityError
        }
        return [.notFound, .permissionDenied, .unauthenticated].contains(code)
    }

    static func adoptionError(_ error: Error) -> String {
        let failure = error as NSError
        if failure.domain == FunctionsErrorDomain, let status = FunctionsErrorCode(rawValue: failure.code) {
            switch status {
            case .notFound, .permissionDenied: return PPAdoptLang("community_application_unavailable")
            case .unauthenticated: return PPAdoptLang("community_error_sign_in_required")
            case .aborted, .failedPrecondition, .alreadyExists: return PPAdoptLang("community_application_refresh_required")
            case .invalidArgument: return PPAdoptLang("community_error_invalid_record")
            case .resourceExhausted: return PPAdoptLang("community_org_rate_limit")
            default: break
            }
        }
        if let known = error as? PPCommunityError { return userFacingErrorMessage(for: known) }
        return PPAdoptLang("community_error_service_retry")
    }

    func organizations(cursor: String? = nil) async throws -> PPCommunityPage {
        var request: [String: Any] = ["action": "organizations", "limit": 30, "protocolVersion": 1]
        if let cursor, !cursor.isEmpty { request["cursor"] = cursor }
        let result = try await call("communityBrowse", payload: request)
        if result["featureDisabled"] as? Bool == true { throw PPCommunityError.featureUnavailable }
        guard result["items"] is [[String: Any]] else { throw PPCommunityError.invalidResponse }
        return page(from: result)
    }

    func publicAdoptionListing(id: String, organizationID: String) async throws -> AdoptPetModel {
        guard !id.isEmpty else { throw PPCommunityError.invalidResponse }
        let item = try await detail(action: "adoption_detail", id: id)
        let pet = AdoptPetModel(dictionary: item, documentID: id)
        guard item["id"] as? String == id, pet.visibility == 0,
              ["published", "applications_closed"].contains(pet.status),
              pet.organizationID == organizationID,
              pet.organizationProtocol == 0 || (pet.organizationProtocol == 1 && pet.organizationVerified && !organizationID.isEmpty) else {
            throw PPCommunityError.featureUnavailable
        }
        return pet
    }

    func myApplication(listingID: String, uid: String) async throws -> PPCommunityAdoptionApplicationDetail? {
        guard uid == Self.customerUID else { throw PPCommunityError.signInRequired }
        do {
            let detail = try await adoptionApplicationDetail(id: "\(listingID)_\(uid)")
            guard uid == Self.customerUID, detail.accessRole == "applicant",
                  detail.item["listingId"] as? String == listingID else { throw PPCommunityError.invalidResponse }
            return detail
        } catch let error as NSError where error.domain == FunctionsErrorDomain &&
            FunctionsErrorCode(rawValue: error.code) == .notFound {
            return nil
        }
    }

    /// V2 linked cases never consult a personal peer, listen directly or create a UID-pair thread.
    func adoptionMessages(applicationID: String, operation: String, cursor: String? = nil,
                          text: String = "", reason: String = "", readThrough: String? = nil,
                          expectedThreadID: String? = nil) async throws -> [String: Any] {
        guard Self.customerUID != nil, !applicationID.isEmpty else { throw PPCommunityError.signInRequired }
        var payload: [String: Any] = ["action": "adoption_case", "protocolVersion": 1,
                                      "applicationId": applicationID, "operation": operation]
        switch operation {
        case "list":
            payload["limit"] = 30
            if let cursor, !cursor.isEmpty { payload["cursor"] = cursor }
            return try await call("chatMessageCommand", payload: payload)
        case "send": payload["text"] = text
        case "report": payload["reason"] = reason
        case "read":
            guard let readThrough, !readThrough.isEmpty, !readThrough.contains("/") else {
                throw PPCommunityError.invalidResponse
            }
            payload["readThrough"] = readThrough
        case "block": break
        default: throw PPCommunityError.invalidResponse
        }
        guard let expectedThreadID, !expectedThreadID.isEmpty else { throw PPCommunityError.invalidResponse }
        payload["expectedThreadId"] = expectedThreadID
        let result = try await command("chatMessageCommand", payload: payload, prefix: "adoption-chat-\(operation)")
        guard result["threadId"] as? String == expectedThreadID else { throw PPCommunityError.invalidResponse }
        return result
    }

    func uploadMedia(
        _ sources: [PPCommunityMediaSource],
        contextType: String,
        contextID: String
    ) async throws -> PPCommunityMediaResult {
        guard !sources.isEmpty else { throw PPCommunityError.missingMedia }
        guard let uid = Auth.auth().currentUser?.uid, !uid.isEmpty else {
            throw PPCommunityError.signInRequired
        }
        guard sources.count <= PPCommunityMediaLimits.maximumAssetCount else { throw PPCommunityError.mediaTooLarge }
        let videoCount = sources.filter { $0.contentType.hasPrefix("video/") }.count
        let totalBytes = sources.reduce(0) { $0 + $1.data.count }
        guard videoCount <= PPCommunityMediaLimits.maximumVideoCount,
              totalBytes <= PPCommunityMediaLimits.maximumSessionBytes else {
            throw PPCommunityError.mediaTooLarge
        }
        for source in sources {
            let maximum = source.contentType.hasPrefix("video/") ? (60 * 1024 * 1024) - 1 : (12 * 1024 * 1024) - 1
            guard source.data.count > 0, source.data.count <= maximum else {
                throw PPCommunityError.mediaTooLarge
            }
        }

        let descriptors = sources.map {
            ["contentType": $0.contentType, "byteSize": $0.data.count, "sha256": $0.sha256] as [String: Any]
        }
        let preparePayload: [String: Any] = [
            "contextType": contextType,
            "contextId": contextID,
            "media": descriptors
        ]
        // Keep the prepare command alive through the whole upload/finalize
        // lifecycle. A lost Storage acknowledgement must retry the exact
        // server-created asset/session paths, not reserve a second session.
        let prepareLedgerKey = PPCommunityCommandLedger.shared.fingerprintKey(
            callable: "prepareCommunityMediaUpload",
            uid: uid,
            payload: preparePayload
        )
        let prepared = try await command(
            "prepareCommunityMediaUpload",
            payload: preparePayload,
            prefix: "media-prepare",
            retainPendingCommand: true
        )
        guard let sessionID = prepared["sessionId"] as? String,
              let remoteAssets = prepared["assets"] as? [[String: Any]],
              remoteAssets.count == sources.count else {
            // A malformed prepare receipt cannot safely be resumed. Drop only
            // this client-side pointer; the server still owns and audits the
            // original immutable receipt.
            PPCommunityCommandLedger.shared.complete(key: prepareLedgerKey)
            throw PPCommunityError.invalidResponse
        }

        for index in sources.indices {
            let source = sources[index]
            let remote = remoteAssets[index]
            guard let assetID = remote["assetId"] as? String,
                  let storagePath = remote["storagePath"] as? String else {
                PPCommunityCommandLedger.shared.complete(key: prepareLedgerKey)
                throw PPCommunityError.invalidResponse
            }
            let metadata = StorageMetadata()
            metadata.contentType = source.contentType
            metadata.customMetadata = [
                "owner_uid": uid,
                "asset_id": assetID,
                "session_id": sessionID,
                "content_sha256": source.sha256
            ]
            try await put(source.data, at: storage.reference(withPath: storagePath), metadata: metadata)
        }

        let finalizePayload: [String: Any] = ["sessionId": sessionID]
        let finalizeLedgerKey = PPCommunityCommandLedger.shared.fingerprintKey(
            callable: "finalizeCommunityMediaUpload",
            uid: uid,
            payload: finalizePayload
        )
        let finalized = try await command(
            "finalizeCommunityMediaUpload",
            payload: finalizePayload,
            prefix: "media-finalize",
            // The server's bounded video processor has a five-minute ceiling.
            // Keep the client alive slightly longer so a healthy transcode
            // returns its durable command receipt instead of becoming an
            // avoidable lease-reclaim retry.
            timeout: 330,
            // Do not discard the deterministic finalize command until the
            // client has validated that its terminal receipt is structurally
            // usable. A malformed decoded response must retry this same
            // session, never reserve a replacement upload session.
            retainPendingCommand: true
        )
        if finalized["rejected"] as? Bool == true {
            // Rejection is a terminal server result even though it has no
            // attachable media asset. Release both local retry receipts only
            // after recognizing that explicit terminal outcome.
            PPCommunityCommandLedger.shared.complete(key: finalizeLedgerKey)
            PPCommunityCommandLedger.shared.complete(key: prepareLedgerKey)
            throw PPCommunityError.mediaRejected
        }
        let assets = finalized["assets"] as? [[String: Any]] ?? []
        let assetIDs = assets.compactMap { $0["assetId"] as? String }
        guard assetIDs.count == sources.count else { throw PPCommunityError.invalidResponse }
        // A validated final receipt is authoritative terminal evidence for
        // this attempt (including manual-review outcomes). Only now may a
        // future explicit upload create a new prepare command.
        PPCommunityCommandLedger.shared.complete(key: finalizeLedgerKey)
        PPCommunityCommandLedger.shared.complete(key: prepareLedgerKey)
        return PPCommunityMediaResult(
            assetIDs: assetIDs,
            requiresManualReview: finalized["requiresManualReview"] as? Bool ?? false
        )
    }

    func saveAdoptionListingDraft(payload: [String: Any]) async throws -> [String: Any] {
        try await command("saveAdoptionListingDraft", payload: payload, prefix: "adoption-draft")
    }

    func submitAdoptionListing(payload: [String: Any]) async throws -> [String: Any] {
        try await command("createAdoptionListing", payload: payload, prefix: "adoption-submit")
    }

    func updateAdoptionListing(payload: [String: Any]) async throws -> [String: Any] {
        try await command("updateAdoptionListing", payload: payload, prefix: "adoption-update")
    }

    func submitAdoptionApplication(listingID: String, expectedVersion: Int, message: String,
                                   answers: [String: String], questionAnswers: [String: Any] = [:],
                                   linkedVersions: [String: Int] = [:]) async throws -> [String: Any] {
        try await applicationCommand(draft: false, listingID: listingID, expectedVersion: expectedVersion,
                                     message: message, answers: answers, questionAnswers: questionAnswers,
                                     linkedVersions: linkedVersions)
    }

    func saveAdoptionApplicationDraft(listingID: String, expectedVersion: Int, message: String,
                                      answers: [String: String], questionAnswers: [String: Any] = [:],
                                      linkedVersions: [String: Int] = [:]) async throws -> [String: Any] {
        try await applicationCommand(draft: true, listingID: listingID, expectedVersion: expectedVersion,
                                     message: message, answers: answers, questionAnswers: questionAnswers,
                                     linkedVersions: linkedVersions)
    }

    private func applicationCommand(draft: Bool, listingID: String, expectedVersion: Int, message: String,
                                    answers: [String: String], questionAnswers: [String: Any],
                                    linkedVersions: [String: Int]) async throws -> [String: Any] {
        var payload: [String: Any] = ["listingId": listingID, "expectedVersion": expectedVersion,
                                      "message": message, "answers": answers, "questionAnswers": questionAnswers]
        if !linkedVersions.isEmpty {
            guard let listingVersion = linkedVersions["expectedListingVersion"], listingVersion > 0,
                  let policyVersion = linkedVersions["questionPolicyVersion"], policyVersion >= 0 else {
                throw PPCommunityError.invalidResponse
            }
            payload["protocolVersion"] = 1
            payload["expectedListingVersion"] = listingVersion
            payload["questionPolicyVersion"] = policyVersion
        }
        return try await command(draft ? "saveAdoptionApplicationDraft" : "submitAdoptionApplication",
                                 payload: payload, prefix: draft ? "application-draft" : "application-submit")
    }

    func transitionAdoptionApplication(
        applicationID: String,
        expectedVersion: Int,
        action: String,
        reason: String = "",
        additionalPayload: [String: Any] = [:]
    ) async throws -> [String: Any] {
        var payload: [String: Any] = [
            "applicationId": applicationID,
            "expectedVersion": expectedVersion,
            "action": action,
            "reason": reason
        ]
        for (key, value) in additionalPayload where payload[key] == nil && key != "commandId" {
            payload[key] = value
        }
        return try await command(
            "transitionAdoptionApplication",
            payload: payload,
            prefix: "application-transition"
        )
    }

    func createMissingCase(payload: [String: Any]) async throws -> [String: Any] {
        try await command("createMissingPetCase", payload: payload, prefix: "missing-create")
    }

    func createFoundReport(payload: [String: Any]) async throws -> [String: Any] {
        try await command("createFoundPetReport", payload: payload, prefix: "found-create")
    }

    func submitSighting(payload: [String: Any]) async throws -> [String: Any] {
        try await command("submitPetSighting", payload: payload, prefix: "sighting-create")
    }

    func transition(_ callable: String, payload: [String: Any], prefix: String) async throws -> [String: Any] {
        try await command(callable, payload: payload, prefix: prefix)
    }

    func setSaved(_ saved: Bool, targetType: String, targetID: String) async throws -> Bool {
        let result = try await command(
            "communitySavedItemCommand",
            payload: ["action": saved ? "save" : "remove", "targetType": targetType, "targetId": targetID],
            prefix: saved ? "save" : "unsave"
        )
        return result["saved"] as? Bool ?? saved
    }

    func report(targetType: String, targetID: String, reason: String, details: String) async throws {
        _ = try await command(
            "submitCommunityReport",
            payload: ["targetType": targetType, "targetId": targetID, "reason": reason, "details": details],
            prefix: "report"
        )
    }

    func isoString(_ date: Date) -> String {
        iso8601.string(from: date)
    }

    func commandID(prefix: String) -> String {
        let safePrefix = prefix.lowercased().replacingOccurrences(of: "_", with: "-")
        return "ios-\(safePrefix)-\(UUID().uuidString.lowercased())"
    }

    func primaryImageURL(in item: [String: Any]) -> URL? {
        if let media = item["media"] as? [[String: Any]] {
            for asset in media {
                let variants = asset["variants"] as? [String: Any] ?? [:]
                for key in ["card", "detail", "thumbnail", "fullScreen"] {
                    if let variant = variants[key] as? [String: Any],
                       let rawURL = variant["url"] as? String,
                       let url = URL(string: rawURL) {
                        return url
                    }
                }
            }
        }
        if let pet = item["pet"] as? [String: Any],
           let rawURL = pet["imageURL"] as? String {
            return URL(string: rawURL)
        }
        return nil
    }

    private func page(from dictionary: [String: Any]) -> PPCommunityPage {
        PPCommunityPage(
            items: dictionary["items"] as? [[String: Any]] ?? [],
            nextCursor: dictionary["nextCursor"] as? String,
            hasMore: dictionary["hasMore"] as? Bool ?? false,
            featureDisabled: dictionary["featureDisabled"] as? Bool ?? false
        )
    }

    private func command(
        _ callable: String,
        payload: [String: Any],
        prefix: String,
        timeout: TimeInterval = 30,
        retainPendingCommand: Bool = false
    ) async throws -> [String: Any] {
        guard let uid = Auth.auth().currentUser?.uid, !uid.isEmpty else { throw PPCommunityError.signInRequired }
        var request = payload
        if request["commandId"] != nil { return try await call(callable, payload: request, timeout: timeout) }
        let pending = PPCommunityCommandLedger.shared.commandID(callable: callable, uid: uid, payload: payload, prefix: prefix)
        request["commandId"] = pending.id
        let result = try await call(callable, payload: request, timeout: timeout)
        if !retainPendingCommand { PPCommunityCommandLedger.shared.complete(key: pending.key) }
        return result
    }

    private func put(_ data: Data, at reference: StorageReference, metadata: StorageMetadata) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            reference.putData(data, metadata: metadata) { _, error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume(returning: ()) }
            }
        }
    }
}
