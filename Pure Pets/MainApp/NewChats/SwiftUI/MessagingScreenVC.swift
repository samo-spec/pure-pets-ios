import Combine
import PurePetsMessagingCore
import PurePetsMessagingUI
import SwiftUI
import UIKit

import FirebaseAuth
import os.signpost

// A single modal presentation spans lookup, validation and the real transcript.
// No placeholder thread, composer, read receipt or listener exists during lookup.
private final class ChatOpeningState: ObservableObject {
    @Published var problem: String?
    let heading: String

    init(_ heading: String) { self.heading = heading }
}

private struct ChatOpeningView: View {
    @ObservedObject var state: ChatOpeningState
    let cancel: () -> Void
    let retry: () -> Void

    private func text(_ key: String) -> String {
        Language.get(key, alter: key) ?? NSLocalizedString(key, comment: "")
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button(action: cancel) {
                    Image(systemName: "chevron.backward")
                        .font(.body.weight(.semibold))
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(text("chat.cancel"))
                .accessibilityIdentifier("pp.chat.open.cancel")
                Text(state.heading)
                    .font(.headline)
                    .lineLimit(2)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .foregroundStyle(PPMessagingPalette.primaryText)
            Divider()
            GeometryReader { bounds in
                ScrollView {
                    VStack(spacing: 16) {
                        if let problem = state.problem {
                            Text(text("chat_start_failed_title"))
                                .font(.headline)
                                .accessibilityAddTraits(.isHeader)
                            Text(problem)
                                .foregroundStyle(PPMessagingPalette.secondaryText)
                                .fixedSize(horizontal: false, vertical: true)
                            Button(text("Retry"), action: retry)
                                .buttonStyle(.borderedProminent)
                                .controlSize(.large)
                                .accessibilityIdentifier("pp.chat.open.retry")
                        } else {
                            ProgressView {
                                Text(text("support_hub_opening"))
                                    .font(.body)
                                    .foregroundStyle(PPMessagingPalette.secondaryText)
                            }
                            .accessibilityIdentifier("pp.chat.open.progress")
                        }
                    }
                    .multilineTextAlignment(.center)
                    .padding(24)
                    .frame(maxWidth: .infinity, minHeight: bounds.size.height)
                }
            }
        }
        .background(Color(uiColor: .systemBackground).ignoresSafeArea())
        .tint(PurePetsMessagingTheme.signal)
        .environment(\.layoutDirection, (Language.currentLanguageCode() ?? "en").hasPrefix("ar") ? .rightToLeft : .leftToRight)
        .accessibilityAction(.escape, cancel)
    }
}

@objc(PPChatOpeningController)
final class PPChatOpeningController: UIViewController {
    private static let byWindow = NSMapTable<UIWindow, PPChatOpeningController>.weakToWeakObjects()
    private static let log = OSLog(subsystem: Bundle.main.bundleIdentifier ?? "PurePets", category: "ChatOpen")
    private let trace = OSSignpostID(log: PPChatOpeningController.log)
    private weak var sourceWindow: UIWindow?
    private var state = ChatOpeningState("")
    private var accountID = ""
    private var validation: (() -> Bool)?
    private var resolve: ((PPChatOpeningController, Int) -> Void)?
    private var completion: ((Bool) -> Void)?
    private var authHandle: AuthStateDidChangeListenerHandle?
    private var timeout: DispatchWorkItem?
    private var generation = 0
    private var active = false
    private var visible = false
    private var closing = false
    private var pending: PPMessagingSwiftUIHostController?

    @objc(presentFrom:heading:accountID:validation:resolve:completion:)
    static func present(from presenter: UIViewController, heading: String, accountID: String,
                        validation: (() -> Bool)?,
                        resolve: @escaping (PPChatOpeningController, Int) -> Void,
                        completion: ((Bool) -> Void)?) {
        // UIKit can invoke the support action while its menu still occupies
        // the presentation slot. Join that dismissal, never stack on the menu.
        let launch = { [weak presenter] in
            guard let presenter else { completion?(false); return }
            show(from: presenter, heading: heading, accountID: accountID,
                 validation: validation, resolve: resolve, completion: completion)
        }
        if let menu = presenter.presentedViewController, menu is UIAlertController || menu.isBeingDismissed {
            DispatchQueue.main.async {
                guard let transition = menu.transitionCoordinator, menu.isBeingDismissed else {
                    launch()
                    return
                }
                let joined = transition.animate(alongsideTransition: nil) { context in
                    if context.isCancelled { completion?(false) }
                    else { DispatchQueue.main.async(execute: launch) }
                }
                if !joined { launch() }
            }
        } else {
            launch()
        }
    }

    private static func show(from presenter: UIViewController, heading: String, accountID: String,
                             validation: (() -> Bool)?,
                             resolve: @escaping (PPChatOpeningController, Int) -> Void,
                             completion: ((Bool) -> Void)?) {
        let top = (presenter as? UINavigationController)?.topViewController ?? presenter
        guard let window = presenter.viewIfLoaded?.window,
              byWindow.object(forKey: window) == nil,
              !(top is PPChatOpeningController), !(top is PPMessagingSwiftUIHostController),
              !presenter.isBeingDismissed, !presenter.isMovingFromParent,
              presenter.presentedViewController == nil,
              Auth.auth().currentUser?.uid == accountID, validation?() != false else {
            completion?(false)
            return
        }

        let screen = PPChatOpeningController()
        screen.sourceWindow = window
        byWindow.setObject(screen, forKey: window)
        screen.state = ChatOpeningState(heading)
        screen.accountID = accountID
        screen.validation = validation
        screen.resolve = resolve
        screen.completion = completion
        let nav = PPNavigationController(rootViewController: screen)
        nav.modalPresentationStyle = .fullScreen
        nav.modalPresentationCapturesStatusBarAppearance = true
        nav.setNavigationBarHidden(true, animated: false)
        os_signpost(.begin, log: log, name: "Open conversation", signpostID: screen.trace)
        presenter.present(nav, animated: !UIAccessibility.isReduceMotionEnabled)
        guard nav.presentingViewController != nil else {
            screen.finish(false)
            return
        }
        screen.authHandle = Auth.auth().addStateDidChangeListener { [weak screen] _, current in
            guard let screen, current?.uid != screen.accountID else { return }
            screen.cancel()
        }
        screen.start()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        let host = UIHostingController(rootView: ChatOpeningView(
            state: state, cancel: { [weak self] in self?.cancel() },
            retry: { [weak self] in self?.start() }
        ))
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        visible = true
        os_signpost(.event, log: Self.log, name: "Opening screen visible", signpostID: trace)
        if closing { dismissOpening() } else { showIfReady() }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        visible = false
        if !closing && (isBeingDismissed || navigationController?.isBeingDismissed == true ||
                        navigationController?.presentingViewController == nil) {
            finish(false)
        }
    }

    private var valid: Bool {
        Auth.auth().currentUser?.uid == accountID && validation?() != false &&
            navigationController?.topViewController === self &&
            navigationController?.isBeingDismissed == false
    }

    private func start() {
        guard !active, !closing, pending == nil else { return }
        guard valid else { cancel(); return }
        state.problem = nil
        generation += 1
        let token = generation
        active = true
        let deadline = DispatchWorkItem { [weak self] in
            self?.fail(token, message: Language.get("connection_timeout_message", alter: "connection_timeout_message") ?? "")
        }
        timeout = deadline
        DispatchQueue.main.asyncAfter(deadline: .now() + 35, execute: deadline)
        resolve?(self, token)
    }

