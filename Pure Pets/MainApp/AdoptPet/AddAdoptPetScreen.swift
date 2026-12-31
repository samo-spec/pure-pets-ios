//
//  AddAdoptPetScreen.swift
//  Pure Pets
//
//  Guided adoption listing, draft recovery and review for iPhone and iPad.
//

import SwiftUI
import UIKit
import PhotosUI
import Combine
import FirebaseAuth

// MARK: - Model Localization & Icon Helpers

extension MainKindsModel {
    var localizedName: String {
        let isRTL = Language.isRTL()
        let primary = isRTL ? (kindNameAr ?? kindName ?? "") : (kindNameEn ?? kindName ?? "")
        let fallback = isRTL ? (kindNameEn ?? kindName ?? "") : (kindNameAr ?? kindName ?? "")
        let result = primary.isEmpty ? (fallback.isEmpty ? (kindName ?? "") : fallback) : primary
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

extension SubKindModel {
    var localizedName: String {
        let isRTL = Language.isRTL()
        let primary = isRTL ? (subKindNameAr ?? subKindName ?? "") : (subKindNameEn ?? subKindName ?? "")
        let fallback = isRTL ? (subKindNameEn ?? subKindName ?? "") : (subKindNameAr ?? subKindName ?? "")
        let result = primary.isEmpty ? (fallback.isEmpty ? (subKindName ?? "") : fallback) : primary
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

extension CityModel {
    var localizedName: String {
        let isRTL = Language.isRTL()
        let primary = isRTL ? (arName ?? name ?? "") : (enName ?? name ?? "")
        let fallback = isRTL ? (enName ?? name ?? "") : (arName ?? name ?? "")
        let result = primary.isEmpty ? (fallback.isEmpty ? (name ?? "") : fallback) : primary
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

extension StateModel {
    var localizedName: String {
        let isRTL = Language.isRTL()
        let primary = isRTL ? (arName ?? "") : (enName ?? "")
        let fallback = isRTL ? (enName ?? "") : (arName ?? "")
        return primary.isEmpty ? fallback : primary
    }
}

private func PPKindIcon(for name: String) -> String {
    let lower = name.lowercased()
    if lower.contains("قطط") || lower.contains("cat") { return "cat.fill" }
    if lower.contains("كلاب") || lower.contains("dog") { return "dog.fill" }
    if lower.contains("طيور") || lower.contains("bird") { return "bird.fill" }
    if lower.contains("أرانب") || lower.contains("rabbit") { return "hare.fill" }
    if lower.contains("أسماك") || lower.contains("fish") { return "fish.fill" }
    return "pawprint.fill"
}

// MARK: - Typography

private enum AdoptFont {
    static func bold(_ size: CGFloat, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom("Beiruti-Bold", size: size, relativeTo: style)
    }

    static func medium(_ size: CGFloat, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom("Beiruti-Medium", size: size, relativeTo: style)
    }

    static func regular(_ size: CGFloat, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom("Beiruti-Regular", size: size, relativeTo: style)
    }
}

private enum AdoptFormChrome {
    static let accent = PPPetGuideStyle.action
    static let accentInk = PPPetGuideStyle.ink
    static let surface = Color(uiColor: .secondarySystemBackground)
    static let primaryText = Color.primary
}

// MARK: - Tactile Haptics Engine

private enum AdoptHaptics {
    static func selection() {
        UISelectionFeedbackGenerator().selectionChanged()
    }

    static func impactLight() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func impactMedium() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func warning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    static func error() {
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }
}

// MARK: - Press Button Style

private struct AdoptPressStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.97

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(reduceMotion || !configuration.isPressed || !isEnabled ? 1 : pressedScale)
            .opacity(!isEnabled ? 0.48 : (configuration.isPressed ? 0.88 : 1))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

// MARK: - Media Item Model

struct AdoptMediaItem: Identifiable, Equatable {
    let id: String
    var image: UIImage?
    var remoteURL: String?
    var assetID: String? = nil
    var videoURL: URL?
    var isVideo: Bool = false

    static func == (lhs: AdoptMediaItem, rhs: AdoptMediaItem) -> Bool {
        lhs.id == rhs.id && lhs.remoteURL == rhs.remoteURL && lhs.assetID == rhs.assetID && lhs.isVideo == rhs.isVideo
    }
}

// MARK: - Store & View Model

@MainActor
final class AddAdoptPetStore: ObservableObject {
    // Form Inputs
    @Published var name: String = "" {
        didSet { onFieldModified() }
    }
    @Published var selectedKind: MainKindsModel? = nil {
        didSet {
            selectedBreed = nil
            onFieldModified()
        }
    }
    @Published var selectedBreed: SubKindModel? = nil {
        didSet { onFieldModified() }
    }
    @Published var ageMonths: Int = 3 {
        didSet { onFieldModified() }
    }
    @Published var selectedGender: String = "" { // "Male" or "Female"
        didSet { onFieldModified() }
    }
    @Published var selectedCity: CityModel? = nil {
        didSet {
            selectedArea = nil
            onFieldModified()
        }
    }
    @Published var selectedArea: StateModel? = nil {
        didSet { onFieldModified() }
    }
    @Published var details: String = "" {
        didSet { onFieldModified() }
    }
    @Published var adoptionReason: String = "" {
        didSet { onFieldModified() }
    }

    // Media
    @Published var mediaItems: [AdoptMediaItem] = [] {
        didSet { onFieldModified() }
    }

    // Available Data
    @Published var availableKinds: [MainKindsModel] = []
    @Published var availableCities: [CityModel] = []
    private var cancellables = Set<AnyCancellable>()

    // 6-State Status
    @Published var isSubmitting: Bool = false
    @Published var submissionStepText: String = ""
    @Published var errorMessage: String? = nil
    @Published var isCommunityAdoptionActive: Bool = true
    @Published var communityNotice: String? = nil
    @Published var hasSavedDraft: Bool = false
    @Published var showDraftRestoredBanner: Bool = false
    @Published var guideStep = 0
    var isAwaitingConfirmation: Bool { lockedSubmissionPayload != nil }
    @Published var showUnsavedChangesDialog: Bool = false

    // Metadata
    let editingPet: AdoptPetModel?
    var isEditing: Bool { editingPet != nil }
    var submissionTitle: String {
        if let pet = editingPet, ["needs_changes", "rejected"].contains(pet.status) { return PPAdoptLang("adopt_owner_resubmit") }
        return PPAdoptLang(isEditing ? "adopt_form_save_changes" : "adopt_form_publish_action")
    }
    private var hasUserModifiedForm: Bool = false
    private var isHydrating: Bool = false
    private var draftImagePaths: [String: String] = [:]
    private var checkingConfiguration = false
    // A create command must retain the same aggregate identity across an
    // uncertain response or relaunch. The callable's command ledger can only
    // deduplicate a request when the client preserves this value.
    private var creationListingID: String = ""
    // Once a submission reaches the server boundary, preserve the complete
    // normalized payload as well as its listing identity. Reconstructing it
    // from editable fields after an unknown response changes the callable
    // fingerprint and can turn a safe retry into a duplicate command.
    private var lockedSubmissionPayload: [String: Any]?
    // Freeze the owner at presentation time. Reading UserManager dynamically
    // for a persisted draft lets an already-visible form follow a later
    // logout/account switch and cross an account boundary on the same device.
    private var draftOwnerUID: String
    private var draftPersistenceEnabled: Bool
    private var signInForGuestDraft = false
    private var authObserver: AuthStateDidChangeListenerHandle?
    @Published private(set) var accountChanged = false
    private(set) var savedStatusKey = "adopt_result_saved"

    deinit {
        if let authObserver { Auth.auth().removeStateDidChangeListener(authObserver) }
    }

    private func endEditingForAccountChange() {
        guard !accountChanged else { return }
        draftPersistenceEnabled = false
        lockedSubmissionPayload = nil
        showUnsavedChangesDialog = false
        isSubmitting = false
        accountChanged = true
        mediaItems = []
    }

    private func canSubmit(as uid: String) -> Bool {
        guard !accountChanged, draftOwnerUID == uid, PPCommunityService.customerUID == uid,
              editingPet == nil || editingPet?.ownerID == uid else {
            endEditingForAccountChange()
            return false
        }
        return true
    }

    // MARK: - Authentication Resolution Helpers

    static func resolvedCurrentUID() -> String {
        if let authUID = Auth.auth().currentUser?.uid.trimmingCharacters(in: .whitespacesAndNewlines), !authUID.isEmpty {
            return authUID
        }
        let userMgrID = (
            UserManager
                .shared().currentUser?.id ?? UserManager
                .shared().currentUser?.id ?? ""
        )
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return userMgrID
    }

    static var isUserLoggedIn: Bool {
        if UserManager.shared().isUserLoggedIn() { return true }
        if let auth = Auth.auth().currentUser, !auth.uid.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return true
        }
        return false
    }

    static var isFirebaseAuthActive: Bool {
        if let authUID = Auth.auth().currentUser?.uid.trimmingCharacters(in: .whitespacesAndNewlines), !authUID.isEmpty {
            return true
        }
        return false
    }

    func handleAuthStateRefresh() {
        guard !accountChanged else { return }
        let currentUID = PPCommunityService.customerUID
        if draftOwnerUID == "guest" {
            guard currentUID == nil || signInForGuestDraft else { endEditingForAccountChange(); return }
            return
        }
        guard currentUID == draftOwnerUID, editingPet == nil || editingPet?.ownerID == draftOwnerUID else {
            endEditingForAccountChange()
            return
        }
        draftPersistenceEnabled = true
        checkCommunityConfiguration()
        if errorMessage == PPAdoptLang("community_error_sign_in_required") {
            errorMessage = nil
        }
    }

    private func migrateDraft(from oldUID: String, to newUID: String) {
        let trimmedNewUID = newUID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !accountChanged, signInForGuestDraft, !isEditing, oldUID == "guest", draftOwnerUID == oldUID,
              !trimmedNewUID.isEmpty, trimmedNewUID != oldUID, PPCommunityService.customerUID == trimmedNewUID,
              UserDefaults.standard.object(forKey: "\(draftPrefix).create.\(trimmedNewUID)") == nil else {
            endEditingForAccountChange()
            return
        }

        let oldKey = (isEditing && editingPet?.documentID.isEmpty == false)
            ? "\(draftPrefix).edit.\(editingPet!.documentID).\(oldUID)"
            : "\(draftPrefix).create.\(oldUID)"
        let oldIdentityKey = "\(draftPrefix).create-identity.\(oldUID)"

        draftOwnerUID = trimmedNewUID
        draftPersistenceEnabled = true

        let newKey = draftDefaultsKey
        let newIdentityKey = creationIdentityDefaultsKey

        if let existingDraft = UserDefaults.standard.dictionary(forKey: oldKey) {
            UserDefaults.standard.set(existingDraft, forKey: newKey)
            UserDefaults.standard.removeObject(forKey: oldKey)
        }
        if let existingIdentity = UserDefaults.standard.string(forKey: oldIdentityKey) {
            UserDefaults.standard.set(existingIdentity, forKey: newIdentityKey)
            UserDefaults.standard.removeObject(forKey: oldIdentityKey)
        }

        let oldScope = Data(oldKey.utf8).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        
        let oldMediaDir = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("AdoptPetDrafts", isDirectory: true)
            .appendingPathComponent(oldScope, isDirectory: true)

        let newMediaDir = draftMediaDirectoryURL
        if FileManager.default.fileExists(atPath: oldMediaDir.path), oldMediaDir.path != newMediaDir.path {
            try? FileManager.default.createDirectory(at: newMediaDir.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? FileManager.default.moveItem(at: oldMediaDir, to: newMediaDir)
        }

        persistDraft(showSuccessFeedback: false)
    }

    func requestSignIn(completion: ((Bool) -> Void)? = nil) {
        persistDraft(showSuccessFeedback: false)
        signInForGuestDraft = draftOwnerUID == "guest" && !isEditing
        let presenter = AppManager.sharedInstance().topViewController()
        PPPetAdViewerLegacyBridge.presentSignIn(from: presenter) { [weak self] signedIn in
            Task { @MainActor in
                guard let self else { return }
                defer { self.signInForGuestDraft = false }
                if signedIn, let newUID = PPCommunityService.customerUID {
                    if self.signInForGuestDraft {
                        self.migrateDraft(from: self.draftOwnerUID, to: newUID)
                    }
                    guard self.canSubmit(as: newUID) else { completion?(false); return }
                    self.errorMessage = nil
                    self.handleAuthStateRefresh()
                    completion?(true)
                } else {
                    completion?(false)
                }
            }
        }
    }

    // Persistence Keys
    private let draftPrefix = "pp.add_adopt_pet.draft"
    private var draftDefaultsKey: String {
        if let editingDocID = editingPet?.documentID, !editingDocID.isEmpty {
            return "\(draftPrefix).edit.\(editingDocID).\(draftOwnerUID)"
        }
        return "\(draftPrefix).create.\(draftOwnerUID)"
    }

    private var creationIdentityDefaultsKey: String {
        return "\(draftPrefix).create-identity.\(draftOwnerUID)"
    }

    // Draft media must be scoped to the same account/form identity as the
    // UserDefaults payload. A shared `draft_0.jpg` path could otherwise let a
    // second account on the same device overwrite—or later see—the first
    // account's unfinished local media.
    private var draftMediaDirectoryURL: URL {
        let scope = Data(draftDefaultsKey.utf8).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("AdoptPetDrafts", isDirectory: true)
            .appendingPathComponent(scope, isDirectory: true)
    }

    private func isOwnedDraftMediaPath(_ rawPath: String) -> Bool {
        guard rawPath.hasPrefix("/") else { return false }
        let fileURL = URL(fileURLWithPath: rawPath).standardizedFileURL
        let directoryPath = draftMediaDirectoryURL.standardizedFileURL.path + "/"
        return fileURL.path.hasPrefix(directoryPath)
    }

    private func removeOwnedDraftMedia() {
        // The target is a deterministic child of the application's temporary
        // directory and contains only this account/form's cache namespace.
        try? FileManager.default.removeItem(at: draftMediaDirectoryURL)
    }

    init(pet: AdoptPetModel? = nil) {
        self.editingPet = pet
        let currentUID = PPCommunityService.customerUID ?? ""
        let hasUser = !currentUID.isEmpty
        self.draftOwnerUID = hasUser ? currentUID : "guest"
        self.draftPersistenceEnabled = true
        if let existingID = pet?.documentID, !existingID.isEmpty {
            self.creationListingID = existingID
        } else if hasUser {
            let persisted = UserDefaults.standard.string(forKey: creationIdentityDefaultsKey)
            self.creationListingID = (persisted?.isEmpty == false ? persisted : nil) ?? UUID().uuidString.lowercased()
            UserDefaults.standard.set(self.creationListingID, forKey: creationIdentityDefaultsKey)
        } else {
            let guestIdentityKey = "\(draftPrefix).create-identity.guest"
            let persisted = UserDefaults.standard.string(forKey: guestIdentityKey)
            self.creationListingID = (persisted?.isEmpty == false ? persisted : nil) ?? UUID().uuidString.lowercased()
            UserDefaults.standard.set(self.creationListingID, forKey: guestIdentityKey)
        }
        NotificationCenter.default.publisher(for: NSNotification.Name("CitiesManagerDidUpdateNotification"))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.refreshCities()
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: NSNotification.Name("MainKindsUpdatedNotification"))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.refreshKinds()
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: NSNotification.Name("UserDidLoginNotification"))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.handleAuthStateRefresh()
            }
            .store(in: &cancellables)

        authObserver = Auth.auth().addStateDidChangeListener { [weak self] _, _ in
            DispatchQueue.main.async { [weak self] in self?.handleAuthStateRefresh() }
        }

        if let pet, !hasUser || pet.ownerID != currentUID {
            endEditingForAccountChange()
            return
        }

        loadDomainData()
        if pet != nil {
            hydrateFromEditingPet()
        }
        // Edit drafts use an account-and-listing-scoped key, so restoring one
        // after the live model hydration is safe and lets an uncertain update
        // retry the exact same versioned payload after an app relaunch.
        checkAndRestoreDraft()
        checkCommunityConfiguration()
    }

    // MARK: - Community Feature Preflight

    func checkCommunityConfiguration() {
        guard !checkingConfiguration, !accountChanged else { return }
        checkingConfiguration = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.checkingConfiguration = false }
            do {
                let config = try await PPCommunityService.shared.configuration()
                if !config.communityEnabled || !config.adoptionEnabled {
                    self.isCommunityAdoptionActive = false
                    self.communityNotice = PPAdoptLang("community_error_feature_unavailable")
                } else if !config.rolloutAvailable {
                    // Advisory notice: rollout stage is constrained, but allow drafting and server evaluation
                    self.isCommunityAdoptionActive = true
                    self.communityNotice = PPAdoptLang("community_unavailable_message")
                } else {
                    self.isCommunityAdoptionActive = true
                    self.communityNotice = nil
                }
            } catch {
                // Keep resilient default state during offline drafting
                self.isCommunityAdoptionActive = true
                self.communityNotice = nil
            }
        }
    }

    // MARK: - Domain Data

    func loadDomainData() {
        refreshKinds()
        refreshCities()
        if availableCities.isEmpty {
            CitiesManager.shared().loadData()
        }
    }

    func refreshKinds() {
        let kinds = (MainKindsArrayManager.shared().visibleMainKindsSnapshot() as? [MainKindsModel])
            ?? (MainKindsArrayManager.shared().mainKindsArray as? [MainKindsModel])
            ?? []
        self.availableKinds = kinds
    }

    func refreshCities() {
        let cities = (CitiesManager.shared().citiesForCurrentCountry() as? [CityModel])
            ?? (CitiesManager.shared().qatarCountry()?.cities as? [CityModel])
            ?? []
        self.availableCities = cities
    }

    var availableBreeds: [SubKindModel] {
        guard let kind = selectedKind else { return [] }
        let fromKind = (kind.subKindsArray as? [SubKindModel]) ?? []
        if !fromKind.isEmpty { return fromKind }
        return (MainKindsArrayManager.shared().getSubKindArray(kind.id) as? [SubKindModel]) ?? []
    }

    var availableAreas: [StateModel] {
        guard let city = selectedCity else { return [] }
        return (city.states as? [StateModel]) ?? []
    }

    // MARK: - Hydration

    private func hydrateFromEditingPet() {
        guard let pet = editingPet else { return }
        isHydrating = true

        self.name = pet.name ?? ""
        self.ageMonths = max(1, pet.ageMonths)
        self.details = pet.details ?? ""
        self.adoptionReason = pet.adoptionReason ?? ""

        // Normalize Gender
        let rawGender = (pet.gender ?? "").lowercased()
        if rawGender.contains("female") || rawGender.contains("انث") || rawGender.contains("أنث") {
            self.selectedGender = "Female"
        } else if rawGender.contains("male") || rawGender.contains("ذكر") {
            self.selectedGender = "Male"
        } else {
            self.selectedGender = pet.gender ?? ""
        }

        // Find Species
        if let match = availableKinds.first(where: { $0.id == pet.kindID }) {
            self.selectedKind = match
            if let breedMatch = (match.subKindsArray as? [SubKindModel])?.first(where: { $0.id == pet.breedID }) {
                self.selectedBreed = breedMatch
            }
        }

        // Find City & Area
        if let cityMatch = availableCities.first(where: { $0.cityID == pet.cityID }) {
            self.selectedCity = cityMatch
        } else if pet.cityID > 0 {
            self.selectedCity = CitiesManager.shared().city(byID: pet.cityID)
        }
        if let city = selectedCity, let states = city.states as? [StateModel] {
            let loc = pet.locationDisplayName ?? ""
            if let match = states.first(where: { state in
                [state.arName, state.enName].compactMap { $0 }.contains { !$0.isEmpty && loc.contains($0) }
            }) {
                self.selectedArea = match
            }
        }

        // The server's ordered asset IDs are authoritative. The model omits
        // unavailable variants from imageURLs, so a shorter URL list cannot
        // be used positionally to identify a cover or a replacement target.
        let metadata = pet.imageMeta ?? []
        let metadataIDs = metadata.map { ($0["assetId"] as? String) ?? "" }
        let orderedIDs = pet.mediaAssetIDs.isEmpty ? metadataIDs : pet.mediaAssetIDs
        let urlsAligned = metadata.isEmpty ? (orderedIDs.isEmpty || orderedIDs.count == pet.imageURLs.count)
                                           : metadata.count == pet.imageURLs.count
        let count = orderedIDs.isEmpty ? pet.imageURLs.count : orderedIDs.count
        self.mediaItems = (0..<count).map { index in
            let assetID = orderedIDs.indices.contains(index) ? orderedIDs[index] : ""
            let sourceIndex = !assetID.isEmpty && metadataIDs.contains(where: { !$0.isEmpty })
                ? metadataIDs.firstIndex(of: assetID)
                : index
            let url: String?
            let video: Bool
            if let sourceIndex {
                url = urlsAligned && pet.imageURLs.indices.contains(sourceIndex) ? pet.imageURLs[sourceIndex] : nil
                video = metadata.indices.contains(sourceIndex)
                    && (metadata[sourceIndex]["type"] as? String)?.contains("video") == true
            } else {
                url = nil
                video = false
            }
            return AdoptMediaItem(id: "remote_\(index)", remoteURL: url,
                                  assetID: assetID.isEmpty ? nil : assetID, isVideo: video)
        }

        isHydrating = false
        hasUserModifiedForm = false
    }

    // MARK: - Draft Engine

    private func checkAndRestoreDraft() {
        guard draftPersistenceEnabled else {
            hasSavedDraft = false
            return
        }

        let data = UserDefaults.standard.dictionary(forKey: draftDefaultsKey)
        if let pet = editingPet, let version = data?["listingVersion"] as? Int, version != pet.version {
            hasSavedDraft = false
            return
        }

        guard let data else {
            hasSavedDraft = false
            return
        }

        hasSavedDraft = true
        isHydrating = true

        if let n = data["name"] as? String { self.name = n }
        if let a = data["age"] as? Int, a > 0 { self.ageMonths = a }
        if let g = data["gender"] as? String { self.selectedGender = g }
        if let d = data["details"] as? String { self.details = d }
        if let reason = data["adoptionReason"] as? String { self.adoptionReason = reason }
        if !isEditing, let listingID = data["creationListingID"] as? String, !listingID.isEmpty {
            self.creationListingID = listingID
            UserDefaults.standard.set(listingID, forKey: creationIdentityDefaultsKey)
        }

        if let kID = data["kindID"] as? Int,
           let kind = availableKinds.first(where: { $0.id == kID }) {
            self.selectedKind = kind
            if let bID = data["breedID"] as? Int,
               let breed = (kind.subKindsArray as? [SubKindModel])?.first(where: { $0.id == bID }) {
                self.selectedBreed = breed
            }
        }

        if let cID = data["cityID"] as? Int,
           let city = availableCities.first(where: { $0.cityID == cID }) {
            self.selectedCity = city
            if let aID = data["areaID"] as? Int,
               let area = (city.states as? [StateModel])?.first(where: { $0.stateID == aID }) {
                self.selectedArea = area
            }
        }

        // New drafts retain the complete media order and every finalized
        // server asset identity. That lets an interrupted create retry its
        // original immutable media payload, including a video whose local
        // picker URL is no longer available after relaunch.
        if let manifest = data["mediaManifest"] as? [[String: Any]] {
            let restoredItems = manifest.prefix(8).compactMap { entry -> AdoptMediaItem? in
                let assetID = (entry["assetID"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                let remoteURL = (entry["remoteURL"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                let isVideo = entry["isVideo"] as? Bool ?? false
                let image: UIImage?
                if let path = entry["imagePath"] as? String,
                   self.isOwnedDraftMediaPath(path),
                   FileManager.default.fileExists(atPath: path) {
                    image = UIImage(contentsOfFile: path)
                } else {
                    image = nil
                }

                let hasAsset = !(assetID ?? "").isEmpty
                let hasRemoteURL = !(remoteURL ?? "").isEmpty
                // Unprocessed videos cannot safely survive a picker session:
                // retaining only their thumbnail would accidentally upload an
                // image in place of the original video on retry.
                guard image != nil || hasAsset || hasRemoteURL,
                      !(isVideo && !hasAsset && !hasRemoteURL) else {
                    return nil
                }
                let storedID = (entry["id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                let itemID = (storedID?.isEmpty == false ? storedID : nil) ?? UUID().uuidString
                if image != nil, let path = entry["imagePath"] as? String {
                    self.draftImagePaths[itemID] = path
                }
                return AdoptMediaItem(
                    id: itemID,
                    image: image,
                    remoteURL: hasRemoteURL ? remoteURL : nil,
                    assetID: hasAsset ? assetID : nil,
                    isVideo: isVideo
                )
            }
            // An empty manifest is an explicit removal, including during correction.
            self.mediaItems = restoredItems
        } else if let paths = data["imagePaths"] as? [String] {
            // Compatibility for drafts saved before the complete media
            // manifest was introduced.
            let assetIDs = data["imageAssetIDs"] as? [String] ?? []
            var restoredItems: [AdoptMediaItem] = []
            for (index, path) in paths.enumerated() {
                if isOwnedDraftMediaPath(path),
                   FileManager.default.fileExists(atPath: path),
                   let img = UIImage(contentsOfFile: path) {
                    let savedAssetID = assetIDs.indices.contains(index) ? assetIDs[index] : ""
                    let assetID = savedAssetID.isEmpty ? nil : savedAssetID
                    restoredItems.append(AdoptMediaItem(id: UUID().uuidString, image: img, assetID: assetID))
                }
            }
            if !restoredItems.isEmpty {
                self.mediaItems = restoredItems
            }
        }

        if let lockedPayload = data["lockedSubmissionPayload"] as? [String: Any],
           JSONSerialization.isValidJSONObject(lockedPayload) {
            self.lockedSubmissionPayload = lockedPayload
        }

        let savedStep = min(4, max(0, data["guideStep"] as? Int ?? 0))
        guideStep = isAwaitingConfirmation ? 4 : min(savedStep, firstUnfinishedStep ?? 4)
        isHydrating = false
        hasUserModifiedForm = false
        showDraftRestoredBanner = true

        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) { [weak self] in
            self?.showDraftRestoredBanner = false
        }
    }

    @discardableResult
    func saveDraft() -> Bool {
        guard !isSubmitting, !isAwaitingConfirmation else { return false }
        return persistDraft(showSuccessFeedback: true)
    }

    @discardableResult
    private func persistDraft(
        showSuccessFeedback: Bool,
        submissionPayload: [String: Any]? = nil
    ) -> Bool {
        guard !accountChanged, draftPersistenceEnabled else { return false }
        if let submissionPayload,
           JSONSerialization.isValidJSONObject(submissionPayload) {
            lockedSubmissionPayload = submissionPayload
        }
        var dict: [String: Any] = [
            "name": name,
            "age": ageMonths,
            "guideStep": guideStep,
            "gender": selectedGender,
            "details": details,
            "adoptionReason": adoptionReason,
            "creationListingID": creationListingID,
            "timestamp": Date().timeIntervalSince1970
        ]
        if let pet = editingPet { dict["listingVersion"] = pet.version }
        if let k = selectedKind { dict["kindID"] = k.id }
        if let b = selectedBreed { dict["breedID"] = b.id }
        if let c = selectedCity { dict["cityID"] = c.cityID }
        if let a = selectedArea { dict["areaID"] = a.stateID }

        // Cache local images
        let tempDirectory = draftMediaDirectoryURL
        try? FileManager.default.createDirectory(at: tempDirectory, withIntermediateDirectories: true)

        var imagePaths: [String] = []
        var imageAssetIDs: [String] = []
        var mediaManifest: [[String: Any]] = []
        for item in mediaItems {
            var entry: [String: Any] = [
                "id": item.id,
                "assetID": item.assetID ?? "",
                "remoteURL": item.remoteURL ?? "",
                "isVideo": item.isVideo
            ]
            if let image = item.image {
                // A reorder must never overwrite the previous cover. Each new
                // selection gets a stable path under this owner’s draft directory.
                let path: String?
                if let existing = draftImagePaths[item.id],
                   isOwnedDraftMediaPath(existing), FileManager.default.fileExists(atPath: existing) {
                    path = existing
                } else {
                    let url = tempDirectory.appendingPathComponent(UUID().uuidString + ".jpg")
                    if let data = image.jpegData(compressionQuality: 0.75),
                       (try? data.write(to: url, options: .atomic)) != nil {
                        path = url.path
                        draftImagePaths[item.id] = url.path
                    } else {
                        path = nil
                    }
                }
                if let path {
                    imagePaths.append(path)
                    imageAssetIDs.append(item.assetID ?? "")
                    entry["imagePath"] = path
                } else if showSuccessFeedback {
                    errorMessage = PPAdoptLang("pp.guide.adopt.saveError")
                    return false
                }
            }
            mediaManifest.append(entry)
        }
        dict["imagePaths"] = imagePaths
        dict["imageAssetIDs"] = imageAssetIDs
        dict["mediaManifest"] = mediaManifest
        if let lockedSubmissionPayload,
           JSONSerialization.isValidJSONObject(lockedSubmissionPayload) {
            dict["lockedSubmissionPayload"] = lockedSubmissionPayload
        }

        UserDefaults.standard.set(dict, forKey: draftDefaultsKey)
        if !isEditing { UserDefaults.standard.set(creationListingID, forKey: creationIdentityDefaultsKey) }
        hasSavedDraft = true
        if showSuccessFeedback {
            if errorMessage == PPAdoptLang("pp.guide.adopt.saveError") { errorMessage = nil }
            hasUserModifiedForm = false
            AdoptHaptics.success()
        }
        return true
    }

    func clearDraft() {
        removeOwnedDraftMedia()
        lockedSubmissionPayload = nil
        if draftPersistenceEnabled {
            UserDefaults.standard.removeObject(forKey: draftDefaultsKey)
            if !isEditing { UserDefaults.standard.removeObject(forKey: creationIdentityDefaultsKey) }
        }
        hasSavedDraft = false
    }

    private func unlockDefinitivelyRejectedSubmission(after error: Error?) {
        guard let error,
              lockedSubmissionPayload != nil,
              !PPCommunityService.shouldRetainPendingSubmission(after: error) else {
            return
        }
        // The callable confirmed that this payload did not commit. Keep the
        // user's form and processed media, but let the next submit build a
        // corrected request rather than silently resending stale input.
        lockedSubmissionPayload = nil
        persistDraft(showSuccessFeedback: false)
    }

    private func onFieldModified() {
        guard !isHydrating else { return }
        hasUserModifiedForm = true
    }

    var canDismissSafely: Bool {
        !hasUserModifiedForm
    }

    // MARK: - Guide validation

    var hasName: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var hasKind: Bool {
        selectedKind != nil
    }

    var hasBreed: Bool {
        selectedBreed != nil
    }

    var hasAge: Bool {
        ageMonths > 0
    }

    var hasGender: Bool {
        !selectedGender.isEmpty
    }

    var hasCity: Bool {
        selectedCity != nil
    }

    var hasArea: Bool {
        availableAreas.isEmpty || selectedArea != nil
    }

    var hasMedia: Bool {
        !mediaItems.isEmpty
    }

    var hasAdoptionReason: Bool {
        !adoptionReason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var hasDetails: Bool {
        !details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var firstUnfinishedStep: Int? {
        if !hasMedia || !hasName { return 0 }
        if !hasKind || !hasBreed || !hasAge || !hasGender { return 1 }
        if !hasDetails || !hasAdoptionReason { return 2 }
        if !hasCity || !hasArea { return 3 }
        return nil
    }

    var isFormReadyToSubmit: Bool {
        isAwaitingConfirmation || firstUnfinishedStep == nil
    }

    // MARK: - Media Actions

    func addImages(_ images: [UIImage]) {
        guard !images.isEmpty else { return }
        let remaining = max(0, 8 - mediaItems.count)
        guard remaining > 0 else { return }

        let toAdd = Array(images.prefix(remaining))
        for img in toAdd {
            mediaItems.append(AdoptMediaItem(id: UUID().uuidString, image: img))
        }
        AdoptHaptics.impactLight()
    }

    func addVideo(url: URL, thumbnail: UIImage?) {
        guard mediaItems.count < 8 else { return }
        mediaItems.append(
            AdoptMediaItem(
                id: UUID().uuidString,
                image: thumbnail,
                videoURL: url,
                isVideo: true
            )
        )
        AdoptHaptics.impactMedium()
    }

    func removeMedia(at index: Int) {
        guard mediaItems.indices.contains(index) else { return }
        mediaItems.remove(at: index)
        AdoptHaptics.selection()
    }

    // MARK: - Submit / Publish Flow

    func submitForm(completion: @escaping (Bool) -> Void) {
        guard !accountChanged else { return }
        guard !isSubmitting, isCommunityAdoptionActive else { return }
        guard isFormReadyToSubmit else {
            AdoptHaptics.error()
            guideStep = firstUnfinishedStep ?? 0
            return
        }

        guard Self.isUserLoggedIn && Self.isFirebaseAuthActive else {
            AdoptHaptics.warning()
            persistDraft(showSuccessFeedback: false)
            errorMessage = PPAdoptLang("community_error_sign_in_required")
            requestSignIn { [weak self] success in
                if success {
                    self?.submitForm(completion: completion)
                }
            }
            return
        }

        let currentUID = Self.resolvedCurrentUID()
        guard !currentUID.isEmpty else {
            AdoptHaptics.warning()
            persistDraft(showSuccessFeedback: false)
            errorMessage = PPAdoptLang("community_error_sign_in_required")
            requestSignIn { [weak self] success in
                if success {
                    self?.submitForm(completion: completion)
                }
            }
            return
        }

        guard canSubmit(as: currentUID) else { return }

        isSubmitting = true
        errorMessage = nil
        submissionStepText = isEditing ? PPAdoptLang("adopt_form_saving_changes") : PPAdoptLang("adopt_form_publishing_listing")

        let listingID = editingPet?.documentID.isEmpty == false ? editingPet!.documentID : creationListingID
        let petID = editingPet?.petID.isEmpty == false ? editingPet!.petID : listingID

        Task { @MainActor [weak self] in
            guard let self, self.canSubmit(as: currentUID) else { return }
            do {
                let payload: [String: Any]
                if let lockedSubmissionPayload = self.lockedSubmissionPayload {
                    payload = lockedSubmissionPayload
                } else {
                    self.submissionStepText = PPAdoptLang("adopt_form_uploading_media")
                    let orderedItems = self.mediaItems
                    let pendingMedia = try await Task.detached(priority: .userInitiated) { () throws -> [(index: Int, source: PPCommunityMediaSource)] in
                        var prepared: [(index: Int, source: PPCommunityMediaSource)] = []
                        for (index, item) in orderedItems.enumerated() where item.assetID == nil {
                            // Never submit a different cover by silently skipping a remote
                            // selection with no attachable asset identity.
                            if item.isVideo, let url = item.videoURL {
                                prepared.append((index, try PPCommunityMediaSource(videoURL: url)))
                            } else if !item.isVideo, let image = item.image {
                                prepared.append((index, try PPCommunityMediaSource(image: image)))
                            } else {
                                throw PPCommunityError.missingMedia
                            }
                        }
                        return prepared
                    }.value
                    guard self.canSubmit(as: currentUID) else { return }
                    guard self.mediaItems == orderedItems else { throw PPCommunityError.missingMedia }
                    var assetIDs = self.mediaItems.compactMap(\.assetID)
                    if !pendingMedia.isEmpty {
                        let media = try await PPCommunityService.shared.uploadMedia(
                            pendingMedia.map(\.source),
                            contextType: "adoption_listing",
                            contextID: listingID
                        )
                        guard self.canSubmit(as: currentUID) else { return }
                        guard self.mediaItems == orderedItems,
                              media.assetIDs.count == pendingMedia.count else { throw PPCommunityError.invalidResponse }
                        for (offset, pending) in pendingMedia.enumerated() {
                            self.mediaItems[pending.index].assetID = media.assetIDs[offset]
                        }
                        // Persist the processed asset identities before the listing
                        // write. A timeout after media finalization can then retry
                        // the same listing payload rather than uploading duplicates.
                        self.persistDraft(showSuccessFeedback: false)
                        assetIDs = self.mediaItems.compactMap(\.assetID)
                    }
                    var seenAssetIDs = Set<String>()
                    assetIDs = Array(assetIDs.filter { seenAssetIDs.insert($0).inserted }.prefix(8))
                    guard !assetIDs.isEmpty else { throw PPCommunityError.missingMedia }

                    let cityName = self.selectedCity?.localizedName ?? self.selectedCity?.name ?? ""
                    let districtName = self.selectedArea?.localizedName ?? self.selectedArea?.arName ?? ""
                    let countryCode = self.selectedCity?.country?.iso ?? self.selectedCity?.country?.countryCode ?? CountryModel.safeCurrentCountryISOCode() ?? ""
                    payload = [
                        "listingId": listingID,
                        "petId": petID,
                        "expectedVersion": self.editingPet?.version ?? 0,
                        "title": self.name.trimmingCharacters(in: .whitespacesAndNewlines),
                        "description": self.details.trimmingCharacters(in: .whitespacesAndNewlines),
                        "adoptionReason": self.adoptionReason.trimmingCharacters(in: .whitespacesAndNewlines),
                        "requirements": [],
                        "location": ["countryCode": countryCode, "city": cityName, "district": districtName],
                        "story": self.details.trimmingCharacters(in: .whitespacesAndNewlines),
                        "medicalNotes": "",
                        "organizationId": self.editingPet?.organizationID ?? "",
                        "mediaAssetIds": assetIDs,
                        "compatibility": [
                            "children": "unknown", "dogs": "unknown", "cats": "unknown",
                            "apartment": "unknown", "experienceLevel": "unknown"
                        ],
                        "profile": [
                            "name": self.name.trimmingCharacters(in: .whitespacesAndNewlines),
                            "categoryId": self.selectedKind?.id ?? 0,
                            "breedId": self.selectedBreed?.id ?? 0,
                            "breed": self.selectedBreed?.subKindNameAr ?? self.selectedBreed?.subKindNameEn ?? "",
                            "cityId": self.selectedCity?.cityID ?? 0,
                            "stateId": self.selectedArea?.stateID ?? 0,
                            "district": districtName,
                            "ageInMonths": self.ageMonths,
                            "gender": self.selectedGender.lowercased(),
                            "size": "",
                            "colors": [],
                            "distinctiveMarks": ""
                        ]
                    ]
                    // Persist the complete, normalized request before the
                    // callable. If its acknowledgement is lost, a retry uses
                    // the same command fingerprint and immutable media order.
                    self.persistDraft(
                        showSuccessFeedback: false,
                        submissionPayload: payload
                    )
                }

                self.submissionStepText = self.isEditing ? PPAdoptLang("adopt_form_saving_changes") : PPAdoptLang("adopt_form_publishing_listing")
                guard self.canSubmit(as: currentUID) else { return }
                let result: [String: Any]
                if self.isEditing {
                    result = try await PPCommunityService.shared.updateAdoptionListing(payload: payload)
                } else {
                    result = try await PPCommunityService.shared.submitAdoptionListing(payload: payload)
                }
                guard self.canSubmit(as: currentUID) else { return }
                guard result["listingId"] as? String == listingID, result["ok"] as? Bool == true,
                      let status = result["status"] as? String else { throw PPCommunityError.invalidResponse }
                switch status {
                case "pending_review": self.savedStatusKey = "adopt_result_review"
                case "published": self.savedStatusKey = "adopt_result_live"
                default: self.savedStatusKey = "adopt_result_saved"
                }
                self.handlePersistenceResult(success: true, error: nil, completion: completion)
            } catch {
                guard self.canSubmit(as: currentUID) else { return }
                self.handlePersistenceResult(success: false, error: error, completion: completion)
            }
        }
    }

    private func handlePersistenceResult(success: Bool, error: Error?, completion: @escaping (Bool) -> Void) {
        isSubmitting = false
        if success {
            self.clearDraft()
            AdoptHaptics.success()
            completion(true)
        } else {
            self.unlockDefinitivelyRejectedSubmission(after: error)
            self.errorMessage = PPCommunityService.userFacingErrorMessage(for: error)
            AdoptHaptics.error()
            completion(false)
        }
    }
}

// MARK: - Guided adoption editor

private struct AdoptionCorrectionNote: View {
    let pet: AdoptPetModel?
    var body: some View {
        if let pet, pet.status == "needs_changes", !pet.listingCorrection.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text(PPAdoptLang("adopt_owner_changes"))
                    .font(.headline).accessibilityAddTraits(.isHeader)
                Text(verbatim: pet.listingCorrection).font(.body).textSelection(.enabled)
            }
            .foregroundStyle(AdoptFormChrome.primaryText)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(AdoptFormChrome.surface, in: RoundedRectangle(cornerRadius: 14))
        }
    }
}

struct AddAdoptPetScreen: View {
    @State private var showingResult = false
    @StateObject private var store: AddAdoptPetStore
    @State private var isRTL = Language.isRTL()
    let onDismiss: () -> Void
    let onSuccess: () -> Void

    init(pet: AdoptPetModel? = nil, onDismiss: @escaping () -> Void, onSuccess: @escaping () -> Void) {
        _store = StateObject(wrappedValue: AddAdoptPetStore(pet: pet))
        self.onDismiss = onDismiss
        self.onSuccess = onSuccess
    }

    var body: some View {
        ZStack {
            Color(uiColor: .systemBackground).ignoresSafeArea()
            if store.accountChanged {
                Text(PPAdoptLang("adopt_account_changed")).padding().onAppear(perform: onDismiss)
            } else if showingResult {
                receipt
            } else {
                AdoptionGuide(store: store, onDismiss: requestClose, onSuccess: { showingResult = true })
                    .disabled(store.isSubmitting)
                    .accessibilityHidden(store.isSubmitting)
                if store.isSubmitting {
                    Color(uiColor: .systemBackground).opacity(0.9).ignoresSafeArea()
                    ProgressView(store.submissionStepText)
                        .font(AdoptFont.bold(19)).padding(24)
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.updatesFrequently)
                }
            }
        }
        .tint(PPPetGuideStyle.ink)
        .environment(\.layoutDirection, isRTL ? .rightToLeft : .leftToRight)
        .environment(\.locale, Locale(identifier: isRTL ? "ar" : "en"))
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("LanguageDidChangeNotification"))) { _ in
            isRTL = Language.isRTL()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("PPLanguageDidChangeNotification"))) { _ in
            isRTL = Language.isRTL()
        }
        .onAppear {
            isRTL = Language.isRTL()
            store.handleAuthStateRefresh()
        }
        .alert(PPAdoptLang("adopt_form_unsaved_title"), isPresented: $store.showUnsavedChangesDialog) {
            Button(PPAdoptLang("adopt_form_save_draft")) {
                if store.saveDraft() { onDismiss() }
            }
            Button(PPAdoptLang("adopt_form_discard_action"), role: .destructive) {
                store.clearDraft()
                onDismiss()
            }
            Button(PPAdoptLang("Cancel"), role: .cancel) {}
        } message: {
            Text(PPAdoptLang("adopt_form_unsaved_message"))
        }
    }

    private func requestClose() {
        guard !store.isSubmitting else { return }
        if store.canDismissSafely || store.isAwaitingConfirmation {
            onDismiss()
        } else {
            store.showUnsavedChangesDialog = true
        }
    }

    private var receipt: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Image(systemName: store.savedStatusKey == "adopt_result_review" ? "clock" : "checkmark.circle")
                    .font(.largeTitle).foregroundColor(AdoptFormChrome.accentInk)
                    .accessibilityHidden(true)
                Text(verbatim: store.name).font(AdoptFont.bold(30, relativeTo: .title))
                    .accessibilityAddTraits(.isHeader)
                Text(PPAdoptLang(store.savedStatusKey)).font(AdoptFont.medium(19))
                Button(action: onSuccess) {
                    Text(PPAdoptLang("adopt_result_done"))
                        .font(AdoptFont.bold(19))
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.borderedProminent)
                .tint(AdoptFormChrome.accent)
            }
            .frame(maxWidth: 520, alignment: .leading)
            .padding(24).frame(maxWidth: .infinity)
        }
        .onAppear { UIAccessibility.post(notification: .announcement, argument: PPAdoptLang(store.savedStatusKey)) }
    }
}

