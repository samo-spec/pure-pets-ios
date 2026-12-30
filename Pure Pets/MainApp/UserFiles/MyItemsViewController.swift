import SwiftUI
import UIKit
import AVKit
import Combine
import FirebaseAuth
import FirebaseFirestore

@objc enum MyItemsMode: UInt {
    case myAds = 0
    case favorites = 1
}

/// The two existing push routes share their navigation boundary only.
@MainActor
@objc(MyItemsViewController)
final class MyItemsViewController: UIViewController {
    private let mode: MyItemsMode
    private var favorites: FavoriteLibrary?
    private var previousBarHidden: Bool?

    @objc(initWithMode:)
    init(mode: MyItemsMode) {
        self.mode = mode
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init(mode:)") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .ppBackground
        view.semanticContentAttribute = Language.semanticAttributeForCurrentLanguage()
        let child: UIViewController
        switch mode {
        case .myAds:
            // The child owns its navigation bar and data refresh on appearance.
            child = PPMyAdsNextGenHostingController()
        case .favorites:
            let library = FavoriteLibrary()
            library.presenter = self
            favorites = library
            let controller = UIHostingController(rootView: FavoritesScreen(library: library))
            controller.view.backgroundColor = .ppBackground
            child = controller
        }
        addChild(child)
        view.addSubview(child.view)
        child.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            child.view.topAnchor.constraint(equalTo: view.topAnchor),
            child.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            child.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            child.view.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
        child.didMove(toParent: self)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        guard let favorites else { return }
        previousBarHidden = navigationController?.isNavigationBarHidden
        navigationController?.setNavigationBarHidden(true, animated: animated)
        favorites.reload()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if let previousBarHidden {
            navigationController?.setNavigationBarHidden(previousBarHidden, animated: animated)
        }
    }
}

private func savedText(_ key: String) -> String {
    Language.get(key, alter: nil) ?? key
}

private enum SavedCategory: String, CaseIterable, Identifiable {
    case all, ads, adoption, products
    var id: Self { self }
    var title: String {
        switch self {
        case .all: return savedText("All")
        case .ads: return savedText("Ads")
        case .adoption: return savedText("For Adoption")
        case .products: return savedText("myitems_orion_products")
        }
    }
    var emptyDetail: String {
        switch self {
        case .all: return savedText("favorites_empty_all")
        case .ads: return savedText("myitems_orion_empty_ads")
        case .adoption: return savedText("myitems_orion_empty_adoption")
        case .products: return savedText("myitems_orion_empty_products")
        }
    }
}

private enum SavedSource: String, CaseIterable {
    // Preserve the mixed library order independently of request completion order.
    case ads = "favoritesAds"
    case products = "favoritesAccessories"
    case adoption = "favoritesAdoptPets"

    var category: SavedCategory {
        switch self {
        case .ads: return .ads
        case .products: return .products
        case .adoption: return .adoption
        }
    }
}

private struct SavedEntry: Identifiable {
    struct ID: Hashable {
        let account: String
        let source: SavedSource
        let document: String
    }
    let id: ID
    let model: PPUniversalCellViewModel
    let object: NSObject
    let metadata: String

    init?(object: NSObject, account: String) {
        let context: PPCellContext
        let source: SavedSource
        let identifier: String
        let ownerID: String
        switch object {
        case let ad as PetAd:
            context = .forAds
            source = .ads
            identifier = ad.adID
            ownerID = ad.ownerID
        case let product as PetAccessory:
            context = product.isFood ? .forFood : .forMarket
            source = .products
            identifier = product.accessoryID
            ownerID = product.ownerID
        case let pet as AdoptPetModel:
            context = .forAdopt
            source = .adoption
            identifier = pet.documentID
            ownerID = pet.ownerID
        default: return nil
        }
        guard !identifier.isEmpty, !identifier.contains("/") else { return nil }
        id = ID(account: account, source: source, document: identifier)
        self.object = object
        let model = PPUniversalCellViewModel(model: object, context: context)
        model.isOwner = ownerID == account
        self.model = model
        if model.isOwner && !model.isPubliclyVisible {
            metadata = savedText("listing_hidden_badge")
        } else if source == .adoption {
            metadata = [source.category.title, model.location].filter { !$0.isEmpty }.joined(separator: " · ")
        } else if source == .products {
            metadata = model.variantInfoText ?? PPUniversalCellSwiftUIBridge.metadataText(for: model) ?? model.subtitle
        } else {
            metadata = [model.location, model.badgeText].filter { !$0.isEmpty }.joined(separator: " · ")
        }
    }
}

// MARK: - A single account-scoped snapshot for all four filters

private struct SavedBatch {
    var entries: [SavedEntry] = []
    var failed = false
    var fromCache = false
    var unresolved = false
}

