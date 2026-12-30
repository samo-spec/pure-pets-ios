//
//  PPMessagingScreen.swift
//  Pure Pets
//
//  The Objective-C delegate remains the primary behavior bridge. When a current
//  presenter has not supplied one, this host reuses existing app services for
//  safe local header actions without changing the message transport contract.
//

import AVKit
import Combine
import FirebaseAuth
import FirebaseFirestore
import FirebaseFunctions
import FirebaseStorage
import PurePetsMessagingCore
import PurePetsMessagingUI
import SpearLivingChatHeader
import SwiftUI
import UIKit

func ppMessagingFormat(_ template: String, _ arguments: String...) -> String {
    var rendered = template
    let escapedPercent = "\u{F000}"
    rendered = rendered.replacingOccurrences(of: "%%", with: escapedPercent)

    var consumed = Set<Int>()
    for (index, argument) in arguments.enumerated() {
        let positionalToken = "%\(index + 1)$@"
        if rendered.contains(positionalToken) {
            rendered = rendered.replacingOccurrences(of: positionalToken, with: argument)
            consumed.insert(index)
        }
    }

    for (index, argument) in arguments.enumerated() where !consumed.contains(index) {
        if let range = rendered.range(of: "%@") {
            rendered.replaceSubrange(range, with: argument)
            consumed.insert(index)
        }
    }

    let omitted = arguments.enumerated()
        .filter { !consumed.contains($0.offset) && !$0.element.isEmpty }
        .map(\.element)
    if !omitted.isEmpty {
        rendered += (rendered.isEmpty ? "" : " ") + omitted.joined(separator: " ")
    }

    return rendered.replacingOccurrences(of: escapedPercent, with: "%")
}

private enum PPMessagingContextCache {
    static let storage: NSCache<NSString, NSDictionary> = {
        let cache = NSCache<NSString, NSDictionary>()
        cache.countLimit = 200
        cache.totalCostLimit = 4 * 1024 * 1024
        return cache
    }()

    static func key(_ threadID: String) -> NSString { "PPChatContext_\(threadID)" as NSString }

    static func set(_ payload: [String: Any], for threadID: String) {
        guard !threadID.isEmpty else { return }
        storage.setObject(payload as NSDictionary, forKey: key(threadID), cost: max(1, payload.description.utf8.count))
    }

    static func dictionary(for threadID: String) -> NSDictionary? {
        guard !threadID.isEmpty else { return nil }
        return storage.object(forKey: key(threadID))
    }
}

@objc(PPMessagingContextCacheBridge)
public final class PPMessagingContextCacheBridge: NSObject {
    @objc public static func clear() {
        PPMessagingContextCache.storage.removeAllObjects()
    }
}

// MARK: - Objective-C Host Contract

private enum PPMessagingStickerSendError: Error {
    case handlerUnavailable
    case hostUnavailable
    case threadUnavailable
    case invalidStickerReference
    case identityUnavailable
}

@objc(PPMessagingSwiftUIHostControllerDelegate)
public protocol PPMessagingSwiftUIHostControllerDelegate: AnyObject {
    @objc(messagingHostDidSendText:)
    func messagingHostDidSendText(_ text: String)

    @objc func messagingHostDidTapPhoto()
    @objc func messagingHostDidTapVideo()
    @objc func messagingHostDidTapContact()

    @objc(messagingHostDidSelectSticker:)
    func messagingHostDidSelectSticker(_ sticker: PPChatSticker)

    @objc(messagingHostDidChangeText:)
    func messagingHostDidChangeText(_ text: String)

    @objc(messagingHostDidSendAudio:duration:)
    func messagingHostDidSendAudio(_ audioURL: URL, duration: Double)

    @objc(messagingHostDidRequestAction:messageID:)
    func messagingHostDidRequestAction(_ action: String, messageID: String?)

    @objc(messagingHostDidSeekAudioMessageID:progress:)
    func messagingHostDidSeekAudioMessageID(_ messageID: String, progress: Double)
}