private enum AdoptionGuideSheet: String, Identifiable {
    case species, breed, gender, city, area, library, camera
    var id: String { rawValue }
}

private enum AdoptionTextField: Hashable {
    case name, story, reason
}

private struct AdoptionGuide: View {
    @ObservedObject var store: AddAdoptPetStore
    let onDismiss: () -> Void
    let onSuccess: () -> Void

    @FocusState private var focused: AdoptionTextField?
    @State private var sheet: AdoptionGuideSheet?
    @State private var choosePhotoSource = false
    @State private var replacementID: String?
    @State private var lastRemoval: [AdoptMediaItem]?
    @State private var importing = false
    @State private var didSave = false
    @State private var returningToReview = false
    @State private var alertText: String?
    @ScaledMetric(relativeTo: .body) private var editorHeight: CGFloat = 128

    private var step: Int { store.guideStep }
    private var title: String {
        switch step {
        case 0: return PPAdoptLang("pp.guide.adopt.meet")
        case 1: return PPAdoptLang("pp.guide.adopt.traits")
        case 2: return PPAdoptLang("pp.guide.adopt.story")
        case 3: return PPAdoptLang("pp.guide.adopt.location")
        default: return PPAdoptLang("pp.guide.adopt.review")
        }
    }

    private var subtitle: String {
        switch step {
        case 0: return PPAdoptLang("pp.guide.adopt.meetHelp")
        case 1: return PPAdoptLang("pp.guide.adopt.traitsHelp")
        case 2: return PPAdoptLang("pp.guide.adopt.storyHelp")
        case 3: return PPAdoptLang("pp.guide.adopt.locationHelp")
        default: return PPAdoptLang(store.isAwaitingConfirmation ? "pp.guide.adopt.pending" : "pp.guide.adopt.reviewHelp")
        }
    }