@MainActor
private enum SavedRepository {
    static var account: String? {
        // UserManager checks Firebase and rejects a conflicting hydrated profile.
        // A signed-in account need not wait for the optional profile fetch.
        let uid = PPUniversalCellSwiftUIBridge.favoriteUserID()
        return uid.isEmpty ? nil : uid
    }

    static func fetch(account uid: String) async -> [SavedSource: SavedBatch] {
        async let ads = fetch(.ads, account: uid)
        async let products = fetch(.products, account: uid)
        async let pets = fetch(.adoption, account: uid)
        return await [.ads: ads, .products: products, .adoption: pets]
    }

    private static func fetch(_ source: SavedSource, account uid: String) async -> SavedBatch {
        guard account == uid, !Task.isCancelled else { return SavedBatch(failed: true) }
        // The old ID helper queries only the local cache. Default reads also
        // populate an empty device and expose an offline snapshot explicitly.
        let snapshot: QuerySnapshot? = await withCheckedContinuation { continuation in
            Firestore.firestore().collection(kUsersCollection).document(uid)
                .collection(source.rawValue).getDocuments { snapshot, error in
                    continuation.resume(returning: error == nil ? snapshot : nil)
                }
        }
        guard account == uid, !Task.isCancelled else { return SavedBatch(failed: true) }
        var batch = SavedBatch(failed: snapshot == nil, fromCache: snapshot?.metadata.isFromCache == true)
        let ids = snapshot?.documents.map(\.documentID) ?? []
        var objects: [NSObject] = []
        switch source {
        case .ads:
            if !ids.isEmpty {
                let ads: [PetAd] = await withCheckedContinuation { continuation in
                    PetAdManager.fetchAds(withIDs: ids) { continuation.resume(returning: $0) }
                }
                objects = ads
            }
        case .products:
            if !ids.isEmpty {
                let products: [PetAccessory] = await withCheckedContinuation { continuation in
                    PetAccessoryManager.fetchAccessories(withIDs: ids) { continuation.resume(returning: $0) }
                }
                objects = products
            }
        case .adoption:
            // Community records win. Only resolve legacy IDs absent from the canonical list.
            let canonical: ([AdoptPetModel], Bool) = await withCheckedContinuation { continuation in
                AdoptPetManager.shared().fetchSavedPets { pets, error in
                    continuation.resume(returning: (pets ?? [], error != nil))
                }
            }
            guard account == uid, !Task.isCancelled else { return SavedBatch(failed: true) }
            batch.failed = batch.failed || canonical.1
            objects = canonical.0
            let known = Set(canonical.0.map(\.documentID))
            let missing = ids.filter { !known.contains($0) }
            if !missing.isEmpty {
                let legacy: ([AdoptPetModel], Bool) = await withCheckedContinuation { continuation in
                    AdoptPetManager.shared().fetchPets(withIDs: missing) { pets, error in
                        continuation.resume(returning: (pets ?? [], error != nil))
                    }
                }
                batch.failed = batch.failed || legacy.1
                objects = canonical.0 + legacy.0
            }
        }
        guard account == uid, !Task.isCancelled else { return SavedBatch(failed: true) }
        var seen = Set<SavedEntry.ID>()
        batch.entries = objects.compactMap { object in
            guard let entry = SavedEntry(object: object, account: uid),
                  seen.insert(entry.id).inserted else { return nil }
            return entry
        }
        // Hydration omits deleted, blocked and policy-filtered records and
        // also flattens read errors. Missing models must not mean "never saved".
        let resolvedIDs = Set(batch.entries.map { $0.id.document })
        batch.unresolved = ids.contains { !resolvedIDs.contains($0) }
        return batch
    }
}

@MainActor
private final class FavoriteLibrary: ObservableObject {
    weak var presenter: UIViewController?
    @Published private(set) var account: String?
    @Published private(set) var groups: [SavedSource: SavedBatch] = [:]
    @Published private(set) var refreshing = false
    @Published private(set) var operations: [SavedEntry.ID: UUID] = [:]
    @Published private(set) var notified: Set<SavedEntry.ID> = []
    @Published var selection = SavedCategory.all
    @Published var errorMessage: String?
    @Published var variant: SavedEntry?

    private var load: Task<Void, Never>?
    private var revision = 0
    private var auth: AuthStateDidChangeListenerHandle?

    init() {
        auth = Auth.auth().addStateDidChangeListener { [weak self] _, _ in
            DispatchQueue.main.async { self?.checkSession() }
        }
    }

    deinit {
        load?.cancel()
        if let auth { Auth.auth().removeStateDidChangeListener(auth) }
    }

    func checkSession() {
        if account != SavedRepository.account { reload() }
    }

    private func invalidateRead() {
        revision &+= 1
        load?.cancel()
        load = nil
        refreshing = false
    }