@objc(PPMessagingSwiftUIHostController)
public final class PPMessagingSwiftUIHostController: UIViewController, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    @objc public weak var delegate: PPMessagingSwiftUIHostControllerDelegate? {
        didSet {
            actionRelay?.delegate = delegate
        }
    }

    private static var messagingToolbarSuppressionCount = 0
    private static var previousMessagingKeyboardManagerEnabled: Bool?
    private static var previousMessagingToolbarEnabled: Bool?

    var didOpenConversation: (() -> Void)?
    var didLoadFirstPage: (() -> Void)?
    private let screenState = PPMessagingScreenState()
    private var actionRelay: PPMessagingActionRelay?
    private var hostingController: UIHostingController<MessagingScreenVC>?
    private var chatThread: ChatThreadModel?
    private var configuredThreadUID: String?
    private weak var activeReport: PPMessagingReportSession?
    private var launchPetAdContext: PetAd?
    private var launchAccessoryContext: PetAccessory?
    private var preparedSupportInquiryKey: String?

    // A resumed chat asks the server for its current topic. Never infer a topic
    // from message text, prior UI state or a delayed client-side snapshot.
    private struct OutgoingSupportContext: Sendable {
        var topic: String?
        var continuesTopic = false

        func makeMessage() -> ChatMessageModel {
            let message = ChatMessageModel()
            message.outgoingSupportTopic = topic
            message.continuesSupportTopic = continuesTopic
            return message
        }
    }
    private var outgoingSupport = OutgoingSupportContext()
    private var messagePageLimit = 50
    private var messageObservationGeneration = 0
    // URLs are private to this chat, bounded to the current history window.
    private var stickerScope = UUID()
    private var stickerURLs: [String: String] = [:]
    private var resolvingStickerPaths = Set<String>()
    private var stickerUpdateScheduled = false
    private var conversationActivityGeneration = 0
    private var presenceObserverToken: Any?
    private var observedPresenceUserID = ""
    private var observedTypingThreadID = ""
    private var observedTypingUserID = ""
    private var supportThreadListener: ListenerRegistration?
    private var observedSupportThreadID = ""
    private var isSuppressingMessagingToolbar = false
    private var isOpeningParticipantStories = false
    // Prevent repeated attachment taps from stacking UIKit media pickers.
    private var isPresentingMediaPicker = false
    private var pickerThreadID: String?
    private var pendingMessageRetries: [String: () -> Void] = [:]
    private var retryingMessageIDs = Set<String>()
    private weak var containingNavigationController: UINavigationController?
    private var previousNavigationBarHidden: Bool?
    private var keyboardFrameObserver: NSObjectProtocol?
    private var lastObservedKeyboardOverlap: CGFloat = 0
    private var keyboardExpansionWorkItem: DispatchWorkItem?

    @objc public var conversationThreadID: String {
        chatThread?.id.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    @objc(configureWithChatThread:)
    public func configure(with thread: ChatThreadModel) {
        configure(with: thread, petAdContext: nil, accessoryContext: nil)
    }

    @objc(configureWithChatThread:petAdContext:)
    public func configure(with thread: ChatThreadModel, petAdContext: PetAd?) {
        configure(with: thread, petAdContext: petAdContext, accessoryContext: nil)
    }

    @objc(configureWithChatThread:accessoryContext:)
    public func configure(with thread: ChatThreadModel, accessoryContext: PetAccessory?) {
        configure(with: thread, petAdContext: nil, accessoryContext: accessoryContext)
    }

    /// A product inquiry is an unsent composer draft, never a send request.
    @objc(configureWithChatThread:accessoryContext:inquiryDraft:)
    public func configure(with thread: ChatThreadModel, accessoryContext: PetAccessory, inquiryDraft: String) {
        guard !ChatThreadModel.isSupportThread(thread) else {
            configure(with: thread, supportInquiryDraft: inquiryDraft)
            return
        }
        configure(with: thread, petAdContext: nil, accessoryContext: accessoryContext, productInquiryDraft: inquiryDraft)
    }

    @objc(configureWithChatThread:supportInquiryDraft:)
    public func configure(with thread: ChatThreadModel, supportInquiryDraft: String?) {
        configure(
            with: thread,
            petAdContext: nil,
            accessoryContext: nil,
            supportInquiryDraft: supportInquiryDraft
        )
    }

    public func configure(
        with thread: ChatThreadModel,
        petAdContext: PetAd?,
        accessoryContext: PetAccessory?,
        supportInquiryDraft: String? = nil,
        productInquiryDraft: String? = nil
    ) {
        onMain { [weak self] in
            guard let self = self else { return }
            self.stopConversationActivityObservation()
            if let report = self.activeReport, !report.matches(thread) {
                report.invalidate()
                self.activeReport = nil
            }
            let accountID = Auth.auth().currentUser?.uid
            let identityChanged = self.chatThread?.id != thread.id || self.configuredThreadUID != accountID
            if identityChanged {
                if self.chatThread != nil {
                    self.stopMessageObservation()
                    self.screenState.resetMessageDrafts()
                    self.messagePageLimit = 50
                }
                self.pendingMessageRetries.removeAll()
                self.retryingMessageIDs.removeAll()
            }
            self.chatThread = thread
            self.configuredThreadUID = accountID
            self.launchPetAdContext = petAdContext
            self.launchAccessoryContext = accessoryContext
            let isSupport = ChatThreadModel.isSupportThread(thread)
            self.outgoingSupport = OutgoingSupportContext(
                topic: isSupport ? thread.launchSupportTopic : nil,
                continuesTopic: isSupport && !thread.startsSupportInquiry &&
                    thread.launchSupportTopic == nil && thread.launchAttachedOrderID == nil &&
                    supportInquiryDraft == nil && petAdContext == nil && accessoryContext == nil
            )
            self.screenState.configure(
                thread: thread,
                isModal: false,
                petAdContext: petAdContext,
                accessoryContext: accessoryContext
            )
            if !isSupport { self.restorePrivateReportState(for: thread) }
            if isSupport,
               let attachedOrderID = thread.launchAttachedOrderID?.trimmingCharacters(in: .whitespacesAndNewlines),
               !attachedOrderID.isEmpty {
                var previewMap = thread.launchAttachedOrderPreview ?? [:]
                previewMap["orderId"] = attachedOrderID
                self.screenState.pendingAttachedOrderCard = PPMessagingOrderCard(dictionary: previewMap)
            } else if !isSupport {
                self.screenState.pendingAttachedOrderCard = nil
            }

            if !isSupport, let accessoryContext, !accessoryContext.accessoryID.isEmpty,
               let draft = productInquiryDraft?.trimmingCharacters(in: .whitespacesAndNewlines),
               !draft.isEmpty, draft.utf16.count <= 4000 {
                let composer = self.screenState.composerState
                if composer.message.isEmpty, !composer.hasReply, !composer.thinking,
                   self.screenState.composerReplyMessageID == nil {
                    composer.message = draft
                }
            }
            if let supportInquiryDraft {
                self.prepareSupportOrderInquiry(
                    supportInquiryDraft,
                    thread: thread
                )
            }

            // Support keeps its canonical routing context. An ad or product belongs to this
            // presentation and the editable inquiry, not the shared support model.
            if let petAd = petAdContext, !petAd.adID.isEmpty {
                if ChatThreadModel.isSupportThread(thread) {
                    self.prepareSupportPetAdInquiry(for: petAd, threadID: thread.id)
                } else {
                    let snapshot = PPMessagingScreenState.presentationSnapshot(for: petAd)
                    thread.contextType = "pet_ad"
                    thread.contextId = petAd.adID
                    thread.contextSnapshot = (snapshot as? [String: Any]) ?? [:]

                    let payload: [String: Any] = [
                        "contextType": "pet_ad",
                        "contextId": petAd.adID,
                        "contextSnapshot": snapshot
                    ]
                    PPMessagingContextCache.set(payload, for: thread.id)
                }
            } else if let accessory = accessoryContext, !accessory.accessoryID.isEmpty {
                let snapshot = PPMessagingScreenState.presentationSnapshot(for: accessory)
                thread.contextType = "accessory"
                thread.contextId = accessory.accessoryID
                thread.contextSnapshot = (snapshot as? [String: Any]) ?? [:]

                let payload: [String: Any] = [
                    "contextType": "accessory",
                    "contextId": accessory.accessoryID,
                    "contextSnapshot": snapshot
                ]
                PPMessagingContextCache.set(payload, for: thread.id)
            } else {
                // If reopened without context, rehydrate ad or product context dynamically
                self.rehydrateAdContextIfNeeded(for: thread)
            }

            if self.viewIfLoaded?.window != nil {
                if identityChanged { self.startMessageObservationIfNeeded() }
                self.startConversationActivityObservationIfNeeded()
            }
        }
    }

    private func rehydrateAdContextIfNeeded(for thread: ChatThreadModel) {
        // Support contextId identifies the customer, never a pet_ads or product document.
        // General support opens must not inherit an earlier ad inquiry.
        guard !ChatThreadModel.isSupportThread(thread), !screenState.isAdoptionReview else { return }

        let currentType = screenState.contextType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let currentID = screenState.contextID.trimmingCharacters(in: .whitespacesAndNewlines)

        let isAccessoryType = ["accessory", "product", "pet_accessory", "item"].contains(currentType)
            || ["accessory", "product", "pet_accessory", "item"].contains(thread.contextType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())

        if isAccessoryType {
            var targetAccessoryID = ""
            if ["accessory", "product", "pet_accessory", "item"].contains(currentType), !currentID.isEmpty, currentID != thread.id {
                targetAccessoryID = currentID
            } else if !thread.contextId.isEmpty, thread.contextId != thread.id {
                targetAccessoryID = thread.contextId
            } else if let cached = PPMessagingContextCache.dictionary(for: thread.id),
                      let cachedID = cached["contextId"] as? String,
                      !cachedID.isEmpty, cachedID != thread.id {
                targetAccessoryID = cachedID
                if let cachedType = cached["contextType"] as? String, !cachedType.isEmpty {
                    screenState.contextType = cachedType
                }
                if let cachedSnap = cached["contextSnapshot"] as? NSDictionary, cachedSnap.count > 0 {
                    screenState.contextSnapshot = cachedSnap
                }
            }

            guard !targetAccessoryID.isEmpty else { return }

            PPAccessoryViewerLegacyBridge.fetchAccessory(accessoryID: targetAccessoryID) { [weak self] accessory, _ in
                guard let self = self, let accessory = accessory else { return }

                self.onMain {
                    guard self.chatThread === thread, !self.screenState.isAdoptionReview else { return }
                    self.launchAccessoryContext = accessory
                    let presentation = PPMessagingScreenState.presentationSnapshot(for: accessory)
                    self.screenState.contextType = "accessory"
                    self.screenState.contextID = accessory.accessoryID
                    self.screenState.contextSnapshot = presentation

                    thread.contextType = "accessory"
                    thread.contextId = accessory.accessoryID
                    thread.contextSnapshot = (presentation as? [String: Any]) ?? [:]
                    PPMessagingContextCache.set([
                        "contextType": "accessory",
                        "contextId": accessory.accessoryID,
                        "contextSnapshot": presentation
                    ], for: thread.id)
                }
            }
            return
        }

        var targetAdID = ""
        if ["pet_ad", "pet_listing", "listing"].contains(currentType), !currentID.isEmpty, currentID != thread.id {
            targetAdID = currentID
        } else if !thread.contextId.isEmpty, thread.contextId != thread.id {
            targetAdID = thread.contextId
        } else if let cached = PPMessagingContextCache.dictionary(for: thread.id),
                  let cachedID = cached["contextId"] as? String,
                  !cachedID.isEmpty, cachedID != thread.id {
            targetAdID = cachedID
            if let cachedType = cached["contextType"] as? String, !cachedType.isEmpty {
                screenState.contextType = cachedType
            }
            if let cachedSnap = cached["contextSnapshot"] as? NSDictionary, cachedSnap.count > 0 {
                screenState.contextSnapshot = cachedSnap
            }
        }

        guard !targetAdID.isEmpty else { return }

        // Fetch fresh PetAd document from Firestore pet_ads
        Firestore.firestore().collection("pet_ads").document(targetAdID).getDocument { [weak self] snapshot, error in
            guard let self = self,
                  let snapshot = snapshot,
                  snapshot.exists,
                  let data = snapshot.data() else {
                return
            }

            let ad = PetAd(dictionary: data, documentID: snapshot.documentID)

            self.onMain {
                guard self.chatThread === thread, !self.screenState.isAdoptionReview else { return }
                self.launchPetAdContext = ad
                let presentation = PPMessagingScreenState.presentationSnapshot(for: ad)
                self.screenState.contextType = "pet_ad"
                self.screenState.contextID = ad.adID
                self.screenState.contextSnapshot = presentation

                thread.contextType = "pet_ad"
                thread.contextId = ad.adID
                thread.contextSnapshot = (presentation as? [String: Any]) ?? [:]
                PPMessagingContextCache.set([
                    "contextType": "pet_ad",
                    "contextId": ad.adID,
                    "contextSnapshot": presentation
                ], for: thread.id)
            }
        }
    }

    private func prepareSupportOrderInquiry(
        _ rawDraft: String,
        thread: ChatThreadModel
    ) {
        guard ChatThreadModel.isSupportThread(thread), !thread.id.isEmpty else {
            return
        }

        let draft = rawDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !draft.isEmpty, draft.utf16.count <= 4000 else { return }

        let inquiryKey = "\(thread.id)/order/\(draft.hashValue)"
        guard preparedSupportInquiryKey != inquiryKey else { return }
        preparedSupportInquiryKey = inquiryKey

        let composer = screenState.composerState
        guard composer.message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !composer.hasReply,
              !composer.thinking,
              screenState.composerReplyMessageID == nil else {
            return
        }

        // General, order and product drafts stay editable until Send. The support
        // thread keeps its canonical customer identity and support context.
        composer.message = draft
    }

    private func prepareSupportPetAdInquiry(for ad: PetAd, threadID: String) {
        let adID = ad.adID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !adID.isEmpty else { return }
        let inquiryKey = "\(threadID)/\(adID)"
        guard preparedSupportInquiryKey != inquiryKey else { return }
        preparedSupportInquiryKey = inquiryKey

        let composer = screenState.composerState
        guard composer.message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !composer.hasReply,
              !composer.thinking,
              screenState.composerReplyMessageID == nil,
              var components = URLComponents(string: "https://pure-pets.net/share") else {
            return
        }
        components.queryItems = [
            URLQueryItem(name: "type", value: "pet_ad"),
            URLQueryItem(name: "id", value: adID)
        ]
        guard let url = components.url else { return }

        let snapshot = PPMessagingScreenState.presentationSnapshot(for: ad)
        let title = String((snapshot["title"] as? String ?? "").prefix(240))
        let detail = String((snapshot["detail"] as? String ?? "").prefix(360))
        let inquiry = [
            ppLocalized("pet_ad_support_inquiry_intro"),
            [title, detail].filter { !$0.isEmpty }.joined(separator: "\n"),
            url.absoluteString
        ].joined(separator: "\n\n")
        guard inquiry.utf16.count <= 4000 else { return }

        // The user can edit or discard this. Sending uses the existing support
        // command, so the team receives the ad details in the conversation.
        composer.message = inquiry
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear

        let relay = PPMessagingActionRelay()
        relay.delegate = delegate
        relay.onSendText = { [weak self] text in
            self?.sendTextThroughExistingPipeline(text)
        }
        relay.onSendPendingOrderCard = { [weak self] in
            self?.sendPendingAttachedOrderCard()
        }
        relay.onRemovePendingOrderCard = { [weak self] in
            self?.screenState.pendingAttachedOrderCard = nil
        }
        relay.onOpenOrder = { [weak self] orderID in
            self?.presentOrderDetails(orderID: orderID)
        }
        relay.onEdit = { [weak self] original, text, completion in
            guard let self, let thread = self.chatThread, !thread.id.isEmpty,
                  !self.screenState.isConversationBlocked,
                  !self.screenState.unsendingMessageIDs.contains(original.id),
                  let live = self.screenState.message(withID: original.id),
                  live.isEditEligible(at: Date()), live.senderID == original.senderID,
                  live.senderID == UserManager.shared().currentUser?.id,
                  let revision = live.editRevision, revision == original.editRevision,
                  live.text == original.text, text.utf16.count <= 4000,
                  live.kind == "image" || !text.isEmpty else {
                completion(false)
                return
            }
            let threadID = thread.id
            ChManager.shared().editMessage(
                id: live.id, threadID: threadID, text: text, expectedRevision: revision
            ) { [weak self] error in
                guard let self, self.chatThread?.id == threadID else {
                    completion(false)
                    return
                }
                // The listener owns the body, quote and Edited mark. A lost
                // response after a confirmed write must not overwrite them.
                let current = self.screenState.message(withID: live.id)
                let alreadyConfirmed = current?.editRevision == revision + 1 && current?.text == text
                completion(error == nil || alreadyConfirmed)
            }
        }
        relay.onSendPhoto = { [weak self] image, caption in
            self?.sendImageThroughExistingPipeline(image, caption: caption) ?? false
        }
        relay.onSendAudio = { [weak self] url, duration in
            self?.sendAudioThroughExistingPipeline(url: url, duration: duration)
        }
        relay.onCameraTap = { [weak self] in
            self?.presentImagePicker()
        }
        relay.onVideoTap = { [weak self] in
            self?.presentVideoPicker()
        }
        relay.onStickerSelected = { [weak self] sticker, messageID, completion in
            guard let self else {
                completion(.failure(PPMessagingStickerSendError.hostUnavailable))
                return
            }
            self.sendStickerThroughExistingPipeline(
                sticker,
                messageID: messageID,
                completion: completion
            )
        }
        relay.onContextRequested = { [weak self] contextID in
            self?.presentConversationContext(contextID: contextID)
        }
        relay.onActionRequested = { [weak self] action, messageID in
            self?.handleMessageAction(action, messageID: messageID)
        }
        actionRelay = relay

        let screen = MessagingScreenVC(state: screenState, relay: relay)
        let host = UIHostingController(rootView: screen)
        host.view.backgroundColor = .clear
        host.view.translatesAutoresizingMaskIntoConstraints = false

        addChild(host)
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        host.didMove(toParent: self)
        hostingController = host
    }

    private func presentConversationContext(contextID: String?) {
        guard let contextID, !contextID.isEmpty else {
            return
        }

        if screenState.isAdoptionReview {
            guard contextID == screenState.adoptionApplicationID,
                  let user = Auth.auth().currentUser, !user.isAnonymous,
                  user.uid == configuredThreadUID,
                  viewIfLoaded?.window != nil, presentedViewController == nil else { return }
            // Use the same ID-only destination as Community notifications. The
            // review loads its private record through the authorized callable.
            let review = PPCommunityViewController()
            review.initialRoute = "community/adoption/application"
            review.initialApplicationID = contextID
            view.endEditing(true)
            if let navigationController {
                guard navigationController.topViewController === self,
                      navigationController.transitionCoordinator == nil else { return }
                navigationController.pushViewController(review, animated: true)
            } else {
                let navigation = PPNavigationController(rootViewController: review)
                navigation.modalPresentationStyle = .fullScreen
                present(navigation, animated: true)
            }
            return
        }

        let contextType = screenState.contextType
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let isEntityContext = ["listing", "pet_listing", "pet_ad", "order", "accessory", "product", "pet_accessory", "item"]
            .contains(contextType)

        if isEntityContext {
            if ["pet_ad", "pet_listing", "listing"].contains(contextType) {
                if let petAd = launchPetAdContext, petAd.adID == contextID {
                    PPPetAdViewerLegacyBridge.openPetAd(petAd, from: self)
                    return
                }

                // If launchPetAdContext is not ready yet, fetch from Firestore pet_ads and open
                Firestore.firestore().collection("pet_ads").document(contextID).getDocument { [weak self] snapshot, _ in
                    guard let self = self else { return }
                    if let snapshot = snapshot, snapshot.exists, let data = snapshot.data() {
                        let ad = PetAd(dictionary: data, documentID: snapshot.documentID)
                        self.launchPetAdContext = ad
                        PPPetAdViewerLegacyBridge.openPetAd(ad, from: self)
                    } else if let delegate = self.delegate {
                        delegate.messagingHostDidRequestAction(
                            PPMessagingAction.context.rawValue,
                            messageID: contextID
                        )
                    } else {
                        self.presentConversationContextDetails(contextID: contextID)
                    }
                }
                return
            }

            if ["accessory", "product", "pet_accessory", "item"].contains(contextType) {
                if let accessory = launchAccessoryContext, accessory.accessoryID == contextID {
                    PPAccessoryViewerLegacyBridge.openAccessory(accessory, from: self)
                    return
                }

                PPAccessoryViewerLegacyBridge.fetchAccessory(accessoryID: contextID) { [weak self] accessory, _ in
                    guard let self = self else { return }
                    if let accessory = accessory {
                        self.launchAccessoryContext = accessory
                        PPAccessoryViewerLegacyBridge.openAccessory(accessory, from: self)
                    } else if let delegate = self.delegate {
                        delegate.messagingHostDidRequestAction(
                            PPMessagingAction.context.rawValue,
                            messageID: contextID
                        )
                    } else {
                        self.presentConversationContextDetails(contextID: contextID)
                    }
                }
                return
            }

            if let delegate {
                delegate.messagingHostDidRequestAction(
                    PPMessagingAction.context.rawValue,
                    messageID: contextID
                )
            } else {
                presentConversationContextDetails(contextID: contextID)
            }
            return
        }

        guard screenState.isSupportThread else {
            if let delegate {
                delegate.messagingHostDidRequestAction(
                    PPMessagingAction.context.rawValue,
                    messageID: contextID
                )
            } else {
                presentConversationContextDetails(contextID: contextID)
            }
            return
        }

        guard let thread = chatThread,
              contextID == thread.id,
              viewIfLoaded?.window != nil else { return }

        PPAlertHelper.showInfo(
            in: self,
            title: ppLocalized("chat_header_support"),
            subtitle: PPMessagingSupportContextFormatter.detailsMessage(
                status: thread.supportStatus
            )
        )
    }

    private func presentConversationContextDetails(contextID _: String) {
        guard viewIfLoaded?.window != nil else { return }

        let snapshot = screenState.contextSnapshot
        let title = [
            snapshot["title"] as? String,
            snapshot["displayTitle"] as? String,
            snapshot["orderNumber"] as? String
        ]
        .compactMap { value in
            let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return trimmed.isEmpty ? nil : trimmed
        }
        .first ?? ppLocalized("details")

        let detail = [
            snapshot["detail"] as? String,
            snapshot["subtitle"] as? String,
            snapshot["statusText"] as? String
        ]
        .compactMap { value in
            let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return trimmed.isEmpty ? nil : trimmed
        }
        .joined(separator: " · ")

        PPAlertHelper.showInfo(
            in: self,
            title: title,
            subtitle: detail.isEmpty ? nil : detail
        )
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        containingNavigationController = navigationController
        if previousNavigationBarHidden == nil {
            previousNavigationBarHidden = navigationController?.isNavigationBarHidden
        }
        navigationController?.setNavigationBarHidden(true, animated: animated)
        updateNavigationPresentationStyle()
        beginMessagingKeyboardToolbarSuppression()
        beginKeyboardFrameObservation()
        actionRelay?.delegate = delegate
        if let root = hostingController?.rootView {
            root.relay.delegate = delegate
        }
        startMessageObservationIfNeeded()
        startConversationActivityObservationIfNeeded()
    }

    public override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        endMessagingKeyboardToolbarSuppression()
        endKeyboardFrameObservation()

        let isLeavingScreen =
            isMovingFromParent ||
            isBeingDismissed ||
            navigationController?.isBeingDismissed == true
        if isLeavingScreen {
            if let previousNavigationBarHidden {
                containingNavigationController?.setNavigationBarHidden(
                    previousNavigationBarHidden,
                    animated: animated
                )
            }
            stopMessageObservation()
            stopConversationActivityObservation()
        }
    }

    public override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        let notify = didOpenConversation
        didOpenConversation = nil
        notify?()
        updateBottomNavigationClearance()
    }

    public override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        updateBottomNavigationClearance()
    }

    deinit {
        endMessagingKeyboardToolbarSuppression()
        endKeyboardFrameObservation()
        stopMessageObservation()
        stopConversationActivityObservation()
    }

    private func updateBottomNavigationClearance() {
        screenState.bottomNavigationClearance = 0
    }

    private func updateNavigationPresentationStyle() {
        guard let navigationController else {
            screenState.isModal = presentingViewController != nil
            return
        }
        screenState.isModal =
            navigationController.viewControllers.first === self &&
            navigationController.presentingViewController != nil
    }

    private func beginKeyboardFrameObservation() {
        guard keyboardFrameObserver == nil else { return }
        keyboardFrameObserver = NotificationCenter.default.addObserver(
            forName: UIResponder.keyboardWillChangeFrameNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            self?.handleKeyboardFrameChange(notification)
        }
    }

    private func endKeyboardFrameObservation() {
        if let keyboardFrameObserver {
            NotificationCenter.default.removeObserver(keyboardFrameObserver)
            self.keyboardFrameObserver = nil
        }
        keyboardExpansionWorkItem?.cancel()
        keyboardExpansionWorkItem = nil
        lastObservedKeyboardOverlap = 0
        screenState.setKeyboardPresented(false)
    }

    private func handleKeyboardFrameChange(_ notification: Notification) {
        guard let window = viewIfLoaded?.window,
              let endFrame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey]
                as? CGRect else { return }

        let keyboardFrameInWindow = window.convert(endFrame, from: nil)
        let hostFrameInWindow = view.convert(view.bounds, to: window)
        let overlap = max(
            0,
            hostFrameInWindow.intersection(keyboardFrameInWindow).height
        )

        let previousOverlap = lastObservedKeyboardOverlap
        lastObservedKeyboardOverlap = overlap
        screenState.setKeyboardPresented(overlap > 1)

        if overlap <= 1 {
            keyboardExpansionWorkItem?.cancel()
            keyboardExpansionWorkItem = nil
            return
        }

        guard previousOverlap <= 1 || overlap > previousOverlap + 1 else {
            return
        }

        // Coalesce the keyboard's interactive frame stream. Height decreases
        // never publish, while a cancelled dismissal or a taller input mode
        // produces one correction only after its frames settle.
        keyboardExpansionWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            self?.screenState.noteKeyboardExpansion()
            self?.keyboardExpansionWorkItem = nil
        }
        keyboardExpansionWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08, execute: workItem)
    }

    private func beginMessagingKeyboardToolbarSuppression() {
        guard !isSuppressingMessagingToolbar else { return }

        let manager = IQKeyboardManager.shared
        if Self.messagingToolbarSuppressionCount == 0 {
            Self.previousMessagingKeyboardManagerEnabled = manager().isEnabled
            Self.previousMessagingToolbarEnabled = manager().isEnableAutoToolbar
        }
        Self.messagingToolbarSuppressionCount += 1
        isSuppressingMessagingToolbar = true
        manager().isEnabled = false
        manager().isEnableAutoToolbar = false
        manager().reloadInputViews()
    }

    private func endMessagingKeyboardToolbarSuppression() {
        guard isSuppressingMessagingToolbar else { return }

        let manager = IQKeyboardManager.shared
        Self.messagingToolbarSuppressionCount = max(
            0,
            Self.messagingToolbarSuppressionCount - 1
        )
        isSuppressingMessagingToolbar = false

        guard Self.messagingToolbarSuppressionCount == 0 else { return }
        if let previousValue = Self.previousMessagingKeyboardManagerEnabled {
            manager().isEnabled = previousValue
        }
        if let previousValue = Self.previousMessagingToolbarEnabled {
            manager().isEnableAutoToolbar = previousValue
        }
        Self.previousMessagingKeyboardManagerEnabled = nil
        Self.previousMessagingToolbarEnabled = nil
        manager().reloadInputViews()
    }

    private func startMessageObservationIfNeeded() {
        guard let thread = chatThread, !thread.id.isEmpty else {
            screenState.setConnectionInterrupted(true)
            return
        }

        guard let accountID = configuredThreadUID, Auth.auth().currentUser?.uid == accountID else {
            screenState.setConnectionInterrupted(true)
            return
        }
        let threadID = thread.id
        messageObservationGeneration &+= 1
        let generation = messageObservationGeneration
        var isFirstSnapshot = true
        let limit = max(1, messagePageLimit)
        ChManager.shared().activeThreadID = threadID

        ChManager.shared().startObservingMessages(
            inThreadID: threadID,
            limit: limit
        ) { [weak self] messages, initialLoadCompleted, canLoadOlder, error in
            guard let self, generation == self.messageObservationGeneration,
                  self.chatThread?.id == threadID, Auth.auth().currentUser?.uid == accountID else {
                return
            }

            if let error {
                NSLog(
                    "[ChatMessages] Failed to load thread %@: %@",
                    threadID,
                    error.localizedDescription
                )
                self.screenState.setConnectionInterrupted(true)
                self.screenState.isLoadingOlder = false
                return
            }

            let currentUserID = UserManager.shared().currentUser?.id ?? accountID
            var paths = Set<String>()
            let payloads = messages.map { message -> [String: Any] in
                var payload = self.messagePayload(from: message, currentUserID: currentUserID)
                if let path = Self.unresolvedStickerPath(message) {
                    paths.insert(path)
                    // A missing URL uses the sticker cell's native fallback.
                    payload["fileURL"] = self.stickerURLs[path] ?? ""
                    payload["stickerStoragePath"] = path
                }
                return payload
            }
            self.screenState.apply(
                payloads: payloads,
                currentUserID: currentUserID,
                initialLoadCompleted: initialLoadCompleted,
                canLoadOlder: canLoadOlder,
                animated: initialLoadCompleted
            )
            if initialLoadCompleted {
                self.didLoadFirstPage?()
                self.didLoadFirstPage = nil
            }
            self.reconcileConfirmedOutgoingMessageRetries(in: payloads, currentUserID: currentUserID)

            // A first acknowledgement also repairs an out-of-date inbox badge.
            // Later outgoing echoes and read receipts don't need another command.
            if isFirstSnapshot || messages.contains(where: {
                $0.receiverID == accountID && $0.status != .read
            }) {
                let participantID = self.screenState.participantID.trimmingCharacters(in: .whitespacesAndNewlines)
                ChManager.shared().markMessagesAsRead(inThread: threadID, fromUser: participantID)
            }
            isFirstSnapshot = false
            self.resolveStickerDownloadURLs(paths: paths, threadID: threadID, accountID: accountID)
        }
    }

    private static func unresolvedStickerPath(_ message: ChatMessageModel) -> String? {
        guard message.isStickerMessage, !message.isDeleted,
              let path = message.stickerStoragePath?.trimmingCharacters(in: .whitespacesAndNewlines),
              !path.isEmpty else { return nil }
        if let rawURL = message.fileURL?.trimmingCharacters(in: .whitespacesAndNewlines),
           let url = URL(string: rawURL), let scheme = url.scheme?.lowercased(),
           (scheme == "https" || scheme == "http"), url.host != nil {
            return nil
        }
        return path
    }

    private func resolveStickerDownloadURLs(paths: Set<String>, threadID: String, accountID: String) {
        stickerURLs = stickerURLs.filter { paths.contains($0.key) }
        let scope = stickerScope
        for path in paths where stickerURLs[path] == nil {
            guard resolvingStickerPaths.insert(path).inserted else { continue }
            let storage = Storage.storage()
            let reference = path.hasPrefix("gs://")
                ? storage.reference(forURL: path)
                : storage.reference(withPath: path)
            reference.downloadURL { [weak self] url, _ in
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.stickerScope == scope, self.chatThread?.id == threadID,
                          self.configuredThreadUID == accountID,
                          Auth.auth().currentUser?.uid == accountID,
                          self.resolvingStickerPaths.remove(path) != nil,
                          let url else { return }
                    self.stickerURLs[path] = url.absoluteString
                    guard !self.stickerUpdateScheduled else { return }
                    self.stickerUpdateScheduled = true
                    DispatchQueue.main.async { [weak self] in
                        guard let self, self.stickerScope == scope, self.chatThread?.id == threadID,
                              self.configuredThreadUID == accountID,
                              Auth.auth().currentUser?.uid == accountID else { return }
                        self.stickerUpdateScheduled = false
                        self.screenState.applyStickerURLs(self.stickerURLs)
                    }
                }
            }
        }
    }

    private func stopMessageObservation() {
        guard let threadID = chatThread?.id, !threadID.isEmpty else {
            return
        }
        messageObservationGeneration &+= 1
        stickerScope = UUID()
        resolvingStickerPaths.removeAll()
        stickerURLs.removeAll()
        stickerUpdateScheduled = false
        ChManager.shared().stopObservingMessages(inThreadID: threadID)
        if ChManager.shared().activeThreadID == threadID {
            ChManager.shared().activeThreadID = nil
        }
    }

    private func startConversationActivityObservationIfNeeded() {
        let participantID = screenState.participantID
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let threadID = chatThread?.id
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !threadID.isEmpty else {
            stopConversationActivityObservation()
            return
        }

        startSupportThreadObservationIfNeeded(threadID: threadID)

        guard !participantID.isEmpty else {
            stopParticipantPresenceAndTypingObservation()
            return
        }

        guard participantID != observedPresenceUserID
                || participantID != observedTypingUserID
                || threadID != observedTypingThreadID else {
            refreshConversationPresence(participantID: participantID)
            return
        }

        stopParticipantPresenceAndTypingObservation()
        conversationActivityGeneration &+= 1
        let generation = conversationActivityGeneration
        observedPresenceUserID = participantID
        observedTypingUserID = participantID
        observedTypingThreadID = threadID

        let presenceManager = ChatPresenceManager.shared()
        presenceObserverToken = presenceManager.addPresenceObserver {
            [weak self] updatedUserID in
            guard updatedUserID == participantID else { return }
            self?.onMain { [weak self] in
                guard let self,
                      generation == self.conversationActivityGeneration,
                      self.observedPresenceUserID == participantID else { return }
                self.refreshConversationPresence(participantID: participantID)
            }
        }
        presenceManager.startObservingUsers([participantID])
        refreshConversationPresence(participantID: participantID)

        ChManager.shared().startListeningForOtherUserTyping(
            inThread: threadID,
            otherUser: participantID
        ) { [weak self] isTyping in
            self?.onMain { [weak self] in
                guard let self,
                      generation == self.conversationActivityGeneration,
                      self.observedTypingThreadID == threadID,
                      self.observedTypingUserID == participantID else { return }
                self.screenState.isTyping = isTyping
            }
        }
    }

    private func refreshConversationPresence(participantID: String) {
        let manager = ChatPresenceManager.shared()
        screenState.isOnline = manager.isUserOnline(participantID)
        screenState.lastActiveAt = manager.lastSeen(forUser: participantID)
    }

    private func startSupportThreadObservationIfNeeded(threadID: String) {
        guard let thread = chatThread,
              ChatThreadModel.isSupportThread(thread),
              !threadID.isEmpty else {
            stopSupportThreadObservation()
            return
        }
        guard observedSupportThreadID != threadID else { return }
        stopSupportThreadObservation()
        observedSupportThreadID = threadID

        supportThreadListener = Firestore.firestore()
            .collection("Chats")
            .document(threadID)
            .addSnapshotListener { [weak self] snapshot, _ in
                guard let self, let data = snapshot?.data() else { return }
                let supportStatus = (data["supportStatus"] as? String)
                    ?? (data["status"] as? String)
                    ?? ""
                let assignedTo = (data["assignedTo"] as? String) ?? ""
                let assignedAgentName = (data["assignedAgentName"] as? String) ?? ""
                self.onMain { [weak self] in
                    guard let self, self.observedSupportThreadID == threadID else { return }
                    self.chatThread?.supportStatus = supportStatus
                    self.chatThread?.assignedTo = assignedTo
                    self.chatThread?.assignedAgentName = assignedAgentName
                    self.screenState.supportStatus = supportStatus
                    self.screenState.assignedAgentName = assignedAgentName
                }
            }
    }

    private func stopSupportThreadObservation() {
        supportThreadListener?.remove()
        supportThreadListener = nil
        observedSupportThreadID = ""
    }

    private func stopParticipantPresenceAndTypingObservation() {
        conversationActivityGeneration &+= 1

        if let presenceObserverToken {
            ChatPresenceManager.shared().removePresenceObserver(
                presenceObserverToken
            )
            self.presenceObserverToken = nil
        }

        if !observedTypingThreadID.isEmpty,
           !observedTypingUserID.isEmpty {
            ChManager.shared().stopListeningForOtherUserTyping(
                inThread: observedTypingThreadID,
                otherUser: observedTypingUserID
            )
        }

        observedPresenceUserID = ""
        observedTypingThreadID = ""
        observedTypingUserID = ""
        screenState.isTyping = false
    }

    private func stopConversationActivityObservation() {
        stopParticipantPresenceAndTypingObservation()
        stopSupportThreadObservation()
    }

    private func loadOlderMessages() {
        guard !screenState.isLoadingOlder, screenState.canLoadOlder else {
            return
        }
        screenState.isLoadingOlder = true
        messagePageLimit += 50
        startMessageObservationIfNeeded()
    }

    private func handleMessageAction(
        _ action: PPMessagingAction,
        messageID: String? = nil
    ) {
        switch action {
        case .loadOlder:
            loadOlderMessages()
        case .retryConnection:
            screenState.setConnectionInterrupted(false)
            startMessageObservationIfNeeded()
        case .close:
            closeMessagingHost()
        case .more:
            presentConversationActions()
        case .profile:
            presentParticipantStories()
        case .report:
            presentReportConfirmation()
        case .context:
            presentConversationContext(contextID: messageID)
        case .reply:
            beginReply(messageID: messageID)
        case .copy:
            PPHUD.showSuccess(ppLocalized("chat_copied"))
        case .unsend:
            confirmUnsend(messageID: messageID)
        case .retryMessage:
            retryFailedMessage(messageID: messageID)
        case .replyUnavailable:
            PPHUD.showInfo(ppLocalized("chat_reply_unavailable"))
        case .composerCancelledReply:
            screenState.clearReplyComposer()
        default:
            break
        }
    }

    private func beginReply(messageID: String?) {
        guard let messageID,
              !screenState.isConversationBlocked,
              let message = screenState.message(withID: messageID), message.canReply,
              !screenState.unsendingMessageIDs.contains(messageID) else {
            PPHUD.showInfo(ppLocalized("chat_reply_unavailable"))
            return
        }

        screenState.beginReply(to: message)
        UISelectionFeedbackGenerator().selectionChanged()
    }

    private func confirmUnsend(messageID: String?) {
        guard let messageID,
              let message = screenState.message(withID: messageID),
              message.isUnsendEligible(at: Date()),
              let thread = chatThread,
              !thread.id.isEmpty,
              !screenState.unsendingMessageIDs.contains(messageID),
              viewIfLoaded?.window != nil else {
            PPHUD.showInfo(ppLocalized("chat_unsend_failed"))
            return
        }

        PPAlertHelper.showConfirmation(
            in: self,
            title: ppLocalized(message.kind == "image" && !message.text.isEmpty
                ? "chat_unsend_photo_caption" : "chat_unsend_title"),
            subtitle: ppLocalized("chat_unsend_confirmation"),
            confirmButton: ppLocalized("chat_unsend"),
            cancelButton: ppLocalized("chat.cancel"),
            icon: UIImage(systemName: "arrow.uturn.backward"),
            confirmBlock: { [weak self] _, didConfirm in
                guard didConfirm else { return }
                self?.unsendMessage(
                    messageID: messageID,
                    threadID: thread.id
                )
            },
            cancelBlock: nil
        )
    }

    private func unsendMessage(messageID: String, threadID: String) {
        guard chatThread?.id == threadID,
              !screenState.unsendingMessageIDs.contains(messageID),
              let current = screenState.message(withID: messageID),
              current.isUnsendEligible(at: Date()) else {
            PPHUD.showInfo(ppLocalized("chat_unsend_window_expired_message"))
            return
        }
        screenState.unsendingMessageIDs.insert(messageID)

        ChManager.shared().unsendMessage(
            withID: messageID,
            threadID: threadID
        ) { [weak self] error in
            self?.onMain {
                guard let self, self.chatThread?.id == threadID else { return }
                self.screenState.unsendingMessageIDs.remove(messageID)

                if error != nil, self.screenState.message(withID: messageID)?.isDeleted != true {
                    PPHUD.showError(self.ppLocalized("chat_unsend_failed"))
                    return
                }

                self.pendingMessageRetries.removeValue(forKey: messageID)
                self.screenState.markMessageUnsent(messageID: messageID)
                PPHUD.showSuccess(self.ppLocalized("chat_unsend_success"))
            }
        }
    }

    private func closeMessagingHost() {
        if let navigationController {
            if navigationController.viewControllers.first === self,
               navigationController.presentingViewController != nil {
                navigationController.dismiss(animated: true)
            } else if navigationController.topViewController === self {
                navigationController.popViewController(animated: true)
            } else {
                dismiss(animated: true)
            }
            return
        }
        dismiss(animated: true)
    }

    private func presentConversationActions() {
        guard let thread = chatThread,
              viewIfLoaded?.window != nil else { return }

        let rootView = PPMessagingConversationActionsSheet(
            title: ppLocalized("chat.actions.title"),
            conversationName: screenState.conversationName,
            isPinned: thread.isPinned != 0,
            isMuted: thread.isMuted,
            isBinned: thread.isBinned,
            isReported: thread.isReportedByMe,
            isBlockedByMe: thread.isBlockedByMe,
            isConversationBlocked: thread.isConversationBlocked,
            onPin: delegate == nil ? nil : { [weak self] in
                self?.delegate?.messagingHostDidRequestAction(
                    PPMessagingAction.pin.rawValue,
                    messageID: nil
                )
            },
            onMute: { [weak self] in
                self?.toggleMuteThread()
            },
            onBackground: delegate == nil ? nil : { [weak self] in
                self?.delegate?.messagingHostDidRequestAction(
                    PPMessagingAction.background.rawValue,
                    messageID: nil
                )
            },
            onReport: thread.isReportedByMe || thread.supportThread || ChatThreadModel.isSupportThread(thread)
                ? nil : { [weak self, threadID = thread.id, uid = Auth.auth().currentUser?.uid] in
                guard let sheet = self?.presentedViewController, !sheet.isBeingDismissed else { return }
                sheet.dismiss(animated: !UIAccessibility.isReduceMotionEnabled) { [weak self] in
                    guard self?.chatThread?.id == threadID, Auth.auth().currentUser?.uid == uid else { return }
                    self?.presentReportConfirmation()
                }
            },
            onBlock: ChatThreadModel.isSupportThread(thread) ? nil : { [weak self] in
                self?.presentBlockConfirmation()
            },
            onBin: { [weak self] in
                self?.confirmBinThread()
            }
        )
        .environment(
            \.layoutDirection,
            Language.isRTL() ? .rightToLeft : .leftToRight
        )
        .environment(
            \.locale,
            Locale(identifier: Language.isRTL() ? "ar_QA" : "en_QA")
        )

        let controller = UIHostingController(rootView: rootView)
        controller.view.backgroundColor = .clear
        controller.modalPresentationStyle = .pageSheet

        if let sheet = controller.sheetPresentationController {
            if #available(iOS 16.0, *) {
                let actionDetent = UISheetPresentationController.Detent.custom {
                    context in
                    min(
                        context.maximumDetentValue,
                        max(390, context.maximumDetentValue * 0.62)
                    )
                }
                sheet.detents = [actionDetent]
            } else {
                sheet.detents = [.medium()]
            }
            sheet.prefersGrabberVisible = false
            sheet.prefersScrollingExpandsWhenScrolledToEdge = false
            sheet.preferredCornerRadius = 32
        }

        present(controller, animated: true)
    }

    private func toggleMuteThread() {
        guard let thread = chatThread,
              !thread.id.isEmpty else { return }

        let nextMuted = !thread.isMuted
        PPHUD.showLoading()
        ChManager.shared().muteThread(
            withID: thread.id,
            muted: nextMuted
        ) { [weak self] error in
            self?.onMain {
                guard let self else { return }
                PPHUD.dismiss()
                if error != nil {
                    PPHUD.showError(self.ppLocalized("SomethingWentWrong"))
                    return
                }

                thread.isMuted = nextMuted
                let currentUserID = UserManager.shared().currentUser?.id ?? ""
                if !currentUserID.isEmpty {
                    var mutedBy = thread.mutedBy
                    if nextMuted {
                        if !mutedBy.contains(currentUserID) {
                            mutedBy.append(currentUserID)
                        }
                    } else {
                        mutedBy.removeAll { $0 == currentUserID }
                    }
                    thread.mutedBy = mutedBy
                }
                self.screenState.isMuted = nextMuted
                PPHUD.showSuccess(
                    self.ppLocalized(nextMuted ? "chat.muted" : "chat.unmuted")
                )
            }
        }
    }

    private func confirmBinThread() {
        guard let thread = chatThread,
              !thread.id.isEmpty else { return }

        let nextBinned = !thread.isBinned
        PPAlertHelper.showConfirmation(
            in: self,
            title: ppLocalized(
                nextBinned
                    ? "chat.bin.confirm.title"
                    : "chat.unbin.confirm.title"
            ),
            subtitle: ppLocalized(
                nextBinned
                    ? "chat.bin.confirm.message"
                    : "chat.unbin.confirm.message"
            ),
            confirmButton: ppLocalized(
                nextBinned ? "chat.bin.confirm.action" : "chat.unbin"
            ),
            cancelButton: ppLocalized("chat.cancel"),
            icon: UIImage(
                systemName: nextBinned
                    ? "archivebox.fill"
                    : "tray.and.arrow.up.fill"
            ),
            confirmBlock: { [weak self] _, didConfirm in
                guard didConfirm else { return }
                self?.updateBinState(thread: thread, binned: nextBinned)
            },
            cancelBlock: nil
        )
    }

    private func updateBinState(thread: ChatThreadModel, binned: Bool) {
        PPHUD.showLoading()
        ChManager.shared().binThread(
            withID: thread.id,
            binned: binned
        ) { [weak self] error in
            self?.onMain {
                guard let self else { return }
                PPHUD.dismiss()
                if error != nil {
                    PPHUD.showError(self.ppLocalized("SomethingWentWrong"))
                    return
                }

                thread.isBinned = binned
                let currentUserID = UserManager.shared().currentUser?.id ?? ""
                if !currentUserID.isEmpty {
                    var binnedBy = thread.binnedBy
                    if binned {
                        if !binnedBy.contains(currentUserID) {
                            binnedBy.append(currentUserID)
                        }
                    } else {
                        binnedBy.removeAll { $0 == currentUserID }
                    }
                    thread.binnedBy = binnedBy
                }
                self.screenState.isBinned = binned
                PPHUD.showSuccess(
                    self.ppLocalized(binned ? "chat.binned" : "chat.unbinned")
                )

                if binned {
                    NotificationCenter.default.post(
                        name: Notification.Name("forceReloadThreads"),
                        object: nil
                    )
                    self.closeMessagingHost()
                }
            }
        }
    }

    private func restorePrivateReportState(for thread: ChatThreadModel) {
        guard !thread.supportThread, !thread.isReportedByMe, !thread.id.isEmpty,
              let uid = configuredThreadUID, !uid.isEmpty, Auth.auth().currentUser?.uid == uid else { return }
        let threadID = thread.id
        // Only the reporter can consult this receipt. Never add a report
        // marker to the shared conversation or infer a report from an error.
        Firestore.firestore().collection("ChatReports")
            .whereField("reporterId", isEqualTo: uid)
            .whereField("threadId", isEqualTo: threadID)
            .limit(to: 1)
            .getDocuments(source: .server) { [weak self] snapshot, error in
                guard error == nil, let receipt = snapshot?.documents.first?.data(),
                      receipt["reporterId"] as? String == uid, receipt["threadId"] as? String == threadID else { return }
                self?.onMain { [weak self] in
                    guard let self, self.configuredThreadUID == uid, Auth.auth().currentUser?.uid == uid,
                          let current = self.chatThread, current.id == threadID else { return }
                    current.isReportedByMe = true
                    self.screenState.isReported = true
                }
            }
    }

    private func presentReportConfirmation() {
        guard presentedViewController == nil, viewIfLoaded?.window != nil else { return }
        guard let thread = chatThread, !thread.id.isEmpty,
              !thread.supportThread, !ChatThreadModel.isSupportThread(thread),
              let uid = Auth.auth().currentUser?.uid, !uid.isEmpty,
              configuredThreadUID == nil || configuredThreadUID == uid else {
            PPHUD.showInfo(ppLocalized("chat.report.unavailable"))
            return
        }
        if thread.isReportedByMe || thread.reportedBy.contains(uid) {
            thread.isReportedByMe = true
            screenState.isReported = true
            PPHUD.showInfo(ppLocalized("chat.report.already"))
            return
        }

        view.endEditing(true)
        let report = PPMessagingReportSession(threadID: thread.id, uid: uid)
        let sheet = PPMessagingReportSheet(
            report: report,
            conversationName: screenState.conversationName
        ) { [weak self, weak report] reason in
            guard let self, let report else { return }
            self.submitReport(report, reason: reason)
        }
        .environment(\.layoutDirection, Language.isRTL() ? .rightToLeft : .leftToRight)
        .environment(\.locale, Locale(identifier: Language.isRTL() ? "ar_QA" : "en_QA"))
        let controller = UIHostingController(rootView: sheet)
        controller.modalPresentationStyle = .pageSheet
        controller.view.backgroundColor = .ppBackground
        controller.sheetPresentationController?.detents = [.large()]
        report.controller = controller
        activeReport = report
        present(controller, animated: !UIAccessibility.isReduceMotionEnabled)
    }

    private func submitReport(_ report: PPMessagingReportSession, reason: String) {
        guard activeReport === report, report.canEdit,
              !reason.isEmpty, reason.utf16.count <= PPMessagingReportSession.limit else { return }
        guard let thread = chatThread, report.matches(thread) else {
            report.invalidate()
            return
        }
        report.phase = .sending
        ChManager.shared().reportThread(thread, reason: reason, reporterUID: report.uid) {
            [weak self, weak report] duplicate, error in
            self?.onMain { [weak self, weak report] in
                guard let self, let report, self.activeReport === report, report.phase == .sending else { return }
                guard let current = self.chatThread, report.matches(current) else {
                    report.invalidate()
                    return
                }
                if let error = error as NSError? {
                    let code = error.domain == FunctionsErrorDomain ? FunctionsErrorCode(rawValue: error.code) : nil
                    switch code {
                    case .permissionDenied, .unauthenticated, .failedPrecondition, .notFound, .alreadyExists:
                        report.phase = .unavailable
                    default:
                        report.phase = .retry
                    }
                    return
                }

                current.isReportedByMe = true
                self.screenState.isReported = true
                report.phase = duplicate ? .duplicate : .received
            }
        }
    }

    private func presentBlockConfirmation() {
        guard let thread = chatThread,
              !ChatThreadModel.isSupportThread(thread) else { return }
        if thread.isBlockedByMe {
            updatePeerBlock(thread: thread, blocked: false)
            return
        }

        PPAlertHelper.showConfirmation(
            in: self,
            title: ppLocalized("chat.block.confirm.title"),
            subtitle: ppLocalized("chat.block.confirm.message"),
            confirmButton: ppLocalized("chat.block.confirm.action"),
            cancelButton: ppLocalized("chat.cancel"),
            icon: UIImage(systemName: "hand.raised.fill"),
            confirmBlock: { [weak self] _, didConfirm in
                guard didConfirm else { return }
                self?.updatePeerBlock(thread: thread, blocked: true)
            },
            cancelBlock: nil
        )
    }

    private func updatePeerBlock(thread: ChatThreadModel, blocked: Bool) {
        PPHUD.showLoading()
        ChManager.shared().setPeerBlocked(
            for: thread,
            blocked: blocked
        ) { [weak self] error in
            self?.onMain {
                guard let self else { return }
                PPHUD.dismiss()
                if error != nil {
                    PPHUD.showError(self.ppLocalized("SomethingWentWrong"))
                    return
                }

                let currentUserID = UserManager.shared().currentUser?.id ?? ""
                var blockedBy = thread.blockedBy
                if blocked {
                    if !currentUserID.isEmpty && !blockedBy.contains(currentUserID) {
                        blockedBy.append(currentUserID)
                    }
                } else {
                    blockedBy.removeAll { $0 == currentUserID }
                }
                thread.blockedBy = blockedBy
                thread.isBlockedByMe = blocked
                thread.isConversationBlocked = !blockedBy.isEmpty
                self.screenState.isBlockedByMe = blocked
                self.screenState.isConversationBlocked = !blockedBy.isEmpty
                if blocked {
                    self.screenState.attachedPhoto = nil
                    self.screenState.clearReplyComposer()
                    self.screenState.composerState.message = ""
                    UIApplication.shared.sendAction(
                        #selector(UIResponder.resignFirstResponder),
                        to: nil,
                        from: nil,
                        for: nil
                    )
                }
                PPHUD.showSuccess(
                    self.ppLocalized(blocked ? "chat.blocked" : "chat.unblocked")
                )
            }
        }
    }

    private func presentParticipantStories() {
        guard !isOpeningParticipantStories,
              presentedViewController == nil,
              viewIfLoaded?.window != nil,
              let thread = chatThread else { return }

        let user = ChatThreadModel.resolveOtherUser(fromThread: thread) ?? thread.otherUser
        let targetUserID = user?.id ?? ""
        guard !targetUserID.isEmpty else {
            PPHUD.showInfo(ppLocalized("story_unavailable"))
            return
        }

        isOpeningParticipantStories = true
        PPHUD.showLoading(ppLocalized("story_loading"))
        PPStoriesManager.shared().fetchStories(forUserID: targetUserID) { [weak self] stories, error in
            self?.onMain {
                guard let self else { return }
                self.isOpeningParticipantStories = false
                PPHUD.dismiss()

                if error != nil {
                    PPHUD.showInfo(self.ppLocalized("story_load_failed"))
                    return
                }
                guard !stories.isEmpty,
                      let firstStory = stories.first,
                      !firstStory.items.isEmpty else {
                    PPHUD.showInfo(self.ppLocalized("story_no_items"))
                    return
                }

                guard let player = PPStoryPlayerViewController(
                    stories: stories,
                    start: 0
                ) else {
                    PPHUD.showInfo(self.ppLocalized("story_unavailable"))
                    return
                }
                player.modalPresentationStyle = .fullScreen
                self.present(player, animated: true)
            }
        }
    }

    private func ppLocalized(_ key: String) -> String {
        Language.get(key, alter: key) ?? NSLocalizedString(key, comment: "")
    }

    private func messagePayload(
        from message: ChatMessageModel,
        currentUserID: String
    ) -> [String: Any] {
        let kind: String
        if message.isSystemMessage {
            kind = "system"
        } else if message.isImageMessage {
            kind = "image"
        } else if message.isVideoMessage {
            kind = "video"
        } else if message.isAudioMessage {
            kind = "audio"
        } else if message.isFileMessage {
            kind = "file"
        } else if message.isStickerMessage {
            kind = "sticker"
        } else {
            kind = "text"
        }

        var fileURL = message.fileURL ?? ""
        if fileURL.isEmpty, let localVideoURL = message.localVideoURL {
            fileURL = localVideoURL.absoluteString
        }

        var payload: [String: Any] = [
            "id": message.id,
            "text": message.text,
            "senderID": message.senderID,
            "timestamp": message.timestamp,
            "kind": kind,
            "systemEvent": message.systemEvent ?? "",
            "systemAgentName": message.systemAgentName ?? "",
            "status": Int(message.status.rawValue),
            "fileURL": fileURL,
            "stickerStoragePath": message.stickerStoragePath ?? "",
            "thumbnailURL": message.thumbnailURL ?? "",
            "duration": message.mediaDuration,
            "mediaWidth": message.mediaWidth,
            "mediaHeight": message.mediaHeight,
            "waveformSamples": message.waveformSamples,
            "isUploading": message.isUploading,
            "isLocalPending": message.isLocalPending,
            "transferProgress": message.transferProgress,
            "isDeleted": message.isDeleted,
            "isEdited": message.isEdited,
            "isOutgoing": message.isSystemMessage ? false : (message.senderID == currentUserID),
            "canUnsend": PPMessagingSwiftUIHostController.canUnsend(
                message: message,
                currentUserID: currentUserID,
                now: Date()
            )
        ]

        if let revision = message.editRevision, !message.isDeleted {
            payload["editRevision"] = revision
        }
        if !message.isDeleted, let orderCard = message.orderCard {
            payload["orderCard"] = orderCard
        }
        if !message.isDeleted, let replyToMessageID = message.replyToMessageID {
            payload["replyToMessageID"] = replyToMessageID
        }
        let localImage: UIImage? = message.localImage
        if let localImage {
            payload["localImage"] = localImage
        }
        let thumbnailImage: UIImage? = message.thumbnailImage
        if let thumbnailImage {
            payload["thumbnailImage"] = thumbnailImage
        }
        return payload
    }

    private static func canUnsend(
        message: ChatMessageModel,
        currentUserID: String,
        now: Date
    ) -> Bool {
        guard !message.isSystemMessage,
              !message.isDeleted,
              !currentUserID.isEmpty,
              message.senderID == currentUserID else {
            return false
        }

        let age = now.timeIntervalSince(message.timestamp)
        return age <= PPMessagingUnsendPolicy.window &&
            age >= -PPMessagingUnsendPolicy.clockSkewTolerance
    }

    private func sendTextThroughExistingPipeline(_ rawText: String) {
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty,
              let thread = chatThread else {
            return
        }
        let threadID = thread.id
        guard !threadID.isEmpty else { return }

        let senderID = UserManager.shared().currentUser?.id ?? ""
        let receiverID = Self.outgoingReceiverID(for: thread, senderID: senderID)
        guard !senderID.isEmpty,
              !receiverID.isEmpty,
              senderID != receiverID else {
            NSLog("[Chat] Refusing outgoing message without a valid sender/receiver identity")
            return
        }

        let message = outgoingSupport.makeMessage()
        message.id = UUID().uuidString
        message.text = text
        message.senderID = senderID
        message.receiverID = receiverID
        message.timestamp = Date()
        message.messageType = .text
        var optimisticOrderCard: [String: Any]? = nil
        if let pendingCard = screenState.pendingAttachedOrderCard,
           ChatThreadModel.isSupportThread(thread) {
            message.outgoingAttachedOrderID = pendingCard.orderId
            message.outgoingSupportTopic = nil
            message.continuesSupportTopic = false
            message.orderCard = pendingCard.asDictionary
            optimisticOrderCard = pendingCard.asDictionary
            screenState.pendingAttachedOrderCard = nil
        }
        let replyToMessageID = screenState.composerReplyMessageID
        message.replyToMessageID = replyToMessageID

        screenState.appendOptimisticText(
            messageID: message.id,
            text: text,
            senderID: senderID,
            replyToMessageID: replyToMessageID,
            orderCard: optimisticOrderCard
        )
        screenState.clearReplyComposer()

        pendingMessageRetries[message.id] = { [weak self] in
            self?.sendMessageModel(message, threadID: threadID, senderID: senderID)
        }
        sendMessageModel(message, threadID: threadID, senderID: senderID)
    }

    private func sendPendingAttachedOrderCard() {
        guard let thread = chatThread,
              ChatThreadModel.isSupportThread(thread),
              !thread.id.isEmpty,
              let pendingCard = screenState.pendingAttachedOrderCard else {
            return
        }
        let draftText = screenState.composerState.message.trimmingCharacters(in: .whitespacesAndNewlines)
        let senderID = UserManager.shared().currentUser?.id ?? ""
        let receiverID = Self.outgoingReceiverID(for: thread, senderID: senderID)
        guard !senderID.isEmpty, !receiverID.isEmpty, senderID != receiverID else { return }

        let message = ChatMessageModel()
        message.id = UUID().uuidString
        message.text = draftText.isEmpty ? "Order #\(pendingCard.orderNumber)" : draftText
        message.senderID = senderID
        message.receiverID = receiverID
        message.timestamp = Date()
        message.messageType = .text
        message.outgoingAttachedOrderID = pendingCard.orderId
        message.orderCard = pendingCard.asDictionary

        screenState.pendingAttachedOrderCard = nil
        if !draftText.isEmpty {
            screenState.composerState.message = ""
        }
        screenState.appendOptimisticText(
            messageID: message.id,
            text: message.text,
            senderID: senderID,
            replyToMessageID: nil,
            orderCard: pendingCard.asDictionary
        )
        let threadID = thread.id
        pendingMessageRetries[message.id] = { [weak self] in
            self?.sendMessageModel(message, threadID: threadID, senderID: senderID)
        }
        sendMessageModel(message, threadID: threadID, senderID: senderID)
    }

    private func presentOrderDetails(orderID rawOrderID: String) {
        let orderID = rawOrderID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !orderID.isEmpty else { return }
        guard let authenticatedUID = Auth.auth().currentUser?.uid, !authenticatedUID.isEmpty else {
            PPHUD.showError(ppLocalized("order_support_unavailable_no_order"))
            return
        }
        Firestore.firestore().collection("Orders").document(orderID).getDocument { [weak self] snapshot, error in
            self?.onMain {
                guard let self else { return }
                guard error == nil,
                      let snapshot,
                      snapshot.exists,
                      let data = snapshot.data() else {
                    PPHUD.showError(self.ppLocalized("order_support_unavailable_no_order"))
                    return
                }
                let ownerUID = (data["userId"] as? String ?? data["uid"] as? String ?? "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                guard !ownerUID.isEmpty, ownerUID == authenticatedUID,
                      let order = PPOrder(from: snapshot) else {
                    PPHUD.showError(self.ppLocalized("order_support_unavailable_no_order"))
                    return
                }
                let detailsVC = PPOrderDetailsRouter.controller(with: order)
                if let nav = self.navigationController {
                    nav.pushViewController(detailsVC, animated: true)
                } else {
                    let nav = UINavigationController(rootViewController: detailsVC)
                    nav.modalPresentationStyle = .fullScreen
                    self.present(nav, animated: true)
                }
            }
        }
    }

    private func sendStickerThroughExistingPipeline(
        _ sticker: PPChatSticker,
        messageID: String,
        completion: @escaping (Result<Void, Error>) -> Void
    ) {
        guard let thread = chatThread,
              !thread.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            completion(.failure(PPMessagingStickerSendError.threadUnavailable))
            return
        }

        let downloadURLString = sticker.downloadURLString
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let storagePath = sticker.storagePath.trimmingCharacters(in: .whitespacesAndNewlines)
        let downloadURL = URL(string: downloadURLString)
        let allowedHosts: Set<String> = ["firebasestorage.googleapis.com", "storage.googleapis.com"]
        guard let downloadURL,
              downloadURL.scheme?.lowercased() == "https",
              allowedHosts.contains(downloadURL.host?.lowercased() ?? ""),
              !storagePath.isEmpty,
              storagePath.hasPrefix("stickers/") || storagePath.hasPrefix("sticker/") else {
            NSLog("[ChatSticker] Refusing sticker with a non-canonical storage reference")
            completion(.failure(PPMessagingStickerSendError.invalidStickerReference))
            return
        }

        let threadID = thread.id
        // ChManager normalizes message senders to Firebase Auth. Use the same
        // identity before resolving the peer so sticker messages cannot be
        // rejected because the cached UserModel has a stale identifier.
        let senderID = Auth.auth().currentUser?.uid.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let receiverID = Self.outgoingReceiverID(for: thread, senderID: senderID)
        guard !senderID.isEmpty,
              !receiverID.isEmpty,
              senderID != receiverID else {
            NSLog("[ChatSticker] Refusing sticker without a valid sender/receiver identity")
            completion(.failure(PPMessagingStickerSendError.identityUnavailable))
            return
        }

        let message = outgoingSupport.makeMessage()
        message.id = messageID
        message.text = ""
        message.senderID = senderID
        message.receiverID = receiverID
        message.timestamp = Date()
        message.messageType = .sticker
        message.fileURL = downloadURLString
        message.stickerStoragePath = storagePath
        message.mimeType = Self.stickerMIMEType(for: storagePath)
        message.mediaWidth = 1.0
        message.mediaHeight = 1.0
        message.mediaAspectRatio = 1.0
        let replyToMessageID = screenState.composerReplyMessageID
        message.replyToMessageID = replyToMessageID

        screenState.appendOptimisticSticker(
            messageID: message.id,
            sticker: sticker,
            senderID: senderID,
            replyToMessageID: replyToMessageID
        )

        // Keep a retry closure with the same message ID. The callable is
        // idempotent, so a retry after a lost response cannot create a second
        // sticker message in the conversation.
        pendingMessageRetries[message.id] = { [weak self] in
            self?.sendStickerMessage(
                message,
                threadID: threadID,
                senderID: senderID,
                completion: { _ in }
            )
        }
        sendStickerMessage(
            message,
            threadID: threadID,
            senderID: senderID,
            completion: completion
        )
    }

    private func sendStickerMessage(
        _ message: ChatMessageModel,
        threadID: String,
        senderID: String,
        completion: @escaping (Result<Void, Error>) -> Void
    ) {
        screenState.clearFailure(messageID: message.id)
        ChManager.shared().sendMessage(
            message,
            inThread: threadID,
            senderID: senderID
        ) { [weak self] error in
            guard let self else {
                completion(.failure(PPMessagingStickerSendError.hostUnavailable))
                return
            }

            self.onMain {
                self.retryingMessageIDs.remove(message.id)
                if let error {
                    if self.screenState.isServerConfirmedOutgoingMessage(messageID: message.id) {
                        self.pendingMessageRetries.removeValue(forKey: message.id)
                        self.retryingMessageIDs.remove(message.id)
                        self.screenState.clearFailure(messageID: message.id)
                        self.screenState.markMessageSent(messageID: message.id)
                        self.screenState.clearReplyComposer()
                        NSLog("[ChatSticker] Ignored late transport failure after server confirmation — id=%@", message.id)
                        completion(.success(()))
                        return
                    }

                    let nsError = error as NSError
                    NSLog(
                        "[ChatSticker] Send failed — id=%@ domain=%@ code=%ld",
                        message.id,
                        nsError.domain,
                        nsError.code
                    )
                    self.screenState.setFailure(
                        messageID: message.id,
                        message: self.ppLocalized("chat_message_failed_title")
                    )
                    completion(.failure(error))
                    return
                }

                self.pendingMessageRetries.removeValue(forKey: message.id)
                self.screenState.clearFailure(messageID: message.id)
                self.screenState.markMessageSent(messageID: message.id)
                self.screenState.clearReplyComposer()
                completion(.success(()))
            }
        }
    }

    private static func stickerMIMEType(for storagePath: String) -> String {
        switch (storagePath as NSString).pathExtension.lowercased() {
        case "gif": return "image/gif"
        case "webp": return "image/webp"
        case "jpg", "jpeg": return "image/jpeg"
        case "heic": return "image/heic"
        case "heif": return "image/heif"
        default: return "image/png"
        }
    }

    private func sendAudioThroughExistingPipeline(url: URL, duration: Double) {
        guard let thread = chatThread, !thread.id.isEmpty else {
            try? FileManager.default.removeItem(at: url)
            return
        }
        let threadID = thread.id
        // Storage authorization binds uploaded_by to Firebase Auth, not the
        // cached UserModel identifier. ChManager normalizes message senders
        // to this same UID, so media metadata must use it before upload too.
        let senderID = Auth.auth().currentUser?.uid.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let receiverID = Self.outgoingReceiverID(for: thread, senderID: senderID)
        guard !senderID.isEmpty, !receiverID.isEmpty, senderID != receiverID else {
            NSLog("[Chat] Refusing outgoing audio message without a valid sender/receiver identity")
            try? FileManager.default.removeItem(at: url)
            PPHUD.showInfo(ppLocalized("chat_message_failed_title"))
            return
        }

        guard url.isFileURL,
              let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attributes[.size] as? NSNumber else {
            NSLog("[ChatMedia] Audio file is unavailable for upload")
            try? FileManager.default.removeItem(at: url)
            PPHUD.showInfo(ppLocalized("chat_message_failed_title"))
            return
        }
        let audioFileSize = size.intValue
        guard audioFileSize > 0, audioFileSize < 50 * 1024 * 1024 else {
            NSLog("[ChatMedia] Audio file is empty or exceeds the 50 MiB upload limit")
            try? FileManager.default.removeItem(at: url)
            PPHUD.showInfo(ppLocalized("chat_message_failed_title"))
            return
        }

        let messageID = UUID().uuidString
        let replyToMessageID = screenState.composerReplyMessageID
        let message = outgoingSupport.makeMessage()
        message.id = messageID
        message.text = ""
        message.senderID = senderID
        message.receiverID = receiverID
        message.timestamp = Date()
        message.messageType = .audio
        message.fileSize = audioFileSize
        message.mediaDuration = duration
        message.mimeType = "audio/m4a"
        message.replyToMessageID = replyToMessageID

        screenState.appendOptimisticAudio(
            messageID: messageID,
            duration: duration,
            senderID: senderID,
            replyToMessageID: replyToMessageID
        )
        screenState.clearReplyComposer()

        let retry: () -> Void = { [weak self] in
            self?.uploadAudioFile(url, message: message, threadID: threadID)
        }
        pendingMessageRetries[messageID] = retry
        retry()
    }

    private func uploadAudioFile(
        _ audioURL: URL,
        message: ChatMessageModel,
        threadID: String
    ) {
        let messageID = message.id
        let senderID = message.senderID
        let fileSize = message.fileSize
        let audioReference = Storage.storage().reference()
            .child("Chats/\(threadID)/media/audio/\(messageID).m4a")
        let metadata = StorageMetadata()
        metadata.contentType = "audio/m4a"
        metadata.customMetadata = [
            "uploaded_by": senderID,
            "thread_id": threadID,
            "message_id": messageID,
            "media_type": "audio"
        ]

        let resolveExistingOrUploadedObject: () -> Void = { [weak self] in
            guard let self else { return }
            audioReference.downloadURL { [weak self] downloadURL, downloadError in
                guard let self else { return }
                guard downloadError == nil, let downloadURL else {
                    let failure = downloadError ?? NSError(
                        domain: "PPChatMedia",
                        code: 502,
                        userInfo: [NSLocalizedDescriptionKey: self.ppLocalized("chat_message_failed_title")]
                    )
                    self.finishOutgoingSend(messageID: messageID, error: failure)
                    return
                }

                message.fileURL = downloadURL.absoluteString
                self.sendMessageModel(
                    message,
                    threadID: threadID,
                    senderID: senderID,
                    cleanupURL: audioURL
                )
            }
        }

        // Reuse a completed upload after a timeout or a lost callable response.
        // The stable path is bound to this message ID. Retries reuse its
        // existing URL instead of creating a second object for the same message.
        audioReference.getMetadata { [weak self] existingMetadata, metadataError in
            guard let self else { return }
            if let existingMetadata {
                let custom = existingMetadata.customMetadata ?? [:]
                let matchesMessageIdentity =
                    custom["uploaded_by"] == senderID &&
                    custom["thread_id"] == threadID &&
                    custom["message_id"] == messageID &&
                    custom["media_type"] == "audio" &&
                    existingMetadata.contentType == "audio/m4a" &&
                    existingMetadata.size == Int64(fileSize)

                guard matchesMessageIdentity else {
                    self.finishOutgoingSend(
                        messageID: messageID,
                        error: NSError(
                            domain: "PPChatMedia",
                            code: 409,
                            userInfo: [NSLocalizedDescriptionKey: "This message ID is already bound to a different media upload."]
                        )
                    )
                    return
                }

                if let existingURL = message.fileURL, !existingURL.isEmpty {
                    let existingReference = Storage.storage().reference(forURL: existingURL)
                    if existingReference.fullPath == audioReference.fullPath &&
                       existingReference.bucket == audioReference.bucket {
                        self.sendMessageModel(
                            message,
                            threadID: threadID,
                            senderID: senderID,
                            cleanupURL: audioURL
                        )
                        return
                    }
                }

                resolveExistingOrUploadedObject()
                return
            }

            let storageError = metadataError as NSError?
            guard storageError?.code == StorageErrorCode.objectNotFound.rawValue else {
                let failure = metadataError ?? NSError(
                    domain: "PPChatMedia",
                    code: 500,
                    userInfo: [NSLocalizedDescriptionKey: self.ppLocalized("chat_message_failed_title")]
                )
                self.finishOutgoingSend(messageID: messageID, error: failure)
                return
            }

            audioReference.putFile(from: audioURL, metadata: metadata) { [weak self] _, uploadError in
                guard let self else { return }
                guard uploadError == nil else {
                    self.finishOutgoingSend(messageID: messageID, error: uploadError)
                    return
                }
                resolveExistingOrUploadedObject()
            }
        }
    }

    private func sendImageThroughExistingPipeline(_ image: UIImage, caption: String) -> Bool {
        guard screenState.attachedPhoto === image, !screenState.isConversationBlocked,
              let thread = chatThread, !thread.id.isEmpty else { return false }
        guard caption.utf16.count <= 4000 else {
            PPHUD.showInfo(ppLocalized("chat_message_too_long"))
            return false
        }
        let threadID = thread.id
        // Storage metadata and the chat callable both authenticate with Firebase.
        let senderID = Auth.auth().currentUser?.uid.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let receiverID = Self.outgoingReceiverID(for: thread, senderID: senderID)
        guard !senderID.isEmpty, !receiverID.isEmpty, senderID != receiverID else {
            PPHUD.showError(ppLocalized("chat_message_failed_title"))
            return false
        }

        let message = outgoingSupport.makeMessage()
        message.id = UUID().uuidString
        message.text = caption
        message.senderID = senderID
        message.receiverID = receiverID
        message.timestamp = Date()
        message.messageType = .image
        message.localImage = image
        message.mediaWidth = image.size.width
        message.mediaHeight = image.size.height
        let replyToMessageID = screenState.composerReplyMessageID
        message.replyToMessageID = replyToMessageID

        screenState.attachedPhoto = nil
        screenState.appendOptimisticImage(
            messageID: message.id,
            image: image,
            caption: caption,
            senderID: senderID,
            replyToMessageID: replyToMessageID
        )
        screenState.clearReplyComposer()

        pendingMessageRetries[message.id] = { [weak self] in
            self?.uploadImage(image, message: message, threadID: threadID)
        }
        uploadImage(image, message: message, threadID: threadID)
        return true
    }

    private func sendVideoThroughExistingPipeline(_ videoURL: URL) {
        guard let thread = chatThread, !thread.id.isEmpty else { return }
        let threadID = thread.id
        let senderID = Auth.auth().currentUser?.uid.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let receiverID = Self.outgoingReceiverID(for: thread, senderID: senderID)
        guard !senderID.isEmpty, !receiverID.isEmpty, senderID != receiverID else {
            NSLog("[Chat] Refusing outgoing video message without a valid sender/receiver identity")
            return
        }

        let messageID = UUID().uuidString
        let supportContext = outgoingSupport
        // Videos can be large. Preserve the picker URL off the main thread;
        // publish the optimistic row only after the retryable copy exists.
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let retryableVideoURL: URL
            do {
                retryableVideoURL = try self.makeRetryableVideoCopy(from: videoURL, messageID: messageID)
            } catch {
                NSLog("[ChatMedia] Could not preserve selected video for upload/retry — domain=%@ code=%ld",
                      (error as NSError).domain, (error as NSError).code)
                self.onMain { [weak self] in
                    guard let self, self.viewIfLoaded?.window != nil else { return }
                    PPHUD.showInfo(self.ppLocalized("chat_message_failed_title"))
                }
                return
            }

            self.onMain { [weak self] in
                guard let self, self.chatThread?.id == threadID else {
                    try? FileManager.default.removeItem(at: retryableVideoURL)
                    return
                }

                let message = supportContext.makeMessage()
                message.id = messageID
                message.text = ""
                message.senderID = senderID
                message.receiverID = receiverID
                message.timestamp = Date()
                message.messageType = .video
                message.localVideoURL = retryableVideoURL
                let replyToMessageID = self.screenState.composerReplyMessageID
                message.replyToMessageID = replyToMessageID

                self.screenState.appendOptimisticVideo(
                    messageID: message.id,
                    videoURL: retryableVideoURL,
                    senderID: senderID,
                    replyToMessageID: replyToMessageID
                )
                self.screenState.clearReplyComposer()

                self.pendingMessageRetries[message.id] = { [weak self] in
                    self?.uploadVideo(retryableVideoURL, message: message, threadID: threadID)
                }
                self.uploadVideo(retryableVideoURL, message: message, threadID: threadID)
            }
        }
    }

    private func sendMessageModel(
        _ message: ChatMessageModel,
        threadID: String,
        senderID: String,
        cleanupURL: URL? = nil
    ) {
        ChManager.shared().sendMessage(
            message,
            inThread: threadID,
            senderID: senderID
        ) { [weak self] error in
            guard let self else {
                if let cleanupURL {
                    try? FileManager.default.removeItem(at: cleanupURL)
                }
                return
            }
            self.finishOutgoingSend(
                messageID: message.id,
                error: error,
                cleanupURL: error == nil ? cleanupURL : nil
            )
        }
    }

    private func uploadImage(
        _ image: UIImage,
        message: ChatMessageModel,
        threadID: String
    ) {
        ChManager.shared().sendImageMessage(
            image,
            message: message,
            inThread: threadID,
            progress: { [weak self] progress in
                guard let self, self.chatThread?.id == threadID else { return }
                self.screenState.updateImageProgress(messageID: message.id, progress: Double(progress))
            }
        ) { [weak self] error in
            guard let self, self.chatThread?.id == threadID else { return }
            self.finishOutgoingSend(messageID: message.id, error: error)
        }
    }

    private func uploadVideo(
        _ videoURL: URL,
        message: ChatMessageModel,
        threadID: String
    ) {
        ChManager.shared().sendVideoMessage(
            videoURL,
            message: message,
            inThread: threadID
        ) { [weak self] error in
            self?.finishOutgoingSend(
                messageID: message.id,
                error: error,
                cleanupURL: error == nil ? videoURL : nil
            )
        }
    }

    private func makeRetryableVideoCopy(from sourceURL: URL, messageID: String) throws -> URL {
        let fileManager = FileManager.default
        guard let caches = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first else {
            throw NSError(
                domain: "PPChatMedia",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "The media cache directory is unavailable."]
            )
        }

        let directory = caches.appendingPathComponent("ChatMediaOutbox", isDirectory: true)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let sourceExtension = sourceURL.pathExtension.lowercased()
        let fileExtension = sourceExtension == "mov" ? "mov" : "mp4"
        let destinationURL = directory.appendingPathComponent("\(messageID).\(fileExtension)")
        if fileManager.fileExists(atPath: destinationURL.path) {
            try fileManager.removeItem(at: destinationURL)
        }
        try fileManager.copyItem(at: sourceURL, to: destinationURL)
        return destinationURL
    }

    private func finishOutgoingSend(
        messageID: String,
        error: Error?,
        cleanupURL: URL? = nil
    ) {
        onMain { [weak self] in
            guard let self else { return }
            self.retryingMessageIDs.remove(messageID)

            if let error {
                if self.screenState.isServerConfirmedOutgoingMessage(messageID: messageID) {
                    self.pendingMessageRetries.removeValue(forKey: messageID)
                    self.retryingMessageIDs.remove(messageID)
                    self.screenState.clearFailure(messageID: messageID)
                    self.screenState.markMessageSent(messageID: messageID)
                    NSLog("[ChatSend] Ignored late transport failure after server confirmation — id=%@", messageID)
                    return
                }

                let nsError = error as NSError
                NSLog(
                    "[ChatSend] Failed — id=%@ domain=%@ code=%ld",
                    messageID,
                    nsError.domain,
                    nsError.code
                )
                self.screenState.setFailure(
                    messageID: messageID,
                    message: self.ppLocalized("chat_message_failed_title")
                )
                return
            }

            self.pendingMessageRetries.removeValue(forKey: messageID)
            self.screenState.markMessageSent(messageID: messageID)
            if let cleanupURL {
                try? FileManager.default.removeItem(at: cleanupURL)
            }
        }
    }

    private func retryFailedMessage(messageID: String?) {
        guard let messageID, !screenState.isConversationBlocked,
              let message = screenState.message(withID: messageID),
              message.isOutgoing, !message.isDeleted, message.failureText != nil,
              let retry = pendingMessageRetries[messageID] else {
            PPHUD.showInfo(ppLocalized("chat_retry_unavailable"))
            return
        }
        guard !retryingMessageIDs.contains(messageID) else { return }
        if message.kind == "image", Auth.auth().currentUser?.uid != message.senderID {
            PPHUD.showInfo(ppLocalized("chat_retry_unavailable"))
            return
        }

        retryingMessageIDs.insert(messageID)
        screenState.clearFailure(messageID: messageID)
        retry()
    }

    private func presentImagePicker() {
        presentMediaPicker(mediaType: "public.image")
    }

    private func presentVideoPicker() {
        presentMediaPicker(mediaType: "public.movie")
    }

    private func presentMediaPicker(mediaType: String) {
        onMain { [weak self] in
            guard let self,
                  self.viewIfLoaded?.window != nil,
                  !self.isPresentingMediaPicker,
                  self.presentedViewController == nil,
                  UIImagePickerController.isSourceTypeAvailable(.photoLibrary) else {
                return
            }

            self.isPresentingMediaPicker = true
            self.pickerThreadID = self.chatThread?.id
            let picker = UIImagePickerController()
            picker.delegate = self
            picker.sourceType = .photoLibrary
            picker.mediaTypes = [mediaType]
            self.present(picker, animated: true) { [weak self, weak picker] in
                guard let self else { return }
                // A failed UIKit presentation must not permanently lock the
                // attachment controls.
                if picker?.presentingViewController == nil {
                    self.pickerThreadID = nil
                    self.isPresentingMediaPicker = false
                }
            }
        }
    }

    public func imagePickerController(
        _ picker: UIImagePickerController,
        didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
    ) {
        let selectedImage = info[.originalImage] as? UIImage
        let selectedVideoURL = info[.mediaURL] as? URL
        let threadID = pickerThreadID
        pickerThreadID = nil
        picker.dismiss(animated: true) { [weak self] in
            guard let self else { return }
            self.isPresentingMediaPicker = false
            guard let selectedImage, let threadID, self.chatThread?.id == threadID,
                  !self.screenState.isConversationBlocked else { return }
            self.screenState.attachedPhoto = selectedImage
            self.screenState.composerState.isFocusedTrigger = true
        }

        // Start copying a temporary movie while its picker URL is still valid.
        if selectedImage == nil, let selectedVideoURL, let threadID,
           chatThread?.id == threadID, !screenState.isConversationBlocked {
            sendVideoThroughExistingPipeline(selectedVideoURL)
        }
    }

    public func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        pickerThreadID = nil
        picker.dismiss(animated: true) { [weak self] in
            self?.isPresentingMediaPicker = false
        }
    }

    private static func outgoingReceiverID(
        for thread: ChatThreadModel,
        senderID: String
    ) -> String {
        let resolvedOtherUserID =
            ChatThreadModel.resolveOtherUser(fromThread: thread)?.id ?? ""
        if !resolvedOtherUserID.isEmpty, resolvedOtherUserID != senderID {
            return resolvedOtherUserID
        }

        let supportUserID = thread.supportUserID
        if !supportUserID.isEmpty, supportUserID != senderID {
            return supportUserID
        }

        return thread.memberIDs.first {
            !$0.isEmpty && $0 != senderID
        } ?? ""
    }

    @objc(applyMessagePayloads:currentUserID:initialLoadCompleted:canLoadOlder:animated:)
    public func applyMessagePayloads(
        _ payloads: [[String: Any]],
        currentUserID: String,
        initialLoadCompleted: Bool,
        canLoadOlder: Bool,
        animated: Bool
    ) {
        onMain { [weak self] in
            guard let self else { return }
            self.screenState.apply(
                payloads: payloads,
                currentUserID: currentUserID,
                initialLoadCompleted: initialLoadCompleted,
                canLoadOlder: canLoadOlder,
                animated: animated
            )
            self.reconcileConfirmedOutgoingMessageRetries(
                in: payloads,
                currentUserID: currentUserID
            )
        }
    }

    private func reconcileConfirmedOutgoingMessageRetries(
        in payloads: [[String: Any]],
        currentUserID: String
    ) {
        guard !currentUserID.isEmpty else { return }
        for payload in payloads {
            guard let messageID = payload.ppString("id"),
                  payload.ppString("senderID") == currentUserID,
                  payload.ppInt("status") > 0,
                  !payload.ppBool("isLocalPending") else { continue }
            pendingMessageRetries.removeValue(forKey: messageID)
            retryingMessageIDs.remove(messageID)
        }
    }

    @objc(configureConversationWithName:status:avatarURLString:isOnline:usesSupportLogo:isModal:unreadCount:isPinned:isMuted:isBinned:isReported:supportThread:supportThreadID:supportDisplayName:supportStatus:)
    public func configureConversation(
        name: String,
        status: String,
        avatarURLString: String,
        isOnline: Bool,
        usesSupportLogo: Bool,
        isModal: Bool,
        unreadCount: Int,
        isPinned: Bool,
        isMuted: Bool,
        isBinned: Bool,
        isReported: Bool,
        supportThread: Bool,
        supportThreadID: String,
        supportDisplayName: String,
        supportStatus: String
    ) {
        onMain { [weak self] in
            self?.screenState.configureConversation(
                name: name,
                status: status,
                avatarURLString: avatarURLString,
                isOnline: isOnline,
                usesSupportLogo: usesSupportLogo,
                isModal: isModal,
                unreadCount: unreadCount,
                isPinned: isPinned,
                isMuted: isMuted,
                isBinned: isBinned,
                isReported: isReported,
                supportThread: supportThread,
                supportThreadID: supportThreadID,
                supportDisplayName: supportDisplayName,
                supportStatus: supportStatus
            )
        }
    }

    @objc(setConversationLastActiveAt:)
    public func setConversationLastActiveAt(_ date: Date?) {
        onMain { [weak self] in
            self?.screenState.lastActiveAt = date
        }
    }

    @objc(setTypingVisible:)
    public func setTypingVisible(_ visible: Bool) {
        onMain { [weak self] in
            self?.screenState.isTyping = visible
        }
    }

    @objc(setInitialLoadingVisible:)
    public func setInitialLoadingVisible(_ visible: Bool) {
        onMain { [weak self] in
            self?.screenState.isLoading = visible
        }
    }

    @objc(setConnectionInterrupted:)
    public func setConnectionInterrupted(_ interrupted: Bool) {
        onMain { [weak self] in
            self?.screenState.setConnectionInterrupted(interrupted)
        }
    }

    @objc(setPaginationLoading:)
    public func setPaginationLoading(_ loading: Bool) {
        onMain { [weak self] in
            self?.screenState.isLoadingOlder = loading
        }
    }

    @objc(setFailedMessageID:message:)
    public func setFailedMessageID(_ messageID: String, message: String) {
        onMain { [weak self] in
            self?.screenState.setFailure(messageID: messageID, message: message)
        }
    }

    @objc(clearFailedMessageID:)
    public func clearFailedMessageID(_ messageID: String) {
        onMain { [weak self] in
            self?.screenState.clearFailure(messageID: messageID)
        }
    }

    @objc(updateAudioMessageID:progress:duration:isPlaying:isLoading:)
    public func updateAudioMessageID(
        _ messageID: String?,
        progress: Double,
        duration: Double,
        isPlaying: Bool,
        isLoading: Bool
    ) {
        onMain { [weak self] in
            self?.screenState.updateAudio(
                messageID: messageID,
                progress: progress,
                duration: duration,
                isPlaying: isPlaying,
                isLoading: isLoading
            )
        }
    }

    @objc(setBottomNavigationClearance:)
    public func setBottomNavigationClearance(_ clearance: CGFloat) {
        onMain { [weak self] in
            self?.screenState.bottomNavigationClearance = 0
        }
    }

    @objc(setConversationBackgroundImage:)
    public func setConversationBackgroundImage(_ image: UIImage?) {
        onMain { [weak self] in
            self?.screenState.backgroundImage = image
        }
    }

    @objc(setReplyPreviewTitle:subtitle:)
    public func setReplyPreviewTitle(_ title: String, subtitle: String) {
        onMain { [weak self] in
            self?.screenState.setReplyPreview(title: title, subtitle: subtitle)
        }
    }

    @objc public func clearReplyPreview() {
        onMain { [weak self] in
            self?.screenState.clearReplyComposer()
        }
    }

    @objc public func focusComposer() {
        onMain { [weak self] in
            self?.screenState.composerState.isFocusedTrigger = true
        }
    }

    private func onMain(_ work: @escaping () -> Void) {
        if Thread.isMainThread {
            work()
        } else {
            DispatchQueue.main.async(execute: work)
        }
    }
}

