//
//  PPChatCellBridge.swift
//  Pure Pets
//
//  UIKit ↔ SwiftUI bridge: hosts PPExpandableChatCell inside
//  UITableViewCell via UIHostingConfiguration.
//
//  Migration owner: this is the SOLE bridge from the ObjC
//  UserChatsViewController to the SwiftUI PPWorldClassChatCell package.
//  The legacy ChCell.h/.m is archived in _ArchivedLegacyIOSAPP/ChCells/.
//
//  Created on 2026-08-05.
//

import UIKit
import SwiftUI
import ObjectiveC
import PPChatCellCore
import PPChatCellUI

private var ppChatLegacyHostAssociationKey: UInt8 = 0

extension PPInboxPalette {
    static var tags: PPInboxTagPalette {
        PPInboxTagPalette(canvas: Color(uiColor: canvas), card: Color(uiColor: card),
                          honey: Color(uiColor: honey), metal: Color(uiColor: thread),
                          ink: Color(uiColor: ink), secondary: Color(uiColor: secondary))
    }
}

// MARK: - SwiftUI Host State

@MainActor
private final class PPChatCellExpansionStore: ObservableObject {
    @Published var expandedConversationID: String?
    @Published var leadID: String?
    @Published var nextID: String?
}

@MainActor
private final class PPChatCellContentStore: ObservableObject {
    @Published private(set) var thread: PPChatThreadSnapshot
    @Published var reply = PPQuickReplyStateMachine()
    private(set) var sourceThread: ChatThreadModel

    init(thread: PPChatThreadSnapshot, sourceThread: ChatThreadModel) {
        self.thread = thread
        self.sourceThread = sourceThread
    }

    func apply(_ nextThread: PPChatThreadSnapshot, sourceThread: ChatThreadModel) {
        self.sourceThread = sourceThread
        guard thread != nextThread else { return }
        thread = nextThread
    }
}

@MainActor
private struct PPChatCellHost: View {
    @ObservedObject var contentStore: PPChatCellContentStore
    let style: PPChatCellStyle
    let copy: PPChatCellCopy
    let timestampFormatter: PPChatTimestampFormatter
    @ObservedObject var expansionStore: PPChatCellExpansionStore
    let onOpenChat: () -> Void
    let deleteFromInbox: ((String) -> Void)?
    let sendQuickReply: PPExpandableChatCell.SendReplyAction

    private func presentationStyle(featured: Bool) -> PPChatCellStyle {
        var result = style
        if deleteFromInbox != nil {
            result.avatarSize = featured ? 64 : 44
            result.outerHorizontalInset = PPSpace.screenMargin
            result.collapsedCornerRadius = featured ? 26 : 22
            result.cornerRadius = result.collapsedCornerRadius
            result.shadowRadius = 4
            result.shadowYOffset = 2
        }
        return result
    }

    var body: some View {
        let thread = contentStore.thread

        let featured = expansionStore.leadID == thread.id.rawValue
        let tag = deleteFromInbox.map { delete in
            PPChatInboxTag(featured: featured, palette: PPInboxPalette.tags,
                           replyTitle: PPHubText("inbox_tags_reply"),
                           optionsTitle: PPHubText("inbox_tags_options"),
                           deleteTitle: PPHubText("Delete"),
                           resumeTitle: PPHubText("inbox_tags_resume"),
                           discardTitle: PPHubText("inbox_tags_discard"),
                           reply: $contentStore.reply,
                           requestDeletion: { delete(thread.id.rawValue) })
        }
        VStack(alignment: .leading, spacing: 0) {
            if tag != nil, expansionStore.nextID == thread.id.rawValue {
                Text(PPHubText("inbox_tags_more"))
                    .font(.custom("Beiruti-Bold", size: 20, relativeTo: .headline))
                    .foregroundStyle(Color.ppTextPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, PPSpace.screenMargin)
                    .padding(.top, PPSpace.md)
                    .accessibilityAddTraits(.isHeader)
            }
            PPExpandableChatCell(
                thread: thread,
                isExpanded: Binding(
                    get: { expansionStore.expandedConversationID == thread.id.rawValue },
                    set: { expanded in
                        expansionStore.expandedConversationID = expanded ? thread.id.rawValue : nil
                    }
                ),
                style: presentationStyle(featured: featured),
                copy: copy,
                timestampFormatter: timestampFormatter,
                onOpenChat: { _ in onOpenChat() },
                onOptimisticReply: { _, _ in },
                onReplyCommitted: { _ in },
                onReplyFailed: { _, _ in },
                sendQuickReply: sendQuickReply,
                animationsEnabled: true,
                entranceEnabled: false,
                inboxTag: tag
            )
            .environment(\.ppChatAvatarLoadingArtwork,
                         thread.avatarURL?.scheme == "purepets" ? nil : AnyView(PPPeekabooAvatar(name: thread.displayName)))
        }
    }
}

