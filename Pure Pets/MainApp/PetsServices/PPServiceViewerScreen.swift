import SwiftUI
import UIKit

@available(iOS 15.0, *)
public struct PPServiceViewerScreen: View {
    // UIKit creates and owns the store; SwiftUI observes that same instance.
    @ObservedObject var store: PPServiceViewerStore
    let onClose: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase
    @State private var languageCode = Language.currentLanguageCode()
    @State private var showsReview = false
    @AccessibilityFocusState private var reviewButtonFocused: Bool

    public init(store: PPServiceViewerStore, onClose: @escaping () -> Void) {
        self.store = store
        self.onClose = onClose
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var reviewsFocused: Bool
    @State private var scrolled = false

    public var body: some View {
        Group {
            if let snapshot = store.snapshot {
                listing(snapshot)
                    .id(snapshot.serviceID)
            } else {
                VStack(spacing: 0) {
                    PPServiceViewerTopBar(onClose: onClose, onShare: {}, canShare: false)
                    unavailable
                }
            }
        }
        .background(Color.ppSurface.ignoresSafeArea())
        .environment(\.layoutDirection, Language.isRTL() ? .rightToLeft : .leftToRight)
        .environment(\.locale, Locale(identifier: languageCode == "ar" ? "ar_QA" : "en_QA"))
        .multilineTextAlignment(.leading)
        .sheet(isPresented: $showsReview, onDismiss: { reviewButtonFocused = true }) {
            PPServiceViewerReviewComposer(store: store, onClose: { showsReview = false })
                .environment(\.layoutDirection, Language.isRTL() ? .rightToLeft : .leftToRight)
                .environment(\.locale, PPServiceViewerL10n.locale)
        }
        .alert(PPServiceViewerL10n.text("service_view_default_title"),
               isPresented: Binding(
                get: { store.bannerMessage != nil },
                set: { if !$0 { store.bannerMessage = nil } }
               )) {
            Button(PPServiceViewerL10n.text("OK"), role: .cancel) { store.bannerMessage = nil }
        } message: {
            Text(store.bannerMessage ?? "")
        }
        .onAppear { store.load() }
        .onDisappear { store.stop() }
        .serviceViewerOnChange(of: scenePhase) { phase in
            if phase == .active { store.load() }
            else if phase == .background { store.stop() }
        }
        .onReceive(NotificationCenter.default.publisher(
            for: Notification.Name("PPLanguageDidChangeNotification"))) { _ in
                languageCode = Language.currentLanguageCode()
                store.refreshLocalization()
        }
    }

    private func contact(_ snapshot: PPServiceViewerSnapshot) -> PPServiceContactAction {
        guard snapshot.isLive, !snapshot.ownerID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return .none }
        if !store.isSignedIn { return .signIn }
        if store.isLoadingOwner { return .loading }
        if store.canRetryOwner { return .retry }
        return snapshot.hasContact ? .call : .none
    }

    private func actionBar(_ snapshot: PPServiceViewerSnapshot, action: PPServiceContactAction,
                           inline: Bool) -> some View {
        PPServiceViewerActionBar(snapshot: snapshot, action: action, inline: inline) {
            if action == .retry { store.retryOwner() }
            else { store.callProvider() }
        }
    }