    @objc(isCurrent:)
    func isCurrent(_ token: Int) -> Bool {
        guard active, !closing, generation == token else { return false }
        guard valid else { cancel(); return false }
        return true
    }

    @objc(fail:message:)
    func fail(_ token: Int, message: String) {
        guard isCurrent(token) else { return }
        active = false
        timeout?.cancel()
        state.problem = message
        UIAccessibility.post(notification: .announcement, argument: message)
    }

    @objc(accept:chat:)
    func accept(_ token: Int, chat: PPMessagingSwiftUIHostController) {
        guard isCurrent(token) else { return }
        active = false
        timeout?.cancel()
        pending = chat
        chat.didLoadFirstPage = { [trace] in
            os_signpost(.event, log: Self.log, name: "First history snapshot applied", signpostID: trace)
        }
        os_signpost(.event, log: Self.log, name: "Thread validated", signpostID: trace)
        showIfReady()
    }

    private func showIfReady() {
        guard visible, !closing, let chat = pending, let nav = navigationController else { return }
        guard valid else { cancel(); return }
        closing = true
        pending = nil
        resolve = nil
        // Keep the first-use draft at its source until UIKit confirms the handoff.
        chat.didOpenConversation = { [self] in
            finish(Auth.auth().currentUser?.uid == accountID && validation?() != false)
        }
        nav.setViewControllers([chat], animated: false)
    }

    private func cancel() {
        guard !closing else { return }
        closing = true
        active = false
        pending = nil
        timeout?.cancel()
        if visible { dismissOpening() }
    }

    private func dismissOpening() {
        guard let nav = navigationController, nav.presentingViewController != nil else {
            finish(false)
            return
        }
        nav.dismiss(animated: !UIAccessibility.isReduceMotionEnabled) { [self] in finish(false) }
    }

    private func finish(_ success: Bool) {
        if let sourceWindow, Self.byWindow.object(forKey: sourceWindow) === self {
            Self.byWindow.removeObject(forKey: sourceWindow)
        }
        closing = true
        active = false
        timeout?.cancel()
        if let authHandle { Auth.auth().removeStateDidChangeListener(authHandle) }
        authHandle = nil
        resolve = nil
        validation = nil
        let callback = completion
        completion = nil
        os_signpost(.end, log: Self.log, name: "Open conversation", signpostID: trace, "opened=%d", success ? 1 : 0)
        callback?(success)
    }

    deinit {
        if let authHandle { Auth.auth().removeStateDidChangeListener(authHandle) }
    }
}

// The existing host owns transport and navigation; this view owns presentation only.
struct MessagingScreenVC: View {
    @ObservedObject var state: PPMessagingScreenState
    let relay: PPMessagingActionRelay

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var languageCode = Language.currentLanguageCode() ?? "en"
    @State private var presentedMedia: PPMessagingMessageSnapshot?
    @State private var editingMessage: PPMessagingMessageSnapshot?
    @State private var isStickerPickerPresented = false
    @State private var pendingStickerSheetWorkItem: DispatchWorkItem?
    @State private var hasPositionedInitially = false
    @State private var isAtLatest = true
    @State private var unseenMessageCount = 0
    @State private var paginationAnchorID: String?
    @State private var highlightedMessageID: String?
    @State private var highlightRevision = 0
    @State private var pendingQuoteID: String?
    @State private var quotePagesRemaining = 0
    @State private var quotePageStart: String?
    @State private var activeReplyGestureMessageID: String?
    @State private var replyGestureOffset: CGFloat = 0
    @State private var replyGestureActivityToken = 0
    @State private var replyThresholdReached = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var headerLayoutRevision = 0
    @State private var preservesLatestDuringHeaderLayout = false
    @State private var measuredHeaderHeight: CGFloat = 0
    @StateObject private var packageAudioCoordinator = ConversationAudioCoordinator()
    @State private var unsendEligibilityNow = Date()

    private var contentDirection: LayoutDirection {
        languageCode.hasPrefix("ar") ? .rightToLeft : .leftToRight
    }

