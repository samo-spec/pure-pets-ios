import SwiftUI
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
                set: {
                    if !$0 { store.dismissReportSheet() }
                    else { store.isReportDialogPresented = true }
                }
            )
        ) {
            PPPetAdReportSheet(
                adTitle: store.snapshot.title,
                isSubmitting: store.reportState == .working,
                hasSubmitted: store.hasReportedAd,
                alreadyReported: store.lastReportAlreadySubmitted,
                errorMessage: store.reportErrorMessage,
                onSubmit: { reason, details in
                    store.submitReport(reason: reason, details: details)
                },
                onDismiss: {
                    store.dismissReportSheet()
                }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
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

// MARK: - LUMA Native Report Sheet

@available(iOS 16.0, *)
private struct PPPetAdReportSheet: View {
    let adTitle: String
    let isSubmitting: Bool
    let hasSubmitted: Bool
    let alreadyReported: Bool
    let errorMessage: String?
    let onSubmit: (PPPetAdReportReason, String?) -> Void
    let onDismiss: () -> Void

    private let maxDetailsLength = 600
    @State private var selectedReason: PPPetAdReportReason? = nil
    @State private var detailsText: String = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection

    private var isRTL: Bool { layoutDirection == .rightToLeft }

    var body: some View {
        ZStack {
            Color.ppSurface.ignoresSafeArea()

            if hasSubmitted {
                confirmationView
            } else {
                formView
            }
        }
        .interactiveDismissDisabled(isSubmitting)
    }

    private var confirmationView: some View {
        VStack(spacing: PPSpace.lg) {
            Spacer(minLength: PPSpace.md)

            ZStack {
                Circle()
                    .fill(Color.ppPrimary.opacity(0.12))
                    .frame(width: 72, height: 72)
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundColor(Color.ppPrimary)
            }
            .accessibilityHidden(true)

            VStack(spacing: PPSpace.xs) {
                Text(
                    alreadyReported
                        ? (isRTL ? "تم استلام بلاغك مسبقاً" : "Already Reported")
                        : (isRTL ? "شكراً لك، تم استلام البلاغ" : "Report Received")
                )
                .font(PPPetAdTypography.title2)
                .foregroundColor(Color.ppTextPrimary)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)

                Text(
                    alreadyReported
                        ? (isRTL ? "لقد أبلغت عن هذا الإعلان سابقاً، وفريق الثقة والسلامة يراجعه حالياً." : "You've already reported this listing. Our Trust & Safety team is reviewing it.")
                        : (isRTL ? "سيراجع فريق الثقة والسلامة هذا الإعلان ويتخذ الإجراء المناسب لحماية المجتمع." : "Our Trust & Safety team will review this listing and take action if it violates our policies.")
                )
                .font(PPPetAdTypography.subheadline)
                .foregroundColor(Color.ppTextSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, PPSpace.lg)
            }

            Spacer(minLength: PPSpace.md)

            Button(action: onDismiss) {
                Text(isRTL ? "تم" : "Done")
                    .font(PPPetAdTypography.calloutBold)
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 54)
                    .background(Color.ppPrimary, in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, PPSpace.lg)
            .padding(.bottom, PPSpace.lg)
        }
    }

    private var formView: some View {
        VStack(spacing: 0) {
            // Header
            HStack(alignment: .top, spacing: PPSpace.md) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.ppPrimary.opacity(0.12))
                        .frame(width: 44, height: 44)
                    Image(systemName: "flag.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(Color.ppPrimary)
                }
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text(
                        PPPetAdLocalization.text(
                            "report_ad_title",
                            fallback: "Report advertisement"
                        )
                    )
                    .font(PPPetAdTypography.title2)
                    .foregroundColor(Color.ppTextPrimary)
                    .accessibilityAddTraits(.isHeader)

                    Text(
                        PPPetAdLocalization.text(
                            "report_ad_message",
                            fallback: "Choose the reason that best describes the issue."
                        )
                    )
                    .font(PPPetAdTypography.subheadline)
                    .foregroundColor(Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(Color.ppTextSecondary)
                        .frame(width: 36, height: 36)
                        .background(Color.ppBackground, in: Circle())
                        .overlay(Circle().stroke(Color.ppSurfaceBorder, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .disabled(isSubmitting)
                .accessibilityLabel(PPPetAdLocalization.text("Cancel", fallback: "Cancel"))
            }
            .padding(.horizontal, PPSpace.lg)
            .padding(.top, PPSpace.lg)
            .padding(.bottom, PPSpace.md)

            // Reason Cards + Optional Context
            ScrollView(showsIndicators: false) {
                VStack(spacing: PPSpace.sm) {
                    if let errorMessage, !errorMessage.isEmpty {
                        HStack(spacing: PPSpace.sm) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(.red)
                            Text(errorMessage)
                                .font(PPPetAdTypography.caption)
                                .foregroundColor(Color.ppTextPrimary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(12)
                        .background(Color.red.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }

                    ForEach(PPPetAdReportReason.allCases) { reason in
                        reasonRow(reason)
                    }

                    if selectedReason != nil {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(
                                    selectedReason == .other
                                        ? (isRTL ? "أضف تفاصيل تساعد فريق المراجعة" : "Add details to help our review team")
                                        : (isRTL ? "تفاصيل إضافية (اختياري)" : "Additional details (optional)")
                                )
                                .font(PPPetAdTypography.caption)
                                .foregroundColor(Color.ppTextSecondary)
                                Spacer()
                                Text("\(detailsText.count)/\(maxDetailsLength)")
                                    .font(PPPetAdTypography.caption)
                                    .foregroundColor(Color.ppTextSecondary)
                            }

                            TextField(
                                isRTL ? "اذكر ما لاحظته في هذا الإعلان..." : "Tell us what looks wrong with this listing...",
                                text: $detailsText,
                                axis: .vertical
                            )
                            .lineLimit(3...5)
                            .font(PPPetAdTypography.subheadline)
                            .foregroundColor(Color.ppTextPrimary)
                            .padding(12)
                            .background(Color.ppBackground.opacity(0.75), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(Color.ppSurfaceBorder, lineWidth: 1)
                            )
                            .onChange(of: detailsText) { newValue in
                                if newValue.count > maxDetailsLength {
                                    detailsText = String(newValue.prefix(maxDetailsLength))
                                }
                            }
                        }
                        .padding(.top, PPSpace.xs)
                    }
                }
                .padding(.horizontal, PPSpace.lg)
                .padding(.vertical, PPSpace.xs)
            }

            // Pinned Decision Bar
            VStack(spacing: PPSpace.sm) {
                Divider()
                    .overlay(Color.ppSurfaceBorder)

                Button {
                    guard let reason = selectedReason, !isSubmitting else { return }
                    let trimmed = detailsText.trimmingCharacters(in: .whitespacesAndNewlines)
                    onSubmit(reason, trimmed.isEmpty ? nil : trimmed)
                } label: {
                    HStack(spacing: 8) {
                        if isSubmitting {
                            ProgressView()
                                .tint(.white)
                        }
                        Text(
                            isSubmitting
                                ? (isRTL ? "جارٍ الإرسال..." : "Submitting...")
                                : (isRTL ? "إرسال البلاغ" : "Submit Report")
                        )
                        .font(PPPetAdTypography.calloutBold)
                        .foregroundColor(.white)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 54)
                    .background(
                        selectedReason != nil && !isSubmitting ? Color.ppPrimary : Color.ppPrimary.opacity(0.38),
                        in: Capsule()
                    )
                }
                .buttonStyle(.plain)
                .disabled(selectedReason == nil || isSubmitting)
                .padding(.horizontal, PPSpace.lg)
                .padding(.top, PPSpace.xs)

                Button(action: onDismiss) {
                    Text(PPPetAdLocalization.text("Cancel", fallback: "Cancel"))
                        .font(PPPetAdTypography.subheadlineBold)
                        .foregroundColor(Color.ppTextSecondary)
                        .frame(minHeight: 40)
                }
                .buttonStyle(.plain)
                .disabled(isSubmitting)
                .padding(.bottom, PPSpace.sm)
            }
            .background(Color.ppSurface)
        }
    }

    private func reasonRow(_ reason: PPPetAdReportReason) -> some View {
        let isSelected = selectedReason == reason
        return Button {
            guard !isSubmitting else { return }
            UISelectionFeedbackGenerator().selectionChanged()
            if reduceMotion {
                selectedReason = reason
            } else {
                withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
                    selectedReason = reason
                }
            }
        } label: {
            HStack(spacing: PPSpace.md) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(isSelected ? Color.ppPrimary.opacity(0.14) : Color.ppBackground)
                        .frame(width: 40, height: 40)
                    Image(systemName: iconName(for: reason))
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(isSelected ? Color.ppPrimary : Color.ppTextSecondary)
                }
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(reason.title)
                        .font(PPPetAdTypography.calloutBold)
                        .foregroundColor(Color.ppTextPrimary)
                        .multilineTextAlignment(.leading)
                    Text(subtitle(for: reason))
                        .font(PPPetAdTypography.caption)
                        .foregroundColor(Color.ppTextSecondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                ZStack {
                    Circle()
                        .stroke(isSelected ? Color.ppPrimary : Color.ppSurfaceBorder, lineWidth: isSelected ? 2 : 1.5)
                        .frame(width: 22, height: 22)
                    if isSelected {
                        Circle()
                            .fill(Color.ppPrimary)
                            .frame(width: 12, height: 12)
                    }
                }
                .accessibilityHidden(true)
            }
            .padding(.horizontal, PPSpace.md)
            .padding(.vertical, 12)
            .frame(minHeight: 60)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(isSelected ? Color.ppPrimary.opacity(0.06) : Color.ppBackground.opacity(0.65))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(isSelected ? Color.ppPrimary.opacity(0.55) : Color.ppSurfaceBorder, lineWidth: isSelected ? 1.5 : 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(isSubmitting)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private func iconName(for reason: PPPetAdReportReason) -> String {
        switch reason {
        case .inappropriateContent: return "eye.slash.fill"
        case .scamOrFraud: return "exclamationmark.shield.fill"
        case .wrongCategory: return "tag.slash.fill"
        case .spam: return "envelope.badge.fill"
        case .other: return "ellipsis.circle.fill"
        }
    }

    private func subtitle(for reason: PPPetAdReportReason) -> String {
        switch reason {
        case .inappropriateContent:
            return isRTL ? "صور أو نصوص مخالفة لسياسات المجتمع" : "Offensive photos, text, or unsafe listing"
        case .scamOrFraud:
            return isRTL ? "سعر وهمي أو طلب تحويل مالي مشبوه" : "Suspicious payment request or misleading offer"
        case .wrongCategory:
            return isRTL ? "الإعلان في قسم أو تصنيف غير مناسب" : "Listed under the wrong pet type or section"
        case .spam:
            return isRTL ? "إعلان مكرر أو ترويج غير مرغوب فيه" : "Duplicate listing or unwanted promotion"
        case .other:
            return isRTL ? "مشكلة أخرى تحتاج لمراجعة فريق الإشراف" : "Another issue for our moderation team"
        }
    }
}
