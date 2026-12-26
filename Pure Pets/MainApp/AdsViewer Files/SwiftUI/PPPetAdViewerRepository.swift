import Foundation

enum PPPetAdReportFailure: Error, Equatable {
    case signInRequired
    case unavailable
    case missing
    case offline
    case unconfirmed

    var canRetry: Bool { self == .offline || self == .unconfirmed }
}

enum PPPetAdReportReceipt: Equatable {
    case received
    case duplicate
    case previouslyReviewed

    init(alreadyReported: Bool, status: String? = nil) {
        guard alreadyReported else {
            self = .received
            return
        }
        switch status?.lowercased() {
        case "dismissed", "resolved": self = .previouslyReviewed
        default: self = .duplicate
        }
    }
}

@MainActor
protocol PPPetAdViewerRepository: AnyObject {
    var isSignedIn: Bool { get }
    var isNetworkAvailable: Bool { get }
    var currentUserID: String? { get }
    var reportingUserID: String? { get }

    func makeSnapshot(for ad: PetAd) -> PPPetAdViewerSnapshot
    func loadOwner(ownerID: String) async throws -> PPPetAdOwner?
    func loadRelatedAds(for ad: PetAd, limit: Int) async throws
        -> [PPPetAdRelatedItem]
    func loadRelatedAccessories(for ad: PetAd, limit: Int) async throws
        -> [PPPetAdRelatedItem]
    func loadFavorite(adID: String) async throws -> Bool
    func setFavorite(_ isFavorite: Bool, adID: String) async throws
    func submitReport(for ad: PetAd, reason: PPPetAdReportReason) async throws
    func submitReport(
        for ad: PetAd,
        reason: PPPetAdReportReason,
        details: String?
    ) async throws -> Bool
    func submitReportReceipt(
        for ad: PetAd,
        reason: PPPetAdReportReason,
        details: String?
    ) async throws -> PPPetAdReportReceipt
    func track(_ interaction: PPPetAdViewerInteraction, ad: PetAd)
    func logView(ad: PetAd)
    func logContact(ad: PetAd, channelCode: Int)
}

@MainActor
extension PPPetAdViewerRepository {
    var reportingUserID: String? { isSignedIn ? currentUserID : nil }

    // Existing conformers can identify a duplicate without knowing its disposition.
    func submitReportReceipt(
        for ad: PetAd,
        reason: PPPetAdReportReason,
        details: String?
    ) async throws -> PPPetAdReportReceipt {
        let duplicate = try await submitReport(for: ad, reason: reason, details: details)
        return PPPetAdReportReceipt(alreadyReported: duplicate)
    }

    func submitReport(
        for ad: PetAd,
        reason: PPPetAdReportReason,
        details: String?
    ) async throws -> Bool {
        try await submitReport(for: ad, reason: reason)
        return false
    }
}