    @discardableResult
    func reload() -> Task<Void, Never>? {
        let uid = SavedRepository.account
        if uid != account {
            invalidateRead()
            operations.removeAll()
            notified.removeAll()
            groups.removeAll()
            variant = nil
            errorMessage = nil
            selection = .all
            account = uid
        }
        guard let uid else { return nil }
        if let load { return load }
        refreshing = true
        let request = revision
        let task = Task { @MainActor [weak self] in
            var batches = await SavedRepository.fetch(account: uid)
            guard !Task.isCancelled, let self, self.revision == request else { return }
            self.load = nil
            self.refreshing = false
            guard uid == SavedRepository.account else { self.checkSession(); return }
            for (source, previous) in self.groups {
                guard var batch = batches[source], !batch.unresolved,
                      batch.failed || batch.fromCache else { continue }
                let received = Set(batch.entries.map(\.id))
                batch.entries.append(contentsOf: previous.entries.filter { !received.contains($0.id) })
                batches[source] = batch
            }
            self.groups = batches
        }
        load = task
        return task
    }

    func current(_ item: SavedEntry) -> Bool {
        item.id.account == SavedRepository.account && item.id.account == account &&
            groups[item.id.source]?.entries.contains(where: { $0.model === item.model }) == true
    }

    func close() {
        guard let presenter else { return }
        if let navigation = presenter.navigationController, navigation.viewControllers.count > 1 {
            navigation.popViewController(animated: true)
        } else {
            presenter.dismiss(animated: true)
        }
    }

    func open(_ item: SavedEntry) {
        guard current(item), let presenter, presenter.presentedViewController == nil else { return }
        if let pet = item.object as? AdoptPetModel {
            let viewer = AdoptPetDetailsViewController(model: pet, isOwner: item.model.isOwner)
            if item.model.isOwner {
                viewer.modalPresentationStyle = .pageSheet
                viewer.sheetPresentationController?.detents = [.large()]
                viewer.sheetPresentationController?.prefersGrabberVisible = true
                presenter.present(viewer, animated: !UIAccessibility.isReduceMotionEnabled)
            } else {
                viewer.openDetails(from: presenter)
            }
        } else {
            PPOverlayCoordinator.pp_openDetail(for: item.object, fromVC: presenter, routingNav: nil)
        }
    }

    func share(_ item: SavedEntry) {
        guard current(item), let presenter, presenter.presentedViewController == nil else { return }
        PPAdSharingHelper.shareItem(item.object, from: presenter)
    }

    private func begin(_ item: SavedEntry) -> UUID? {
        guard current(item), operations[item.id] == nil else { return nil }
        let token = UUID()
        operations[item.id] = token
        return token
    }

    private func finish(_ id: SavedEntry.ID, _ token: UUID) -> Bool {
        guard operations[id] == token else { return false }
        operations[id] = nil
        return id.account == account && id.account == SavedRepository.account
    }

    func remove(_ item: SavedEntry) {
        guard let token = begin(item) else { return }
        let id = item.id
        let completion: @Sendable (Error?) -> Void = { [weak self] error in
            DispatchQueue.main.async {
                guard let self, self.finish(id, token) else { return }
                guard error == nil else {
                    self.errorMessage = savedText("myitems_orion_remove_failed")
                    return
                }
                self.drop(id)
                NotificationCenter.default.post(name: Notification.Name("PPUniversalFavoriteChanged"),
                    object: self, userInfo: ["userID": id.account, "collection": id.source.rawValue,
                                           "itemID": id.document, "saved": false])
                UIAccessibility.post(notification: .announcement, argument: savedText("myitems_orion_removed"))
            }
        }
        if id.source == .adoption {
            PPUniversalCellSwiftUIBridge.removeSavedAdoptionItem(id.document, completion: completion)
        } else {
            PetAdManager.removeFavoriteAd(withID: id.document, collection: id.source.rawValue,
                                          forUserID: id.account, completion: completion)
        }
    }

    func receiveFavorite(_ notification: Notification) {
        guard (notification.object as? FavoriteLibrary) !== self,
              let info = notification.userInfo,
              let account, account == SavedRepository.account,
              info["userID"] as? String == account,
              let name = info["collection"] as? String, let source = SavedSource(rawValue: name),
              let document = info["itemID"] as? String,
              let saved = info["saved"] as? Bool else { return }
        let id = SavedEntry.ID(account: account, source: source, document: document)
        if saved {
            invalidateRead()
            reload()
        } else if load != nil || groups[source]?.entries.contains(where: { $0.id == id }) == true {
            drop(id)
        }
    }