// MARK: - Presentation State

final class PPMessagingScreenState: ObservableObject {
    @Published private(set) var messages: [PPMessagingMessageSnapshot] = []
    @Published var isLoading = true
    @Published var pendingAttachedOrderCard: PPMessagingOrderCard?
    @Published var initialLoadCompleted = false
    @Published var connectionInterrupted = false
    @Published var isLoadingOlder = false
    @Published var canLoadOlder = false
    @Published var isTyping = false
    @Published var conversationName = ""
    @Published var participantID = ""
    @Published var participantVerified = false
    @Published var participantRestricted = false
    @Published var participantPlan = ""
    @Published var providerRatingValue = 0.0
    @Published var providerReviewCount = 0
    @Published var presenceText = ""
    @Published var avatarURLString = ""
    @Published var isOnline = false
    @Published var lastActiveAt: Date?
    @Published var usesSupportLogo = false
    @Published var isModal = false
    @Published var isPinned = false
    @Published var isMuted = false
    @Published var isBinned = false
    @Published var isReported = false
    @Published var isBlockedByMe = false
    @Published var isConversationBlocked = false
    @Published var isSupportThread = false
    @Published var supportThreadID = ""
    @Published var supportDisplayName = ""
    @Published var supportStatus = ""
    @Published var assignedAgentName = ""
    @Published var contextType = ""
    @Published var contextID = ""
    @Published var contextSnapshot: NSDictionary = [:]