    private func listing(_ snapshot: PPServiceViewerSnapshot) -> some View {
        let action = contact(snapshot)
        let hasPhoto = !snapshot.info.photos.isEmpty
        return GeometryReader { geometry in
            let wide = geometry.size.width >= 800 && !dynamicTypeSize.isAccessibilitySize
            // Keep the reading area usable with the largest Dynamic Type settings or in landscape.
            let inline = dynamicTypeSize >= .xxLarge || geometry.size.height < 440 ||
                geometry.size.width < 355 || snapshot.price.count > 15
            let pinned = action != .none && !inline
            let height = min(max(geometry.size.width * 0.76, 250), wide ? 420 : 336)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: hasPhoto ? -26 : 0) {
                        if hasPhoto {
                            PPServiceViewerMedia(snapshot: snapshot)
                                .id(snapshot.info.photos)
                                .frame(height: height)
                                .frame(maxWidth: .infinity)
                                .clipped()
                                .background {
                                    GeometryReader { media in
                                        let bottom = media.frame(in: .named("serviceScroll")).maxY
                                        Color.clear.preference(key: PPServiceHeaderKey.self,
                                            value: bottom < geometry.safeAreaInsets.top + 86)
                                    }
                                }
                        }
                        VStack(alignment: .leading, spacing: 0) {
                            if let error = store.serviceError {
                                PPServiceViewerRecovery(message: error, action: store.refresh)
                                    .padding(.bottom, PPSpace.md)
                            } else if store.isServiceCached {
                                Label(PPServiceViewerL10n.text("ppsvc_saved"), systemImage: "icloud.slash")
                                    .font(PPAccessoryTypography.callout)
                                    .foregroundStyle(Color.ppTextSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .padding(.bottom, PPSpace.md)
                            }
                            PPServiceViewerIntroduction(snapshot: snapshot, showsPrice: !pinned) {
                                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.26)) {
                                    proxy.scrollTo("serviceReviews", anchor: .center)
                                }
                                reviewsFocused = true
                            }
                            Divider().padding(.top, 6).padding(.bottom, PPSpace.base)
                            if wide && hasDetails(snapshot) {
                                HStack(alignment: .top, spacing: PPSpace.xxl) {
                                    decision(snapshot, action: action, inline: inline)
                                        .frame(width: 320, alignment: .leading)
                                    details(snapshot)
                                }
                            } else {
                                decision(snapshot, action: action, inline: inline)
                                if hasDetails(snapshot) {
                                    Divider().padding(.vertical, PPSpace.lg)
                                    details(snapshot)
                                }
                            }
                            Divider().padding(.vertical, PPSpace.lg)
                            reviewsSection(snapshot)
                        }
                        .padding(.horizontal, geometry.size.width < 360 ? PPSpace.base : PPSpace.screenMargin)
                        .padding(.top, hasPhoto ? PPSpace.lg : 60)
                        .padding(.bottom, PPSpace.xl)
                        .frame(maxWidth: wide ? 960 : 660, alignment: .leading)
                        .frame(maxWidth: .infinity, alignment: .top)
                        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: hasPhoto ? 26 : 0,
                                                                         style: .continuous))
                    }
                }
                .coordinateSpace(name: "serviceScroll")
                .onPreferenceChange(PPServiceHeaderKey.self) { scrolled = $0 }
                .ignoresSafeArea(.container, edges: hasPhoto ? .top : [])
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if pinned { actionBar(snapshot, action: action, inline: false) }
                }
                .overlay(alignment: .top) {
                    PPServiceViewerTopBar(onClose: onClose, onShare: { store.shareService() },
                                          canShare: true, onPhoto: hasPhoto && !scrolled,
                                          title: scrolled ? snapshot.title : PPServiceViewerL10n.text("service_view_default_title"))
                }
            }
        }
    }

    private func decision(_ snapshot: PPServiceViewerSnapshot, action: PPServiceContactAction,
                          inline: Bool) -> some View {
        VStack(alignment: .leading, spacing: PPSpace.base) {
            PPServiceViewerProvider(
                snapshot: snapshot, isLoading: store.isLoadingOwner, isSignedIn: store.isSignedIn,
                error: store.ownerError, inlineRetry: store.canRetryOwner && action != .retry,
                onRetry: store.retryOwner
            )
            if inline && action != .none {
                actionBar(snapshot, action: action, inline: true)
            }
            if snapshot.availableDateText != nil || !snapshot.info.audience.isEmpty ||
                !snapshot.info.specialties.isEmpty || !snapshot.info.facts.isEmpty {
                Divider()
                PPServiceViewerFacts(snapshot: snapshot)
            }
        }
    }

    private func hasDetails(_ snapshot: PPServiceViewerSnapshot) -> Bool {
        !snapshot.desc.isEmpty || !snapshot.info.included.isEmpty ||
            !snapshot.info.notes.isEmpty || !snapshot.info.questions.isEmpty
    }

    private func heading(_ key: String) -> some View {
        Text(PPServiceViewerL10n.text(key))
            .font(PPAccessoryTypography.headline)
            .foregroundStyle(Color.ppTextPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    private func details(_ snapshot: PPServiceViewerSnapshot) -> some View {
        VStack(alignment: .leading, spacing: PPSpace.lg) {
            if !snapshot.info.included.isEmpty {
                VStack(alignment: .leading, spacing: PPSpace.sm) {
                    heading("ppsvc_included")
                    ForEach(snapshot.info.included, id: \.self) { item in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 14, weight: .medium))
                                .accessibilityHidden(true)
                            Text(item).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            if !snapshot.desc.isEmpty {
                VStack(alignment: .leading, spacing: PPSpace.sm) {
                    heading("ppsvc_about")
                    PPServiceDescription(text: snapshot.desc).id(snapshot.desc)
                }
            }
            ForEach(snapshot.info.notes, id: \.label) { note in
                VStack(alignment: .leading, spacing: PPSpace.sm) {
                    heading(note.label)
                    Text(note.value).lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
            }
            if !snapshot.info.questions.isEmpty {
                VStack(alignment: .leading, spacing: PPSpace.sm) {
                    heading("ppsvc_faq")
                    ForEach(snapshot.info.questions) { pair in
                        DisclosureGroup {
                            Text(pair.answer)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .textSelection(.enabled)
                                .padding(.bottom, PPSpace.md)
                        } label: {
                            Text(pair.question)
                                .font(PPAccessoryTypography.bodyBold)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(minHeight: 44, alignment: .leading)
                        }
                        .tint(Color.ppAccentText)
                    }
                }
            }
        }
        .font(PPAccessoryTypography.body)
        .foregroundStyle(Color.ppTextPrimary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func reviewsSection(_ snapshot: PPServiceViewerSnapshot) -> some View {
        VStack(alignment: .leading, spacing: PPSpace.lg) {
            Text(PPServiceViewerL10n.text("service_view_reviews_title"))
                .font(PPAccessoryTypography.title)
                .foregroundStyle(Color.ppTextPrimary)
                .accessibilityAddTraits(.isHeader)
                .id("serviceReviews")
                .accessibilityFocused($reviewsFocused)

            Button {
                showsReview = true
            } label: {
                Label(PPServiceViewerL10n.text("service_review_composer_title"),
                      systemImage: "square.and.pencil")
                    .font(PPAccessoryTypography.bodyBold)
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(snapshot.isReviewable ? Color.ppAccentText : Color.ppTextSecondary)
                    .padding(.horizontal, PPSpace.base)
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                    .background(Color.ppSecondarySurface, in: RoundedRectangle(cornerRadius: PPCorner.medium, style: .continuous))
                    .contentShape(Rectangle())
            }
            .buttonStyle(PPServiceViewerPressStyle())
            .accessibilityLabel(PPServiceViewerL10n.text("service_review_composer_title"))
            .disabled(!snapshot.isReviewable)
            .accessibilityFocused($reviewButtonFocused)

            if !snapshot.isReviewable {
                Text(PPServiceViewerL10n.text("service_note_review_unavailable"))
                    .font(PPAccessoryTypography.callout)
                    .foregroundStyle(Color.ppTextSecondary)
            }
            if store.isLoadingReviews {
                ProgressView(PPServiceViewerL10n.text("service_note_reviews_loading"))
                    .font(PPAccessoryTypography.callout)
                    .tint(Color.ppPrimary)
            }
            if let error = store.reviewsError {
                PPServiceViewerRecovery(message: error, action: store.retryReviews)
            }
            if !store.isLoadingReviews && store.reviewsError == nil && store.reviews.isEmpty {
                Text(PPServiceViewerL10n.text(snapshot.reviewCount == 0
                    ? "service_note_reviews_empty" : "service_note_reviews_not_loaded"))
                    .font(PPAccessoryTypography.body)
                    .foregroundStyle(Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(store.reviews) { review in
                    PPServiceViewerReviewRow(item: review)
                    Divider().overlay(Color.ppSurfaceBorder)
                }
            }

            if store.canLoadMoreReviews {
                Button(action: store.loadMoreReviews) {
                    HStack(spacing: PPSpace.sm) {
                        if store.isLoadingMoreReviews { ProgressView().tint(Color.ppPrimary) }
                        Text(PPServiceViewerL10n.text("service_note_more_reviews"))
                            .font(PPAccessoryTypography.calloutBold)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .foregroundStyle(Color.ppAccentText)
                .buttonStyle(PPServiceViewerPressStyle())
                .disabled(store.isLoadingMoreReviews)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var unavailable: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PPSpace.base) {
                if store.isLoadingService {
                    ProgressView(PPServiceViewerL10n.text("Loading"))
                        .font(PPAccessoryTypography.body)
                        .tint(Color.ppPrimary)
                } else {
                    Image(systemName: "pawprint")
                        .font(.system(size: 40, weight: .light))
                        .foregroundStyle(Color.ppAccentText)
                        .accessibilityHidden(true)
                    Text(PPServiceViewerL10n.text(store.serviceMissing
                        ? "service_note_missing" : "service_note_details_error"))
                        .font(PPAccessoryTypography.hero)
                        .foregroundStyle(Color.ppTextPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Text(PPServiceViewerL10n.text("service_note_missing_detail"))
                        .font(PPAccessoryTypography.body)
                        .foregroundStyle(Color.ppTextSecondary)
                    Button(action: store.refresh) {
                        Text(PPServiceViewerL10n.text("Retry"))
                            .font(PPAccessoryTypography.bodyBold)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .foregroundStyle(Color.ppAccentText)
                    .buttonStyle(PPServiceViewerPressStyle())
                }
            }
            .frame(maxWidth: 640, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(PPSpace.xl)
            .padding(.top, PPSpace.xxl)
        }
    }
}

private struct PPServiceHeaderKey: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = nextValue() }
}

@available(iOS 15.0, *)
private struct PPServiceDescription: View {
    let text: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var size
    @State private var expanded = false
    @State private var collapsedHeight: CGFloat = 0
    @State private var fullHeight: CGFloat = 0

    private var copy: some View {
        Text(text)
            .font(PPAccessoryTypography.body)
            .foregroundStyle(Color.ppTextSecondary)
            .lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func measure(_ value: Binding<CGFloat>) -> some View {
        GeometryReader { geometry in
            Color.clear
                .onAppear { value.wrappedValue = geometry.size.height }
                .serviceViewerOnChange(of: geometry.size.height) { value.wrappedValue = $0 }
        }
    }

    var body: some View {
        if size.isAccessibilitySize {
            copy.textSelection(.enabled)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                copy.lineLimit(expanded ? nil : 3)
                    .textSelection(.enabled)
                    .background {
                        copy.lineLimit(nil).background(measure($fullHeight)).hidden()
                        copy.lineLimit(3).background(measure($collapsedHeight)).hidden()
                    }
                if fullHeight > collapsedHeight + 1 {
                    Button {
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                            expanded.toggle()
                        }
                    } label: {
                        Text(PPServiceViewerL10n.text(expanded ? "ppsvc_less" : "ppsvc_more"))
                            .font(PPAccessoryTypography.calloutBold)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .foregroundStyle(Color.ppAccentText)
                    .buttonStyle(PPServiceViewerPressStyle())
                }
            }
        }
    }
}
