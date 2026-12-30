//
//  AdoptPetSwiftUIStore.swift
//  Pure Pets
//
//  Production-ready store and state management for Adopt Pet SwiftUI screens.
//

import Foundation
import SwiftUI
import UIKit
import Combine
import FirebaseFirestore
import FirebaseFunctions

func PPAdoptLang(_ key: String) -> String {
    let localized = Language.get(key, alter: key) ?? key
    return localized.isEmpty ? key : localized
}

/// Normalizes legacy English/Arabic gender values before presenting them.
/// The Firestore model remains unchanged; this only prevents a stored key such
/// as "male" from leaking into an Arabic interface.
func PPAdoptGenderLabel(_ rawValue: String?) -> String {
    let raw = rawValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    guard !raw.isEmpty else { return "" }

    let normalized = raw.lowercased()
    if normalized.contains("female") || normalized.contains("انث") || normalized.contains("أنث") || normalized.contains("بنت") {
        return PPAdoptLang("Female")
    }
    if normalized.contains("male") || normalized.contains("ذكر") || normalized.contains("ولد") {
        return PPAdoptLang("Male")
    }
    return raw
}

/// Produces a grammatically accurate, localized age representation for pets.
/// Handles singular, dual, plural (3-10), and distinguished singular (11+) forms,
/// as well as compound year and month combinations in both Arabic and English.
func PPAdoptFormattedAge(months: Int) -> String {
    guard months > 0 else { return "" }

    if Language.isRTL() {
        if months < 12 {
            if months == 1 {
                return "شهر"
            } else if months == 2 {
                return "شهران"
            } else if months >= 3 && months <= 10 {
                return "\(months) أشهر"
            } else {
                return "\(months) شهراً"
            }
        }

        let years = months / 12
        let rem = months % 12

        let yearText: String
        if years == 1 {
            yearText = "سنة"
        } else if years == 2 {
            yearText = "سنتان"
        } else if years >= 3 && years <= 10 {
            yearText = "\(years) سنوات"
        } else {
            yearText = "\(years) سنة"
        }

        if rem == 0 {
            return yearText
        }

        let monthText: String
        if rem == 1 {
            monthText = "شهر"
        } else if rem == 2 {
            monthText = "شهران"
        } else if rem >= 3 && rem <= 10 {
            monthText = "\(rem) أشهر"
        } else {
            monthText = "\(rem) شهراً"
        }

        return "\(yearText) و\(monthText)"
    } else {
        if months < 12 {
            return months == 1 ? "1 Month" : "\(months) Months"
        }

        let years = months / 12
        let rem = months % 12

        let yearText = years == 1 ? "1 Year" : "\(years) Years"
        if rem == 0 {
            return yearText
        }

        let monthText = rem == 1 ? "1 Month" : "\(rem) Months"
        return "\(yearText) & \(monthText)"
    }
}

// MARK: - Adopt Pet List Store

@MainActor
final class AdoptPetListStore: ObservableObject {
    @Published var pets: [AdoptPetModel] = []
    @Published var filteredPets: [AdoptPetModel] = []
    @Published var searchText: String = "" {
        didSet { filterDidChange() }
    }
    @Published var selectedKindID: Int = 0 { // 0 = All
        didSet { filterDidChange() }
    }
    @Published var selectedGender: String = "" { // "" = All, "male", "female"
        didSet { filterDidChange() }
    }
    @Published var selectedCityID: Int = 0 { // 0 = All
        didSet { filterDidChange() }
    }

    @Published var isLoading: Bool = true
    @Published var isRefreshing: Bool = false
    @Published var isOffline: Bool = false
    @Published var errorMessage: String? = nil
    @Published var hasReceivedInitialSnapshot: Bool = false
    @Published var hasMore: Bool = false
    @Published var isLoadingMore: Bool = false
    @Published private(set) var isRetryingCachedFeed: Bool = false
    @Published private(set) var discoveryPaused = false
    @Published private(set) var isFiltering: Bool = false
    @Published private(set) var hasUnresolvedFilters: Bool = false
    @Published private(set) var filterRevision = 0