    private static let adoptionContextType = "adoption_application"
    var isAdoptionReview: Bool { contextType == Self.adoptionContextType }

    var adoptionApplicationID: String? {
        guard isAdoptionReview, !contextID.isEmpty, contextID != supportThreadID,
              contextID.utf16.count <= 200, !contextID.contains("/"),
              contextID != ".", contextID != "..",
              !(contextID.hasPrefix("__") && contextID.hasSuffix("__")) else { return nil }
        return contextID
    }

    @Published var bottomNavigationClearance: CGFloat = 0
    @Published var backgroundImage: UIImage?
    @Published private(set) var keyboardIsPresented = false
    @Published private(set) var keyboardExpansionRevision = 0
    @Published private(set) var messageRevision = 0
    @Published private(set) var latestAppendedCount = 0
    @Published private(set) var latestAppendContainsOutgoing = false
    @Published private(set) var unreadBoundaryMessageID: String?
    @Published private(set) var audioMessageID: String?
    @Published private(set) var audioProgress = 0.0
    @Published private(set) var audioDuration = 0.0
    @Published private(set) var audioPlaying = false
    @Published private(set) var audioLoading = false

    @Published var unsendingMessageIDs = Set<String>()
    @Published var attachedPhoto: UIImage?
    let composerState = PPNovaChatBarState()
    private(set) var composerReplyMessageID: String?

    private var failedMessages: [String: String] = [:]
    private var knownMessageIDs = Set<String>()
    private var awaitingSnapshot = Set<String>()
    // Rebuilt when a page arrives. Status-only replacements keep their index.
    private var indexByMessageID: [String: Int] = [:]

    func resetMessageDrafts() {
        attachedPhoto = nil
        unsendingMessageIDs.removeAll()
        clearReplyComposer()
        composerState.message = ""
        awaitingSnapshot.removeAll()
        indexByMessageID.removeAll()
        failedMessages.removeAll()
        knownMessageIDs.removeAll()
        messages.removeAll()
        didResolveUnreadBoundary = false
        unreadBoundaryMessageID = nil
    }
    private var requestedInitialUnreadCount = 0
    private var didResolveUnreadBoundary = false

    func apply(
        payloads: [[String: Any]],
        currentUserID: String,
        initialLoadCompleted: Bool,
        canLoadOlder: Bool,
        animated: Bool
    ) {
        // A read receipt or another user's message can arrive mid-upload.
        // Keep this thread's local rows until their own server documents appear.
        let previousLastID = messages.last(where: { !awaitingSnapshot.contains($0.id) })?.id
        let incomingIDs = payloads.compactMap { $0.ppString("id") }
        let incomingLastID = incomingIDs.last
        for id in incomingIDs where awaitingSnapshot.remove(id) != nil {
            failedMessages.removeValue(forKey: id)
        }

        // A confirmed outgoing server document is authoritative even if a
        // previous retry path already removed its awaitingSnapshot marker.
        let confirmedOutgoingIDs = payloads.compactMap { payload -> String? in
            guard let id = payload.ppString("id"),
                  payload.ppString("senderID") == currentUserID,
                  payload.ppInt("status") > 0 else { return nil }
            return id
        }
        for id in confirmedOutgoingIDs {
            awaitingSnapshot.remove(id)
            failedMessages.removeValue(forKey: id)
        }

        let localRows = messages.filter {
            awaitingSnapshot.contains($0.id) && $0.senderID == currentUserID
        }
        let isInitialApplication = knownMessageIDs.isEmpty && messages.isEmpty
        let isTailUpdate = previousLastID == nil || previousLastID != incomingLastID

        var appendedIDs = Set<String>()
        if let previousLastID,
           let previousIndex = incomingIDs.firstIndex(of: previousLastID),
           previousIndex + 1 < incomingIDs.count {
            appendedIDs = Set(incomingIDs[(previousIndex + 1)...])
        } else if previousLastID == nil && !isInitialApplication {
            appendedIDs = Set(incomingIDs)
        }

        appendedIDs.subtract(knownMessageIDs)
        let snapshots = payloads.map { payload -> PPMessagingMessageSnapshot in
            let messageID = payload.ppString("id") ?? "unknown-\(payload.count)"
            return PPMessagingMessageSnapshot(
                payload: payload,
                currentUserID: currentUserID,
                failureText: failedMessages[messageID],
                animatesEntrance: animated && isTailUpdate && appendedIDs.contains(messageID)
            )
        }

        let merged = localRows.isEmpty ? snapshots : (snapshots + localRows).sorted { $0.timestamp < $1.timestamp }
        indexByMessageID.removeAll(keepingCapacity: true)
        for (index, message) in merged.enumerated() { indexByMessageID[message.id] = index }
        messages = merged
        if let replyID = composerReplyMessageID, let source = message(withID: replyID) {
            if source.isDeleted {
                clearReplyComposer()
            } else {
                let preview = replyPreviewText(for: source)
                if composerState.replySubtitle != preview { composerState.replySubtitle = preview }
            }
        }
        self.initialLoadCompleted = initialLoadCompleted
        self.isLoading = !connectionInterrupted && !initialLoadCompleted && snapshots.isEmpty
        self.canLoadOlder = canLoadOlder
        if initialLoadCompleted {
            isLoadingOlder = false
        }

        latestAppendedCount = appendedIDs.count
        latestAppendContainsOutgoing = snapshots.contains {
            appendedIDs.contains($0.id) && $0.isOutgoing
        }
        knownMessageIDs.formUnion(incomingIDs)
        resolveUnreadBoundaryIfNeeded()
        messageRevision &+= 1
    }

    // Patch only rows still waiting on this exact path. Replaying a previous
    // page here could undo edits, restore unsent rows or move the scroll anchor.
    func applyStickerURLs(_ urls: [String: String]) {
        var updated = messages
        var changed = false
        for (index, row) in messages.enumerated() {
            guard row.kind == "sticker", !row.isDeleted, row.fileURLString.isEmpty,
                  let path = row.stickerStoragePath, let url = urls[path] else { continue }
            updated[index].fileURLString = url
            changed = true
        }
        if changed { messages = updated }
    }

    func markMessageUnsent(messageID: String) {
        if composerReplyMessageID == messageID { clearReplyComposer() }
        awaitingSnapshot.remove(messageID)
        failedMessages.removeValue(forKey: messageID)
        latestAppendedCount = 0
        messages = messages.map {
            guard $0.id == messageID else { return $0 }
            return $0.withUnsent()
        }
        messageRevision &+= 1
    }

    func setConnectionInterrupted(_ interrupted: Bool) {
        connectionInterrupted = interrupted
        if interrupted {
            isLoading = false
        } else if !initialLoadCompleted && messages.isEmpty {
            isLoading = true
        }
    }

    func configureConversation(
        name: String,
        status: String,
        avatarURLString: String,
        isOnline: Bool,
        usesSupportLogo: Bool,
        isModal: Bool,
        unreadCount: Int,
        isPinned: Bool,
        isMuted: Bool,
        isBinned: Bool,
        isReported: Bool,
        supportThread: Bool,
        supportThreadID: String,
        supportDisplayName: String,
        supportStatus: String,
        assignedAgentName: String = ""
    ) {
        conversationName = supportThread ? (Language.get("chat_header_support", alter: "Pure Pets Support") ?? "Pure Pets Support") : name
        participantID = ""
        participantVerified = false
        participantRestricted = false
        participantPlan = ""
        providerRatingValue = 0
        providerReviewCount = 0
        presenceText = status
        self.avatarURLString = avatarURLString
        self.isOnline = isOnline
        self.lastActiveAt = nil
        self.usesSupportLogo = usesSupportLogo
        self.isModal = isModal
        self.isPinned = isPinned
        self.isMuted = isMuted
        self.isBinned = isBinned
        self.isReported = isReported
        self.isBlockedByMe = false
        self.isConversationBlocked = false
        self.isSupportThread = supportThread
        self.supportThreadID = supportThreadID
        self.supportDisplayName = supportThread ? (Language.get("chat_header_support", alter: "Pure Pets Support") ?? "Pure Pets Support") : supportDisplayName
        self.supportStatus = supportStatus
        self.assignedAgentName = supportThread ? assignedAgentName : ""
        contextType = ""
        contextID = ""
        contextSnapshot = [:]
        if !didResolveUnreadBoundary {
            requestedInitialUnreadCount = max(0, unreadCount)
            resolveUnreadBoundaryIfNeeded()
        }
    }