    var body: some View {
        VStack(spacing: 0) {
            conversationHeaderInset
                .fixedSize(horizontal: false, vertical: true)
                .background {
                    GeometryReader { headerProxy in
                        Color.clear.preference(
                            key: PPMessagingHeaderHeightPreferenceKey.self,
                            value: headerProxy.size.height
                        )
                    }
                }
                .onPreferenceChange(
                    PPMessagingHeaderHeightPreferenceKey.self,
                    perform: handleMeasuredHeaderHeightChange
                )

            // Measure only the reading area between the intrinsic header and
            // composer, so short transcripts can rest against the writing edge.
            GeometryReader { viewport in
                conversationContent(
                    availableWidth: viewport.size.width,
                    minimumHeight: viewport.size.height
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                if state.keyboardIsPresented {
                    UIApplication.shared.sendAction(
                        #selector(UIResponder.resignFirstResponder),
                        to: nil,
                        from: nil,
                        for: nil
                    )
                }
            }

            composerRegion
        }
        .background {
            MessagingPageBackground(backgroundImage: state.backgroundImage)
                .ignoresSafeArea()
        }
        .accessibilityAction(named: Text(localized("chat_keyboard_dismiss"))) {
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        }
        .accessibilityIdentifier("pp.messaging.screen")
        .environment(
            \.layoutDirection,
            contentDirection
        )
        .environment(\.locale, Locale(identifier: languageCode))
        .onAppear {
            refreshLanguage()
        }
        .onReceive(
            NotificationCenter.default.publisher(
                for: Notification.Name("LanguageDidChangeNotification")
            )
        ) { _ in
            refreshLanguage()
        }
        .onReceive(
            NotificationCenter.default.publisher(
                for: Notification.Name("PPLanguageDidChangeNotification")
            )
        ) { _ in
            refreshLanguage()
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            unsendEligibilityNow = Date()
            while !Task.isCancelled {
                do { try await Task.sleep(nanoseconds: 30_000_000_000) }
                catch { return }
                guard !Task.isCancelled, scenePhase == .active else { return }
                unsendEligibilityNow = Date()
            }
        }
        .onChange(of: scenePhase) { phase in
            if phase != .active {
                cancelReplyGesture()
                packageAudioCoordinator.stopAll()
            }
        }
        .onDisappear {
            pendingStickerSheetWorkItem?.cancel()
            pendingStickerSheetWorkItem = nil
            packageAudioCoordinator.stopAll()
        }
        .onChange(of: state.keyboardIsPresented) { presented in
            if presented {
                pendingStickerSheetWorkItem?.cancel()
                pendingStickerSheetWorkItem = nil
            }
        }
        .sheet(item: $editingMessage) { message in
            MessagingEditSheet(original: message, state: state, relay: relay) {
                editingMessage = nil
            }
            .environment(\.layoutDirection, contentDirection)
            .environment(\.locale, Locale(identifier: languageCode))
        }
        .sheet(isPresented: $isStickerPickerPresented) {
            PPMessageStickerStage { sticker, messageID, completion in
                relay.selectSticker(sticker, messageID: messageID, completion: completion)
            }
            .environment(\.layoutDirection, contentDirection)
            .environment(\.locale, Locale(identifier: languageCode))
        }
        .fullScreenCover(item: $presentedMedia) { message in
            PPMessagingMediaViewer(message: message) {
                presentedMedia = nil
            } onSave: {
                relay.request(.saveMedia, messageID: message.id)
            }
        }
    }

    @ViewBuilder
    private var composerRegion: some View {
        if state.isConversationBlocked {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "hand.raised.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(PPMessagingPalette.failure)
                    .accessibilityHidden(true)

                Text(localized("chat.blocked.message"))
                    .font(Font.ppBeirutiSemiBold(size: 15, relativeTo: .body))
                    .foregroundStyle(PPMessagingPalette.primaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .background(Color.ppBackground)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("pp.messaging.composer.blocked")
        } else {
            VStack(spacing: 0) {
                if let pendingCard = state.pendingAttachedOrderCard {
                    PPMessagingPendingOrderBanner(
                        card: pendingCard,
                        onSendNow: { relay.onSendPendingOrderCard?() },
                        onDismiss: { relay.onRemovePendingOrderCard?() }
                    )
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                }

                ChatBarView(
                    state: state.composerState,
                    presentation: .messaging,
                    chatBarHeight: 54,
                    onSendText: { relay.sendText($0) },
                    onCameraTap: { relay.tapCamera() },
                    onVideoTap: { relay.tapVideo() },
                    onContactTap: { relay.tapContact() },
                    contactEnabled: relay.delegate != nil || relay.onContactTap != nil,
                    onStickerTap: { relay.selectSticker($0) },
                    onStickerSend: { sticker, messageID, completion in
                        relay.selectSticker(sticker, messageID: messageID, completion: completion)
                    },
                    onPresentStickerPicker: presentStickerPicker,
                    onSendAudio: { url, duration in
                        relay.sendAudio(url: url, duration: duration)
                    },
                    onCancelReply: {
                        relay.request(.composerCancelledReply)
                    },
                    attachedPhoto: state.attachedPhoto,
                    onRemovePhoto: { state.attachedPhoto = nil },
                    onSendPhoto: { image, caption in
                        relay.onSendPhoto?(image, caption) ?? false
                    }
                )
                // Preserve the composer's intrinsic expanded height so the
                // transcript GeometryReader cannot squeeze attachment actions
                // underneath the writing row.
                .fixedSize(horizontal: false, vertical: true)
                .layoutPriority(1)
                .accessibilityIdentifier("pp.messaging.composer")
                .onReceive(state.composerState.$message.dropFirst()) { text in
                    relay.delegate?.messagingHostDidChangeText(text)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 8)
            }
            .background {
                Color.ppBackground
            }
        }
    }

    private func presentStickerPicker() {
        pendingStickerSheetWorkItem?.cancel()
        pendingStickerSheetWorkItem = nil

        if state.keyboardIsPresented {
            UIApplication.shared.sendAction(
                #selector(UIResponder.resignFirstResponder),
                to: nil,
                from: nil,
                for: nil
            )
            let workItem = DispatchWorkItem {
                pendingStickerSheetWorkItem = nil
                isStickerPickerPresented = true
            }
            pendingStickerSheetWorkItem = workItem
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: workItem)
        } else {
            isStickerPickerPresented = true
        }
    }

    @ViewBuilder
    private var conversationHeaderInset: some View {
        VStack(spacing: 0) {
            PPMessagingHeader(
                state: state,
                relay: relay,
                onExpansionChanged: handleHeaderExpansionChange
            )

            if state.connectionInterrupted {
                PPMessagingConnectionRibbon {
                    relay.request(.retryConnection)
                }
                .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
            }
        }
    }

    private func refreshLanguage() {
        let nextLanguageCode = Language.currentLanguageCode() ?? "en"
        guard nextLanguageCode != languageCode else { return }
        languageCode = nextLanguageCode
    }

    private func handleHeaderExpansionChange(_: Bool) {
        guard hasPositionedInitially else { return }
        preservesLatestDuringHeaderLayout = isAtLatest
        guard preservesLatestDuringHeaderLayout else { return }
        headerLayoutRevision &+= 1
    }

    private func handleMeasuredHeaderHeightChange(_ height: CGFloat) {
        guard height > 0 else { return }
        if measuredHeaderHeight == 0 {
            measuredHeaderHeight = height
            return
        }

        // Expansion already publishes before its state mutation. This path
        // covers other real inset changes such as language, Dynamic Type,
        // context reflow, and the connection ribbon. Once preservation begins,
        // intermediate animation frames are ignored until the existing settle.
        guard abs(height - measuredHeaderHeight) > 0.5,
              hasPositionedInitially,
              isAtLatest,
              !preservesLatestDuringHeaderLayout else { return }
        measuredHeaderHeight = height
        preservesLatestDuringHeaderLayout = true
        headerLayoutRevision &+= 1
    }

    @ViewBuilder
    private func conversationContent(availableWidth: CGFloat, minimumHeight: CGFloat) -> some View {
        if state.isLoading && state.messages.isEmpty {
            MessagingPageState(kind: .loading, action: {})
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if state.connectionInterrupted && state.messages.isEmpty {
            MessagingPageState(kind: .offline) {
                relay.request(.retryConnection)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if state.initialLoadCompleted && state.messages.isEmpty {
            MessagingPageState(kind: .empty) {
                state.composerState.isFocusedTrigger = true
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            messageScroller(availableWidth: availableWidth, minimumHeight: minimumHeight)
        }
    }

    private func messageScroller(availableWidth: CGFloat, minimumHeight: CGFloat) -> some View {
        ScrollViewReader { proxy in
            ZStack(alignment: .bottom) {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        Color.clear
                            .frame(height: 1)
                            .id(PPMessagingScrollID.top)
                            .onAppear {
                                guard hasPositionedInitially,
                                      state.canLoadOlder,
                                      !state.isLoadingOlder,
                                      !state.messages.isEmpty else { return }
                                paginationAnchorID = state.messages.first?.id
                                relay.request(.loadOlder)
                            }

                        if state.isLoadingOlder {
                            HStack(spacing: 8) {
                                ProgressView()
                                    .controlSize(.small)
                                    .tint(PPMessagingPalette.highlight)

                                Text(localized("chat_loading_older"))
                                    .font(Font.ppBeirutiMedium(size: 12, relativeTo: .caption))
                                    .foregroundStyle(PPMessagingPalette.secondaryText)
                            }
                            .padding(.horizontal, 12)
                            .frame(minHeight: 32)
                            .background(PPMessagingPalette.separatorSurface, in: Capsule())
                            .overlay {
                                Capsule()
                                    .strokeBorder(PPMessagingPalette.controlStroke, lineWidth: 0.6)
                            }
                            .padding(.vertical, 10)
                            .accessibilityElement(children: .combine)
                        }

                        ForEach(Array(state.messages.enumerated()), id: \.element.id) { index, message in
                            if needsDateSeparator(at: index) {
                                MessagingDayHeading(date: message.timestamp)
                                    .padding(.vertical, index == 0 ? 8 : 10)
                            }

                            if state.unreadBoundaryMessageID == message.id {
                                MessagingUnreadHeading()
                                    .id(PPMessagingScrollID.unreadBoundary)
                                    .padding(.vertical, 8)
                            }

                            messageRow(message, at: index, width: availableWidth, proxy: proxy)
                                .id(message.id)
                                .accessibilityIdentifier("pp.messaging.message.\(message.id)")
                        }

                        if state.isTyping {
                            MessagingWritingLine(name: state.conversationName)
                                .id(PPMessagingScrollID.typing)
                                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                        }

                        Color.clear
                            .frame(height: 1)
                            .id(PPMessagingScrollID.bottom)
                            .onAppear {
                                isAtLatest = true
                                unseenMessageCount = 0
                            }
                            .onDisappear {
                                if hasPositionedInitially,
                                   !preservesLatestDuringHeaderLayout {
                                    isAtLatest = false
                                }
                            }
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, 10)
                    .padding(.bottom, 16)
                    .frame(minHeight: minimumHeight, alignment: .bottom)
                }
                .background(Color.clear)
                .accessibilityIdentifier("pp.messaging.messages")
                .ppInteractiveKeyboardDismissal()
                .simultaneousGesture(
                    DragGesture(minimumDistance: 6, coordinateSpace: .local)
                        .onChanged { value in
                            guard preservesLatestDuringHeaderLayout,
                                  abs(value.translation.height) >
                                    abs(value.translation.width) else { return }
                            preservesLatestDuringHeaderLayout = false
                            isAtLatest = false
                        }
                )
                .overlayPreferenceValue(
                    ConversationReplyRegions.self
                ) { regions in
                    GeometryReader { geometry in
                        PPMessagingTranscriptReplyPanGesture(
                            targets: state.messages.compactMap { message in
                                guard let anchor = regions[message.id] else {
                                    return nil
                                }
                                return PPMessagingReplyPanTarget(
                                    messageID: message.id,
                                    isOutgoing: message.isOutgoing,
                                    frame: geometry[anchor]
                                )
                            },
                            axisBias: PPMessagingReplyGestureMetrics.axisBias,
                            onChanged: updateReplyGesture,
                            onEnded: { target, horizontal, vertical in
                                finishReplyGesture(
                                    target: target,
                                    horizontalDistance: horizontal,
                                    verticalDistance: vertical,
                                    proxy: proxy
                                )
                            },
                            onCancelled: cancelReplyGesture
                        )
                    }
                }
                .onChange(of: state.initialLoadCompleted) { completed in
                    guard completed else { return }
                    positionInitially(using: proxy)
                }
                .onChange(of: state.messageRevision) { _ in
                    if let media = presentedMedia, state.message(withID: media.id)?.isDeleted == true {
                        presentedMedia = nil
                    }
                    handleMessageRevision(using: proxy)
                }
                .onChange(of: state.connectionInterrupted) { interrupted in
                    if interrupted { pendingQuoteID = nil }
                }
                .onChange(of: state.isTyping) { typing in
                    guard typing, isAtLatest else { return }
                    scrollToLatest(using: proxy, animated: true)
                }
                .onChange(of: state.keyboardIsPresented) { presented in
                    guard presented, isAtLatest else { return }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                        scrollToLatest(using: proxy, animated: !reduceMotion)
                    }
                }
                .onChange(of: state.keyboardExpansionRevision) { _ in
                    // The host publishes keyboard frame expansion. Scroll message list to bottom
                    // so the user's focus and latest messages follow the keyboard expansion.
                    guard hasPositionedInitially, isAtLatest else { return }
                    DispatchQueue.main.async {
                        scrollToLatest(using: proxy, animated: !reduceMotion)
                    }
                }
                .onChange(of: headerLayoutRevision) { revision in
                    guard hasPositionedInitially,
                          preservesLatestDuringHeaderLayout else { return }

                    DispatchQueue.main.async {
                        guard headerLayoutRevision == revision,
                              preservesLatestDuringHeaderLayout else { return }
                        scrollToLatest(using: proxy, animated: false)
                    }
                    DispatchQueue.main.asyncAfter(
                        deadline: .now() + (reduceMotion ? 0.02 : 0.42)
                    ) {
                        guard headerLayoutRevision == revision,
                              preservesLatestDuringHeaderLayout else { return }
                        scrollToLatest(using: proxy, animated: false)
                        preservesLatestDuringHeaderLayout = false
                    }
                }
                .onAppear {
                    if state.initialLoadCompleted {
                        positionInitially(using: proxy)
                    }
                }
                .onDisappear {
                    cancelReplyGesture()
                }

                if !isAtLatest || unseenMessageCount > 0 {
                    MessagingReturnToPresent(count: unseenMessageCount) {
                        scrollToLatest(using: proxy, animated: true)
                    }
                    // Overlay-only placement keeps the button above the date
                    // and composer without changing message scroll insets.
                    .padding(.bottom, 18)
                    .zIndex(2)
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.94).combined(with: .opacity))
                }
            }
        }
    }