    private var observationGeneration = 0
    private var nextCursor: String?
    private var loadTask: Task<Void, Never>?
    private var filterTask: Task<Void, Never>?
    private var isClearingFilters = false
    private var returnContext: (viewer: String, date: Date)?
    private var hasAppendedPages = false
    private var retryTask: Task<Void, Never>?
    private var moreTask: Task<Void, Never>?

    var hasOrganizationListings: Bool {
        pets.contains { !$0.organizationID.isEmpty || $0.organizationProtocol > 0 }
    }

    func preserveProfileContext(for model: AdoptPetModel) {
        // Keep deep pagination for a short read-only visit. Owners may edit or
        // remove a listing, so their return always revalidates the first page.
        let viewer = UserManager.shared().currentUser?.id ?? ""
        guard hasAppendedPages, model.organizationID.isEmpty, model.ownerID != viewer, !hasOrganizationListings,
              !hasStaleConnectionIssue, !isRefreshing, !isRetryingCachedFeed else {
            returnContext = nil
            return
        }
        returnContext = (viewer, Date())
    }

    func revalidateAfterAdding() { returnContext = nil }

    init() {
        startObserving()
    }

    deinit {
        loadTask?.cancel()
        filterTask?.cancel()
        retryTask?.cancel()
        moreTask?.cancel()
    }

    func startObserving() {
        guard loadTask == nil else { return }
        // Keep the ranked set intact across profile navigation. A manual
        // refresh is always available. Revalidate after returning from Add.
        let previous = returnContext
        returnContext = nil
        if let previous, hasReceivedInitialSnapshot, !hasUnresolvedFilters, !pets.isEmpty,
           previous.viewer == (UserManager.shared().currentUser?.id ?? ""),
           (0..<60).contains(Date().timeIntervalSince(previous.date)) {
            return
        }
        if hasUnresolvedFilters { isFiltering = true }
        let expected = observationGeneration
        loadTask = Task { @MainActor [weak self] in
            guard !Task.isCancelled, let self else { return }
            defer { if !Task.isCancelled { self.loadTask = nil } }
            guard self.observationGeneration == expected else { return }
            await self.loadPage(reset: true)
        }
    }

    func stopObserving() {
        observationGeneration += 1
        loadTask?.cancel()
        loadTask = nil
        filterTask?.cancel()
        filterTask = nil
        retryTask?.cancel()
        retryTask = nil
        moreTask?.cancel()
        moreTask = nil
        isRefreshing = false
        isRetryingCachedFeed = false
        isLoadingMore = false
        isFiltering = false
    }

    func refresh() async {
        guard !Task.isCancelled, !isRefreshing, !isFiltering, loadTask == nil else { return }
        isRefreshing = true
        if hasUnresolvedFilters { isFiltering = true }
        await loadPage(reset: true)
        isRefreshing = false
    }

    func requestRefresh() {
        guard retryTask == nil else { return }
        retryTask = Task { @MainActor [weak self] in
            guard !Task.isCancelled else { return }
            await self?.refresh()
            if !Task.isCancelled { self?.retryTask = nil }
        }
    }

    var hasStaleConnectionIssue: Bool {
        !pets.isEmpty && (isOffline || errorMessage != nil)
    }

    /// Shows the cached/offline notice only when a stale-data error exists
    /// (or while retrying from that error state), avoiding layout shifts during
    /// normal pull-to-refresh.
    var shouldShowCachedBanner: Bool {
        !hasUnresolvedFilters && (hasStaleConnectionIssue || (!pets.isEmpty && isRetryingCachedFeed))
    }

    /// Retained for existing screen call sites. Filtering is authoritative on
    /// the Community read callable, so this schedules a fresh ranked page.
    func applyFilters() {
        filterDidChange()
    }

    // Commit the sheet atomically. Its provisional values never trigger reads.
    func setBrowseFilters(kind: Int, gender: String) {
        guard kind != selectedKindID || gender != selectedGender else { return }
        isClearingFilters = true
        selectedKindID = kind
        selectedGender = gender
        isClearingFilters = false
        scheduleFilterReload(delayNanoseconds: 0)
    }