    private func drop(_ id: SavedEntry.ID) {
        // A read begun before removal must never put this item back.
        let interrupted = load != nil
        if interrupted { invalidateRead() }
        groups[id.source]?.entries.removeAll { $0.id == id }
        if variant?.id == id { variant = nil }
        if interrupted { reload() }
    }

    func toggleVisibility(_ item: SavedEntry) {
        guard item.model.isOwner, let token = begin(item) else { return }
        let id = item.id
        let show = !item.model.isPubliclyVisible
        let done: (Bool) -> Void = { [weak self] success in
            DispatchQueue.main.async {
                guard let self, self.finish(id, token) else { return }
                guard success else {
                    self.errorMessage = savedText("listing_visibility_failed")
                    return
                }
                self.invalidateRead()
                self.reload()
                UIAccessibility.post(notification: .announcement,
                    argument: savedText(show ? "listing_visible_success" : "listing_hidden_success"))
            }
        }
        switch id.source {
        case .ads:
            PetAdManager.shared().updatePetAdID(id.document, visibility: show ? .public : .hidden) { done($0 == nil) }
        case .products:
            PetAccessoryManager.shared().updateAccessoryID(id.document, showInAppMarket: show) { done($0 == nil) }
        case .adoption:
            guard let pet = item.object as? AdoptPetModel else { done(false); return }
            let action: PPConfirmedAdoptionAction = show ? .resume : .pause
            action.submit(for: pet, account: id.account, completion: done)
        }
    }

    func options(_ item: SavedEntry) {
        guard current(item), item.object is PetAccessory else { return }
        if #available(iOS 16.0, *) { variant = item }
        else { open(item) }
    }

    func hasConflictingLines(_ item: SavedEntry) -> Bool {
        guard let product = item.object as? PetAccessory else { return false }
        var matched = false
        for case let line as CartItem in CartManager.shared().cartItems where line.itemID == product.accessoryID {
            if matched || !line.ppMatchesLibraryProduct(product) { return true }
            matched = true
        }
        return false
    }

    func commit(_ target: Int, previous: Int, item: SavedEntry) {
        let model = item.model
        guard let presenter, target >= 0,
              !PPUniversalCellSwiftUIBridge.requiresVariantSelection(for: model),
              PPUniversalCellSwiftUIBridge.usesQuantityControl(for: model),
              previous == PPUniversalCellSwiftUIBridge.cartQuantity(for: model),
              current(item) else { return }
        guard !hasConflictingLines(item) else { open(item); return }
        if previous == 0 && !PPAccessoryViewerLegacyBridge.isNetworkAvailable() {
            errorMessage = savedText("pet_ad_viewer_offline_message")
            return
        }
        guard let token = begin(item) else { return }
        let id = item.id
        // CartManager owns provider decisions, stock ceilings, edits and removals.
        PPAccessoryViewerLegacyBridge.commitCartQuantity(target, for: model, from: presenter) {
            [weak self] accepted, cancelled in
            DispatchQueue.main.async {
                guard let self, self.finish(id, token) else { return }
                NotificationCenter.default.post(name: Notification.Name("CartUpdated"), object: nil)
                guard !cancelled,
                      let current = self.groups[id.source]?.entries.first(where: { $0.id == id }),
                      !self.hasConflictingLines(current) else { return }
                let quantity = PPUniversalCellSwiftUIBridge.cartQuantity(for: current.model)
                if accepted && quantity == target {
                    UIAccessibility.post(notification: .announcement,
                        argument: String(format: savedText("a11y_cell_qty_in_cart_format"), quantity))
                } else if !accepted || quantity == previous {
                    self.errorMessage = savedText(previous == 0 ? "myitems_orion_cart_failed" : "myitems_orion_cart_update_failed")
                }
            }
        }
    }

    func notify(_ item: SavedEntry) {
        guard !notified.contains(item.id), let token = begin(item) else { return }
        PPUniversalCellSwiftUIBridge.registerStockNotification(for: item.model) { [weak self] succeeded in
            DispatchQueue.main.async {
                guard let self, self.finish(item.id, token) else { return }
                if succeeded { self.notified.insert(item.id) }
                else { self.errorMessage = savedText("stock_notify_failed") }
            }
        }
    }
}

// MARK: - Pinned categories and the saved library

private enum LibraryFont {
    static func title(_ size: CGFloat = 17) -> Font {
        .custom("Beiruti-Bold", size: size, relativeTo: .headline)
    }
    static let detail = Font.custom("Beiruti-Medium", size: 15, relativeTo: .subheadline)
}

@MainActor
private struct FavoritesScreen: View {
    @ObservedObject var library: FavoriteLibrary
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var removalID: SavedEntry.ID?