    private func positionInitially(using proxy: ScrollViewProxy) {
        guard !hasPositionedInitially else { return }
        DispatchQueue.main.async {
            if state.unreadBoundaryMessageID != nil {
                proxy.scrollTo(PPMessagingScrollID.unreadBoundary, anchor: .top)
                isAtLatest = false
            } else {
                proxy.scrollTo(PPMessagingScrollID.bottom, anchor: .bottom)
                isAtLatest = true
            }
            hasPositionedInitially = true
        }
    }

    private func handleMessageRevision(using proxy: ScrollViewProxy) {
        guard state.initialLoadCompleted else { return }
        if !hasPositionedInitially {
            positionInitially(using: proxy)
            return
        }

        if let id = pendingQuoteID {
            if !state.isLoadingOlder { locateQuote(id, using: proxy) }
            return
        }

        if let anchor = paginationAnchorID,
           state.messages.first?.id != anchor,
           !state.isLoadingOlder {
            DispatchQueue.main.async {
                proxy.scrollTo(anchor, anchor: .top)
                paginationAnchorID = nil
            }
            return
        }

        guard state.latestAppendedCount > 0 else { return }
        if isAtLatest || state.latestAppendContainsOutgoing {
            scrollToLatest(using: proxy, animated: true)
        } else {
            unseenMessageCount += state.latestAppendedCount
        }
    }