    func configure(
        thread: ChatThreadModel,
        isModal: Bool,
        petAdContext: PetAd? = nil,
        accessoryContext: PetAccessory? = nil
    ) {
        let user = ChatThreadModel.resolveOtherUser(fromThread: thread) ?? thread.otherUser
        let isSupportThread = ChatThreadModel.isSupportThread(thread)
        let displayName: String = {
            if let bestName = user?.ppBestDisplayName(), !bestName.isEmpty {
                return bestName
            }
            if let userName = user?.userName, !userName.isEmpty {
                return userName
            }
            return NSLocalizedString(isSupportThread ? "chat_header_support" : "Chat", comment: "")
        }()
        let isOnline = user?.isOnline ?? false

        configureConversation(
            name: displayName,
            status: NSLocalizedString(isOnline ? "chat.online" : "chat.offline", comment: ""),
            avatarURLString: user?.userImageUrl?.absoluteString ?? "",
            isOnline: isOnline,
            usesSupportLogo: isSupportThread,
            isModal: isModal,
            unreadCount: max(0, thread.unreadCount),
            isPinned: thread.isPinned != 0,
            isMuted: thread.isMuted,
            isBinned: thread.isBinned,
            isReported: thread.isReportedByMe,
            supportThread: isSupportThread,
            supportThreadID: thread.id,
            supportDisplayName: thread.supportDisplayName,
            supportStatus: thread.supportStatus,
            assignedAgentName: thread.assignedAgentName
        )
        lastActiveAt = user?.lastSeen
        participantID = user?.id ?? ""
        participantVerified = user?.isVerified ?? false
        participantRestricted =
            (user?.isEffectivelyBlocked ?? false) ||
            (user?.isChatEffectivelyBlocked ?? false)
        isBlockedByMe = thread.isBlockedByMe
        isConversationBlocked = thread.isConversationBlocked
        participantPlan = user?.subscriptionPlan ?? ""
        providerRatingValue = user?.providerRatingValue ?? 0
        providerReviewCount = max(0, user?.providerReviewCount ?? 0)
        let launchApplicationID = thread.launchAdoptionApplicationID
        thread.launchAdoptionApplicationID = nil
        if let accessoryContext,
           !accessoryContext.accessoryID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            contextType = "accessory"
            contextID = accessoryContext.accessoryID
            contextSnapshot = Self.presentationSnapshot(for: accessoryContext)
        } else if let petAdContext,
           !petAdContext.adID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            contextType = "pet_ad"
            contextID = petAdContext.adID
            contextSnapshot = Self.presentationSnapshot(for: petAdContext)
        } else if isSupportThread {
            // The canonical support context identifies the customer. Only an
            // explicit launch from Community can supply a review for this visit.
            if let launchApplicationID {
                contextType = Self.adoptionContextType
                contextID = launchApplicationID.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        } else {
            var resolvedType = thread.contextType.trimmingCharacters(in: .whitespacesAndNewlines)
            var resolvedId = thread.contextId.trimmingCharacters(in: .whitespacesAndNewlines)
            if resolvedType.lowercased() == Self.adoptionContextType {
                // Even a malformed review must not inherit a cached listing.
                contextType = Self.adoptionContextType
                contextID = resolvedId
                return
            }
            var resolvedSnapshot = (thread.contextSnapshot as? NSDictionary) ?? [:]

            // If empty, direct_chat, or thread ID, check local cache fallback
            if (resolvedType.isEmpty || resolvedType == "direct_chat" || resolvedId.isEmpty || resolvedId == thread.id),
               let cached = PPMessagingContextCache.dictionary(for: thread.id) {
                if let type = cached["contextType"] as? String, !type.isEmpty {
                    resolvedType = type
                }
                if let cid = cached["contextId"] as? String, !cid.isEmpty {
                    resolvedId = cid
                }
                if let snap = cached["contextSnapshot"] as? NSDictionary, snap.count > 0 {
                    resolvedSnapshot = snap
                }
            }

            // If contextId is present and not thread.id, but type is empty or direct_chat, infer pet_ad
            if !resolvedId.isEmpty, resolvedId != thread.id, (resolvedType.isEmpty || resolvedType == "direct_chat") {
                resolvedType = "pet_ad"
            }

            contextType = resolvedType
            contextID = resolvedId
            contextSnapshot = resolvedSnapshot
        }
    }

    fileprivate static func presentationSnapshot(for accessory: PetAccessory) -> NSDictionary {
        let trimmedTitle = accessory.name
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback = Language.get("chat_header_accessory_title_fallback", alter: "chat_header_accessory_title_fallback")
            ?? NSLocalizedString("chat_header_accessory_title_fallback", comment: "")
        let title = trimmedTitle.isEmpty ? fallback : trimmedTitle
        let price = PPAccessoryViewerLegacyBridge.formattedPrice(for: accessory)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let stock = PPAccessoryViewerLegacyBridge.stockText(for: accessory)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let location = PPAccessoryViewerLegacyBridge.locationName(for: accessory)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let detail = [price, stock, location]
            .filter { !$0.isEmpty }
            .reduce(into: [String]()) { values, value in
                if !values.contains(value) { values.append(value) }
            }
            .joined(separator: " · ")
        let thumbnailURLString = accessory.imageURLsArray.first ?? ""

        return [
            "title": title,
            "detail": detail,
            "priceText": price,
            "stockText": stock,
            "availabilityText": stock,
            "thumbnailURLString": thumbnailURLString
        ]
    }

    fileprivate static func presentationSnapshot(for ad: PetAd) -> NSDictionary {
        let trimmedTitle = ad.adTitle?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let title = trimmedTitle.isEmpty
            ? (Language.get("pet_ad_viewer_title_fallback", alter: "pet_ad_viewer_title_fallback") ?? NSLocalizedString("pet_ad_viewer_title_fallback", comment: ""))
            : trimmedTitle
        let price = PPPetAdViewerLegacyBridge.formattedPrice(for: ad)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let location = PPPetAdViewerLegacyBridge.locationName(for: ad)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let availability = NSLocalizedString(
            ad.isSold ? "Sold" : "Available",
            comment: ""
        )
        let detail = [price, availability, location]
            .filter { !$0.isEmpty }
            .reduce(into: [String]()) { values, value in
                if !values.contains(value) { values.append(value) }
            }
            .joined(separator: " · ")
        var thumbnailURLString = PPPetAdMediaItem.items(from: ad)
            .compactMap(\.imageURL)
            .first ?? ""
        if thumbnailURLString.isEmpty, let firstURL = ad.imageURLs?.first, !firstURL.isEmpty {
            thumbnailURLString = firstURL
        }

        return [
            "title": title,
            "detail": detail,
            "priceText": price,
            "availabilityText": availability,
            "thumbnailURLString": thumbnailURLString
        ]
    }

    func message(withID messageID: String) -> PPMessagingMessageSnapshot? {
        guard let index = indexByMessageID[messageID], messages.indices.contains(index),
              messages[index].id == messageID else { return nil }
        return messages[index]
    }

    func isServerConfirmedOutgoingMessage(messageID: String) -> Bool {
        guard let existing = message(withID: messageID) else { return false }
        return existing.isOutgoing && !existing.isLocalPending && existing.status > 0
    }

    func beginReply(to message: PPMessagingMessageSnapshot) {
        composerReplyMessageID = message.id

        let senderName = message.isOutgoing
            ? (Language.get("chat_reply_sender_you", alter: "chat_reply_sender_you") ?? NSLocalizedString("chat_reply_sender_you", comment: ""))
            : (conversationName.isEmpty
                ? (Language.get("Chat", alter: "Chat") ?? NSLocalizedString("Chat", comment: ""))
                : conversationName)
        composerState.replyTitle = String(
            format: (Language.get("chat_replying_to_format", alter: "chat_replying_to_format") ?? NSLocalizedString("chat_replying_to_format", comment: "")),
            senderName
        )
        composerState.replySubtitle = replyPreviewText(for: message)
        composerState.isFocusedTrigger = true
    }

    func setReplyPreview(title: String, subtitle: String) {
        composerReplyMessageID = nil
        composerState.replyTitle = title
        composerState.replySubtitle = subtitle
    }

    func clearReplyComposer() {
        composerReplyMessageID = nil
        composerState.replyTitle = ""
        composerState.replySubtitle = ""
        composerState.isFocusedTrigger = false
    }

    func appendOptimisticText(
        messageID: String,
        text: String,
        senderID: String,
        replyToMessageID: String?,
        orderCard: [String: Any]? = nil
    ) {
        guard !messages.contains(where: { $0.id == messageID }) else { return }

        var payload: [String: Any] = [
            "id": messageID,
            "text": text,
            "senderID": senderID,
            "timestamp": Date(),
            "kind": "text",
            "status": 0,
            "isLocalPending": true,
            "isOutgoing": true
        ]
        if let replyToMessageID {
            payload["replyToMessageID"] = replyToMessageID
        }
        if let orderCard {
            payload["orderCard"] = orderCard
        }

        let snapshot = PPMessagingMessageSnapshot(
            payload: payload,
            currentUserID: senderID,
            failureText: nil,
            animatesEntrance: true
        )
        indexByMessageID[messageID] = messages.count
        messages.append(snapshot)
        awaitingSnapshot.insert(messageID)
        knownMessageIDs.insert(messageID)
        latestAppendedCount = 1
        latestAppendContainsOutgoing = true
        messageRevision &+= 1
    }

    func appendOptimisticSticker(
        messageID: String,
        sticker: PPChatSticker,
        senderID: String,
        replyToMessageID: String?
    ) {
        guard !messages.contains(where: { $0.id == messageID }) else { return }

        var payload: [String: Any] = [
            "id": messageID,
            "text": "",
            "senderID": senderID,
            "timestamp": Date(),
            "kind": "sticker",
            "status": 0,
            "fileURL": sticker.downloadURLString,
            "stickerStoragePath": sticker.storagePath,
            "isLocalPending": true,
            "isOutgoing": true
        ]
        if let replyToMessageID {
            payload["replyToMessageID"] = replyToMessageID
        }

        let snapshot = PPMessagingMessageSnapshot(
            payload: payload,
            currentUserID: senderID,
            failureText: nil,
            animatesEntrance: true
        )
        indexByMessageID[messageID] = messages.count
        messages.append(snapshot)
        awaitingSnapshot.insert(messageID)
        knownMessageIDs.insert(messageID)
        latestAppendedCount = 1
        latestAppendContainsOutgoing = true
        messageRevision &+= 1
    }

    func appendOptimisticImage(
        messageID: String,
        image: UIImage,
        caption: String,
        senderID: String,
        replyToMessageID: String?
    ) {
        guard !messages.contains(where: { $0.id == messageID }) else { return }

        var payload: [String: Any] = [
            "id": messageID,
            "text": caption,
            "senderID": senderID,
            "timestamp": Date(),
            "kind": "image",
            "isUploading": true,
            "status": 0,
            "localImage": image,
            "mediaWidth": Double(image.size.width),
            "mediaHeight": Double(image.size.height),
            "isLocalPending": true,
            "isOutgoing": true
        ]
        if let replyToMessageID {
            payload["replyToMessageID"] = replyToMessageID
        }

        let snapshot = PPMessagingMessageSnapshot(
            payload: payload,
            currentUserID: senderID,
            failureText: nil,
            animatesEntrance: true
        )
        indexByMessageID[messageID] = messages.count
        messages.append(snapshot)
        awaitingSnapshot.insert(messageID)
        knownMessageIDs.insert(messageID)
        latestAppendedCount = 1
        latestAppendContainsOutgoing = true
        messageRevision &+= 1
    }

    func appendOptimisticVideo(
        messageID: String,
        videoURL: URL,
        senderID: String,
        replyToMessageID: String?
    ) {
        guard !messages.contains(where: { $0.id == messageID }) else { return }

        var payload: [String: Any] = [
            "id": messageID,
            "text": "",
            "senderID": senderID,
            "timestamp": Date(),
            "kind": "video",
            "status": 0,
            "localVideoURL": videoURL,
            "isLocalPending": true,
            "isOutgoing": true
        ]
        if let replyToMessageID {
            payload["replyToMessageID"] = replyToMessageID
        }

        let snapshot = PPMessagingMessageSnapshot(
            payload: payload,
            currentUserID: senderID,
            failureText: nil,
            animatesEntrance: true
        )
        indexByMessageID[messageID] = messages.count
        messages.append(snapshot)
        awaitingSnapshot.insert(messageID)
        knownMessageIDs.insert(messageID)
        latestAppendedCount = 1
        latestAppendContainsOutgoing = true
        messageRevision &+= 1
    }

    func appendOptimisticAudio(
        messageID: String,
        duration: Double,
        senderID: String,
        replyToMessageID: String?
    ) {
        guard !messages.contains(where: { $0.id == messageID }) else { return }

        var payload: [String: Any] = [
            "id": messageID,
            "text": "",
            "senderID": senderID,
            "timestamp": Date(),
            "kind": "audio",
            "status": 0,
            "duration": duration,
            "mediaDuration": duration,
            "isLocalPending": true,
            "isOutgoing": true
        ]
        if let replyToMessageID {
            payload["replyToMessageID"] = replyToMessageID
        }

        let snapshot = PPMessagingMessageSnapshot(
            payload: payload,
            currentUserID: senderID,
            failureText: nil,
            animatesEntrance: true
        )
        indexByMessageID[messageID] = messages.count
        messages.append(snapshot)
        awaitingSnapshot.insert(messageID)
        knownMessageIDs.insert(messageID)
        latestAppendedCount = 1
        latestAppendContainsOutgoing = true
        messageRevision &+= 1
    }

    func updateImageProgress(messageID: String, progress: Double) {
        guard let index = indexByMessageID[messageID], messages.indices.contains(index),
              messages[index].id == messageID, messages[index].isUploading, messages[index].failureText == nil else { return }
        // Coalesce Storage callbacks without animating or scrolling the transcript.
        let value = min(max(progress, 0), 1)
        guard value == 1 || value - messages[index].transferProgress >= 0.025 else { return }
        messages[index] = messages[index].withImageProgress(value)
    }

    func markMessageSent(messageID: String) {
        latestAppendedCount = 0
        messages = messages.map {
            guard $0.id == messageID, !$0.isDeleted, $0.isLocalPending else { return $0 }
            return $0.withDelivery(status: max($0.status, 1), isLocalPending: false)
        }
        messageRevision &+= 1
    }

    func setFailure(messageID: String, message: String) {
        if let existing = self.message(withID: messageID),
           existing.isDeleted || (!existing.isLocalPending && existing.status > 0) { return }
        latestAppendedCount = 0
        failedMessages[messageID] = message
        messages = messages.map {
            guard $0.id == messageID else { return $0 }
            return $0.withFailure(message)
        }
        messageRevision &+= 1
    }

    func clearFailure(messageID: String) {
        latestAppendedCount = 0
        failedMessages.removeValue(forKey: messageID)
        messages = messages.map {
            guard $0.id == messageID else { return $0 }
            return $0.kind == "image" ? $0.withImageProgress(0) : $0.withFailure(nil)
        }
        messageRevision &+= 1
    }

    func updateAudio(
        messageID: String?,
        progress: Double,
        duration: Double,
        isPlaying: Bool,
        isLoading: Bool
    ) {
        audioMessageID = messageID
        audioProgress = min(max(progress, 0), 1)
        audioDuration = max(duration, 0)
        audioPlaying = isPlaying
        audioLoading = isLoading
    }

    func noteKeyboardExpansion() {
        keyboardExpansionRevision &+= 1
    }

    func setKeyboardPresented(_ presented: Bool) {
        guard keyboardIsPresented != presented else { return }
        keyboardIsPresented = presented
    }

    private func resolveUnreadBoundaryIfNeeded() {
        guard !didResolveUnreadBoundary,
              requestedInitialUnreadCount > 0,
              !messages.isEmpty else {
            return
        }
        let incoming = messages.filter { !$0.isOutgoing }
        guard !incoming.isEmpty else {
            didResolveUnreadBoundary = true
            return
        }
        let offset = min(requestedInitialUnreadCount, incoming.count)
        unreadBoundaryMessageID = incoming[incoming.count - offset].id
        didResolveUnreadBoundary = true
    }

    private func replyPreviewText(for message: PPMessagingMessageSnapshot) -> String {
        if message.isDeleted {
            return (Language.get("chat_message_unsent", alter: "chat_message_unsent") ?? NSLocalizedString("chat_message_unsent", comment: ""))
        }

        switch message.kind {
        case "image":
            if !message.text.isEmpty { return String(message.text.prefix(240)) }
            return (Language.get("chat_reply_image", alter: "chat_reply_image") ?? NSLocalizedString("chat_reply_image", comment: ""))
        case "video":
            return (Language.get("chat_reply_video", alter: "chat_reply_video") ?? NSLocalizedString("chat_reply_video", comment: ""))
        case "audio":
            return (Language.get("chat_reply_audio", alter: "chat_reply_audio") ?? NSLocalizedString("chat_reply_audio", comment: ""))
        case "sticker":
            return (Language.get("chat_reply_sticker", alter: "chat_reply_sticker") ?? NSLocalizedString("chat_reply_sticker", comment: ""))
        case "text":
            let text = message.text.trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty
                ? (Language.get("chat_reply_unavailable", alter: "chat_reply_unavailable") ?? NSLocalizedString("chat_reply_unavailable", comment: ""))
                : String(text.prefix(240))
        default:
            return (Language.get("chat_reply_unavailable", alter: "chat_reply_unavailable") ?? NSLocalizedString("chat_reply_unavailable", comment: ""))
        }
    }
}

struct PPMessagingOrderCard: Equatable, Hashable {
    let orderId: String
    let orderNumber: String
    let status: String
    let deliveryStatus: String
    let totalAmount: Double
    let currency: String
    let itemCount: Int
    let firstItemTitle: String
    let firstItemImageUrl: String