    func clearFilters() {
        isClearingFilters = true
        searchText = ""
        selectedKindID = 0
        selectedGender = ""
        selectedCityID = 0
        isClearingFilters = false
        scheduleFilterReload(delayNanoseconds: 0)
    }

    func loadNextIfNeeded(current pet: AdoptPetModel) {
        guard errorMessage == nil,
              filteredPets.suffix(4).contains(where: { $0.documentID == pet.documentID }) else { return }
        requestNextPage()
    }

    func requestNextPage() {
        guard moreTask == nil, hasMore, !hasUnresolvedFilters, !isFiltering, !isRefreshing, !isLoadingMore else { return }
        let expected = observationGeneration
        moreTask = Task { @MainActor [weak self] in
            guard !Task.isCancelled, let self else { return }
            defer { if !Task.isCancelled { self.moreTask = nil } }
            guard self.observationGeneration == expected else { return }
            await self.loadPage(reset: false)
        }
    }

    private func filterDidChange() {
        guard !isClearingFilters else { return }
        scheduleFilterReload(delayNanoseconds: 300_000_000)
    }

    private func scheduleFilterReload(delayNanoseconds: UInt64) {
        // Invalidate older requests as soon as the query changes, including during debounce.
        observationGeneration += 1
        filterRevision += 1
        returnContext = nil
        loadTask?.cancel()
        loadTask = nil
        moreTask?.cancel()
        moreTask = nil
        retryTask?.cancel()
        retryTask = nil
        isRefreshing = false
        isFiltering = true
        hasUnresolvedFilters = true
        hasMore = false
        isLoadingMore = false
        filterTask?.cancel()
        filterTask = Task { @MainActor [weak self] in
            if delayNanoseconds > 0 { try? await Task.sleep(nanoseconds: delayNanoseconds) }
            guard !Task.isCancelled else { return }
            await self?.loadPage(reset: true)
            if !Task.isCancelled { self?.filterTask = nil }
        }
    }

    private func loadPage(reset: Bool) async {
        guard !Task.isCancelled else { return }
        if reset {
            returnContext = nil
            // An offline snapshot cannot vouch for an organization that may have been revoked.
            pets.removeAll { !$0.organizationID.isEmpty || $0.organizationProtocol > 0 }
            filteredPets = pets
            moreTask?.cancel()
            moreTask = nil
            observationGeneration += 1
            isLoadingMore = false
            hasMore = false
            isRetryingCachedFeed = hasStaleConnectionIssue
            if pets.isEmpty { isLoading = true }
        } else {
            guard hasMore, nextCursor != nil, !isLoadingMore else { return }
            isLoadingMore = true
        }
        let generation = observationGeneration
        errorMessage = nil
        isOffline = false
        defer {
            if generation == observationGeneration {
                if reset {
                    isLoading = false
                    isFiltering = false
                    isRetryingCachedFeed = false
                } else {
                    isLoadingMore = false
                }
            }
        }

        do {
            var filters: [String: Any] = [:]
            if selectedKindID > 0 { filters["categoryId"] = selectedKindID }
            if !selectedGender.isEmpty { filters["gender"] = selectedGender }
            if selectedCityID > 0 { filters["cityId"] = selectedCityID }
            let page = try await PPCommunityService.shared.browseAdoption(
                query: searchText.trimmingCharacters(in: .whitespacesAndNewlines),
                filters: filters,
                cursor: reset ? nil : nextCursor,
                limit: 24
            )
            guard generation == observationGeneration, !Task.isCancelled else { return }
            discoveryPaused = page.featureDisabled
            if discoveryPaused {
                hasAppendedPages = false
                pets = []
                filteredPets = []
                nextCursor = nil
                hasMore = false
                hasReceivedInitialSnapshot = true
                hasUnresolvedFilters = false
                return
            }
            var pageIDs = Set<String>()
            let models = page.items.compactMap { item -> AdoptPetModel? in
                let identifier = item["id"] as? String ?? ""
                guard !identifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                      pageIDs.insert(identifier).inserted else { return nil }
                let model = AdoptPetModel(dictionary: item, documentID: identifier)
                return model.visibility == 0 ? model : nil
            }
            if reset {
                hasAppendedPages = false
                pets = models
                hasUnresolvedFilters = false
            } else {
                hasAppendedPages = true
                var seen = Set(pets.map(\.documentID))
                pets.append(contentsOf: models.filter { seen.insert($0.documentID).inserted })
            }
            filteredPets = pets
            let advanced = reset || nextCursor != page.nextCursor
            hasMore = page.hasMore && advanced && !(page.nextCursor ?? "").isEmpty
            nextCursor = hasMore ? page.nextCursor : nil
            hasReceivedInitialSnapshot = true
        } catch {
            guard generation == observationGeneration, !Task.isCancelled else { return }
            let nsError = error as NSError
            isOffline = nsError.domain == NSURLErrorDomain || nsError.code == 14
            errorMessage = error.localizedDescription
            if reset && pets.isEmpty { filteredPets = [] }
            if reset && !hasUnresolvedFilters && !pets.isEmpty {
                hasMore = !(nextCursor ?? "").isEmpty
            }
        }
    }
}