    private func scrollToLatest(using proxy: ScrollViewProxy, animated: Bool) {
        let operation = {
            proxy.scrollTo(PPMessagingScrollID.bottom, anchor: .bottom)
            isAtLatest = true
            unseenMessageCount = 0
        }
        if animated && !reduceMotion {
            withAnimation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.28), operation)
        } else {
            operation()
        }
    }

    @ViewBuilder
    private func messageRow(
        _ message: PPMessagingMessageSnapshot,
        at index: Int,
        width: CGFloat,
        proxy: ScrollViewProxy
    ) -> some View {
        if message.isSystemMessage {
            MessagingSystemEventRow(message: message, contentDirection: contentDirection)
                .padding(.bottom, index == state.messages.count - 1 ? 0 : 12)
        } else {
        let position = packageGroupPosition(at: index)
        let starts = position == .isolated || position == .first
        let ends = position == .isolated || position == .last
        let spacing: CGFloat = index == state.messages.count - 1 ? 0 : (ends ? 14 : 4)
        let model = PPMessagingAdapter.chatMessage(
            from: message,
            groupPosition: position,
            replySource: replySource(for: message),
            audioState: audioState(for: message),
            conversationName: state.conversationName
        )
        let perform: (PPMessagingRowAction) -> Void = {
            handleMessageAction($0, message: message, proxy: proxy)
        }
        let actions = SmartMessageCell.Actions(
            onReply: { perform(.reply) },
            onCopy: { perform(.copy) },
            onDelete: { perform(.unsend) },
            onRetry: { perform(.retry) },
            onOpenReply: { _ in perform(.openReplySource) },
            onOpenImage: { _ in perform(.openMedia) },
            onOpenVideo: { _ in perform(.openMedia) },
            onUpdateApp: openAppStore,
            canDelete: message.isUnsendEligible(at: unsendEligibilityNow),
            canForward: false
        )
        let hidesRedundantTextBubble: Bool = {
            guard let orderCard = message.orderCard, !message.isDeleted, message.kind == "text" else {
                return false
            }
            let trimmed = message.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { return true }
            let orderNum = orderCard.orderNumber.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !orderNum.isEmpty else { return false }
            let normalized = trimmed.lowercased()
            let lowerNum = orderNum.lowercased()
            return normalized == "order #\(lowerNum)"
                || normalized == "order \(lowerNum)"
                || normalized == "#\(lowerNum)"
                || normalized == lowerNum
        }()
        VStack(alignment: message.isOutgoing ? .trailing : .leading, spacing: 6) {
            if let orderCard = message.orderCard, !message.isDeleted {
                PPMessagingOrderCardView(
                    card: orderCard,
                    isOutgoing: message.isOutgoing,
                    contentLayoutDirection: contentDirection,
                    onOpenOrder: { relay.onOpenOrder?(orderCard.orderId) }
                )
            }

            if hidesRedundantTextBubble {
                HStack(spacing: 4) {
                    Text(message.timestamp, style: .time)
                        .font(.ppBeirutiMedium(size: 11, relativeTo: .caption2))
                        .foregroundStyle(Color.ppTextSecondary)
                        .monospacedDigit()
                    if message.isOutgoing {
                        Image(systemName: orderCardStatusSymbol(for: message))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(
                                message.failureText != nil
                                    ? PPMessagingPalette.failure
                                    : (message.status >= 3 ? Color.ppPrimary : Color.ppTextSecondary)
                            )
                    }
                }
                .padding(.horizontal, 4)
            } else {
                ConversationPassageRow(
                    message: model,
                    startsPassage: starts,
                    audioCoordinator: packageAudioCoordinator,
                    actions: actions,
                    animatesEntrance: message.animatesEntrance,
                    isHighlighted: highlightedMessageID == message.id,
                    replyOffset: activeReplyGestureMessageID == message.id ? replyGestureOffset : 0,
                    maximumWidth: maximumBubbleWidth(for: message, availableWidth: width),
                    contentLayoutDirection: contentDirection,
                    documentID: message.id,
                    photo: message.isDeleted ? nil : message.localImage,
                    canReply: message.canReply && !state.isConversationBlocked,
                    isUnsending: state.unsendingMessageIDs.contains(message.id),
                    onEdit: editAction(for: message)
                )
                .environment(\.ppMediaLoadingArtwork, loadingArtwork(for: model.payload))
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .padding(.bottom, spacing)
        }
    }

    private func loadingArtwork(for payload: MessagePayload) -> AnyView? {
        switch payload {
        case .image: return AnyView(PPPeekabooMedia(kind: .photo))
        case .sticker: return AnyView(PPPeekabooMedia(kind: .sticker))
        default: return nil
        }
    }

    private func orderCardStatusSymbol(for message: PPMessagingMessageSnapshot) -> String {
        if message.failureText != nil { return "exclamationmark.circle.fill" }
        switch message.status {
        case 3: return "checkmark.circle.fill"
        case 2: return "checkmark.circle"
        case 1: return "checkmark"
        default: return "clock"
        }
    }

    private func editAction(for message: PPMessagingMessageSnapshot) -> (() -> Void)? {
        guard !state.isConversationBlocked, relay.onEdit != nil,
              message.isEditEligible(at: unsendEligibilityNow) else { return nil }
        return {
            guard let current = state.message(withID: message.id),
                  current.isEditEligible(at: Date()), !state.isConversationBlocked,
                  !state.unsendingMessageIDs.contains(message.id) else { return }
            editingMessage = current
        }
    }

    private func handleMessageAction(
        _ action: PPMessagingRowAction,
        message: PPMessagingMessageSnapshot,
        proxy: ScrollViewProxy
    ) {
        switch action {
        case .reply:
            guard !state.isConversationBlocked,
                  !state.unsendingMessageIDs.contains(message.id),
                  state.message(withID: message.id)?.canReply == true else { return }
            relay.request(.reply, messageID: message.id)
        case .copy:
            guard let live = state.message(withID: message.id), !live.isDeleted,
                  !live.text.isEmpty else { return }
            UIPasteboard.general.string = live.text
            relay.request(.copy, messageID: message.id)
        case .unsend:
            relay.request(.unsend, messageID: message.id)
        case .retry:
            relay.request(.retryMessage, messageID: message.id)
        case .save:
            relay.request(.saveMedia, messageID: message.id)
        case .openMedia:
            guard let live = state.message(withID: message.id), !live.isDeleted else { return }
            presentedMedia = live
        case .toggleAudio:
            relay.request(.audioToggle, messageID: message.id)
        case .openReplySource:
            guard let sourceID = state.message(withID: message.id)?.replyToMessageID,
                  sourceID != message.id, !sourceID.isEmpty else { return }
            pendingQuoteID = sourceID
            quotePagesRemaining = 3
            quotePageStart = nil
            locateQuote(sourceID, using: proxy)
        }
    }

    private func locateQuote(_ id: String, using proxy: ScrollViewProxy) {
        guard state.message(withID: id) != nil else {
            if state.isLoadingOlder { return }
            // Limit each tap to three older pages. A missing ID must never
            // trigger unbounded reads, or fall back to a similar-looking row.
            guard state.canLoadOlder, !state.connectionInterrupted,
                  quotePagesRemaining > 0, let first = state.messages.first?.id,
                  first != quotePageStart else {
                pendingQuoteID = nil
                relay.request(.replyUnavailable, messageID: id)
                return
            }
            quotePageStart = first
            quotePagesRemaining -= 1
            relay.request(.loadOlder)
            return
        }
        pendingQuoteID = nil
        paginationAnchorID = nil
        highlightRevision &+= 1
        let revision = highlightRevision
        if reduceMotion {
            proxy.scrollTo(id, anchor: .center)
        } else {
            withAnimation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.28)) {
                proxy.scrollTo(id, anchor: .center)
            }
        }
        highlightedMessageID = id
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            if highlightRevision == revision { highlightedMessageID = nil }
        }
    }

    private func openAppStore() {
        guard let appStoreURL = URL(
            string: "itms-apps://itunes.apple.com/app/id1594016239"
        ) else { return }
        UIApplication.shared.open(appStoreURL)
    }

    private func updateReplyGesture(
        _ target: PPMessagingReplyPanTarget,
        horizontalDistance: CGFloat,
        verticalDistance: CGFloat
    ) {
        replyGestureActivityToken &+= 1
        activeReplyGestureMessageID = target.messageID
        guard horizontalDistance >
                verticalDistance * PPMessagingReplyGestureMetrics.axisBias else {
            replyGestureOffset = 0
            return
        }

        let reached = horizontalDistance >= PPMessagingReplyGestureMetrics.commitThreshold
        if reached && !replyThresholdReached {
            UISelectionFeedbackGenerator().selectionChanged()
        }
        replyThresholdReached = reached
        replyGestureOffset = min(
            max(horizontalDistance, 0),
            PPMessagingReplyGestureMetrics.maximumOffset
        )
    }

    private func finishReplyGesture(
        target: PPMessagingReplyPanTarget,
        horizontalDistance: CGFloat,
        verticalDistance: CGFloat,
        proxy: ScrollViewProxy
    ) {
        let commitsReply =
            activeReplyGestureMessageID == target.messageID &&
            horizontalDistance >= PPMessagingReplyGestureMetrics.commitThreshold &&
            horizontalDistance >
                verticalDistance * PPMessagingReplyGestureMetrics.axisBias

        if commitsReply,
           let message = state.message(withID: target.messageID) {
            handleMessageAction(.reply, message: message, proxy: proxy)
        }
        settleReplyGesture()
    }

    private func cancelReplyGesture() {
        settleReplyGesture()
    }

    private func settleReplyGesture() {
        replyThresholdReached = false
        replyGestureActivityToken &+= 1
        let settlementToken = replyGestureActivityToken
        let messageID = activeReplyGestureMessageID

        guard !reduceMotion else {
            replyGestureOffset = 0
            activeReplyGestureMessageID = nil
            return
        }

        withAnimation(
            .interactiveSpring(
                response: 0.25,
                dampingFraction: 0.88,
                blendDuration: 0.08
            )
        ) {
            replyGestureOffset = 0
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            guard replyGestureActivityToken == settlementToken,
                  activeReplyGestureMessageID == messageID else { return }
            activeReplyGestureMessageID = nil
        }
    }

    private func replySource(for message: PPMessagingMessageSnapshot) -> PPMessagingMessageSnapshot? {
        guard let replyID = message.replyToMessageID else { return nil }
        return state.message(withID: replyID)
    }

    private func grouping(at index: Int) -> PPMessagingGrouping {
        guard state.messages.indices.contains(index) else { return .single }
        let message = state.messages[index]
        let previous = index > 0 ? state.messages[index - 1] : nil
        let next = index + 1 < state.messages.count ? state.messages[index + 1] : nil
        let joinsPrevious =
            state.unreadBoundaryMessageID != message.id &&
            (previous.map { canGroup(message, with: $0) } ?? false)
        let joinsNext =
            next?.id != state.unreadBoundaryMessageID &&
            (next.map { canGroup(message, with: $0) } ?? false)

        switch (joinsPrevious, joinsNext) {
        case (false, false): return .single
        case (false, true): return .first
        case (true, true): return .middle
        case (true, false): return .last
        }
    }

    private func packageGroupPosition(at index: Int) -> MessageGroupPosition {
        switch grouping(at: index) {
        case .single: return .isolated
        case .first: return .first
        case .middle: return .middle
        case .last: return .last
        }
    }

    private func canGroup(
        _ message: PPMessagingMessageSnapshot,
        with other: PPMessagingMessageSnapshot
    ) -> Bool {
        guard !message.isSystemMessage,
              !other.isSystemMessage,
              message.senderID == other.senderID,
              groupingFamily(for: message) == groupingFamily(for: other),
              Calendar.current.isDate(message.timestamp, inSameDayAs: other.timestamp) else {
            return false
        }
        return abs(message.timestamp.timeIntervalSince(other.timestamp)) <= 5 * 60
    }

    private func groupingFamily(
        for message: PPMessagingMessageSnapshot
    ) -> String {
        // A quote is a complete conversational thought, not a continuation of
        // the preceding short text run. Keeping it isolated also gives the
        // reply source and terminal delivery metadata a stable layout contract.
        if message.replyToMessageID != nil {
            return "reply:\(message.id)"
        }
        if message.isDeleted { return "deleted:\(message.id)" }
        switch message.kind {
        case "image", "video":
            return "media"
        case "audio":
            return "voice"
        case "sticker":
            return "sticker"
        default:
            return "text"
        }
    }

    private func maximumBubbleWidth(
        for message: PPMessagingMessageSnapshot,
        availableWidth: CGFloat
    ) -> CGFloat {
        let transcriptWidth = max(availableWidth - 24, 220)
        if dynamicTypeSize.isAccessibilitySize {
            return max(120, min(transcriptWidth - 16, 560))
        }

        switch message.kind {
        case "audio":
            return min(max(transcriptWidth * 0.70, 244), 272)
        case "image", "video":
            return min(max(transcriptWidth * 0.74, 238), 288)
        case "sticker":
            return min(max(transcriptWidth * 0.54, 194), 224)
        default:
            return max(120, min(transcriptWidth - 32, 480))
        }
    }

    private func needsDateSeparator(at index: Int) -> Bool {
        guard index > 0, state.messages.indices.contains(index) else { return true }
        return !Calendar.current.isDate(
            state.messages[index].timestamp,
            inSameDayAs: state.messages[index - 1].timestamp
        )
    }

    private func audioState(for message: PPMessagingMessageSnapshot) -> PPMessagingAudioState {
        guard state.audioMessageID == message.id else {
            return .init(
                progress: 0,
                duration: message.duration,
                isPlaying: false,
                isLoading: false
            )
        }
        return .init(
            progress: state.audioProgress,
            duration: state.audioDuration > 0 ? state.audioDuration : message.duration,
            isPlaying: state.audioPlaying,
            isLoading: state.audioLoading
        )
    }

    private func localized(_ key: String) -> String {
        Language.get(key, alter: key) ?? NSLocalizedString(key, comment: "")
    }
}

