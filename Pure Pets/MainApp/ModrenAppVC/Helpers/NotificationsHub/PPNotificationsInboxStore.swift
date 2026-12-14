//
//  PPNotificationsInboxStore.swift
//  Pure Pets
//
//  Data owner for the SwiftUI notifications inbox. Replaces the Firestore /
//  routing half of the legacy `PPNotificationsInboxViewController`.
//
//  Read path: UsersCol/{uid}/inbox ordered by createdAt desc, limit 50, live
//  snapshot listener. Provider/driver-only payloads are filtered out client
//  side so the consumer inbox never shows Pro traffic.
//

import Foundation
import SwiftUI
import UIKit
import FirebaseAuth
import FirebaseFirestore
import FirebaseFunctions

@MainActor
final class PPNotificationsInboxStore: ObservableObject {

    // MARK: Published state

    @Published private(set) var items: [PPNotificationInboxItem] = []
    @Published private(set) var state: PPNotificationsInboxState = .loading

    /// Set by the hosting controller so chat / order routing keeps using the
    /// real navigation stack instead of a SwiftUI-owned one.
    weak var hostViewController: UIViewController?

    // MARK: Private state

    private var inboxListener: ListenerRegistration?
    private var authStateListenerHandle: AuthStateDidChangeListenerHandle?
    private var notificationTokens: [NSObjectProtocol] = []
    private var loadGeneration: Int = 0
    private var observedUID: String = ""
    private var rawPayloads: [(documentID: String, payload: [String: Any], isRead: Bool)] = []
    private var refreshContinuations: [CheckedContinuation<Void, Never>] = []
    private var hasActivated = false

    private var PPHubLocale: Locale {
        Locale(identifier: Language.isRTL() ? "ar" : "en")
    }