    private var actionTitle: String {
        if importing { return PPAdoptLang("pp.guide.adopt.loading") }
        if store.isAwaitingConfirmation { return PPAdoptLang("pp.guide.adopt.retry") }
        if step == 4 {
            if store.firstUnfinishedStep != nil { return PPAdoptLang("pp.guide.adopt.complete") }
            return store.isEditing ? store.submissionTitle : PPAdoptLang("pp.guide.adopt.submit")
        }
        if step == 0 && !store.hasMedia { return PPAdoptLang("adopt_form_media_add_photo") }
        if step == 0 && !store.hasName { return PPAdoptLang("pp.guide.adopt.name") }
        if step == 1 && !store.hasKind { return PPAdoptLang("adopt_form_select_species") }
        if step == 1 && !store.hasBreed { return PPAdoptLang("adopt_form_select_breed") }
        if step == 1 && !store.hasGender { return PPAdoptLang("adopt_form_select_gender") }
        if step == 2 && !store.hasDetails { return PPAdoptLang("pp.guide.adopt.describe") }
        if step == 2 && !store.hasAdoptionReason { return PPAdoptLang("pp.guide.adopt.reason") }
        if step == 3 && !store.hasCity { return PPAdoptLang("adopt_form_select_city") }
        if step == 3 && !store.hasArea { return PPAdoptLang("adopt_form_select_area") }
        return PPAdoptLang(step == 3 || returningToReview ? "pp.guide.adopt.review" : "pp.guide.adopt.next")
    }