    init?(dictionary: [String: Any]?) {
        guard let map = dictionary else { return nil }
        let oid = (map["orderId"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !oid.isEmpty else { return nil }
        orderId = oid
        let num = (map["orderNumber"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        orderNumber = num.isEmpty ? oid : num
        status = (map["status"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        deliveryStatus = (map["deliveryStatus"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        totalAmount = (map["totalAmount"] as? NSNumber)?.doubleValue ?? (map["totalAmount"] as? Double ?? 0)
        let curr = (map["currency"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        currency = curr.isEmpty ? "QAR" : curr
        itemCount = max(0, (map["itemCount"] as? NSNumber)?.intValue ?? (map["itemCount"] as? Int ?? 0))
        firstItemTitle = (map["firstItemTitle"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        firstItemImageUrl = (map["firstItemImageUrl"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var asDictionary: [String: Any] {
        var dict: [String: Any] = [
            "orderId": orderId,
            "orderNumber": orderNumber,
            "status": status,
            "totalAmount": totalAmount,
            "currency": currency,
            "itemCount": itemCount
        ]
        if !deliveryStatus.isEmpty { dict["deliveryStatus"] = deliveryStatus }
        if !firstItemTitle.isEmpty { dict["firstItemTitle"] = firstItemTitle }
        if !firstItemImageUrl.isEmpty { dict["firstItemImageUrl"] = firstItemImageUrl }
        return dict
    }

    var formattedTotal: String {
        let isArabic = (Language.currentLanguageCode() ?? "ar").hasPrefix("ar")
        let currLabel = (currency.uppercased() == "QAR" && isArabic) ? "ر.ق" : currency
        return String(format: "%.2f %@", totalAmount, currLabel)
    }
}

struct PPMessagingMessageSnapshot: Identifiable {
    let id: String
    let text: String
    let senderID: String
    let timestamp: Date
    let kind: String
    let systemEvent: String
    let systemAgentName: String
    let status: Int
    fileprivate(set) var fileURLString: String
    let stickerStoragePath: String?
    let thumbnailURLString: String
    let localImage: UIImage?
    let thumbnailImage: UIImage?
    let duration: Double
    let mediaWidth: Double
    let mediaHeight: Double
    let waveformSamples: [Double]
    let isUploading: Bool
    let isLocalPending: Bool
    let transferProgress: Double
    let isDeleted: Bool
    let isEdited: Bool
    let editRevision: Int?
    let replyToMessageID: String?
    let orderCard: PPMessagingOrderCard?
    let isOutgoing: Bool
    let canUnsend: Bool
    let failureText: String?
    let animatesEntrance: Bool

    init(
        payload: [String: Any],
        currentUserID: String,
        failureText: String?,
        animatesEntrance: Bool
    ) {
        let fallbackID = [
            payload.ppString("senderID") ?? "",
            payload.ppString("kind") ?? "text",
            payload.ppString("text") ?? "",
            String(payload.ppDouble("duration")),
            String(payload.ppDouble("mediaWidth")),
            String(payload.ppDouble("mediaHeight"))
        ].joined(separator: "|")
        id = payload.ppString("id") ?? "unknown-\(fallbackID)"
        text = payload.ppString("text") ?? ""
        senderID = payload.ppString("senderID") ?? ""
        timestamp = payload["timestamp"] as? Date ?? Date()
        kind = payload.ppString("kind") ?? "text"
        systemEvent = payload.ppString("systemEvent") ?? ""
        systemAgentName = payload.ppString("systemAgentName") ?? ""
        status = payload.ppInt("status")
        fileURLString = payload.ppString("fileURL") ?? ""
        stickerStoragePath = kind == "sticker" ? payload.ppString("stickerStoragePath") : nil
        thumbnailURLString = payload.ppString("thumbnailURL") ?? ""
        localImage = payload["localImage"] as? UIImage
        thumbnailImage = payload["thumbnailImage"] as? UIImage
        duration = payload.ppDouble("duration")
        mediaWidth = payload.ppDouble("mediaWidth")
        mediaHeight = payload.ppDouble("mediaHeight")
        waveformSamples = (payload["waveformSamples"] as? [NSNumber])?.map(\.doubleValue) ?? []
        isUploading = payload.ppBool("isUploading")
        isLocalPending = payload.ppBool("isLocalPending")
        transferProgress = min(max(payload.ppDouble("transferProgress"), 0), 1)
        isDeleted = payload.ppBool("isDeleted")
        isEdited = payload.ppBool("isEdited") && !isDeleted
        editRevision = (payload["editRevision"] as? NSNumber)?.intValue
        replyToMessageID = payload.ppString("replyToMessageID")
        orderCard = isDeleted ? nil : PPMessagingOrderCard(dictionary: payload["orderCard"] as? [String: Any])
        isOutgoing = kind == "system" ? false : (payload.ppBool("isOutgoing") || senderID == currentUserID)
        canUnsend = payload.ppBool("canUnsend")
        self.failureText = failureText
        self.animatesEntrance = animatesEntrance
    }

    private init(
        copying source: Self,
        failureText: String?,
        status: Int? = nil,
        isLocalPending: Bool? = nil,
        imageProgress: Double? = nil,
        unsent: Bool = false
    ) {
        id = source.id
        text = unsent ? "" : source.text
        senderID = source.senderID
        timestamp = source.timestamp
        kind = unsent ? "text" : source.kind
        systemEvent = unsent ? "" : source.systemEvent
        systemAgentName = unsent ? "" : source.systemAgentName
        self.status = status ?? source.status
        fileURLString = unsent ? "" : source.fileURLString
        stickerStoragePath = unsent ? nil : source.stickerStoragePath
        thumbnailURLString = unsent ? "" : source.thumbnailURLString
        localImage = unsent ? nil : source.localImage
        thumbnailImage = unsent ? nil : source.thumbnailImage
        duration = unsent ? 0 : source.duration
        mediaWidth = unsent ? 0 : source.mediaWidth
        mediaHeight = unsent ? 0 : source.mediaHeight
        waveformSamples = unsent ? [] : source.waveformSamples
        isUploading = !unsent && failureText == nil && isLocalPending != false &&
            (imageProgress != nil || source.isUploading)
        self.isLocalPending = unsent ? false : (isLocalPending ?? source.isLocalPending)
        transferProgress = unsent ? 0 : (imageProgress ?? source.transferProgress)
        isDeleted = unsent || source.isDeleted
        isEdited = !isDeleted && source.isEdited
        editRevision = isDeleted ? nil : source.editRevision
        replyToMessageID = unsent ? nil : source.replyToMessageID
        orderCard = unsent ? nil : source.orderCard
        isOutgoing = source.isOutgoing
        canUnsend = unsent ? false : source.canUnsend
        self.failureText = unsent ? nil : failureText
        animatesEntrance = false
    }

    func withImageProgress(_ progress: Double) -> Self {
        Self(copying: self, failureText: nil, imageProgress: progress)
    }

    func withFailure(_ failureText: String?) -> Self {
        Self(copying: self, failureText: failureText)
    }

    func withDelivery(status: Int, isLocalPending: Bool) -> Self {
        Self(
            copying: self,
            failureText: failureText,
            status: status,
            isLocalPending: isLocalPending
        )
    }

    var mediaURL: URL? {
        guard !fileURLString.isEmpty else { return nil }
        return URL(string: fileURLString)
    }

    var thumbnailURL: URL? {
        guard !thumbnailURLString.isEmpty else { return nil }
        return URL(string: thumbnailURLString)
    }

    var isSystemMessage: Bool {
        kind == "system"
    }

    var isMedia: Bool {
        kind == "image" || kind == "video" || kind == "sticker"
    }

    func withUnsent() -> Self {
        Self(
            copying: self,
            failureText: nil,
            unsent: true
        )
    }

    var canReply: Bool {
        !isSystemMessage && !id.isEmpty && id.utf16.count <= 128 && !id.hasPrefix("unknown-") && !isDeleted &&
            !isUploading && !isLocalPending && failureText == nil
    }

    func isEditEligible(at now: Date) -> Bool {
        // Old servers do not supply a revision. Never offer a dead Edit action.
        guard let editRevision, editRevision >= 0, editRevision < Int.max,
              kind == "text" || kind == "image" else { return false }
        return isUnsendEligible(at: now)
    }

    func isUnsendEligible(at now: Date) -> Bool {
        guard !isSystemMessage, canUnsend, isOutgoing, !isDeleted, !isUploading, !isLocalPending,
              failureText == nil, !id.isEmpty, !id.hasPrefix("unknown-") else { return false }
        let age = now.timeIntervalSince(timestamp)
        return age <= PPMessagingUnsendPolicy.window &&
            age >= -PPMessagingUnsendPolicy.clockSkewTolerance
    }
}

private extension Dictionary where Key == String, Value == Any {
    func ppString(_ key: String) -> String? {
        let value = self[key]
        guard !(value is NSNull) else { return nil }
        return value as? String
    }

    func ppBool(_ key: String) -> Bool {
        if let value = self[key] as? Bool { return value }
        return (self[key] as? NSNumber)?.boolValue ?? false
    }

    func ppInt(_ key: String) -> Int {
        if let value = self[key] as? Int { return value }
        return (self[key] as? NSNumber)?.intValue ?? 0
    }

    func ppDouble(_ key: String) -> Double {
        if let value = self[key] as? Double { return value }
        return (self[key] as? NSNumber)?.doubleValue ?? 0
    }
}

// MARK: - Action Relay

final class PPMessagingActionRelay {
    weak var delegate: PPMessagingSwiftUIHostControllerDelegate?
    var onSendText: ((String) -> Void)?
    var onSendPhoto: ((UIImage, String) -> Bool)?
    var onEdit: ((PPMessagingMessageSnapshot, String, @escaping (Bool) -> Void) -> Void)?
    var onSendAudio: ((URL, Double) -> Void)?
    var onCameraTap: (() -> Void)?
    var onVideoTap: (() -> Void)?
    var onContactTap: (() -> Void)?
    var onStickerSelected: ((PPChatSticker, String, @escaping (Result<Void, Error>) -> Void) -> Void)?
    var onContextRequested: ((String?) -> Void)?
    var onActionRequested: ((PPMessagingAction, String?) -> Void)?
    var onOpenOrder: ((String) -> Void)?
    var onSendPendingOrderCard: (() -> Void)?
    var onRemovePendingOrderCard: (() -> Void)?

    func sendText(_ text: String) {
        if let delegate {
            delegate.messagingHostDidSendText(text)
        } else {
            onSendText?(text)
        }
    }

    func sendAudio(url: URL, duration: Double) {
        if let onSendAudio {
            onSendAudio(url, duration)
        } else {
            delegate?.messagingHostDidSendAudio(url, duration: duration)
        }
    }

    func tapCamera() {
        if let onCameraTap {
            onCameraTap()
        } else {
            delegate?.messagingHostDidTapPhoto()
        }
    }

    func tapVideo() {
        if let onVideoTap {
            onVideoTap()
        } else {
            delegate?.messagingHostDidTapVideo()
        }
    }

    func tapContact() {
        if let delegate {
            delegate.messagingHostDidTapContact()
        } else {
            onContactTap?()
        }
    }

    func selectSticker(_ sticker: PPChatSticker) {
        selectSticker(sticker, messageID: UUID().uuidString) { _ in }
    }

    func selectSticker(
        _ sticker: PPChatSticker,
        messageID: String,
        completion: @escaping (Result<Void, Error>) -> Void
    ) {
        // Only the transport callback can confirm a sticker send. The legacy
        // delegate has no completion and must not acknowledge a send early.
        guard let onStickerSelected else {
            completion(.failure(PPMessagingStickerSendError.handlerUnavailable))
            return
        }
        onStickerSelected(sticker, messageID, completion)
    }

    func request(_ action: PPMessagingAction, messageID: String? = nil) {
        if action == .context {
            onContextRequested?(messageID)
            return
        }
        if let delegate {
            delegate.messagingHostDidRequestAction(action.rawValue, messageID: messageID)
        } else {
            onActionRequested?(action, messageID)
        }
    }
}

enum PPMessagingAction: String {
    case close
    case more
    case profile
    case context
    case pin
    case mute
    case background
    case report
    case bin
    case loadOlder
    case retryConnection
    case reply
    case copy
    case unsend
    case retryMessage
    case saveMedia
    case audioToggle
    case replyUnavailable
    case composerCancelledReply
}

private enum PPMessagingUnsendPolicy {
    static let window: TimeInterval = 15 * 60
    static let clockSkewTolerance: TimeInterval = 5 * 60
}

private enum PPMessagingSupportContextFormatter {
    static func statusText(_ rawStatus: String) -> String {
        let key: String
        switch rawStatus.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "waiting_for_agent":
            key = "chat_support_context_status_waiting_for_agent"
        case "waiting_for_provider":
            key = "chat_support_context_status_waiting_for_provider"
        case "active":
            key = "chat_support_context_status_active"
        case "resolved":
            key = "chat_support_context_status_resolved"
        case "closed":
            key = "chat_support_context_status_closed"
        default:
            key = "chat_support_context_status_unavailable"
        }
        return NSLocalizedString(key, comment: "")
    }

    static func detailsMessage(status: String) -> String {
        String(
            format: (Language.get("chat_support_context_detail_format", alter: "chat_support_context_detail_format") ?? NSLocalizedString("chat_support_context_detail_format", comment: "")),
            statusText(status)
        )
    }
}

// MARK: - Conversation Report

@MainActor
private final class PPMessagingReportSession: ObservableObject {
    enum Phase { case draft, sending, retry, received, duplicate, unavailable }

    static let limit = 600
    let threadID: String
    let uid: String
    weak var controller: UIViewController?
    private var authHandle: AuthStateDidChangeListenerHandle?
    @Published var phase: Phase = .draft {
        didSet { controller?.isModalInPresentation = phase == .sending }
    }

    var canEdit: Bool { phase == .draft || phase == .retry }

    init(threadID: String, uid: String) {
        self.threadID = threadID
        self.uid = uid
        authHandle = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            guard user?.uid != uid else { return }
            DispatchQueue.main.async { [weak self] in self?.invalidate() }
        }
    }

    deinit {
        if let authHandle { Auth.auth().removeStateDidChangeListener(authHandle) }
    }

    func matches(_ thread: ChatThreadModel) -> Bool {
        controller?.isBeingDismissed == false && thread.id == threadID && Auth.auth().currentUser?.uid == uid &&
            !thread.supportThread && !ChatThreadModel.isSupportThread(thread)
    }

    func invalidate() {
        let presented = controller
        controller = nil
        presented?.dismiss(animated: false)
    }
}

@MainActor
private struct PPMessagingReportSheet: View {
    private enum Reason: String, CaseIterable {
        case spam = "chat.report.reason.spam"
        case fraud = "chat.report.reason.fraud"
        case harassment = "chat.report.reason.harassment"
        case other = "chat.report.reason.other"
    }

    private enum Focus: Hashable { case details, error, receipt }

    @ObservedObject var report: PPMessagingReportSession
    let conversationName: String
    let onSubmit: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var editorHeight: CGFloat = 72
    @State private var selected: Reason?
    @State private var details = ""
    @FocusState private var editing: Bool
    @AccessibilityFocusState private var focus: Focus?

    init(report: PPMessagingReportSession, conversationName: String, onSubmit: @escaping (String) -> Void) {
        self.report = report
        self.conversationName = conversationName
        self.onSubmit = onSubmit
    }

    // The callable accepts one text field. Count exactly what will be sent,
    // including the localized reason and its separator, without cutting a draft.
    private var reason: String {
        let title = selected.map { localized($0.rawValue) } ?? ""
        let note = details.trimmingCharacters(in: .whitespacesAndNewlines)
        return [title, note].filter { !$0.isEmpty }.joined(separator: "\n")
    }

    private var isTooLong: Bool { reason.utf16.count > PPMessagingReportSession.limit }
    private var sending: Bool { report.phase == .sending }
    private var finished: Bool { !report.canEdit && !sending }
    private var inlineAction: Bool {
        dynamicTypeSize.isAccessibilitySize || verticalSizeClass == .compact
    }

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: PPSpace.md) {
                    header
                    if finished {
                        outcome.id(Focus.receipt)
                    } else {
                        question
                        reasons
                        detailsField.id(Focus.details)
                        scope
                        if report.phase == .retry {
                            Text(localized("chat.report.failed"))
                                .font(.ppBeirutiSemiBold(size: 16, relativeTo: .body))
                                .foregroundStyle(Color.ppAccentText)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityFocused($focus, equals: .error)
                                .id(Focus.error)
                        }
                    }
                    if inlineAction { primaryAction }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(PPSpace.base)
            }
            .onChange(of: editing) { focused in
                if focused { scroll.scrollTo(Focus.details, anchor: .center) }
            }
            .onChange(of: report.phase) { phase in
                if phase == .sending {
                    UIAccessibility.post(notification: .announcement, argument: localized("chat.report.sending"))
                } else {
                    let destination: Focus = phase == .retry ? .error : .receipt
                    scroll.scrollTo(destination, anchor: .center)
                    focus = destination
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if editing || !inlineAction {
                HStack(spacing: PPSpace.md) {
                    if editing {
                        if inlineAction { Spacer() }
                        Button {
                            editing = false
                        } label: {
                            Image(systemName: "keyboard.chevron.compact.down")
                                .font(.system(size: 20, weight: .medium))
                                .frame(width: 44, height: 44)
                        }
                        .accessibilityLabel(localized("chat.report.hideKeyboard"))
                    }
                    if !inlineAction { primaryAction }
                }
                .padding(.horizontal, PPSpace.base)
                .padding(.vertical, editing ? PPSpace.xs : PPSpace.md)
                .background(Color.ppSurface)
                .overlay(alignment: .top) { Divider() }
            }
        }
        .foregroundStyle(PPMessagingPalette.primaryText)
        .background(Color.ppBackground.ignoresSafeArea())
        .tint(Color.ppAccentText)
        .interactiveDismissDisabled(sending || (!finished && !details.isEmpty))
        .transaction { if reduceMotion { $0.disablesAnimations = true } }
        .accessibilityIdentifier("pp.messaging.report")
    }

    private var header: some View {
        HStack(spacing: PPSpace.md) {
            if !finished {
                PPSheetBackButton {
                    guard !sending else { return }
                    dismiss()
                }
                .disabled(sending)
                .accessibilityLabel(localized("chat.cancel"))
            }
            VStack(spacing: PPSpace.xxs) {
                Text(localized("chat.report.sheet.title"))
                    .font(.ppBeirutiBold(size: 18, relativeTo: .headline))
                if !conversationName.isEmpty {
                    Text(verbatim: conversationName)
                        .font(.ppBeirutiMedium(size: 15, relativeTo: .subheadline))
                        .foregroundStyle(PPMessagingPalette.secondaryText)
                        .environment(\.layoutDirection, PurePetsMessageTextDirection.resolve(conversationName, fallback: layoutDirection))
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            if !finished && !dynamicTypeSize.isAccessibilitySize {
                Color.clear.frame(width: 44, height: 1).accessibilityHidden(true)
            }
        }
    }

    private var question: some View {
        HStack(spacing: PPSpace.md) {
            Text(localized("chat.report.sheet.question"))
                .font(.ppBeirutiBold(size: 28, relativeTo: .title))
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            Image(systemName: "bubble.left").accessibilityHidden(true)
        }
        .padding(.top, PPSpace.sm)
    }

    private var reasons: some View {
        VStack(spacing: 0) {
            ForEach(Reason.allCases, id: \.self) { item in
                if item != .spam { Divider() }
                let checked = selected == item
                Button {
                    guard report.canEdit else { return }
                    editing = false
                    selected = item
                } label: {
                    HStack(spacing: PPSpace.md) {
                        Text(localized(item.rawValue))
                            .font(checked ? .ppBeirutiBold(size: 18, relativeTo: .body)
                                          : .ppBeirutiMedium(size: 18, relativeTo: .body))
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Image(systemName: checked ? "checkmark" : "circle")
                            .font(.system(size: 17, weight: checked ? .bold : .medium))
                            .frame(width: 22)
                            .accessibilityHidden(true)
                    }
                    .foregroundStyle(checked ? Color.ppAccentText : PPMessagingPalette.primaryText)
                    .padding(.vertical, PPSpace.sm)
                    .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(checked ? .isSelected : [])
                .accessibilityIdentifier(item.rawValue)
            }
        }
        .padding(.horizontal, PPSpace.base)
        .padding(.vertical, PPSpace.xs)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous))
        .disabled(sending)
    }

    private var detailsField: some View {
        VStack(alignment: .leading, spacing: PPSpace.xs) {
            Text(localized("chat.report.details"))
                .font(.ppBeirutiSemiBold(size: 15, relativeTo: .subheadline))
                .foregroundStyle(PPMessagingPalette.secondaryText)
                .accessibilityHidden(true)
            detailsEditor
                .font(.ppBeirutiRegular(size: 18, relativeTo: .body))
                .environment(\.layoutDirection, PurePetsMessageTextDirection.resolve(details, fallback: layoutDirection))
                .focused($editing)
                .frame(height: editorHeight)
                .disabled(sending)
                .accessibilityLabel(localized("chat.report.details"))
                .accessibilityIdentifier("pp.messaging.report.details")
            Text(ppMessagingFormat(localized("chat.report.counter"),
                                   reason.utf16.count.formatted(.number.locale(locale)),
                                   PPMessagingReportSession.limit.formatted(.number.locale(locale))))
                .font(.ppBeirutiMedium(size: 14, relativeTo: .footnote))
                .foregroundStyle(isTooLong ? Color.ppAccentText : PPMessagingPalette.secondaryText)
                .frame(maxWidth: .infinity, alignment: .trailing)
            if isTooLong {
                Text(localized("chat.report.overLimit"))
                    .font(.ppBeirutiSemiBold(size: 15, relativeTo: .subheadline))
                    .foregroundStyle(Color.ppAccentText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, PPSpace.base)
        .padding(.vertical, PPSpace.md)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous))
        .overlay {
            if editing || isTooLong {
                RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous)
                    .strokeBorder(Color.ppAccentText, lineWidth: 1)
                    .allowsHitTesting(false)
            }
        }
    }

    @ViewBuilder
    private var detailsEditor: some View {
        if #available(iOS 16.0, *) {
            TextEditor(text: $details).scrollContentBackground(.hidden)
        } else {
            TextEditor(text: $details)
        }
    }

    private var scope: some View {
        Text(localized("chat.report.scope"))
            .font(.ppBeirutiMedium(size: 16, relativeTo: .subheadline))
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, PPSpace.md)
            .padding(.horizontal, PPSpace.base)
            .background(Color.ppSurfaceOverlay)
            .overlay(alignment: .leading) { Color.ppAccentText.frame(width: 3) }
            .clipShape(RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous))
    }

    private var outcome: some View {
        let unavailable = report.phase == .unavailable
        let duplicate = report.phase == .duplicate
        return VStack(alignment: .leading, spacing: PPSpace.md) {
            Image(systemName: unavailable ? "exclamationmark.bubble" : "checkmark.circle")
                .font(.title)
                .foregroundStyle(Color.ppAccentText)
                .accessibilityHidden(true)
            Text(localized(unavailable ? "chat.report.unavailable" :
                            duplicate ? "chat.report.already" : "chat.report.received"))
                .font(.ppBeirutiBold(size: 26, relativeTo: .title2))
            if !unavailable {
                Text(localized(duplicate ? "chat.report.duplicate.detail" : "chat.report.received.detail"))
                    .font(.ppBeirutiRegular(size: 18, relativeTo: .body))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(PPSpace.lg)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityFocused($focus, equals: .receipt)
    }

    private var primaryAction: some View {
        let enabled = finished || (report.canEdit && selected != nil && !isTooLong)
        let key = finished ? "Done" : sending ? "chat.report.sending" :
            report.phase == .retry ? "Retry" : "chat.report.send"
        return Button {
            guard enabled else { return }
            editing = false
            if finished { dismiss() } else { onSubmit(reason) }
        } label: {
            HStack(spacing: PPSpace.sm) {
                if sending && !reduceMotion {
                    ProgressView().tint(.white).accessibilityHidden(true)
                }
                Text(localized(key))
                    .font(.ppBeirutiBold(size: 18, relativeTo: .headline))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(enabled || sending ? Color.white : PPMessagingPalette.secondaryText)
            .padding(PPSpace.sm)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(enabled || sending ? Color.ppPrimary : Color.ppSurfaceOverlay,
                        in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityIdentifier("pp.messaging.report.action")
    }

    private func localized(_ key: String) -> String {
        Language.get(key, alter: key) ?? NSLocalizedString(key, comment: "")
    }
}

// MARK: - Conversation Actions Sheet

private struct PPMessagingConversationActionsSheet: View {
    let title: String
    let conversationName: String
    let isPinned: Bool
    let isMuted: Bool
    let isBinned: Bool
    let isReported: Bool
    let isBlockedByMe: Bool
    let isConversationBlocked: Bool
    let onPin: (() -> Void)?
    let onMute: () -> Void
    let onBackground: (() -> Void)?
    let onReport: (() -> Void)?
    let onBlock: (() -> Void)?
    let onBin: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            PPMessagingPalette.canvas

            if allowsAmbientDetail {
                RadialGradient(
                    colors: [PPMessagingPalette.canvasWarmField, .clear],
                    center: .topTrailing,
                    startRadius: 0,
                    endRadius: 310
                )

                RadialGradient(
                    colors: [PPMessagingPalette.canvasSignalField, .clear],
                    center: .bottomLeading,
                    startRadius: 20,
                    endRadius: 360
                )
            }

            VStack(spacing: 0) {
                Capsule(style: .continuous)
                    .fill(PPMessagingPalette.secondaryText.opacity(0.24))
                    .frame(width: 36, height: 5)
                    .padding(.top, 9)
                    .padding(.bottom, 12)
                    .accessibilityHidden(true)

                sheetHeader

                ScrollView {
                    VStack(spacing: 16) {
                        settingsGroup
                        safetyGroup
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
                    .padding(.bottom, 28)
                }
                .messagingScrollIndicatorsHidden()
            }
        }
        .messagingPresentationBackgroundClear()
        .accessibilityIdentifier("pp.messaging.conversation-actions")
    }

    private var allowsAmbientDetail: Bool {
        !reduceTransparency && colorSchemeContrast == .standard
    }

    private var sheetHeader: some View {
        HStack(spacing: 14) {
            PPSheetBackButton { dismiss() }
                .accessibilityLabel(localized("Close"))
            identityMark

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(Font.ppBeirutiBold(size: 23, relativeTo: .title2))
                    .foregroundStyle(PPMessagingPalette.primaryText)

                if !conversationName.isEmpty {
                    Text(conversationName)
                        .font(Font.ppBeirutiRegular(size: 13.5, relativeTo: .subheadline))
                        .foregroundStyle(PPMessagingPalette.secondaryText)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 10)
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 5)
    }

    private var identityMark: some View {
        ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [
                            PPMessagingPalette.highlight.opacity(0.20),
                            PPMessagingPalette.controlSurface
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            Circle()
                .strokeBorder(PPMessagingPalette.highlight.opacity(0.24), lineWidth: 0.8)

            Text(conversationInitials)
                .font(Font.ppBeirutiBold(size: 16, relativeTo: .headline))
                .foregroundStyle(PPMessagingPalette.primaryText)
        }
        .frame(width: 48, height: 48)
        .shadow(
            color: PPMessagingPalette.shadow.opacity(colorScheme == .dark ? 0.34 : 0.14),
            radius: 7,
            y: 3
        )
        .accessibilityHidden(true)
    }

    private var settingsGroup: some View {
        actionGroup {
            actionRow(
                title: localized("chat.pin"),
                systemName: "pin.fill",
                disabledSystemName: isPinned ? "checkmark" : "lock.fill",
                showsUnavailableReason: !isPinned,
                accessibilityValue: isPinned
                    ? localized("chat.action.completed")
                    : nil,
                action: isPinned ? nil : onPin
            )

            groupDivider

            actionRow(
                title: localized(isMuted ? "chat.unmute" : "chat.mute"),
                systemName: isMuted ? "bell.fill" : "bell.slash.fill",
                action: onMute
            )

            groupDivider

            actionRow(
                title: localized("chat.background"),
                systemName: "photo.on.rectangle.angled",
                action: onBackground
            )
        }
    }

    private var safetyGroup: some View {
        actionGroup {
            actionRow(
                title: localized(isReported ? "chat.reported" : "chat.report"),
                systemName: isReported ? "checkmark.shield.fill" : "exclamationmark.bubble.fill",
                disabledSystemName: isReported ? "checkmark" : "lock.fill",
                showsUnavailableReason: !isReported,
                accessibilityValue: isReported
                    ? localized("chat.action.completed")
                    : nil,
                dismissBeforeAction: false,
                action: onReport
            )

            if let onBlock {
                groupDivider

                actionRow(
                    title: localized(isBlockedByMe ? "chat.unblock" : "chat.block"),
                    systemName: isBlockedByMe ? "hand.raised.slash.fill" : "hand.raised.fill",
                    role: isBlockedByMe ? nil : .destructive, accessibilityValue: isConversationBlocked
                    ? localized("chat.blocked.state")
                    : nil,
                    action: onBlock
                )
            }

            groupDivider

            actionRow(
                title: localized(isBinned ? "chat.unbin" : "chat.bin"),
                systemName: isBinned ? "tray.and.arrow.up.fill" : "archivebox.fill",
                role: .destructive,
                action: onBin
            )
        }
    }

    private func actionGroup<Content: View>(
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(spacing: 0, content: content)
            .padding(4)
            .background(
                PPMessagingPalette.sheetSurface,
                in: RoundedRectangle(cornerRadius: 25, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 25, style: .continuous)
                    .strokeBorder(PPMessagingPalette.controlStroke, lineWidth: 0.8)
            }
            .shadow(
                color: PPMessagingPalette.shadow.opacity(colorScheme == .dark ? 0.30 : 0.11),
                radius: 14,
                y: 7
            )
    }

    private var groupDivider: some View {
        Rectangle()
            .fill(PPMessagingPalette.hairline)
            .frame(height: 0.5)
            .padding(.leading, 66)
            .accessibilityHidden(true)
    }

    private func actionRow(
        title: String,
        systemName: String,
        role: ButtonRole? = nil,
        disabledSystemName: String = "lock.fill",
        showsUnavailableReason: Bool = true,
        accessibilityValue: String? = nil,
        dismissBeforeAction: Bool = true,
        action: (() -> Void)?
    ) -> some View {
        let isEnabled = action != nil
        let tint = role == .destructive
            ? PPMessagingPalette.failure
            : PPMessagingPalette.highlight

        return Button(role: role) {
            guard let action else { return }
            if !dismissBeforeAction {
                // Report presents another sheet in the UIKit dismissal completion.
                action()
                return
            }
            dismiss()
            DispatchQueue.main.asyncAfter(
                deadline: .now() + (reduceMotion ? 0.05 : 0.22),
                execute: action
            )
        } label: {
            HStack(spacing: 13) {
                Image(systemName: systemName)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(isEnabled ? tint : PPMessagingPalette.secondaryText)
                    .frame(width: 42, height: 42)
                    .background(
                        tint.opacity(isEnabled ? 0.10 : 0.035),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(tint.opacity(isEnabled ? 0.14 : 0.05), lineWidth: 0.7)
                    }
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(Font.ppBeirutiSemiBold(size: 16, relativeTo: .body))
                        .foregroundStyle(
                            role == .destructive && isEnabled
                                ? PPMessagingPalette.failure
                                : PPMessagingPalette.primaryText
                        )

                    if !isEnabled && showsUnavailableReason {
                        Text(localized("chat.action.unavailable"))
                            .font(Font.ppBeirutiRegular(size: 11.5, relativeTo: .caption))
                            .foregroundStyle(PPMessagingPalette.secondaryText)
                            .lineLimit(2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: isEnabled ? "chevron.forward" : disabledSystemName)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(PPMessagingPalette.secondaryText)
                    .frame(width: 28, height: 28)
                    .background(PPMessagingPalette.controlSurface, in: Circle())
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .frame(minHeight: 60)
            .contentShape(Rectangle())
        }
        .buttonStyle(PPMessagingPressButtonStyle())
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.62)
        .accessibilityHint(
            !isEnabled && showsUnavailableReason
                ? localized("chat.action.unavailable")
                : ""
        )
        .accessibilityValue(Text(accessibilityValue ?? ""))
    }

    private var conversationInitials: String {
        let value = conversationName
            .split(separator: " ")
            .prefix(2)
            .compactMap(\.first)
            .map(String.init)
            .joined()
        return value.isEmpty ? "P" : value.uppercased()
    }

    private func localized(_ key: String) -> String {
        Language.get(key, alter: key) ?? NSLocalizedString(key, comment: "")
    }
}

// MARK: - Screen

struct PPMessagingHeaderHeightPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

private struct PPMessagingHeaderDetailsHeightPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}


enum PPMessagingScrollID: Hashable {
    case top
    case typing
    case bottom
    case unreadBoundary
}

enum PPMessagingReplyGestureMetrics {
    static let axisBias: CGFloat = 1.15
    static let commitThreshold: CGFloat = 56
    static let maximumOffset: CGFloat = 72
}

struct PPMessagingReplyPanTarget {
    let messageID: String
    let isOutgoing: Bool
    let frame: CGRect
}

struct PPMessagingTranscriptReplyPanGesture: UIViewRepresentable {
    let targets: [PPMessagingReplyPanTarget]
    let axisBias: CGFloat
    let onChanged: (PPMessagingReplyPanTarget, CGFloat, CGFloat) -> Void
    let onEnded: (PPMessagingReplyPanTarget, CGFloat, CGFloat) -> Void
    let onCancelled: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> AnchorView {
        let view = AnchorView()
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        view.coordinator = context.coordinator
        context.coordinator.anchorView = view
        return view
    }

    func updateUIView(_ uiView: AnchorView, context: Context) {
        context.coordinator.update(
            targets: targets,
            axisBias: axisBias,
            onChanged: onChanged,
            onEnded: onEnded,
            onCancelled: onCancelled
        )
        context.coordinator.attachIfNeeded(to: uiView.window)
    }

    static func dismantleUIView(_ uiView: AnchorView, coordinator: Coordinator) {
        uiView.coordinator = nil
        coordinator.detach()
    }

    final class AnchorView: UIView {
        weak var coordinator: Coordinator?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            coordinator?.attachIfNeeded(to: window)
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        weak var anchorView: AnchorView?
        private var targets: [PPMessagingReplyPanTarget] = []
        private var axisBias: CGFloat = PPMessagingReplyGestureMetrics.axisBias
        private var activeTarget: PPMessagingReplyPanTarget?
        private var onChanged: (
            (PPMessagingReplyPanTarget, CGFloat, CGFloat) -> Void
        )?
        private var onEnded: (
            (PPMessagingReplyPanTarget, CGFloat, CGFloat) -> Void
        )?
        private var onCancelled: (() -> Void)?

        private lazy var panGesture: UIPanGestureRecognizer = {
            let gesture = UIPanGestureRecognizer(
                target: self,
                action: #selector(handlePan(_:))
            )
            gesture.delegate = self
            gesture.maximumNumberOfTouches = 1
            gesture.cancelsTouchesInView = false
            return gesture
        }()

        func update(
            targets: [PPMessagingReplyPanTarget],
            axisBias: CGFloat,
            onChanged: @escaping (
                PPMessagingReplyPanTarget,
                CGFloat,
                CGFloat
            ) -> Void,
            onEnded: @escaping (
                PPMessagingReplyPanTarget,
                CGFloat,
                CGFloat
            ) -> Void,
            onCancelled: @escaping () -> Void
        ) {
            self.targets = targets
            self.axisBias = max(axisBias, 1)
            self.onChanged = onChanged
            self.onEnded = onEnded
            self.onCancelled = onCancelled

            if let activeTarget,
               !targets.contains(where: { $0.messageID == activeTarget.messageID }) {
                cancelActiveGesture()
            }
        }

        func attachIfNeeded(to window: UIWindow?) {
            guard panGesture.view !== window else { return }
            detach()
            guard let window else { return }
            window.addGestureRecognizer(panGesture)
        }

        func detach() {
            if activeTarget != nil {
                cancelActiveGesture()
            }
            panGesture.view?.removeGestureRecognizer(panGesture)
        }

        func gestureRecognizerShouldBegin(
            _ gestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            guard gestureRecognizer === panGesture,
                  let anchorView else { return false }
            let location = panGesture.location(in: anchorView)
            guard let target = targets.last(where: { $0.frame.contains(location) }) else {
                return false
            }

            let velocity = panGesture.velocity(in: anchorView)
            let directionalVelocity = target.isOutgoing ? -velocity.x : velocity.x
            guard directionalVelocity > 0,
                  abs(velocity.x) > abs(velocity.y) * axisBias else {
                return false
            }
            activeTarget = target
            return true
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            guard gestureRecognizer === panGesture else { return false }
            return otherGestureRecognizer.view is UIScrollView
        }

        @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
            guard let anchorView, let activeTarget else { return }
            let translation = gesture.translation(in: anchorView)
            let horizontalDistance = max(
                activeTarget.isOutgoing ? -translation.x : translation.x,
                0
            )
            let verticalDistance = abs(translation.y)

            switch gesture.state {
            case .began, .changed:
                guard horizontalDistance > verticalDistance * axisBias else {
                    cancelActiveGesture()
                    return
                }
                onChanged?(activeTarget, horizontalDistance, verticalDistance)
            case .ended:
                self.activeTarget = nil
                onEnded?(activeTarget, horizontalDistance, verticalDistance)
            case .cancelled, .failed:
                cancelActiveGesture()
            default:
                break
            }
        }

        private func cancelActiveGesture() {
            activeTarget = nil
            onCancelled?()
        }
    }
}

// MARK: - Header and Screen States

struct PPMessagingHeader: View {
    @ObservedObject var state: PPMessagingScreenState
    let relay: PPMessagingActionRelay
    let onExpansionChanged: (Bool) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.layoutDirection) private var layoutDirection
    @State private var expanded = false
    @State private var expandedDetailsHeight: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 10) {
                headerActionButton(
                    symbol: "chevron.backward",
                    label: localized("Back"),
                    identifier: "pp.messaging.header.back"
                ) {
                    relay.request(.close)
                }

                identityRail

                headerActionButton(
                    symbol: "ellipsis",
                    label: localized("chat_header_more_accessibility"),
                    identifier: "pp.messaging.header.more"
                ) {
                    relay.request(.more)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            if expanded {
                expandedDetails
            }

            if let context = headerContext {
                contextRail(context)
            }

            Rectangle()
                .fill(PPMessagingPalette.hairline)
                .frame(height: 1)
        }
        .foregroundStyle(PPMessagingPalette.primaryText)
        .background(PPMessagingPalette.canvas)
        .buttonStyle(.plain)
    }

    private var displayConversationName: String {
        state.conversationName.isEmpty ? localized("Chat") : state.conversationName
    }

    private var activeSupportAgentName: String {
        guard state.isSupportThread else { return "" }
        let status = state.supportStatus
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        guard status != "waiting_for_agent",
              status != "closed",
              status != "resolved" else {
            return ""
        }
        return state.assignedAgentName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var presenceTint: Color {
        if state.isTyping { return PPMessagingPalette.highlight }
        if state.isSupportThread, !activeSupportAgentName.isEmpty { return PPMessagingPalette.online }
        if state.isOnline { return PPMessagingPalette.online }
        return PPMessagingPalette.secondaryText.opacity(0.72)
    }

    private var identityRail: some View {
        Button(action: toggleExpansion) {
            HStack(spacing: 11) {
                PPMessagingAvatar(
                    name: displayConversationName,
                    urlString: state.avatarURLString,
                    isOnline: state.isOnline || state.isTyping,
                    usesSupportLogo: state.usesSupportLogo
                )
                .frame(width: 48, height: 48)
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    Text(displayConversationName)
                        .font(.ppBeirutiBold(size: 20, relativeTo: .title3))
                        .foregroundStyle(PPMessagingPalette.primaryText)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                        .fixedSize(horizontal: false, vertical: true)
                        .environment(
                            \.layoutDirection,
                            PurePetsMessageTextDirection.resolve(displayConversationName, fallback: layoutDirection)
                        )

                    HStack(spacing: 6) {
                        Circle()
                            .fill(presenceTint)
                            .frame(width: 6, height: 6)
                            .accessibilityHidden(true)
                        Text(headerPresence)
                            .font(.ppBeirutiMedium(size: 13, relativeTo: .caption))
                            .foregroundStyle(state.isTyping ? PPMessagingPalette.highlight : PPMessagingPalette.secondaryText)
                            .lineLimit(1)
                            .fixedSize(horizontal: false, vertical: true)
                            .environment(
                                \.layoutDirection,
                                PurePetsMessageTextDirection.resolve(headerPresence, fallback: layoutDirection)
                            )
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: expanded ? "chevron.up" : "chevron.down")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(PPMessagingPalette.secondaryText)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(
                PPMessagingPalette.sheetSurface,
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(PPMessagingPalette.controlStroke, lineWidth: 0.8)
            }
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(displayConversationName), \(headerPresence)")
        .accessibilityValue(localized(expanded ? "chat_header_expanded" : "chat_header_collapsed"))
        .accessibilityHint(localized(expanded ? "chat_header_collapse_hint" : "chat_header_expand_hint"))
        .accessibilityIdentifier("pp.messaging.identity")
    }

    private var expandedDetails: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 10) {
                trustLabel

                if !reputationMetrics.isEmpty {
                    HStack(spacing: 10) {
                        ForEach(reputationMetrics) { metric in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(metric.value)
                                    .font(.ppBeirutiBold(size: 16, relativeTo: .headline))
                                    .foregroundStyle(PPMessagingPalette.primaryText)
                                Text(metric.label)
                                    .font(.ppBeirutiRegular(size: 12, relativeTo: .caption))
                                    .foregroundStyle(PPMessagingPalette.secondaryText)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(12)
                    .background(
                        PPMessagingPalette.controlSurface,
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                    )
                }

                if !state.isSupportThread {
                    if dynamicTypeSize.isAccessibilitySize {
                        VStack(spacing: 8) {
                            profileActionButton
                            reportActionButton
                        }
                    } else {
                        HStack(spacing: 8) {
                            profileActionButton
                            reportActionButton
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .fixedSize(horizontal: false, vertical: true)
            .background {
                GeometryReader { detailsProxy in
                    Color.clear.preference(
                        key: PPMessagingHeaderDetailsHeightPreferenceKey.self,
                        value: detailsProxy.size.height
                    )
                }
            }
        }
        .frame(height: min(expandedDetailsHeight, dynamicTypeSize.isAccessibilitySize ? 216 : 168))
        .onPreferenceChange(PPMessagingHeaderDetailsHeightPreferenceKey.self) { height in
            guard height.isFinite, height > 0 else { return }
            let fittedHeight = height.rounded(.up)
            guard expandedDetailsHeight != fittedHeight else { return }
            expandedDetailsHeight = fittedHeight
        }
        .font(.ppBeirutiMedium(size: 15, relativeTo: .body))
        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
    }

    private var profileActionButton: some View {
        Button { relay.request(.profile) } label: {
            Label(localized("chat_header_view_stories"), systemImage: "person.crop.circle")
                .font(.ppBeirutiSemiBold(size: 14, relativeTo: .subheadline))
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .background(
            PPMessagingPalette.controlSurface,
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
    }

    private var reportActionButton: some View {
        Button { relay.request(.report) } label: {
            Label(localized(state.isReported ? "chat.reported" : "chat.report"),
                  systemImage: state.isReported ? "checkmark.shield.fill" : "shield")
                .font(.ppBeirutiSemiBold(size: 14, relativeTo: .subheadline))
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .disabled(state.isReported)
        .background(
            PPMessagingPalette.controlSurface,
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
    }

    private func headerActionButton(
        symbol: String,
        label: String,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(PPMessagingPalette.primaryText)
                .frame(width: 44, height: 44)
                .background(
                    PPMessagingPalette.controlSurface,
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(PPMessagingPalette.controlStroke, lineWidth: 0.8)
                }
                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }

    private func toggleExpansion() {
        let next = !expanded
        onExpansionChanged(next)
        if reduceMotion {
            expanded = next
        } else {
            withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                expanded = next
            }
        }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    private func contextRail(_ context: SpearConversationContext) -> some View {
        Button {
            relay.request(.context, messageID: context.backendID)
        } label: {
            contextDetail(context)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    PPMessagingPalette.sheetSurface,
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(PPMessagingPalette.controlStroke, lineWidth: 0.8)
                }
                .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .frame(minHeight: 48)
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
        .accessibilityIdentifier("pp.messaging.context")
    }

    private var headerPresence: String {
        if state.isTyping { return localized("chat_header_typing") }
        if state.isSupportThread {
            if !activeSupportAgentName.isEmpty {
                return ppMessagingFormat(
                    localized("chat_support_header_agent_format"),
                    "\u{2068}\(activeSupportAgentName)\u{2069}"
                )
            }
            let normalizedStatus = state.supportStatus
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            if normalizedStatus == "waiting_for_agent" {
                return localized("chat_support_system_waiting")
            }
        }
        if state.isOnline {
            return localized(state.isSupportThread ? "chat_header_support_online" : "chat_header_online_now")
        }
        if let lastActiveAt = state.lastActiveAt {
            let formatter = RelativeDateTimeFormatter()
            formatter.locale = Locale(identifier: Language.currentLanguageCode() ?? "en")
            return ppMessagingFormat(localized("chat_header_last_active_format"), formatter.localizedString(for: lastActiveAt, relativeTo: Date()))
        }
        if !state.presenceText.isEmpty { return state.presenceText }
        return localized("chat_header_activity_unavailable")
    }

    @ViewBuilder private func contextDetail(_ context: SpearConversationContext) -> some View {
        switch context {
        case .listing(let value):
            HStack(spacing: 12) {
                if let url = value.thumbnailURL {
                    PPMessagingRemoteImage(localImage: nil, url: url, contentMode: .fill)
                        .frame(width: 42, height: 42)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .accessibilityHidden(true)
                }
                contextLine(
                    eyebrow: value.eyebrow,
                    title: value.title,
                    detail: value.detail,
                    symbol: value.thumbnailURL == nil ? (value.symbolSystemName ?? "pawprint") : nil,
                    action: value.actionTitle
                )
            }
        case .order(let value):
            VStack(alignment: .leading, spacing: 8) {
                contextLine(
                    eyebrow: value.eyebrow,
                    title: value.title,
                    detail: value.detail,
                    symbol: "shippingbox",
                    action: value.actionTitle
                )
                if expanded, let progress = value.progress {
                    ProgressView(value: progress)
                        .tint(PPMessagingPalette.highlight)
                        .padding(.leading, 48)
                        .accessibilityLabel(value.title)
                        .accessibilityValue(Text(progress, format: .percent))
                }
            }
        case .support(let value):
            contextLine(
                eyebrow: value.eyebrow,
                title: value.title,
                detail: value.detail,
                symbol: "lifepreserver",
                action: value.actionTitle
            )
        }
    }

    private func contextLine(
        eyebrow: String?,
        title: String,
        detail: String,
        symbol: String?,
        action: String
    ) -> some View {
        HStack(alignment: .center, spacing: 12) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(PPMessagingPalette.highlight)
                    .frame(width: 36, height: 36)
                    .background(
                        PPMessagingPalette.controlSurface,
                        in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                    )
                    .accessibilityHidden(true)
            }

            VStack(alignment: .leading, spacing: 2) {
                if let eyebrow, !eyebrow.isEmpty {
                    Text(eyebrow)
                        .font(.ppBeirutiMedium(size: 11, relativeTo: .caption))
                        .foregroundStyle(PPMessagingPalette.secondaryText)
                        .lineLimit(1)
                        .environment(
                            \.layoutDirection,
                            PurePetsMessageTextDirection.resolve(eyebrow, fallback: layoutDirection)
                        )
                }
                Text(title)
                    .font(.ppBeirutiSemiBold(size: 15, relativeTo: .subheadline))
                    .foregroundStyle(PPMessagingPalette.primaryText)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                    .fixedSize(horizontal: false, vertical: true)
                    .environment(
                        \.layoutDirection,
                        PurePetsMessageTextDirection.resolve(title, fallback: layoutDirection)
                    )
                if expanded, !detail.isEmpty {
                    Text(detail)
                        .font(.ppBeirutiRegular(size: 13, relativeTo: .caption))
                        .foregroundStyle(PPMessagingPalette.secondaryText)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .environment(
                            \.layoutDirection,
                            PurePetsMessageTextDirection.resolve(detail, fallback: layoutDirection)
                        )
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Image(systemName: "chevron.forward")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(PPMessagingPalette.secondaryText)
                .accessibilityHidden(true)
        }
        .multilineTextAlignment(.leading)
        .accessibilityElement(children: .combine)
        .accessibilityHint(action)
    }

    @ViewBuilder private var trustLabel: some View {
        switch trustState {
        case .restricted(let reason):
            Label(reason, systemImage: "exclamationmark.shield")
                .foregroundStyle(Color.ppWarning)
        case .verifiedBusiness:
            Label(localized("chat_header_verified_business"), systemImage: "checkmark.seal")
        case .verifiedSeller(let role, _):
            Label(role, systemImage: "checkmark.seal")
        case .standard(let role):
            if let role, !role.isEmpty { Text(role) }
        }
    }

    private var trustState: SpearTrustState {
        if state.participantRestricted {
            return .restricted(reason: localized("chat_header_restricted_account"))
        }
        if state.usesSupportLogo {
            let name = state.supportDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)
            return .verifiedBusiness(displayName: name.isEmpty ? localized("chat_header_support") : name)
        }
        let providerPlans = Set(["business", "production", "service_provider", "pro"])
        let isProvider = providerPlans.contains(state.participantPlan.lowercased())
            || state.providerReviewCount > 0
        if state.participantVerified && isProvider {
            return .verifiedSeller(
                role: localized("chat_header_verified_seller"),
                location: nil
            )
        }
        return .standard(role: nil)
    }

    private var reputationMetrics: [SpearIdentityMetric] {
        guard state.providerReviewCount > 0,
              state.providerRatingValue.isFinite,
              state.providerRatingValue > 0 else { return [] }
        let rating = min(max(state.providerRatingValue, 0), 5)
        return [
            .init(
                id: "rating",
                value: rating.formatted(.number.precision(.fractionLength(1))),
                label: localized("chat_header_rating")
            ),
            .init(
                id: "reviews",
                value: state.providerReviewCount.formatted(),
                label: localized("chat_header_reviews")
            )
        ]
    }

    var headerContext: SpearConversationContext? {
        if let applicationID = state.adoptionApplicationID {
            return .listing(
                .init(
                    id: applicationID,
                    eyebrow: localized("community_adoption_title"),
                    title: localized("community_application_review_title"),
                    detail: localized("community_application_protected_review_note"),
                    actionTitle: localized("community_application_open_details"),
                    symbolSystemName: "doc.text.magnifyingglass"
                )
            )
        }

        let contextID = state.contextID.trimmingCharacters(in: .whitespacesAndNewlines)
        let contextType = state.contextType
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        if !contextID.isEmpty,
           ["listing", "pet_listing", "pet_ad"].contains(contextType) {
            let title = snapshotText("title", "displayTitle")
                ?? localized("pet_ad_viewer_title_fallback")
            let detail = snapshotText("detail", "subtitle")
                ?? [snapshotText("priceText"), snapshotText("availabilityText")]
                    .compactMap { $0 }
                    .joined(separator: " · ")
            return .listing(
                .init(
                    id: contextID,
                    eyebrow: localized("chat_header_listing_eyebrow"),
                    title: title,
                    detail: detail,
                    actionTitle: localized("chat_header_listing_action"),
                    thumbnailURL: snapshotText(
                        "thumbnailURLString",
                        "imageURLString",
                        "imageURL"
                    ).flatMap(URL.init(string:)),
                    symbolSystemName: "pawprint.fill",
                    badgeText: localized("chat_header_badge_pet")
                )
            )
        }

        if !contextID.isEmpty,
           ["accessory", "product", "pet_accessory", "item"].contains(contextType) {
            let title = snapshotText("title", "displayTitle", "name")
                ?? localized("chat_header_accessory_title_fallback")
            let detail = snapshotText("detail", "subtitle")
                ?? [snapshotText("priceText"), snapshotText("stockText"), snapshotText("availabilityText")]
                    .compactMap { $0 }
                    .joined(separator: " · ")
            return .listing(
                .init(
                    id: contextID,
                    eyebrow: localized("chat_header_accessory_eyebrow"),
                    title: title,
                    detail: detail,
                    actionTitle: localized("chat_header_listing_action"),
                    thumbnailURL: snapshotText(
                        "thumbnailURLString",
                        "imageURLString",
                        "imageURL"
                    ).flatMap(URL.init(string:)),
                    symbolSystemName: "bag.fill",
                    badgeText: localized("chat_header_badge_product")
                )
            )
        }

        if !contextID.isEmpty, contextType == "order" {
            let number = snapshotText("orderNumber")
            let title = snapshotText("title")
                ?? number.map {
                    ppMessagingFormat(localized("chat_header_order_title_format"), $0)
                }
            guard let title else { return nil }
            return .order(
                .init(
                    id: contextID,
                    eyebrow: localized("chat_header_order_eyebrow"),
                    title: title,
                    detail: snapshotText("detail", "statusText") ?? "",
                    actionTitle: localized("chat_header_order_action"),
                    progress: snapshotDouble("progress")
                )
            )
        }

        return supportContext
    }

    private func snapshotText(_ keys: String...) -> String? {
        for key in keys {
            guard let raw = state.contextSnapshot[key] as? String else { continue }
            let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !value.isEmpty { return value }
        }
        return nil
    }

    private func snapshotDouble(_ key: String) -> Double? {
        guard let value = state.contextSnapshot[key] as? NSNumber else { return nil }
        let result = value.doubleValue
        return result.isFinite ? result : nil
    }

    private var supportContext: SpearConversationContext? {
        guard state.isSupportThread else { return nil }

        let threadID = state.supportThreadID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !threadID.isEmpty else { return nil }

        let displayName = state.supportDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return .support(
            SpearSupportContext(
                id: threadID,
                eyebrow: localized("Support"),
                title: displayName.isEmpty ? localized("chat_header_support") : displayName,
                detail: localizedSupportStatusDetail(state.supportStatus),
                actionTitle: localized("details")
            )
        )
    }

    private func localizedSupportStatus(_ rawStatus: String) -> String {
        PPMessagingSupportContextFormatter.statusText(rawStatus)
    }

    private func localizedSupportStatusDetail(_ rawStatus: String) -> String {
        let status = rawStatus.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if status == "closed" || status == "resolved" {
            return localized("chat_support_context_terminal_reopen_hint")
        }
        return localizedSupportStatus(rawStatus)
    }

    private func localized(_ key: String) -> String {
        Language.get(key, alter: key) ?? NSLocalizedString(key, comment: "")
    }
}

private struct PPMessagingAvatar: View {
    let name: String
    let urlString: String
    let isOnline: Bool
    let usesSupportLogo: Bool

    private let avatarShape = RoundedRectangle(cornerRadius: 15, style: .continuous)

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Group {
                if usesSupportLogo || urlString == "purepets://support-logo" || urlString.hasPrefix("purepets://") {
                    ZStack {
                        avatarShape.fill(PPMessagingPalette.avatarLogoSurface)
                        if let image = UIImage(named: "newlogo") {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFit()
                                .padding(6)
                        } else {
                            Image(systemName: "lifepreserver.fill")
                                .resizable()
                                .scaledToFit()
                                .foregroundStyle(PPMessagingPalette.highlight)
                                .padding(8)
                        }
                    }
                } else if let url = URL(string: urlString), !urlString.isEmpty {
                    AsyncImage(url: url) { phase in
                        if let image = phase.image {
                            image.resizable().scaledToFill()
                        } else if case .empty = phase {
                            PPPeekabooAvatar(name: name)
                        } else {
                            avatarFallback
                        }
                    }
                    .id(url)
                } else {
                    avatarFallback
                }
            }
            .frame(width: 48, height: 48)
            .clipShape(avatarShape)
            .overlay {
                avatarShape.strokeBorder(PPMessagingPalette.avatarStroke, lineWidth: 0.8)
            }

            if isOnline {
                Circle()
                    .fill(PPMessagingPalette.online)
                    .frame(width: 10, height: 10)
                    .overlay {
                        Circle()
                            .stroke(PPMessagingPalette.canvas, lineWidth: 2)
                    }
                    .accessibilityHidden(true)
            }
        }
    }

    private var avatarFallback: some View {
        ZStack {
            avatarShape.fill(PPMessagingPalette.avatarTop)
            Text(initials)
                .font(.ppBeirutiBold(size: 18, relativeTo: .headline))
                .foregroundStyle(PPMessagingPalette.primaryText)
        }
    }

    private var initials: String {
        let parts = name.split(separator: " ").prefix(2)
        let value = parts.compactMap(\.first).map(String.init).joined()
        return value.isEmpty ? "P" : value.uppercased()
    }
}

struct PPMessagingConnectionRibbon: View {
    let retry: () -> Void

    var body: some View {
        Button(action: retry) {
            HStack(spacing: 10) {
                Image(systemName: "wifi.slash")
                    .font(.system(size: 12.5, weight: .bold))
                    .frame(width: 32, height: 32)
                    .background(PPMessagingPalette.warningSurface, in: Circle())
                    .accessibilityHidden(true)

                Text(localized("chat_connection_interrupted"))
                    .font(.custom("Beiruti-Medium", size: 13, relativeTo: .footnote))
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Text(localized("KLang_Retry"))
                    .font(.custom("Beiruti-Bold", size: 12.5, relativeTo: .footnote))
                    .padding(.horizontal, 11)
                    .frame(minHeight: 32)
                    .background(PPMessagingPalette.warningSurface, in: Capsule())
            }
            .foregroundStyle(PPMessagingPalette.warningText)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(PPMessagingPalette.canvas.opacity(0.94))
            .contentShape(Rectangle())
        }
        .buttonStyle(PPMessagingPressButtonStyle())
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(PPMessagingPalette.warningText.opacity(0.12))
                .frame(height: 0.5)
        }
        .accessibilityHint(localized("offline_action_message"))
    }

    private func localized(_ key: String) -> String {
        Language.get(key, alter: key) ?? NSLocalizedString(key, comment: "")
    }
}

private struct PPMessagingStateMark: View {
    let systemName: String
    let accent: Color

    @ScaledMetric(relativeTo: .title) private var markSize = 112

    var body: some View {
        let size = min(markSize, 138)

        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [accent.opacity(0.18), accent.opacity(0.035), .clear],
                        center: .center,
                        startRadius: 4,
                        endRadius: size * 0.58
                    )
                )

            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(PPMessagingPalette.sheetSurface)
                .frame(width: size * 0.48, height: size * 0.34)
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(PPMessagingPalette.controlStroke, lineWidth: 0.7)
                }
                .offset(x: -size * 0.16, y: -size * 0.10)

            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [accent.opacity(0.88), accent.opacity(0.60)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: size * 0.42, height: size * 0.30)
                .offset(x: size * 0.17, y: size * 0.14)

            Image(systemName: systemName)
                .font(.system(size: size * 0.23, weight: .semibold))
                .foregroundStyle(PPMessagingPalette.primaryText)
                .symbolRenderingMode(.hierarchical)
        }
        .frame(width: size, height: size)
        .shadow(
            color: PPMessagingPalette.shadow.opacity(0.12),
            radius: 10,
            y: 5
        )
        .accessibilityHidden(true)
    }
}

struct PPMessagingLoadingState: View {
    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 24) {
                    PPMessagingStateMark(
                        systemName: "ellipsis.message.fill",
                        accent: PPMessagingPalette.highlight
                    )

                    VStack(spacing: 7) {
                        Text(localized("chat_loading_messages_title"))
                            .font(.custom("Beiruti-Bold", size: 21, relativeTo: .title3))
                            .foregroundStyle(PPMessagingPalette.primaryText)

                        Text(localized("chat_loading_messages_subtitle"))
                            .font(.custom("Beiruti-Regular", size: 14.5, relativeTo: .subheadline))
                            .foregroundStyle(PPMessagingPalette.secondaryText)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    ProgressView()
                        .tint(PPMessagingPalette.highlight)
                        .controlSize(.small)
                }
                .padding(.horizontal, 32)
                .padding(.vertical, 30)
                .frame(maxWidth: 430)
                .frame(maxWidth: .infinity)
                .frame(minHeight: ppMessagingVisibleHeight(in: proxy))
                .accessibilityElement(children: .combine)
            }
            .messagingScrollIndicatorsHidden()
        }
    }

    private func localized(_ key: String) -> String {
        Language.get(key, alter: key) ?? NSLocalizedString(key, comment: "")
    }
}

struct PPMessagingEmptyState: View {
    let focusComposer: () -> Void

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                content
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: ppMessagingVisibleHeight(in: proxy))
            }
            .background(Color.clear)
            .messagingScrollIndicatorsHidden()
        }
    }

    private var content: some View {
        VStack(spacing: 16) {
            PPMessagingEmptyStateMark()

            VStack(spacing: 6) {
                Text(localized("chat_empty_thread_title"))
                    .font(.custom("Beiruti-Bold", size: 21, relativeTo: .title3))
                    .foregroundStyle(PPMessagingPalette.primaryText)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)

                Text(localized("chat_empty_thread_subtitle"))
                    .font(.custom("Beiruti-Regular", size: 14.5, relativeTo: .body))
                    .foregroundStyle(PPMessagingPalette.secondaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button(action: focusComposer) {
                Label(
                    localized("chat_empty_thread_action"),
                    systemImage: "square.and.pencil"
                )
                .font(Font.ppBeirutiSemiBold(size: 14.5, relativeTo: .body))
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(
                    PPMessagingPalette.controlSurface,
                    in: Capsule(style: .continuous)
                )
                .foregroundStyle(PPMessagingPalette.highlight)
                .overlay {
                    Capsule(style: .continuous)
                        .strokeBorder(PPMessagingPalette.controlStroke, lineWidth: 0.8)
                }
            }
            .buttonStyle(PPMessagingPressButtonStyle())
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 24)
        .frame(maxWidth: 360)
        .accessibilityElement(children: .contain)
    }

    private func localized(_ key: String) -> String {
        Language.get(key, alter: key) ?? NSLocalizedString(key, comment: "")
    }
}

struct PPMessagingEmptyStateMark: View {
    @ScaledMetric(relativeTo: .title3) private var markSize = 60

    var body: some View {
        let size = min(markSize, 72)

        Image(systemName: "bubble.left.and.bubble.right.fill")
            .font(.system(size: size * 0.38, weight: .semibold))
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(PPMessagingPalette.highlight)
            .frame(width: size, height: size)
            .background(
                PPMessagingPalette.controlSurface,
                in: RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
                    .strokeBorder(PPMessagingPalette.controlStroke, lineWidth: 0.8)
            }
            .accessibilityHidden(true)
    }
}

struct PPMessagingOfflineState: View {
    let retry: () -> Void

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 22) {
                    PPMessagingStateMark(
                        systemName: "wifi.slash",
                        accent: PPMessagingPalette.warningText
                    )

                    VStack(spacing: 8) {
                        Text(localized("chat_offline_title"))
                            .font(.custom("Beiruti-Bold", size: 23, relativeTo: .title2))
                            .foregroundStyle(PPMessagingPalette.primaryText)

                        Text(localized("chat_offline_subtitle"))
                            .font(.custom("Beiruti-Regular", size: 15.5, relativeTo: .body))
                            .foregroundStyle(PPMessagingPalette.secondaryText)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Button(action: retry) {
                        Label(localized("KLang_Retry"), systemImage: "arrow.clockwise")
                            .font(.custom("Beiruti-Bold", size: 15, relativeTo: .body))
                            .padding(.horizontal, 20)
                            .frame(minHeight: 50)
                            .background(PPMessagingPalette.primaryText, in: Capsule())
                            .foregroundStyle(PPMessagingPalette.inverseText)
                    }
                    .buttonStyle(PPMessagingPressButtonStyle())
                }
                .padding(.horizontal, 32)
                .padding(.vertical, 30)
                .frame(maxWidth: 430)
                .frame(maxWidth: .infinity)
                .frame(minHeight: ppMessagingVisibleHeight(in: proxy))
                .accessibilityElement(children: .contain)
            }
            .messagingScrollIndicatorsHidden()
        }
    }

    private func localized(_ key: String) -> String {
        Language.get(key, alter: key) ?? NSLocalizedString(key, comment: "")
    }
}

private func ppMessagingVisibleHeight(in proxy: GeometryProxy) -> CGFloat {
    max(
        0,
        proxy.size.height - proxy.safeAreaInsets.top - proxy.safeAreaInsets.bottom
    )
}

// MARK: - Message Rows

enum PPMessagingGrouping {
    case single
    case first
    case middle
    case last
}

enum PPMessagingRowAction {
    case reply
    case copy
    case unsend
    case retry
    case save
    case openMedia
    case toggleAudio
    case openReplySource
}

struct PPMessagingAudioState {
    let progress: Double
    let duration: Double
    let isPlaying: Bool
    let isLoading: Bool
}

// MARK: - Snapshot → Package ChatMessage Adapter

enum PPMessagingAdapter {
    /// Create a deterministic UUID from any string (Firestore doc IDs are not UUIDs).
    /// Uses XOR-folded hashing to produce stable identity across renders.

    private static func deterministicUUID(from string: String) -> UUID {
        guard !string.isEmpty else { return UUID() }
        // Try parsing as UUID first (handles already-valid UUIDs)
        if let parsed = UUID(uuidString: string) { return parsed }
        // Produce a stable UUID from the string via XOR-folded hash
        let sourceBytes = [UInt8](Data(string.utf8))
        var hash = [UInt8](repeating: 0, count: 16)
        for (i, byte) in sourceBytes.enumerated() {
            hash[i % 16] ^= byte
        }
        // Set version 5 and variant bits
        hash[6] = (hash[6] & 0x0F) | 0x50 // version 5
        hash[8] = (hash[8] & 0x3F) | 0x80 // variant
        return UUID(uuid: (hash[0], hash[1], hash[2], hash[3],
                           hash[4], hash[5], hash[6], hash[7],
                           hash[8], hash[9], hash[10], hash[11],
                           hash[12], hash[13], hash[14], hash[15]))
    }

    static func messageID(from rawID: String) -> MessageID {
        MessageID(deterministicUUID(from: rawID))
    }

    static func chatMessage(
        from snapshot: PPMessagingMessageSnapshot,
        groupPosition: MessageGroupPosition,
        replySource: PPMessagingMessageSnapshot?,
        audioState: PPMessagingAudioState,
        conversationName: String
    ) -> ChatMessage {
        let senderUUID = deterministicUUID(from: snapshot.senderID)
        let trimmedConversationName = conversationName.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        let displayName = snapshot.isOutgoing
            ? (Language.get("chat_reply_sender_you", alter: "chat_reply_sender_you") ?? NSLocalizedString("chat_reply_sender_you", comment: ""))
            : (trimmedConversationName.isEmpty
                ? (Language.get("Chat", alter: "Chat") ?? NSLocalizedString("Chat", comment: ""))
                : trimmedConversationName)
        let initials: String = {
            let parts = displayName.split(separator: " ").prefix(2)
            if parts.count >= 2 {
                return parts.compactMap(\.first).map(String.init).joined().uppercased()
            }
            return String(displayName.prefix(2)).uppercased()
        }()

        let sender = MessageSender(
            id: senderUUID,
            displayName: displayName,
            avatarURL: nil,
            initials: initials
        )

        let direction: MessageDirection = {
            if snapshot.isOutgoing {
                return .outgoing(outgoingState(from: snapshot))
            } else {
                return .incoming(receivedAt: snapshot.timestamp)
            }
        }()

        let payload = messagePayload(from: snapshot, audioState: audioState)

        let replyRef: ReplyReference? = {
            guard !snapshot.isDeleted, let replyID = snapshot.replyToMessageID,
                  !replyID.isEmpty, replyID != snapshot.id else { return nil }
            let preview: ReplyPreview
            if let src = replySource {
                if src.isDeleted {
                    preview = .deleted
                } else {
                    switch src.kind {
                    case "image": preview = .image
                    case "video": preview = .video
                    case "audio": preview = .voice
                    case "sticker":
                        preview = .sticker(
                            description: (Language.get("chat_reply_sticker", alter: "chat_reply_sticker") ?? NSLocalizedString("chat_reply_sticker", comment: ""))
                        )
                    default: preview = .text(String(src.text.prefix(240)))
                    }
                }
            } else {
                preview = .unsupported
            }
            return ReplyReference(
                messageID: MessageID(deterministicUUID(from: replyID)),
                senderDisplayName: replySource.map { source in
                    source.isOutgoing
                        ? (Language.get("chat_reply_sender_you", alter: "chat_reply_sender_you") ?? NSLocalizedString("chat_reply_sender_you", comment: ""))
                        : displayNameForIncomingReply(conversationName: conversationName)
                } ?? "",
                preview: preview,
                imageCaption: replySource.flatMap { source in
                    guard !source.isDeleted, source.kind == "image", !source.text.isEmpty else { return nil }
                    return String(source.text.prefix(240))
                },
                sentAt: replySource?.timestamp
            )
        }()

        return ChatMessage(
            id: messageID(from: snapshot.id),
            sender: sender,
            direction: direction,
            payload: payload,
            replyReference: replyRef,
            reactions: [],
            sentAt: snapshot.timestamp,
            groupPosition: groupPosition
        )
    }

    private static func displayNameForIncomingReply(
        conversationName: String
    ) -> String {
        let trimmed = conversationName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? (Language.get("Chat", alter: "Chat") ?? NSLocalizedString("Chat", comment: "")) : trimmed
    }

    private static func outgoingState(from snapshot: PPMessagingMessageSnapshot) -> OutgoingDeliveryState {
        if snapshot.failureText != nil {
            return .failed(.unknown(code: nil))
        }
        if snapshot.isUploading {
            return .uploading(progress: snapshot.transferProgress)
        }
        if snapshot.isLocalPending {
            return .queued
        }
        switch snapshot.status {
        case 3: return .read(at: nil)
        case 2: return .delivered
        case 1: return .sent
        default: return .queued
        }
    }

    private static func messagePayload(
        from snapshot: PPMessagingMessageSnapshot,
        audioState: PPMessagingAudioState
    ) -> MessagePayload {
        if snapshot.isDeleted {
            return .deleted(DeletedPayload(deletedBy: .sender))
        }

        switch snapshot.kind {
        case "text":
            return .text(TextPayload(text: snapshot.text, isEdited: snapshot.isEdited))

        case "image":
            return .image(ImagePayload(
                imageURL: snapshot.mediaURL,
                thumbnailURL: snapshot.thumbnailURL,
                dimensions: MediaDimensions(
                    width: max(snapshot.mediaWidth, 200),
                    height: max(snapshot.mediaHeight, 200)
                ),
                accessibilityDescription: (Language.get("chat_reply_image", alter: "chat_reply_image") ?? NSLocalizedString("chat_reply_image", comment: "")),
                caption: snapshot.text.isEmpty && !snapshot.isEdited
                    ? nil : TextPayload(text: snapshot.text, isEdited: snapshot.isEdited)
            ))

        case "video":
            return .video(VideoPayload(
                videoURL: snapshot.mediaURL,
                thumbnailURL: snapshot.thumbnailURL,
                duration: snapshot.duration,
                dimensions: MediaDimensions(
                    width: max(snapshot.mediaWidth, 200),
                    height: max(snapshot.mediaHeight, 200)
                ),
                accessibilityDescription: (Language.get("chat_reply_video", alter: "chat_reply_video") ?? NSLocalizedString("chat_reply_video", comment: ""))
            ))

        case "audio":
            return .voice(VoicePayload(
                audioURL: snapshot.mediaURL,
                duration: audioState.duration > 0 ? audioState.duration : snapshot.duration,
                waveform: snapshot.waveformSamples.isEmpty
                    ? Array(repeating: 0.4, count: 24)
                    : snapshot.waveformSamples,
                transcript: nil
            ))

        case "sticker":
            let localizedDescription = (
                Language.get("chat_reply_sticker", alter: "chat_reply_sticker")
                    ?? NSLocalizedString("chat_reply_sticker", comment: "")
            ).trimmingCharacters(in: .whitespacesAndNewlines)
            guard let desc = try? NonEmptyText(
                localizedDescription.isEmpty ? "🐾" : localizedDescription
            ) else {
                return .text(TextPayload(text: localizedDescription.isEmpty ? "🐾" : localizedDescription))
            }
            return .sticker(StickerPayload(
                assetURL: snapshot.mediaURL,
                fallbackEmoji: "🐾",
                accessibilityDescription: desc,
                isAnimated: false
            ))

        case "file":
            return .unsupported(UnsupportedPayload(
                typeIdentifier: "file",
                schemaVersion: nil
            ))

        default:
            return .text(TextPayload(text: snapshot.text, isEdited: snapshot.isEdited))
        }
    }
}

private struct PPMessagingReplyPreview: View {
    let source: PPMessagingMessageSnapshot?
    let sourceID: String
    let isOutgoing: Bool
    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        HStack(spacing: 8) {
            Capsule()
                .fill(isOutgoing ? PPMessagingPalette.outgoingSecondary : PPMessagingPalette.secondaryText)
                .frame(width: 3)
            VStack(alignment: .leading, spacing: 1) {
                Text(localized("chat_replying"))
                    .font(.custom("Beiruti-Bold", size: 11.5, relativeTo: .caption))
                Text(previewText)
                    .font(.custom("Beiruti-Medium", size: 11.5, relativeTo: .caption))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .environment(
                        \.layoutDirection,
                        PPMessagingTextDirection.resolve(
                            previewText,
                            fallback: layoutDirection
                        )
                    )
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundColor(isOutgoing ? PPMessagingPalette.outgoingSecondary : PPMessagingPalette.secondaryText)
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(
            (isOutgoing ? PPMessagingPalette.outgoingReplySurface : PPMessagingPalette.incomingReplySurface),
            in: RoundedRectangle(cornerRadius: 11, style: .continuous)
        )
        .accessibilityLabel(
            ppMessagingFormat(localized("chat_accessibility_reply_format"), previewText)
        )
    }

    private var previewText: String {
        guard let source else { return localized("chat_reply_unavailable") }
        if source.isDeleted { return localized("chat_message_unsent") }
        switch source.kind {
        case "image": return localized("chat_reply_image")
        case "video": return localized("chat_reply_video")
        case "audio": return localized("chat_reply_audio")
        case "sticker": return localized("chat_reply_sticker")
        default:
            return source.text.isEmpty ? sourceID : source.text
        }
    }

    private func localized(_ key: String) -> String {
        Language.get(key, alter: key) ?? NSLocalizedString(key, comment: "")
    }
}

private struct PPMessagingMetadataRow: View {
    let message: PPMessagingMessageSnapshot

    var body: some View {
        HStack(spacing: 4) {
            Text(PPMessagingFormatters.time(message.timestamp))
                .font(.custom("Beiruti-Medium", size: 10.5, relativeTo: .caption2))
                .monospacedDigit()

            if message.isUploading && message.transferProgress > 0 && message.transferProgress < 1 {
                Text("\(Int(message.transferProgress * 100))%")
                    .monospacedDigit()
            }

            if message.isOutgoing {
                Image(systemName: statusSymbol)
                    .font(.system(size: 9.5, weight: .semibold))
                    .symbolRenderingMode(.monochrome)
            }
        }
        .foregroundColor(
            message.isOutgoing
                ? PPMessagingPalette.outgoingSecondary
                : PPMessagingPalette.secondaryText
        )
        .accessibilityLabel(statusAccessibilityLabel)
    }

    private var statusSymbol: String {
        if message.failureText != nil { return "exclamationmark.circle.fill" }
        switch message.status {
        case 3: return "checkmark.circle.fill"
        case 2: return "checkmark.circle"
        case 1: return "checkmark"
        default: return "clock"
        }
    }

    private var statusAccessibilityLabel: String {
        let key: String
        if message.failureText != nil {
            key = "chat_message_failed_title"
        } else {
            switch message.status {
            case 3: key = "chat_status_read"
            case 2: key = "chat_status_delivered"
            case 1: key = "chat_status_sent"
            default: key = "chat_status_sending"
            }
        }
        return NSLocalizedString(key, comment: "")
    }
}

private struct PPMessagingRemoteImage: View {
    let localImage: UIImage?
    let url: URL?
    let contentMode: ContentMode
    var loadingKind: PPPeekabooMedia.Kind? = nil

    var body: some View {
        Group {
            if let localImage {
                Image(uiImage: localImage)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else if let url {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().aspectRatio(contentMode: contentMode)
                    case .failure:
                        placeholder(systemName: "photo.badge.exclamationmark")
                    case .empty:
                        if let loadingKind {
                            PPPeekabooMedia(kind: loadingKind)
                                .aspectRatio(loadingKind == .photo ? 1.5 : 1, contentMode: .fit)
                                .frame(maxWidth: loadingKind == .photo ? 420 : 176)
                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        } else {
                            ZStack {
                                placeholder(systemName: "photo")
                                ProgressView().tint(PPMessagingPalette.secondaryText)
                            }
                        }
                    @unknown default:
                        placeholder(systemName: "photo")
                    }
                }
                .id(url)
            } else {
                placeholder(systemName: "photo")
            }
        }
    }

    private func placeholder(systemName: String) -> some View {
        ZStack {
            PPMessagingPalette.mediaPlaceholder
            Image(systemName: systemName)
                .font(.system(size: 24, weight: .medium))
                .foregroundColor(PPMessagingPalette.secondaryText)
        }
    }
}

struct PPMessagingTypingRow: View {
    let name: String
    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 10) {
                PPMessagingTypingDots()

                Text(ppMessagingFormat(localized("chat_typing_format"), name))
                    .font(.custom("Beiruti-Medium", size: 12.5, relativeTo: .footnote))
                    .foregroundStyle(PPMessagingPalette.secondaryText)
                    .lineLimit(1)
            }
            .environment(\.layoutDirection, layoutDirection)
            .padding(.horizontal, 14)
            .frame(minHeight: 42)
            .background(
                LinearGradient(
                    colors: [
                        PPMessagingPalette.incomingBubble,
                        PPMessagingPalette.sheetSurface
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: 17, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .strokeBorder(PPMessagingPalette.incomingStroke, lineWidth: 0.7)
            }
            .shadow(
                color: PPMessagingPalette.shadow.opacity(0.10),
                radius: 5,
                y: 2
            )

            Spacer()
        }
        .environment(\.layoutDirection, .leftToRight)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 6)
        .accessibilityElement(children: .combine)
    }

    private func localized(_ key: String) -> String {
        Language.get(key, alter: key) ?? NSLocalizedString(key, comment: "")
    }
}

private struct PPMessagingTypingDots: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var activeIndex = 0
    private let timer = Timer.publish(every: 0.32, on: .main, in: .common).autoconnect()

