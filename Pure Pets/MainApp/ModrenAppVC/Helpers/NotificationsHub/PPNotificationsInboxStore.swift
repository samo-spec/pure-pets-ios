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
    @Published var reportReceipt: PPNotificationInboxItem?
    /// Document IDs currently playing the pop-back read confirmation pulse.
    @Published private(set) var recentlyRevealedReadDocumentIDs: Set<String> = []

    /// Set by the hosting controller so chat / order routing keeps using the
    /// real navigation stack instead of a SwiftUI-owned one.
    weak var hostViewController: UIViewController?

    // MARK: Private state

    private var inboxListener: ListenerRegistration?
    private var authStateListenerHandle: AuthStateDidChangeListenerHandle?
    private var notificationTokens: [NSObjectProtocol] = []
    private var loadGeneration: Int = 0
    private var observedUID: String = ""
    private var pendingReportReceipt: (documentID: String, ownerUID: String)?
    private var orderTapGeneration = 0
    private var rawPayloads: [(documentID: String, payload: [String: Any], isRead: Bool)] = []
    private var locallyReadDocumentIDs: Set<String> = []
    private var deferredRevealDocumentIDs: Set<String> = []
    private var isHostVisible = false
    private var pendingRevealTask: Task<Void, Never>?
    private var pendingRevealFallbackTask: Task<Void, Never>?
    private var recentlyRevealedClearTasks: [String: Task<Void, Never>] = [:]
    private var refreshContinuations: [CheckedContinuation<Void, Never>] = []
    private(set) var hasActivated = false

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
        pendingRevealTask?.cancel()
        pendingRevealFallbackTask?.cancel()
        recentlyRevealedClearTasks.values.forEach { $0.cancel() }
        inboxListener?.remove()
        if let handle = authStateListenerHandle {
            Auth.auth().removeStateDidChangeListener(handle)
        }
        notificationTokens.forEach { NotificationCenter.default.removeObserver($0) }
    }

    // MARK: Host visibility & pop-back read reveal

    func setHostVisible(_ visible: Bool) {
        isHostVisible = visible
        if !visible {
            pendingReportReceipt = nil
            reportReceipt = nil
            orderTapGeneration &+= 1
            pendingRevealTask?.cancel()
            pendingRevealTask = nil
            pendingRevealFallbackTask?.cancel()
            pendingRevealFallbackTask = nil
        } else if let pending = pendingReportReceipt {
            pendingReportReceipt = nil
            openReportReceipt(documentID: pending.documentID, ownerUID: pending.ownerUID)
        }
    }

    func handleHostDidAppear() {
        isHostVisible = true
        scheduleDeferredReadRevealIfNeeded()
    }

    private func scheduleDeferredReadRevealIfNeeded() {
        guard isHostVisible, !deferredRevealDocumentIDs.isEmpty else { return }

        pendingRevealTask?.cancel()
        pendingRevealFallbackTask?.cancel()
        pendingRevealFallbackTask = nil

        if UIAccessibility.isReduceMotionEnabled {
            revealDeferredReadItems()
            return
        }

        // Wait one brief settle beat after the pop transition lands so the user's
        // eye sees the row smoothly transition from unread to read.
        pendingRevealTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 90_000_000)
            guard !Task.isCancelled else { return }
            self?.revealDeferredReadItems()
        }
    }

    private func scheduleRevealFallbackIfNavigationDidNotLeave(documentID: String) {
        pendingRevealFallbackTask?.cancel()
        pendingRevealFallbackTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_400_000_000)
            guard !Task.isCancelled else { return }
            guard let self, self.isHostVisible, self.deferredRevealDocumentIDs.contains(documentID) else { return }
            self.revealDeferredReadItems(matching: [documentID])
        }
    }

    private func revealDeferredReadItems(matching targetIDs: Set<String>? = nil) {
        let toReveal = targetIDs.map { deferredRevealDocumentIDs.intersection($0) } ?? deferredRevealDocumentIDs
        guard !toReveal.isEmpty else { return }

        deferredRevealDocumentIDs.subtract(toReveal)
        let reduceMotion = UIAccessibility.isReduceMotionEnabled

        let applyTransition = {
            if !reduceMotion {
                self.recentlyRevealedReadDocumentIDs.formUnion(toReveal)
            }
            self.items = self.mapItems(from: self.rawPayloads)
        }

        if reduceMotion {
            applyTransition()
        } else {
            withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                applyTransition()
            }
            for docID in toReveal {
                scheduleClearRecentlyRevealed(documentID: docID)
            }
        }
    }

    private func scheduleClearRecentlyRevealed(documentID: String) {
        recentlyRevealedClearTasks[documentID]?.cancel()
        recentlyRevealedClearTasks[documentID] = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 620_000_000)
            guard !Task.isCancelled, let self else { return }
            self.recentlyRevealedClearTasks[documentID] = nil
            guard self.recentlyRevealedReadDocumentIDs.contains(documentID) else { return }
            if UIAccessibility.isReduceMotionEnabled {
                self.recentlyRevealedReadDocumentIDs.remove(documentID)
            } else {
                withAnimation(.easeOut(duration: 0.24)) {
                    self.recentlyRevealedReadDocumentIDs.remove(documentID)
                }
            }
        }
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
        case .reportReceipt:
            return PPHubText("notifications_inbox_open_report_hint")
        case .community:
            if PPHubPayload.firstScalarAcrossPayload(item.payload, keys: ["caseChat"]) == "1" {
                return PPHubText("community_case_link_hint")
            }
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
        deferredRevealDocumentIDs.removeAll()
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
            pendingReportReceipt = nil
            reportReceipt = nil
            orderTapGeneration &+= 1
            observedUID = uid
            rawPayloads = []
            items = []
            locallyReadDocumentIDs.removeAll()
            deferredRevealDocumentIDs.removeAll()
            recentlyRevealedReadDocumentIDs.removeAll()
            pendingRevealTask?.cancel()
            pendingRevealTask = nil
            pendingRevealFallbackTask?.cancel()
            pendingRevealFallbackTask = nil
            recentlyRevealedClearTasks.values.forEach { $0.cancel() }
            recentlyRevealedClearTasks.removeAll()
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

    private func effectiveIsRead(documentID: String, serverIsRead: Bool) -> Bool {
        if deferredRevealDocumentIDs.contains(documentID) {
            return false
        }
        return serverIsRead || locallyReadDocumentIDs.contains(documentID)
    }

    private func apply(documents: [QueryDocumentSnapshot]) {
        var payloads: [(documentID: String, payload: [String: Any], isRead: Bool)] = []
        var serverReadIDs = Set<String>()
        for document in documents {
            let payload = document.data()
            if PPHubPayload.isProviderOnlyNotification(payload) { continue }
            let isRead = PPHubPayload.boolean(payload["isRead"]) || PPHubPayload.boolean(payload["read"])
            let docID = PPHubPayload.trimmed(document.documentID)
            if isRead {
                serverReadIDs.insert(docID)
            }
            payloads.append((documentID: document.documentID, payload: payload, isRead: isRead))
        }

        // Prune optimistic entries once confirmed on server so the set stays bounded.
        locallyReadDocumentIDs.subtract(serverReadIDs)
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
                let displayedRead = effectiveIsRead(documentID: documentID, serverIsRead: entry.isRead)

                return PPNotificationInboxItem(
                    id: identifier.isEmpty ? documentID : identifier,
                    documentID: documentID,
                    inboxOwnerUID: observedUID,
                    title: title,
                    subtitle: subtitle,
                    categoryTitle: PPHubPayload.categoryTitle(for: payload),
                    symbolName: PPHubPayload.symbolName(for: payload),
                    accentColor: PPHubPayload.accentColor(for: payload),
                    timestamp: PPHubPayload.date(
                        from: payload["createdAt"] ?? payload["occurredAt"] ?? payload["updatedAt"]
                    ),
                    payload: payload,
                    isRead: displayedRead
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

    private func markItemReadIfNeeded(_ item: PPNotificationInboxItem, deferRevealUntilReturn: Bool) {
        let documentID = PPHubPayload.trimmed(item.documentID)
        guard !item.isRead, !documentID.isEmpty else { return }

        let uid = observedUID
        guard !uid.isEmpty, Auth.auth().currentUser?.uid == uid else { return }

        locallyReadDocumentIDs.insert(documentID)
        if deferRevealUntilReturn {
            deferredRevealDocumentIDs.insert(documentID)
            scheduleRevealFallbackIfNavigationDidNotLeave(documentID: documentID)
        } else {
            applyImmediateAnimatedRead(documentID: documentID)
        }

        Functions.functions(region: "us-central1")
            .httpsCallable("userNotificationInboxReadAck")
            .call(["notificationId": documentID]) { [weak self] _, error in
                guard let self else { return }
                MainActor.assumeIsolated {
                    if let error {
                        let nsError = error as NSError
                        print("[NotificationsInbox] Read acknowledgement failed | domain=\(nsError.domain) code=\(nsError.code)")
                        guard self.observedUID == uid, Auth.auth().currentUser?.uid == uid else { return }
                        self.rollbackFailedLocalReadState(documentID: documentID)
                        return
                    }
                    guard self.observedUID == uid, Auth.auth().currentUser?.uid == uid else { return }
                    self.applyLocalReadState(documentID: documentID)
                }
            }
    }

    private func applyImmediateAnimatedRead(documentID: String) {
        let reduceMotion = UIAccessibility.isReduceMotionEnabled
        let applyChange = {
            if !reduceMotion {
                self.recentlyRevealedReadDocumentIDs.insert(documentID)
            }
            self.items = self.mapItems(from: self.rawPayloads)
        }
        if reduceMotion {
            applyChange()
        } else {
            withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                applyChange()
            }
            scheduleClearRecentlyRevealed(documentID: documentID)
        }
    }

    private func applyLocalReadState(documentID: String) {
        if let index = rawPayloads.firstIndex(where: { PPHubPayload.trimmed($0.documentID) == documentID }) {
            rawPayloads[index].isRead = true
        }
        // If this item is waiting to animate on pop-back, preserve its deferred
        // visual state until `handleHostDidAppear()` triggers the reveal.
        guard !deferredRevealDocumentIDs.contains(documentID) else { return }
        if let index = items.firstIndex(where: { $0.documentID == documentID }), !items[index].isRead {
            if UIAccessibility.isReduceMotionEnabled {
                items[index].isRead = true
            } else {
                withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                    items[index].isRead = true
                }
            }
        }
    }

    private func rollbackFailedLocalReadState(documentID: String) {
        locallyReadDocumentIDs.remove(documentID)
        deferredRevealDocumentIDs.remove(documentID)
        recentlyRevealedReadDocumentIDs.remove(documentID)
        recentlyRevealedClearTasks[documentID]?.cancel()
        recentlyRevealedClearTasks[documentID] = nil
        items = mapItems(from: rawPayloads)
    }

    // MARK: Selection

    // Both push and inbox taps resolve the server-owned receipt. The push
    // body is never presented as evidence and the private case is never read.
    func openReportReceipt(documentID: String, ownerUID: String) {
        guard let user = Auth.auth().currentUser, !user.isAnonymous,
              user.uid == ownerUID, observedUID == ownerUID,
              documentID.range(of: "^report_result_[0-9a-f]{64}$", options: .regularExpression) != nil else { return }
        // A push can switch to this tab before the navigation host appears.
        guard isHostVisible else {
            pendingReportReceipt = (documentID, ownerUID)
            return
        }
        orderTapGeneration &+= 1
        let generation = orderTapGeneration
        Firestore.firestore().collection("UsersCol").document(ownerUID).collection("inbox").document(documentID)
            .getDocument(source: .server) { [weak self] snapshot, error in
                DispatchQueue.main.async {
                    guard let self, generation == self.orderTapGeneration, user === Auth.auth().currentUser,
                          self.observedUID == ownerUID, self.isHostVisible else { return }
                    guard error == nil, let snapshot, snapshot.exists, !snapshot.metadata.hasPendingWrites,
                          let payload = snapshot.data(), let meta = payload["meta"] as? [String: Any],
                          payload["targetUserID"] as? String == ownerUID, payload["notificationId"] as? String == documentID,
                          payload["notificationType"] as? String == "customer.report.updated",
                          payload["route"] as? String == "report_status", meta["route"] as? String == "report_status",
                          PPHubPayload.firstScalarAcrossPayload(payload, keys: ["schemaVersion"]) == "2",
                          meta["eventType"] as? String == "customer.report.updated",
                          meta["notificationId"] as? String == documentID,
                          meta["targetUid"] as? String == ownerUID, meta["targetActorKey"] as? String == "user:" + ownerUID,
                          meta["environment"] as? String == "production", meta["scope"] as? String == "customer.account",
                          (meta["targetApps"] as? [String])?.contains("user_ios") == true,
                          let reference = meta["contextId"] as? String, documentID == "report_result_" + reference,
                          ["content_report", "chat_report"].contains(PPHubPayload.trimmed(meta["contextType"])),
                          ["dismissed", "resolved"].contains(PPHubPayload.trimmed(meta["reportStatus"])) else {
                        PPHUD.showInfo(PPHubText("notifications_inbox_destination_unavailable"))
                        return
                    }
                    let read = PPHubPayload.boolean(payload["isRead"]) || PPHubPayload.boolean(payload["read"])
                    guard let item = self.mapItems(from: [(documentID, payload, read)]).first else { return }
                    self.reportReceipt = item
                    self.markItemReadIfNeeded(item, deferRevealUntilReturn: false)
                }
            }
    }

    func select(_ item: PPNotificationInboxItem) {
        let destination = PPHubPayload.destination(
            for: item.payload,
            title: item.title,
            subtitle: item.subtitle
        )
        orderTapGeneration &+= 1
        // V2 customer.chat can name a case thread. Never treat it as a personal conversation.
        let caseChat = [item.payload, PPHubPayload.safeDictionary(item.payload["meta"]),
                        PPHubPayload.safeDictionary(item.payload["data"])].contains { layer in
            PPHubPayload.firstScalar(in: layer, keys: ["caseChat"]) == "1" ||
                (PPHubPayload.firstScalar(in: layer, keys: ["organizationProtocol"]) == "1" &&
                 PPHubPayload.firstScalar(in: layer, keys: ["scope"]) == "customer.chat")
        }
        let contextType = PPHubPayload.firstScalarAcrossPayload(item.payload, keys: ["contextType"])
        let caseContext = contextType == "adoption_application"
        let correction = PPHubPayload.routeValue(from: item.payload) == "community/activity" &&
            PPHubPayload.firstScalarAcrossPayload(item.payload, keys: ["targetType"]) == "adoption_listing" &&
            PPHubPayload.firstScalarAcrossPayload(item.payload, keys: ["action"]) == "request_changes"
        let correctionID = correction ? PPHubPayload.firstScalarAcrossPayload(item.payload, keys: ["targetId"]) : ""
        let caseID = caseContext ? PPHubPayload.firstScalarAcrossPayload(item.payload, keys: ["contextId"]) : ""
        let recipient = PPHubPayload.firstScalarAcrossPayload(item.payload, keys: ["targetUid", "targetUserID"])
        if caseChat {
            guard case let .community(route, applicationID) = destination,
                  route == "community/adoption/application", contextType.isEmpty || caseContext,
                  !applicationID.isEmpty || !caseID.isEmpty else {
                PPHUD.showError(PPHubText("community_application_unavailable"))
                return
            }
        }
        if correction {
            guard !correctionID.isEmpty, !correctionID.contains("/"), correctionID.count <= 220,
                  observedUID == item.inboxOwnerUID, PPCommunityService.customerUID == item.inboxOwnerUID,
                  recipient.isEmpty || recipient == item.inboxOwnerUID else {
                PPHUD.showError(PPHubText("community_application_unavailable"))
                return
            }
        }
        if case let .community(route, id) = destination, route.lowercased() == "community/adoption/application" {
            guard !id.isEmpty || !caseID.isEmpty, id.isEmpty || caseID.isEmpty || id == caseID,
                  let user = Auth.auth().currentUser, !user.isAnonymous, user.uid == item.inboxOwnerUID,
                  observedUID == user.uid, recipient.isEmpty || recipient == user.uid else {
                PPHUD.showError(PPHubText("community_application_unavailable"))
                return
            }
        }
        switch destination {
        case .reportReceipt:
            openReportReceipt(documentID: item.documentID, ownerUID: item.inboxOwnerUID)
            return
        case .order:
            break // Defer even the local read state until the order is verified.
        case .community where correction:
            break // Only the owner’s presented editor acknowledges this notice.
        case let .community(route, _) where route.lowercased() == "community/adoption/application":
            break // Wait for this account's authorized detail to become visible.
        case .community, .chat:
            markItemReadIfNeeded(item, deferRevealUntilReturn: hostViewController != nil)
        case .chats:
            markItemReadIfNeeded(item, deferRevealUntilReturn: false)
        case .unavailable:
            if !caseContext, !PPHubPayload.isOrderNotification(item.payload) {
                markItemReadIfNeeded(item, deferRevealUntilReturn: false)
            }
        }

        // The community destination carries a private application ID. Do not log route payloads.

        switch destination {
        case .reportReceipt: return
        case let .community(route, applicationID):
            guard let host = hostViewController else {
                revealDeferredReadItems(matching: [item.documentID])
                PPHUD.showInfo(PPHubText("notifications_inbox_destination_unavailable"))
                return
            }

            let controller = PPCommunityViewController()
            controller.initialRoute = route
            controller.initialApplicationID = applicationID
            if correction || route.lowercased() == "community/adoption/application" {
                controller.initialRecipientUID = item.inboxOwnerUID
                if correction {
                    controller.initialCorrectionID = correctionID
                    controller.initialApplicationID = ""
                } else if applicationID.isEmpty { controller.initialApplicationID = caseID }
                if caseChat, !controller.prepareAdoptionCaseMessage(item.payload) {
                    PPHUD.showError(PPHubText("community_application_unavailable"))
                    return
                }
                controller.onAdoptionCasePresented = { [weak self] in
                    guard let self, self.observedUID == item.inboxOwnerUID,
                          PPCommunityService.customerUID == item.inboxOwnerUID else { return }
                    self.markItemReadIfNeeded(item, deferRevealUntilReturn: true)
                }
            }
            if let navigationController = host.navigationController {
                navigationController.pushViewController(controller, animated: true)
            } else {
                let navigationController = PPNavigationController(rootViewController: controller)
                navigationController.modalPresentationStyle = .fullScreen
                host.present(navigationController, animated: true)
            }

        case .chat:
            guard let host = hostViewController else {
                revealDeferredReadItems(matching: [item.documentID])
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
            guard let host = hostViewController, !orderID.isEmpty, !orderID.contains("/"),
                  let tappingUser = Auth.auth().currentUser, !tappingUser.isAnonymous,
                  let uid = PPOrderDetailsRouter.notificationRecipient(for: item.payload, inboxOwner: item.inboxOwnerUID),
                  uid == tappingUser.uid, uid == observedUID else {
                PPHUD.showError(PPHubText("order_support_unavailable_no_order"))
                return
            }

            let generation = orderTapGeneration
            let childID = PPHubPayload.firstStringAcrossPayload(
                item.payload, keys: ["fulfillmentId", "fulfillmentID", "fulfillmentOrderId", "fulfillmentOrderID"]
            )
            let orderRef = Firestore.firestore().collection("Orders").document(orderID)
            orderRef.getDocument(source: .server) { [weak self, weak host] snapshot, error in
                MainActor.assumeIsolated {
                    guard let self, generation == self.orderTapGeneration, let host,
                          host === self.hostViewController else { return }
                    guard error == nil, let snapshot, snapshot.exists, snapshot.documentID == orderID,
                          !snapshot.metadata.isFromCache, !snapshot.metadata.hasPendingWrites,
                          tappingUser === Auth.auth().currentUser, uid == self.observedUID,
                          let current = self.rawPayloads.first(where: { $0.documentID == item.documentID }),
                          PPHubPayload.orderID(from: current.payload) == orderID,
                          PPOrderDetailsRouter.notificationRecipient(for: current.payload, inboxOwner: uid) == uid else {
                        PPHUD.showError(PPHubText("order_support_unavailable_no_order"))
                        return
                    }

                    let data = snapshot.data() ?? [:]
                    let owner = (data["userId"] ?? data["uid"]) as? String
                    guard owner == uid, let order = PPOrder(from: snapshot) else {
                        PPHUD.showError(PPHubText("order_support_unavailable_no_order"))
                        return
                    }

                    let detailsVC = PPOrderDetailsRouter.controller(with: order)
                    PPOrderDetailsRouter.configureFulfillmentFocus(childID, on: detailsVC)
                    if !current.isRead && !self.locallyReadDocumentIDs.contains(item.documentID) {
                        self.markItemReadIfNeeded(item, deferRevealUntilReturn: true)
                    }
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
