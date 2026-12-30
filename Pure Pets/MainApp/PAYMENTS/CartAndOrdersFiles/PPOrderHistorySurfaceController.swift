//
//  PPOrderHistorySurfaceController.swift
//  Pure Pets
//

import SwiftUI
import UIKit
import FirebaseAuth

@available(iOS 17.0, *)
@MainActor
@objc(PPOrderHistorySurfaceController)
final class PPOrderHistorySurfaceController: UIViewController {
    private let store = PPOrderHistorySurfaceStore()
    private var hostingController: UIHostingController<PPOrderHistoryScreen>?
    private static let pageSize = 30
    private var serviceLimit = PPOrderHistorySurfaceController.pageSize
    private var serviceListener: Any?
    private var serviceGeneration = UUID()
    private var isVisible = false
    private var languageObservers: [NSObjectProtocol] = []

    @objc(initWithDelegate:)
    init(delegate: PPOrderHistorySurfaceControllerDelegate) {
        super.init(nibName: nil, bundle: nil)
        store.delegate = delegate
        store.loadServices = { [weak self] more in
            self?.listenForServices(more: more)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("PPOrderHistorySurfaceController is code-only.")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .ppElevatedSurface
        view.semanticContentAttribute = Language.isRTL()
            ? .forceRightToLeft
            : .forceLeftToRight

        let hosting = UIHostingController(
            rootView: PPOrderHistoryScreen(store: store)
        )
        hosting.view.backgroundColor = .clear
        hosting.view.translatesAutoresizingMaskIntoConstraints = false
        addChild(hosting)
        view.addSubview(hosting.view)
        NSLayoutConstraint.activate([
            hosting.view.topAnchor.constraint(equalTo: view.topAnchor),
            hosting.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hosting.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hosting.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        hosting.didMove(toParent: self)
        hostingController = hosting

        for name in ["LanguageDidChangeNotification", "PPLanguageDidChangeNotification"] {
            languageObservers.append(
                NotificationCenter.default.addObserver(
                    forName: Notification.Name(name),
                    object: nil,
                    queue: .main
                ) { [weak self] _ in
                    Task { @MainActor [weak self] in
                        guard let self else { return }
                        self.view.semanticContentAttribute = Language.isRTL()
                            ? .forceRightToLeft
                            : .forceLeftToRight
                        self.store.objectWillChange.send()
                        if self.isVisible {
                            self.listenForServices()
                        }
                    }
                }
            )
        }
    }

    @objc(applySnapshot:)
    func applySnapshot(_ descriptor: PPOrderHistorySnapshotDescriptor) {
        let changedAccount = descriptor.customerUID != store.snapshot.customerUID
        if changedAccount {
            stopListening()
            serviceLimit = Self.pageSize
        }
        store.apply(descriptor)
        if changedAccount && isVisible { listenForServices() }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        isVisible = true
        if serviceListener == nil { listenForServices() }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        isVisible = false
        stopListening()
    }

    deinit {
        for observer in languageObservers {
            NotificationCenter.default.removeObserver(observer)
        }
        if let serviceListener { ServicesManager.sharedInstance().stopServiceRequestsListener(serviceListener) }
    }

    private func stopListening() {
        serviceGeneration = UUID()
        if let serviceListener { ServicesManager.sharedInstance().stopServiceRequestsListener(serviceListener) }
        serviceListener = nil
    }

    private func listenForServices(more: Bool = false) {
        guard isVisible else { return }
        if more && (store.services.isLoading || !store.services.hasMore) { return }
        stopListening()
        let uid = store.snapshot.customerUID
        guard let user = Auth.auth().currentUser, !user.isAnonymous, user.uid == uid else {
            store.services = PPOrderServiceHistory(isLoading: false, errorMessage: PPOrderHistoryText("svc_signin"))
            return
        }
        if more { serviceLimit += Self.pageSize }
        let generation = serviceGeneration
        let limit = serviceLimit
        store.services.isLoading = true
        store.services.errorMessage = nil
        // Read one extra document so an exactly full page doesn't promise a nonexistent next page.
        serviceListener = ServicesManager.sharedInstance().listenCustomerHistoryWithMetadata(limit + 1) {
            [weak self] rows, cached, error in
            guard let self, generation == self.serviceGeneration, self.isVisible,
                  uid == self.store.snapshot.customerUID, uid == Auth.auth().currentUser?.uid else { return }
            if let error {
                self.store.services = PPOrderServiceHistory(isLoading: false, errorMessage: error.localizedDescription)
                return
            }
            var seen = Set<String>()
            let items = rows.prefix(limit).compactMap { row -> PPServiceRequestItem? in
                guard let item = PPServiceRequestItem(dict: row), seen.insert(item.id).inserted else { return nil }
                return item
            }
            self.store.services = PPOrderServiceHistory(
                items: items, isLoading: false, isCached: cached, hasMore: rows.count > limit
            )
        }
    }
}
