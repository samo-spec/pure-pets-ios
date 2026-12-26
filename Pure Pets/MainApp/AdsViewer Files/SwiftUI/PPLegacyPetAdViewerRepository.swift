import FirebaseFunctions
import Foundation

@MainActor
final class PPLegacyPetAdViewerRepository: PPPetAdViewerRepository {
    var isSignedIn: Bool {
        PPPetAdViewerLegacyBridge.isSignedIn()
    }

    var isNetworkAvailable: Bool {
        PPPetAdViewerLegacyBridge.isNetworkAvailable()
    }

    var currentUserID: String? {
        PPPetAdViewerLegacyBridge.currentUserID()
    }

    var reportingUserID: String? {
        PPPetAdViewerLegacyBridge.reportingUserID()
    }

    func makeSnapshot(for ad: PetAd) -> PPPetAdViewerSnapshot {
        let title =
            ad.adTitle?.trimmingCharacters(in: .whitespacesAndNewlines)
            ?? ""
        return PPPetAdViewerSnapshot(
            ad: ad,
            title: title,
            category: PPPetAdViewerLegacyBridge.categoryName(for: ad),
            subcategory:
                PPPetAdViewerLegacyBridge.subcategoryName(for: ad),
            location: PPPetAdViewerLegacyBridge.locationName(for: ad),
            price: PPPetAdViewerLegacyBridge.formattedPrice(for: ad),
            age: PPPetAdViewerLegacyBridge.ageText(for: ad),
            gender:
                ad.genderText.trimmingCharacters(in: .whitespacesAndNewlines),
            description:
                ad.adDescription?
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                ?? "",
            media: PPPetAdMediaItem.items(from: ad)
        )
    }

    func loadOwner(ownerID: String) async throws -> PPPetAdOwner? {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<PPPetAdOwner?, Error>) in
            PPPetAdViewerLegacyBridge.fetchOwner(id: ownerID) {
                user,
                error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(
                        returning: user.map(PPPetAdOwner.init(user:))
                    )
                }
            }
        }
    }

    func loadRelatedAds(
        for ad: PetAd,
        limit: Int
    ) async throws -> [PPPetAdRelatedItem] {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<[PPPetAdRelatedItem], Error>) in
            PPPetAdViewerLegacyBridge.fetchSimilarAds(
                for: ad,
                limit: limit
            ) { ads, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }

                var seen = Set<String>()
                let items = ads
                    .filter { $0.adID != ad.adID }
                    .map(PPPetAdRelatedItem.init(ad:))
                    .filter { seen.insert($0.id).inserted }
                continuation.resume(returning: items)
            }
        }
    }

    func loadRelatedAccessories(
        for ad: PetAd,
        limit: Int
    ) async throws -> [PPPetAdRelatedItem] {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<[PPPetAdRelatedItem], Error>) in
            PPPetAdViewerLegacyBridge.fetchAccessories(
                for: ad,
                limit: limit
            ) { accessories, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }

                var seen = Set<String>()
                let items = accessories
                    .map(PPPetAdRelatedItem.init(accessory:))
                    .filter { seen.insert($0.id).inserted }
                continuation.resume(returning: items)
            }
        }
    }

    func loadFavorite(adID: String) async throws -> Bool {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Bool, Error>) in
            PPPetAdViewerLegacyBridge.loadFavorite(adID: adID) {
                isFavorite,
                error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: isFavorite)
                }
            }
        }
    }

    func setFavorite(_ isFavorite: Bool, adID: String) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            PPPetAdViewerLegacyBridge.setFavorite(
                isFavorite,
                adID: adID
            ) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ())
                }
            }
        }
    }

    func submitReport(
        for ad: PetAd,
        reason: PPPetAdReportReason
    ) async throws {
        _ = try await submitReport(for: ad, reason: reason, details: nil)
    }

    func submitReport(
        for ad: PetAd,
        reason: PPPetAdReportReason,
        details: String?
    ) async throws -> Bool {
        let receipt = try await submitReportReceipt(for: ad, reason: reason, details: details)
        return receipt != .received
    }

    func submitReportReceipt(
        for ad: PetAd,
        reason: PPPetAdReportReason,
        details: String?
    ) async throws -> PPPetAdReportReceipt {
        try await withCheckedThrowingContinuation { continuation in
            PPPetAdViewerLegacyBridge.submitReportReceipt(
                for: ad,
                reason: reason.rawValue,
                details: details
            ) { alreadyReported, status, error in
                if let error {
                    continuation.resume(throwing: Self.reportError(error))
                } else {
                    continuation.resume(
                        returning: PPPetAdReportReceipt(alreadyReported: alreadyReported, status: status)
                    )
                }
            }
        }
    }

    nonisolated static func reportError(_ error: Error) -> Error {
        let value = error as NSError
        guard value.domain == FunctionsErrorDomain,
              let code = FunctionsErrorCode(rawValue: value.code) else { return error }
        switch code {
        case .unauthenticated: return PPPetAdReportFailure.signInRequired
        case .notFound: return PPPetAdReportFailure.missing
        case .permissionDenied, .failedPrecondition, .invalidArgument, .alreadyExists:
            return PPPetAdReportFailure.unavailable
        default: return PPPetAdReportFailure.unconfirmed
        }
    }

    func track(_ interaction: PPPetAdViewerInteraction, ad: PetAd) {
        PPPetAdViewerLegacyBridge.track(
            interactionCode: interaction.rawValue,
            ad: ad
        )
    }

    func logView(ad: PetAd) {
        PPPetAdViewerLegacyBridge.logView(for: ad)
    }

    func logContact(ad: PetAd, channelCode: Int) {
        PPPetAdViewerLegacyBridge.logContact(
            for: ad,
            channelCode: channelCode
        )
    }
}