/// Editing never borrows the composer. A draft photo, text and selected
/// reply remain attached to the next message when this sheet is dismissed.
private struct MessagingEditSheet: View {
    let original: PPMessagingMessageSnapshot
    @ObservedObject var state: PPMessagingScreenState
    let relay: PPMessagingActionRelay
    let close: () -> Void
    @Environment(\.layoutDirection) private var layoutDirection
    @FocusState private var focused: Bool
    @State private var draft: String
    @State private var saving = false
    @State private var failed = false
    @State private var now = Date()

    init(original: PPMessagingMessageSnapshot, state: PPMessagingScreenState,
         relay: PPMessagingActionRelay, close: @escaping () -> Void) {
        self.original = original
        self.state = state
        self.relay = relay
        self.close = close
        _draft = State(initialValue: original.text)
    }

    private var text: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isPhoto: Bool { original.kind == "image" }
    private var title: String { localized(isPhoto ? "chat_edit_caption" : "chat_edit_message") }
    private var live: PPMessagingMessageSnapshot? { state.message(withID: original.id) }
    private var unavailable: Bool {
        state.isConversationBlocked || state.unsendingMessageIDs.contains(original.id) ||
            live?.isEditEligible(at: now) != true || live?.editRevision != original.editRevision
    }
    private var errorKey: String? {
        if saving { return nil }
        if unavailable { return "chat_edit_unavailable" }
        if text.utf16.count > 4000 { return "chat_message_too_long" }
        return failed ? "chat_edit_failed" : nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                PPSheetBackButton(action: close)
                    .accessibilityLabel(localized("chat.cancel"))
                    .disabled(saving)
                Spacer(minLength: 0)
                if saving {
                    ProgressView().accessibilityLabel(localized("chat_edit_saving"))
                } else {
                    Button(localized("chat_edit_save"), action: save)
                        .disabled(unavailable || text == original.text ||
                            (!isPhoto && text.isEmpty) || text.utf16.count > 4000)
                }
            }
            .font(.ppBeirutiSemiBold(size: 17, relativeTo: .body))
            .frame(minHeight: 44)