    private lazy var dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = PPHubLocale
        formatter.setLocalizedDateFormatFromTemplate("EEE d MMM h:mm a")
        return formatter
    }()

    // MARK: Lifecycle

    /// Deferred until the inbox surface is first shown. The legacy screen wired
    /// its observers and first read inside the child controller's `viewDidLoad`,
    /// which only ran when the Notifications tab was opened — starting the
    /// Firestore listener at hub construction time would add reads at launch.
    func activate() {
        guard !hasActivated else { return }
        hasActivated = true
        registerObservers()
        reloadNotifications()
    }

    deinit {
        inboxListener?.remove()
        if let handle = authStateListenerHandle {
            Auth.auth().removeStateDidChangeListener(handle)
        }
        notificationTokens.forEach { NotificationCenter.default.removeObserver($0) }
    }

    private func registerObservers() {
        let center = NotificationCenter.default
        let refreshNames: [Notification.Name] = [
            UIApplication.didBecomeActiveNotification,
            Notification.Name("PPRemoteNotificationTapped")
        ]
        for name in refreshNames {
            let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.reloadNotifications() }
            }
            notificationTokens.append(token)
        }

        // `PPLanguageDidChangeNotification` is a header-level C constant and is
        // therefore invisible to Swift; its literal value is used directly.
        let languageNames: [Notification.Name] = [
            Notification.Name("LanguageDidChangeNotification"),
            Notification.Name("PPLanguageDidChangeNotification")
        ]
        for name in languageNames {
            let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.handleLanguageChange() }
            }
            notificationTokens.append(token)
        }

        authStateListenerHandle = Auth.auth().addStateDidChangeListener { [weak self] _, _ in
            MainActor.assumeIsolated { self?.reloadNotifications() }
        }
    }

    // MARK: Formatting

    func metaText(for item: PPNotificationInboxItem) -> String {
        var components: [String] = []
        if !item.categoryTitle.isEmpty {
            components.append(item.categoryTitle)
        }

        let meta = PPHubPayload.safeDictionary(item.payload["meta"])
        let orderReference = PPHubPayload.orderReference(fromPayload: item.payload, meta: meta)
        if !orderReference.isEmpty {
            components.append(PPHubPayload.bidiIsolate(orderReference))
        }

        if let timestamp = item.timestamp {
            let dateText = dateFormatter.string(from: timestamp)
            if !dateText.isEmpty { components.append(dateText) }
        }
        return components.joined(separator: " • ")
    }

    func accessibilityHint(for item: PPNotificationInboxItem) -> String {
        switch PPHubPayload.destination(for: item.payload, title: item.title, subtitle: item.subtitle) {
        case .community:
            return PPHubText("notifications_inbox_open_community_hint")
        case .chat:
            return PPHubText("chat_notification_accessibility_hint")
        case .chats:
            return PPHubText("notifications_inbox_open_chats_hint")
        case .order:
            return PPHubText("view_order_status")
        case .unavailable:
            return PPHubText("notifications_inbox_destination_unavailable")
        }
    }

    // MARK: Language

    private func handleLanguageChange() {
        dateFormatter.locale = PPHubLocale
        dateFormatter.setLocalizedDateFormatFromTemplate("EEE d MMM h:mm a")
        // The legacy screen only redrew the cached strings, which left rows in
        // the previous language until the next snapshot. Re-deriving them from
        // the retained payloads keeps the inbox fully bilingual on the spot.
        items = mapItems(from: rawPayloads)
        render(state)
    }

    // MARK: Load

    func refresh() async {
        await withCheckedContinuation { continuation in
            refreshContinuations.append(continuation)
            reloadNotifications()
        }
    }

    private func finishRefresh() {
        let pending = refreshContinuations
        refreshContinuations.removeAll()
        pending.forEach { $0.resume() }
    }

    func reloadNotifications() {
        inboxListener?.remove()
        inboxListener = nil

        let uid = PPHubPayload.trimmed(Auth.auth().currentUser?.uid)
        if observedUID != uid {
            observedUID = uid
            rawPayloads = []
            items = []
        }

        loadGeneration += 1
        let generation = loadGeneration

        if items.isEmpty {
            render(.loading)
        }

        if uid.isEmpty {
            finishRefresh()
            render(.empty)
            return
        }

        let query = Firestore.firestore()
            .collection("UsersCol")
            .document(uid)
            .collection("inbox")
            .order(by: "createdAt", descending: true)
            .limit(to: 50)

        inboxListener = query.addSnapshotListener { [weak self] snapshot, error in
            guard let self else { return }
            MainActor.assumeIsolated {
                guard generation == self.loadGeneration, Auth.auth().currentUser?.uid == uid else { return }

                if let error {
                    self.handleLoadFailure(error)
                    return
                }

                self.apply(documents: snapshot?.documents ?? [])
            }
        }
    }

    private func handleLoadFailure(_ error: Error) {
        let nsError = error as NSError
        print("[NotificationsInbox] Read failed | domain=\(nsError.domain) code=\(nsError.code)")

        finishRefresh()
        if items.isEmpty {
            render(.error)
        } else {
            render(.content)
            PPHUD.showInfo(PPHubText("load_error_title"))
        }
    }

    private func apply(documents: [QueryDocumentSnapshot]) {
        var payloads: [(documentID: String, payload: [String: Any], isRead: Bool)] = []
        for document in documents {
            let payload = document.data()
            if PPHubPayload.isProviderOnlyNotification(payload) { continue }
            let isRead = PPHubPayload.boolean(payload["isRead"]) || PPHubPayload.boolean(payload["read"])
            payloads.append((documentID: document.documentID, payload: payload, isRead: isRead))
        }

        rawPayloads = payloads
        items = mapItems(from: payloads)
        finishRefresh()
        render(items.isEmpty ? .empty : .content)
    }

    private func mapItems(
        from payloads: [(documentID: String, payload: [String: Any], isRead: Bool)]
    ) -> [PPNotificationInboxItem] {
        payloads
            .map { entry in
                let payload = entry.payload
                let rawTitle = PPHubPayload.firstStringAcrossPayload(payload, keys: ["title"])
                let rawBody = PPHubPayload.firstStringAcrossPayload(payload, keys: ["body", "message"])

                var title = PPHubPayload.localizedTitle(
                    rawTitle: rawTitle,
                    rawBody: rawBody,
                    payload: payload
                )
                if title.isEmpty {
                    title = PPHubPayload.categoryTitle(for: payload)
                }

                var subtitle = PPHubPayload.localizedBody(
                    rawBody: rawBody,
                    rawTitle: rawTitle,
                    payload: payload
                )
                if subtitle.isEmpty {
                    subtitle = PPHubPayload.firstStringAcrossPayload(
                        payload,
                        keys: ["message", "status", "description", "detail"]
                    )
                }

                let identifier = PPHubPayload.firstStringAcrossPayload(payload, keys: ["notificationId"])
                let documentID = PPHubPayload.trimmed(entry.documentID)

                return PPNotificationInboxItem(
                    id: identifier.isEmpty ? documentID : identifier,
                    documentID: documentID,
                    title: title,
                    subtitle: subtitle,
                    categoryTitle: PPHubPayload.categoryTitle(for: payload),
                    symbolName: PPHubPayload.symbolName(for: payload),
                    accentColor: PPHubPayload.accentColor(for: payload),
                    timestamp: PPHubPayload.date(
                        from: payload["createdAt"] ?? payload["occurredAt"] ?? payload["updatedAt"]
                    ),
                    payload: payload,
                    isRead: entry.isRead
                )
            }
            .sorted { lhs, rhs in
                let first = lhs.timestamp ?? .distantPast
                let second = rhs.timestamp ?? .distantPast
                return first > second
            }
    }

    private func render(_ next: PPNotificationsInboxState) {
        state = next
    }

    // MARK: Read acknowledgement

    private func markItemReadIfNeeded(_ item: PPNotificationInboxItem) {
        guard !item.isRead, !item.documentID.isEmpty else { return }

        let documentID = item.documentID
        let uid = observedUID
        guard !uid.isEmpty, Auth.auth().currentUser?.uid == uid else { return }
        Functions.functions(region: "us-central1")
            .httpsCallable("userNotificationInboxReadAck")
            .call(["notificationId": documentID]) { [weak self] _, error in
                guard let self else { return }
                MainActor.assumeIsolated {
                    if let error {
                        let nsError = error as NSError
                        print("[NotificationsInbox] Read acknowledgement failed | domain=\(nsError.domain) code=\(nsError.code)")
                        return
                    }
                    guard self.observedUID == uid, Auth.auth().currentUser?.uid == uid else { return }
                    self.applyLocalReadState(documentID: documentID)
                }
            }
    }

    private func applyLocalReadState(documentID: String) {
        if let index = rawPayloads.firstIndex(where: { $0.documentID == documentID }) {
            rawPayloads[index].isRead = true
        }
        if let index = items.firstIndex(where: { $0.documentID == documentID }) {
            items[index].isRead = true
        }
    }

    // MARK: Selection

    func select(_ item: PPNotificationInboxItem) {
        let destination = PPHubPayload.destination(
            for: item.payload,
            title: item.title,
            subtitle: item.subtitle
        )
        markItemReadIfNeeded(item)

        print("PPLAB NotificationsHub select | destination=\(String(describing: destination))")

        switch destination {
        case let .community(route, applicationID):
            guard let host = hostViewController else {
                PPHUD.showInfo(PPHubText("notifications_inbox_destination_unavailable"))
                return
            }

            let controller = PPCommunityViewController()
            controller.initialRoute = route
            controller.initialApplicationID = applicationID
            if let navigationController = host.navigationController {
                navigationController.pushViewController(controller, animated: true)
            } else {
                let navigationController = PPNavigationController(rootViewController: controller)
                navigationController.modalPresentationStyle = .fullScreen
                host.present(navigationController, animated: true)
            }

        case .chat:
            guard let host = hostViewController else {
                PPHUD.showInfo(PPHubText("notifications_inbox_destination_unavailable"))
                return
            }
            let routingPayload = PPHubPayload.chatRoutingPayload(from: item.payload)
            ChNotificationRouter.shared().handleChatNotification(routingPayload, from: host)

        case .chats:
            guard let hub = hostViewController as? PPNotificationsHubViewController else {
                PPHUD.showInfo(PPHubText("notifications_inbox_destination_unavailable"))
                return
            }
            hub.pp_showChats()
            PPHUD.showInfo(PPHubText("notifications_inbox_chat_fallback_message"))

        case let .order(orderID):
            guard let host = hostViewController else {
                PPHUD.showError(PPHubText("order_support_unavailable_no_order"))
                return
            }

            let orderRef = Firestore.firestore().collection("Orders").document(orderID)
            orderRef.getDocument { [weak host] snapshot, error in
                MainActor.assumeIsolated {
                    guard let host else {
                        PPHUD.showError(PPHubText("order_support_unavailable_no_order"))
                        return
                    }
                    guard error == nil, let snapshot, snapshot.exists else {
                        PPHUD.showError(PPHubText("order_support_unavailable_no_order"))
                        return
                    }

                    guard let order = PPOrder(from: snapshot) else {
                        PPHUD.showError(PPHubText("order_support_unavailable_no_order"))
                        return
                    }

                    let detailsVC = PPOrderDetailsRouter.controller(with: order)
                    if let navigationController = host.navigationController {
                        navigationController.pushViewController(detailsVC, animated: true)
                    } else {
                        let navigationController = PPNavigationController(rootViewController: detailsVC)
                        navigationController.modalPresentationStyle = .fullScreen
                        host.present(navigationController, animated: true)
                    }
                }
            }

        case .unavailable:
            PPHUD.showInfo(PPHubText("notifications_inbox_destination_unavailable"))
        }
    }
}