// MARK: - Bridge

/// Bridges the SwiftUI `PPExpandableChatCell` into a UIKit `UITableViewCell`
/// using `UIHostingConfiguration` (iOS 16+). Callable from Objective-C.
@objcMembers
@MainActor
final class PPChatCellBridge: NSObject {

    // MARK: - Reuse Identity

    static let reuseID = "PPChatCellBridge"

    // MARK: - Expansion State

    private let expansionStore = PPChatCellExpansionStore()
    private var contentStores: [String: PPChatCellContentStore] = [:]

    // Rank is a presentation detail. It can change without replacing the
    // conversation host or transferring the inline composer to another row.
    var inboxDeleteHandler: ((String) -> Void)?

    @objc(pruneInboxToThreads:)
    func pruneInboxToThreads(_ threads: [ChatThreadModel]) {
        let ids = Set(threads.map { $0.id })
        contentStores = contentStores.filter { ids.contains($0.key) }
        if let expanded = expandedConversationID, !ids.contains(expanded) {
            collapseExpanded()
        }
    }

    @objc(setInboxLeadID:nextID:)
    func setInboxLeadID(_ lead: String?, nextID: String?) {
        guard inboxDeleteHandler != nil else { return }
        if expansionStore.leadID != lead { expansionStore.leadID = lead }
        if expansionStore.nextID != nextID { expansionStore.nextID = nextID }
    }

    @objc(thread:matchesInboxText:)
    static func thread(_ thread: ChatThreadModel, matchesInboxText query: String) -> Bool {
        let user = ChatThreadModel.resolveOtherUser(fromThread: thread) ?? thread.otherUser
        let name = displayName(for: user, support: isSupport(thread, user: user))
        if name.localizedStandardContains(query) { return true }
        let message = thread.lastMessage
        return message != "__pp_message_unsent__"
            && message.replacingOccurrences(of: "\n", with: " ").localizedStandardContains(query)
    }

    /// Which conversation (if any) is currently expanded.
    /// Only one at a time — matches `MIGRATION_FROM_CHCELL.md` contract.
    var expandedConversationID: String? {
        expansionStore.expandedConversationID
    }

    /// Collapse any expanded row.
    func collapseExpanded() {
        expansionStore.expandedConversationID = nil
    }

    /// Whether a given conversation is the expanded one.
    func isExpanded(_ conversationID: String) -> Bool {
        expansionStore.expandedConversationID == conversationID
    }

    // MARK: - Hosted Content State

    /// Publishes fresh thread snapshots into existing SwiftUI hosts without
    /// replacing their UIHostingConfiguration or resetting their local state.
    @objc(syncHostedContentWithThreads:)
    func syncHostedContent(with threads: [ChatThreadModel]) {
        var activeConversationIDs = Set<String>()

        for thread in threads {
            let snapshot = Self.makeSnapshot(from: thread)
            let conversationID = snapshot.id.rawValue
            activeConversationIDs.insert(conversationID)
            contentStores[conversationID]?.apply(snapshot, sourceThread: thread)
        }

        contentStores = contentStores.filter {
            activeConversationIDs.contains($0.key)
        }
    }

    /// Updates one existing host in place, if that conversation is currently
    /// materialized. Offscreen rows receive the latest snapshot when dequeued.
    @objc(updateHostedContentWithThread:)
    func updateHostedContent(with thread: ChatThreadModel) {
        let snapshot = Self.makeSnapshot(from: thread)
        contentStores[snapshot.id.rawValue]?.apply(snapshot, sourceThread: thread)
    }

    // MARK: - Cell Configuration