    var body: some View {
        HStack(spacing: 3.5) {
            ForEach([0, 1, 2], id: \.self) { index in
                let isActive = activeIndex == index
                Circle()
                    .fill(
                        isActive && !reduceMotion
                            ? PPMessagingPalette.highlight
                            : PPMessagingPalette.secondaryText.opacity(0.56)
                    )
                    .frame(width: 5, height: 5)
                    .scaleEffect(reduceMotion ? 1 : (isActive ? 1.10 : 0.94))
                    .opacity(reduceMotion ? 0.70 : (isActive ? 1 : 0.48))
            }
        }
        .onReceive(timer) { _ in
            guard !reduceMotion else { return }
            withAnimation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.16)) {
                activeIndex = (activeIndex + 1) % 3
            }
        }
        .accessibilityHidden(true)
    }
}

struct PPMessagingDateSeparator: View {
    let date: Date
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: 10) {
            if !dynamicTypeSize.isAccessibilitySize {
                line
            }

            Text(label)
                .font(.custom("Beiruti-Bold", size: 11.5, relativeTo: .caption))
                .foregroundStyle(PPMessagingPalette.secondaryText)
                .padding(.horizontal, 11)
                .frame(minHeight: 28)
                .background(PPMessagingPalette.separatorSurface, in: Capsule())
                .overlay {
                    Capsule()
                        .strokeBorder(PPMessagingPalette.controlStroke, lineWidth: 0.6)
                }

            if !dynamicTypeSize.isAccessibilitySize {
                line
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(PPMessagingFormatters.accessibleDate(date))
    }

    private var line: some View {
        LinearGradient(
            colors: [.clear, PPMessagingPalette.hairline, .clear],
            startPoint: .leading,
            endPoint: .trailing
        )
        .frame(height: 0.5)
    }

    private var label: String {
        if Calendar.current.isDateInToday(date) {
            return localized("chat_date_today")
        }
        if Calendar.current.isDateInYesterday(date) {
            return localized("chat_date_yesterday")
        }
        return PPMessagingFormatters.dateSeparator(date)
    }

    private func localized(_ key: String) -> String {
        Language.get(key, alter: key) ?? NSLocalizedString(key, comment: "")
    }
}