    var body: some View {
        VStack(spacing: 0) {
            navigation
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        PPPetGuideHeader(step: step, title: title, subtitle: subtitle)
                            .id("adoptPet.top")
                            .accessibilityIdentifier("adoptPet.header")
                        if store.showDraftRestoredBanner {
                            caption(PPAdoptLang("adopt_form_draft_restored"))
                        }
                        if let notice = store.communityNotice {
                            noticeView(notice)
                        }
                        if step == 0 || step == 4 {
                            AdoptionCorrectionNote(pet: store.editingPet)
                        }
                        if let error = store.errorMessage {
                            submissionError(error)
                        }
                        editorStep
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .frame(maxWidth: 640, alignment: .leading)
                    .frame(maxWidth: .infinity)
                }
                .scrollDismissesKeyboardCompat()
                .id(step)
                .accessibilityIdentifier("adoptPet.formScroll")
                .onChange(of: store.errorMessage) { error in
                    guard let error else { return }
                    proxy.scrollTo("adoptPet.top", anchor: .top)
                    UIAccessibility.post(notification: .announcement, argument: error)
                }
                .onChange(of: focused) { field in
                    guard let field else { return }
                    DispatchQueue.main.async { proxy.scrollTo(field, anchor: .center) }
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if focused == nil {
                PPPetGuideFooter(
                    step: store.isAwaitingConfirmation ? 0 : step,
                    nextTitle: actionTitle,
                    enabled: !importing && !store.isSubmitting && (step != 4 || store.isCommunityAdoptionActive),
                    back: previous, next: advance
                )
                .frame(maxWidth: 640)
                .accessibilityIdentifier(step == 4 ? "adoptPet.publishButton" : "adoptPet.continue")
            } else {
                HStack {
                    Spacer()
                    Button(PPAdoptLang("Done")) { focused = nil }
                        .font(AdoptFont.bold(18)).frame(minWidth: 44, minHeight: 44)
                }.padding(.horizontal, 20)
            }
        }
        .sheet(item: $sheet) { selection in
            sheetContent(selection)
                .environment(\.layoutDirection, Language.isRTL() ? .rightToLeft : .leftToRight)
                .environment(\.locale, Locale(identifier: Language.isRTL() ? "ar" : "en"))
        }
        .confirmationDialog(PPAdoptLang("pp.guide.adopt.photos"), isPresented: $choosePhotoSource, titleVisibility: .visible) {
            Button(PPAdoptLang("pp.guide.adopt.library")) { sheet = .library }
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button(PPAdoptLang("Take Photo")) { sheet = .camera }
            }
            Button(PPAdoptLang("Cancel"), role: .cancel) {}
        }
        .onChange(of: store.isSubmitting) { saving in
            if saving { lastRemoval = nil }
        }
        .alert(PPAdoptLang("pp.guide.adopt.photos"), isPresented: Binding(
            get: { alertText != nil }, set: { if !$0 { alertText = nil } }
        )) {
            Button(PPAdoptLang("Done"), role: .cancel) {}
        } message: { Text(alertText ?? "") }
    }

    private var navigation: some View {
        PPPetGuideNavigation(
            title: PPAdoptLang(store.isEditing ? "pp.guide.adopt.edit" : "pp.guide.adopt.title"),
            close: {
                focused = nil
                onDismiss()
            },
            draftTitle: store.isAwaitingConfirmation || importing ? nil : PPAdoptLang(didSave ? "pp.guide.adopt.saved" : "pp.guide.adopt.draft"),
            draft: {
                focused = nil
                if !importing, store.saveDraft() {
                    didSave = true
                    UIAccessibility.post(notification: .announcement, argument: PPAdoptLang("pp.guide.adopt.saved"))
                }
            }
        )
        .frame(maxWidth: 640)
        .task(id: didSave) {
            guard didSave else { return }
            try? await Task.sleep(nanoseconds: 1_700_000_000)
            if !Task.isCancelled { didSave = false }
        }
    }

    @ViewBuilder private var editorStep: some View {
        switch step {
        case 0:
            gallery
            nameField
        case 1: traits
        case 2:
            storyField(.story, title: "adopt_form_story_title", placeholder: "adopt_form_story_placeholder",
                       text: $store.details, id: "adoptPet.storyField")
            storyField(.reason, title: "community_adoption_reason_title", placeholder: "community_adoption_reason_placeholder",
                       text: $store.adoptionReason, id: "adoptPet.adoptionReasonField")
        case 3: location
        default: review
        }
    }

    private func go(to target: Int) {
        guard !store.isAwaitingConfirmation, !store.isSubmitting, !importing else { return }
        focused = nil
        store.errorMessage = nil
        store.guideStep = target
        DispatchQueue.main.async {
            UIAccessibility.post(notification: .screenChanged, argument: title)
        }
    }

    private func previous() {
        guard step > 0 else { return }
        returningToReview = false
        go(to: step - 1)
    }

    private func advance() {
        guard !importing, !store.isSubmitting else { return }
        if step == 4 {
            if !store.isAwaitingConfirmation, let gap = store.firstUnfinishedStep {
                go(to: gap)
                return
            }
            guard store.isCommunityAdoptionActive else { return }
            store.submitForm { succeeded in if succeeded { onSuccess() } }
            return
        }
        switch step {
        case 0:
            if !store.hasMedia { selectPhoto(); return }
            if !store.hasName { focused = .name; return }
        case 1:
            if !store.hasKind { sheet = .species; return }
            if !store.hasBreed { sheet = .breed; return }
            if !store.hasGender { sheet = .gender; return }
        case 2:
            if !store.hasDetails { focused = .story; return }
            if !store.hasAdoptionReason { focused = .reason; return }
        case 3:
            if !store.hasCity { sheet = .city; return }
            if !store.hasArea { sheet = .area; return }
        default: return
        }
        go(to: returningToReview ? 4 : step + 1)
        returningToReview = false
    }

    private func caption(_ text: String) -> some View {
        Text(verbatim: text)
            .foregroundColor(.secondary).font(AdoptFont.medium(17))
            .fixedSize(horizontal: false, vertical: true)
    }

    private func noticeView(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            caption(text)
            Button(PPAdoptLang("pp.guide.adopt.retry")) {
                store.checkCommunityConfiguration()
            }.frame(minHeight: 44)
        }
    }

    private func submissionError(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: message).font(AdoptFont.medium(18))
                .foregroundColor(Color.ppError)
                .fixedSize(horizontal: false, vertical: true)
            if message == PPAdoptLang("community_error_sign_in_required") {
                Button(PPAdoptLang("user_menu_login_action")) { store.requestSignIn() }
                    .frame(minHeight: 44)
            }
        }
        .accessibilityIdentifier("adoptPet.submitError")
    }

    private var nameField: some View {
        VStack(alignment: .leading, spacing: 5) {
            caption(PPAdoptLang("pp.guide.adopt.nameLabel"))
            HStack {
                TextField(PPAdoptLang("adopt_form_pet_name_placeholder"), text: $store.name)
                    .font(AdoptFont.bold(20))
                    .textInputAutocapitalization(.words)
                    .focused($focused, equals: .name)
                    .submitLabel(.done)
                    .onSubmit { focused = nil }
                    .accessibilityLabel(PPAdoptLang("pp.guide.adopt.nameLabel"))
                    .accessibilityIdentifier("adoptPet.nameField")
                if !store.name.isEmpty {
                    Button { store.name = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                            .frame(width: 44, height: 44)
                    }.accessibilityLabel(PPAdoptLang("pp.guide.clear"))
                }
            }.frame(minHeight: 44)
        }
        .padding(.vertical, 10).padding(.horizontal, 15)
        .overlay(fieldBorder(focused == .name))
        .id(AdoptionTextField.name)
    }

    private func fieldBorder(_ active: Bool) -> some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .strokeBorder(active ? PPPetGuideStyle.ink : Color(uiColor: .separator), lineWidth: active ? 1.5 : 0.6)
            .allowsHitTesting(false)
    }

    private func choice(_ titleKey: String, value: String?, placeholder: String, sheet target: AdoptionGuideSheet,
                        enabled: Bool = true) -> some View {
        Button {
            AdoptHaptics.selection()
            sheet = target
        } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    caption(PPAdoptLang(titleKey))
                    Text(verbatim: value ?? PPAdoptLang(placeholder))
                        .font(AdoptFont.bold(19)).foregroundColor(value == nil ? Color.secondary : Color.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }.frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.forward").font(.footnote).foregroundColor(.secondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 15).padding(.vertical, 12)
            .overlay(fieldBorder(false)).contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(!enabled)
        .accessibilityLabel(PPAdoptLang(titleKey))
        .accessibilityValue(value ?? PPAdoptLang(placeholder))
    }

    private var traits: some View {
        VStack(alignment: .leading, spacing: 14) {
            choice("adopt_form_species_label", value: store.selectedKind?.localizedName,
                   placeholder: "adopt_form_select_species", sheet: .species)
                .accessibilityIdentifier("adoptPet.speciesField")
            choice("adopt_form_breed_label", value: store.selectedBreed?.localizedName,
                   placeholder: store.hasKind ? "adopt_form_select_breed" : "adopt_form_select_species_first",
                   sheet: .breed, enabled: store.hasKind)
                .accessibilityIdentifier("adoptPet.breedField")
            age
            choice("adopt_form_gender_label", value: store.hasGender ? PPAdoptGenderLabel(store.selectedGender) : nil,
                   placeholder: "adopt_form_select_gender", sheet: .gender)
                .accessibilityIdentifier("adoptPet.genderField")
        }
        .accessibilityIdentifier("adoptPet.demographicsSection")
    }

    private var age: some View {
        VStack(alignment: .leading, spacing: 8) {
            caption(PPAdoptLang("adopt_form_age_label"))
            Stepper(value: $store.ageMonths, in: 1...240) {
                Text(PPAdoptFormattedAge(months: store.ageMonths))
                    .font(AdoptFont.bold(20)).fixedSize(horizontal: false, vertical: true)
            }
            .frame(minHeight: 44)
            .accessibilityLabel(PPAdoptLang("adopt_form_age_label"))
            .accessibilityValue(PPAdoptFormattedAge(months: store.ageMonths))
            .accessibilityIdentifier("adoptPet.ageField")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach([3, 6, 12, 24, 36], id: \.self) { months in
                        let selected = months == store.ageMonths
                        Button {
                            store.ageMonths = months
                            AdoptHaptics.selection()
                        } label: {
                            HStack(spacing: 4) {
                                if selected { Image(systemName: "checkmark").font(.caption).accessibilityHidden(true) }
                                Text(PPAdoptFormattedAge(months: months)).font(AdoptFont.medium(17))
                            }
                            .padding(.horizontal, 12).frame(minHeight: 44)
                            .foregroundColor(selected ? PPPetGuideStyle.ink : Color.primary)
                            .background(Color(uiColor: .secondarySystemBackground), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }
        }.padding(14).overlay(fieldBorder(false))
    }

    private func storyField(_ field: AdoptionTextField, title: String, placeholder: String,
                            text: Binding<String>, id: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(PPAdoptLang(title)).font(AdoptFont.bold(19))
            TextEditor(text: text)
                .font(AdoptFont.regular(18)).multilineTextAlignment(.leading)
                .hideScrollContentBackgroundCompat()
                .focused($focused, equals: field)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .frame(height: editorHeight)
                .overlay(fieldBorder(focused == field))
                .accessibilityLabel(PPAdoptLang(title))
                .accessibilityHint(PPAdoptLang(placeholder))
                .accessibilityIdentifier(id)
            if text.wrappedValue.isEmpty {
                caption(PPAdoptLang(placeholder))
            } else {
                Text(text.wrappedValue.count, format: .number)
                    .font(.footnote).monospacedDigit().foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .accessibilityHidden(true)
            }
        }.id(field)
    }

    private var location: some View {
        VStack(alignment: .leading, spacing: 14) {
            choice("adopt_form_city_label", value: store.selectedCity?.localizedName,
                   placeholder: "adopt_form_select_city", sheet: .city)
                .accessibilityIdentifier("adoptPet.cityField")
            if !store.hasCity || !store.availableAreas.isEmpty {
                choice("adopt_form_area_label", value: store.selectedArea?.localizedName,
                       placeholder: store.hasCity ? "adopt_form_select_area" : "adopt_form_select_city_first",
                       sheet: .area, enabled: store.hasCity)
                    .accessibilityIdentifier("adoptPet.areaField")
            }
        }
    }

    private var review: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let cover = store.mediaItems.first {
                Color(uiColor: .secondarySystemBackground)
                    .frame(height: 245)
                    .overlay(thumbnail(cover))
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .accessibilityLabel(PPAdoptLang("adopt_form_media_primary_badge"))
            }
            reviewRow(0, title: "pp.guide.adopt.nameLabel", values: [store.name])
            reviewRow(1, title: "pp.guide.adopt.traits", values: [
                store.selectedKind?.localizedName ?? "", store.selectedBreed?.localizedName ?? "",
                PPAdoptFormattedAge(months: store.ageMonths), PPAdoptGenderLabel(store.selectedGender)
            ])
            reviewRow(2, title: "adopt_form_story_title", values: [store.details])
            reviewRow(2, title: "community_adoption_reason_title", values: [store.adoptionReason])
            reviewRow(3, title: "adopt_form_city_label", values: [
                store.selectedCity?.localizedName ?? "", store.selectedArea?.localizedName ?? ""
            ])
        }
    }

    private func reviewRow(_ index: Int, title: String, values: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                caption(PPAdoptLang(title))
                Spacer(minLength: 0)
                if !store.isAwaitingConfirmation {
                    Button(PPAdoptLang("pp.guide.adopt.change")) {
                        returningToReview = true
                        go(to: index)
                    }
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityLabel(PPAdoptLang("pp.guide.adopt.change") + " " + PPAdoptLang(title))
                }
            }
            Text(verbatim: values.filter { !$0.isEmpty }.joined(separator: " · "))
                .font(AdoptFont.medium(19))
                .fixedSize(horizontal: false, vertical: true)
            Divider().padding(.top, 8)
        }
    }

    // The first item is the actual cover in both the draft manifest and the outgoing payload.
    private var gallery: some View {
        VStack(alignment: .leading, spacing: 8) {
            PPPetGuideGallery(
                count: store.mediaItems.count,
                limit: 8,
                add: { selectPhoto() },
                move: movePhoto,
                remove: removePhoto,
                replace: { index in
                    guard store.mediaItems.indices.contains(index) else { return }
                    selectPhoto(replacing: store.mediaItems[index].id)
                },
                undo: lastRemoval == nil ? nil : undoRemoval,
                itemDescription: { index in
                    guard store.mediaItems.indices.contains(index) else { return nil }
                    let item = store.mediaItems[index]
                    if item.isVideo { return PPAdoptLang("pp.guide.sale.video") }
                    return item.image == nil && item.remoteURL == nil ? PPAdoptLang("pp.guide.sale.unavailable") : nil
                }
            ) { index in
                Group {
                    if store.mediaItems.indices.contains(index) {
                        thumbnail(store.mediaItems[index])
                    } else {
                        Color.clear
                    }
                }
            }
            .disabled(importing)
            .accessibilityIdentifier("adoptPet.mediaSection")
            if importing { ProgressView(PPAdoptLang("pp.guide.adopt.loading")) }
        }
    }

    private func thumbnail(_ item: AdoptMediaItem) -> some View {
        Group {
            if let image = item.image {
                Image(uiImage: image).resizable().scaledToFill()
            } else if let remote = item.remoteURL, let url = URL(string: remote) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFill()
                    case .empty:
                        PPPeekabooMedia(kind: .photo)
                    default:
                        Image(systemName: "photo").foregroundColor(.secondary)
                    }
                }
                .id(item.id + remote)
            } else {
                Image(systemName: item.isVideo ? "video.fill" : "photo")
                    .font(.title2).foregroundColor(.secondary)
            }
        }
        .overlay(alignment: .topTrailing) {
            if item.isVideo {
                Image(systemName: "video.fill").foregroundColor(.white).padding(8)
                    .background(Color.black.opacity(0.65), in: Circle()).padding(8)
            }
        }
    }

    private func selectPhoto(replacing id: String? = nil) {
        guard !importing, !store.isSubmitting, !store.isAwaitingConfirmation else { return }
        focused = nil
        replacementID = id
        choosePhotoSource = true
    }

    private func movePhoto(_ from: Int, _ to: Int) {
        guard !importing, !store.isSubmitting, !store.isAwaitingConfirmation, from != to,
              store.mediaItems.indices.contains(from), store.mediaItems.indices.contains(to) else { return }
        var items = store.mediaItems
        let moved = items.remove(at: from)
        items.insert(moved, at: to)
        lastRemoval = nil
        store.mediaItems = items
        AdoptHaptics.selection()
    }

    private func removePhoto(_ index: Int) {
        guard !importing, !store.isSubmitting, !store.isAwaitingConfirmation,
              store.mediaItems.indices.contains(index) else { return }
        lastRemoval = store.mediaItems
        store.removeMedia(at: index)
    }

    private func undoRemoval() {
        guard !importing, !store.isSubmitting, !store.isAwaitingConfirmation, let previous = lastRemoval else { return }
        store.mediaItems = previous
        lastRemoval = nil
    }

    private func picked(_ images: [UIImage], failed: Bool) {
        importing = false
        defer { replacementID = nil }
        guard !store.accountChanged, !store.isSubmitting, !store.isAwaitingConfirmation else { return }
        if failed { alertText = PPAdoptLang("pp.guide.adopt.photoError") }
        guard let image = images.first else { return }
        lastRemoval = nil
        if let id = replacementID {
            guard let index = store.mediaItems.firstIndex(where: { $0.id == id }) else { return }
            store.mediaItems[index] = AdoptMediaItem(id: UUID().uuidString, image: image)
        } else {
            store.addImages(images)
        }
    }

    @ViewBuilder private func sheetContent(_ selection: AdoptionGuideSheet) -> some View {
        switch selection {
        case .camera:
            AdoptCameraPicker { image in
                picked(image.map { [$0] } ?? [], failed: false)
            }
        case .library:
            AdoptPhotoLibraryPicker(limit: replacementID == nil ? max(1, 8 - store.mediaItems.count) : 1,
                                    onStart: { importing = true }, onSelect: picked)
        case .species:
            AdoptSpeciesPickerSheet(kinds: store.availableKinds, selectedKind: $store.selectedKind,
                                    selectedBreed: $store.selectedBreed)
                .navigationViewStyle(.stack)
        case .breed:
            AdoptBreedPickerSheet(breeds: store.availableBreeds, selectedBreed: $store.selectedBreed)
                .navigationViewStyle(.stack)
        case .gender:
            AdoptGenderPickerSheet(selectedGender: $store.selectedGender)
                .navigationViewStyle(.stack)
        case .city:
            AdoptCityPickerSheet(cities: store.availableCities, selectedCity: $store.selectedCity,
                                 selectedArea: $store.selectedArea)
                .navigationViewStyle(.stack)
        case .area:
            AdoptAreaPickerSheet(areas: store.availableAreas, cityName: store.selectedCity?.localizedName ?? "",
                                 selectedArea: $store.selectedArea)
                .navigationViewStyle(.stack)
        }
    }
}