// MARK: - Home notification signal

/// A bounded, read-only signal matching the consumer inbox's latest 50 items.
/// No separate counter collection, push registration, or client-side writes.
@MainActor
final class HomeNotificationBadgeStore: ObservableObject {
    @Published private(set) var hasUnread = false
    private var authHandle: AuthStateDidChangeListenerHandle?
    private var listener: ListenerRegistration?
    private var active = false
    private var generation = 0

    func setActive(_ value: Bool) {
        guard active != value else { return }
        active = value
        if value {
            authHandle = Auth.auth().addStateDidChangeListener { [weak self] _, user in
                let uid = user?.uid
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.active, Auth.auth().currentUser?.uid == uid else { return }
                    self.observe(uid: uid)
                }
            }
        } else {
            if let handle = authHandle { Auth.auth().removeStateDidChangeListener(handle) }
            authHandle = nil
            observe(uid: nil)
        }
    }

    private func observe(uid: String?) {
        generation += 1
        let requestGeneration = generation
        listener?.remove()
        listener = nil
        if hasUnread { hasUnread = false }
        guard active, let uid, !uid.isEmpty else { return }
        listener = Firestore.firestore()
            .collection("UsersCol").document(uid).collection("inbox")
            .order(by: "createdAt", descending: true)
            .limit(to: 50)
            .addSnapshotListener(includeMetadataChanges: true) { [weak self] snapshot, error in
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.active, self.generation == requestGeneration,
                          Auth.auth().currentUser?.uid == uid else { return }
                    if error != nil {
                        if self.hasUnread { self.hasUnread = false }
                        return
                    }
                    // Require a server-confirmed snapshot before showing a signal.
                    guard let snapshot, !snapshot.metadata.isFromCache else { return }
                    let unread = snapshot.documents.contains { document in
                        let payload = document.data()
                        return !PPHubPayload.isProviderOnlyNotification(payload)
                            && !PPHubPayload.boolean(payload["isRead"])
                            && !PPHubPayload.boolean(payload["read"])
                    }
                    if self.hasUnread != unread { self.hasUnread = unread }
                }
            }
    }

    deinit {
        listener?.remove()
        if let handle = authHandle { Auth.auth().removeStateDidChangeListener(handle) }
    }
}