    var body: some View {
        let batches = SavedSource.allCases.compactMap { source -> SavedBatch? in
            guard library.selection == .all || library.selection == source.category else { return nil }
            return library.groups[source]
        }
        let entries = batches.flatMap(\.entries)
        let unresolved = batches.contains(where: \.unresolved)
        let failed = batches.contains(where: \.failed) || unresolved
        let cached = batches.contains(where: \.fromCache)
        let initial = library.account != nil && library.groups.isEmpty && library.refreshing
        let unavailable = failed || cached
        VStack(alignment: .leading, spacing: 0) {
            header(count: entries.count, loading: initial, unavailable: unavailable)
                .padding(.horizontal, PPSpace.sm - PPSpace.screenMargin)
            tabs
            ScrollView {
                if library.account == nil {
                    state(symbol: "person.crop.circle", title: "myitems_signin_title",
                          detail: savedText("myitems_signin_subtitle"), action: "auth_signin_required_action") {
                        UserManager.showPromptOnTopController()
                    }
                } else if initial {
                    ProgressView(savedText("myitems_loading"))
                        .font(LibraryFont.detail)
                        .padding(.vertical, PPSpace.xxxl)
                        .frame(maxWidth: .infinity)
                } else if entries.isEmpty {
                    if unavailable {
                        state(symbol: "arrow.clockwise", title: unresolved ? "myitems_status_unavailable" : "myitems_error_title",
                              detail: savedText(unresolved ? "favorites_partial" : "myitems_error_subtitle"),
                              action: "Retry") { library.reload() }
                    } else {
                        state(symbol: "heart", title: "myitems_empty_favorites_title",
                              detail: library.selection.emptyDetail)
                    }
                } else {
                    if unavailable {
                        Text(verbatim: savedText(failed ? "favorites_partial" : "favorites_cache_note"))
                            .font(LibraryFont.detail)
                            .foregroundStyle(Color.ppTextSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, PPSpace.md)
                    }
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(entries) { entry in
                            FavoriteRow(library: library, entry: entry, removalID: $removalID)
                                .padding(.vertical, PPSpace.md)
                                .overlay(alignment: .bottom) {
                                    if entry.id != entries.last?.id { Divider() }
                                }
                        }
                        Text(verbatim: entries.count == 1 ? savedText("myitems_count_single")
                             : String(format: savedText("myitems_count_format"), entries.count))
                            .font(LibraryFont.detail)
                            .foregroundStyle(Color.ppTextSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, PPSpace.md)
                            .accessibilityHidden(true)
                    }
                    .padding(.bottom, PPSpace.xl)
                }
            }
            .id(library.selection)
            .accessibilityIdentifier("pp.favorites.scroll")
            .refreshable { if let task = library.reload() { await task.value } }
        }
        .padding(.horizontal, PPSpace.screenMargin)
        .frame(maxWidth: 760)
        .frame(maxWidth: .infinity)
        .onChange(of: library.selection) { _ in removalID = nil }
        .onChange(of: library.account) { _ in removalID = nil }
        .onChange(of: library.refreshing) { if $0 { removalID = nil } }
        .onDisappear { removalID = nil }
        .background(Color.ppSurface.ignoresSafeArea())
        .environment(\.layoutDirection, Language.isRTL() ? .rightToLeft : .leftToRight)
        .environment(\.homeImageTransitionsDisabled, true)
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("PPUserManagerDidSignOutNotification"))
            .merge(with: NotificationCenter.default.publisher(for: Notification.Name("PPUserManagerDidSyncCurrentUserNotification")))
            .receive(on: DispatchQueue.main)) { _ in library.checkSession() }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("PPUniversalFavoriteChanged"))
            .receive(on: DispatchQueue.main)) { library.receiveFavorite($0) }
        .sheet(item: $library.variant) { entry in
            if #available(iOS 16.0, *), let product = entry.object as? PetAccessory {
                PPUniversalVariantPicker(accessory: product)
            }
        }
        .alert(savedText("Error"), isPresented: Binding(
            get: { library.errorMessage != nil },
            set: { if !$0 { library.errorMessage = nil } }
        )) {
            Button(savedText("OK"), role: .cancel) { library.errorMessage = nil }
        } message: { Text(verbatim: library.errorMessage ?? "") }
    }

    private var tabs: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: PPSpace.lg) {
                    ForEach(SavedCategory.allCases) { category in
                        let selected = library.selection == category
                        Button {
                            guard !selected else { return }
                            library.selection = category
                            UISelectionFeedbackGenerator().selectionChanged()
                            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
                                reader.scrollTo(category, anchor: .center)
                            }
                        } label: {
                            Text(verbatim: category.title)
                                .font(LibraryFont.title())
                                .fixedSize()
                                .foregroundStyle(selected ? Color.ppAccentText : Color.ppTextSecondary)
                                .frame(minWidth: 44, minHeight: 48)
                                .overlay(alignment: .bottom) {
                                    if selected { Capsule().fill(Color.ppAccentText).frame(height: 3) }
                                }
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityIdentifier("pp.favorites.filter." + category.rawValue)
                        .id(category)
                    }
                }
            }
            .background(alignment: .bottom) { Divider() }
        }
    }

    private func header(count: Int, loading: Bool, unavailable: Bool) -> some View {
        let title: String
        if library.account == nil { title = savedText("myitems_status_signin") }
        else if loading { title = savedText("myitems_loading") }
        else if unavailable && count == 0 { title = savedText("myitems_status_unavailable") }
        else if count == 1 { title = savedText("myitems_count_single") }
        else { title = String(format: savedText("myitems_count_format"), count) }
        return HStack(spacing: PPSpace.sm) {
            Button { library.close() } label: {
                Image(systemName: "chevron.backward")
                    .font(.headline)
                    .foregroundStyle(Color.ppTextPrimary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("pp.favorites.back")
            .accessibilityLabel(Text(verbatim: savedText("Back")))
            Text(verbatim: savedText("myitems_dock_title"))
                .font(.custom("Beiruti-Bold", size: 22, relativeTo: .title2))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .foregroundStyle(Color.ppTextPrimary)
                .accessibilityAddTraits(.isHeader)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityValue(Text(verbatim: title))
            Button { library.reload() } label: {
                Group {
                    if library.refreshing { ProgressView() }
                    else { Image(systemName: "arrow.clockwise") }
                }.frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.ppAccentText)
            .accessibilityLabel(Text(verbatim: savedText("myitems_refresh_accessibility")))
            .accessibilityIdentifier("pp.favorites.refresh")
            .disabled(library.refreshing || library.account == nil)
        }
        .padding(.vertical, PPSpace.xs)
    }

    private func state(symbol: String, title: String, detail: String, action: String? = nil,
                       perform: @escaping () -> Void = {}) -> some View {
        VStack(spacing: PPSpace.md) {
            Image(systemName: symbol).font(.largeTitle)
                .foregroundStyle(Color.ppTextSecondary).accessibilityHidden(true)
            Text(verbatim: savedText(title)).font(LibraryFont.title(22))
                .foregroundStyle(Color.ppTextPrimary).accessibilityAddTraits(.isHeader)
            Text(verbatim: detail).font(LibraryFont.detail).foregroundStyle(Color.ppTextSecondary)
            if let action {
                Button(action: perform) {
                    Text(verbatim: savedText(action)).font(LibraryFont.title())
                        .frame(minWidth: 44, minHeight: 44)
                }.foregroundStyle(Color.ppAccentText)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: 380)
        .frame(maxWidth: .infinity)
        .padding(.vertical, PPSpace.xxxl)
    }
}

// MARK: - A saved item with independent, labeled controls

@MainActor
private struct FavoriteRow: View {
    @ObservedObject var library: FavoriteLibrary
    let entry: SavedEntry
    @Environment(\.dynamicTypeSize) private var typeSize
    @Binding var removalID: SavedEntry.ID?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private enum Focus: Hashable { case heart, question }
    @AccessibilityFocusState private var focus: Focus?
    private var confirmsRemoval: Bool { removalID == entry.id }
    private var stacked: Bool { typeSize >= .xxLarge }
    @State private var quantity = 0
    @State private var conflictingLines = false
    @State private var playing = false
    private var model: PPUniversalCellViewModel { entry.model }
    private var busy: Bool { library.operations[entry.id] != nil }
    private var product: Bool { entry.id.source == .products }
    private var variants: Bool { PPUniversalCellSwiftUIBridge.requiresVariantSelection(for: model) }
    private var stock: Int { PPUniversalCellSwiftUIBridge.stockLimit(for: model) }
    private var tracksCart: Bool { product && PPUniversalCellSwiftUIBridge.usesQuantityControl(for: model) }
    private var visibilityTitle: String {
        savedText(model.isPubliclyVisible ? "listing_hide_action" : "listing_show_action")
    }

    private func label(_ key: String) -> String {
        String(format: savedText(key), model.title)
    }

    private var videoURL: URL? {
        guard model.isVideoMedia, let path = model.videoURL, let url = URL(string: path),
              ["https", "http"].contains(url.scheme?.lowercased() ?? "") else { return nil }
        return url
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            if stacked {
                HStack(spacing: PPSpace.md) {
                    thumbnail
                    Spacer(minLength: 0)
                    itemActions
                }
                details
            } else {
                HStack(alignment: .center, spacing: PPSpace.md) {
                    thumbnail
                    VStack(alignment: .leading, spacing: 0) {
                        details
                        if tracksCart && !confirmsRemoval && quantity == 0 { cartControls }
                    }
                    itemActions
                }
            }
            if confirmsRemoval {
                removalPrompt
                    .transition(.opacity)
            } else if tracksCart && (stacked || quantity > 0) {
                cartControls
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: confirmsRemoval)
        .onAppear(perform: syncCart)
        .onChange(of: ObjectIdentifier(model)) { _ in
            if confirmsRemoval { removalID = nil }
            syncCart()
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("CartUpdated"))
            .receive(on: DispatchQueue.main)) { _ in syncCart() }
    }

    private var thumbnail: some View {
        ZStack(alignment: .bottomTrailing) {
            Button { library.open(entry) } label: {
                photo.frame(width: 92, height: 92).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHidden(true)
            .contextMenu { actions }
            if let url = videoURL {
                Button { playing = true } label: {
                    Image(systemName: "play.fill")
                        .font(.subheadline)
                        .foregroundStyle(Color.ppTextPrimary)
                        .frame(width: 32, height: 32)
                        .background(Color.ppSurfaceElevated, in: Circle())
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: savedText("marketplace_play_video")))
                .sheet(isPresented: $playing) { SavedVideo(url: url) }
            }
        }
    }

    private var summary: String {
        let value: String = model.priceText.isEmpty && entry.id.source == .ads ? model.availabilityText : model.priceText
        return [entry.metadata, value].filter { !$0.isEmpty && $0 != model.title }.joined(separator: " · ")
    }

    private var details: some View {
        Button { library.open(entry) } label: {
            VStack(alignment: .leading, spacing: PPSpace.xs) {
                Text(verbatim: model.title)
                    .font(LibraryFont.title(18))
                    .foregroundStyle(Color.ppTextPrimary)
                    .lineLimit(stacked ? nil : 2)
                if !entry.metadata.isEmpty && entry.metadata != model.title {
                    Text(verbatim: entry.metadata)
                        .font(LibraryFont.detail)
                        .foregroundStyle(Color.ppTextSecondary)
                        .lineLimit(stacked ? nil : 2)
                }
                if !model.priceText.isEmpty {
                    Text(verbatim: model.priceText)
                        .font(LibraryFont.title())
                        .foregroundStyle(Color.ppTextPrimary)
                } else if entry.id.source == .ads && !model.availabilityText.isEmpty {
                    Text(verbatim: model.availabilityText)
                        .font(LibraryFont.detail).foregroundStyle(Color.ppTextSecondary)
                }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: label("favorites_open_format")))
        .accessibilityValue(Text(verbatim: summary))
        .accessibilityAction(named: Text(verbatim: savedText("Share"))) { library.share(entry) }
        .accessibilityAction(named: Text(verbatim: savedText("myitems_orion_remove"))) { requestRemoval() }
        .contextMenu { actions }
    }

    private var itemActions: some View {
        VStack(spacing: 0) {
            Button {
                if confirmsRemoval { keepSaved() } else { requestRemoval() }
            } label: {
                Group {
                    if busy { ProgressView() }
                    else { Image(systemName: "heart.fill").font(.title3).foregroundStyle(Color.ppAccentText) }
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
            }
            .disabled(busy)
            .accessibilityLabel(Text(verbatim: confirmsRemoval
                ? savedText("myitems_orion_keep") : label("favorites_remove_format")))
            .accessibilityFocused($focus, equals: .heart)
            if model.isOwner {
                Menu { actions } label: {
                    Image(systemName: "ellipsis").frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel(Text(verbatim: label("favorites_actions_format")))
            } else {
                Button { library.share(entry) } label: {
                    Image(systemName: "square.and.arrow.up").frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel(Text(verbatim: label("favorites_share_format")))
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.ppTextSecondary)
    }

    private func requestRemoval() {
        guard !busy, library.current(entry) else { return }
        removalID = entry.id
    }

    private func keepSaved() {
        removalID = nil
        focus = .heart
    }

    private var removalDetail: String {
        switch entry.id.source {
        case .products: return savedText("saved_for_later_unsave_confirm_message")
        case .adoption: return savedText("adopt_detail_favorite_remove_hint")
        case .ads: return savedText("myitems_orion_remove_message")
        }
    }

    private var removalPrompt: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            Text(verbatim: label("favorites_remove_format"))
                .font(LibraryFont.title()).foregroundStyle(Color.ppTextPrimary)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($focus, equals: .question)
            Text(verbatim: removalDetail)
                .font(LibraryFont.detail).foregroundStyle(Color.ppTextSecondary)
            if stacked {
                VStack(spacing: PPSpace.sm) { removalActions }
            } else {
                HStack(spacing: PPSpace.md) { removalActions }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { focus = .question }
        .accessibilityAction(.escape) { keepSaved() }
    }

    @ViewBuilder private var removalActions: some View {
        Button(action: keepSaved) {
            Text(verbatim: savedText("myitems_orion_keep"))
                .font(LibraryFont.title(16))
                .foregroundStyle(Color.ppTextPrimary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, PPSpace.sm)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: PPCorner.small))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        Button(role: .destructive) {
            guard confirmsRemoval, !busy, library.current(entry) else { return }
            removalID = nil
            library.remove(entry)
        } label: {
            Label(savedText("myitems_orion_remove"), systemImage: "trash")
                .font(LibraryFont.title(16))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .disabled(busy)
    }

    private var photo: some View {
        Color.ppSecondarySurface.aspectRatio(1, contentMode: .fit)
            .overlay {
                if let url = model.imageURL, !url.isEmpty {
                    AppRemoteImage(urlString: url, displaySize: CGSize(width: 300, height: 300),
                                   contentMode: product ? .fit : .fill, fadeDuration: 0, showsRetryAction: false) {
                        PPPeekabooMedia(kind: .photo)
                    } failurePlaceholder: {
                        imagePlaceholder
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else { imagePlaceholder }
            }
            .clipShape(RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
            .accessibilityHidden(true)
    }

    @ViewBuilder private var imagePlaceholder: some View {
        if let local = model.image ?? model.placeholder {
            Image(uiImage: local).resizable().scaledToFit()
        } else {
            PPPeekabooMedia(kind: .photo, showsLoadingIndicator: false)
        }
    }

    @ViewBuilder private var actions: some View {
        Button(savedText("Details")) { library.open(entry) }
        Button(savedText("Share")) { library.share(entry) }
        if tracksCart && !conflictingLines && (variants || stock > quantity) {
            Button(savedText(variants ? "universal_variant_choose_options" : "addToCart")) {
                if variants { library.options(entry) } else { change(by: 1) }
            }.disabled(busy)
        }
        if model.isOwner {
            Button(visibilityTitle) { library.toggleVisibility(entry) }.disabled(busy)
        }
        Button(savedText("myitems_orion_remove"), role: .destructive) {
            requestRemoval()
        }.disabled(busy)
    }

    @ViewBuilder private var cartControls: some View {
        if conflictingLines {
            cartButton(savedText("universal_variant_choose_options")) { library.open(entry) }
        } else if variants {
            cartButton(savedText("universal_variant_choose_options")) { library.options(entry) }
        } else if quantity > 0 {
            HStack(spacing: 0) {
                Button { change(by: -1) } label: {
                    Image(systemName: quantity == 1 ? "trash" : "minus")
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel(Text(verbatim: label(quantity == 1 ? "favorites_remove_cart_format" : "cart_cell_decrease_format")))
                Text(quantity, format: .number)
                    .font(LibraryFont.title()).monospacedDigit().foregroundStyle(Color.ppTextPrimary)
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel(Text(verbatim: String(format: savedText("a11y_cell_qty_in_cart_format"), quantity)))
                Button { change(by: 1) } label: {
                    Image(systemName: "plus").frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .disabled(quantity >= stock)
                .accessibilityLabel(Text(verbatim: label("cart_cell_increase_format")))
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.ppAccentText)
            .background(Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: PPCorner.small))
            .disabled(busy)
        } else if stock > 0 {
            cartButton(savedText("addToCart")) { change(by: 1) }
        } else {
            let subscribed = library.notified.contains(entry.id)
            cartButton(savedText(subscribed ? "universal_cart_alert_saved" : "home_pulse_notify_available")) {
                library.notify(entry)
            }
            .disabled(subscribed)
            .accessibilityLabel(Text(verbatim: subscribed
                ? savedText("universal_cart_alert_saved") : label("favorites_notify_format")))
        }
    }

    private func cartButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(verbatim: title)
                .font(LibraryFont.title(16))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
                .opacity(busy ? 0 : 1)
                .overlay { if busy { ProgressView() } }
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.ppAccentText)
        .disabled(busy)
    }

    private func syncCart() {
        guard tracksCart else { return }
        conflictingLines = library.hasConflictingLines(entry)
        let next = PPUniversalCellSwiftUIBridge.cartQuantity(for: model)
        if quantity != next { quantity = next }
    }

    private func change(by delta: Int) {
        let previous = quantity
        syncCart()
        guard previous == quantity else { return }
        library.commit(quantity + delta, previous: quantity, item: entry)
    }
}

private struct SavedVideo: View {
    let url: URL
    @State private var player: AVPlayer?
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(spacing: 0) {
            Button(savedText("Done")) { dismiss() }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .trailing)
                .padding(.horizontal, PPSpace.base)
            VideoPlayer(player: player)
                .onAppear {
                    let current = AVPlayer(url: url)
                    player = current
                    current.play()
                }
                .onDisappear {
                    player?.pause()
                    player = nil
                }
        }
    }
}