// MARK: - Adopt Pet Details Store

@MainActor
final class AdoptPetDetailsStore: ObservableObject {
    @Published var pet: AdoptPetModel
    @Published var isOwner: Bool
    @Published var ownerUser: UserModel? = nil
    @Published var isFavorited: Bool = false
    @Published var isLoadingOwner: Bool = true
    @Published var isDeleting: Bool = false
    @Published var isUpdatingVisibility: Bool = false
    @Published var isReporting: Bool = false
    @Published var errorMessage: String? = nil
    @Published private(set) var applicationsEnabled: Bool = false
    @Published private(set) var checkingListing = false
    @Published private(set) var listingFailure: String?
    @Published private(set) var openingApplication = false
    private var listingRequest = UUID()

    var isOrganizationListing: Bool { !pet.organizationID.isEmpty || pet.organizationProtocol > 0 }

    @Published private(set) var favoritePending = false
    private var verifiedFavoriteAccount: String?
    private let collectionName = "favoritesAdoptPets"

    init(pet: AdoptPetModel, isOwner: Bool = false) {
        self.pet = pet
        let currentUID = UserManager.shared().currentUser?.id ?? ""
        self.isOwner = pet.organizationProtocol == 0 && (isOwner || (!pet.ownerID.isEmpty && pet.ownerID == currentUID))
        checkingListing = !pet.organizationID.isEmpty || pet.organizationProtocol > 0
        loadOwnerAndFavoriteState()
    }

    func loadOwnerAndFavoriteState() {
        // Community listings expose a bounded public owner snapshot. Do not
        // fetch the full user record or private contact data for discovery.
        ownerUser = nil
        isLoadingOwner = false
        if !isOrganizationListing {
            Task { @MainActor [weak self] in
                guard let self else { return }
                do {
                    let configuration = try await PPCommunityService.shared.configuration()
                    self.applicationsEnabled = configuration.isAdoptionActive && configuration.adoptionApplicationsEnabled
                } catch { self.applicationsEnabled = false }
            }
        }
        refreshFavorite()
    }

    private func refreshFavorite(explicit: Bool = false) {
        let id = pet.documentID
        let uid = PPUniversalCellSwiftUIBridge.favoriteUserID()
        guard !favoritePending, !uid.isEmpty, !id.isEmpty else { return }
        favoritePending = true
        // Use the same account-scoped lookup as the cards, including older
        // saves which have no corresponding Community record yet.
        PPUniversalCellSwiftUIBridge.readFavorite(itemID: id, collection: collectionName) { [weak self] known, saved in
            DispatchQueue.main.async {
                guard let self else { return }
                self.favoritePending = false
                guard uid == PPUniversalCellSwiftUIBridge.favoriteUserID(), self.pet.documentID == id else {
                    self.verifiedFavoriteAccount = nil
                    self.isFavorited = false
                    return
                }
                guard known else {
                    self.verifiedFavoriteAccount = nil
                    if explicit { self.errorMessage = PPAdoptLang("universal_favorite_read_failed") }
                    return
                }
                self.verifiedFavoriteAccount = uid
                self.isFavorited = saved
            }
        }
    }