// MARK: - Species Picker Bottom Sheet

private struct AdoptSpeciesPickerSheet: View {
    let kinds: [MainKindsModel]
    @Binding var selectedKind: MainKindsModel?
    @Binding var selectedBreed: SubKindModel?
    @Environment(\.presentationMode) private var presentationMode
    @State private var searchText: String = ""

    var filteredKinds: [MainKindsModel] {
        if searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return kinds
        }
        return kinds.filter {
            $0.localizedName.localizedCaseInsensitiveContains(searchText) ||
            ($0.kindNameAr ?? "").localizedCaseInsensitiveContains(searchText) ||
            ($0.kindNameEn ?? "").localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 12) {
                // Search Field
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.secondary)
                    TextField(PPAdoptLang("adopt_form_search_species"), text: $searchText)
                        .font(AdoptFont.medium(15))
                    if !searchText.isEmpty {
                        Button(action: { searchText = "" }) {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.secondary)
                        }
                    }
                }
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color(UIColor.tertiarySystemGroupedBackground))
                )
                .padding(.horizontal, 16)
                .padding(.top, 10)

                if filteredKinds.isEmpty {
                    Text(PPAdoptLang(kinds.isEmpty ? "pp.guide.adopt.noChoices" : "pp.guide.adopt.noResults"))
                        .font(AdoptFont.medium(17)).foregroundColor(.secondary).padding()
                }
                List(filteredKinds, id: \.id) { kind in
                    let isSelected = selectedKind?.id == kind.id
                    Button(action: {
                        if selectedKind?.id != kind.id {
                            selectedKind = kind
                            selectedBreed = nil
                        }
                        AdoptHaptics.selection()
                        presentationMode.wrappedValue.dismiss()
                    }) {
                        HStack(spacing: 12) {
                            ZStack {
                                Circle()
                                    .fill(isSelected ? PPPetGuideStyle.action.opacity(0.12) : Color(UIColor.tertiarySystemGroupedBackground))
                                    .frame(width: 36, height: 36)
                                Image(systemName: PPKindIcon(for: kind.localizedName))
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundColor(isSelected ? PPPetGuideStyle.action : .secondary)
                            }

                            Text(kind.localizedName)
                                .font(isSelected ? AdoptFont.bold(16) : AdoptFont.medium(15))
                                .foregroundColor(.primary)

                            Spacer()

                            if isSelected {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(PPPetGuideStyle.action)
                            }
                        }
                        .padding(.vertical, 6)
                    }
                }
                .listStyle(PlainListStyle())
            }
            .navigationTitle(PPAdoptLang("adopt_form_select_species"))
            .navigationBarTitleDisplayMode(.inline)
            .ppSheetBackToolbar(label: PPAdoptLang("Cancel")) {
                presentationMode.wrappedValue.dismiss()
            }
        }
    }
}