            HStack(spacing: 12) {
                if isPhoto && live?.isDeleted == false {
                    Group {
                        if let photo = original.localImage {
                            Image(uiImage: photo).resizable().scaledToFill()
                        } else if let url = original.thumbnailURL ?? original.mediaURL {
                            AsyncImage(url: url) { phase in
                                switch phase {
                                case .success(let image): image.resizable().scaledToFill()
                                case .empty: PPPeekabooMedia(kind: .photo)
                                default: Image(systemName: "photo")
                                }
                            }
                            .id(url)
                        } else {
                            Image(systemName: "photo")
                        }
                    }
                    .frame(width: 52, height: 52)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.ppBeirutiSemiBold(size: 21, relativeTo: .title3))
                        .accessibilityAddTraits(.isHeader)
                    Text(original.timestamp, style: .time)
                        .font(.ppBeirutiRegular(size: 14, relativeTo: .subheadline))
                        .foregroundStyle(.secondary)
                }
            }

            TextEditor(text: $draft)
                .font(.ppBeirutiRegular(size: 18, relativeTo: .body))
                .environment(\.layoutDirection, PurePetsMessageTextDirection.resolve(draft, fallback: layoutDirection))
                .focused($focused)
                .disabled(saving || unavailable)
                .accessibilityLabel(title)
                .padding(6)
                .background(Color(uiColor: .systemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .strokeBorder(PurePetsMessagingTheme.signal.opacity(focused ? 0.55 : 0.18))
                        .allowsHitTesting(false)
                }
                .onChange(of: draft) { _ in failed = false }
            if let errorKey {
                Text(localized(errorKey))
                    .font(.ppBeirutiMedium(size: 15, relativeTo: .subheadline))
                    .foregroundStyle(PurePetsMessagingTheme.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .tint(PurePetsMessagingTheme.signal)
        .interactiveDismissDisabled(saving || draft != original.text)
        .onAppear {
            if live?.isDeleted != false { close() }
            else { focused = true }
        }
        .onChange(of: live?.isDeleted) { deleted in
            if deleted != false { close() }
        }
        .task {
            while !Task.isCancelled {
                do { try await Task.sleep(nanoseconds: 5_000_000_000) }
                catch { return }
                now = Date()
            }
        }
        .modifier(MessagingEditorHeight())
    }

    private func save() {
        guard !saving, !unavailable, let edit = relay.onEdit else { return }
        saving = true
        failed = false
        edit(original, text) { accepted in
            saving = false
            if accepted { close() }
            else { failed = true }
        }
    }

    private func localized(_ key: String) -> String {
        Language.get(key, alter: key) ?? NSLocalizedString(key, comment: "")
    }
}

private struct MessagingEditorHeight: ViewModifier {
    @Environment(\.dynamicTypeSize) private var typeSize

    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOS 16.0, *), !typeSize.isAccessibilitySize {
            content.presentationDetents([.medium, .large])
        } else {
            content
        }
    }
}

private struct MessagingPageBackground: View {
    let backgroundImage: UIImage?

    var body: some View {
        ZStack {
            Color.ppBackground
            if let backgroundImage {
                Image(uiImage: backgroundImage)
                    .resizable()
                    .scaledToFill()
                    .opacity(0.06)
                    .clipped()
            }
        }
        .accessibilityHidden(true)
    }
}

/// Actual remote typing, expressed as an unfinished line on the same page.
/// The schedule is suspended with the surface, Reduce Motion and Low Power Mode.
private struct MessagingWritingLine: View {
    let name: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled

    var body: some View {
        HStack(spacing: 12) {
            TimelineView(.animation(minimumInterval: 1.0 / 12, paused: reduceMotion || lowPower || scenePhase != .active)) { timeline in
                let phase = reduceMotion || lowPower || scenePhase != .active
                    ? 0.5 : (sin(timeline.date.timeIntervalSinceReferenceDate * 4) + 1) / 2
                HStack(alignment: .bottom, spacing: 4) {
                    ForEach(0..<3, id: \.self) { index in
                        Capsule()
                            .fill(Color.ppPrimary.opacity(index == 2 ? 0.45 : 1))
                            .frame(width: CGFloat(8 + index * 4), height: 2)
                            .scaleEffect(x: index == 2 ? 0.55 + phase * 0.45 : 1, anchor: .leading)
                    }
                }
            }
            .frame(width: 48, height: 16)
            .accessibilityHidden(true)
            Text(String(format: messagingCopy("chat_typing_format"), "\u{2068}\(name)\u{2069}"))
                .font(.ppBeirutiMedium(size: 14, relativeTo: .subheadline))
                .foregroundStyle(Color.ppTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 16)
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
    }
}

private struct MessagingReturnToPresent: View {
    let count: Int
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                if count > 0 {
                    Text(count, format: .number)
                        .monospacedDigit()
                        .foregroundStyle(Color.ppPrimary)
                }
                Text(messagingCopy("chat_return_to_present"))
                    .fixedSize(horizontal: false, vertical: true)
                Image(systemName: "arrow.down")
                    .accessibilityHidden(true)
            }
            .font(.ppBeirutiSemiBold(size: 15, relativeTo: .subheadline))
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(minHeight: 44)
            .foregroundStyle(Color.ppTextPrimary)
            .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12).strokeBorder(Color.ppSurfaceBorder, lineWidth: 1)
            }
        }
        .buttonStyle(PurePetsMessagingPressButtonStyle())
        .accessibilityIdentifier("pp.messaging.return-to-present")
    }
}

private func messagingCopy(_ key: String) -> String {
    Language.get(key, alter: key) ?? NSLocalizedString(key, comment: "")
}

private struct MessagingPageState: View {
    enum Kind { case loading, empty, offline }
    let kind: Kind
    let action: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if kind == .loading {
                    ProgressView().tint(Color.ppPrimary)
                } else {
                    Image(systemName: kind == .offline ? "wifi.slash" : "pencil.line")
                        .font(.system(size: 36, weight: .ultraLight))
                        .foregroundStyle(Color.ppPrimary)
                        .accessibilityHidden(true)
                }
                Text(messagingCopy(titleKey))
                    .font(.ppBeirutiBold(size: 34, relativeTo: .largeTitle))
                    .foregroundStyle(Color.ppTextPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(messagingCopy(detailKey))
                    .font(.ppBeirutiRegular(size: 18, relativeTo: .body))
                    .foregroundStyle(Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if kind != .loading {
                    Button(action: action) {
                        HStack(spacing: 16) {
                            Text(messagingCopy(kind == .offline ? "KLang_Retry" : "chat_empty_thread_action"))
                                .font(.ppBeirutiSemiBold(size: 18, relativeTo: .headline))
                                .fixedSize(horizontal: false, vertical: true)
                            Image(systemName: kind == .offline ? "arrow.clockwise" : "arrow.down")
                                .accessibilityHidden(true)
                        }
                        .frame(minHeight: 48)
                        .contentShape(Rectangle())
                    }
                    .foregroundStyle(Color.ppPrimary)
                    .buttonStyle(PurePetsMessagingPressButtonStyle())
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: 460, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(32)
            .padding(.top, 32)
        }
    }

    private var titleKey: String {
        switch kind {
        case .loading: return "chat_loading_messages_title"
        case .empty: return "chat_page_empty_title"
        case .offline: return "chat_offline_title"
        }
    }
    private var detailKey: String {
        switch kind {
        case .loading: return "chat_loading_messages_subtitle"
        case .empty: return "chat_page_empty_detail"
        case .offline: return "chat_offline_subtitle"
        }
    }
}

private struct MessagingDayHeading: View {
    let date: Date