    var isOwnerContactUnavailable: Bool {
        !isLoadingOwner && ownerUser == nil
    }

    var canCallOwner: Bool {
        false
    }

    var canChatOwner: Bool {
        false
    }

    @Published private var knownApplication: (viewer: String, id: String)?
    private var applicationLookup = UUID()

    var currentApplicationID: String? {
        guard let entry = knownApplication, entry.viewer == PPCommunityService.customerUID,
              entry.id == "\(pet.documentID)_\(entry.viewer)" else { return nil }
        return entry.id
    }

    var applicationButtonTitle: String {
        if isOwner { return "community_owner_listing" }
        if currentApplicationID != nil { return "adopt_inbox_open" }
        if openingApplication { return "community_loading_title" }
        if isApplicationAvailable { return "community_apply_action" }
        return pet.status == "applications_closed" ? "community_status_applications_closed" : "community_application_unavailable"
    }

    func forgetApplicationReference() {
        applicationLookup = UUID()
        knownApplication = nil
    }

    func checkApplicationReference() async {
        let listing = pet.documentID
        guard !isOwner, let viewer = PPCommunityService.customerUID, !listing.isEmpty else {
            forgetApplicationReference()
            return
        }
        let generation = UUID()
        applicationLookup = generation
        if knownApplication?.viewer != viewer { knownApplication = nil }
        do {
            let id = try await PPCommunityService.shared.sentApplicationSummary(listingID: listing, viewer: viewer)?.id
            guard !Task.isCancelled, applicationLookup == generation,
                  viewer == PPCommunityService.customerUID, pet.documentID == listing else { return }
            knownApplication = id.map { (viewer: viewer, id: $0) }
        } catch {
            // A metadata outage must not stop browsing. The form verifies the same ID before any write.
            if applicationLookup == generation,
               viewer != PPCommunityService.customerUID || PPCommunityService.adoptionAccessLost(error) {
                forgetApplicationReference()
            }
        }
    }

    var isApplicationAvailable: Bool {
        !isOwner && !openingApplication && !checkingListing && listingFailure == nil &&
            (currentApplicationID != nil || (applicationsEnabled && pet.status == "published"))
    }

    func retryOwnerLoading() {
        loadOwnerAndFavoriteState()
    }

    func toggleFavorite() {
        let uid = PPUniversalCellSwiftUIBridge.favoriteUserID()
        guard !uid.isEmpty else {
            UserManager.showPromptOnTopController()
            return
        }
        let id = pet.documentID
        guard !favoritePending, !id.isEmpty else { return }
        guard verifiedFavoriteAccount == uid else {
            refreshFavorite(explicit: true)
            return
        }
        let save = !isFavorited
        favoritePending = true
        if !save {
            PPUniversalCellSwiftUIBridge.removeSavedAdoptionItem(id) { [weak self] error in
                DispatchQueue.main.async {
                    self?.finishFavorite(false, item: id, account: uid, succeeded: error == nil)
                }
            }
            return
        }
        Task { @MainActor [weak self] in
            guard let self else { return }
            guard uid == PPUniversalCellSwiftUIBridge.favoriteUserID() else {
                self.finishFavorite(true, item: id, account: uid, succeeded: false)
                return
            }
            let saved = try? await PPCommunityService.shared.setSaved(
                true, targetType: "adoption_listing", targetID: id
            )
            self.finishFavorite(true, item: id, account: uid, succeeded: saved == true)
        }
    }

    private func finishFavorite(_ saved: Bool, item: String, account: String, succeeded: Bool) {
        favoritePending = false
        guard account == PPUniversalCellSwiftUIBridge.favoriteUserID(), pet.documentID == item else {
            verifiedFavoriteAccount = nil
            isFavorited = false
            return
        }
        guard succeeded else {
            errorMessage = PPAdoptLang(saved ? "universal_favorite_add_failed" : "myitems_orion_remove_failed")
            refreshFavorite()
            return
        }
        isFavorited = saved
        NotificationCenter.default.post(name: Notification.Name("PPUniversalFavoriteChanged"), object: self,
            userInfo: ["userID": account, "collection": collectionName, "itemID": item, "saved": saved])
        UIAccessibility.post(notification: .announcement,
                             argument: PPAdoptLang(saved ? "universal_favorite_added" : "myitems_orion_removed"))
    }

