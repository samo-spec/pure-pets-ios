import SwiftUI
import FirebaseAuth
import UIKit

private struct PPPetAdContactDockHeightPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(
        value: inout CGFloat,
        nextValue: () -> CGFloat
    ) {
        value = max(value, nextValue())
    }
}

@available(iOS 16.0, *)
struct PPPetAdViewerScreen: View {
    let isRoot: Bool
    let languageCode: String
    let authenticationRevision: UUID

    @StateObject private var store: PPPetAdViewerStore
    @StateObject private var interactionState =
        PPPetAdViewerInteractionState()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.layoutDirection) private var layoutDirection
    @State private var hasAppeared = false
    @State private var contactDockHeight: CGFloat = 0
    @State private var hostSafeAreaInsets: UIEdgeInsets = .zero

    private let repository: PPPetAdViewerRepository
    private let hostActions: PPPetAdViewerHostActions
    private let contactDockBottomInset = PPSpace.base
    private let showsHorizontalThumbnailRail = false

    init(
        ad: PetAd,
        repository: PPPetAdViewerRepository,
        hostActions: PPPetAdViewerHostActions,
        isRoot: Bool,
        languageCode: String,
        authenticationRevision: UUID
    ) {
        self.repository = repository
        self.hostActions = hostActions
        self.isRoot = isRoot
        self.languageCode = languageCode
        self.authenticationRevision = authenticationRevision
        _store = StateObject(
            wrappedValue: PPPetAdViewerStore(
                ad: ad,
                repository: repository,
                hostActions: hostActions
            )
        )
    }

    var body: some View {
        GeometryReader { proxy in
            let insets = resolvedChromeInsets(proxy)

            ZStack {
                PPPetAdViewerBackground()

                screenContent(proxy: proxy)
                .id(screenStateIdentity)
                .transition(
                    reduceMotion
                        ? .opacity
                        : .opacity.combined(
                            with: .scale(scale: 0.994)
                        )
                )

                navigationBar(topInset: insets.top)

                navigationLink

                bottomFadeOverlay

                contactDock
                    .zIndex(15)

                toastOverlay
                    .zIndex(20)
            }
            .animation(screenStateAnimation, value: screenStateIdentity)
            .animation(navigationAnimation, value: store.ppShowsContactDock)
        }
        .ignoresSafeArea(.all, edges: [.top, .bottom])
        .background {
            PPPetAdSafeAreaReader(insets: $hostSafeAreaInsets)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .navigationBarHidden(true)
        .fullScreenCover(
            isPresented: Binding(
                get: { store.isMediaViewerPresented },
                set: { store.isMediaViewerPresented = $0 }
            )
        ) {
            PPMediaViewer(
                items: PPMediaItem.from(
                    petAdMedia: store.snapshot.media
                ),
                selection: Binding(
                    get: { store.selectedMediaIndex },
                    set: { store.selectedMediaIndex = $0 }
                ),
                onDismiss: {
                    store.isMediaViewerPresented = false
                },
                onShare: store.share
            )
        }
        .sheet(
            isPresented: Binding(
                get: { store.isReportDialogPresented },
                set: { if !$0 { store.dismissReportSheet() } }
            )
        ) {
            PPListingReportSheet(store: store)
                .id(store.snapshot.ad.adID)
        }
        .onAppear {
            store.start()
        }
        .task {
            await presentEntranceIfNeeded()
        }
        .onChange(of: languageCode) { _ in
            store.refreshLocalization()
        }
        .onChange(of: authenticationRevision) { _ in
            store.refreshAuthenticationState()
        }
        .accessibilityAction(.escape, handleBack)
        .transaction { transaction in
            if reduceMotion {
                transaction.animation = nil
            }
        }
    }

    @ViewBuilder
    private func screenContent(proxy: GeometryProxy) -> some View {
        switch store.screenState {
        case .loading:
            PPPetAdViewerLoadingStateView()
        case .content:
            content(proxy: proxy)
        case .empty:
            PPPetAdViewerEmptyStateView(onClose: handleBack)
        case .offline(let message):
            PPPetAdViewerErrorStateView(
                isOffline: true,
                message: message,
                onRetry: store.refresh,
                onClose: handleBack
            )
        case .failed(let message):
            PPPetAdViewerErrorStateView(
                isOffline: false,
                message: message,
                onRetry: store.refresh,
                onClose: handleBack
            )
        }
    }

    private func content(proxy: GeometryProxy) -> some View {
        let heroHeight = resolvedHeroHeight(for: proxy.size)

        return ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 0) {
                GeometryReader { heroProxy in
                    let minimumY = heroProxy.frame(
                        in: .named(
                            PPPetAdViewerCoordinateSpace.trustJourney
                        )
                    ).minY
                    let offset = -minimumY
                    let rawProgress = max(
                        0,
                        min(
                            offset / max(heroHeight * 0.54, 1),
                            1
                        )
                    )
                    let quantizedProgress =
                        (rawProgress * 120).rounded() / 120

                    PPPetAdTrustJourneyHero(
                        items: store.snapshot.media,
                        selection: Binding(
                            get: { store.selectedMediaIndex },
                            set: { store.selectedMediaIndex = $0 }
                        ),
                        interactionState: interactionState,
                        height: heroHeight,
                        scrollOffset: offset,
                        onOpen: store.selectMedia(at:)
                    )
                    .preference(
                        key: PPPetAdScrollOffsetPreferenceKey.self,
                        value: quantizedProgress
                    )
                }
                .frame(height: heroHeight)

                VStack(spacing: 0) {
                    PPPetAdHeroContentBlend()
                        .overlay(alignment: .top) {
                            fadeThumbnailRail
                        }

                    PPPetAdTrustJourneyDetailsContent(
                        store: store,
                        hasAppeared: hasAppeared,
                        bottomClearance:
                            contactDockClearance
                            + PPSpace.xxxl
                    )
                }
                .padding(
                    .top,
                    -PPPetAdViewerLayoutMetrics
                        .trustJourneyContentBlendOverlap
                )
            }
        }
        .coordinateSpace(
            name: PPPetAdViewerCoordinateSpace.trustJourney
        )
        .refreshable {
            store.refresh()
        }
        .onPreferenceChange(
            PPPetAdScrollOffsetPreferenceKey.self
        ) { progress in
            interactionState.update(progress: progress)
        }
        .opacity(hasAppeared ? 1 : 0)
        .scaleEffect(
            reduceMotion || hasAppeared ? 1 : 1.012,
            anchor: .top
        )
        .animation(entranceAnimation, value: hasAppeared)
        .background(Color.ppBackground)
    }

    @ViewBuilder
    private var fadeThumbnailRail: some View {
        if showsHorizontalThumbnailRail && store.snapshot.media.count > 1 {
            GeometryReader { railProxy in
                PPPetAdThumbnailRail(
                    items: store.snapshot.media,
                    selection: Binding(
                        get: { store.selectedMediaIndex },
                        set: { store.selectedMediaIndex = $0 }
                    ),
                    axis: .horizontal,
                    maximumLength: min(railProxy.size.width, 520)
                )
                .frame(maxWidth: .infinity, alignment: .center)
            }
            .frame(height: PPPetAdThumbnailRail.thickness)
            .padding(.horizontal, PPSpace.screenMargin)
            .padding(.top, PPSpace.xl)
            .ppPetAdEntrance(
                isPresented: hasAppeared,
                delayIndex: 0
            )
        }
    }

    private func navigationBar(topInset: CGFloat) -> some View {
        PPPetAdViewerNavigationBar(
            interactionState: interactionState,
            topInset: topInset,
            canShare: store.screenState == .content,
            canReport:
                store.screenState == .content && store.canReport,
            isReportWorking: store.reportState == .working,
            hasReported: store.hasReportedAd,
            onBack: handleBack,
            onShare: store.share,
            onReport: store.requestReport
        )
        .frame(maxHeight: .infinity, alignment: .top)
        .zIndex(10)
    }

    @ViewBuilder
    private var contactDock: some View {
        if store.ppShowsContactDock {
            PPPetAdContactDock(store: store)
                .background {
                    GeometryReader { dockProxy in
                        Color.clear.preference(
                            key: PPPetAdContactDockHeightPreferenceKey.self,
                            value: dockProxy.size.height
                        )
                    }
                }
                .padding(.horizontal, PPSpace.base)
                .padding(.bottom, contactDockBottomInset)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .ignoresSafeArea(.container, edges: .bottom)
                .opacity(hasAppeared ? 1 : 0)
                .allowsHitTesting(hasAppeared)
                .accessibilityHidden(!hasAppeared)
                .transition(
                    reduceMotion
                        ? .opacity
                        : .move(edge: .bottom).combined(with: .opacity)
                )
                .onPreferenceChange(
                    PPPetAdContactDockHeightPreferenceKey.self
                ) { measuredHeight in
                    guard abs(measuredHeight - contactDockHeight) > 0.5 else {
                        return
                    }
                    contactDockHeight = measuredHeight
                }
        }
    }

    @ViewBuilder
    private var toastOverlay: some View {
        if let message = store.toastMessage {
            PPPetAdToastView(message: message)
                .padding(.horizontal, PPSpace.screenMargin)
                .padding(
                    .bottom,
                    max(contactDockClearance, PPSpace.lg)
                )
                .frame(maxHeight: .infinity, alignment: .bottom)
                .transition(
                    reduceMotion
                        ? .opacity
                        : .move(edge: .bottom).combined(with: .opacity)
                )
        }
    }

    private var navigationLink: some View {
        NavigationLink(
            isActive: Binding(
                get: { store.isRelatedViewerPresented },
                set: { store.isRelatedViewerPresented = $0 }
            )
        ) {
            Group {
                if let ad = store.selectedPetAd {
                    PPPetAdViewerScreen(
                        ad: ad,
                        repository: repository,
                        hostActions: hostActions,
                        isRoot: false,
                        languageCode: languageCode,
                        authenticationRevision: authenticationRevision
                    )
                    .id(ObjectIdentifier(ad))
                } else {
                    EmptyView()
                }
            }
        } label: {
            EmptyView()
        }
        .hidden()
    }

    private var bottomFadeOverlay: some View {
        let height =
            contactDockHeight
            + contactDockBottomInset
            + PPSpace.xxxl

        return LinearGradient(
            colors: [
                Color.clear,
                Color.ppBackground.opacity(0.58),
                Color.ppBackground
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .frame(height: height)
        .ignoresSafeArea(edges: .bottom)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .allowsHitTesting(false)
        .opacity(hasAppeared && store.ppShowsContactDock ? 1 : 0)
        .zIndex(8)
    }

    private func handleBack() {
        if isRoot {
            store.close()
        } else {
            dismiss()
        }
    }

    @MainActor
    private func presentEntranceIfNeeded() async {
        guard !hasAppeared else { return }
        if !reduceMotion {
            do {
                try await Task.sleep(nanoseconds: 24_000_000)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
        }
        hasAppeared = true
    }

    private func resolvedHeroHeight(for size: CGSize) -> CGFloat {
        if size.height < 600 {
            return max(340, size.height * 0.82)
        }
        return min(max(size.height * 0.62, 500), 640)
    }

    private var contactDockClearance: CGFloat {
        guard store.ppShowsContactDock else { return 0 }
        let fallback = dynamicTypeSize.isAccessibilitySize ? 210.0 : 104.0
        return max(fallback, contactDockHeight + PPSpace.base)
    }

    private var screenStateIdentity: Int {
        switch store.screenState {
        case .loading: return 0
        case .content: return 1
        case .empty: return 2
        case .offline: return 3
        case .failed: return 4
        }
    }

    private var screenStateAnimation: Animation? {
        reduceMotion ? nil : PPPetAdViewerMotion.state
    }

    private var navigationAnimation: Animation? {
        reduceMotion ? nil : PPPetAdViewerMotion.navigation
    }

    private var entranceAnimation: Animation? {
        reduceMotion
            ? .easeOut(duration: 0.16)
            : PPPetAdViewerMotion.heroEntrance
    }

    private func resolvedChromeInsets(
        _ proxy: GeometryProxy
    ) -> UIEdgeInsets {
        let proxyLeftInset = layoutDirection == .rightToLeft
            ? proxy.safeAreaInsets.trailing
            : proxy.safeAreaInsets.leading
        let proxyRightInset = layoutDirection == .rightToLeft
            ? proxy.safeAreaInsets.leading
            : proxy.safeAreaInsets.trailing
        let hasMeasuredInsets =
            hostSafeAreaInsets.top > 1
            || hostSafeAreaInsets.bottom > 1
            || proxy.safeAreaInsets.top > 1
            || proxy.safeAreaInsets.bottom > 1
        let fallback = hasMeasuredInsets
            ? UIEdgeInsets.zero
            : PPPetAdSafeAreaReader.activeWindowInsets()

        return UIEdgeInsets(
            top: max(
                max(proxy.safeAreaInsets.top, hostSafeAreaInsets.top),
                max(fallback.top, 24)
            ),
            left: max(
                max(proxyLeftInset, hostSafeAreaInsets.left),
                fallback.left
            ),
            bottom: max(
                max(proxy.safeAreaInsets.bottom, hostSafeAreaInsets.bottom),
                fallback.bottom
            ),
            right: max(
                max(proxyRightInset, hostSafeAreaInsets.right),
                fallback.right
            )
        )
    }
}

private struct PPPetAdSafeAreaReader: UIViewRepresentable {
    @Binding var insets: UIEdgeInsets

    func makeUIView(context _: Context) -> ReaderView {
        let view = ReaderView()
        configure(view)
        return view
    }

    func updateUIView(_ view: ReaderView, context _: Context) {
        configure(view)
        view.publishInsetsIfNeeded()
    }

    static func dismantleUIView(_ view: ReaderView, coordinator _: ()) {
        view.onInsetsChanged = nil
    }

    static func activeWindowInsets() -> UIEdgeInsets {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first { $0.isKeyWindow }?
            .safeAreaInsets ?? .zero
    }

    private func configure(_ view: ReaderView) {
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        view.onInsetsChanged = { nextInsets in
            guard nextInsets != insets else { return }
            DispatchQueue.main.async {
                guard nextInsets != insets else { return }
                insets = nextInsets
            }
        }
    }

    final class ReaderView: UIView {
        var onInsetsChanged: ((UIEdgeInsets) -> Void)?
        private var lastInsets: UIEdgeInsets = .zero

        override func didMoveToWindow() {
            super.didMoveToWindow()
            publishInsetsIfNeeded()
        }

        override func safeAreaInsetsDidChange() {
            super.safeAreaInsetsDidChange()
            publishInsetsIfNeeded()
        }

        func publishInsetsIfNeeded() {
            guard safeAreaInsets != lastInsets else { return }
            lastInsets = safeAreaInsets
            onInsetsChanged?(safeAreaInsets)
        }
    }
}

// MARK: - Listing report

@MainActor
private protocol PPListingReportSource: ObservableObject {
    var reportState: PPPetAdReportState { get }
    var reportTitle: String { get }
    var reportType: String { get }
    var reportImage: String? { get }
    var reportBlurHash: String? { get }
    func submitReport(reason: PPPetAdReportReason, details: String?)
    func dismissReportSheet()
}

extension PPPetAdViewerStore: PPListingReportSource {
    fileprivate var reportType: String { "pet_ad" }
    fileprivate var reportTitle: String {
        [snapshot.title, snapshot.subcategory, snapshot.category].first { !$0.isEmpty } ?? ""
    }
    fileprivate var reportImage: String? { snapshot.media.first { $0.imageURL != nil }?.imageURL }
    fileprivate var reportBlurHash: String? { snapshot.media.first { $0.imageURL != nil }?.blurHash }
}

// Card reuse must never retarget an open report. Copy only the identifiers and
// display data from the card, and use the same callable as the full ad viewer.
@MainActor
private final class PPMarketplaceReportSession: PPListingReportSource {
    let reportTitle: String
    let reportType: String
    let reportImage: String?
    let reportBlurHash: String? = nil
    private let listingID: String
    private let reporterID: String
    private var handle: AuthStateDidChangeListenerHandle?
    weak var controller: UIViewController?
    @Published private(set) var reportState: PPPetAdReportState = .idle {
        didSet { controller?.isModalInPresentation = reportState == .working }
    }

    init(id: String, type: String, title: String, image: String?, uid: String) {
        listingID = id
        reportType = type
        reportTitle = title
        reportImage = image
        reporterID = uid
        handle = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            guard user?.uid != uid else { return }
            DispatchQueue.main.async { [weak self] in self?.invalidate() }
        }
    }

    deinit {
        if let handle { Auth.auth().removeStateDidChangeListener(handle) }
    }

    private func invalidate() {
        let sheet = controller
        controller = nil
        sheet?.dismiss(animated: false)
    }

    func dismissReportSheet() {
        guard reportState != .working else { return }
        controller?.dismiss(animated: true)
    }

    func submitReport(reason: PPPetAdReportReason, details: String?) {
        switch reportState {
        case .idle: break
        case .failed(let error) where error.canRetry: break
        default: return
        }
        guard controller?.isBeingDismissed == false,
              PPPetAdViewerLegacyBridge.reportingUserID() == reporterID else {
            invalidate()
            return
        }
        guard PPPetAdViewerLegacyBridge.isNetworkAvailable() else {
            reportState = .failed(.offline)
            return
        }
        reportState = .working
        PPPetAdViewerLegacyBridge.submitListingReport(
            id: listingID, type: reportType, reporterID: reporterID, reason: reason.rawValue, details: details
        ) { [weak self] duplicate, status, error in
            guard let self, self.controller != nil, self.reportState == .working else { return }
            guard PPPetAdViewerLegacyBridge.reportingUserID() == self.reporterID else {
                self.invalidate()
                return
            }
            if let error {
                let failure = PPLegacyPetAdViewerRepository.reportError(error) as? PPPetAdReportFailure
                self.reportState = .failed(failure ?? .unconfirmed)
            } else {
                self.reportState = .submitted(PPPetAdReportReceipt(alreadyReported: duplicate, status: status))
            }
        }
    }
}

@objc(PPListingReportPresenter)
@MainActor
final class PPListingReportPresenter: NSObject {
    @objc(presentFrom:listingID:contentType:title:imageURL:reporterID:)
    static func present(from presenter: UIViewController, listingID: String, contentType: String,
                        title: String, imageURL: String?, reporterID: String) {
        guard presenter.presentedViewController == nil, presenter.viewIfLoaded?.window != nil else { return }
        let session = PPMarketplaceReportSession(id: listingID, type: contentType, title: title, image: imageURL, uid: reporterID)
        let view = PPListingReportSheet(store: session, usesViewerDetents: false)
            .environment(\.layoutDirection, Language.isRTL() ? .rightToLeft : .leftToRight)
            .environment(\.locale, Locale(identifier: Language.currentLanguageCode() ?? (Language.isRTL() ? "ar" : "en")))
        let host = UIHostingController(rootView: view)
        session.controller = host
        host.modalPresentationStyle = .pageSheet
        host.view.backgroundColor = .ppBackground
        host.sheetPresentationController?.detents = [.large()]
        presenter.present(host, animated: true)
    }
}

@available(iOS 16.0, *)
private struct PPListingReportDetents: ViewModifier {
    let editing: Bool
    @State private var detent: PresentationDetent = .large

    func body(content: Content) -> some View {
        content
            .scrollDismissesKeyboard(.interactively)
            .presentationDetents([.medium, .large], selection: $detent)
            .presentationDragIndicator(.visible)
            .onChange(of: editing) { if $0 { detent = .large } }
    }
}

@MainActor
private struct PPListingReportSheet<Store: PPListingReportSource>: View {
    private enum Focus { case details, failure, receipt }

    @ObservedObject var store: Store
    // UIKit owns the sheet on cards. Only the viewer uses SwiftUI detents.
    var usesViewerDetents = true

    @State private var selectedReason: PPPetAdReportReason?
    @State private var details = ""
    @FocusState private var editingDetails: Bool
    @AccessibilityFocusState private var focus: Focus?
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // Count the exact optional field sent to the callable. Keep an over-limit
    // draft intact for correction, including composed characters and emoji.
    private var note: String { details.trimmingCharacters(in: .whitespacesAndNewlines) }
    private let limit = PPPetAdViewerLegacyBridge.reportDetailsLimit()
    private var isTooLong: Bool { note.utf16.count > limit }
    private var isSubmitting: Bool { store.reportState == .working }
    private var failure: PPPetAdReportFailure? {
        guard case let .failed(value) = store.reportState else { return nil }
        return value
    }
    private var isFinished: Bool {
        if case .submitted = store.reportState { return true }
        return failure?.canRetry == false
    }
    private var inlineAction: Bool {
        typeSize.isAccessibilitySize || verticalSizeClass == .compact || editingDetails
    }

    var body: some View {
        if #available(iOS 16.0, *), usesViewerDetents {
            reportContent.modifier(PPListingReportDetents(editing: editingDetails))
        } else {
            reportContent
        }
    }

    private var reportContent: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: PPSpace.md) {
                    listing
                    if case let .submitted(receipt) = store.reportState {
                        confirmation(receipt)
                            .id(Focus.receipt)
                    } else {
                        if !isFinished { form }
                        if let failure {
                            errorNotice(failure)
                                .id(Focus.failure)
                        }
                    }
                    if inlineAction { actionButton }
                }
                .padding(PPSpace.base)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if editingDetails {
                    HStack {
                        Spacer()
                        Button(localized("Done")) { editingDetails = false }
                            .font(PPPetAdTypography.headline)
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .padding(.horizontal, PPSpace.base)
                    .background(Color.ppSurface)
                } else if !inlineAction {
                    VStack(spacing: 0) {
                        Divider()
                        actionButton
                            .padding(.horizontal, PPSpace.base)
                            .padding(.vertical, PPSpace.md)
                    }
                    .background(Color.ppSurface)
                }
            }
            .onChange(of: editingDetails) { editing in
                if editing {
                    scroll.scrollTo(Focus.details, anchor: .center)
                }
            }
            .onChange(of: store.reportState) { state in
                switch state {
                case .submitted:
                    scroll.scrollTo(Focus.receipt, anchor: .center)
                    focus = .receipt
                case .failed:
                    scroll.scrollTo(Focus.failure, anchor: .center)
                    focus = .failure
                case .working:
                    focus = nil
                    UIAccessibility.post(notification: .announcement, argument: localized("report_ad_sending"))
                case .idle:
                    focus = nil
                }
            }
        }
        .background(Color.ppBackground.ignoresSafeArea())
        .foregroundStyle(Color.ppTextPrimary)
        .tint(Color.ppAccentText)
        .interactiveDismissDisabled(isSubmitting || (!isFinished && !details.isEmpty))
        .accessibilityAction(.escape) {
            if editingDetails { editingDetails = false }
            else { store.dismissReportSheet() }
        }
        .transaction { if reduceMotion { $0.disablesAnimations = true } }
        .accessibilityIdentifier("petAd.report")
    }

    private var listing: some View {
        HStack(alignment: .top, spacing: PPSpace.md) {
            if !typeSize.isAccessibilitySize {
                thumbnail
            }
            VStack(alignment: .leading, spacing: PPSpace.xxs) {
                Text(localized(store.reportType == "pet_ad" ? "report_ad_title" : "report_listing_title"))
                    .font(PPPetAdTypography.subheadline)
                    .foregroundStyle(Color.ppTextSecondary)
                Text(verbatim: listingTitle)
                    .font(PPPetAdTypography.headline)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            if !isFinished {
                Button(action: store.dismissReportSheet) {
                    Image(systemName: "xmark")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(Color.ppTextPrimary)
                        .frame(width: 44, height: 44)
                        .background(Color.ppSurface, in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(isSubmitting)
                .accessibilityLabel(localized("Cancel"))
            }
        }
    }

    private var listingTitle: String {
        if !store.reportTitle.isEmpty { return store.reportTitle }
        return localized(store.reportType == "pet_ad" ? "pet_ad_viewer_pet_fallback" : "report_listing_fallback")
    }

    private var thumbnail: some View {
        Group {
            if let image = store.reportImage, !image.isEmpty {
                PPPetAdRemoteImageView(
                    urlString: image,
                    blurHash: store.reportBlurHash,
                    contentMode: .fill,
                    accessibilityLabel: listingTitle,
                    showsRetryOnFailure: false,
                    displaySize: CGSize(width: PPSpace.xxxxl, height: PPSpace.xxxxl)
                )
            } else {
                Image(systemName: store.reportType == "pet_ad" ? "pawprint" : "tag")
                    .font(.title2)
                    .foregroundStyle(Color.ppTextSecondary)
            }
        }
        .frame(width: PPSpace.xxxxl, height: PPSpace.xxxxl)
        .background(Color.ppSurface)
        .clipShape(RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous))
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var form: some View {
        Text(localized(store.reportType == "pet_ad" ? "report_ad_prompt" : "report_listing_prompt"))
            .font(PPPetAdTypography.title)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)

        VStack(spacing: 0) {
            ForEach(PPPetAdReportReason.allCases) { reason in
                if reason != PPPetAdReportReason.allCases.first { Divider() }
                reasonRow(reason)
            }
        }
        .padding(.horizontal, PPSpace.base)
        .background(Color.ppSurface, in: panelShape)
        .disabled(isSubmitting || isFinished)

        detailsField
            .disabled(isSubmitting || isFinished)
            .id(Focus.details)

        Text(localized(store.reportType == "pet_ad" ? "report_ad_scope" : "report_listing_scope"))
            .font(PPPetAdTypography.subheadline)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, PPSpace.md)
            .padding(.horizontal, PPSpace.base)
            .background(Color.ppSurfaceOverlay)
            .overlay(alignment: .leading) { Color.ppAccentText.frame(width: 3) }
            .clipShape(RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous))
    }

    private var panelShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: PPCorner.card, style: .continuous)
    }

    private func reasonRow(_ reason: PPPetAdReportReason) -> some View {
        let selected = reason == selectedReason
        return Button {
            editingDetails = false
            guard !selected, !isSubmitting, !isFinished else { return }
            selectedReason = reason
            UISelectionFeedbackGenerator().selectionChanged()
        } label: {
            HStack(spacing: PPSpace.md) {
                Text(reason.title)
                    .font(selected ? PPPetAdTypography.bodyBold : PPPetAdTypography.body)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: selected ? "checkmark" : "circle")
                    .font(.body.weight(selected ? .bold : .regular))
                    .frame(minWidth: PPSpace.xl)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(selected ? Color.ppAccentText : Color.ppTextPrimary)
            .padding(.vertical, PPSpace.sm)
            .frame(minHeight: PPSpace.xxxxl)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(reason.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("petAd.report.reason." + reason.rawValue)
    }

    @ViewBuilder private var detailsHeading: some View {
        Text(localized("report_ad_details"))
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityHidden(true)
        Text(counter)
            .monospacedDigit()
            .foregroundStyle(isTooLong ? Color.ppAccentText : Color.ppTextSecondary)
            .layoutPriority(1)
    }

    private var detailsField: some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            Group {
                if typeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: PPSpace.xs) { detailsHeading }
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: PPSpace.sm) { detailsHeading }
                }
            }
            .font(PPPetAdTypography.subheadline)
            .foregroundStyle(Color.ppTextSecondary)

            Group {
                if #available(iOS 16.0, *) {
                    TextField(localized("report_ad_placeholder"), text: $details, axis: .vertical)
                        .lineLimit(2...5)
                } else {
                    TextEditor(text: $details).frame(minHeight: 90)
                }
            }
                .font(PPPetAdTypography.body)
                .focused($editingDetails)
                .frame(minHeight: 44)
                .accessibilityLabel(localized("report_ad_details"))
                .accessibilityIdentifier("petAd.report.details")
            if isTooLong {
                Text(localized("report_ad_limit"))
                    .font(PPPetAdTypography.subheadlineBold)
                    .foregroundStyle(Color.ppAccentText)
                    .onAppear {
                        UIAccessibility.post(notification: .announcement, argument: localized("report_ad_limit"))
                    }
            }
        }
        .padding(PPSpace.base)
        .background(Color.ppSurface, in: panelShape)
        .overlay {
            if editingDetails || isTooLong {
                panelShape.strokeBorder(Color.ppAccentText, lineWidth: PPSpace.xxs)
                    .allowsHitTesting(false)
            }
        }
    }

    private var counter: String {
        String(
            format: localized("report_ad_counter"),
            note.utf16.count.formatted(.number.locale(locale)),
            limit.formatted(.number.locale(locale))
        )
    }

    private func errorNotice(_ failure: PPPetAdReportFailure) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: PPSpace.sm) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Color.ppError)
                .accessibilityHidden(true)
            Text(errorMessage(failure))
                .font(PPPetAdTypography.bodyBold)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(PPSpace.base)
        .background(Color.ppSurface, in: panelShape)
        .accessibilityElement(children: .combine)
        .accessibilityFocused($focus, equals: .failure)
    }

    private func errorMessage(_ failure: PPPetAdReportFailure) -> String {
        switch failure {
        case .signInRequired: return localized("pet_ad_viewer_authentication_required")
        case .unavailable: return localized(store.reportType == "pet_ad" ? "pet_ad_viewer_report_unavailable" : "report_listing_unavailable")
        case .missing: return localized(store.reportType == "pet_ad" ? "report_ad_not_found_message" : "report_listing_not_found_message")
        case .offline: return localized("pet_ad_viewer_offline_message")
        case .unconfirmed: return localized("report_ad_unconfirmed")
        }
    }

    private func confirmation(_ receipt: PPPetAdReportReceipt) -> some View {
        VStack(alignment: .leading, spacing: PPSpace.md) {
            Image(systemName: "checkmark.circle.fill")
                .font(.largeTitle)
                .foregroundStyle(Color.ppAccentText)
                .accessibilityHidden(true)
            Text(localized(receipt == .received ? "report_ad_received" : "report_ad_already_reported_badge"))
                .font(PPPetAdTypography.title)
                .accessibilityAddTraits(.isHeader)
            Text(receiptDetail(receipt))
                .font(PPPetAdTypography.body)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(PPSpace.base)
        .background(Color.ppSurface, in: panelShape)
        .accessibilityElement(children: .combine)
        .accessibilityFocused($focus, equals: .receipt)
    }

    private func receiptDetail(_ receipt: PPPetAdReportReceipt) -> String {
        switch receipt {
        case .received: return localized(store.reportType == "pet_ad" ? "report_ad_received_detail" : "report_listing_received_detail")
        case .duplicate: return localized(store.reportType == "pet_ad" ? "report_ad_previous_detail" : "report_listing_previous_detail")
        case .previouslyReviewed: return localized(store.reportType == "pet_ad" ? "report_ad_reviewed_detail" : "report_listing_reviewed_detail")
        }
    }

    private var actionTitle: String {
        if isFinished { return localized("Done") }
        if isSubmitting { return localized("report_ad_sending") }
        return localized(failure == nil ? "report_ad_send" : "Retry")
    }

    private var actionButton: some View {
        let disabled = isSubmitting || (!isFinished && (selectedReason == nil || isTooLong))
        return Button {
            if isFinished {
                store.dismissReportSheet()
                return
            }
            guard let selectedReason, !disabled else { return }
            editingDetails = false
            let wasOffline = failure == .offline
            store.submitReport(reason: selectedReason, details: note.isEmpty ? nil : note)
            if wasOffline && failure == .offline {
                UIAccessibility.post(notification: .announcement, argument: errorMessage(.offline))
            }
        } label: {
            HStack(spacing: PPSpace.sm) {
                if isSubmitting && !reduceMotion {
                    ProgressView().tint(.white).accessibilityHidden(true)
                }
                Text(actionTitle)
                    .font(PPPetAdTypography.headline)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, PPSpace.md)
            .padding(.vertical, PPSpace.sm)
            .frame(maxWidth: .infinity, minHeight: PPSpace.xxxxl)
            .foregroundStyle(disabled && !isSubmitting ? Color.ppTextSecondary : Color.white)
            .background(
                disabled && !isSubmitting ? Color.ppSurfaceOverlay : Color.ppPrimary,
                in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .accessibilityIdentifier("petAd.report.action")
    }

    private func localized(_ key: String) -> String {
        PPPetAdLocalization.text(key, fallback: key)
    }
}