    var body: some View {
        HStack(spacing: 16) {
            Group {
                if Calendar.current.isDateInToday(date) { Text(messagingCopy("chat_date_today")) }
                else if Calendar.current.isDateInYesterday(date) { Text(messagingCopy("chat_date_yesterday")) }
                else { Text(date, style: .date) }
            }
            .font(.ppBeirutiSemiBold(size: 13, relativeTo: .caption))
            .fixedSize(horizontal: false, vertical: true)
            Rectangle().fill(Color.ppSurfaceBorder).frame(height: 1)
                .accessibilityHidden(true)
        }
        .foregroundStyle(Color.ppTextSecondary)
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

private struct MessagingUnreadHeading: View {
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "bookmark.fill").accessibilityHidden(true)
            Text(messagingCopy("chat_unread"))
                .font(.ppBeirutiSemiBold(size: 14, relativeTo: .subheadline))
                .fixedSize(horizontal: false, vertical: true)
            Rectangle().fill(Color.ppPrimary.opacity(0.3)).frame(height: 1)
                .accessibilityHidden(true)
        }
        .foregroundStyle(Color.ppPrimary)
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }
}

private struct PPMessagingPendingOrderBanner: View {
    let card: PPMessagingOrderCard
    let onSendNow: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "bag.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.ppPrimary)
                .frame(width: 34, height: 34)
                .background(Color.ppPrimary.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text("#\(card.orderNumber) · \(card.formattedTotal)")
                    .font(.ppBeirutiSemiBold(size: 14, relativeTo: .subheadline))
                    .foregroundStyle(Color.ppTextPrimary)
                    .lineLimit(1)
                Text(messagingCopy("support_order_card_attached_hint"))
                    .font(.ppBeirutiRegular(size: 12, relativeTo: .caption))
                    .foregroundStyle(Color.ppTextSecondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: onSendNow) {
                Text(messagingCopy("support_order_card_send"))
                    .font(.ppBeirutiSemiBold(size: 12, relativeTo: .caption))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .frame(height: 30)
                    .background(Color.ppPrimary, in: Capsule())
            }

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color.ppTextSecondary)
                    .frame(width: 28, height: 28)
                    .background(Color.ppSurfaceBorder.opacity(0.45), in: Circle())
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.ppPrimary.opacity(0.28), lineWidth: 1)
        }
    }
}

private struct PPMessagingOrderCardView: View {
    let card: PPMessagingOrderCard
    let isOutgoing: Bool
    let contentLayoutDirection: LayoutDirection
    let onOpenOrder: () -> Void

    private var itemCountLabel: String {
        if card.itemCount <= 1 {
            return messagingCopy("support_order_card_single_item")
        }
        return String(format: messagingCopy("support_order_card_items_format"), card.itemCount)
    }

    var body: some View {
        HStack {
            if isOutgoing { Spacer(minLength: 44) }

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    if let url = URL(string: card.firstItemImageUrl), !card.firstItemImageUrl.isEmpty {
                        AsyncImage(url: url) { image in
                            image.resizable().scaledToFill()
                        } placeholder: {
                            orderIconTile
                        }
                        .frame(width: 48, height: 48)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    } else {
                        orderIconTile
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text("#\(card.orderNumber)")
                                .font(.ppBeirutiBold(size: 15, relativeTo: .subheadline))
                                .foregroundStyle(Color.ppTextPrimary)
                                .lineLimit(1)

                            Text(messagingCopy("support_order_card_badge"))
                                .font(.ppBeirutiSemiBold(size: 11, relativeTo: .caption2))
                                .foregroundStyle(Color.ppPrimary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Color.ppPrimary.opacity(0.12), in: Capsule())
                        }

                        if !card.firstItemTitle.isEmpty {
                            Text(card.firstItemTitle)
                                .font(.ppBeirutiRegular(size: 13, relativeTo: .caption))
                                .foregroundStyle(Color.ppTextSecondary)
                                .lineLimit(1)
                        }

                        HStack(spacing: 6) {
                            Text(card.formattedTotal)
                                .font(.ppBeirutiSemiBold(size: 13, relativeTo: .caption))
                                .foregroundStyle(Color.ppTextPrimary)
                            Text("·")
                                .foregroundStyle(Color.ppTextSecondary)
                            Text(itemCountLabel)
                                .font(.ppBeirutiRegular(size: 12, relativeTo: .caption2))
                                .foregroundStyle(Color.ppTextSecondary)
                        }
                    }
                    Spacer(minLength: 0)
                }

                HStack {
                    if !card.status.isEmpty {
                        Text(card.status.replacingOccurrences(of: "_", with: " ").capitalized)
                            .font(.ppBeirutiSemiBold(size: 12, relativeTo: .caption2))
                            .foregroundStyle(Color.ppPrimary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3)
                            .background(Color.ppPrimary.opacity(0.10), in: Capsule())
                    }

                    Spacer(minLength: 8)

                    Button(action: onOpenOrder) {
                        HStack(spacing: 4) {
                            Text(messagingCopy("support_order_card_open"))
                                .font(.ppBeirutiSemiBold(size: 12, relativeTo: .caption))
                            Image(systemName: "chevron.forward")
                                .font(.system(size: 10, weight: .bold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .frame(height: 30)
                        .background(Color.ppPrimary, in: Capsule())
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: 296, alignment: .leading)
            .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.ppPrimary.opacity(0.28), lineWidth: 1)
            }
            .environment(\.layoutDirection, contentLayoutDirection)

            if !isOutgoing { Spacer(minLength: 44) }
        }
    }

    private var orderIconTile: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.ppPrimary.opacity(0.12))
                .frame(width: 48, height: 48)
            Image(systemName: "bag.fill")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Color.ppPrimary)
        }
    }
}

private struct MessagingSystemEventRow: View {
    let message: PPMessagingMessageSnapshot
    let contentDirection: LayoutDirection

    private var displayText: String {
        let trimmedAgent = message.systemAgentName.trimmingCharacters(in: .whitespacesAndNewlines)
        let isolatedAgent = trimmedAgent.isEmpty ? "" : "\u{2068}\(trimmedAgent)\u{2069}"
        switch message.systemEvent {
        case "waiting":
            return messagingCopy("chat_support_system_waiting")
        case "agent_joined":
            if !isolatedAgent.isEmpty {
                return ppMessagingFormat(messagingCopy("chat_support_system_agent_joined_format"), isolatedAgent)
            }
            return messagingCopy("chat_support_system_agent_joined_generic")
        case "agent_transferred":
            if !isolatedAgent.isEmpty {
                return ppMessagingFormat(messagingCopy("chat_support_system_agent_transferred_format"), isolatedAgent)
            }
            return messagingCopy("chat_support_system_agent_transferred_generic")
        case "agent_left":
            if !isolatedAgent.isEmpty {
                return ppMessagingFormat(messagingCopy("chat_support_system_agent_left_format"), isolatedAgent)
            }
            return messagingCopy("chat_support_system_agent_left_generic")
        default:
            let fallback = message.text.trimmingCharacters(in: .whitespacesAndNewlines)
            return fallback.isEmpty ? messagingCopy("chat_support_system_waiting") : fallback
        }
    }

    var body: some View {
        HStack {
            Spacer(minLength: 16)
            Text(displayText)
                .font(.ppBeirutiMedium(size: 12.5, relativeTo: .caption))
                .foregroundStyle(PPMessagingPalette.secondaryText)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(PPMessagingPalette.separatorSurface, in: Capsule())
                .overlay {
                    Capsule()
                        .strokeBorder(PPMessagingPalette.controlStroke, lineWidth: 0.6)
                }
                .environment(\.layoutDirection, contentDirection)
            Spacer(minLength: 16)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(displayText)
    }
}