    func contactOwnerByCall(from viewController: UIViewController?) {
        // Retained for compatibility with legacy callers. Public Community
        // discovery never exposes or invokes direct phone contact.
        presentContactUnavailable(from: viewController)
    }

    func contactOwnerByChat(from viewController: UIViewController?) {
        // Messaging is unlocked only from a server-authorized adoption
        // application, sighting, or match context.
        presentContactUnavailable(from: viewController)
    }

    private func presentContactUnavailable(from viewController: UIViewController?) {
        guard let viewController else { return }
        GM.showAlert(
            withTitle: PPAdoptLang("adopt_detail_contact_unavailable"),
            message: PPAdoptLang("adopt_detail_contact_unavailable_message"),
            imageName: "exclamationmark.triangle.fill",
            in: viewController
        )
    }

    func sharePet(from viewController: UIViewController?) {
        guard let vc = viewController else { return }
        guard isOrganizationListing else { presentShare(from: vc); return }
        guard !checkingListing else { return }
        Task { [weak self, weak vc] in
            guard let self, await self.refreshOrganization(), let vc, vc.viewIfLoaded?.window != nil,
                  vc.presentedViewController == nil else { return }
            self.presentShare(from: vc)
        }
    }

    private func presentShare(from vc: UIViewController) {
        let petTitle = pet.name.isEmpty ? PPAdoptLang("AdoptPet") : pet.name
        let detailText = pet.details
        var itemsToShare: [Any] = [petTitle, detailText]

        if !isOrganizationListing, let firstURLString = pet.imageURLs.first, let url = URL(string: firstURLString) {
            itemsToShare.append(url)
        }

        let activityVC = UIActivityViewController(activityItems: itemsToShare, applicationActivities: nil)
        if let popover = activityVC.popoverPresentationController {
            popover.sourceView = vc.view
            popover.sourceRect = CGRect(x: vc.view.bounds.midX, y: vc.view.bounds.midY, width: 0, height: 0)
            popover.permittedArrowDirections = []
        }
        vc.present(activityVC, animated: true)
    }