// MARK: - Breed Picker Bottom Sheet

private struct AdoptBreedPickerSheet: View {
    let breeds: [SubKindModel]
    @Binding var selectedBreed: SubKindModel?
    @Environment(\.presentationMode) private var presentationMode
    @State private var searchText: String = ""

    var filteredBreeds: [SubKindModel] {
        if searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return breeds
        }
        return breeds.filter {
            $0.localizedName.localizedCaseInsensitiveContains(searchText) ||
            ($0.subKindNameAr ?? "").localizedCaseInsensitiveContains(searchText) ||
            ($0.subKindNameEn ?? "").localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 12) {
                if breeds.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "tag.slash.fill")
                            .font(.system(size: 40))
                            .foregroundColor(.secondary.opacity(0.6))
                        Text(PPAdoptLang("adopt_form_no_breeds_available"))
                            .font(AdoptFont.medium(15))
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding()
                } else {
                    // Search Field
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(.secondary)
                        TextField(PPAdoptLang("adopt_form_search_breed"), text: $searchText)
                            .font(AdoptFont.medium(15))
                        if !searchText.isEmpty {
                            Button(action: { searchText = "" }) {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color(UIColor.tertiarySystemGroupedBackground))
                    )
                    .padding(.horizontal, 16)
                    .padding(.top, 10)

                    if filteredBreeds.isEmpty {
                        Text(PPAdoptLang(breeds.isEmpty ? "pp.guide.adopt.noChoices" : "pp.guide.adopt.noResults"))
                            .font(AdoptFont.medium(17)).foregroundColor(.secondary).padding()
                    }
                    List(filteredBreeds, id: \.id) { breed in
                        let isSelected = selectedBreed?.id == breed.id
                        Button(action: {
                            selectedBreed = breed
                            AdoptHaptics.selection()
                            presentationMode.wrappedValue.dismiss()
                        }) {
                            HStack {
                                Text(breed.localizedName)
                                    .font(isSelected ? AdoptFont.bold(16) : AdoptFont.medium(15))
                                    .foregroundColor(.primary)

                                Spacer()

                                if isSelected {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundColor(PPPetGuideStyle.action)
                                }
                            }
                            .padding(.vertical, 6)
                        }
                    }
                    .listStyle(PlainListStyle())
                }
            }
            .navigationTitle(PPAdoptLang("adopt_form_select_breed"))
            .navigationBarTitleDisplayMode(.inline)
            .ppSheetBackToolbar(label: PPAdoptLang("Cancel")) {
                presentationMode.wrappedValue.dismiss()
            }
        }
    }
}