struct PPMessagingUnreadSeparator: View {
    var body: some View {
        HStack(spacing: 9) {
            line

            Label(localized("chat_unread"), systemImage: "sparkle")
                .font(.custom("Beiruti-Bold", size: 11.5, relativeTo: .caption))
                .foregroundStyle(PPMessagingPalette.highlight)
                .padding(.horizontal, 11)
                .frame(minHeight: 28)
                .background(PurePetsMessagingTheme.brandSoft, in: Capsule())
                .overlay {
                    Capsule()
                        .strokeBorder(PPMessagingPalette.highlight.opacity(0.20), lineWidth: 0.7)
                }

            line
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(localized("chat_unread"))
    }

    private var line: some View {
        LinearGradient(
            colors: [.clear, PPMessagingPalette.highlight.opacity(0.42), .clear],
            startPoint: .leading,
            endPoint: .trailing
        )
        .frame(height: 1)
    }

    private func localized(_ key: String) -> String {
        Language.get(key, alter: key) ?? NSLocalizedString(key, comment: "")
    }
}

private struct PPMessagingLatestButton: View {
    let count: Int
    let action: () -> Void

    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: "arrow.down")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(PPMessagingPalette.highlight)
                    .frame(width: 30, height: 30)
                    .background(PurePetsMessagingTheme.brandSoft, in: Circle())

                if count > 0 {
                    Text(localizedCount)
                        .font(
                            Font.ppBeirutiBold(size: 11.5, relativeTo: .caption)
                                .monospacedDigit()
                        )
                        .foregroundStyle(PPMessagingPalette.primaryText)
                        .padding(.trailing, 4)
                }
            }
            .frame(minWidth: 46, minHeight: 46)
            .padding(.horizontal, count > 0 ? 7 : 0)
            .background {
                if count > 0 {
                    Capsule(style: .continuous)
                        .fill(PPMessagingPalette.sheetSurface)
                } else {
                    Circle()
                        .fill(PPMessagingPalette.sheetSurface)
                }
            }
            .overlay {
                if count > 0 {
                    Capsule(style: .continuous)
                        .strokeBorder(PPMessagingPalette.controlStroke, lineWidth: 0.8)
                } else {
                    Circle()
                        .strokeBorder(PPMessagingPalette.controlStroke, lineWidth: 0.8)
                }
            }
            .shadow(
                color: PPMessagingPalette.shadow.opacity(colorScheme == .dark ? 0.32 : 0.15),
                radius: 11,
                y: 5
            )
        }
        .buttonStyle(PPMessagingPressButtonStyle())
        .accessibilityLabel(
            count > 0
                ? ppMessagingFormat(
                    localized("chat_unread_count_accessibility_format"),
                    localizedCount
                )
                : localized("chat_scroll_latest")
        )
    }

    private var localizedCount: String {
        count.formatted(.number.locale(locale))
    }

    private func localized(_ key: String) -> String {
        Language.get(key, alter: key) ?? NSLocalizedString(key, comment: "")
    }
}

// MARK: - Media Viewer

struct PPMessagingMediaViewer: View {
    let message: PPMessagingMessageSnapshot
    let close: () -> Void
    let onSave: () -> Void

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            RadialGradient(
                colors: [Color.white.opacity(0.06), .clear],
                center: .center,
                startRadius: 0,
                endRadius: 420
            )
            .ignoresSafeArea()

            if message.kind == "video", let url = message.mediaURL {
                PPMessagingVideoPlayer(url: url)
                    .ignoresSafeArea(edges: .horizontal)
            } else {
                PPMessagingRemoteImage(
                    localImage: message.localImage,
                    url: message.mediaURL,
                    contentMode: .fit,
                    loadingKind: message.kind == "sticker" ? .sticker : .photo
                )
                .padding(.horizontal, 10)
                .padding(.vertical, 54)
            }

            LinearGradient(
                colors: [Color.black.opacity(0.48), .clear, Color.black.opacity(0.30)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            .allowsHitTesting(false)

            VStack {
                HStack(spacing: 12) {
                    viewerButton(
                        systemName: "xmark",
                        accessibilityLabel: localized("Close"),
                        action: close
                    )

                    Spacer()

                    viewerButton(
                        systemName: "square.and.arrow.down",
                        accessibilityLabel: localized("chat_media_download"),
                        action: onSave
                    )
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)

                Spacer()
            }
        }
        .statusBar(hidden: true)
    }

    private func viewerButton(
        systemName: String,
        accessibilityLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 14.5, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 48, height: 48)
                .background {
                    ZStack {
                        if !reduceTransparency {
                            Circle().fill(.ultraThinMaterial)
                        }
                        Circle()
                            .fill(Color.black.opacity(reduceTransparency ? 0.78 : 0.30))
                    }
                }
                .overlay {
                    Circle()
                        .strokeBorder(Color.white.opacity(0.20), lineWidth: 0.8)
                }
                .shadow(color: Color.black.opacity(0.28), radius: 9, y: 4)
        }
        .buttonStyle(PPMessagingPressButtonStyle())
        .accessibilityLabel(accessibilityLabel)
    }

    private func localized(_ key: String) -> String {
        Language.get(key, alter: key) ?? NSLocalizedString(key, comment: "")
    }
}

private final class PPMessagingVideoPlayerModel: ObservableObject {
    let player: AVPlayer

    init(url: URL) {
        player = AVPlayer(url: url)
    }

    deinit {
        player.pause()
    }
}

private struct PPMessagingVideoPlayer: View {
    @StateObject private var model: PPMessagingVideoPlayerModel

    init(url: URL) {
        _model = StateObject(wrappedValue: PPMessagingVideoPlayerModel(url: url))
    }

    var body: some View {
        VideoPlayer(player: model.player)
            .onAppear { model.player.play() }
            .onDisappear { model.player.pause() }
    }
}

// MARK: - Shape, Canvas, Motion, Formatting

private struct PPMessagingBubbleShape: Shape {
    let isOutgoing: Bool
    let grouping: PPMessagingGrouping

    func path(in rect: CGRect) -> Path {
        let speakerOnPhysicalRight = isOutgoing
        let large: CGFloat = 20
        let joined: CGFloat = 6

        var topLeft = large
        var topRight = large
        var bottomLeft = large
        var bottomRight = large

        let joinsPrevious = grouping == .middle || grouping == .last
        let joinsNext = grouping == .first || grouping == .middle

        if speakerOnPhysicalRight {
            if joinsPrevious { topRight = joined }
            if joinsNext { bottomRight = joined }
            if grouping == .single || grouping == .last { bottomRight = 9 }
        } else {
            if joinsPrevious { topLeft = joined }
            if joinsNext { bottomLeft = joined }
            if grouping == .single || grouping == .last { bottomLeft = 9 }
        }

        return Path(
            PPMessagingRoundedPath.path(
                rect: rect,
                topLeft: topLeft,
                topRight: topRight,
                bottomRight: bottomRight,
                bottomLeft: bottomLeft
            ).cgPath
        )
    }
}

private enum PPMessagingRoundedPath {
    static func path(
        rect: CGRect,
        topLeft: CGFloat,
        topRight: CGFloat,
        bottomRight: CGFloat,
        bottomLeft: CGFloat
    ) -> UIBezierPath {
        let path = UIBezierPath()
        path.move(to: CGPoint(x: rect.minX + topLeft, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - topRight, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY + topRight),
            controlPoint: CGPoint(x: rect.maxX, y: rect.minY)
        )
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - bottomRight))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX - bottomRight, y: rect.maxY),
            controlPoint: CGPoint(x: rect.maxX, y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: rect.minX + bottomLeft, y: rect.maxY))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX, y: rect.maxY - bottomLeft),
            controlPoint: CGPoint(x: rect.minX, y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + topLeft))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + topLeft, y: rect.minY),
            controlPoint: CGPoint(x: rect.minX, y: rect.minY)
        )
        path.close()
        return path
    }
}

private struct PPMessagingCanvas: View {
    let backgroundImage: UIImage?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    var body: some View {
        ZStack {
            PPMessagingPalette.canvas

            WorldGlassBackground(
                style: .default,
                intensity: allowsAmbientDetail
                    ? (colorScheme == .dark ? 0.10 : 0.10)
                    : 0.02,
                isFaded: true//backgroundImage != nil
            )

            if allowsAmbientDetail {

                RadialGradient(
                    colors: [PPMessagingPalette.canvasWarmField, .clear],
                    center: .topTrailing,
                    startRadius: 0,
                    endRadius: 310
                )

                RadialGradient(
                    colors: [PPMessagingPalette.canvasSignalField, .clear],
                    center: .bottomLeading,
                    startRadius: 10,
                    endRadius: 360
                )

                PPMessagingThreadField()
                    .opacity(backgroundImage == nil ? 0.76 : 0.22)
            }

            if let backgroundImage {
                GeometryReader { proxy in
                    Image(uiImage: backgroundImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .clipped()
                        .saturation(0.38)
                        .contrast(0.94)
                        .opacity(colorScheme == .dark ? 0.18 : 0.25)
                        .id(ObjectIdentifier(backgroundImage))
                        .transition(.opacity)
                }

                PPMessagingPalette.canvas
                    .opacity(colorScheme == .dark ? 0.30 : 0.34)
            }
        }
        .animation(reduceMotion ? nil : .timingCurve(0.23, 1, 0.32, 1, duration: 0.24), value: backgroundImage.map(ObjectIdentifier.init))
        .accessibilityHidden(true)
    }

    private var allowsAmbientDetail: Bool {
        !reduceTransparency && colorSchemeContrast == .standard
    }
}

private struct PPMessagingThreadField: View {
    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size

            ZStack {
                Path { path in
                    path.move(to: point(x: 0.04, y: 0.20, in: size))
                    path.addCurve(
                        to: point(x: 0.96, y: 0.56, in: size),
                        control1: point(x: 0.28, y: 0.06, in: size),
                        control2: point(x: 0.70, y: 0.76, in: size)
                    )
                }
                .stroke(
                    LinearGradient(
                        colors: [
                            .clear,
                            PPMessagingPalette.threadLine,
                            PPMessagingPalette.highlight.opacity(0.06),
                            .clear
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    ),
                    style: StrokeStyle(lineWidth: 0.8, lineCap: .round)
                )

                Path { path in
                    path.move(to: point(x: 0.13, y: 0.84, in: size))
                    path.addCurve(
                        to: point(x: 0.87, y: 0.16, in: size),
                        control1: point(x: 0.34, y: 0.98, in: size),
                        control2: point(x: 0.62, y: 0.02, in: size)
                    )
                }
                .stroke(
                    PPMessagingPalette.threadLine.opacity(0.62),
                    style: StrokeStyle(lineWidth: 0.6, lineCap: .round)
                )

                Circle()
                    .fill(PPMessagingPalette.highlight.opacity(0.09))
                    .frame(width: 7, height: 7)
                    .position(point(x: 0.22, y: 0.20, in: size))

                Circle()
                    .fill(PPMessagingPalette.threadLine.opacity(0.86))
                    .frame(width: 5, height: 5)
                    .position(point(x: 0.80, y: 0.60, in: size))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func point(x: CGFloat, y: CGFloat, in size: CGSize) -> CGPoint {
        CGPoint(
            x: size.width * (layoutDirection == .rightToLeft ? 1 - x : x),
            y: size.height * y
        )
    }
}

private struct PPMessagingComposerBackdrop: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(
                colors: [
                    .clear,
                    PPMessagingPalette.composerBackdrop.opacity(0.42),
                    PPMessagingPalette.composerBackdrop.opacity(0.96)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            if allowsAmbientDetail {
                RadialGradient(
                    colors: [PPMessagingPalette.canvasSignalField.opacity(0.44), .clear],
                    center: .bottom,
                    startRadius: 0,
                    endRadius: 240
                )
            }

            LinearGradient(
                colors: [.clear, PPMessagingPalette.hairline, .clear],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(height: 0.5)
        }
        .ignoresSafeArea(edges: .bottom)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var allowsAmbientDetail: Bool {
        !reduceTransparency && colorSchemeContrast == .standard
    }
}

private typealias PPMessagingPressButtonStyle = PurePetsMessagingPressButtonStyle

extension View {
    @ViewBuilder
    func ppInteractiveKeyboardDismissal() -> some View {
        if #available(iOS 16.0, *) {
            scrollDismissesKeyboard(.interactively)
        } else {
            self
        }
    }

    @ViewBuilder
    func ppMessagingAccessibilityAction(
        enabled: Bool,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        if enabled {
            accessibilityAction(named: Text(label), action)
        } else {
            self
        }
    }
}

private enum PPMessagingTextDirection {
    static func resolve(
        _ text: String,
        fallback: LayoutDirection
    ) -> LayoutDirection {
        for scalar in text.unicodeScalars {
            if isRightToLeft(scalar.value) {
                return .rightToLeft
            }
            if CharacterSet.letters.contains(scalar) {
                return .leftToRight
            }
        }
        return fallback
    }

    private static func isRightToLeft(_ value: UInt32) -> Bool {
        switch value {
        case 0x0590...0x08FF,
             0xFB1D...0xFDFF,
             0xFE70...0xFEFF,
             0x10800...0x10FFF:
            return true
        default:
            return false
        }
    }
}

private enum PPMessagingFormatters {
    static func time(_ date: Date) -> String {
        active.time.string(from: date)
    }

    static func dateSeparator(_ date: Date) -> String {
        active.dateSeparator.string(from: date)
    }

    static func accessibleDate(_ date: Date) -> String {
        active.accessibleDate.string(from: date)
    }

    private static var active: FormatterSet {
        Language.isRTL() ? arabic : english
    }

    private static let arabic = FormatterSet(locale: Locale(identifier: "ar_QA"))
    private static let english = FormatterSet(locale: Locale(identifier: "en_QA"))

    private struct FormatterSet {
        let time: DateFormatter
        let dateSeparator: DateFormatter
        let accessibleDate: DateFormatter

        init(locale: Locale) {
            time = Self.makeTime(locale: locale)
            dateSeparator = Self.makeDateSeparator(locale: locale)
            accessibleDate = Self.makeAccessibleDate(locale: locale)
        }

        private static func makeTime(locale: Locale) -> DateFormatter {
            let formatter = DateFormatter()
            formatter.locale = locale
            formatter.timeStyle = .short
            formatter.dateStyle = .none
            return formatter
        }

        private static func makeDateSeparator(locale: Locale) -> DateFormatter {
            let formatter = DateFormatter()
            formatter.locale = locale
            formatter.setLocalizedDateFormatFromTemplate("EEE d MMM")
            return formatter
        }

        private static func makeAccessibleDate(locale: Locale) -> DateFormatter {
            let formatter = DateFormatter()
            formatter.locale = locale
            formatter.dateStyle = .full
            formatter.timeStyle = .none
            return formatter
        }
    }

}

enum PPMessagingPalette {
    static let canvasUIColor = UIColor { traits in
        let increasedContrast = traits.accessibilityContrast == .high
        if traits.userInterfaceStyle == .dark {
            return UIColor(
                red: increasedContrast ? 0.018 : 0.041,
                green: increasedContrast ? 0.020 : 0.045,
                blue: increasedContrast ? 0.021 : 0.047,
                alpha: 1
            )
        }
        return UIColor(
            red: increasedContrast ? 0.930 : 0.956,
            green: increasedContrast ? 0.918 : 0.946,
            blue: increasedContrast ? 0.895 : 0.928,
            alpha: 1
        )
    }

    static let canvas = PurePetsMessagingTheme.canvas
    static let composerBackdrop = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.041, green: 0.045, blue: 0.047, alpha: 0.975)
            : UIColor(red: 0.956, green: 0.946, blue: 0.928, alpha: 0.975)
    })
    static let primaryText = Color.ppTextPrimary
    static let secondaryText = Color.ppTextSecondary
    static let inverseText = Color(UIColor.systemBackground)
    static let outgoingText = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark ? .white : UIColor(white: 0.98, alpha: 1)
    })
    static let outgoingSecondary = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(white: 1.0, alpha: 0.74)
            : UIColor(white: 1.0, alpha: 0.78)
    })
    static let incomingBubble = PurePetsMessagingTheme.incomingSurface
    static let outgoingBubble = PurePetsMessagingTheme.outgoingBubbleSurface
    static let incomingStroke = PurePetsMessagingTheme.incomingBubbleStroke
    static let outgoingStroke = PurePetsMessagingTheme.outgoingBubbleStroke
    static let controlSurface = PurePetsMessagingTheme.surfaceRaised.opacity(0.82)
    static let controlStroke = PurePetsMessagingTheme.surfaceStroke
    static let sheetSurface = PurePetsMessagingTheme.surface
    static let shadow = PurePetsMessagingTheme.messageShadow
    static let hairline = Color.ppSeparator.opacity(0.72)
    static let separatorSurface = PurePetsMessagingTheme.surfaceRaised.opacity(0.88)
    static let mediaPlaceholder = Color.ppSecondarySurface
    static let online = Color.ppSuccess
    static let failure = Color.ppError
    static let highlight = PurePetsMessagingTheme.signal
    static let incomingReplySurface = PurePetsMessagingTheme.replySurface
    static let outgoingReplySurface = Color.white.opacity(0.09)
    static let warningSurface = Color(UIColor.systemOrange).opacity(0.11)
    static let warningText = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor.systemOrange
            : UIColor.systemOrange.darker(by: 0.22)
    })
    static let avatarStroke = PurePetsMessagingTheme.surfaceStroke
    static let avatarTop = PurePetsMessagingTheme.avatarSurface
    static let avatarBottom = PurePetsMessagingTheme.avatarDepth
    static let avatarLogoSurface = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(white: 0.92, alpha: 1)
            : UIColor.white
    })
    static let canvasWarmField = PurePetsMessagingTheme.ambientWarm
    static let canvasSignalField = PurePetsMessagingTheme.ambientSignal
    static let threadLine = Color(UIColor { traits in
        let increasedContrast = traits.accessibilityContrast == .high
        return traits.userInterfaceStyle == .dark
            ? UIColor(white: 1, alpha: increasedContrast ? 0.10 : 0.045)
            : UIColor(white: 0, alpha: increasedContrast ? 0.11 : 0.042)
    })
}

private extension UIColor {
    func darker(by amount: CGFloat) -> UIColor {
        var hue: CGFloat = 0
        var saturation: CGFloat = 0
        var brightness: CGFloat = 0
        var alpha: CGFloat = 0
        guard getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha) else {
            return self
        }
        return UIColor(
            hue: hue,
            saturation: saturation,
            brightness: max(brightness - amount, 0),
            alpha: alpha
        )
    }
}

private extension View {
    @ViewBuilder
    func messagingScrollIndicatorsHidden() -> some View {
        if #available(iOS 16.0, *) {
            self.scrollIndicators(.hidden)
        } else {
            self
        }
    }

    @ViewBuilder
    func messagingPresentationBackgroundClear() -> some View {
        if #available(iOS 16.4, *) {
            self.presentationBackground(.clear)
        } else {
            self
        }
    }
}