    func reportPet(reason: String, completion: @escaping (Result<Void, Error>) -> Void) {
        guard !isReporting else {
            completion(.failure(reportError(code: 409)))
            return
        }

        guard UserManager.shared().isUserLoggedIn() else {
            UserManager.showPromptOnTopController()
            completion(.failure(reportError(code: 401)))
            return
        }

        guard !isOwner, !pet.documentID.isEmpty else {
            completion(.failure(reportError(code: 400)))
            return
        }

        let trimmedReason = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedReason.isEmpty else {
            completion(.failure(reportError(code: 422)))
            return
        }

        // Reports are server-owned. The callable derives the reporter and
        // owner from authenticated/authoritative records, retains the original
        // case timestamps, and treats a repeat submission as idempotent.
        isReporting = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                try await PPCommunityService.shared.report(
                    targetType: "adoption_listing",
                    targetID: self.pet.documentID,
                    reason: "fake_adoption_listing",
                    details: trimmedReason
                )
                self.isReporting = false
                completion(.success(()))
            } catch {
                self.isReporting = false
                completion(.failure(error))
            }
        }
    }

    @discardableResult
    func refreshOrganization() async -> Bool {
        guard isOrganizationListing else { return true }
        let request = UUID()
        listingRequest = request
        checkingListing = true
        listingFailure = nil
        applicationsEnabled = false
        defer { if request == listingRequest { checkingListing = false } }
        do {
            let updated = try await PPCommunityService.shared.publicAdoptionListing(
                id: pet.documentID, organizationID: pet.organizationID
            )
            let configuration = try await PPCommunityService.shared.configuration()
            guard request == listingRequest else { return false }
            guard configuration.isAdoptionActive, configuration.organizationsEnabled,
                  updated.organizationProtocol == 0 || configuration.managedOrganizationAdoptionEnabled,
                  configuration.rolloutAvailable, updated.organizationProtocol == pet.organizationProtocol else {
                throw PPCommunityError.featureUnavailable
            }
            pet = updated
            applicationsEnabled = configuration.adoptionApplicationsEnabled
            return true
        } catch {
            if request == listingRequest { listingFailure = PPCommunityService.adoptionError(error) }
            return false
        }
    }

    func presentApplication(from viewController: UIViewController?) {
        guard !isOwner, !openingApplication, isApplicationAvailable,
              let source = viewController, let navigation = source.navigationController,
              navigation.topViewController === source, source.presentedViewController == nil else { return }
        if let id = currentApplicationID, let viewer = PPCommunityService.customerUID {
            PPAdoptionApplicationsController.push(from: source, viewer: viewer, id: id)
            return
        }
        openingApplication = true
        if PPCommunityService.customerUID != nil {
            resumeApplication(from: source)
            return
        }
        // The generic registration prompt rebuilds the root. Keep this exact listing on the stack.
        PPUserSigningManager.presentSignIn(from: source, success: { [weak self, weak source] _ in
            DispatchQueue.main.async {
                guard let self, let source else { return }
                self.resumeApplication(from: source)
            }
        }, failure: { [weak self] _ in
            DispatchQueue.main.async {
                self?.openingApplication = false
                self?.errorMessage = PPAdoptLang("community_error_sign_in_required")
            }
        }, cancelled: { [weak self] in
            DispatchQueue.main.async { self?.openingApplication = false }
        })
    }

    private func resumeApplication(from source: UIViewController) {
        Task { [weak self, weak source] in
            guard let self else { return }
            defer { self.openingApplication = false }
            guard let uid = PPCommunityService.customerUID else {
                self.errorMessage = PPAdoptLang("community_error_sign_in_required")
                return
            }
            if self.isOrganizationListing, !(await self.refreshOrganization()) { return }
            guard let source, let navigation = source.navigationController, navigation.topViewController === source,
                  !navigation.isBeingDismissed, !source.isBeingDismissed, uid == PPCommunityService.customerUID,
                  self.applicationsEnabled, self.pet.status == "published" else { return }
            let push = { [weak self, weak source, weak navigation] in
                guard let self, let source, let navigation, navigation.topViewController === source,
                      source.presentedViewController == nil, uid == PPCommunityService.customerUID else { return }
                let controller = PPAdoptionApplicationHostingController(listing: self.pet)
                navigation.pushViewController(controller, animated: !UIAccessibility.isReduceMotionEnabled)
            }
            if let transition = source.presentedViewController?.transitionCoordinator ?? navigation.transitionCoordinator {
                transition.animate(alongsideTransition: nil) { _ in push() }
            } else { push() }
        }
    }

    private func reportError(code: Int) -> NSError {
        NSError(
            domain: "AdoptPetDetailsStore.Report",
            code: code,
            userInfo: [NSLocalizedDescriptionKey: PPAdoptLang("adopt_detail_report_failed_message")]
        )
    }

    func togglePetVisibility(completion: @escaping (Bool) -> Void) {
        guard !pet.documentID.isEmpty else {
            completion(false)
            return
        }

        let newVisibility = pet.visibility == 0 ? 1 : 0
        isUpdatingVisibility = true

        AdoptPetManager.shared().updatePetVisibility(withID: pet.documentID, visibility: newVisibility) { [weak self] success, error in
            Task { @MainActor in
                self?.isUpdatingVisibility = false
                if success {
                    self?.pet.visibility = newVisibility
                }
                completion(success)
            }
        }
    }

    func deletePet(completion: @escaping (Bool) -> Void) {
        guard !pet.documentID.isEmpty else {
            completion(false)
            return
        }

        isDeleting = true
        AdoptPetManager.shared().deletePet(withID: pet.documentID) { [weak self] success, _ in
            Task { @MainActor in
                self?.isDeleting = false
                completion(success)
            }
        }
    }
}