// MARK: - Gender Picker Bottom Sheet

private struct AdoptGenderPickerSheet: View {
    @Binding var selectedGender: String
    @Environment(\.presentationMode) private var presentationMode

    private struct GenderOption {
        let key: String
        let titleKey: String
        let icon: String
        let color: Color
    }

    private let options = [
        GenderOption(key: "Male", titleKey: "adopt_form_gender_male", icon: "figure.stand", color: PPPetGuideStyle.action),
        GenderOption(key: "Female", titleKey: "adopt_form_gender_female", icon: "figure.stand.dress", color: PPPetGuideStyle.action)
    ]

    var body: some View {
        NavigationView {
            VStack(spacing: 16) {
                ForEach(options, id: \.key) { opt in
                    let isSelected = selectedGender.lowercased() == opt.key.lowercased()
                    Button(action: {
                        selectedGender = opt.key
                        AdoptHaptics.selection()
                        presentationMode.wrappedValue.dismiss()
                    }) {
                        HStack(spacing: 14) {
                            ZStack {
                                Circle()
                                    .fill(opt.color.opacity(0.12))
                                    .frame(width: 44, height: 44)
                                Image(systemName: opt.icon)
                                    .font(.system(size: 20, weight: .bold))
                                    .foregroundColor(opt.color)
                            }

                            Text(PPAdoptLang(opt.titleKey))
                                .font(isSelected ? AdoptFont.bold(17) : AdoptFont.medium(16))
                                .foregroundColor(.primary)

                            Spacer()

                            if isSelected {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 20, weight: .bold))
                                    .foregroundColor(opt.color)
                            } else {
                                Circle()
                                    .stroke(Color.secondary.opacity(0.3), lineWidth: 1.5)
                                    .frame(width: 20, height: 20)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                        .background(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(isSelected ? opt.color.opacity(0.08) : Color(UIColor.secondarySystemGroupedBackground))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .stroke(isSelected ? opt.color : Color.primary.opacity(0.06), lineWidth: isSelected ? 1.5 : 1)
                                )
                                .shadow(color: .black.opacity(0.03), radius: 6, y: 2)
                        )
                    }
                    .buttonStyle(AdoptPressStyle())
                }

                Spacer()
            }
            .padding(20)
            .navigationTitle(PPAdoptLang("adopt_form_select_gender"))
            .navigationBarTitleDisplayMode(.inline)
            .ppSheetBackToolbar(label: PPAdoptLang("Cancel")) {
                presentationMode.wrappedValue.dismiss()
            }
        }
    }
}