    /// Applies `UIHostingConfiguration` containing `PPExpandableChatCell`
    /// to the provided table view cell.
    ///
    /// - Parameters:
    ///   - cell: The dequeued `UITableViewCell`.
    ///   - thread: The ObjC `ChatThreadModel`.
    ///   - onOpenChat: Called when the user taps the conversation surface.
    func configureCell(
        _ cell: UITableViewCell,
        with thread: ChatThreadModel,
        onOpenChat: @escaping (ChatThreadModel) -> Void
    ) {
        let snapshot = Self.makeSnapshot(from: thread)
        let conversationID = snapshot.id.rawValue
        let contentStore: PPChatCellContentStore
        if let existingStore = contentStores[conversationID] {
            existingStore.apply(snapshot, sourceThread: thread)
            contentStore = existingStore
        } else {
            let newStore = PPChatCellContentStore(
                thread: snapshot,
                sourceThread: thread
            )
            contentStores[conversationID] = newStore
            contentStore = newStore
        }
        let languageCode = Language.currentLanguageCode() ?? "en"
        let locale = Locale(identifier: languageCode)

        let ownerID = UserManager.shared().currentUser?.id ?? ""
        let rootView = PPChatCellHost(
            contentStore: contentStore,
            style: Self.liveStyle,
            copy: .localized(languageCode: languageCode),
            timestampFormatter: PPChatTimestampFormatter(locale: locale),
            expansionStore: expansionStore,
            onOpenChat: { onOpenChat(contentStore.sourceThread) },
            deleteFromInbox: inboxDeleteHandler,
            sendQuickReply: { message, conversationID in
                let liveReceiverID = try await MainActor.run {
                    guard contentStore.thread.id == conversationID,
                          !ownerID.isEmpty, ownerID == UserManager.shared().currentUser?.id else {
                        throw PPQuickReplyFailure.unknown
                    }
                    return contentStore.thread.participantID
                }
                return try await Self.sendQuickReplyBridge(
                    message: message,
                    conversationID: conversationID,
                    receiverID: liveReceiverID,
                    ownerID: ownerID
                )
            }
        )
        // Keep SwiftUI state scoped to one immutable conversation ID even
        // when UIKit reconfigures a reusable hosting cell.
        .id(conversationID)
        .frame(maxWidth: inboxDeleteHandler == nil ? .infinity : 680 + 2 * PPSpace.screenMargin)
        .frame(maxWidth: .infinity)
        .environment(\.locale, locale)
        .environment(
            \.layoutDirection,
            languageCode == "ar" ? .rightToLeft : .leftToRight
        )

        if #available(iOS 16.0, *) {
            cell.contentConfiguration = UIHostingConfiguration {
                rootView
            }
            .margins(.all, 0)
            .minSize(width: 0, height: 76)
        } else {
            let hostingTag = 948271
            if let previousHost = objc_getAssociatedObject(
                cell,
                &ppChatLegacyHostAssociationKey
            ) as? UIViewController {
                previousHost.willMove(toParent: nil)
                previousHost.view.removeFromSuperview()
                previousHost.removeFromParent()
            } else if let hostingView = cell.contentView.viewWithTag(hostingTag) {
                hostingView.removeFromSuperview()
            }
            let host = UIHostingController(rootView: rootView)
            host.view.tag = hostingTag
            host.view.backgroundColor = .clear
            host.view.translatesAutoresizingMaskIntoConstraints = false
            let parentViewController = Self.nearestViewController(from: cell)
            parentViewController?.addChild(host)
            cell.contentView.addSubview(host.view)
            NSLayoutConstraint.activate([
                host.view.topAnchor.constraint(equalTo: cell.contentView.topAnchor),
                host.view.leadingAnchor.constraint(equalTo: cell.contentView.leadingAnchor),
                host.view.trailingAnchor.constraint(equalTo: cell.contentView.trailingAnchor),
                host.view.bottomAnchor.constraint(equalTo: cell.contentView.bottomAnchor)
            ])
            if parentViewController != nil {
                host.didMove(toParent: parentViewController)
            }
            objc_setAssociatedObject(
                cell,
                &ppChatLegacyHostAssociationKey,
                host,
                .OBJC_ASSOCIATION_RETAIN_NONATOMIC
            )
        }

        cell.backgroundColor = .clear
        cell.selectionStyle = .none
    }

    private static func nearestViewController(from responder: UIResponder) -> UIViewController? {
        var candidate = responder.next
        while let current = candidate {
            if let viewController = current as? UIViewController {
                return viewController
            }
            candidate = current.next
        }
        return nil
    }

    /// Resolve the live app color asset so light/dark brand behavior stays
    /// aligned with Pure Pets instead of freezing the package preview color.
    private static var liveStyle: PPChatCellStyle {
        let fallback = UIColor { traits in
            traits.userInterfaceStyle == .dark
            ? UIColor(red: 1.0, green: 155 / 255, blue: 150 / 255, alpha: 1)
            : UIColor(red: 203 / 255, green: 38 / 255, blue: 84 / 255, alpha: 1)
        }
        let brand = UIColor(named: "AppPrimaryColor") ?? fallback
        // Inbox rows meet at their outer insets: 5pt per edge, 10pt between cards.
        return PPChatCellStyle(brand: Color(uiColor: brand), outerVerticalInset: 5)
    }

    // MARK: - Snapshot Mapping

    private static func isSupport(_ thread: ChatThreadModel, user: UserModel?) -> Bool {
        ChatThreadModel.isSupportThread(thread) ||
            user?.id == ChatThreadModel.purePetsOfficialSupportUserID() ||
            thread.memberIDs.contains(ChatThreadModel.purePetsOfficialSupportUserID())
    }

    private static func displayName(for user: UserModel?, support: Bool) -> String {
        if support { return PPHubText("chat_header_support") }
        if let best = user?.ppBestDisplayName(), !best.isEmpty { return best }
        return user?.userName ?? ""
    }

    static func makeSnapshot(from thread: ChatThreadModel) -> PPChatThreadSnapshot {
        let user = ChatThreadModel.resolveOtherUser(fromThread: thread) ?? thread.otherUser
        let conversationID = PPConversationID(thread.id)

        let isSupport = Self.isSupport(thread, user: user)

        // Avatar URL
        let avatarURL: URL? = {
            if isSupport {
                return URL(string: "purepets://support-logo")
            }
            return user?.userImageUrl
        }()

        // Verified
        let isVerified = (user?.isVerified ?? false) || isSupport

        // Presence
        let presence: PPChatPresence = {
            let userID = user?.id ?? ""
            guard !userID.isEmpty else {
                return .offline(lastSeen: nil)
            }
            let online = ChatPresenceManager.shared().isUserOnline(userID)
            if online {
                return .online
            }
            let lastSeen = ChatPresenceManager.shared().lastSeen(forUser: userID)
            return .offline(lastSeen: lastSeen)
        }()

        // Last activity
        let lastActivity: PPChatLastActivity = {
            let lastMsg = thread.lastMessage
            guard !lastMsg.isEmpty else {
                return .none
            }
            if lastMsg == "__pp_message_unsent__" {
                return .deleted
            }
            let cleaned = lastMsg
                .replacingOccurrences(of: "\n", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return .text(sender: nil, text: cleaned.isEmpty ? "" : cleaned)
        }()

        // Timestamp
        let timestamp: Date = {
            let lastAt = thread.lastMessageAt
            if lastAt != Date.distantPast {
                return lastAt
            }
            let ts = thread.timestamp
            if ts != Date.distantPast {
                return ts
            }
            return Date.distantPast
        }()

        return PPChatThreadSnapshot(
            id: conversationID,
            participantID: user?.id ?? "",
            displayName: displayName(for: user, support: isSupport),
            avatarURL: avatarURL,
            isVerified: isVerified,
            presence: presence,
            lastActivity: lastActivity,
            timestamp: timestamp,
            unreadCount: max(0, thread.unreadCount)
        )
    }

    // MARK: - Quick Reply Bridge

    /// Bridges quick-reply sends through `ChManager` by constructing a
    /// `ChatMessageModel` with the typed text and sending it through the
    /// existing messaging pipeline.
    private static func sendQuickReplyBridge(
        message: String,
        conversationID: PPConversationID,
        receiverID: String,
        ownerID: String
    ) async throws -> PPQuickReplyReceipt {
        return try await withCheckedThrowingContinuation { continuation in
            let threadID = conversationID.rawValue
            let resolvedReceiverID = receiverID
                .trimmingCharacters(in: .whitespacesAndNewlines)

            let msg = ChatMessageModel()
            msg.text = message
            msg.messageType = .text
            msg.timestamp = Date()
            msg.id = UUID().uuidString

            let senderID = UserManager.shared().currentUser?.id ?? ""

            msg.senderID = senderID
            msg.receiverID = resolvedReceiverID

            guard !threadID.isEmpty,
                  !senderID.isEmpty, senderID == ownerID,
                  !resolvedReceiverID.isEmpty,
                  senderID != resolvedReceiverID else {
                continuation.resume(throwing: PPQuickReplyFailure.unknown)
                return
            }

            ChManager.shared().sendMessage(
                msg,
                inThread: threadID,
                senderID: senderID
            ) { error in
                if let _ = error {
                    continuation.resume(throwing: PPQuickReplyFailure.server)
                    return
                }
                let msgID = msg.id.isEmpty ? UUID().uuidString : msg.id
                let receipt = PPQuickReplyReceipt(
                    messageID: msgID,
                    conversationID: conversationID,
                    message: message,
                    sentAt: Date()
                )
                continuation.resume(returning: receipt)
            }
        }
    }
}