// MARK: - City Picker Bottom Sheet

private struct AdoptCityPickerSheet: View {
    let cities: [CityModel]
    @Binding var selectedCity: CityModel?
    @Binding var selectedArea: StateModel?
    @Environment(\.presentationMode) private var presentationMode
    @State private var searchText: String = ""

    var filteredCities: [CityModel] {
        if searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return cities
        }
        return cities.filter {
            $0.localizedName.localizedCaseInsensitiveContains(searchText) ||
            ($0.name ?? "").localizedCaseInsensitiveContains(searchText) ||
            ($0.arName ?? "").localizedCaseInsensitiveContains(searchText) ||
            ($0.enName ?? "").localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 12) {
                // Search Field
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.secondary)
                    TextField(PPAdoptLang("adopt_form_search_city"), text: $searchText)
                        .font(AdoptFont.medium(15))
                    if !searchText.isEmpty {
                        Button(action: { searchText = "" }) {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.secondary)
                        }
                    }
                }
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color(UIColor.tertiarySystemGroupedBackground))
                )
                .padding(.horizontal, 16)
                .padding(.top, 10)

                if filteredCities.isEmpty {
                    Text(PPAdoptLang(cities.isEmpty ? "pp.guide.adopt.noChoices" : "pp.guide.adopt.noResults"))
                        .font(AdoptFont.medium(17)).foregroundColor(.secondary).padding()
                }
                List(filteredCities, id: \.cityID) { city in
                    let isSelected = selectedCity?.cityID == city.cityID
                    Button(action: {
                        if selectedCity?.cityID != city.cityID {
                            selectedCity = city
                            selectedArea = nil
                        }
                        AdoptHaptics.selection()
                        presentationMode.wrappedValue.dismiss()
                    }) {
                        HStack(spacing: 12) {
                            ZStack {
                                Circle()
                                    .fill(isSelected ? PPPetGuideStyle.action.opacity(0.12) : Color(UIColor.tertiarySystemGroupedBackground))
                                    .frame(width: 36, height: 36)
                                Image(systemName: "mappin.circle.fill")
                                    .foregroundColor(PPPetGuideStyle.action)
                                    .font(.system(size: 16))
                            }

                            Text(city.localizedName)
                                .font(isSelected ? AdoptFont.bold(16) : AdoptFont.medium(15))
                                .foregroundColor(.primary)

                            Spacer()

                            if isSelected {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(PPPetGuideStyle.action)
                            }
                        }
                        .padding(.vertical, 6)
                    }
                }
                .listStyle(PlainListStyle())
            }
            .navigationTitle(PPAdoptLang("adopt_form_select_city"))
            .navigationBarTitleDisplayMode(.inline)
            .ppSheetBackToolbar(label: PPAdoptLang("Cancel")) {
                presentationMode.wrappedValue.dismiss()
            }
        }
    }
}

// MARK: - Area / District Picker Bottom Sheet

private struct AdoptAreaPickerSheet: View {
    let areas: [StateModel]
    let cityName: String
    @Binding var selectedArea: StateModel?
    @Environment(\.presentationMode) private var presentationMode
    @State private var searchText: String = ""

    var filteredAreas: [StateModel] {
        if searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return areas
        }
        return areas.filter {
            $0.localizedName.localizedCaseInsensitiveContains(searchText) ||
            ($0.arName ?? "").localizedCaseInsensitiveContains(searchText) ||
            ($0.enName ?? "").localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 12) {
                if areas.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "building.2.crop.circle")
                            .font(.system(size: 40))
                            .foregroundColor(.secondary.opacity(0.6))
                        Text(PPAdoptLang("adopt_form_no_areas_available"))
                            .font(AdoptFont.medium(15))
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding()
                } else {
                    // Search Field
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(.secondary)
                        TextField(PPAdoptLang("adopt_form_search_area"), text: $searchText)
                            .font(AdoptFont.medium(15))
                        if !searchText.isEmpty {
                            Button(action: { searchText = "" }) {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color(UIColor.tertiarySystemGroupedBackground))
                    )
                    .padding(.horizontal, 16)
                    .padding(.top, 10)

                    if filteredAreas.isEmpty {
                        Text(PPAdoptLang(areas.isEmpty ? "pp.guide.adopt.noChoices" : "pp.guide.adopt.noResults"))
                            .font(AdoptFont.medium(17)).foregroundColor(.secondary).padding()
                    }
                    List(filteredAreas, id: \.stateID) { area in
                        let isSelected = selectedArea?.stateID == area.stateID
                        Button(action: {
                            selectedArea = area
                            AdoptHaptics.selection()
                            presentationMode.wrappedValue.dismiss()
                        }) {
                            HStack(spacing: 12) {
                                ZStack {
                                    Circle()
                                        .fill(isSelected ? PPPetGuideStyle.action.opacity(0.12) : Color(UIColor.tertiarySystemGroupedBackground))
                                        .frame(width: 36, height: 36)
                                    Image(systemName: "building.2.crop.circle.fill")
                                        .foregroundColor(PPPetGuideStyle.action)
                                        .font(.system(size: 16))
                                }

                                Text(area.localizedName)
                                    .font(isSelected ? AdoptFont.bold(16) : AdoptFont.medium(15))
                                    .foregroundColor(.primary)

                                Spacer()

                                if isSelected {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundColor(PPPetGuideStyle.action)
                                }
                            }
                            .padding(.vertical, 6)
                        }
                    }
                    .listStyle(PlainListStyle())
                }
            }
            .navigationTitle(cityName.isEmpty ? PPAdoptLang("adopt_form_select_area") : "\(PPAdoptLang("adopt_form_select_area")) (\(cityName))")
            .navigationBarTitleDisplayMode(.inline)
            .ppSheetBackToolbar(label: PPAdoptLang("Cancel")) {
                presentationMode.wrappedValue.dismiss()
            }
        }
    }
}

// MARK: - PHPicker Photos Integration

private struct AdoptPhotoLibraryPicker: UIViewControllerRepresentable {
    let limit: Int
    let onStart: () -> Void
    let onSelect: ([UIImage], Bool) -> Void

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration()
        // This intake surface intentionally exposes photo-library and camera
        // choices only. Keep its picker aligned with the visible contract and
        // its eight-item form capacity instead of silently dropping videos or
        // loading more images than the form can retain.
        config.selectionLimit = limit
        config.selection = .ordered
        config.filter = .images
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let parent: AdoptPhotoLibraryPicker

        init(_ parent: AdoptPhotoLibraryPicker) {
            self.parent = parent
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            picker.dismiss(animated: true)
            guard !results.isEmpty else { return }
            parent.onStart()
            // Item providers can finish in any order. Only mutate this array
            // on the main queue, preserving the order chosen in Photos.
            var images = Array<UIImage?>(repeating: nil, count: results.count)
            let group = DispatchGroup()
            for (index, result) in results.enumerated() {
                let provider = result.itemProvider
                guard provider.canLoadObject(ofClass: UIImage.self) else { continue }
                group.enter()
                provider.loadObject(ofClass: UIImage.self) { object, _ in
                    let image = object as? UIImage
                    DispatchQueue.main.async {
                        images[index] = image
                        group.leave()
                    }
                }
            }
            group.notify(queue: .main) {
                let loaded = images.compactMap { $0 }
                self.parent.onSelect(loaded, loaded.count != results.count)
            }
        }
    }
}

// MARK: - Camera UIImagePickerController Integration

private struct AdoptCameraPicker: UIViewControllerRepresentable {
    var onCapture: (UIImage?) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: AdoptCameraPicker

        init(_ parent: AdoptCameraPicker) {
            self.parent = parent
        }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey : Any]) {
            picker.dismiss(animated: true)
            let img = info[.originalImage] as? UIImage
            parent.onCapture(img)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            picker.dismiss(animated: true)
            parent.onCapture(nil)
        }
    }
}

private extension View {
    @ViewBuilder
    func hideScrollContentBackgroundCompat() -> some View {
        if #available(iOS 16.0, *) {
            self.scrollContentBackground(.hidden)
        } else {
            self
        }
    }
}

